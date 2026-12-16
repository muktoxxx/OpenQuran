import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:extension_google_sign_in_as_googleapis_auth/extension_google_sign_in_as_googleapis_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:googleapis/drive/v3.dart' as drive;
import 'package:shared_preferences/shared_preferences.dart';

import 'backup.dart';
import 'sia_backup.dart';
import 'state.dart';

/// Google Drive backup using the least-privilege `drive.appdata` scope
/// and the hidden appDataFolder: the app can only see its own backup
/// files, never the user's other Drive files. Backups live in the
/// user's own Google Drive.
///
/// Backups are **encrypted before upload** with the same per-user
/// private key as the Sia/S3 encrypted backup (ChaCha20-Poly1305,
/// see sia_backup.dart). The key is generated/imported in Settings →
/// Encrypted backup, is never uploaded, and restore needs it. Drive
/// (and anyone with the Drive account) sees only ciphertext, file
/// names, sizes and timestamps. Old unencrypted Drive backups from
/// before this change can still be restored; they are labelled as
/// such in the restore picker, and new uploads are always encrypted.
///
/// Sign-in only works after the developer/self-hoster creates a
/// Google Cloud project, enables the Drive API and registers an
/// Android OAuth client for this package + the signing certificate
/// SHA-1 of the installed build. Full steps: docs/GOOGLE_DRIVE_SETUP.md.
/// No client secret or google-services.json belongs in this repo;
/// Android OAuth clients are identified by package + signing cert.
///
/// Other cloud storage (OneDrive, Dropbox, iCloud Files, Nextcloud):
/// use Backup & Restore file export/import — the system share sheet and
/// file picker reach those apps directly. No native SDKs are faked.
class DriveBackupInfo {
  DriveBackupInfo({
    required this.id,
    required this.name,
    required this.modifiedAt,
    required this.sizeBytes,
  });
  final String id;
  final String name;
  final DateTime modifiedAt;
  final int sizeBytes;

  /// New uploads end in `.enc.json`; older plaintext ones do not.
  bool get encrypted => isEncryptedDriveBackupName(name);
}

bool isEncryptedDriveBackupName(String name) => name.endsWith('.enc.json');

/// Compact local timestamp for the Drive backup/restore status line,
/// e.g. `21:45 16-12-26`. Null (never done on this device) reads
/// `never`. Pure so it is unit-testable.
String formatDriveSyncTime(DateTime? time) {
  if (time == null) return 'never';
  final local = time.toLocal();
  String two(int v) => v.toString().padLeft(2, '0');
  return '${two(local.hour)}:${two(local.minute)} '
      '${two(local.day)}-${two(local.month)}-${two(local.year % 100)}';
}

/// Status line shown beside Disconnect in the Google Drive section.
String driveSyncStatusLabel({
  required DateTime? lastBackupAt,
  required DateTime? lastRestoreAt,
}) =>
    'Last backup: ${formatDriveSyncTime(lastBackupAt)}'
    ' · Last restore: ${formatDriveSyncTime(lastRestoreAt)}';

String backupFileName(DateTime now) {
  String two(int v) => v.toString().padLeft(2, '0');
  return 'openquran-backup-${now.year}${two(now.month)}${two(now.day)}'
      '-${two(now.hour)}${two(now.minute)}.json';
}

/// Encrypted Drive uploads: `openquran-backup-YYYYMMDD-HHmm.enc.json`.
String driveBackupFileName(DateTime now) =>
    backupFileName(now).replaceAll('.json', '.enc.json');

/// Encrypt a payload for Drive with the user's own key. This is the
/// exact envelope the Sia/S3 backup uses, so one key restores both.
String encodeDriveBackup(
  Map<String, dynamic> payload, {
  required List<int>? key,
  DateTime? now,
  Random? random,
}) {
  if (key == null) {
    throw BackupException(
      'No private backup key on this device yet. Generate or import '
      'your key in Settings → Encrypted backup (Sia / S3) first, and '
      'save the key file — Drive backups are encrypted with that key '
      'and cannot be restored without it.',
    );
  }
  return encryptBackup(payload, key: key, now: now, random: random);
}

/// Decode a downloaded Drive backup. Encrypted envelopes need the
/// user's key; legacy plaintext backups (uploaded before encryption)
/// still parse so nobody loses a restore point.
BackupFile decodeDriveBackup(String text, {required List<int>? key}) {
  Object? decoded;
  try {
    decoded = jsonDecode(text);
  } catch (_) {
    decoded = null;
  }
  final isEncrypted =
      decoded is Map && decoded['schema'] == kEncryptedBackupSchema;
  if (!isEncrypted) return parseBackup(text);
  if (key == null) {
    throw BackupException(
      'This Drive backup is encrypted and there is no private backup '
      'key on this device. Import your key file in Settings → '
      'Encrypted backup (Sia / S3), then restore again.',
    );
  }
  return decryptBackup(text, key: key);
}

/// Fingerprint of the data worth backing up. Backup bookkeeping
/// (lastBackupAt etc.) is excluded so marking a backup done does not
/// itself count as a change worth re-uploading.
String drivePayloadFingerprint(Map<String, dynamic> payload) {
  final copy = Map<String, dynamic>.from(payload)
    ..remove('lastBackupAt')
    ..remove('backupReminderDismissedAt');
  return backupChecksum(copy);
}

enum DriveAutoBackupMode { off, daily, onChange }

extension DriveAutoBackupModeLabel on DriveAutoBackupMode {
  String get storageValue => switch (this) {
        DriveAutoBackupMode.off => 'off',
        DriveAutoBackupMode.daily => 'daily',
        DriveAutoBackupMode.onChange => 'on_change',
      };

  static DriveAutoBackupMode fromStorage(String? value) => switch (value) {
        'daily' => DriveAutoBackupMode.daily,
        'on_change' => DriveAutoBackupMode.onChange,
        _ => DriveAutoBackupMode.off,
      };
}

/// Pure decision for automatic backup, so it is unit-testable.
/// Daily: due when never backed up or the last Drive backup is at
/// least 24h old. On change: due when the data fingerprint differs
/// from the last backed-up fingerprint (the caller debounces).
bool driveAutoBackupDue({
  required DriveAutoBackupMode mode,
  required bool connected,
  required DateTime? lastBackupAt,
  required DateTime now,
  String? currentFingerprint,
  String? lastBackedUpFingerprint,
}) {
  if (!connected || mode == DriveAutoBackupMode.off) return false;
  return switch (mode) {
    DriveAutoBackupMode.off => false,
    DriveAutoBackupMode.daily =>
      lastBackupAt == null || now.difference(lastBackupAt).inHours >= 24,
    DriveAutoBackupMode.onChange => currentFingerprint != null &&
        currentFingerprint != lastBackedUpFingerprint,
  };
}

/// Turn a raw Google sign-in failure into an honest, actionable
/// message. The common case before setup is Android
/// `ApiException: 10` (DEVELOPER_ERROR): no OAuth client matches
/// this package + signing SHA-1. That is a developer setup step,
/// not something the user did wrong, and no backup was uploaded.
String describeGoogleSignInError(Object error) {
  final raw = '$error';
  final lower = raw.toLowerCase();
  const setup = 'Google Drive sign-in is not configured for this build yet, so '
      'nothing was uploaded. The developer/self-hoster must create a '
      'Google Cloud project, enable the Drive API, set up the OAuth '
      'consent screen (add yourself as a test user), and register an '
      'Android OAuth client for package app.openquran.open_quran_habit '
      'with the SHA-1 of the certificate that signed this installed '
      'APK (debug key for debug builds, release key later). Exact '
      'steps: docs/GOOGLE_DRIVE_SETUP.md in the repo.';
  if (lower.contains('apiexception: 10') ||
      lower.contains('developer_error') ||
      lower.contains('sign_in_failed') ||
      lower.contains('12500')) {
    return '$setup ($raw)';
  }
  if (lower.contains('network') || lower.contains('apiexception: 7')) {
    return 'Google sign-in failed: no network connection. '
        'Check your connection and try again. ($raw)';
  }
  if (lower.contains('access_denied') || lower.contains('403')) {
    return 'Google refused access. If the app is still in OAuth '
        '"Testing" mode, this Google account must be added as a test '
        'user in Google Cloud, and the Drive API must be enabled. '
        'See docs/GOOGLE_DRIVE_SETUP.md. ($raw)';
  }
  return 'Google sign-in failed. If this build has not had its '
      'Google Cloud OAuth setup done yet, that is the likely cause — '
      'see docs/GOOGLE_DRIVE_SETUP.md. ($raw)';
}

class DriveBackupService extends ChangeNotifier {
  DriveBackupService._();
  static final DriveBackupService instance = DriveBackupService._();

  static const String scope = 'https://www.googleapis.com/auth/drive.appdata';
  static const String _modeKey = 'openquran-drive-auto-backup-mode';
  static const String _legacyAutoKey = 'openquran-drive-auto-backup';
  static const String _lastKey = 'openquran-drive-last-backup';
  static const String _lastRestoreKey = 'openquran-drive-last-restore';
  static const String _fingerprintKey = 'openquran-drive-last-fingerprint';

  /// On-change uploads wait for a quiet period, and never run more
  /// often than this, so marking ayahs read cannot spam Drive.
  static const Duration onChangeDebounce = Duration(minutes: 2);
  static const Duration onChangeMinInterval = Duration(minutes: 10);

  final GoogleSignIn _signIn = GoogleSignIn(scopes: const [scope]);
  GoogleSignInAccount? _account;
  DriveAutoBackupMode autoMode = DriveAutoBackupMode.off;
  DateTime? lastDriveBackupAt;

  /// When a Drive restore was last actually applied on this device.
  /// Fetching/previewing a restore point or cancelling does not
  /// count; only a confirmed merge/replace records this.
  DateTime? lastDriveRestoreAt;
  String? lastStatus;
  String? _lastFingerprint;
  Timer? _debounce;
  bool _uploading = false;

  bool get isConnected => _account != null;
  String? get accountEmail => _account?.email;
  bool get autoBackup => autoMode != DriveAutoBackupMode.off;

  /// Drive sign-in is a mobile/desktop flow; on web the file export /
  /// import path (which reaches Drive in the browser) is the route.
  bool get isSupportedPlatform => !kIsWeb;

  Future<void> init() async {
    final prefs = await SharedPreferences.getInstance();
    final storedMode = prefs.getString(_modeKey);
    if (storedMode != null) {
      autoMode = DriveAutoBackupModeLabel.fromStorage(storedMode);
    } else if (prefs.getBool(_legacyAutoKey) ?? false) {
      // Migrate the old on/off toggle: it meant daily-on-start.
      autoMode = DriveAutoBackupMode.daily;
    }
    lastDriveBackupAt = DateTime.tryParse(prefs.getString(_lastKey) ?? '');
    lastDriveRestoreAt =
        DateTime.tryParse(prefs.getString(_lastRestoreKey) ?? '');
    _lastFingerprint = prefs.getString(_fingerprintKey);
    if (!isSupportedPlatform) return;
    try {
      _account = await _signIn.signInSilently();
    } catch (_) {
      _account = null; // not connected yet — that is fine
    }
    notifyListeners();
  }

  Future<drive.DriveApi> _api() async {
    final account = _account;
    if (account == null) {
      throw StateError('Connect your Google account first.');
    }
    final client = await _signIn.authenticatedClient();
    if (client == null) {
      throw StateError(
        'Google sign-in did not grant Drive access. '
        'Reconnect and allow the app-data permission.',
      );
    }
    return drive.DriveApi(client);
  }

  /// Returns true when connected. Cancellation is not an error.
  /// Throws a [StateError] with setup guidance when OAuth is not
  /// configured for this build (see [describeGoogleSignInError]).
  Future<bool> connect() async {
    if (!isSupportedPlatform) {
      throw StateError(
        'Google Drive sign-in is available in the Android/iOS app. '
        'On web, export a backup file and save it to Drive instead.',
      );
    }
    try {
      _account = await _signIn.signIn();
    } catch (e) {
      lastStatus = describeGoogleSignInError(e);
      notifyListeners();
      throw StateError(lastStatus!);
    }
    notifyListeners();
    return _account != null;
  }

  Future<void> disconnect() async {
    _debounce?.cancel();
    await _signIn.signOut();
    _account = null;
    lastStatus = null;
    notifyListeners();
  }

  Future<void> setAutoMode(DriveAutoBackupMode mode, {AppStore? store}) async {
    autoMode = mode;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_modeKey, mode.storageValue);
    notifyListeners();
    if (store != null && mode != DriveAutoBackupMode.off) {
      // Turning it on should not wait for the next app start/change.
      unawaited(maybeAutoBackup(store));
    }
  }

  /// Back up now: encrypt with the user's per-user key, then upload
  /// the ciphertext to the hidden appDataFolder.
  Future<DriveBackupInfo> backupNow(AppStore store) async {
    if (_uploading) {
      throw StateError('A Drive backup is already in progress.');
    }
    _uploading = true;
    try {
      await SiaBackupStore.instance.load();
      final key = SiaBackupStore.instance.encryptionKey;
      final payload = store.exportJson();
      // Throws a clear BackupException when there is no key yet.
      final envelope = encodeDriveBackup(payload, key: key);
      final api = await _api();
      final bytes = utf8.encode(envelope);
      final name = driveBackupFileName(DateTime.now());
      final created = await api.files.create(
        drive.File()
          ..name = name
          ..parents = ['appDataFolder']
          ..mimeType = 'application/json'
          ..description = 'OpenQuran encrypted backup (ChaCha20-Poly1305, '
              'key id ${backupKeyId(key!)})',
        uploadMedia: drive.Media(
          Stream.value(bytes),
          bytes.length,
          contentType: 'application/json',
        ),
      );
      lastDriveBackupAt = DateTime.now();
      _lastFingerprint = drivePayloadFingerprint(payload);
      lastStatus = 'Encrypted backup uploaded to Google Drive as $name';
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_lastKey, lastDriveBackupAt!.toIso8601String());
      await prefs.setString(_fingerprintKey, _lastFingerprint!);
      store.markBackupDone();
      notifyListeners();
      return DriveBackupInfo(
        id: created.id ?? '',
        name: name,
        modifiedAt: lastDriveBackupAt!,
        sizeBytes: bytes.length,
      );
    } finally {
      _uploading = false;
    }
  }

  /// Daily mode, on app start / when enabled: if connected and the
  /// last Drive backup is over 24 hours old, back up quietly.
  /// On-change mode: also catches changes made while auto was off.
  /// Failures never risk local data and are surfaced in [lastStatus].
  Future<void> maybeAutoBackup(AppStore store) async {
    final due = driveAutoBackupDue(
      mode: autoMode,
      connected: isConnected,
      lastBackupAt: lastDriveBackupAt,
      now: DateTime.now(),
      currentFingerprint: drivePayloadFingerprint(store.exportJson()),
      lastBackedUpFingerprint: _lastFingerprint,
    );
    if (!due) return;
    try {
      await backupNow(store);
    } catch (e) {
      lastStatus = 'Automatic Drive backup did not complete: '
          '${e is BackupException ? e.message : e}';
      notifyListeners();
    }
  }

  /// Call on every store change (wired in main). In on-change mode
  /// this debounces, then uploads once the data has settled and the
  /// minimum interval since the last upload has passed.
  void onStoreChanged(AppStore store) {
    if (autoMode != DriveAutoBackupMode.onChange || !isConnected) return;
    if (!driveAutoBackupDue(
      mode: autoMode,
      connected: isConnected,
      lastBackupAt: lastDriveBackupAt,
      now: DateTime.now(),
      currentFingerprint: drivePayloadFingerprint(store.exportJson()),
      lastBackedUpFingerprint: _lastFingerprint,
    )) {
      return;
    }
    var wait = onChangeDebounce;
    final last = lastDriveBackupAt;
    if (last != null) {
      final sinceLast = DateTime.now().difference(last);
      if (sinceLast < onChangeMinInterval) {
        final remaining = onChangeMinInterval - sinceLast;
        if (remaining > wait) wait = remaining;
      }
    }
    _debounce?.cancel();
    _debounce = Timer(wait, () => unawaited(maybeAutoBackup(store)));
  }

  Future<List<DriveBackupInfo>> listBackups() async {
    final api = await _api();
    final result = await api.files.list(
      spaces: 'appDataFolder',
      q: "name contains 'openquran-backup-' and trashed = false",
      orderBy: 'modifiedTime desc',
      pageSize: 20,
      $fields: 'files(id,name,modifiedTime,size)',
    );
    return [
      for (final f in result.files ?? const <drive.File>[])
        DriveBackupInfo(
          id: f.id ?? '',
          name: f.name ?? 'backup.json',
          modifiedAt: f.modifiedTime ?? DateTime.now(),
          sizeBytes: int.tryParse(f.size ?? '') ?? 0,
        ),
    ];
  }

  /// Download + decrypt + validate a Drive restore point. Nothing is
  /// applied here; the restore dialog previews and confirms first.
  Future<BackupFile> fetchBackup(String fileId) async {
    final api = await _api();
    final media = await api.files.get(
      fileId,
      downloadOptions: drive.DownloadOptions.fullMedia,
    ) as drive.Media;
    final bytes = await media.stream.fold<List<int>>(
      <int>[],
      (all, chunk) => all..addAll(chunk),
    );
    await SiaBackupStore.instance.load();
    return decodeDriveBackup(
      utf8.decode(bytes),
      key: SiaBackupStore.instance.encryptionKey,
    );
  }

  /// Record that a Drive restore was applied (merge or replace
  /// confirmed). Call only after the restore dialog reports the
  /// restore was applied — never on fetch, preview, or cancel.
  Future<void> markDriveRestoreApplied({DateTime? now}) async {
    lastDriveRestoreAt = now ?? DateTime.now();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _lastRestoreKey,
      lastDriveRestoreAt!.toIso8601String(),
    );
    notifyListeners();
  }

  Future<void> deleteBackup(String fileId) async {
    final api = await _api();
    await api.files.delete(fileId);
    notifyListeners();
  }
}
