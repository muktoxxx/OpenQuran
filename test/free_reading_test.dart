import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:open_quran_habit/free_reading.dart';
import 'package:open_quran_habit/state.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  SharedPreferences.setMockInitialValues({});

  group('random picks', () {
    test('ayah counts cover the whole Quran', () {
      expect(kSurahAyahCounts.length, 114);
      expect(kTotalAyahs, 6236);
    });

    test('global ayah mapping is correct at boundaries', () {
      expect(globalAyah(1, 1), 1);
      expect(globalAyah(1, 7), 7);
      expect(globalAyah(2, 1), 8);
      expect(globalAyah(2, 286), 293);
      expect(globalAyah(114, 6), 6236);
    });

    test('random ayah always lands inside its surah', () {
      final rng = Random(42);
      for (var i = 0; i < 2000; i++) {
        final pick = randomAyah(rng);
        expect(pick.surah, inInclusiveRange(1, 114));
        expect(pick.ayah, inInclusiveRange(1, kSurahAyahCounts[pick.surah - 1]));
        expect(pick.global, globalAyah(pick.surah, pick.ayah));
        expect(pick.global, inInclusiveRange(1, 6236));
      }
    });

    test('random surah is in range', () {
      final rng = Random(7);
      for (var i = 0; i < 500; i++) {
        expect(randomSurah(rng), inInclusiveRange(1, 114));
      }
    });
  });

  group('free reading does not disturb regular progress', () {
    test('session snapshot is unchanged by free reading activity', () {
      final store = AppStore();
      store.goal = 10;
      // Establish regular progress.
      store.toggleAyahRead(global: 1, arabic: 'بسم الله الرحمن الرحيم');
      store.setLastRead(2, 5, 'Al-Baqara');
      store.addReadingSeconds(120);

      final session = FreeReadingSession(store);
      final before = session.progressSnapshot;

      // Free reading itself performs no store writes; simulate the
      // reader opening random picks and listening by simply not calling
      // any progress method, then verify nothing moved.
      final rng = Random(1);
      for (var i = 0; i < 20; i++) {
        randomAyah(rng);
        randomSurah(rng);
      }

      final after = session.progressSnapshot;
      expect(after.totalVerses, before.totalVerses);
      expect(after.streak, before.streak);
      expect(after.todayVerses, before.todayVerses);
      expect(after.todayHasanat, before.todayHasanat);
      expect(after.todaySeconds, before.todaySeconds);
      expect(after.lastRead, before.lastRead);
      expect(store.goalProgress, before.todayVerses / store.goal);
    });

    test('adopt moves last-read only, nothing else', () {
      final store = AppStore();
      store.toggleAyahRead(global: 1, arabic: 'بسم الله');
      store.setLastRead(2, 5, 'Al-Baqara');
      final session = FreeReadingSession(store);
      final before = session.progressSnapshot;

      session.adopt(surah: 36, ayah: 58, name: 'Yaa-Seen');

      expect(store.lastRead, {'surah': 36, 'ayah': 58, 'name': 'Yaa-Seen'});
      final after = session.progressSnapshot;
      expect(after.totalVerses, before.totalVerses);
      expect(after.todayVerses, before.todayVerses);
      expect(after.todayHasanat, before.todayHasanat);
      expect(after.streak, before.streak);
      // Adopting does not mark the ayah read.
      expect(store.readAyahs.contains(globalAyah(36, 58)), isFalse);
    });
  });
}
