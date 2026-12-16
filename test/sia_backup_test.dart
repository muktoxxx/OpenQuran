import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:open_quran_habit/backup.dart';
import 'package:open_quran_habit/sia_backup.dart';
import 'package:open_quran_habit/state.dart';

Map<String, dynamic> samplePayload() {
  final store = AppStore()
    ..importJson({
      'version': 3,
      'goal': 10,
      'readAyahs': [1, 2, 3],
      'byDate': {
        '2026-12-16': {
          'verses': 3,
          'seconds': 300,
          'hasanat': 100,
          'bonus': 0,
          'pages': [1],
        },
      },
      'notes': {'2': 'private note'},
    }, notify: false);
  return store.exportJson();
}

void main() {
  group('per-user encrypted backup', () {
    test('encrypt/decrypt round-trip with own key', () {
      final key = generateBackupKey(Random(42));
      final envelope = encryptBackup(
        samplePayload(),
        key: key,
        now: DateTime.utc(2026, 12, 16, 19),
        random: Random(9),
      );
      // Ciphertext envelope must not leak plaintext or the key.
      expect(envelope.contains('private note'), isFalse);
      expect(envelope.contains(base64Encode(key)), isFalse);
      final decoded = jsonDecode(envelope) as Map;
      expect(decoded['schema'], kEncryptedBackupSchema);
      expect(decoded['cipher'], 'chacha20-poly1305');
      expect(decoded['key_id'], backupKeyId(key));

      final backup = decryptBackup(envelope, key: key);
      expect(backup.summary.readVerses, 3);
      expect(backup.summary.notes, 1);
    });

    test('another user key cannot restore (key id mismatch)', () {
      final envelope = encryptBackup(
        samplePayload(),
        key: generateBackupKey(Random(1)),
        random: Random(2),
      );
      expect(
        () => decryptBackup(envelope, key: generateBackupKey(Random(3))),
        throwsA(
          isA<BackupException>().having(
            (e) => e.message,
            'message',
            contains('different key'),
          ),
        ),
      );
    });

    test('tampered ciphertext fails authentication', () {
      final key = generateBackupKey(Random(4));
      final envelope = encryptBackup(
        samplePayload(),
        key: key,
        random: Random(5),
      );
      final j = jsonDecode(envelope) as Map<String, dynamic>;
      final bytes = base64Decode(j['ciphertext'] as String);
      bytes[0] ^= 0xff;
      j['ciphertext'] = base64Encode(bytes);
      expect(
        () => decryptBackup(jsonEncode(j), key: key),
        throwsA(isA<BackupException>()),
      );
    });

    test('key file round-trips; bare key accepted; bad key rejected', () {
      final key = generateBackupKey(Random(6));
      expect(parseBackupKey(encodeBackupKeyFile(key)), key);
      expect(parseBackupKey(base64Encode(key)), key);
      expect(
        () => parseBackupKey(base64Encode([1, 2, 3])),
        throwsA(isA<BackupException>()),
      );
      expect(
        () => parseBackupKey('not a key!!'),
        throwsA(isA<BackupException>()),
      );
    });

    test('two generated keys differ (per user/device)', () {
      final a = generateBackupKey();
      final b = generateBackupKey();
      expect(a, isNot(b));
      expect(backupKeyId(a), isNot(backupKeyId(b)));
    });
  });

  group('S3 SigV4 + client', () {
    test('matches AWS documented SigV4 example', () {
      // AWS docs example: GET iam ListUsers, 20150830T123600Z.
      final auth = sigV4Authorization(
        method: 'GET',
        uri: Uri.parse(
          'https://iam.amazonaws.com/?Action=ListUsers&Version=2010-05-08',
        ),
        headers: {
          'content-type': 'application/x-www-form-urlencoded; charset=utf-8',
        },
        payload: const [],
        accessKey: 'AKIDEXAMPLE',
        secretKey: 'wJalrXUtnFEMI/K7MDENG+bPxRfiCYEXAMPLEKEY',
        region: 'us-east-1',
        service: 'iam',
        nowUtc: DateTime.utc(2015, 8, 30, 12, 36),
      );
      expect(
        auth,
        contains(
          'Signature='
          '5d672d79c15b13162d9279b0855cfba6789a8edb4c82c400e06b5924a6f2b5d7',
        ),
      );
    });

    test('put/get/list use path-style URLs and signed headers', () async {
      final settings = S3Settings(
        endpoint: 'https://s3d.example.com',
        bucket: 'my-bucket',
        accessKey: 'AK',
        secretKey: 'SK',
        prefix: 'openquran/sabbir',
      );
      expect(settings.normalizedPrefix, 'openquran/sabbir/');
      final seen = <String>[];
      final client = S3BackupClient(
        settings,
        clock: () => DateTime.utc(2026, 12, 16, 19),
        send: (method, url, headers, body) async {
          seen.add('$method $url');
          expect(headers['authorization'], startsWith('AWS4-HMAC-SHA256'));
          expect(headers['x-amz-date'], '20261216T190000Z');
          if (method == 'GET' && url.queryParameters['list-type'] == '2') {
            return http.Response(
              '<ListBucketResult><Contents>'
              '<Key>openquran/sabbir/a.enc.json</Key>'
              '<Size>1234</Size>'
              '<LastModified>2026-12-16T19:00:00.000Z</LastModified>'
              '</Contents></ListBucketResult>',
              200,
            );
          }
          return http.Response.bytes(
            method == 'GET' ? utf8.encode('ciphertext') : const [],
            200,
          );
        },
      );
      await client.putObject(
        'openquran/sabbir/a.enc.json',
        utf8.encode('ciphertext'),
      );
      final bytes = await client.getObject('openquran/sabbir/a.enc.json');
      expect(utf8.decode(bytes), 'ciphertext');
      final objects = await client.listObjects();
      expect(objects.single.key, 'openquran/sabbir/a.enc.json');
      expect(objects.single.sizeBytes, 1234);
      expect(seen.first, startsWith('PUT https://s3d.example.com/my-bucket/'));
    });

    test('HTTP error surfaces as BackupException with S3 code', () async {
      final client = S3BackupClient(
        S3Settings(
          endpoint: 'https://s3d.example.com',
          bucket: 'b',
          accessKey: 'AK',
          secretKey: 'SK',
        ),
        send: (method, url, headers, body) async => http.Response(
          '<Error><Code>AccessDenied</Code></Error>',
          403,
        ),
      );
      expect(
        () => client.putObject('x.enc.json', Uint8List(0)),
        throwsA(
          isA<BackupException>().having(
            (e) => e.message,
            'message',
            contains('AccessDenied'),
          ),
        ),
      );
    });

    test('list XML parsing unescapes keys and sorts newest first', () {
      final objects = parseS3ListXml(
        '<ListBucketResult>'
        '<Contents><Key>openquran/a&amp;b.enc.json</Key></Contents>'
        '<Contents><Key>openquran/z.enc.json</Key></Contents>'
        '</ListBucketResult>',
      );
      expect(objects.map((o) => o.key).toList(), [
        'openquran/z.enc.json',
        'openquran/a&b.enc.json',
      ]);
    });
  });
}
