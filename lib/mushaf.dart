import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import 'bookmarks.dart';
import 'bookmarks_ui.dart';
import 'state.dart';
import 'theme.dart';

/// Printed-mushaf page viewer (604 pages).
///
/// Page images are served from the SakinaDevGroup CDN repositories
/// (Madani mushaf scans, King Fahd Glorious Quran Printing Complex).
/// Viewed pages are cached on-device by cached_network_image, so pages
/// you have opened keep working offline. Check the upstream licence
/// before redistributing the images themselves.
String mushafPageUrl({
  required int page,
  required bool tajweed,
  required bool dark,
}) {
  final repo = tajweed ? 'mushaf-tajweed-cdn' : 'mushaf-madani-cdn';
  final theme = dark ? 'dark' : 'light';
  return 'https://cdn.jsdelivr.net/gh/SakinaDevGroup/$repo@main/$theme/p$page.png';
}

/// Batches reading-time ticks: only visible, foregrounded ticks
/// count, and seconds are handed back for persistence in 30-second
/// batches (plus a final [flush]) instead of a full state save
/// every 5 seconds.
class ReadingSecondsAccumulator {
  int _pending = 0;

  /// One 5-second tick. Returns seconds to persist now (0 or 30).
  int tick({required bool visible, required bool foreground}) {
    if (!visible || !foreground) return 0;
    _pending += 5;
    if (_pending < 30) return 0;
    final out = _pending;
    _pending = 0;
    return out;
  }

  /// Seconds counted but not yet persisted; resets to zero.
  int flush() {
    final out = _pending;
    _pending = 0;
    return out;
  }
}

/// Which reading surface is on top. Reader and Mushaf screens claim
/// a token when created and release it when disposed; only the most
/// recently claimed (topmost) surface counts reading time, so a
/// reader pushed over the Mushaf tab (or a Mushaf pushed over a
/// reader) never double-counts with the surface underneath.
class ReadingSurfaceGate {
  static final List<Object> _stack = [];

  static Object claim() {
    final token = Object();
    _stack.add(token);
    return token;
  }

  static bool isTop(Object token) =>
      _stack.isNotEmpty && identical(_stack.last, token);

  static void release(Object token) => _stack.remove(token);
}

class MushafScreen extends StatefulWidget {
  const MushafScreen({super.key, required this.store, this.active = true});

  final AppStore store;

  /// Whether this surface is the one on screen. The shell keeps all
  /// tabs alive in an IndexedStack, so the tab instance passes
  /// false while another tab is selected; pushed instances are
  /// always active. Reading time counts only while active.
  final bool active;

  @override
  State<MushafScreen> createState() => _MushafScreenState();
}

class _MushafScreenState extends State<MushafScreen>
    with WidgetsBindingObserver {
  late PageController _controller;
  Timer? _timer;
  final _seconds = ReadingSecondsAccumulator();
  final _surface = ReadingSurfaceGate.claim();
  bool _foreground = true;

  @override
  void initState() {
    super.initState();
    _controller = PageController(initialPage: widget.store.mushafPage - 1);
    WidgetsBinding.instance.addObserver(this);
    _timer = Timer.periodic(const Duration(seconds: 5), (_) {
      final flush = _seconds.tick(
        visible: widget.active && ReadingSurfaceGate.isTop(_surface),
        foreground: _foreground,
      );
      if (flush > 0) widget.store.addReadingSeconds(flush);
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    if (!_foreground) _flushSeconds();
  }

  void _flushSeconds() {
    final flush = _seconds.flush();
    if (flush > 0) widget.store.addReadingSeconds(flush);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    ReadingSurfaceGate.release(_surface);
    _timer?.cancel();
    _flushSeconds();
    _controller.dispose();
    super.dispose();
  }

  Future<void> _jumpToPage() async {
    final controller = TextEditingController(
      text: '${widget.store.mushafPage}',
    );
    final page = await showDialog<int>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Go to page (1–604)'),
        content: TextField(
          controller: controller,
          keyboardType: TextInputType.number,
          autofocus: true,
          decoration: const InputDecoration(border: OutlineInputBorder()),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.pop(context, int.tryParse(controller.text.trim())),
            child: const Text('Go'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (page == null) return;
    final clamped = page.clamp(1, 604);
    widget.store.setMushaf(page: clamped);
    _controller.jumpToPage(clamped - 1);
  }

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    final page = store.mushafPage;
    final isRead = store.readPages.contains(page);
    return ContentColumn(
      maxWidth: OqSpace.readerMaxWidth,
      child: Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: Wrap(
            spacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              FilterChip(
                label: const Text('Tajweed'),
                selected: store.mushafTajweed,
                onSelected: (v) => store.setMushaf(tajweed: v),
              ),
              FilterChip(
                label: const Text('Dark page'),
                selected: store.mushafDarkPage,
                onSelected: (v) => store.setMushaf(darkPage: v),
              ),
              OutlinedButton.icon(
                onPressed: _jumpToPage,
                icon: const Icon(Icons.input),
                label: Text('Page $page / 604'),
              ),
              FilterChip(
                label: Text(isRead ? '✓ Page read' : 'Mark page read'),
                selected: isRead,
                onSelected: (_) => store.togglePageRead(page),
              ),
              FilterChip(
                label: Text(
                  store.isPageBookmarked(page) ? 'Page saved' : 'Bookmark page',
                ),
                selected: store.isPageBookmarked(page),
                onSelected: (_) =>
                    store.toggleBookmarkItem(Bookmark.page(page: page)),
              ),
              if (store.isPageBookmarked(page))
                ActionChip(
                  avatar: const Icon(Icons.folder_outlined, size: 18),
                  label: const Text('Collection & note'),
                  onPressed: () {
                    final bookmark = store.bookmarkById(pageBookmarkId(page));
                    if (bookmark != null) {
                      showBookmarkEditDialog(context, store, bookmark);
                    }
                  },
                ),
            ],
          ),
        ),
        Expanded(
          child: PageView.builder(
            controller: _controller,
            reverse: true, // Arabic books turn right-to-left.
            itemCount: 604,
            onPageChanged: (i) => store.setMushaf(page: i + 1),
            itemBuilder: (context, i) {
              final p = i + 1;
              return Padding(
                padding: const EdgeInsets.all(12),
                child: InteractiveViewer(
                  child: CachedNetworkImage(
                    imageUrl: mushafPageUrl(
                      page: p,
                      tajweed: store.mushafTajweed,
                      dark: store.mushafDarkPage,
                    ),
                    fit: BoxFit.contain,
                    placeholder: (context, url) =>
                        const Center(child: CircularProgressIndicator()),
                    errorWidget: (context, url, error) => Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(
                          'Page $p could not load.\n'
                          'Check your connection — pages you have viewed '
                          'before are cached for offline reading.',
                          textAlign: TextAlign.center,
                        ),
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          child: Row(
            children: [
              IconButton(
                tooltip: 'Previous page',
                icon: const Icon(Icons.chevron_right),
                onPressed: page > 1
                    ? () => _controller.previousPage(
                          duration: const Duration(milliseconds: 250),
                          curve: Curves.easeOut,
                        )
                    : null,
              ),
              Expanded(
                child: Slider(
                  value: page.toDouble(),
                  min: 1,
                  max: 604,
                  divisions: 603,
                  label: '$page',
                  onChanged: (v) => store.setMushaf(page: v.round()),
                  onChangeEnd: (v) => _controller.jumpToPage(v.round() - 1),
                ),
              ),
              IconButton(
                tooltip: 'Next page',
                icon: const Icon(Icons.chevron_left),
                onPressed: page < 604
                    ? () => _controller.nextPage(
                          duration: const Duration(milliseconds: 250),
                          curve: Curves.easeOut,
                        )
                    : null,
              ),
            ],
          ),
        ),
      ],
      ),
    );
  }
}
