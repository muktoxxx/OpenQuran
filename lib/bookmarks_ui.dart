import 'package:flutter/material.dart';

import 'api.dart';
import 'bookmarks.dart';
import 'mushaf.dart';
import 'read.dart';
import 'state.dart';
import 'theme.dart';

/// Edit a bookmark's collection + note. Shared by the list screen and
/// the reader. Returns true if saved.
Future<bool> showBookmarkEditDialog(
  BuildContext context,
  AppStore store,
  Bookmark bookmark,
) async {
  final noteController = TextEditingController(text: bookmark.note);
  final newCollectionController = TextEditingController();
  String? collection = bookmark.collection;
  final saved = await showDialog<bool>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, setState) => AlertDialog(
        title: Text(bookmark.title),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              DropdownButtonFormField<String?>(
                value: collection,
                decoration: const InputDecoration(
                  labelText: 'Collection',
                  border: OutlineInputBorder(),
                ),
                items: [
                  const DropdownMenuItem<String?>(
                    value: null,
                    child: Text('Saved (no collection)'),
                  ),
                  for (final name in store.collections)
                    DropdownMenuItem<String?>(value: name, child: Text(name)),
                ],
                onChanged: (v) => setState(() => collection = v),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: newCollectionController,
                decoration: const InputDecoration(
                  labelText: 'Or new collection name',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: noteController,
                maxLines: 4,
                decoration: const InputDecoration(
                  labelText: 'Note on this bookmark',
                  hintText: 'Why did you save this?',
                  border: OutlineInputBorder(),
                ),
              ),
            ],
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
    ),
  );
  if (saved == true) {
    final newName = newCollectionController.text.trim();
    store.updateBookmark(
      bookmark.id,
      collection: newName.isNotEmpty ? newName : collection,
      clearCollection: newName.isEmpty && collection == null,
      note: noteController.text.trim(),
    );
  }
  noteController.dispose();
  newCollectionController.dispose();
  return saved == true;
}

Future<void> _confirmRemove(
  BuildContext context,
  AppStore store,
  Bookmark bookmark,
) async {
  if (bookmark.note.isEmpty && bookmark.collection == null) {
    store.removeBookmark(bookmark.id);
    return;
  }
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Remove bookmark?'),
      content: Text(
        '${bookmark.title} has '
        '${bookmark.collection != null ? 'a collection' : ''}'
        '${bookmark.collection != null && bookmark.note.isNotEmpty ? ' and ' : ''}'
        '${bookmark.note.isNotEmpty ? 'a note' : ''} that will be lost.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Keep'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          child: const Text('Remove'),
        ),
      ],
    ),
  );
  if (ok == true) store.removeBookmark(bookmark.id);
}

/// Jump to a bookmark's target: ayah/surah in the reader, page in the
/// mushaf viewer. Regular reading (not free mode).
void jumpToBookmark(
  BuildContext context,
  AppStore store,
  QuranApi api,
  Bookmark bookmark,
) {
  switch (bookmark.type) {
    case BookmarkType.ayah:
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => ReaderScreen(
            store: store,
            api: api,
            surah: bookmark.surah ?? 1,
            initialAyah: bookmark.ayah ?? 1,
          ),
        ),
      );
    case BookmarkType.surah:
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => ReaderScreen(
            store: store,
            api: api,
            surah: bookmark.surah ?? 1,
          ),
        ),
      );
    case BookmarkType.page:
      store.setMushaf(page: bookmark.page ?? 1);
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => Scaffold(
            appBar: AppBar(title: Text('Mushaf page ${bookmark.page}')),
            body: MushafScreen(store: store),
          ),
        ),
      );
  }
}

/// Saved bookmarks: search, filter by collection and type, manage
/// collections, jump to ayah/surah/page.
class BookmarksScreen extends StatefulWidget {
  const BookmarksScreen({super.key, required this.store, required this.api});

  final AppStore store;
  final QuranApi api;

  @override
  State<BookmarksScreen> createState() => _BookmarksScreenState();
}

class _BookmarksScreenState extends State<BookmarksScreen> {
  String _query = '';

  /// null = all, '' = unfiled only, otherwise a collection name.
  String? _collectionFilter;
  BookmarkType? _typeFilter;

  AppStore get store => widget.store;

  Future<void> _newCollection() async {
    final controller = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('New collection'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(
            hintText: 'e.g. Duas, Ramadan, Memorise',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, controller.text),
            child: const Text('Create'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (name == null) return;
    final created = store.createCollection(name);
    if (created == null && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('That collection already exists.')),
      );
    }
  }

  Future<void> _collectionActions(String name) async {
    final action = await showModalBottomSheet<String>(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(title: Text(name)),
            ListTile(
              leading: const Icon(Icons.drive_file_rename_outline),
              title: const Text('Rename collection'),
              onTap: () => Navigator.pop(context, 'rename'),
            ),
            ListTile(
              leading: const Icon(Icons.delete_outline),
              title: const Text('Delete collection (bookmarks kept)'),
              onTap: () => Navigator.pop(context, 'delete'),
            ),
          ],
        ),
      ),
    );
    if (!mounted || action == null) return;
    if (action == 'delete') {
      store.deleteCollection(name);
      if (_collectionFilter == name) {
        setState(() => _collectionFilter = null);
      }
      return;
    }
    final controller = TextEditingController(text: name);
    final renamed = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Rename collection'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(border: OutlineInputBorder()),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, controller.text),
            child: const Text('Rename'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (renamed != null && renamed.trim().isNotEmpty) {
      store.renameCollection(name, renamed);
      if (_collectionFilter == name) {
        setState(() => _collectionFilter = renamed.trim());
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: store,
      builder: (context, _) {
        final collections = store.collections;
        final items = filterBookmarks(
          store.bookmarks,
          query: _query,
          collection: (_collectionFilter == null || _collectionFilter == '')
              ? null
              : _collectionFilter,
          unfiledOnly: _collectionFilter == '',
          type: _typeFilter,
        );
        return ContentColumn(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                child: TextField(
                  decoration: const InputDecoration(
                    hintText: 'Search saved ayahs, surahs, pages, notes…',
                    prefixIcon: Icon(Icons.search),
                    border: OutlineInputBorder(),
                  ),
                  onChanged: (v) => setState(() => _query = v),
                ),
              ),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(
                  children: [
                    FilterChip(
                      label: const Text('All'),
                      selected: _collectionFilter == null,
                      onSelected: (_) =>
                          setState(() => _collectionFilter = null),
                    ),
                    const SizedBox(width: 8),
                    FilterChip(
                      label: const Text('Saved'),
                      selected: _collectionFilter == '',
                      onSelected: (_) => setState(() => _collectionFilter = ''),
                    ),
                    for (final name in collections) ...[
                      const SizedBox(width: 8),
                      FilterChip(
                        label: Text(name),
                        selected: _collectionFilter == name,
                        onSelected: (_) =>
                            setState(() => _collectionFilter = name),
                      ),
                      IconButton(
                        tooltip: 'Collection options',
                        icon: const Icon(Icons.more_vert, size: 18),
                        onPressed: () => _collectionActions(name),
                      ),
                    ],
                    const SizedBox(width: 8),
                    ActionChip(
                      avatar: const Icon(Icons.create_new_folder_outlined,
                          size: 18),
                      label: const Text('New collection'),
                      onPressed: _newCollection,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(
                  children: [
                    FilterChip(
                      label: const Text('All types'),
                      selected: _typeFilter == null,
                      onSelected: (_) => setState(() => _typeFilter = null),
                    ),
                    for (final type in BookmarkType.values) ...[
                      const SizedBox(width: 8),
                      FilterChip(
                        label: Text('${type.label}s'),
                        selected: _typeFilter == type,
                        onSelected: (_) => setState(() => _typeFilter = type),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 8),
              Expanded(
                child: store.bookmarks.isEmpty
                    ? const _SavedEmpty(
                        icon: Icons.bookmark_border,
                        title: 'Nothing saved yet',
                        body: 'Tap Save on any ayah, bookmark a surah from '
                            'the Read list, or bookmark a mushaf page. '
                            'Saved items appear here with collections '
                            'and notes.',
                      )
                    : items.isEmpty
                        ? const _SavedEmpty(
                            icon: Icons.search_off_outlined,
                            title: 'No saved items match',
                            body: 'Try a different search word, or clear '
                                'the collection and type filters above.',
                          )
                        : ListView.builder(
                            padding: const EdgeInsets.all(16),
                            itemCount: items.length,
                            itemBuilder: (context, i) =>
                                _bookmarkCard(items[i]),
                          ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _bookmarkCard(Bookmark b) {
    final ayahNote = b.global == null ? null : store.notes[b.global];
    return Card(
      child: ListTile(
        leading: Icon(
          switch (b.type) {
            BookmarkType.ayah => Icons.bookmark_outline,
            BookmarkType.surah => Icons.menu_book_outlined,
            BookmarkType.page => Icons.book_outlined,
          },
        ),
        title: Text(b.title),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              spacing: 6,
              children: [
                Chip(
                  label: Text(b.type.label),
                  visualDensity: VisualDensity.compact,
                ),
                if (b.collection != null)
                  Chip(
                    avatar: const Icon(Icons.folder_outlined, size: 16),
                    label: Text(b.collection!),
                    visualDensity: VisualDensity.compact,
                  ),
                if (b.page != null && b.type == BookmarkType.ayah)
                  Chip(
                    label: Text('Page ${b.page}'),
                    visualDensity: VisualDensity.compact,
                  ),
              ],
            ),
            if (b.arabic.isNotEmpty)
              Text(
                b.arabic,
                textAlign: TextAlign.right,
                textDirection: TextDirection.rtl,
                style: TextStyle(
                    fontFamily: OqFonts.arabic,
                    fontFamilyFallback: OqFonts.arabicFallback,
                    fontSize: store.fontSize * 1.3,
                    height: 1.9),
              ),
            if (b.translation.isNotEmpty) Text(b.translation),
            if (b.note.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text('Bookmark note: ${b.note}'),
              ),
            if (ayahNote != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text('Note: $ayahNote'),
              ),
          ],
        ),
        trailing: PopupMenuButton<String>(
          tooltip: 'Bookmark options',
          onSelected: (action) {
            if (action == 'edit') {
              showBookmarkEditDialog(context, store, b);
            } else if (action == 'remove') {
              _confirmRemove(context, store, b);
            }
          },
          itemBuilder: (context) => const [
            PopupMenuItem(
              value: 'edit',
              child: Text('Collection & note…'),
            ),
            PopupMenuItem(value: 'remove', child: Text('Remove bookmark')),
          ],
        ),
        onTap: () => jumpToBookmark(context, store, widget.api, b),
      ),
    );
  }
}

class _SavedEmpty extends StatelessWidget {
  const _SavedEmpty({
    required this.icon,
    required this.title,
    required this.body,
  });

  final IconData icon;
  final String title;
  final String body;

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
            ],
          ),
        ),
      ),
    );
  }
}
