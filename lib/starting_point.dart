import 'package:flutter/material.dart';

import 'quran_text.dart';
import 'state.dart';

/// "Set my starting point": choose the surah and ayah regular reading
/// continues from, for progress already made in another app or a
/// printed mushaf. Optionally counts everything before that point as
/// already read (total progress only, never today's goal or streak).
Future<bool> showStartingPointDialog(
  BuildContext context,
  AppStore store,
) async {
  final quran = await BundledQuran.load();
  if (!context.mounted) return false;
  final saved = await showDialog<bool>(
    context: context,
    builder: (_) => _StartingPointDialog(store: store, quran: quran),
  );
  return saved ?? false;
}

class _StartingPointDialog extends StatefulWidget {
  const _StartingPointDialog({required this.store, required this.quran});

  final AppStore store;
  final BundledQuran quran;

  @override
  State<_StartingPointDialog> createState() => _StartingPointDialogState();
}

class _StartingPointDialogState extends State<_StartingPointDialog> {
  late int _surah;
  late final TextEditingController _ayahController;
  bool _countPrevious = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    final last = widget.store.lastRead;
    _surah = ((last?['surah'] as num?)?.toInt() ?? 1).clamp(1, 114);
    _ayahController = TextEditingController(
      text: '${(last?['ayah'] as num?)?.toInt() ?? 1}',
    );
  }

  @override
  void dispose() {
    _ayahController.dispose();
    super.dispose();
  }

  SurahInfo get _info => widget.quran.surahInfo(_surah);

  void _save() {
    final ayah = int.tryParse(_ayahController.text.trim());
    if (ayah == null || ayah < 1 || ayah > _info.numberOfAyahs) {
      setState(
        () => _error =
            'Enter an ayah from 1 to ${_info.numberOfAyahs} for '
            '${_info.englishName}.',
      );
      return;
    }
    final added = widget.store.setStartingPoint(
      surah: _surah,
      ayah: ayah,
      name: _info.englishName,
      globalAyah: widget.quran.globalNumber(_surah, ayah),
      countPreviousAsRead: _countPrevious,
    );
    final messenger = ScaffoldMessenger.of(context);
    Navigator.of(context).pop(true);
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          added > 0
              ? 'Starting point set: ${_info.englishName} $_surah:$ayah. '
                  '$added earlier ayahs counted as read.'
              : 'Starting point set: ${_info.englishName} $_surah:$ayah. '
                  'Continue will open there.',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Set my starting point'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Already read part of the Quran in another app? '
              'Pick where you stopped and regular reading continues '
              'from there.',
            ),
            const SizedBox(height: 16),
            DropdownButtonFormField<int>(
              value: _surah,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Surah',
                border: OutlineInputBorder(),
              ),
              items: [
                for (final s in widget.quran.surahs)
                  DropdownMenuItem(
                    value: s.number,
                    child: Text(
                      '${s.number}. ${s.englishName} '
                      '(${s.numberOfAyahs} ayahs)',
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
              ],
              onChanged: (v) => setState(() {
                _surah = v ?? 1;
                _error = null;
                final ayah = int.tryParse(_ayahController.text.trim()) ?? 1;
                if (ayah > _info.numberOfAyahs) {
                  _ayahController.text = '${_info.numberOfAyahs}';
                }
              }),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _ayahController,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText: 'Ayah (1–${_info.numberOfAyahs})',
                border: const OutlineInputBorder(),
                errorText: _error,
              ),
              onChanged: (_) => setState(() => _error = null),
            ),
            const SizedBox(height: 8),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              value: _countPrevious,
              onChanged: (v) => setState(() => _countPrevious = v ?? true),
              title: const Text('Count ayahs before this as already read'),
              subtitle: const Text(
                'Adds to your total progress only. It does not change '
                "today's goal, streak, or hasanat.",
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _save,
          child: const Text('Continue from here'),
        ),
      ],
    );
  }
}
