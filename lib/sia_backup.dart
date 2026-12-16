import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:pointycastle/export.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'backup.dart';

/// Encrypted backup to Sia (via an S3-compatible gateway) or any
/// S3-compatible storage.
///
/// ## Honest limits / why S3
///
/// Sia's hosted storage (sia.storage) and its SDKs (Rust/Go/Python/
/// JS/Swift) have no Dart/Flutter SDK, so this app cannot talk to
/// Sia natively. The supported route is Sia's self-hosted **s3d**
/// S3 gateway (or any other S3-compatible endpoint): you enter the
/// endpoint, bucket and access keys, and the app uploads there.
/// The hosted Sia Storage app's free space is not directly usable
/// from this app.
///
/// ## Per-user private keys (multi-user ready)
///
/// Every user/device generates its **own** random 256-bit encryption
/// key. The key is never shared, never sent to the server, and never
/// included in the backup: the uploaded object is ChaCha20-Poly1305
/// ciphertext plus a non-secret `key_id` fingerprint (first 16 hex
/// chars of SHA-256(key)) so the app can tell you early if you are
/// trying to restore with the wrong key. The server operator (and
/// anyone who gets the bucket) sees only ciphertext, object names,
/// sizes and timestamps. Restore requires your own key file (or the
/// key saved on your device); there is no recovery if you lose it.
///
/// For multiple users later: give each user their own bucket or
/// prefix (e.g. `openquran/<username>/`), their own S3 access keys
/// scoped to that prefix, and their own encryption key. Nothing in
/// the format assumes a single user.
///
/// The encryption key and S3 secret are stored only in this device's
/// app storage (SharedPreferences) if you save them here; they are
/// never written into backup files or exports. Export the key file
/// and keep it somewhere safe, separate from the backup itself.

const String kEncryptedBackupSchema = 'openquran.encrypted-backup';
const String kBackupKeySchema = 'openquran.backup-key';
const int kEncryptedBackupVersion = 1;

/// Generate a fresh per-user/per-device 256-bit key.
Uint8List generateBackupKey([Random? random]) {
  final rng = random ?? Random.secure();
  return Uint8List.fromList(List.generate(32, (_) => rng.nextInt(256)));
}

/// Non-secret fingerprint identifying which key encrypted a backup.
String backupKeyId(List<int> key) =>
    sha256.convert(key).toString().substring(0, 16);

String encodeBackupKeyFile(List<int> key, {DateTime? now}) =>
    const JsonEncoder.withIndent('  ').convert({
      'schema': kBackupKeySchema,
      'version': 1,
      'key_id': backupKeyId(key),
      'key': base64Encode(key),
      'created_at': (now ?? DateTime.now()).toUtc().toIso8601String(),
      'warning': 'This is your private OpenQuran backup key. Anyone '
          'with this file can decrypt your backups. Keep it safe and '
          'separate from the backups themselves. If you lose it, your '
          'encrypted backups cannot be recovered.',
    });

/// Parse a key file, or a bare base64 key pasted by the user.
/// Throws [BackupException] with a clear message on bad input.
Uint8List parseBackupKey(String text) {
  final trimmed = text.trim();
  String? encoded;
  try {
    final decoded = jsonDecode(trimmed);
    if (decoded is Map && decoded['key'] is String) {
      encoded = decoded['key'] as String;
    }
  } catch (_) {
    // Not JSON: fall through to bare base64.
  }
  encoded ??= trimmed;
  final Uint8List key;
  try {
    key = base64Decode(encoded.replaceAll(RegExp(r'\s+'), ''));
  } catch (_) {
    throw BackupException(
      'That does not look like an OpenQuran backup key file or key.',
    );
  }
  if (key.length != 32) {
    throw BackupException(
      'That backup key is ${key.length} bytes; expected 32. '
      'Check you pasted the whole key.',
    );
  }
  return key;
}

Uint8List _chacha({
  required bool encrypt,
  required List<int> key,
  required List<int> nonce,
  required List<int> data,
  required List<int> aad,
}) {
  final cipher = ChaCha20Poly1305(ChaCha7539Engine(), Poly1305());
  cipher.init(
    encrypt,
    AEADParameters(
      KeyParameter(Uint8List.fromList(key)),
      128,
      Uint8List.fromList(nonce),
      Uint8List.fromList(aad),
    ),
  );
  final input = Uint8List.fromList(data);
  final out = Uint8List(cipher.getOutputSize(input.length));
  var len = cipher.processBytes(input, 0, input.length, out, 0);
  len += cipher.doFinal(out, len);
  return Uint8List.sublistView(out, 0, len);
}

/// Encrypt a backup payload into the envelope JSON document that is
/// uploaded / shared. [key] is the user's own private key; a fresh
/// random nonce is used per backup. The header fields are bound as
/// AEAD associated data, so tampering with them fails decryption.
String encryptBackup(
  Map<String, dynamic> payload, {
  required List<int> key,
  DateTime? now,
  Random? random,
}) {
  if (key.length != 32) {
    throw BackupException('Encryption key must be 32 bytes.');
  }
  final rng = random ?? Random.secure();
  final nonce = List.generate(12, (_) => rng.nextInt(256));
  final header = {
    'schema': kEncryptedBackupSchema,
    'version': kEncryptedBackupVersion,
    'cipher': 'chacha20-poly1305',
    'key_id': backupKeyId(key),
    'created_at': (now ?? DateTime.now()).toUtc().toIso8601String(),
    'nonce': base64Encode(nonce),
  };
  final aad = utf8.encode(jsonEncode(header));
  final plaintext = utf8.encode(makeBackup(payload, now: now).encode());
  final ciphertext = _chacha(
    encrypt: true,
    key: key,
    nonce: nonce,
    data: plaintext,
    aad: aad,
  );
  return const JsonEncoder.withIndent('  ').convert({
    ...header,
    'ciphertext': base64Encode(ciphertext),
  });
}

/// Decrypt an envelope with the user's own key and validate the inner
/// backup (checksum etc. via [parseBackup]). Throws [BackupException]
/// on wrong key, tampering, or a non-backup file. Nothing is restored
/// by this function; it only returns the validated backup.
BackupFile decryptBackup(String envelopeText, {required List<int> key}) {
  final Object? decoded;
  try {
    decoded = jsonDecode(envelopeText);
  } catch (_) {
    throw BackupException('That file is not an encrypted OpenQuran backup.');
  }
  if (decoded is! Map) {
    throw BackupException('That file is not an encrypted OpenQuran backup.');
  }
  final j = Map<String, dynamic>.from(decoded);
  if (j['schema'] != kEncryptedBackupSchema) {
    throw BackupException(
      'That file is not an encrypted OpenQuran backup '
      '(missing $kEncryptedBackupSchema schema).',
    );
  }
  if ((j['version'] as num?)?.toInt() != kEncryptedBackupVersion) {
    throw BackupException(
      'That encrypted backup uses version ${j['version']}, which this '
      'app version cannot read. Update the app, then try again.',
    );
  }
  if (j['cipher'] != 'chacha20-poly1305') {
    throw BackupException('Unsupported backup cipher: ${j['cipher']}.');
  }
  final expectedKeyId = j['key_id'] as String?;
  if (expectedKeyId != null && expectedKeyId != backupKeyId(key)) {
    throw BackupException(
      'This backup was encrypted with a different key '
      '(key id $expectedKeyId; your key is ${backupKeyId(key)}). '
      'Restore needs the key file that belongs to this backup.',
    );
  }
  final header = {
    'schema': j['schema'],
    'version': j['version'],
    'cipher': j['cipher'],
    'key_id': j['key_id'],
    'created_at': j['created_at'],
    'nonce': j['nonce'],
  };
  final Uint8List nonce;
  final Uint8List ciphertext;
  try {
    nonce = base64Decode(j['nonce'] as String);
    ciphertext = base64Decode(j['ciphertext'] as String);
  } catch (_) {
    throw BackupException('That encrypted backup file is corrupt.');
  }
  final Uint8List plaintext;
  try {
    plaintext = _chacha(
      encrypt: false,
      key: key,
      nonce: nonce,
      data: ciphertext,
      aad: utf8.encode(jsonEncode(header)),
    );
  } catch (_) {
    throw BackupException(
      'Decryption failed: wrong key, or the backup was tampered with '
      'or corrupted. Nothing was restored.',
    );
  }
  return parseBackup(utf8.decode(plaintext));
}

// ---------------------------------------------------------------------------
// Minimal S3 client (path-style, SigV4) — works with s3d and other
// S3-compatible gateways. No AWS SDK dependency.
// ---------------------------------------------------------------------------

class S3Settings {
  S3Settings({
    this.endpoint = '',
    this.bucket = '',
    this.region = 'us-east-1',
    this.accessKey = '',
    this.secretKey = '',
    this.prefix = 'openquran/',
  });

  /// e.g. https://s3d.example.com (your s3d gateway) — no bucket in
  /// the URL; path-style addressing is used.
  String endpoint;
  String bucket;
  String region;
  String accessKey;

  /// Stored only on this device; never in backups/exports.
  String secretKey;

  /// Object prefix. For multiple users, give each user their own
  /// prefix, e.g. `openquran/<username>/`.
  String prefix;

  bool get isConfigured =>
      endpoint.trim().isNotEmpty &&
      bucket.trim().isNotEmpty &&
      accessKey.trim().isNotEmpty &&
      secretKey.trim().isNotEmpty;

  String get normalizedPrefix {
    var p = prefix.trim().replaceAll(RegExp(r'^/+'), '');
    if (p.isNotEmpty && !p.endsWith('/')) p = '$p/';
    return p;
  }

  Map<String, dynamic> toJson() => {
        'endpoint': endpoint,
        'bucket': bucket,
        'region': region,
        'accessKey': accessKey,
        'secretKey': secretKey,
        'prefix': prefix,
      };

  factory S3Settings.fromJson(Map<String, dynamic> j) => S3Settings(
        endpoint: j['endpoint'] as String? ?? '',
        bucket: j['bucket'] as String? ?? '',
        region: j['region'] as String? ?? 'us-east-1',
        accessKey: j['accessKey'] as String? ?? '',
        secretKey: j['secretKey'] as String? ?? '',
        prefix: j['prefix'] as String? ?? 'openquran/',
      );
}

String _uriEncode(String value, {bool encodeSlash = true}) {
  final out = StringBuffer();
  for (final byte in utf8.encode(value)) {
    final ch = String.fromCharCode(byte);
    final unreserved = RegExp(r'[A-Za-z0-9\-._~]').hasMatch(ch);
    if (unreserved || (!encodeSlash && ch == '/')) {
      out.write(ch);
    } else {
      out.write('%${byte.toRadixString(16).toUpperCase().padLeft(2, '0')}');
    }
  }
  return out.toString();
}

List<int> _hmac(List<int> key, String data) =>
    Hmac(sha256, key).convert(utf8.encode(data)).bytes;

/// AWS Signature Version 4 signing. Returns the Authorization header
/// value. Verified against AWS's documented example in tests.
String sigV4Authorization({
  required String method,
  required Uri uri,
  required Map<String, String> headers,
  required List<int> payload,
  required String accessKey,
  required String secretKey,
  required String region,
  required String service,
  required DateTime nowUtc,
}) {
  final amzDate = _amzDate(nowUtc);
  final dateStamp = amzDate.substring(0, 8);
  final allHeaders = <String, String>{
    for (final e in headers.entries) e.key.toLowerCase(): e.value.trim(),
    'host': uri.hasPort ? '${uri.host}:${uri.port}' : uri.host,
    'x-amz-date': amzDate,
  };
  final signedKeys = allHeaders.keys.toList()..sort();
  final canonicalHeaders =
      signedKeys.map((k) => '$k:${allHeaders[k]}\n').join();
  final canonicalUri = uri.pathSegments.isEmpty
      ? '/'
      : uri.pathSegments.map((s) => '/${_uriEncode(s)}').join();
  final queryParams = uri.queryParameters.entries.toList()
    ..sort((a, b) => a.key.compareTo(b.key));
  final canonicalQuery = queryParams
      .map((e) => '${_uriEncode(e.key)}=${_uriEncode(e.value)}')
      .join('&');
  final payloadHash = sha256.convert(payload).toString();
  final canonicalRequest = [
    method,
    canonicalUri,
    canonicalQuery,
    canonicalHeaders,
    signedKeys.join(';'),
    payloadHash,
  ].join('\n');
  final scope = '$dateStamp/$region/$service/aws4_request';
  final stringToSign = [
    'AWS4-HMAC-SHA256',
    amzDate,
    scope,
    sha256.convert(utf8.encode(canonicalRequest)).toString(),
  ].join('\n');
  var signingKey = _hmac(utf8.encode('AWS4$secretKey'), dateStamp);
  signingKey = _hmac(signingKey, region);
  signingKey = _hmac(signingKey, service);
  signingKey = _hmac(signingKey, 'aws4_request');
  final signature =
      Hmac(sha256, signingKey).convert(utf8.encode(stringToSign)).toString();
  return 'AWS4-HMAC-SHA256 Credential=$accessKey/$scope, '
      'SignedHeaders=${signedKeys.join(';')}, Signature=$signature';
}

String _amzDate(DateTime utc) {
  String two(int v) => v.toString().padLeft(2, '0');
  return '${utc.year}${two(utc.month)}${two(utc.day)}'
      'T${two(utc.hour)}${two(utc.minute)}${two(utc.second)}Z';
}

/// Injectable HTTP sender so the S3 client is testable offline.
typedef S3HttpSend = Future<http.Response> Function(
  String method,
  Uri url,
  Map<String, String> headers,
  List<int> body,
);

Future<http.Response> _defaultSend(
  String method,
  Uri url,
  Map<String, String> headers,
  List<int> body,
) async {
  final request = http.Request(method, url)
    ..headers.addAll(headers)
    ..bodyBytes = body;
  final streamed = await request.send().timeout(const Duration(seconds: 60));
  return http.Response.fromStream(streamed);
}

class S3ObjectInfo {
  const S3ObjectInfo({required this.key, this.sizeBytes, this.lastModified});
  final String key;
  final int? sizeBytes;
  final String? lastModified;
}

/// Parse a ListObjectsV2 XML response (keys/sizes/timestamps only).
List<S3ObjectInfo> parseS3ListXml(String xml) {
  final objects = <S3ObjectInfo>[];
  for (final match
      in RegExp(r'<Contents>(.*?)</Contents>', dotAll: true).allMatches(xml)) {
    final block = match.group(1)!;
    String? tag(String name) => RegExp('<$name>(.*?)</$name>', dotAll: true)
        .firstMatch(block)
        ?.group(1)
        ?.trim();
    final key = tag('Key');
    if (key == null || key.isEmpty) continue;
    objects.add(
      S3ObjectInfo(
        key: _xmlUnescape(key),
        sizeBytes: int.tryParse(tag('Size') ?? ''),
        lastModified: tag('LastModified'),
      ),
    );
  }
  objects.sort((a, b) => b.key.compareTo(a.key)); // newest name first
  return objects;
}

String _xmlUnescape(String value) => value
    .replaceAll('&lt;', '<')
    .replaceAll('&gt;', '>')
    .replaceAll('&quot;', '"')
    .replaceAll('&apos;', "'")
    .replaceAll('&amp;', '&');

class S3BackupClient {
  S3BackupClient(this.settings,
      {S3HttpSend send = _defaultSend, DateTime Function()? clock})
      : _send = send,
        _clock = clock ?? (() => DateTime.now().toUtc());

  final S3Settings settings;
  final S3HttpSend _send;
  final DateTime Function() _clock;

  Uri _objectUri(String key) {
    final base = settings.endpoint.trim().replaceAll(RegExp(r'/+$'), '');
    final path = '/${settings.bucket.trim()}/'
        '${key.split('/').map(_uriEncode).join('/')}';
    return Uri.parse('$base$path');
  }

  Future<http.Response> _request(
    String method,
    Uri uri, {
    List<int> body = const [],
    String contentType = 'application/octet-stream',
  }) async {
    final now = _clock().toUtc();
    final headers = <String, String>{
      'content-type': contentType,
      'x-amz-content-sha256': sha256.convert(body).toString(),
    };
    headers['authorization'] = sigV4Authorization(
      method: method,
      uri: uri,
      headers: headers,
      payload: body,
      accessKey: settings.accessKey.trim(),
      secretKey: settings.secretKey.trim(),
      region:
          settings.region.trim().isEmpty ? 'us-east-1' : settings.region.trim(),
      service: 's3',
      nowUtc: now,
    );
    headers['x-amz-date'] = _amzDate(now);
    final response = await _send(method, uri, headers, body);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw BackupException(
        'Storage returned HTTP ${response.statusCode} for $method '
        '${uri.path}. Check endpoint, bucket and access keys. '
        '${_s3ErrorHint(response.body)}',
      );
    }
    return response;
  }

  String _s3ErrorHint(String body) {
    final code =
        RegExp(r'<Code>(.*?)</Code>').firstMatch(body)?.group(1)?.trim();
    return code == null ? '' : '($code)';
  }

  Future<void> putObject(String key, List<int> bytes) async {
    await _request(
      'PUT',
      _objectUri(key),
      body: bytes,
      contentType: 'application/json',
    );
  }

  Future<List<int>> getObject(String key) async {
    final response = await _request('GET', _objectUri(key));
    return response.bodyBytes;
  }

  Future<List<S3ObjectInfo>> listObjects() async {
    final base = settings.endpoint.trim().replaceAll(RegExp(r'/+$'), '');
    final uri = Uri.parse('$base/${settings.bucket.trim()}').replace(
      queryParameters: {
        'list-type': '2',
        'prefix': settings.normalizedPrefix,
      },
    );
    final response = await _request('GET', uri);
    return parseS3ListXml(response.body);
  }
}

/// Device storage for S3 settings + the user's private backup key.
/// Kept out of AppStore.exportJson so neither ever enters a backup.
class SiaBackupStore extends ChangeNotifier {
  SiaBackupStore._();
  static final SiaBackupStore instance = SiaBackupStore._();

  static const _settingsKey = 'openquran-s3-backup-settings-v1';
  static const _keyKey = 'openquran-backup-encryption-key-v1';

  S3Settings settings = S3Settings();
  Uint8List? encryptionKey;
  bool _loaded = false;

  Future<void> load() async {
    if (_loaded) return;
    final prefs = await SharedPreferences.getInstance();
    final rawSettings = prefs.getString(_settingsKey);
    if (rawSettings != null) {
      try {
        settings = S3Settings.fromJson(
          Map<String, dynamic>.from(jsonDecode(rawSettings) as Map),
        );
      } catch (_) {
        settings = S3Settings();
      }
    }
    final rawKey = prefs.getString(_keyKey);
    if (rawKey != null) {
      try {
        encryptionKey = parseBackupKey(rawKey);
      } catch (_) {
        encryptionKey = null;
      }
    }
    _loaded = true;
    notifyListeners();
  }

  Future<void> saveSettings(S3Settings value) async {
    settings = value;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_settingsKey, jsonEncode(value.toJson()));
    notifyListeners();
  }

  Future<void> saveEncryptionKey(Uint8List? key) async {
    encryptionKey = key;
    final prefs = await SharedPreferences.getInstance();
    if (key == null) {
      await prefs.remove(_keyKey);
    } else {
      await prefs.setString(_keyKey, base64Encode(key));
    }
    notifyListeners();
  }

  /// Remove settings, secret and encryption key from this device.
  /// Used by "Reset everything" (with a warning in the UI: encrypted
  /// backups then need the exported key file to restore).
  Future<void> wipe() async {
    settings = S3Settings();
    encryptionKey = null;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_settingsKey);
    await prefs.remove(_keyKey);
    notifyListeners();
  }
}
