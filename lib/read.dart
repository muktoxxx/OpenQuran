import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';
import 'package:share_plus/share_plus.dart';

import 'api.dart';
import 'bookmarks.dart';
import 'bookmarks_ui.dart';
import 'free_reading.dart';
import 'reading_position.dart';
import 'starting_point.dart';
import 'state.dart';
import 'theme.dart';

class ReadScreen extends StatefulWidget {
  const ReadScreen({
    super.key,
    required this.store,
    required this.api,
    this.freeMode = false,
  });

  final AppStore store;
  final QuranApi api;

  /// When true, opening a surah from this list is free reading.
  final bool freeMode;

  @override
  State<ReadScreen> createState() => _ReadScreenState();
}

class _ReadScreenState extends State<ReadScreen> {
  late Future<List<SurahMeta>> _surahs;
  String _query = '';

  @override
  void initState() {
    super.initState();
    _surahs = widget.api.fetchSurahs();
  }

  @override
  Widget build(BuildContext context) {
    return ContentColumn(
      child: Column(
        children: [
          if (!widget.freeMode)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Regular reading',
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                            const SizedBox(height: 4),
                            Text(
                              widget.store.lastRead == null
                                  ? 'Your place is saved automatically as '
                                      'you read. Already partway through '
                                      'in another app? Set your starting '
                                      'point.'
                                  : 'Continue: ${widget.store.lastRead!['name']} '
                                      '${widget.store.lastRead!['surah']}:'
                                      '${widget.store.lastRead!['ayah']}',
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          if (widget.store.lastRead != null)
                            FilledButton(
                              onPressed: () => Navigator.of(context).push(
                                MaterialPageRoute(
                                  builder: (_) => ReaderScreen(
                                    store: widget.store,
                                    api: widget.api,
                                    surah:
                                        (widget.store.lastRead!['surah'] as num)
                                            .toInt(),
                                    initialAyah:
                                        (widget.store.lastRead!['ayah'] as num)
                                            .toInt(),
                                  ),
                                ),
                              ),
                              child: const Text('Continue'),
                            ),
                          TextButton(
                            onPressed: () => showStartingPointDialog(
                              context,
                              widget.store,
                            ),
                            child: const Text('Set starting point'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
            child: Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () {
                      final pick = randomAyah(Random());
                      Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => ReaderScreen(
                            store: widget.store,
                            api: widget.api,
                            surah: pick.surah,
                            initialAyah: pick.ayah,
                            freeMode: true,
                          ),
                        ),
                      );
                    },
                    icon: const Icon(Icons.shuffle),
                    label: const Text('Random ayah'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () {
                      Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => ReaderScreen(
                            store: widget.store,
                            api: widget.api,
                            surah: randomSurah(Random()),
                            freeMode: true,
                          ),
                        ),
                      );
                    },
                    icon: const Icon(Icons.menu_book_outlined),
                    label: const Text('Random surah'),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: TextField(
              decoration: const InputDecoration(
                hintText: 'Search surah by name or number…',
                prefixIcon: Icon(Icons.search),
                border: OutlineInputBorder(),
              ),
              onChanged: (v) => setState(() => _query = v.toLowerCase()),
            ),
          ),
          Expanded(
            child: FutureBuilder<List<SurahMeta>>(
              future: _surahs,
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return _StateMessage(
                    icon: Icons.cloud_off_outlined,
                    title: 'Surahs could not load',
                    body: 'Check your connection, then try again. '
                        'Bundled Arabic and Bengali reading works offline '
                        'once a surah is open.',
                    actionLabel: 'Try again',
                    onAction: () =>
                        setState(() => _surahs = widget.api.fetchSurahs()),
                  );
                }
                if (!snapshot.hasData) {
                  return const _LoadingMessage('Loading surahs…');
                }
                final list = snapshot.data!
                    .where(
                      (s) =>
                          '${s.number} ${s.englishName} ${s.englishNameTranslation} ${s.name}'
                              .toLowerCase()
                              .contains(_query),
                    )
                    .toList();
                if (list.isEmpty) {
                  return _StateMessage(
                    icon: Icons.search_off_outlined,
                    title: 'No surah matches “$_query”',
                    body: 'Try a name like Al-Kahf, a meaning like The Cave, '
                        'or a number from 1 to 114.',
                    actionLabel: 'Clear search',
                    onAction: () => setState(() => _query = ''),
                  );
                }
                return ListView.separated(
                  padding: const EdgeInsets.only(bottom: 16),
                  separatorBuilder: (_, __) => const Divider(
                    indent: 72,
                    endIndent: 16,
                  ),
                  itemCount: list.length,
                  itemBuilder: (context, i) {
                    final s = list[i];
                    return ListTile(
                      leading: CircleAvatar(
                        backgroundColor:
                            Theme.of(context).colorScheme.primaryContainer,
                        foregroundColor:
                            Theme.of(context).colorScheme.onPrimaryContainer,
                        child: Text(
                          '${s.number}',
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                      title: Text(s.englishName),
                      subtitle: Text(
                        '${s.englishNameTranslation} · ${s.revelationType} · ${s.numberOfAyahs} ayahs',
                      ),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            s.name,
                            style: const TextStyle(fontSize: 18),
                          ),
                          IconButton(
                            tooltip: widget.store.isSurahBookmarked(s.number)
                                ? 'Remove surah bookmark'
                                : 'Bookmark surah',
                            icon: Icon(
                              widget.store.isSurahBookmarked(s.number)
                                  ? Icons.bookmark
                                  : Icons.bookmark_border,
                            ),
                            onPressed: () => widget.store.toggleBookmarkItem(
                              Bookmark.surah(
                                surah: s.number,
                                surahName: s.englishName,
                                arabic: s.name,
                              ),
                            ),
                          ),
                        ],
                      ),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => ReaderScreen(
                            store: widget.store,
                            api: widget.api,
                            surah: s.number,
                            freeMode: widget.freeMode,
                          ),
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class ReaderScreen extends StatefulWidget {
  const ReaderScreen({
    super.key,
    required this.store,
    required this.api,
    required this.surah,
    this.initialAyah = 1,
    this.freeMode = false,
  });

  final AppStore store;
  final QuranApi api;
  final int surah;
  final int initialAyah;

  /// Free reading: no progress writes (streak, goal, hasanat, last-read,
  /// reading time) unless the user explicitly taps "Continue from here".
  final bool freeMode;

  @override
  State<ReaderScreen> createState() => _ReaderScreenState();
}

class _ReaderScreenState extends State<ReaderScreen>
    with WidgetsBindingObserver {
  late Future<({SurahMeta meta, List<Ayah> ayahs})> _data;
  final AudioPlayer _player = AudioPlayer();
  final ScrollController _scroll = ScrollController();
  StreamSubscription<PlayerState>? _playerSub;
  Timer? _timer;
  Timer? _saveDebounce;
  List<Ayah> _ayahs = const [];
  SurahMeta? _meta;
  int? _playingGlobal;
  int _queueIndex = -1;
  bool _repeat = false;
  bool _scrolledToInitial = false;
  bool _initialRecordDone = false;

  /// Ayah cards by index, for measuring what is on screen.
  final Map<int, GlobalKey> _ayahKeys = {};

  /// Furthest ayah reached; Continue resumes here.
  late int _currentAyah = widget.initialAyah;

  /// Ayahs scrolled past this visit, counted as read on save.
  final Set<int> _passedGlobals = {};

  GlobalKey _keyFor(int index) =>
      _ayahKeys.putIfAbsent(index, () => GlobalKey());

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _data = widget.api.fetchSurah(widget.surah, widget.store.translation);
    _playerSub = _player.playerStateStream.listen((state) {
      if (state.processingState == ProcessingState.completed) {
        _onAyahFinished();
      }
    });
    if (!widget.freeMode) {
      _timer = Timer.periodic(const Duration(seconds: 5), (_) {
        widget.store.addReadingSeconds(5);
      });
      _scroll.addListener(_onScroll);
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Leaving the app mid-surah must not lose the place.
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive ||
        state == AppLifecycleState.hidden) {
      _recordVisiblePosition();
    }
  }

  void _onScroll() {
    _saveDebounce?.cancel();
    _saveDebounce = Timer(
      const Duration(milliseconds: 350),
      _recordVisiblePosition,
    );
  }

  /// Measure built cards: furthest reached is resume position and
  /// every ayah up to it counts read (status updates immediately).
  void _recordVisiblePosition() {
    if (widget.freeMode || _meta == null || !mounted) return;
    final screenHeight = MediaQuery.sizeOf(context).height;
    final extents = <AyahExtent>[];
    for (final entry in _ayahKeys.entries) {
      final ctx = entry.value.currentContext;
      if (ctx == null) continue;
      final box = ctx.findRenderObject() as RenderBox?;
      if (box == null || !box.hasSize) continue;
      final top = box.localToGlobal(Offset.zero).dy;
      extents.add(AyahExtent(
          index: entry.key, top: top, bottom: top + box.size.height));
    }
    final furthest = furthestReachedIndex(extents, screenHeight);
    if (furthest != null && furthest < _ayahs.length) {
      final visible = _ayahs[furthest].numberInSurah;
      _currentAyah = _initialRecordDone
          ? visible
          : (visible > _currentAyah ? visible : _currentAyah);
      for (var i = 0; i <= furthest && i < _ayahs.length; i++) {
        _passedGlobals.add(_ayahs[i].global);
      }
    }
    _initialRecordDone = true;
    _flushProgress();
  }

  void _flushProgress() {
    if (widget.freeMode || _meta == null) return;
    widget.store.recordReadingProgress(
      surah: widget.surah,
      ayah: _currentAyah,
      name: _meta!.englishName,
      passedAyahs: [
        for (final a in _ayahs)
          if (_passedGlobals.contains(a.global))
            (global: a.global, arabic: a.arabic, page: a.page),
      ],
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _saveDebounce?.cancel();
    // Save the place on exit. Deferred a frame so the store
    // notification does not land mid-navigation; the scroll and
    // background saves above have normally recorded it already.
    if (!widget.freeMode && _meta != null) {
      final store = widget.store;
      final surah = widget.surah;
      final ayah = _currentAyah;
      final name = _meta!.englishName;
      final passed = [
        for (final a in _ayahs)
          if (_passedGlobals.contains(a.global))
            (global: a.global, arabic: a.arabic, page: a.page),
      ];
      WidgetsBinding.instance.addPostFrameCallback((_) {
        store.recordReadingProgress(
          surah: surah,
          ayah: ayah,
          name: name,
          passedAyahs: passed,
        );
      });
    }
    _timer?.cancel();
    _playerSub?.cancel();
    _player.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _playAt(int index) async {
    if (index < 0 || index >= _ayahs.length) return;
    final ayah = _ayahs[index];
    setState(() {
      _queueIndex = index;
      _playingGlobal = ayah.global;
    });
    try {
      await _player.setUrl(audioUrl(widget.store.reciter, ayah.global));
      await _player.play();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Audio could not load for that ayah.')),
        );
        setState(() => _playingGlobal = null);
      }
    }
  }

  void _onAyahFinished() {
    if (_queueIndex < 0 || _queueIndex >= _ayahs.length) return;
    final ayah = _ayahs[_queueIndex];
    if (!widget.freeMode) {
      _passedGlobals.add(ayah.global);
      _currentAyah = ayah.numberInSurah;
      _flushProgress();
    }
    if (_repeat) {
      _playAt(_queueIndex);
    } else if (_queueIndex + 1 < _ayahs.length) {
      _playAt(_queueIndex + 1);
    } else {
      setState(() {
        _playingGlobal = null;
        _queueIndex = -1;
      });
    }
  }

  Future<void> _stop() async {
    await _player.stop();
    if (mounted) {
      setState(() {
        _playingGlobal = null;
        _queueIndex = -1;
      });
    }
  }

  Future<void> _editNote(Ayah ayah) async {
    final controller = TextEditingController(
      text: widget.store.notes[ayah.global] ?? '',
    );
    final saved = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          'Note on ${_meta?.englishName} ${widget.surah}:${ayah.numberInSurah}',
        ),
        content: TextField(
          controller: controller,
          maxLines: 5,
          decoration: const InputDecoration(
            hintText: 'Your reflection on this ayah…',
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
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (saved == true) widget.store.setNote(ayah.global, controller.text);
    controller.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    return Scaffold(
      appBar: AppBar(
        title: Text(_meta?.englishName ?? 'Surah ${widget.surah}'),
        actions: [
          IconButton(
            tooltip: _repeat ? 'Repeat ayah: on' : 'Repeat ayah: off',
            icon: Icon(_repeat ? Icons.repeat_one : Icons.repeat),
            onPressed: () => setState(() => _repeat = !_repeat),
          ),
          if (_playingGlobal != null)
            IconButton(
              tooltip: 'Stop',
              icon: const Icon(Icons.stop),
              onPressed: _stop,
            ),
        ],
      ),
      body: Column(
        children: [
          if (widget.freeMode)
            MaterialBanner(
              leading: const Icon(Icons.shuffle),
              content: const Text(
                'Free reading. This will not change your progress, '
                'streak, or regular reading position.',
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Exit'),
                ),
              ],
            ),
          Expanded(
            child: FutureBuilder<({SurahMeta meta, List<Ayah> ayahs})>(
              future: _data,
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return _StateMessage(
                    icon: Icons.cloud_off_outlined,
                    title: 'This surah could not load',
                    body: 'Check your connection, then try again.',
                    actionLabel: 'Try again',
                    onAction: () => setState(
                      () => _data = widget.api
                          .fetchSurah(widget.surah, widget.store.translation),
                    ),
                  );
                }
                if (!snapshot.hasData) {
                  return const _LoadingMessage('Loading surah…');
                }
                _meta = snapshot.data!.meta;
                _ayahs = snapshot.data!.ayahs;
                if (!_scrolledToInitial) {
                  _scrolledToInitial = true;
                  WidgetsBinding.instance.addPostFrameCallback((_) async {
                    if (!mounted) return;
                    if (widget.initialAyah > 1 && _scroll.hasClients) {
                      // Estimate first so the target card gets built,
                      // then align it exactly.
                      _scroll.jumpTo(
                        ((widget.initialAyah - 1) * 220.0).clamp(
                          0.0,
                          _scroll.position.maxScrollExtent,
                        ),
                      );
                      await Future<void>.delayed(
                        const Duration(milliseconds: 50),
                      );
                      final ctx =
                          _ayahKeys[widget.initialAyah - 1]?.currentContext;
                      if (ctx != null && ctx.mounted) {
                        await Scrollable.ensureVisible(
                          ctx,
                          alignment: 0.05,
                          duration: Duration.zero,
                        );
                      }
                    }
                    // Opening a surah in regular reading is the new
                    // place, even if he leaves without scrolling.
                    _recordVisiblePosition();
                  });
                }
                return ContentColumn(
                  maxWidth: OqSpace.readerMaxWidth,
                  child: ListView.builder(
                    controller: _scroll,
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
                    itemCount: _ayahs.length + 2,
                    itemBuilder: (context, i) {
                      if (i == 0) {
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: Card(
                            color:
                                Theme.of(context).colorScheme.primaryContainer,
                            child: Padding(
                              padding: const EdgeInsets.all(20),
                              child: Column(
                                children: [
                                  Text(
                                    _meta!.englishName,
                                    style: Theme.of(context)
                                        .textTheme
                                        .headlineSmall,
                                  ),
                                  Text(_meta!.name,
                                      style: const TextStyle(fontSize: 28)),
                                  Text(
                                    '${_meta!.englishNameTranslation} · ${_meta!.revelationType} · ${_meta!.numberOfAyahs} ayahs',
                                  ),
                                  const SizedBox(height: 12),
                                  Wrap(
                                    spacing: 12,
                                    crossAxisAlignment:
                                        WrapCrossAlignment.center,
                                    children: [
                                      FilledButton.icon(
                                        onPressed: () => _playingGlobal == null
                                            ? _playAt(0)
                                            : _stop(),
                                        icon: Icon(
                                          _playingGlobal == null
                                              ? Icons.play_arrow
                                              : Icons.stop,
                                        ),
                                        label: Text(
                                          _playingGlobal == null
                                              ? 'Listen to surah'
                                              : 'Stop',
                                        ),
                                      ),
                                      Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          const Text('Font'),
                                          Slider(
                                            value: store.fontSize,
                                            min: 22,
                                            max: 44,
                                            onChanged: (v) => store
                                                .updateSettings(fontSize: v),
                                          ),
                                        ],
                                      ),
                                      FilterChip(
                                        label: const Text('Transliteration'),
                                        selected: store.showTranslit,
                                        onSelected: (v) => store.updateSettings(
                                            showTranslit: v),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ),
                        );
                      }
                      if (i == _ayahs.length + 1) {
                        return Padding(
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              OutlinedButton(
                                onPressed: widget.surah > 1
                                    ? () =>
                                        Navigator.of(context).pushReplacement(
                                          MaterialPageRoute(
                                            builder: (_) => ReaderScreen(
                                              store: store,
                                              api: widget.api,
                                              surah: widget.surah - 1,
                                              freeMode: widget.freeMode,
                                            ),
                                          ),
                                        )
                                    : null,
                                child: const Text('Previous surah'),
                              ),
                              OutlinedButton(
                                onPressed: widget.surah < 114
                                    ? () =>
                                        Navigator.of(context).pushReplacement(
                                          MaterialPageRoute(
                                            builder: (_) => ReaderScreen(
                                              store: store,
                                              api: widget.api,
                                              surah: widget.surah + 1,
                                              freeMode: widget.freeMode,
                                            ),
                                          ),
                                        )
                                    : null,
                                child: const Text('Next surah'),
                              ),
                            ],
                          ),
                        );
                      }
                      final ayah = _ayahs[i - 1];
                      final isRead = store.readAyahs.contains(ayah.global);
                      final isPlaying = _playingGlobal == ayah.global;
                      final note = store.notes[ayah.global];
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: Card(
                          key: _keyFor(i - 1),
                          color: isPlaying
                              ? Theme.of(context).colorScheme.secondaryContainer
                              : Theme.of(context)
                                  .colorScheme
                                  .surfaceContainerLow,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(OqRadius.card),
                            side: BorderSide(
                              color: isPlaying
                                  ? Theme.of(context).colorScheme.secondary
                                  : Theme.of(context)
                                      .colorScheme
                                      .outlineVariant,
                              width: isPlaying ? 1.5 : 1,
                            ),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Chip(
                                      backgroundColor: Theme.of(context)
                                          .colorScheme
                                          .primaryContainer,
                                      side: BorderSide.none,
                                      label: Text(
                                        '${widget.surah}:${ayah.numberInSurah}',
                                        style: TextStyle(
                                          color: Theme.of(context)
                                              .colorScheme
                                              .onPrimaryContainer,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                    Text(
                                      'Juz ${ayah.juz} · Page ${ayah.page}',
                                      style:
                                          Theme.of(context).textTheme.bodySmall,
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  ayah.arabic,
                                  textAlign: TextAlign.right,
                                  textDirection: TextDirection.rtl,
                                  style: TextStyle(
                                      fontSize: store.fontSize, height: 2),
                                ),
                                if (store.showTranslit &&
                                    ayah.translit.isNotEmpty) ...[
                                  const SizedBox(height: 6),
                                  Text(
                                    ayah.translit,
                                    style: TextStyle(
                                      fontStyle: FontStyle.italic,
                                      fontSize: 15,
                                      height: 1.55,
                                      color: Theme.of(context)
                                          .colorScheme
                                          .onSurfaceVariant,
                                    ),
                                  ),
                                ],
                                const SizedBox(height: 6),
                                // Bengali (and other scripts) via system font
                                // fallback: Android ships Noto Sans Bengali, iOS
                                // ships Bengali support; no bundled font needed.
                                // Bengali-first readability: the translation
                                // is the primary reading layer for readers
                                // who cannot read Arabic, so it scales with
                                // the reading-size slider and is never the
                                // smallest text on the card.
                                Text(
                                  ayah.translation,
                                  style: TextStyle(
                                    fontSize:
                                        (store.fontSize * 0.58).clamp(17, 23),
                                    height: 1.75,
                                    fontWeight: FontWeight.w500,
                                    fontFamilyFallback: const [
                                      'Noto Sans Bengali',
                                      'Hind Siliguri',
                                      'Noto Sans',
                                    ],
                                  ),
                                ),
                                if (ayah.footnotes.isNotEmpty) ...[
                                  const SizedBox(height: 6),
                                  Text(
                                    ayah.footnotes,
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodyMedium
                                        ?.copyWith(
                                      color: Theme.of(context)
                                          .colorScheme
                                          .onSurfaceVariant,
                                      fontFamilyFallback: const [
                                        'Noto Sans Bengali',
                                        'Hind Siliguri',
                                        'Noto Sans',
                                      ],
                                    ),
                                  ),
                                ],
                                if (note != null) ...[
                                  const SizedBox(height: 10),
                                  Container(
                                    padding: const EdgeInsets.all(12),
                                    decoration: BoxDecoration(
                                      color: Theme.of(context)
                                          .colorScheme
                                          .surfaceContainerHighest,
                                      borderRadius: BorderRadius.circular(
                                          OqRadius.control),
                                    ),
                                    child: Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        const Icon(Icons.note_alt_outlined,
                                            size: 18),
                                        const SizedBox(width: 8),
                                        Expanded(child: Text(note)),
                                      ],
                                    ),
                                  ),
                                ],
                                const SizedBox(height: 14),
                                // Primary actions stay visible; secondary
                                // actions move to one overflow menu so the
                                // ayah text, not seven chips, is the card.
                                Row(
                                  children: [
                                    ActionChip(
                                      avatar: Icon(
                                        isPlaying
                                            ? Icons.stop
                                            : Icons.play_arrow,
                                        size: 18,
                                      ),
                                      label:
                                          Text(isPlaying ? 'Stop' : 'Listen'),
                                      onPressed: () =>
                                          isPlaying ? _stop() : _playAt(i - 1),
                                    ),
                                    const SizedBox(width: 8),
                                    if (widget.freeMode)
                                      ActionChip(
                                        avatar: const Icon(
                                            Icons.bookmark_add_outlined,
                                            size: 18),
                                        label: const Text('Continue from here'),
                                        onPressed: () {
                                          FreeReadingSession(store).adopt(
                                            surah: widget.surah,
                                            ayah: ayah.numberInSurah,
                                            name: _meta!.englishName,
                                          );
                                          Navigator.of(context).pushReplacement(
                                            MaterialPageRoute(
                                              builder: (_) => ReaderScreen(
                                                store: store,
                                                api: widget.api,
                                                surah: widget.surah,
                                                initialAyah: ayah.numberInSurah,
                                              ),
                                            ),
                                          );
                                        },
                                      )
                                    else
                                      FilterChip(
                                        label:
                                            Text(isRead ? 'Read' : 'Mark read'),
                                        selected: isRead,
                                        onSelected: (_) {
                                          final nowRead = store.toggleAyahRead(
                                            global: ayah.global,
                                            arabic: ayah.arabic,
                                            page: ayah.page,
                                            surah: widget.surah,
                                            ayah: ayah.numberInSurah,
                                          );
                                          if (nowRead) {
                                            _currentAyah = ayah.numberInSurah;
                                            store.setLastRead(
                                              widget.surah,
                                              ayah.numberInSurah,
                                              _meta!.englishName,
                                            );
                                          }
                                        },
                                      ),
                                    const SizedBox(width: 8),
                                    FilterChip(
                                      label: Text(
                                        store.isAyahBookmarked(ayah.global)
                                            ? 'Saved'
                                            : 'Save',
                                      ),
                                      selected:
                                          store.isAyahBookmarked(ayah.global),
                                      onSelected: (_) =>
                                          store.toggleBookmarkItem(
                                        Bookmark.ayah(
                                          global: ayah.global,
                                          surah: widget.surah,
                                          ayah: ayah.numberInSurah,
                                          surahName: _meta!.englishName,
                                          arabic: ayah.arabic,
                                          translation: ayah.translation,
                                          page: ayah.page,
                                        ),
                                      ),
                                    ),
                                    const Spacer(),
                                    PopupMenuButton<String>(
                                      tooltip: 'More actions for this ayah',
                                      icon: const Icon(Icons.more_horiz),
                                      onSelected: (choice) {
                                        switch (choice) {
                                          case 'fromHere':
                                            _playAt(i - 1);
                                          case 'collection':
                                            final bookmark = store.bookmarkById(
                                              ayahBookmarkId(ayah.global),
                                            );
                                            if (bookmark != null) {
                                              showBookmarkEditDialog(
                                                context,
                                                store,
                                                bookmark,
                                              );
                                            }
                                          case 'note':
                                            _editNote(ayah);
                                          case 'share':
                                            Share.share(
                                              '${ayah.arabic}\n\n${ayah.translation}\n'
                                              '${_meta!.englishName} ${widget.surah}:${ayah.numberInSurah}\n\n'
                                              'Shared from OpenQuran Habit',
                                            );
                                        }
                                      },
                                      itemBuilder: (_) => [
                                        const PopupMenuItem(
                                          value: 'fromHere',
                                          child: ListTile(
                                            leading: Icon(Icons.playlist_play),
                                            title: Text('Listen from here'),
                                          ),
                                        ),
                                        if (store.isAyahBookmarked(ayah.global))
                                          const PopupMenuItem(
                                            value: 'collection',
                                            child: ListTile(
                                              leading:
                                                  Icon(Icons.folder_outlined),
                                              title: Text('Collection & note'),
                                            ),
                                          ),
                                        PopupMenuItem(
                                          value: 'note',
                                          child: ListTile(
                                            leading:
                                                const Icon(Icons.edit_note),
                                            title: Text(
                                              note == null
                                                  ? 'Add note'
                                                  : 'Edit note',
                                            ),
                                          ),
                                        ),
                                        const PopupMenuItem(
                                          value: 'share',
                                          child: ListTile(
                                            leading: Icon(Icons.share_outlined),
                                            title: Text('Share ayah'),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

/// Empty and error states that name the cause and the next action
/// (antislop R-27), shared by Read, reader, and Search.
class _StateMessage extends StatelessWidget {
  const _StateMessage({
    required this.icon,
    required this.title,
    required this.body,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final String title;
  final String body;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                size: 40,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
              const SizedBox(height: 14),
              Text(
                title,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 8),
              Text(body, textAlign: TextAlign.center),
              if (actionLabel != null && onAction != null) ...[
                const SizedBox(height: 16),
                OutlinedButton.icon(
                  onPressed: onAction,
                  icon: const Icon(Icons.refresh),
                  label: Text(actionLabel!),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _LoadingMessage extends StatelessWidget {
  const _LoadingMessage(this.label);

  final String label;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(
            width: 22,
            height: 22,
            child: CircularProgressIndicator(strokeWidth: 2.5),
          ),
          const SizedBox(width: 14),
          Text(label),
        ],
      ),
    );
  }
}

class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key, required this.store, required this.api});

  final AppStore store;
  final QuranApi api;

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final TextEditingController _controller = TextEditingController();
  Future<List<SearchHit>>? _results;
  String? _message;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _search() {
    final q = _controller.text.trim();
    if (q.isEmpty) return;
    setState(() {
      _message = null;
      _results = widget.api.search(q, widget.store.translation);
    });
  }

  @override
  Widget build(BuildContext context) {
    return ContentColumn(
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _controller,
                    decoration: const InputDecoration(
                      hintText: 'Try: mercy, patience, light…',
                      border: OutlineInputBorder(),
                    ),
                    onSubmitted: (_) => _search(),
                  ),
                ),
                const SizedBox(width: 10),
                FilledButton(onPressed: _search, child: const Text('Search')),
              ],
            ),
          ),
          if (_message != null)
            Padding(padding: const EdgeInsets.all(16), child: Text(_message!)),
          Expanded(
            child: _results == null
                ? const _StateMessage(
                    icon: Icons.search,
                    title: 'Search the translation',
                    body: 'Try a word like mercy, patience, or light. '
                        'Results open at the exact ayah.',
                  )
                : FutureBuilder<List<SearchHit>>(
                    future: _results,
                    builder: (context, snapshot) {
                      if (snapshot.hasError) {
                        return _StateMessage(
                          icon: Icons.cloud_off_outlined,
                          title: 'Search could not run',
                          body: 'Check your connection, then search again.',
                          actionLabel: 'Try again',
                          onAction: _search,
                        );
                      }
                      if (!snapshot.hasData) {
                        return const _LoadingMessage('Searching…');
                      }
                      if (snapshot.data!.isEmpty) {
                        return const _StateMessage(
                          icon: Icons.search_off_outlined,
                          title: 'No matches found',
                          body: 'Try a shorter word, or check the spelling '
                              'in your chosen translation.',
                        );
                      }
                      return ListView.builder(
                        itemCount: snapshot.data!.length,
                        itemBuilder: (context, i) {
                          final hit = snapshot.data![i];
                          return ListTile(
                            title: Text(
                              '${hit.surahName} ${hit.surah}:${hit.ayah}',
                            ),
                            subtitle: Text(hit.text),
                            onTap: () => Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => ReaderScreen(
                                  store: widget.store,
                                  api: widget.api,
                                  surah: hit.surah,
                                  initialAyah: hit.ayah,
                                ),
                              ),
                            ),
                          );
                        },
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
