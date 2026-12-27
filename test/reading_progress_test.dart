import 'package:flutter_test/flutter_test.dart';
import 'package:open_quran_habit/state.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  SharedPreferences.setMockInitialValues({});

  group('recordReadingProgress', () {
    test('saves resume position without any ayah passed', () {
      final store = AppStore();
      store.recordReadingProgress(surah: 2, ayah: 25, name: 'Al-Baqara');
      expect(store.lastRead, {'surah': 2, 'ayah': 25, 'name': 'Al-Baqara'});
      expect(store.totalVerses, 0);
      expect(store.today.verses, 0);
    });

    test('passed ayahs count once and move the resume position', () {
      final store = AppStore();
      final passed = [
        (global: 8, arabic: 'الم', page: 2),
        (global: 9, arabic: 'ذلك الكتاب', page: 2),
      ];
      store.recordReadingProgress(
        surah: 2,
        ayah: 3,
        name: 'Al-Baqara',
        passedAyahs: passed,
      );
      expect(store.totalVerses, 2);
      expect(store.today.verses, 2);
      expect(store.today.pages, [2]);
      expect(store.lastRead?['ayah'], 3);

      // Re-saving the same scroll position must not double-count.
      store.recordReadingProgress(
        surah: 2,
        ayah: 3,
        name: 'Al-Baqara',
        passedAyahs: passed,
      );
      expect(store.totalVerses, 2);
      expect(store.today.verses, 2);
    });

    test('re-reading on a new day counts toward that day, once', () {
      final store = AppStore();
      final passed = [(global: 8, arabic: 'الم', page: 2)];
      store.recordReadingProgress(
        surah: 2,
        ayah: 2,
        name: 'Al-Baqara',
        passedAyahs: passed,
      );
      expect(store.today.verses, 1);
      expect(store.totalVerses, 1);

      // Simulate the next day: yesterday's stats stay, today is fresh.
      final todayKey = dayKey(DateTime.now());
      final yesterdayKey =
          dayKey(DateTime.now().subtract(const Duration(days: 1)));
      store.byDate[yesterdayKey] = store.byDate.remove(todayKey)!;

      // Reading the same ayah again counts toward today's goal and
      // hasanat, but total unique progress does not double-count.
      store.recordReadingProgress(
        surah: 2,
        ayah: 2,
        name: 'Al-Baqara',
        passedAyahs: passed,
      );
      expect(store.today.verses, 1);
      expect(store.today.hasanat, greaterThan(0));
      expect(store.totalVerses, 1);
      expect(store.weekVerses, 2);

      // Same day again: no double count.
      store.recordReadingProgress(
        surah: 2,
        ayah: 2,
        name: 'Al-Baqara',
        passedAyahs: passed,
      );
      expect(store.today.verses, 1);
    });

    test('legacy import: today not inflated, no double count', () {
      // Pre-1.0.15 stored state: no readGlobals anywhere. Today
      // already shows 2 verses; total read is 3 ayahs.
      final todayKey = dayKey(DateTime.now());
      final store = AppStore()
        ..importJson({
          'byDate': {
            todayKey: {
              'verses': 2,
              'seconds': 60,
              'hasanat': 100,
              'bonus': 0,
              'pages': [2],
            },
          },
          'readAyahs': [8, 9, 10],
        }, notify: false);
      // Seeding must not inflate today's stored numbers.
      expect(store.today.verses, 2);
      expect(store.today.hasanat, 100);
      // Re-reading an ayah read before the update does not count
      // again today (which of the 3 was today's is unknown).
      store.recordReadingProgress(
        surah: 2,
        ayah: 2,
        name: 'Al-Baqara',
        passedAyahs: [(global: 8, arabic: 'الم', page: 2)],
      );
      expect(store.today.verses, 2);
      // A genuinely new ayah still counts today.
      store.recordReadingProgress(
        surah: 2,
        ayah: 5,
        name: 'Al-Baqara',
        passedAyahs: [(global: 11, arabic: 'الم', page: 2)],
      );
      expect(store.today.verses, 3);
      expect(store.totalVerses, 4);
    });

    test('legacy import with nothing read today: re-read counts', () {
      final store = AppStore()
        ..importJson({
          'byDate': <String, dynamic>{},
          'readAyahs': [8],
        }, notify: false);
      store.recordReadingProgress(
        surah: 2,
        ayah: 2,
        name: 'Al-Baqara',
        passedAyahs: [(global: 8, arabic: 'الم', page: 2)],
      );
      expect(store.today.verses, 1);
      expect(store.totalVerses, 1);
    });

    test('toggle off/on same day counts once; off removes today', () {
      final store = AppStore();
      expect(store.toggleAyahRead(global: 8, arabic: 'الم'), isTrue);
      expect(store.today.verses, 1);
      expect(store.totalVerses, 1);
      expect(store.toggleAyahRead(global: 8, arabic: 'الم'), isFalse);
      expect(store.today.verses, 0);
      expect(store.today.hasanat, 0);
      expect(store.totalVerses, 0);
      expect(store.toggleAyahRead(global: 8, arabic: 'الم'), isTrue);
      expect(store.today.verses, 1);
      expect(store.totalVerses, 1);
    });

    test('toggle off an ayah read on an earlier day spares today', () {
      final store = AppStore();
      store.toggleAyahRead(global: 8, arabic: 'الم');
      // Move today's stats to yesterday, as the new-day test does.
      final todayKey = dayKey(DateTime.now());
      final yesterdayKey =
          dayKey(DateTime.now().subtract(const Duration(days: 1)));
      store.byDate[yesterdayKey] = store.byDate.remove(todayKey)!;
      // Un-marking removes total progress but must not decrement
      // (or negative) today, which never counted it.
      expect(store.toggleAyahRead(global: 8, arabic: 'الم'), isFalse);
      expect(store.totalVerses, 0);
      expect(store.today.verses, 0);
      // Marking it again counts toward today.
      expect(store.toggleAyahRead(global: 8, arabic: 'الم'), isTrue);
      expect(store.today.verses, 1);
      expect(store.weekVerses, 2);
    });

    test('position survives export/import (app restart)', () {
      final store = AppStore();
      store.recordReadingProgress(
        surah: 36,
        ayah: 58,
        name: 'Yaa-Seen',
        passedAyahs: [(global: 3700, arabic: 'سلام', page: 444)],
      );
      final restored = AppStore()..importJson(store.exportJson());
      expect(restored.lastRead, store.lastRead);
      expect(restored.readAyahs, contains(3700));
      expect(restored.today.verses, 1);
      // Same ayah again after restart: still once today.
      restored.recordReadingProgress(
        surah: 36,
        ayah: 58,
        name: 'Yaa-Seen',
        passedAyahs: [(global: 3700, arabic: 'سلام', page: 444)],
      );
      expect(restored.today.verses, 1);
    });
  });

  group('setStartingPoint', () {
    test('counts earlier ayahs in total, not today or streak', () {
      final store = AppStore();
      // Al-Baqara 2:25 is global ayah 32 (7 ayahs of Al-Faatiha + 25).
      final added = store.setStartingPoint(
        surah: 2,
        ayah: 25,
        name: 'Al-Baqara',
        globalAyah: 32,
      );
      expect(added, 31);
      expect(store.totalVerses, 31);
      expect(store.today.verses, 0);
      expect(store.streak, 0);
      expect(store.lastRead, {'surah': 2, 'ayah': 25, 'name': 'Al-Baqara'});
    });

    test('can set position only, without counting earlier ayahs', () {
      final store = AppStore();
      final added = store.setStartingPoint(
        surah: 18,
        ayah: 10,
        name: 'Al-Kahf',
        globalAyah: 2150,
        countPreviousAsRead: false,
      );
      expect(added, 0);
      expect(store.totalVerses, 0);
      expect(store.lastRead?['surah'], 18);
    });

    test('moving the point later only adds the new ayahs', () {
      final store = AppStore();
      store.setStartingPoint(
        surah: 2,
        ayah: 25,
        name: 'Al-Baqara',
        globalAyah: 32,
      );
      final added = store.setStartingPoint(
        surah: 2,
        ayah: 30,
        name: 'Al-Baqara',
        globalAyah: 37,
      );
      expect(added, 5);
      expect(store.totalVerses, 36);
    });
  });
}
