import 'dart:async';
import 'dart:convert';

import 'package:extension_google_sign_in_as_googleapis_auth/extension_google_sign_in_as_googleapis_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:googleapis/drive/v3.dart' as drive;
import 'package:shared_preferences/shared_preferences.dart';

import 'backup.dart';
import 'state.dart';

/// Google Drive backup using the least-privilege `drive.appdata` scope
/// and the hidden appDataFolder: the app can only see its own backup
/// files, never the user's other Drive files. Backups live in the
/// user's own Google Drive.
///
/// Requires the developer/self-hoster to create a Google Cloud project,
/// enable the Drive API and configure OAuth clients (see README).
/// No client secret is in the app; Android/iOS OAuth clients are
/// identified by package/bundle + signing certificate.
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
}

String backupFileName(DateTime now) {
  String two(int v) => v.toString().padLeft(2, '0');
  return 'openquran-backup-${now.year}${two(now.month)}${two(now.day)}'
      '-${two(now.hour)}${two(now.minute)}.json';
}

class DriveBackupService extends ChangeNotifier {
  DriveBackupService._();
  static final DriveBackupService instance = DriveBackupService._();

  static const String scope = 'https://www.googleapis.com/auth/drive.appdata';
  static const String _autoKey = 'openquran-drive-auto-backup';
  static const String _lastKey = 'openquran-drive-last-backup';

  final GoogleSignIn _signIn = GoogleSignIn(scopes: const [scope]);
  GoogleSignInAccount? _account;
  bool autoBackup = false;
  DateTime? lastDriveBackupAt;
  String? lastStatus;

  bool get isConnected => _account != null;
  String? get accountEmail => _account?.email;

  /// Drive sign-in is a mobile/desktop flow; on web the file export /
  /// import path (which reaches Drive in the browser) is the route.
  bool get isSupportedPlatform => !kIsWeb;

  Future<void> init() async {
    final prefs = await SharedPreferences.getInstance();
    autoBackup = prefs.getBool(_autoKey) ?? false;
    lastDriveBackupAt = DateTime.tryParse(prefs.getString(_lastKey) ?? '');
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
      throw StateError(
        'Google sign-in failed. If you are self-hosting, check the '
        'OAuth client setup in the README. ($e)',
      );
    }
    notifyListeners();
    return _account != null;
  }

  Future<void> disconnect() async {
    await _signIn.signOut();
    _account = null;
    lastStatus = null;
    notifyListeners();
  }

  Future<void> setAutoBackup(bool enabled) async {
    autoBackup = enabled;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_autoKey, enabled);
    notifyListeners();
  }

  Future<DriveBackupInfo> backupNow(AppStore store) async {
    final api = await _api();
    final backup = makeBackup(store.exportJson());
    final bytes = utf8.encode(backup.encode());
    final name = backupFileName(DateTime.now());
    final created = await api.files.create(
      drive.File()
        ..name = name
        ..parents = ['appDataFolder']
        ..mimeType = 'application/json'
        ..description =
            'OpenQuran Habit backup (schema ${backup.schemaVersion})',
      uploadMedia: drive.Media(
        Stream.value(bytes),
        bytes.length,
        contentType: 'application/json',
      ),
    );
    lastDriveBackupAt = DateTime.now();
    lastStatus = 'Backed up to Google Drive as $name';
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_lastKey, lastDriveBackupAt!.toIso8601String());
    store.markBackupDone();
    notifyListeners();
    return DriveBackupInfo(
      id: created.id ?? '',
      name: name,
      modifiedAt: lastDriveBackupAt!,
      sizeBytes: bytes.length,
    );
  }

  /// On app start: if connected, auto-backup is on, and the last Drive
  /// backup is over 24 hours old, back up quietly. Failures are silent
  /// (local data is never at risk) and surfaced in [lastStatus].
  Future<void> maybeAutoBackup(AppStore store) async {
    if (!autoBackup || !isConnected) return;
    final last = lastDriveBackupAt;
    if (last != null && DateTime.now().difference(last).inHours < 24) {
      return;
    }
    try {
      await backupNow(store);
    } catch (e) {
      lastStatus = 'Automatic Drive backup did not complete: $e';
      notifyListeners();
    }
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

  /// Download + validate a Drive restore point (checksum checked by
  /// [parseBackup] before anything is applied).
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
    return parseBackup(utf8.decode(bytes));
  }

  Future<void> deleteBackup(String fileId) async {
    final api = await _api();
    await api.files.delete(fileId);
    notifyListeners();
  }
}
