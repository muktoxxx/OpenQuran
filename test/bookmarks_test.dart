import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:open_quran_habit/backup.dart';
import 'package:open_quran_habit/bookmarks.dart';
import 'package:open_quran_habit/state.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  SharedPreferences.setMockInitialValues({});
  group('bookmark model', () {
    test('ayah/surah/page ids are deterministic and distinct', () {
      expect(ayahBookmarkId(8), 'ayah:8');
      expect(surahBookmarkId(2), 'surah:2');
      expect(pageBookmarkId(42), 'page:42');
    });

    test('legacy global-keyed bookmarks migrate to ayah bookmarks', () {
      final parsed = parseBookmarks({
        '8': {
          'global': 8,
          'surah': 2,
          'surahName': 'Al-Baqara',
          'ayah': 1,
          'arabic': 'الم',
          'translation': 'Alif, Lam, Meem.',
        },
      });
      expect(parsed, hasLength(1));
      final b = parsed.single;
      expect(b.id, 'ayah:8');
      expect(b.type, BookmarkType.ayah);
      expect(b.surah, 2);
      expect(b.ayah, 1);
      expect(b.collection, isNull);
      expect(b.note, '');
      expect(b.title, 'Al-Baqara 2:1');
    });

    test('new entry wins over legacy copy of the same ayah', () {
      final parsed = parseBookmarks({
        '8': {'global': 8, 'surah': 2, 'ayah': 1, 'surahName': 'Al-Baqara'},
        'ayah:8': Bookmark.ayah(
          global: 8,
          surah: 2,
          ayah: 1,
          surahName: 'Al-Baqara',
          collection: 'Duas',
          note: 'keep',
        ).toJson(),
      });
      expect(parsed, hasLength(1));
      expect(parsed.single.collection, 'Duas');
      expect(parsed.single.note, 'keep');
    });

    test('search and filter by collection and type', () {
      final bookmarks = [
        Bookmark.ayah(
          global: 8,
          surah: 2,
          ayah: 1,
          surahName: 'Al-Baqara',
          translation: 'Alif Lam Meem',
          collection: 'Study',
          note: 'letters',
        ),
        Bookmark.surah(surah: 36, surahName: 'Yaa-Seen'),
        Bookmark.page(page: 604, collection: 'Study'),
      ];
      expect(filterBookmarks(bookmarks, query: 'yaa'), hasLength(1));
      expect(filterBookmarks(bookmarks, query: '2:1'), hasLength(1));
      expect(filterBookmarks(bookmarks, query: 'letters'), hasLength(1));
      expect(filterBookmarks(bookmarks, query: 'page 604'), hasLength(1));
      expect(
        filterBookmarks(bookmarks, collection: 'Study'),
        hasLength(2),
      );
      expect(filterBookmarks(bookmarks, unfiledOnly: true), hasLength(1));
      expect(
        filterBookmarks(bookmarks, type: BookmarkType.page),
        hasLength(1),
      );
      expect(
        filterBookmarks(
          bookmarks,
          collection: 'Study',
          type: BookmarkType.ayah,
        ),
        hasLength(1),
      );
    });
  });

  group('store bookmarks + collections', () {
    test('toggle, collection CRUD, export/import round-trip', () {
      final store = AppStore();
      expect(
        store.toggleBookmarkItem(
          Bookmark.ayah(
            global: 8,
            surah: 2,
            ayah: 1,
            surahName: 'Al-Baqara',
          ),
        ),
        isTrue,
      );
      store.toggleBookmarkItem(Bookmark.page(page: 10));
      expect(store.isAyahBookmarked(8), isTrue);
      expect(store.isPageBookmarked(10), isTrue);

      expect(store.createCollection('Duas'), 'Duas');
      expect(store.createCollection('Duas'), isNull);
      store.updateBookmark('ayah:8', collection: 'Duas', note: 'morning');
      expect(store.bookmarkById('ayah:8')!.note, 'morning');
      expect(store.collections, contains('Duas'));

      store.renameCollection('Duas', 'Morning duas');
      expect(store.bookmarkById('ayah:8')!.collection, 'Morning duas');

      final exported = store.exportJson();
      expect(exported['version'], 3);
      final restored = AppStore()..importJson(exported, notify: false);
      expect(restored.bookmarks, hasLength(2));
      expect(
        restored.bookmarkById('ayah:8')!.collection,
        'Morning duas',
      );
      expect(restored.collections, contains('Morning duas'));

      store.deleteCollection('Morning duas');
      expect(store.bookmarkById('ayah:8')!.collection, isNull);
      expect(store.bookmarks, hasLength(2)); // bookmarks kept

      expect(
        store.toggleBookmarkItem(Bookmark.page(page: 10)),
        isFalse,
      );
      expect(store.isPageBookmarked(10), isFalse);
    });

    test('legacy payload imports and re-exports migrated', () {
      final store = AppStore()
        ..importJson({
          'version': 2,
          'bookmarks': {
            '2': {
              'global': 2,
              'surah': 1,
              'surahName': 'Al-Faatiha',
              'ayah': 2,
              'arabic': 'الحمد لله',
              'translation': 'Praise be to Allah',
            },
          },
        }, notify: false);
      expect(store.bookmarks.single.id, 'ayah:2');
      final exported = store.exportJson();
      expect((exported['bookmarks'] as Map).keys, contains('ayah:2'));
    });

    test('backup merge unions bookmarks and collections', () {
      final current = AppStore()
        ..toggleBookmarkItem(Bookmark.page(page: 1))
        ..createCollection('A');
      final incoming = AppStore()
        ..toggleBookmarkItem(
          Bookmark.surah(surah: 36, surahName: 'Yaa-Seen'),
        )
        ..createCollection('B');
      final merged = mergePayloads(
        current.exportJson(),
        incoming.exportJson(),
      );
      final store = AppStore()..importJson(merged, notify: false);
      expect(store.bookmarks, hasLength(2));
      expect(store.collections, containsAll(['A', 'B']));
    });
  });
}
