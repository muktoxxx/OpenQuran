/// Enhanced bookmarks: ayah, surah and mushaf-page bookmarks, organised
/// into user collections (folders), each with an optional note.
///
/// Pure model + filtering logic, no Flutter imports, so it is unit
/// testable on its own. Storage lives in [AppStore] (state.dart).
///
/// Serialised form (payload version 3): `bookmarks` is a map of
/// bookmark id -> bookmark JSON, plus a `bookmarkCollections` list of
/// collection names. Legacy data (payload version 2 and older) stored
/// `bookmarks` as a map of global ayah number -> {global, surah,
/// surahName, ayah, arabic, translation}; [Bookmark.fromJson] migrates
/// those entries to ayah bookmarks in the default (unfiled) collection,
/// so old backups and old on-device data keep working.
library;

enum BookmarkType { ayah, surah, page }

extension BookmarkTypeName on BookmarkType {
  String get wireName => switch (this) {
        BookmarkType.ayah => 'ayah',
        BookmarkType.surah => 'surah',
        BookmarkType.page => 'page',
      };

  String get label => switch (this) {
        BookmarkType.ayah => 'Ayah',
        BookmarkType.surah => 'Surah',
        BookmarkType.page => 'Page',
      };
}

BookmarkType bookmarkTypeFromWire(Object? value) => switch ('$value') {
      'surah' => BookmarkType.surah,
      'page' => BookmarkType.page,
      _ => BookmarkType.ayah,
    };

/// Deterministic id per target, so the same ayah/surah/page can only be
/// bookmarked once and re-saving updates the existing bookmark.
String ayahBookmarkId(int global) => 'ayah:$global';
String surahBookmarkId(int surah) => 'surah:$surah';
String pageBookmarkId(int page) => 'page:$page';

class Bookmark {
  Bookmark({
    required this.id,
    required this.type,
    this.surah,
    this.ayah,
    this.global,
    this.page,
    this.surahName = '',
    this.arabic = '',
    this.translation = '',
    this.collection,
    this.note = '',
    DateTime? createdAt,
  }) : createdAt = createdAt ?? DateTime.now();

  factory Bookmark.ayah({
    required int global,
    required int surah,
    required int ayah,
    required String surahName,
    String arabic = '',
    String translation = '',
    int? page,
    String? collection,
    String note = '',
  }) =>
      Bookmark(
        id: ayahBookmarkId(global),
        type: BookmarkType.ayah,
        surah: surah,
        ayah: ayah,
        global: global,
        page: page,
        surahName: surahName,
        arabic: arabic,
        translation: translation,
        collection: collection,
        note: note,
      );

  factory Bookmark.surah({
    required int surah,
    required String surahName,
    String arabic = '',
    String? collection,
    String note = '',
  }) =>
      Bookmark(
        id: surahBookmarkId(surah),
        type: BookmarkType.surah,
        surah: surah,
        ayah: 1,
        surahName: surahName,
        arabic: arabic,
        collection: collection,
        note: note,
      );

  factory Bookmark.page({
    required int page,
    String? collection,
    String note = '',
  }) =>
      Bookmark(
        id: pageBookmarkId(page),
        type: BookmarkType.page,
        page: page,
        collection: collection,
        note: note,
      );

  final String id;
  final BookmarkType type;

  /// Surah number (ayah + surah bookmarks).
  final int? surah;

  /// Ayah number within the surah (ayah bookmarks; 1 for surah ones).
  final int? ayah;

  /// Global ayah number 1..6236 (ayah bookmarks).
  final int? global;

  /// Mushaf page 1..604 (page bookmarks; also recorded on ayah
  /// bookmarks when known, for display).
  final int? page;

  final String surahName;
  final String arabic;
  final String translation;

  /// Collection (folder) name, or null for the default unfiled list.
  String? collection;

  /// The user's own note on this bookmark (separate from per-ayah
  /// reflection notes in AppStore.notes).
  String note;

  final DateTime createdAt;

  String get title => switch (type) {
        BookmarkType.ayah =>
          '${surahName.isEmpty ? 'Surah $surah' : surahName} $surah:$ayah',
        BookmarkType.surah =>
          surahName.isEmpty ? 'Surah $surah' : '$surahName (surah $surah)',
        BookmarkType.page => 'Mushaf page $page',
      };

  Map<String, dynamic> toJson() => {
        'id': id,
        'type': type.wireName,
        'surah': surah,
        'ayah': ayah,
        'global': global,
        'page': page,
        'surahName': surahName,
        'arabic': arabic,
        'translation': translation,
        'collection': collection,
        'note': note,
        'createdAt': createdAt.toUtc().toIso8601String(),
      };

  /// Parse one bookmark. [legacyKey] is the map key the entry was
  /// stored under; for legacy data that is the global ayah number and
  /// the value has no id/type/collection/note fields.
  factory Bookmark.fromJson(Map<String, dynamic> j, {String? legacyKey}) {
    final type = bookmarkTypeFromWire(j['type']);
    final global = (j['global'] as num?)?.toInt() ??
        (type == BookmarkType.ayah ? int.tryParse(legacyKey ?? '') : null);
    final surah = (j['surah'] as num?)?.toInt();
    final page = (j['page'] as num?)?.toInt();
    final id = j['id'] as String? ??
        switch (type) {
          BookmarkType.ayah => ayahBookmarkId(global ?? 0),
          BookmarkType.surah => surahBookmarkId(surah ?? 0),
          BookmarkType.page => pageBookmarkId(page ?? 0),
        };
    final collection = (j['collection'] as String?)?.trim();
    return Bookmark(
      id: id,
      type: type,
      surah: surah,
      ayah: (j['ayah'] as num?)?.toInt(),
      global: global,
      page: page,
      surahName: j['surahName'] as String? ?? '',
      arabic: j['arabic'] as String? ?? '',
      translation: j['translation'] as String? ?? '',
      collection:
          (collection == null || collection.isEmpty) ? null : collection,
      note: j['note'] as String? ?? '',
      createdAt: DateTime.tryParse(j['createdAt'] as String? ?? ''),
    );
  }

  Bookmark copyWith(
      {String? collection, bool clearCollection = false, String? note}) {
    return Bookmark(
      id: id,
      type: type,
      surah: surah,
      ayah: ayah,
      global: global,
      page: page,
      surahName: surahName,
      arabic: arabic,
      translation: translation,
      collection: clearCollection ? null : (collection ?? this.collection),
      note: note ?? this.note,
      createdAt: createdAt,
    );
  }
}

/// Parse the stored `bookmarks` map (new id-keyed or legacy
/// global-keyed). If a merged backup contains both a legacy and a new
/// entry for the same ayah, the new-format entry wins.
List<Bookmark> parseBookmarks(Map<dynamic, dynamic>? raw) {
  final byId = <String, Bookmark>{};
  for (final entry in (raw ?? const {}).entries) {
    final value = entry.value;
    if (value is! Map) continue;
    final j = Map<String, dynamic>.from(value);
    final bookmark = Bookmark.fromJson(j, legacyKey: '${entry.key}');
    final isLegacy = j['id'] == null;
    if (isLegacy) {
      // Do not let a legacy copy overwrite a migrated/new one.
      byId.putIfAbsent(bookmark.id, () => bookmark);
    } else {
      byId[bookmark.id] = bookmark;
    }
  }
  final list = byId.values.toList()
    ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
  return list;
}

/// All collection names in use: explicitly created ones first (in
/// creation order), then any referenced by bookmarks but not created
/// (e.g. from an imported backup).
List<String> allCollections(
  List<String> created,
  List<Bookmark> bookmarks,
) {
  final out = <String>[];
  for (final name in [...created, ...bookmarks.map((b) => b.collection)]) {
    final trimmed = name?.trim() ?? '';
    if (trimmed.isNotEmpty && !out.contains(trimmed)) out.add(trimmed);
  }
  return out;
}

/// Search + filter for the bookmarks list screen. [collection] null
/// means all collections; [unfiledOnly] restricts to bookmarks with no
/// collection. [query] matches title, surah name/number, ayah/page
/// reference, Arabic, translation, note and collection name.
List<Bookmark> filterBookmarks(
  List<Bookmark> bookmarks, {
  String query = '',
  String? collection,
  bool unfiledOnly = false,
  BookmarkType? type,
}) {
  final q = query.trim().toLowerCase();
  return bookmarks.where((b) {
    if (type != null && b.type != type) return false;
    if (unfiledOnly && b.collection != null) return false;
    if (collection != null && b.collection != collection) return false;
    if (q.isEmpty) return true;
    final haystack = [
      b.title,
      b.surahName,
      if (b.surah != null) '${b.surah}',
      if (b.surah != null && b.ayah != null) '${b.surah}:${b.ayah}',
      if (b.page != null) 'page ${b.page}',
      b.arabic,
      b.translation,
      b.note,
      b.collection ?? '',
      b.type.label,
    ].join(' ').toLowerCase();
    return haystack.contains(q);
  }).toList();
}
