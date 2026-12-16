import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import 'backup.dart';
import 'omni_queue.dart';

/// Settings section: one-way OpenQuran -> Omni-Core reading queue.
/// Offline-first; export/share JSON always works, sync only when the
/// user configured a server URL + scoped token.
class OmniSection extends StatefulWidget {
  const OmniSection({super.key});

  @override
  State<OmniSection> createState() => _OmniSectionState();
}

class _OmniSectionState extends State<OmniSection> {
  final _url = TextEditingController();
  final _token = TextEditingController();
  bool _busy = false;
  bool _loaded = false;

  OmniService get omni => OmniService.instance;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    await omni.load();
    if (!mounted) return;
    setState(() {
      _url.text = omni.settings.serverUrl;
      _token.text = omni.settings.token;
      _loaded = true;
    });
  }

  @override
  void dispose() {
    _url.dispose();
    _token.dispose();
    super.dispose();
  }

  void _snack(String message) {
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
    }
  }

  Future<void> _saveSettings() async {
    await omni.saveSettings(
      OmniSettings(serverUrl: _url.text.trim(), token: _token.text.trim()),
    );
    _snack('Omni settings saved on this device.');
    if (mounted) setState(() {});
  }

  Future<void> _sync() async {
    await _saveSettings();
    setState(() => _busy = true);
    final result = await omni.syncNow(appVersion: kAppVersion);
    if (mounted) setState(() => _busy = false);
    _snack(result.message);
  }

  Future<void> _clearQueue() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Clear queued reading?'),
        content: const Text(
          'This deletes reading days waiting to be sent to Omni. '
          'Your OpenQuran progress itself is not affected.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Keep'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Clear queue'),
          ),
        ],
      ),
    );
    if (ok == true) {
      await omni.clearQueue();
      if (mounted) setState(() {});
      _snack('Omni queue cleared.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final pending = omni.queue.pending;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Omni-Core (one-way)',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            const Text(
              'Regular reading (date, minutes, ayahs, pages, surah '
              'range) is queued on this device for Omni-Core. Free '
              'reading is never queued. Nothing leaves the device '
              'until you export the JSON or sync to your own Omni '
              'server with a scoped token. OpenQuran never reads '
              'anything back from Omni.',
            ),
            const SizedBox(height: 8),
            Text(
              !_loaded
                  ? 'Loading queue…'
                  : pending.isEmpty
                      ? 'Queue: empty'
                      : 'Queue: ${pending.length} day(s) waiting — '
                          '${pending.map((e) => '${e.date}: ${e.ayahs} ayahs, '
                              '${e.minutes} min').join(' · ')}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            if (omni.lastStatus != null)
              Text(
                omni.lastStatus!,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  onPressed: pending.isEmpty
                      ? null
                      : () => Share.share(
                            omni.queue.payloadJson(appVersion: kAppVersion),
                            subject: 'OpenQuran reading for Omni',
                          ),
                  icon: const Icon(Icons.share),
                  label: const Text('Export / share JSON'),
                ),
                OutlinedButton.icon(
                  onPressed: pending.isEmpty
                      ? null
                      : () async {
                          await Clipboard.setData(
                            ClipboardData(
                              text: omni.queue
                                  .payloadJson(appVersion: kAppVersion),
                            ),
                          );
                          _snack('Omni JSON copied to clipboard.');
                        },
                  icon: const Icon(Icons.copy),
                  label: const Text('Copy JSON'),
                ),
                if (pending.isNotEmpty)
                  TextButton(
                    onPressed: _busy ? null : _clearQueue,
                    child: const Text('Clear queue'),
                  ),
              ],
            ),
            const Divider(height: 32),
            TextField(
              controller: _url,
              keyboardType: TextInputType.url,
              decoration: const InputDecoration(
                labelText: 'Omni server URL',
                hintText: 'https://omni.example.com',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _token,
              obscureText: true,
              decoration: const InputDecoration(
                labelText: 'Scoped Omni token',
                helperText: 'Use a scoped, revocable token, not your '
                    'main token. Stored only on this device and never '
                    'included in backups.',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  onPressed: _busy ? null : _saveSettings,
                  icon: const Icon(Icons.save_outlined),
                  label: const Text('Save Omni settings'),
                ),
                FilledButton.icon(
                  onPressed: _busy ? null : _sync,
                  icon: const Icon(Icons.sync),
                  label: const Text('Sync to Omni now'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            const Text(
              'When a server and token are saved, the app also tries '
              'to sync the queue on start. If Omni is unreachable, '
              'the queue stays on the device for the next try.',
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
