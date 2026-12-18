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
