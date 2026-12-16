import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import 'backup.dart';
import 'backup_ui.dart';
import 'drive_backup.dart';
import 'sia_backup.dart';
import 'state.dart';

/// Settings section: client-side encrypted backup to Sia via an
/// S3-compatible gateway (s3d) or any S3-compatible storage.
///
/// Per-user private key: generated on this device, shown once,
/// exportable as a key file, never sent to the server. Restore
/// requires the user's own key.
class SiaBackupSection extends StatefulWidget {
  const SiaBackupSection({super.key, required this.store});
  final AppStore store;

  @override
  State<SiaBackupSection> createState() => _SiaBackupSectionState();
}

class _SiaBackupSectionState extends State<SiaBackupSection> {
  final _endpoint = TextEditingController();
  final _bucket = TextEditingController();
  final _region = TextEditingController();
  final _accessKey = TextEditingController();
  final _secretKey = TextEditingController();
  final _prefix = TextEditingController();
  bool _busy = false;
  bool _loaded = false;

  SiaBackupStore get sia => SiaBackupStore.instance;
  AppStore get store => widget.store;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    await sia.load();
    if (!mounted) return;
    setState(() {
      _endpoint.text = sia.settings.endpoint;
      _bucket.text = sia.settings.bucket;
      _region.text = sia.settings.region;
      _accessKey.text = sia.settings.accessKey;
      _secretKey.text = sia.settings.secretKey;
      _prefix.text = sia.settings.prefix;
      _loaded = true;
    });
  }

  @override
  void dispose() {
    for (final c in [
      _endpoint,
      _bucket,
      _region,
      _accessKey,
      _secretKey,
      _prefix,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  void _snack(String message) {
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
    }
  }

  Future<void> _run(Future<void> Function() action) async {
    setState(() => _busy = true);
    try {
      await action();
    } on BackupException catch (e) {
      _snack(e.message);
    } catch (e) {
      _snack('$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  S3Settings _settingsFromFields() => S3Settings(
        endpoint: _endpoint.text.trim(),
        bucket: _bucket.text.trim(),
        region: _region.text.trim().isEmpty ? 'us-east-1' : _region.text.trim(),
        accessKey: _accessKey.text.trim(),
        secretKey: _secretKey.text.trim(),
        prefix: _prefix.text.trim(),
      );

  Future<void> _saveSettings() async {
    await sia.saveSettings(_settingsFromFields());
    _snack('Storage settings saved on this device.');
    if (mounted) setState(() {});
  }

  /// Generate a new private key, show it once, and offer the key
  /// file. Replacing a key orphans backups made with the old one
  /// unless its key file was saved, so confirm first.
  Future<void> _generateKey() async {
    if (sia.encryptionKey != null) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Replace your encryption key?'),
          content: Text(
            'Backups encrypted with your current key '
            '(id ${backupKeyId(sia.encryptionKey!)}) will need that '
            'key file to restore. Only continue if you saved it, or '
            'you no longer need those backups.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Keep current key'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Generate new key'),
            ),
          ],
        ),
      );
      if (ok != true) return;
    }
    final key = generateBackupKey();
    await sia.saveEncryptionKey(key);
    if (!mounted) return;
    setState(() {});
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        title: const Text('Your private backup key'),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'This key is yours alone. It is never sent to the '
                'server and nobody can recover it for you. Save the '
                'key file somewhere safe, separate from your '
                'backups. Without it, encrypted backups cannot be '
                'restored. This is the only time it is shown in '
                'full here.',
              ),
              const SizedBox(height: 12),
              SelectableText(
                base64Encode(key),
                style: const TextStyle(fontFamily: 'monospace'),
              ),
              const SizedBox(height: 8),
              Text('Key id: ${backupKeyId(key)}'),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () async {
              await Clipboard.setData(
                ClipboardData(text: base64Encode(key)),
              );
              _snack('Key copied. Store it somewhere safe.');
            },
            child: const Text('Copy key'),
          ),
          FilledButton.icon(
            onPressed: () => Share.shareXFiles(
              [
                XFile.fromData(
                  utf8.encode(encodeBackupKeyFile(key)),
                  name: 'openquran-backup-key-${backupKeyId(key)}.json',
                  mimeType: 'application/json',
                ),
              ],
              subject: 'OpenQuran private backup key',
              text: 'My private OpenQuran backup key. Keep it safe '
                  'and separate from my backups.',
            ),
            icon: const Icon(Icons.key_outlined),
            label: const Text('Save key file'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('I saved it'),
          ),
        ],
      ),
    );
  }

  Future<void> _exportKeyFile() async {
    final key = sia.encryptionKey;
    if (key == null) return;
    await Share.shareXFiles(
      [
        XFile.fromData(
          utf8.encode(encodeBackupKeyFile(key)),
          name: 'openquran-backup-key-${backupKeyId(key)}.json',
          mimeType: 'application/json',
        ),
      ],
      subject: 'OpenQuran private backup key',
      text: 'My private OpenQuran backup key. Keep it safe and '
          'separate from my backups.',
    );
  }

  Future<void> _importKey() async {
    final controller = TextEditingController();
    final pasted = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Use an existing backup key'),
        content: TextField(
          controller: controller,
          maxLines: 5,
          decoration: const InputDecoration(
            hintText: 'Paste your key file contents, or the key itself…',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () async {
              final picked = await FilePicker.platform.pickFiles(
                type: FileType.custom,
                allowedExtensions: ['json'],
                withData: true,
              );
              final bytes = picked?.files.single.bytes;
              if (bytes != null && context.mounted) {
                Navigator.pop(context, utf8.decode(bytes));
              }
            },
            child: const Text('Pick key file…'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, controller.text),
            child: const Text('Use this key'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (pasted == null || pasted.trim().isEmpty) return;
    final key = parseBackupKey(pasted);
    await sia.saveEncryptionKey(key);
    if (mounted) setState(() {});
    _snack('Backup key saved on this device (id ${backupKeyId(key)}).');
  }

  String _objectName() {
    final base = backupFileName(DateTime.now()).replaceAll('.json', '');
    return '${sia.settings.normalizedPrefix}$base.enc.json';
  }

  Future<void> _upload() async {
    await _saveSettings();
    final key = sia.encryptionKey;
    if (key == null) {
      _snack('Generate or import your private backup key first.');
      return;
    }
    if (!sia.settings.isConfigured) {
      _snack('Enter endpoint, bucket, access key and secret first.');
      return;
    }
    final envelope = encryptBackup(store.exportJson(), key: key);
    final objectKey = _objectName();
    await S3BackupClient(sia.settings)
        .putObject(objectKey, utf8.encode(envelope));
    store.markBackupDone();
    _snack('Encrypted backup uploaded: $objectKey');
  }

  Future<void> _exportEncryptedFile() async {
    final key = sia.encryptionKey;
    if (key == null) {
      _snack('Generate or import your private backup key first.');
      return;
    }
    final envelope = encryptBackup(store.exportJson(), key: key);
    final name =
        '${backupFileName(DateTime.now()).replaceAll('.json', '')}.enc.json';
    await Share.shareXFiles(
      [
        XFile.fromData(
          utf8.encode(envelope),
          name: name,
          mimeType: 'application/json',
        ),
      ],
      subject: 'OpenQuran encrypted backup',
      text: 'My encrypted OpenQuran backup ($name). It can only be '
          'opened with my private backup key.',
    );
    store.markBackupDone();
  }

  Future<void> _restoreFromStorage() async {
    await _saveSettings();
    final key = sia.encryptionKey;
    if (key == null) {
      _snack('Import your private backup key first — restore needs it.');
      return;
    }
    if (!sia.settings.isConfigured) {
      _snack('Enter endpoint, bucket, access key and secret first.');
      return;
    }
    final client = S3BackupClient(sia.settings);
    final objects = (await client.listObjects())
        .where((o) => o.key.endsWith('.enc.json'))
        .toList();
    if (!mounted) return;
    if (objects.isEmpty) {
      _snack('No encrypted backups found under that prefix.');
      return;
    }
    final chosen = await showModalBottomSheet<S3ObjectInfo>(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const ListTile(title: Text('Encrypted backups (newest first)')),
            for (final object in objects.take(20))
              ListTile(
                leading: const Icon(Icons.lock_outline),
                title: Text(object.key),
                subtitle: Text(
                  [
                    if (object.lastModified != null) object.lastModified!,
                    if (object.sizeBytes != null)
                      '${(object.sizeBytes! / 1024).toStringAsFixed(1)} KB',
                  ].join(' · '),
                ),
                onTap: () => Navigator.pop(context, object),
              ),
          ],
        ),
      ),
    );
    if (chosen == null || !mounted) return;
    final bytes = await client.getObject(chosen.key);
    final backup = decryptBackup(utf8.decode(bytes), key: key);
    if (!mounted) return;
    await showRestoreDialog(
      context,
      store,
      backup,
      source: 'encrypted backup · ${chosen.key}',
    );
  }

  Future<void> _restoreFromFile() async {
    final key = sia.encryptionKey;
    if (key == null) {
      _snack('Import your private backup key first — restore needs it.');
      return;
    }
    final picked = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['json'],
      withData: true,
    );
    final file = picked?.files.single;
    if (file == null || file.bytes == null) return;
    final backup = decryptBackup(utf8.decode(file.bytes!), key: key);
    if (!mounted) return;
    await showRestoreDialog(
      context,
      store,
      backup,
      source: 'encrypted file · ${file.name}',
    );
  }

  @override
  Widget build(BuildContext context) {
    final key = sia.encryptionKey;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Encrypted backup (Sia / S3)',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            const Text(
              'Back up encrypted with your own private key '
              '(ChaCha20-Poly1305) to Sia through an S3-compatible '
              'gateway (self-hosted s3d), or any S3-compatible '
              'storage. The server only ever sees ciphertext.\n\n'
              'Honest limits: there is no Dart SDK for Sia, so this '
              'app cannot use the hosted Sia Storage app directly — '
              'you need an s3d (or other S3) endpoint, bucket and '
              'access keys. Your key is generated on this device, '
              'never shared or sent anywhere, and restore requires '
              'your own key file. Lose the key and the backup '
              'cannot be recovered — by anyone.',
            ),
            const SizedBox(height: 12),
            Text(
              !_loaded
                  ? 'Loading…'
                  : key == null
                      ? 'Private key: none yet'
                      : 'Private key on this device: id ${backupKeyId(key)}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.icon(
                  onPressed: _busy ? null : () => _run(_generateKey),
                  icon: const Icon(Icons.key_outlined),
                  label: Text(
                    key == null ? 'Generate my key' : 'Generate new key',
                  ),
                ),
                OutlinedButton.icon(
                  onPressed:
                      _busy || key == null ? null : () => _run(_exportKeyFile),
                  icon: const Icon(Icons.save_alt),
                  label: const Text('Export key file'),
                ),
                OutlinedButton.icon(
                  onPressed: _busy ? null : () => _run(_importKey),
                  icon: const Icon(Icons.file_open_outlined),
                  label: const Text('Import key…'),
                ),
                if (key != null)
                  TextButton(
                    onPressed: _busy
                        ? null
                        : () => _run(() async {
                              await sia.saveEncryptionKey(null);
                              if (mounted) setState(() {});
                              _snack(
                                'Key removed from this device. '
                                'Restore will need your key file.',
                              );
                            }),
                    child: const Text('Forget key on this device'),
                  ),
              ],
            ),
            const Divider(height: 32),
            TextField(
              controller: _endpoint,
              keyboardType: TextInputType.url,
              decoration: const InputDecoration(
                labelText: 'S3 endpoint (s3d gateway)',
                hintText: 'https://s3d.example.com',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _bucket,
              decoration: const InputDecoration(
                labelText: 'Bucket',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _prefix,
              decoration: const InputDecoration(
                labelText: 'Prefix (your own folder)',
                hintText: 'openquran/',
                helperText: 'Each user should have their own prefix '
                    'and their own access keys + encryption key.',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _region,
              decoration: const InputDecoration(
                labelText: 'Region',
                hintText: 'us-east-1',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _accessKey,
              decoration: const InputDecoration(
                labelText: 'Access key',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _secretKey,
              obscureText: true,
              decoration: const InputDecoration(
                labelText: 'Secret key',
                helperText: 'Stored only on this device, never in '
                    'backups. Scope it to your bucket/prefix.',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  onPressed: _busy ? null : () => _run(_saveSettings),
                  icon: const Icon(Icons.save_outlined),
                  label: const Text('Save storage settings'),
                ),
                FilledButton.icon(
                  onPressed: _busy ? null : () => _run(_upload),
                  icon: const Icon(Icons.cloud_upload_outlined),
                  label: const Text('Upload encrypted backup'),
                ),
                OutlinedButton.icon(
                  onPressed: _busy ? null : () => _run(_restoreFromStorage),
                  icon: const Icon(Icons.cloud_download_outlined),
                  label: const Text('Restore from storage…'),
                ),
                OutlinedButton.icon(
                  onPressed: _busy ? null : () => _run(_exportEncryptedFile),
                  icon: const Icon(Icons.lock_outline),
                  label: const Text('Export encrypted file'),
                ),
                OutlinedButton.icon(
                  onPressed: _busy ? null : () => _run(_restoreFromFile),
                  icon: const Icon(Icons.lock_open_outlined),
                  label: const Text('Restore encrypted file…'),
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
