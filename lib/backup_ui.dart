import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

import 'backend.dart';
import 'backup.dart';
import 'drive_backup.dart';
import 'sia_backup.dart';
import 'state.dart';

/// Shared restore flow: preview summary, Replace vs Merge choice,
/// pre-restore safety snapshot, then apply. Nothing is changed until
/// the user confirms, and a failed validation never wipes data.
Future<bool> showRestoreDialog(
  BuildContext context,
  AppStore store,
  BackupFile backup, {
  required String source,
}) async {
  final mode = await showDialog<RestoreMode>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Restore this backup?'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('From: $source'),
          const SizedBox(height: 8),
          Text(backup.summary.describe()),
          const SizedBox(height: 12),
          const Text(
            'Merge keeps the best of both: progress is combined and '
            'never reduced, and this device\'s settings stay as they are.\n\n'
            'Replace swaps everything for the backup, exactly as it was.\n\n'
            'Either way, a safety snapshot of your current data is kept '
            'on this device so you can undo.',
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        OutlinedButton(
          onPressed: () => Navigator.pop(context, RestoreMode.replace),
          child: const Text('Replace'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, RestoreMode.merge),
          child: const Text('Merge (recommended)'),
        ),
      ],
    ),
  );
  if (mode == null) return false;
  await store.saveSafetySnapshot();
  try {
    final payload = mode == RestoreMode.replace
        ? backup.payload
        : mergePayloads(store.exportJson(), backup.payload);
    // Atomic: a malformed payload throws before anything changes.
    store.importJson(payload);
  } catch (_) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'That backup could not be restored. '
            'Your current data was not changed.',
          ),
        ),
      );
    }
    return false;
  }
  if (context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          mode == RestoreMode.merge
              ? 'Backup merged. Your progress was combined, not reduced.'
              : 'Backup restored.',
        ),
      ),
    );
  }
  return true;
}

String _sizeLabel(int bytes) => bytes < 1024
    ? '$bytes B'
    : bytes < 1024 * 1024
        ? '${(bytes / 1024).toStringAsFixed(1)} KB'
        : '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';

class BackupRestoreSection extends StatefulWidget {
  const BackupRestoreSection({super.key, required this.store});
  final AppStore store;

  @override
  State<BackupRestoreSection> createState() => _BackupRestoreSectionState();
}

class _BackupRestoreSectionState extends State<BackupRestoreSection> {
  bool _busy = false;
  bool _hasSnapshot = false;

  AppStore get store => widget.store;

  void _showSnack(String message) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(message)),
      );
    }
  }

  BackendService get backend => BackendService.instance;
  DriveBackupService get drive => DriveBackupService.instance;

  @override
  void initState() {
    super.initState();
    _refreshSnapshot();
    // Rebuild when Drive connection/mode or the encryption key
    // changes (the key is managed in the section below).
    drive.addListener(_refresh);
    SiaBackupStore.instance.addListener(_refresh);
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    drive.removeListener(_refresh);
    SiaBackupStore.instance.removeListener(_refresh);
    super.dispose();
  }

  Future<void> _refreshSnapshot() async {
    final has = await store.hasSafetySnapshot;
    if (mounted) setState(() => _hasSnapshot = has);
  }

  Future<void> _run(Future<void> Function() action) async {
    setState(() => _busy = true);
    try {
      await action();
    } on BackupException catch (e) {
      _showSnack(e.message);
    } catch (e) {
      _showSnack('$e');
    } finally {
      if (mounted) setState(() => _busy = false);
      await _refreshSnapshot();
    }
  }

  Future<void> _exportFile() async {
    final backup = makeBackup(store.exportJson());
    final name = backupFileName(DateTime.now());
    await Share.shareXFiles(
      [
        XFile.fromData(
          utf8.encode(backup.encode()),
          name: name,
          mimeType: 'application/json',
        ),
      ],
      subject: 'OpenQuran Habit backup',
      text: 'My OpenQuran Habit backup ($name). '
          'Keep it somewhere safe — it contains my progress and notes.',
    );
    store.markBackupDone();
  }

  Future<void> _importFile() async {
    final picked = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['json'],
      withData: true,
    );
    final file = picked?.files.single;
    if (file == null || file.bytes == null) return; // user cancelled
    final backup = parseBackup(utf8.decode(file.bytes!));
    if (!mounted) return;
    await showRestoreDialog(context, store, backup, source: file.name);
  }

  Future<void> _cloudBackups() async {
    final backups = await backend.listCloudBackups();
    if (!mounted) return;
    if (backups.isEmpty) {
      _showSnack('No cloud restore points yet.');
      return;
    }
    final chosen = await showModalBottomSheet<CloudBackupInfo>(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const ListTile(
                title: Text('Cloud restore points (newest 10 kept)')),
            for (final b in backups)
              ListTile(
                leading: const Icon(Icons.cloud_outlined),
                title: Text(b.label),
                subtitle: Text(
                  '${dayKey(b.createdAt)} · ${_sizeLabel(b.sizeBytes)}',
                ),
                trailing: IconButton(
                  tooltip: 'Delete restore point',
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () async {
                    await backend.deleteCloudBackup(b.id);
                    if (context.mounted) Navigator.pop(context);
                    _showSnack('Restore point deleted.');
                  },
                ),
                onTap: () => Navigator.pop(context, b),
              ),
          ],
        ),
      ),
    );
    if (chosen == null || !mounted) return;
    final backup = await backend.fetchCloudBackup(chosen.id);
    if (!mounted) return;
    await showRestoreDialog(
      context,
      store,
      backup,
      source: 'cloud backup · ${chosen.label}',
    );
  }

  Future<void> _driveBackups() async {
    final backups = await drive.listBackups();
    if (!mounted) return;
    if (backups.isEmpty) {
      _showSnack('No Google Drive restore points yet.');
      return;
    }
    final chosen = await showModalBottomSheet<DriveBackupInfo>(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const ListTile(
              title: Text('Google Drive restore points (app folder)'),
            ),
            for (final b in backups)
              ListTile(
                leading: Icon(
                  b.encrypted ? Icons.lock_outline : Icons.lock_open_outlined,
                ),
                title: Text(b.name),
                subtitle: Text(
                  '${b.encrypted ? 'Encrypted' : 'Old unencrypted backup'}'
                  ' · ${dayKey(b.modifiedAt)}'
                  ' · ${_sizeLabel(b.sizeBytes)}',
                ),
                trailing: IconButton(
                  tooltip: 'Delete restore point',
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () async {
                    await drive.deleteBackup(b.id);
                    if (context.mounted) Navigator.pop(context);
                    _showSnack('Restore point deleted.');
                  },
                ),
                onTap: () => Navigator.pop(context, b),
              ),
          ],
        ),
      ),
    );
    if (chosen == null || !mounted) return;
    final backup = await drive.fetchBackup(chosen.id);
    if (!mounted) return;
    final applied = await showRestoreDialog(
      context,
      store,
      backup,
      source: 'Google Drive · ${chosen.name}',
    );
    // Only an applied restore counts — fetching or cancelling doesn't.
    if (applied) await drive.markDriveRestoreApplied();
  }

  @override
  Widget build(BuildContext context) {
    final last = DateTime.tryParse(store.lastBackupAt ?? '');
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Backup & restore',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            const Text(
              'Your progress, bookmarks, notes and settings in one '
              'versioned backup file. Save it anywhere — Google Drive, '
              'OneDrive, Dropbox, iCloud Files, Nextcloud — and restore '
              'it on any device or install. A backup contains your '
              'notes, so keep the file somewhere private.',
            ),
            const SizedBox(height: 8),
            Text(
              last == null
                  ? 'Last backup: never'
                  : 'Last backup: ${dayKey(last)}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            if (store.backupDue) ...[
              const SizedBox(height: 8),
              MaterialBanner(
                content: const Text(
                  'It has been a while since your last backup. '
                  'A quick backup keeps your streak safe if you change phones.',
                ),
                actions: [
                  TextButton(
                    onPressed: store.dismissBackupReminder,
                    child: const Text('Later'),
                  ),
                  FilledButton(
                    onPressed: _busy ? null : () => _run(_exportFile),
                    child: const Text('Back up now'),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.icon(
                  onPressed: _busy ? null : () => _run(_exportFile),
                  icon: const Icon(Icons.save_alt),
                  label: const Text('Export backup file'),
                ),
                OutlinedButton.icon(
                  onPressed: _busy ? null : () => _run(_importFile),
                  icon: const Icon(Icons.file_open_outlined),
                  label: const Text('Restore from file…'),
                ),
                if (_hasSnapshot)
                  OutlinedButton.icon(
                    onPressed: _busy
                        ? null
                        : () => _run(() async {
                              final ok = await store.restoreSafetySnapshot();
                              if (mounted) {
                                _showSnack(
                                  ok
                                      ? 'Undone — back to before the restore.'
                                      : 'No safety snapshot found.',
                                );
                              }
                            }),
                    icon: const Icon(Icons.undo),
                    label: const Text('Undo last restore'),
                  ),
              ],
            ),
            const Divider(height: 32),
            Text(
              'Google Drive (encrypted)',
              style: Theme.of(context).textTheme.titleSmall,
            ),
            const SizedBox(height: 6),
            const Text(
              'Backups are encrypted on this device with your own '
              'private key (the same key as Encrypted backup below) '
              'before upload to your Drive app folder. The app can '
              'only see its own backup files, and Drive only ever '
              'sees ciphertext. Restore needs your key file.',
            ),
            const SizedBox(height: 6),
            Text(
              SiaBackupStore.instance.encryptionKey == null
                  ? 'Private key: none yet — generate or import one in '
                      'Encrypted backup (Sia / S3) below before backing '
                      'up to or restoring from Drive.'
                  : 'Private key on this device: id '
                      '${backupKeyId(SiaBackupStore.instance.encryptionKey!)}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 8),
            if (!drive.isSupportedPlatform)
              const Text(
                'In the Android/iOS app you can connect Google Drive '
                '(app folder only — the app never sees your other files). '
                'Here, export a backup file and save it to Drive instead.',
              )
            else if (!drive.isConnected) ...[
              const Text(
                'Connect your Google account to back up to your own '
                'Drive. Sign-in needs the developer Google Cloud '
                'OAuth setup (docs/GOOGLE_DRIVE_SETUP.md); until that '
                'is done for this build, Connect will fail with a '
                'setup message and nothing is uploaded.',
              ),
              if (drive.lastStatus != null) ...[
                const SizedBox(height: 6),
                Text(drive.lastStatus!),
              ],
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: _busy
                    ? null
                    : () => _run(() async {
                          try {
                            final ok = await drive.connect();
                            if (context.mounted && ok) {
                              _showSnack(
                                'Connected as ${drive.accountEmail}',
                              );
                            }
                          } on StateError catch (e) {
                            if (!context.mounted) return;
                            await showDialog<void>(
                              context: context,
                              builder: (context) => AlertDialog(
                                title: const Text(
                                  'Google Drive not connected',
                                ),
                                content: SingleChildScrollView(
                                  child: Text(e.message),
                                ),
                                actions: [
                                  FilledButton(
                                    onPressed: () => Navigator.pop(context),
                                    child: const Text('OK'),
                                  ),
                                ],
                              ),
                            );
                          }
                        }),
                icon: const Icon(Icons.add_to_drive_outlined),
                label: const Text('Connect Google Drive'),
              ),
            ] else ...[
              Text('Connected as ${drive.accountEmail}'),
              if (drive.lastStatus != null) Text(drive.lastStatus!),
              const SizedBox(height: 8),
              Text(
                'Automatic Drive backup',
                style: Theme.of(context).textTheme.bodyMedium,
              ),
              SegmentedButton<DriveAutoBackupMode>(
                segments: const [
                  ButtonSegment(
                    value: DriveAutoBackupMode.off,
                    label: Text('Off'),
                  ),
                  ButtonSegment(
                    value: DriveAutoBackupMode.daily,
                    label: Text('Daily'),
                  ),
                  ButtonSegment(
                    value: DriveAutoBackupMode.onChange,
                    label: Text('On change'),
                  ),
                ],
                selected: {drive.autoMode},
                onSelectionChanged: (selection) =>
                    drive.setAutoMode(selection.single, store: store),
              ),
              const SizedBox(height: 6),
              Text(
                switch (drive.autoMode) {
                  DriveAutoBackupMode.off =>
                    'Only when you tap Back up to Drive now.',
                  DriveAutoBackupMode.daily =>
                    'On app start, if the last Drive backup is over '
                        'a day old.',
                  DriveAutoBackupMode.onChange =>
                    'After your data changes and settles (debounced, '
                        'at most every 10 minutes).',
                },
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  FilledButton.icon(
                    onPressed: _busy
                        ? null
                        : () => _run(() async {
                              await drive.backupNow(store);
                              _showSnack(
                                'Encrypted backup uploaded to Google Drive.',
                              );
                            }),
                    icon: const Icon(Icons.cloud_upload_outlined),
                    label: const Text('Back up to Drive now'),
                  ),
                  OutlinedButton.icon(
                    onPressed: _busy ? null : () => _run(_driveBackups),
                    icon: const Icon(Icons.cloud_download_outlined),
                    label: const Text('Restore from Drive…'),
                  ),
                  TextButton(
                    onPressed: _busy
                        ? null
                        : () => _run(() async {
                              await drive.disconnect();
                            }),
                    child: const Text('Disconnect'),
                  ),
                  Text(
                    driveSyncStatusLabel(
                      lastBackupAt: drive.lastDriveBackupAt,
                      lastRestoreAt: drive.lastDriveRestoreAt,
                    ),
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ],
            const Divider(height: 32),
            Text(
              'Cloud account backup',
              style: Theme.of(context).textTheme.titleSmall,
            ),
            const SizedBox(height: 6),
            if (!backend.isConfigured)
              const Text(
                'Online account sync is not configured in this build. '
                'Local file and Google Drive backup above work without it.',
              )
            else if (!backend.isSignedIn)
              const Text(
                'Sign in under Account below to keep cloud restore '
                'points with your account (newest 10 kept).',
              )
            else
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  FilledButton.icon(
                    onPressed: _busy
                        ? null
                        : () => _run(() async {
                              await backend.backupToCloud(store);
                              _showSnack('Cloud backup saved.');
                            }),
                    icon: const Icon(Icons.cloud_upload_outlined),
                    label: const Text('Back up now to cloud'),
                  ),
                  OutlinedButton.icon(
                    onPressed: _busy ? null : () => _run(_cloudBackups),
                    icon: const Icon(Icons.cloud_download_outlined),
                    label: const Text('Restore from cloud…'),
                  ),
                ],
              ),
            if (_busy) ...[
              const SizedBox(height: 12),
              const LinearProgressIndicator(),
            ],
          ],
        ),
      ),
    );
  }
}

/// Account section: optional email/password account for sync,
/// circles/leaderboards and cloud backups. No forced account.
class AccountSection extends StatefulWidget {
  const AccountSection({super.key, required this.store});
  final AppStore store;

  @override
  State<AccountSection> createState() => _AccountSectionState();
}

class _AccountSectionState extends State<AccountSection> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _name = TextEditingController();
  bool _busy = false;
  bool _signUpMode = false;

  BackendService get backend => BackendService.instance;

  void _showSnack(String message) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(message)),
      );
    }
  }

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _name.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() action) async {
    setState(() => _busy = true);
    try {
      await action();
    } catch (e) {
      _showSnack('$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Account', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            if (!backend.isConfigured)
              const Text(
                'Online sync is not configured in this build, so there '
                'is no account to create. Everything works on this '
                'device, and backup files / Google Drive above still '
                'protect your progress. Self-hosters: see '
                'supabase/README.md to enable accounts and leaderboards.',
              )
            else if (!backend.isSignedIn) ...[
              const Text(
                'Optional: sign in to sync progress, join circle '
                'leaderboards and keep cloud backups. Reading never '
                'requires an account.',
              ),
              const SizedBox(height: 12),
              if (_signUpMode) ...[
                TextField(
                  controller: _name,
                  decoration: const InputDecoration(
                    labelText: 'Display name (shown on leaderboards)',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),
              ],
              TextField(
                controller: _email,
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(
                  labelText: 'Email',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _password,
                obscureText: true,
                decoration: const InputDecoration(
                  labelText: 'Password',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              FilledButton(
                onPressed: _busy
                    ? null
                    : () => _run(() async {
                          if (_signUpMode) {
                            await backend.signUp(
                              email: _email.text,
                              password: _password.text,
                              name: _name.text,
                            );
                            if (mounted) {
                              _showSnack(
                                backend.isSignedIn
                                    ? 'Welcome! Your account is ready.'
                                    : 'Check your email to confirm your account, then sign in.',
                              );
                            }
                          } else {
                            await backend.signIn(
                              email: _email.text,
                              password: _password.text,
                            );
                            _showSnack('Signed in.');
                          }
                        }),
                child: Text(_signUpMode ? 'Create account' : 'Sign in'),
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  TextButton(
                    onPressed: () => setState(() => _signUpMode = !_signUpMode),
                    child: Text(
                      _signUpMode
                          ? 'I already have an account'
                          : 'Create an account',
                    ),
                  ),
                  TextButton(
                    onPressed: _busy
                        ? null
                        : () => _run(() async {
                              await backend.resetPassword(_email.text);
                              if (mounted) {
                                _showSnack(
                                  'Password reset email sent (if that email has an account).',
                                );
                              }
                            }),
                    child: const Text('Forgot password'),
                  ),
                ],
              ),
            ] else ...[
              Text(
                'Signed in as ${backend.displayName ?? 'Reader'}'
                '${backend.userEmail == null ? '' : ' · ${backend.userEmail}'}',
              ),
              if (backend.lastSyncStatus != null) Text(backend.lastSyncStatus!),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  FilledButton.icon(
                    onPressed: _busy
                        ? null
                        : () => _run(() async {
                              final status = await backend.syncReadingDays(
                                widget.store,
                              );
                              _showSnack(status);
                            }),
                    icon: const Icon(Icons.sync),
                    label: const Text('Sync now'),
                  ),
                  OutlinedButton.icon(
                    onPressed: _busy
                        ? null
                        : () => _run(() async {
                              final controller = TextEditingController(
                                text: backend.displayName ?? '',
                              );
                              final name = await showDialog<String>(
                                context: context,
                                builder: (context) => AlertDialog(
                                  title: const Text('Display name'),
                                  content: TextField(
                                    controller: controller,
                                    decoration: const InputDecoration(
                                      border: OutlineInputBorder(),
                                    ),
                                  ),
                                  actions: [
                                    TextButton(
                                      onPressed: () => Navigator.pop(context),
                                      child: const Text('Cancel'),
                                    ),
                                    FilledButton(
                                      onPressed: () => Navigator.pop(
                                          context, controller.text),
                                      child: const Text('Save'),
                                    ),
                                  ],
                                ),
                              );
                              if (name != null && name.trim().isNotEmpty) {
                                await backend.updateDisplayName(name);
                              }
                            }),
                    icon: const Icon(Icons.badge_outlined),
                    label: const Text('Display name'),
                  ),
                  TextButton(
                    onPressed: _busy
                        ? null
                        : () => _run(() async {
                              await backend.signOut();
                              if (mounted) {
                                _showSnack(
                                  'Signed out. Your local progress stays on this device.',
                                );
                              }
                            }),
                    child: const Text('Sign out'),
                  ),
                ],
              ),
            ],
            if (_busy) ...[
              const SizedBox(height: 12),
              const LinearProgressIndicator(),
            ],
          ],
        ),
      ),
    );
  }
}
