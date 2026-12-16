import 'dart:convert';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:open_quran_habit/backup.dart';
import 'package:open_quran_habit/drive_backup.dart';
import 'package:open_quran_habit/sia_backup.dart';
import 'package:open_quran_habit/state.dart';

Map<String, dynamic> samplePayload() {
  final store = AppStore()
    ..importJson({
      'version': 3,
      'goal': 10,
      'readAyahs': [1, 2, 3],
      'notes': {'2': 'private note'},
    }, notify: false);
  return store.exportJson();
}

void main() {
  group('encrypted Drive backup', () {
    test('file name is marked encrypted', () {
      final name = driveBackupFileName(DateTime(2026, 12, 16, 19, 5));
      expect(name, 'openquran-backup-20261216-1905.enc.json');
      expect(isEncryptedDriveBackupName(name), isTrue);
      expect(
        isEncryptedDriveBackupName('openquran-backup-20261216-1905.json'),
        isFalse,
      );
    });

    test('upload envelope is ciphertext, restores with own key', () {
      final key = generateBackupKey(Random(42));
      final envelope = encodeDriveBackup(
        samplePayload(),
        key: key,
        now: DateTime.utc(2026, 12, 16, 19),
        random: Random(9),
      );
      expect(envelope.contains('private note'), isFalse);
      expect(envelope.contains(base64Encode(key)), isFalse);
      final decoded = jsonDecode(envelope) as Map;
      expect(decoded['schema'], kEncryptedBackupSchema);
      expect(decoded['key_id'], backupKeyId(key));

      final backup = decodeDriveBackup(envelope, key: key);
      expect(backup.summary.readVerses, 3);
      expect(backup.summary.notes, 1);
    });

    test('no key yet: backup and restore both explain, upload nothing', () {
      expect(
        () => encodeDriveBackup(samplePayload(), key: null),
        throwsA(
          isA<BackupException>().having(
            (e) => e.message,
            'message',
            contains('Generate or import'),
          ),
        ),
      );
      final envelope = encodeDriveBackup(
        samplePayload(),
        key: generateBackupKey(Random(1)),
        random: Random(2),
      );
      expect(
        () => decodeDriveBackup(envelope, key: null),
        throwsA(
          isA<BackupException>().having(
            (e) => e.message,
            'message',
            contains('Import your key file'),
          ),
        ),
      );
    });

    test('wrong key cannot restore a Drive backup', () {
      final envelope = encodeDriveBackup(
        samplePayload(),
        key: generateBackupKey(Random(3)),
        random: Random(4),
      );
      expect(
        () => decodeDriveBackup(
          envelope,
          key: generateBackupKey(Random(5)),
        ),
        throwsA(isA<BackupException>()),
      );
    });

    test('legacy plaintext Drive backup still restores', () {
      final legacy = makeBackup(samplePayload()).encode();
      final backup = decodeDriveBackup(legacy, key: null);
      expect(backup.summary.readVerses, 3);
    });
  });

  group('backup/restore status timestamps', () {
    test('formats as HH:mm dd-MM-yy in local time, zero-padded', () {
      expect(
        formatDriveSyncTime(DateTime(2026, 12, 16, 21, 45)),
        '21:45 16-12-26',
      );
      expect(
        formatDriveSyncTime(DateTime(2027, 1, 5, 9, 3)),
        '09:03 05-01-27',
      );
      // A UTC instant is shown in local time, not UTC.
      final utc = DateTime.utc(2026, 12, 16, 21, 45);
      expect(formatDriveSyncTime(utc), formatDriveSyncTime(utc.toLocal()));
    });

    test('null reads never', () {
      expect(formatDriveSyncTime(null), 'never');
    });

    test('status label combines last backup and last restore', () {
      expect(
        driveSyncStatusLabel(
          lastBackupAt: DateTime(2026, 12, 16, 21, 45),
          lastRestoreAt: null,
        ),
        'Last backup: 21:45 16-12-26 · Last restore: never',
      );
      expect(
        driveSyncStatusLabel(
          lastBackupAt: null,
          lastRestoreAt: DateTime(2026, 12, 16, 22, 5),
        ),
        'Last backup: never · Last restore: 22:05 16-12-26',
      );
      expect(
        driveSyncStatusLabel(lastBackupAt: null, lastRestoreAt: null),
        'Last backup: never · Last restore: never',
      );
    });
  });

  group('auto backup decisions', () {
    final now = DateTime(2026, 12, 16, 19);

    test('off or disconnected is never due', () {
      expect(
        driveAutoBackupDue(
          mode: DriveAutoBackupMode.off,
          connected: true,
          lastBackupAt: null,
          now: now,
        ),
        isFalse,
      );
      expect(
        driveAutoBackupDue(
          mode: DriveAutoBackupMode.daily,
          connected: false,
          lastBackupAt: null,
          now: now,
        ),
        isFalse,
      );
    });

    test('daily is due after 24h, not before', () {
      expect(
        driveAutoBackupDue(
          mode: DriveAutoBackupMode.daily,
          connected: true,
          lastBackupAt: now.subtract(const Duration(hours: 23)),
          now: now,
        ),
        isFalse,
      );
      expect(
        driveAutoBackupDue(
          mode: DriveAutoBackupMode.daily,
          connected: true,
          lastBackupAt: now.subtract(const Duration(hours: 25)),
          now: now,
        ),
        isTrue,
      );
      expect(
        driveAutoBackupDue(
          mode: DriveAutoBackupMode.daily,
          connected: true,
          lastBackupAt: null,
          now: now,
        ),
        isTrue,
      );
    });

    test('on change is due only when data actually changed', () {
      expect(
        driveAutoBackupDue(
          mode: DriveAutoBackupMode.onChange,
          connected: true,
          lastBackupAt: now,
          now: now,
          currentFingerprint: 'abc',
          lastBackedUpFingerprint: 'abc',
        ),
        isFalse,
      );
      expect(
        driveAutoBackupDue(
          mode: DriveAutoBackupMode.onChange,
          connected: true,
          lastBackupAt: now,
          now: now,
          currentFingerprint: 'def',
          lastBackedUpFingerprint: 'abc',
        ),
        isTrue,
      );
    });

    test('fingerprint ignores backup bookkeeping, tracks data', () {
      final payload = samplePayload();
      final before = drivePayloadFingerprint(payload);
      final bookkeepingOnly = Map<String, dynamic>.from(payload)
        ..['lastBackupAt'] = '2026-12-16T19:00:00Z'
        ..['backupReminderDismissedAt'] = '2026-12-16T19:00:00Z';
      expect(drivePayloadFingerprint(bookkeepingOnly), before);

      final changed = Map<String, dynamic>.from(payload)..['goal'] = 99;
      expect(drivePayloadFingerprint(changed), isNot(before));
    });

    test('mode storage round-trips, unknown means off', () {
      for (final mode in DriveAutoBackupMode.values) {
        expect(
          DriveAutoBackupModeLabel.fromStorage(mode.storageValue),
          mode,
        );
      }
      expect(
        DriveAutoBackupModeLabel.fromStorage(null),
        DriveAutoBackupMode.off,
      );
    });
  });

  group('OAuth not configured errors are honest', () {
    test('ApiException 10 points at setup doc and package', () {
      final message = describeGoogleSignInError(
        Exception('PlatformException(sign_in_failed, '
            'com.google.android.gms.common.api.ApiException: 10, null)'),
      );
      expect(message, contains('not configured for this build yet'));
      expect(message, contains('app.openquran.open_quran_habit'));
      expect(message, contains('docs/GOOGLE_DRIVE_SETUP.md'));
      expect(message, contains('nothing was uploaded'));
    });

    test('network error is not blamed on setup', () {
      final message = describeGoogleSignInError(
        Exception('PlatformException(network_error, ApiException: 7)'),
      );
      expect(message, contains('no network connection'));
    });
  });
}
