import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';
import 'package:share_plus/share_plus.dart';

import 'api.dart';
import 'bookmarks.dart';
import 'bookmarks_ui.dart';
import 'free_reading.dart';
import 'mushaf.dart' show ReadingSecondsAccumulator, ReadingSurfaceGate;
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
                            style: const TextStyle(
                                fontFamily: OqFonts.arabic,
                                fontFamilyFallback: OqFonts.arabicFallback,
                                fontSize: 20),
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

/// One ayah at a time, like a card deck: Previous / I'm Done / Next.
///
/// Resume position is explicit state, never measured from scroll
/// geometry. The old list reader estimated a scroll offset to reopen
/// at the saved ayah, the target card often never built, and the
/// debounced scroll save then re-measured earlier ayahs and moved
/// the saved place backwards. Here the saved place is [_furthest]:
/// it only moves forward, only when the reader advances past an
/// ayah (Next, swipe forward, or audio finishing), and opening,
/// going back to re-read, backgrounding, or leaving can never move
/// it backwards. Continue reopens exactly at that ayah because the
/// pager starts on that page.
class _ReaderScreenState extends State<ReaderScreen>
    with WidgetsBindingObserver {
  late Future<({SurahMeta meta, List<Ayah> ayahs})> _data;
  final AudioPlayer _player = AudioPlayer();
  late final PageController _pages;
  StreamSubscription<PlayerState>? _playerSub;
  Timer? _timer;
  final _seconds = ReadingSecondsAccumulator();
  final _surface = ReadingSurfaceGate.claim();
  int _refreshGeneration = 0;
  bool _foreground = true;
  List<Ayah> _ayahs = const [];

  /// Ayahs rebuilt by the background editions refresh (transliteration
  /// / non-bundled translation) once it lands; bundled text shows
  /// first and never waits on the network.
  List<Ayah>? _refreshedAyahs;
  SurahMeta? _meta;
  int? _playingGlobal;
  bool _repeat = false;

  /// Ayah currently on screen (0-based). Previous moves this only.
  late int _index;

  /// Furthest ayah reached this session (0-based); the resume place.
  /// Monotonic: never decreases.
  late int _furthest;

  /// Ayahs advanced past this session, counted as read on save.
  final Set<int> _passedGlobals = {};

  /// Resume index set by I'm Done (one past furthest). Dispose must
  /// not overwrite it with the furthest ayah itself.
  int? _doneResumeIndex;

  @override
  void initState() {
    super.initState();
    _index = widget.initialAyah < 1 ? 0 : widget.initialAyah - 1;
    _furthest = _index;
    _pages = PageController(initialPage: _index);
    WidgetsBinding.instance.addObserver(this);
    _data = _loadSurah();
    _playerSub = _player.playerStateStream.listen((state) {
      if (state.processingState == ProcessingState.completed) {
        _onAyahFinished();
      }
    });
    if (!widget.freeMode) {
      _timer = Timer.periodic(const Duration(seconds: 5), (_) {
        final flush = _seconds.tick(
          visible: ReadingSurfaceGate.isTop(_surface),
          foreground: _foreground,
        );
        if (flush > 0) widget.store.addReadingSeconds(flush);
      });
    }
  }

  /// Bundled/cache-first load, then a background refresh fills in
  /// transliteration (or a non-bundled translation) when it arrives.
  Future<({SurahMeta meta, List<Ayah> ayahs})> _loadSurah() async {
    final data = await widget.api.fetchSurah(
      widget.surah,
      widget.store.translation,
      includeTranslit: widget.store.showTranslit,
    );
    unawaited(_refreshEditions());
    return data;
  }

  Future<void> _refreshEditions() async {
    // Only the latest refresh may swap text in: toggling
    // transliteration on while an earlier fetch is in flight
    // supersedes it, so a stale response cannot land afterwards.
    final generation = ++_refreshGeneration;
    final refreshed = await widget.api.refreshSurah(
      widget.surah,
      widget.store.translation,
      includeTranslit: widget.store.showTranslit,
    );
    if (!mounted || refreshed == null || generation != _refreshGeneration) {
      return;
    }
    setState(() => _refreshedAyahs = refreshed.ayahs);
  }

  void _flushSeconds() {
    final flush = _seconds.flush();
    if (flush > 0 && !widget.freeMode) {
      widget.store.addReadingSeconds(flush);
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive ||
        state == AppLifecycleState.hidden) {
      _flushSeconds();
      _flushProgress();
    }
  }

  /// Save resume place + passed ayahs. Place is [_furthest], so this
  /// can never move the saved position backwards within a session.
  void _flushProgress({int? resumeIndex}) {
    if (widget.freeMode || _meta == null || _ayahs.isEmpty) return;
    final resume = (resumeIndex ?? _furthest).clamp(0, _ayahs.length - 1);
    widget.store.recordReadingProgress(
      surah: widget.surah,
      ayah: _ayahs[resume].numberInSurah,
      name: _meta!.englishName,
      passedAyahs: [
        for (final a in _ayahs)
          if (_passedGlobals.contains(a.global))
            (global: a.global, arabic: a.arabic, page: a.page),
      ],
    );
  }

  /// Advance to [target]. Moving forward past ayahs marks every ayah
  /// before [target] (from the furthest reached) as read and moves
  /// the resume place to [target]. Moving back only changes the view.
  void _advanceTo(int target) {
    if (_ayahs.isEmpty) return;
    final clamped = target.clamp(0, _ayahs.length - 1);
    if (clamped > _furthest) {
      for (var i = _furthest; i < clamped; i++) {
        _passedGlobals.add(_ayahs[i].global);
      }
      _furthest = clamped;
      _flushProgress();
    }
    if (clamped != _index) {
      setState(() => _index = clamped);
    }
  }

  void _goTo(int target) {
    if (_ayahs.isEmpty) return;
    final clamped = target.clamp(0, _ayahs.length - 1);
    _advanceTo(clamped);
    if (_pages.hasClients) {
      _pages.animateToPage(
        clamped,
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOut,
      );
    }
  }

  void _next() => _goTo(_index + 1);
  void _previous() => _goTo(_index - 1);

  /// I'm Done: the furthest ayah reached counts as read too, and
  /// Continue resumes at the next ayah (or stays on the last ayah of
  /// the surah). Then leave the reader.
  void _done() {
    if (!widget.freeMode && _ayahs.isNotEmpty) {
      // Ayahs before the furthest were already added as the reader
      // advanced past them; only the furthest ayah itself is new.
      // Counting from the start of the surah would credit ayahs
      // that were never opened in this session.
      _passedGlobals.add(_ayahs[_furthest.clamp(0, _ayahs.length - 1)].global);
      final resume = _furthest + 1 < _ayahs.length ? _furthest + 1 : _furthest;
      _doneResumeIndex = resume;
      _flushProgress(resumeIndex: resume);
    }
    Navigator.of(context).pop();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    // Leaving saves the furthest place reached, never the (possibly
    // earlier) ayah being re-read. Deferred a frame so the store
    // notification does not land mid-navigation.
    if (!widget.freeMode && _meta != null && _ayahs.isNotEmpty) {
      final store = widget.store;
      final surah = widget.surah;
      final ayah =
          _ayahs[(_doneResumeIndex ?? _furthest).clamp(0, _ayahs.length - 1)]
              .numberInSurah;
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
    ReadingSurfaceGate.release(_surface);
    _flushSeconds();
    _playerSub?.cancel();
    _player.dispose();
    _pages.dispose();
    super.dispose();
  }

  Future<void> _playAt(int index) async {
    if (index < 0 || index >= _ayahs.length) return;
    final ayah = _ayahs[index];
    setState(() => _playingGlobal = ayah.global);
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
    if (_playingGlobal == null || _ayahs.isEmpty) return;
    final finished = _ayahs.indexWhere((a) => a.global == _playingGlobal);
    if (finished < 0) return;
    if (_repeat) {
      _playAt(finished);
      return;
    }
    if (finished + 1 < _ayahs.length) {
      // Listening past an ayah counts it read and moves the place,
      // exactly like pressing Next.
      _goTo(finished + 1);
      _playAt(finished + 1);
    } else {
      if (!widget.freeMode) {
        _passedGlobals.add(_ayahs[finished].global);
        _flushProgress();
      }
      setState(() => _playingGlobal = null);
    }
  }

  Future<void> _stop() async {
    await _player.stop();
    if (mounted) setState(() => _playingGlobal = null);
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

  void _showReaderSettings() {
    final store = widget.store;
    showModalBottomSheet<void>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setSheetState) => Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Reader settings',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  const Text('Arabic size'),
                  Expanded(
                    child: Slider(
                      value: store.fontSize,
                      min: 22,
                      max: 44,
                      onChanged: (v) {
                        store.updateSettings(fontSize: v);
                        setSheetState(() {});
                      },
                    ),
                  ),
                ],
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Transliteration'),
                value: store.showTranslit,
                onChanged: (v) {
                  store.updateSettings(showTranslit: v);
                  setSheetState(() {});
                  if (v) unawaited(_refreshEditions());
                },
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Repeat ayah audio'),
                value: _repeat,
                onChanged: (v) {
                  setState(() => _repeat = v);
                  setSheetState(() {});
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: dark
                ? const [
                    OqColors.purpleDeep,
                    Color(0xFF1B1035),
                    OqColors.darkGround,
                  ]
                : const [OqColors.purpleTint, OqColors.lavender, Colors.white],
          ),
        ),
        child: SafeArea(
          child: FutureBuilder<({SurahMeta meta, List<Ayah> ayahs})>(
            future: _data,
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return _StateMessage(
                  icon: Icons.cloud_off_outlined,
                  title: 'This surah could not load',
                  body: 'Check your connection, then try again.',
                  actionLabel: 'Try again',
                  onAction: () => setState(() => _data = _loadSurah()),
                );
              }
              if (!snapshot.hasData) {
                return const _LoadingMessage('Loading surah…');
              }
              _meta = snapshot.data!.meta;
              _ayahs = _refreshedAyahs ?? snapshot.data!.ayahs;
              if (_ayahs.isEmpty) {
                return const _StateMessage(
                  icon: Icons.menu_book_outlined,
                  title: 'No ayahs in this surah',
                  body: 'Go back and pick another surah.',
                );
              }
              // Clamp once data is known (initialAyah from Continue is
              // always valid; this guards stale bookmarks).
              if (_index >= _ayahs.length) {
                _index = _ayahs.length - 1;
                _furthest = _index;
              }
              final ayah = _ayahs[_index];
              final total = _ayahs.length;
              final left = total - ayah.numberInSurah;
              final progress = ayah.numberInSurah / total;
              final ink = dark ? OqColors.darkInk : OqColors.ink;
              return Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    maxWidth: OqSpace.readerMaxWidth,
                  ),
                  child: Column(
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                        child: Row(
                          children: [
                            _PillButton(
                              icon: Icons.arrow_back,
                              tooltip: 'Back',
                              onPressed: () => Navigator.of(context).pop(),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                  vertical: 10,
                                ),
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(999),
                                  border: Border.all(
                                    color: ink.withValues(alpha: 0.35),
                                  ),
                                ),
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(
                                    '${widget.surah}:${ayah.numberInSurah}  ·  '
                                    'Juz ${ayah.juz}  ·  Page ${ayah.page}',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      color: ink,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            _PillButton(
                              icon: Icons.settings_outlined,
                              tooltip: 'Reader settings',
                              onPressed: _showReaderSettings,
                            ),
                          ],
                        ),
                      ),
                      if (widget.freeMode)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                          child: Row(
                            children: [
                              Icon(Icons.shuffle, size: 18, color: ink),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'Free reading — progress is not changed.',
                                  style: TextStyle(color: ink),
                                ),
                              ),
                              TextButton(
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
                                child: const Text('Continue from here'),
                              ),
                            ],
                          ),
                        ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 18, 16, 0),
                        child: Column(
                          children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(999),
                              child: LinearProgressIndicator(
                                value: progress,
                                minHeight: 8,
                                backgroundColor: ink.withValues(alpha: 0.18),
                                color: dark ? OqColors.mint : OqColors.purple,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  '${ayah.numberInSurah}/$total',
                                  style: TextStyle(color: ink),
                                ),
                                Expanded(
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Text(
                                      '$left verses left in ${_meta!.englishName}',
                                      style: TextStyle(color: ink),
                                    ),
                                  ),
                                ),
                                Text(
                                  '${(progress * 100).round()}%',
                                  style: TextStyle(color: ink),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      Expanded(
                        child: PageView.builder(
                          controller: _pages,
                          itemCount: total,
                          onPageChanged: _advanceTo,
                          itemBuilder: (context, i) => _AyahPage(
                            ayah: _ayahs[i],
                            meta: _meta!,
                            surah: widget.surah,
                            store: store,
                            isPlaying: _playingGlobal == _ayahs[i].global,
                            isRead: store.readAyahs.contains(_ayahs[i].global),
                            repeat: _repeat,
                            onPlayStop: () => _playingGlobal == _ayahs[i].global
                                ? _stop()
                                : _playAt(i),
                            onToggleRepeat: () =>
                                setState(() => _repeat = !_repeat),
                            onNote: () => _editNote(_ayahs[i]),
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Expanded(
                              child: OutlinedButton(
                                onPressed: _index > 0 ? _previous : null,
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: ink,
                                  side: BorderSide(
                                    color: ink.withValues(alpha: 0.5),
                                  ),
                                  padding:
                                      const EdgeInsets.symmetric(vertical: 16),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(16),
                                  ),
                                ),
                                child: const Icon(Icons.arrow_back),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: FilledButton(
                                onPressed: _done,
                                style: FilledButton.styleFrom(
                                  backgroundColor:
                                      dark ? Colors.black : OqColors.purpleDeep,
                                  foregroundColor: Colors.white,
                                  padding:
                                      const EdgeInsets.symmetric(vertical: 16),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(16),
                                  ),
                                ),
                                child: const FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Text("I'm Done")),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    '+${hasanatEstimate(ayah.arabic)}',
                                    style: TextStyle(
                                      color: ink,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  SizedBox(
                                    width: double.infinity,
                                    child: FilledButton(
                                      onPressed:
                                          _index < total - 1 ? _next : null,
                                      style: FilledButton.styleFrom(
                                        backgroundColor: dark
                                            ? Colors.white
                                            : OqColors.purple,
                                        foregroundColor:
                                            dark ? Colors.black : Colors.white,
                                        padding: const EdgeInsets.symmetric(
                                          vertical: 16,
                                        ),
                                        shape: RoundedRectangleBorder(
                                          borderRadius:
                                              BorderRadius.circular(16),
                                        ),
                                      ),
                                      child: const Icon(Icons.arrow_forward),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (_index == total - 1 && widget.surah < 114)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: TextButton.icon(
                            onPressed: () {
                              _doneNextSurah();
                            },
                            icon: const Icon(Icons.menu_book_outlined),
                            label: const Text('Next surah'),
                          ),
                        ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  /// Last ayah finished: count it read, then open the next surah.
  /// Resume place is set when the reader advances there; opening it
  /// alone does not overwrite the place.
  void _doneNextSurah() {
    if (!widget.freeMode && _ayahs.isNotEmpty) {
      // Only ayahs advanced past this session plus the last ayah
      // count; opening the last ayah directly must not credit the
      // whole surah.
      _passedGlobals.add(_ayahs.last.global);
      _flushProgress(resumeIndex: _ayahs.length - 1);
    }
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(
        builder: (_) => ReaderScreen(
          store: widget.store,
          api: widget.api,
          surah: widget.surah + 1,
          freeMode: widget.freeMode,
        ),
      ),
    );
  }
}

class _PillButton extends StatelessWidget {
  const _PillButton({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final ink = dark ? OqColors.darkInk : OqColors.ink;
    return IconButton(
      tooltip: tooltip,
      onPressed: onPressed,
      icon: Icon(icon, color: ink),
      style: IconButton.styleFrom(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(999),
          side: BorderSide(color: ink.withValues(alpha: 0.35)),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
      ),
    );
  }
}

/// One ayah card: white card with large readable Arabic (bundled
/// DigitalKhatt IndoPak, Scheherazade New fallback), transliteration and translation below it.
class _AyahPage extends StatelessWidget {
  const _AyahPage({
    required this.ayah,
    required this.meta,
    required this.surah,
    required this.store,
    required this.isPlaying,
    required this.isRead,
    required this.repeat,
    required this.onPlayStop,
    required this.onToggleRepeat,
    required this.onNote,
  });

  final Ayah ayah;
  final SurahMeta meta;
  final int surah;
  final AppStore store;
  final bool isPlaying;
  final bool isRead;
  final bool repeat;
  final VoidCallback onPlayStop;
  final VoidCallback onToggleRepeat;
  final VoidCallback onNote;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final ink = dark ? OqColors.darkInk : OqColors.ink;
    final note = store.notes[ayah.global];
    final saved = store.isAyahBookmarked(ayah.global);
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Card(
            color: Colors.white,
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(28),
            ),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Container(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(color: const Color(0xFFE3DDF2)),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              tooltip: isPlaying ? 'Stop' : 'Listen',
                              onPressed: onPlayStop,
                              icon: Icon(
                                isPlaying ? Icons.stop : Icons.play_arrow,
                                color: OqColors.purple,
                              ),
                            ),
                            IconButton(
                              tooltip: repeat ? 'Repeat: on' : 'Repeat: off',
                              onPressed: onToggleRepeat,
                              icon: Icon(
                                repeat ? Icons.repeat_one : Icons.repeat,
                                color: repeat
                                    ? OqColors.purple
                                    : const Color(0xFF8A84A8),
                              ),
                            ),
                          ],
                        ),
                      ),
                      Expanded(
                        child: Column(
                          children: [
                            Text(
                              '$surah. ${meta.englishName}',
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                color: Color(0xFF1E1B33),
                                fontSize: 18,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Text(
                              '${ayah.numberInSurah}/${meta.numberOfAyahs} · '
                              '${meta.numberOfAyahs - ayah.numberInSurah} '
                              'verses left',
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                color: Color(0xFF5E5880),
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: saved ? 'Remove bookmark' : 'Bookmark ayah',
                        onPressed: () => store.toggleBookmarkItem(
                          Bookmark.ayah(
                            global: ayah.global,
                            surah: surah,
                            ayah: ayah.numberInSurah,
                            surahName: meta.englishName,
                            arabic: ayah.arabic,
                            translation: ayah.translation,
                            page: ayah.page,
                          ),
                        ),
                        icon: Icon(
                          saved ? Icons.bookmark : Icons.bookmark_border,
                          color: const Color(0xFF1E1B33),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  Text(
                    ayah.arabic,
                    textAlign: TextAlign.right,
                    textDirection: TextDirection.rtl,
                    style: TextStyle(
                      fontFamily: OqFonts.arabic,
                      fontFamilyFallback: OqFonts.arabicFallback,
                      fontSize: (store.fontSize * 1.45).clamp(38, 64),
                      height: 1.9,
                      color: const Color(0xFF14101F),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      IconButton(
                        tooltip: 'Share ayah',
                        onPressed: () => Share.share(
                          '${ayah.arabic}\n\n${ayah.translation}\n'
                          '${meta.englishName} $surah:${ayah.numberInSurah}\n\n'
                          'Shared from OpenQuran Habit',
                        ),
                        icon: const Icon(
                          Icons.share_outlined,
                          color: Color(0xFF1E1B33),
                        ),
                      ),
                      const Spacer(),
                      if (isRead)
                        const Padding(
                          padding: EdgeInsets.only(right: 8),
                          child: Icon(
                            Icons.check_circle,
                            color: OqColors.mintDark,
                            size: 20,
                          ),
                        ),
                      if (saved)
                        IconButton(
                          tooltip: 'Collection & note',
                          onPressed: () {
                            final bookmark =
                                store.bookmarkById(ayahBookmarkId(ayah.global));
                            if (bookmark != null) {
                              showBookmarkEditDialog(context, store, bookmark);
                            }
                          },
                          icon: const Icon(
                            Icons.folder_outlined,
                            color: Color(0xFF1E1B33),
                          ),
                        ),
                      IconButton(
                        tooltip: note == null ? 'Add note' : 'Edit note',
                        onPressed: onNote,
                        icon: const Icon(
                          Icons.edit_note,
                          color: Color(0xFF1E1B33),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          if (store.showTranslit && ayah.translit.isNotEmpty) ...[
            const SizedBox(height: 20),
            Text(
              ayah.translit,
              style: TextStyle(
                fontSize: 19,
                height: 1.55,
                color: ink,
              ),
            ),
          ],
          const SizedBox(height: 16),
          Divider(color: ink.withValues(alpha: 0.3)),
          const SizedBox(height: 16),
          Text(
            ayah.translation,
            style: TextStyle(
              fontSize: (store.fontSize * 0.62).clamp(18, 25),
              height: 1.75,
              fontWeight: FontWeight.w500,
              color: ink,
              fontFamilyFallback: const [
                'Noto Sans Bengali',
                'Hind Siliguri',
                'Noto Sans',
              ],
            ),
          ),
          if (ayah.footnotes.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              ayah.footnotes,
              style: TextStyle(
                color: ink.withValues(alpha: 0.75),
                height: 1.6,
                fontFamilyFallback: const [
                  'Noto Sans Bengali',
                  'Hind Siliguri',
                  'Noto Sans',
                ],
              ),
            ),
          ],
          if (note != null) ...[
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: ink.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(OqRadius.control),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.note_alt_outlined, size: 18, color: ink),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(note, style: TextStyle(color: ink)),
                  ),
                ],
              ),
            ),
          ],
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
