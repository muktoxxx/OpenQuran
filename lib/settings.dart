import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import 'backup.dart';
import 'backup_ui.dart';
import 'notifications.dart';
import 'omni_queue.dart';
import 'omni_ui.dart';
import 'sia_backup.dart';
import 'sia_ui.dart';
import 'starting_point.dart';
import 'state.dart';
import 'theme.dart';
import 'updater.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key, required this.store});

  final AppStore store;

  Future<void> _pickReminderTime(BuildContext context) async {
    final parts = store.reminderTime.split(':');
    final initial = TimeOfDay(
      hour: int.tryParse(parts.first) ?? 7,
      minute: parts.length > 1 ? int.tryParse(parts[1]) ?? 0 : 0,
    );
    final picked = await showTimePicker(context: context, initialTime: initial);
    if (picked == null) return;
    final hhmm =
        '${picked.hour.toString().padLeft(2, '0')}:${picked.minute.toString().padLeft(2, '0')}';
    store.updateSettings(reminderTime: hhmm);
    if (store.remindersEnabled) {
      await ReminderService.instance.scheduleDaily(hhmm);
    }
  }

  Future<void> _toggleReminders(BuildContext context, bool enabled) async {
    if (enabled) {
      final granted = await ReminderService.instance.requestPermission();
      store.updateSettings(remindersEnabled: true);
      await ReminderService.instance.scheduleDaily(store.reminderTime);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              granted
                  ? 'Daily reminder set for ${store.reminderTime}.'
                  : 'Reminder saved for ${store.reminderTime}. '
                      'Allow notifications in system settings if it does not appear.',
            ),
          ),
        );
      }
    } else {
      store.updateSettings(remindersEnabled: false);
      await ReminderService.instance.cancel();
    }
  }

  Future<void> _export(BuildContext context) async {
    final json = const JsonEncoder.withIndent('  ').convert(store.exportJson());
    await Share.share(json, subject: 'OpenQuran Habit, my data');
  }

  Future<void> _copyExport(BuildContext context) async {
    final json = const JsonEncoder.withIndent('  ').convert(store.exportJson());
    await Clipboard.setData(ClipboardData(text: json));
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Your data JSON was copied to the clipboard.'),
        ),
      );
    }
  }

  Future<void> _import(BuildContext context) async {
    final controller = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Import data'),
        content: TextField(
          controller: controller,
          maxLines: 8,
          decoration: const InputDecoration(
            hintText: 'Paste your exported OpenQuran Habit JSON here…',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Import'),
          ),
        ],
      ),
    );
    if (ok == true && context.mounted) {
      try {
        final backup = parseBackup(controller.text);
        await showRestoreDialog(
          context,
          store,
          backup,
          source: 'pasted backup',
        );
      } on BackupException catch (e) {
        if (context.mounted) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(SnackBar(content: Text(e.message)));
        }
      } catch (_) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('That JSON could not be imported.')),
          );
        }
      }
    }
    controller.dispose();
  }

  Future<void> _reset(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Reset everything?'),
        content: const Text(
          'This deletes all local progress, bookmarks, notes, circle and '
          'settings on this device, plus the Omni queue/token and the '
          'encrypted-backup storage settings and private key saved here. '
          'Encrypted backups will then need your exported key file to '
          'restore. Export first if you want a backup.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Reset'),
          ),
        ],
      ),
    );
    if (ok == true) {
      await ReminderService.instance.cancel();
      await OmniService.instance.wipe();
      await SiaBackupStore.instance.wipe();
      await store.resetAll();
    }
  }

  @override
  Widget build(BuildContext context) {
    return ContentColumn(
      child: ListView(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 24),
      children: [
        Text('Settings', style: Theme.of(context).textTheme.headlineMedium),
        const SizedBox(height: 4),
        Text(
          'Reading, reminders, backup, and updates.',
          style: TextStyle(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 20),
        Text('Reading', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                DropdownButtonFormField<String>(
                  value: store.translation,
                  decoration: const InputDecoration(
                    labelText: 'Translation',
                    border: OutlineInputBorder(),
                  ),
                  items: [
                    for (final t in kTranslations)
                      DropdownMenuItem(value: t[0], child: Text(t[1])),
                  ],
                  onChanged: (v) {
                    if (v != null) store.updateSettings(translation: v);
                  },
                ),
                const SizedBox(height: 16),
                DropdownButtonFormField<String>(
                  value: store.reciter,
                  decoration: const InputDecoration(
                    labelText: 'Reciter',
                    border: OutlineInputBorder(),
                  ),
                  items: [
                    for (final r in kReciters)
                      DropdownMenuItem(value: r[0], child: Text(r[1])),
                  ],
                  onChanged: (v) {
                    if (v != null) store.updateSettings(reciter: v);
                  },
                ),
                const SizedBox(height: 8),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.bookmark_outline),
                  title: const Text('Regular reading starting point'),
                  subtitle: Text(
                    store.lastRead == null
                        ? 'Not set yet. Pick where regular reading '
                            'continues from.'
                        : 'Continue: ${store.lastRead!['name']} '
                            '${store.lastRead!['surah']}:'
                            '${store.lastRead!['ayah']}',
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => showStartingPointDialog(context, store),
                ),
                SwitchListTile(
                  title: const Text('Dark theme'),
                  value: store.darkTheme,
                  onChanged: (v) => store.updateSettings(darkTheme: v),
                ),
                SwitchListTile(
                  title: const Text('Transliteration'),
                  value: store.showTranslit,
                  onChanged: (v) => store.updateSettings(showTranslit: v),
                ),
                ListTile(
                  title: const Text('Reading text size (Arabic + translation)'),
                  subtitle: Slider(
                    value: store.fontSize,
                    min: 22,
                    max: 44,
                    divisions: 22,
                    label: store.fontSize.round().toString(),
                    onChanged: (v) => store.updateSettings(fontSize: v),
                  ),
                ),
                SwitchListTile(
                  title: const Text('Daily reminder'),
                  subtitle: Text('Every day at ${store.reminderTime}'),
                  value: store.remindersEnabled,
                  onChanged: (v) => _toggleReminders(context, v),
                ),
                ListTile(
                  title: const Text('Reminder time'),
                  trailing: Text(store.reminderTime),
                  onTap: () => _pickReminderTime(context),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 20),
        Text('Data and backup', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Your data',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 8),
                const Text(
                  'Local-first: progress lives on your device. The Arabic '
                  'Quran text is bundled in the app for offline reading: '
                  'Tanzil Project, Uthmani v1.1, verbatim '
                  '(https://tanzil.net, CC Attribution 3.0), see '
                  'VERIFICATION.md in the source repo for the ayah-by-ayah '
                  'verification. The Bengali translation (Rowwad '
                  'Translation Center v1.1.4, via QuranEnc.com, '
                  'https://quranenc.com/en/browse/bengali_rwwad) is '
                  'bundled unmodified for offline reading and is the '
                  'default. Other translations/transliteration come '
                  'from the free AlQuran Cloud API, audio from the Islamic '
                  'Network CDN, and mushaf page images from the '
                  'SakinaDevGroup CDN (Madani mushaf, KFGQPC). Check each '
                  'translation/image licence before redistributing them '
                  'commercially.',
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    OutlinedButton.icon(
                      onPressed: () => _export(context),
                      icon: const Icon(Icons.share),
                      label: const Text('Export (share JSON)'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () => _copyExport(context),
                      icon: const Icon(Icons.copy),
                      label: const Text('Copy export'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () => _import(context),
                      icon: const Icon(Icons.download),
                      label: const Text('Import JSON'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () => _reset(context),
                      icon: const Icon(Icons.delete_forever_outlined),
                      label: const Text('Reset everything'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        const UpdateSection(),
        const SizedBox(height: 12),
        BackupRestoreSection(store: store),
        const SizedBox(height: 12),
        SiaBackupSection(store: store),
        const SizedBox(height: 12),
        const OmniSection(),
        const SizedBox(height: 12),
        AccountSection(store: store),
        const SizedBox(height: 12),
        const Card(
          child: Padding(
            padding: EdgeInsets.all(16),
            child: Text(
              'OpenQuran Habit is an original open-source project. It is not '
              'affiliated with Quranly. No ads, no paywall, no analytics, '
              'no account required. Accounts, when configured, are optional.',
            ),
          ),
        ),
      ],
      ),
    );
  }
}
