import 'package:flutter_test/flutter_test.dart';
import 'package:open_quran_habit/mushaf.dart';
import 'package:open_quran_habit/state.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  SharedPreferences.setMockInitialValues({});

  group('streakFor', () {
    final now = DateTime(2026, 12, 11);

    Map<String, DayStats> days(List<int> offsets) => {
          for (final o in offsets)
            dayKey(now.subtract(Duration(days: o))): DayStats(verses: 10),
        };

    test('counts consecutive days ending today', () {
      expect(streakFor(days([0, 1, 2]), now: now), 3);
    });

    test('still counts when today is not read yet', () {
      expect(streakFor(days([1, 2, 3]), now: now), 3);
    });

    test('breaks on a missed day', () {
      expect(streakFor(days([0, 2, 3]), now: now), 1);
    });

    test('a freeze bridges one missed day', () {
      final frozen = {dayKey(now.subtract(const Duration(days: 1)))};
      expect(streakFor(days([0, 2]), frozenDates: frozen, now: now), 3);
    });

    test('empty history is zero', () {
      expect(streakFor(const {}, now: now), 0);
    });
  });

  group('levels and badges', () {
    test('level thresholds', () {
      expect(levelFor(0).name, 'First Step');
      expect(levelFor(49).name, 'First Step');
      expect(levelFor(50).name, 'Seedling');
      expect(levelFor(6236).name, 'Khatm Complete');
      expect(levelFor(6236).nextAt, isNull);
    });

    test('badge unlocks at threshold', () {
      const badge = BadgeDef('x', 'X', 'desc', 'streak', 7);
      expect(
        badgeUnlocked(badge, verses: 0, streak: 6, pages: 0, minutes: 0),
        isFalse,
      );
      expect(
        badgeUnlocked(badge, verses: 0, streak: 7, pages: 0, minutes: 0),
        isTrue,
      );
    });
  });

  group('hasanat estimate and bonus', () {
    test('counts Arabic letters only', () {
      expect(arabicLetters('بسم الله'), 7);
      expect(hasanatEstimate('بسم الله'), 70);
      expect(hasanatEstimate('hello'), 0);
    });

    test('bonus scales with goal', () {
      expect(bonusForGoal(10), 70);
      expect(bonusForGoal(50), greaterThan(bonusForGoal(5)));
    });
  });

  group('AppStore habit flow', () {
    test('marking ayahs, goal, bonus and freeze', () {
      final store = AppStore();
      store.goal = 2;
      expect(
        store.toggleAyahRead(
          global: 1,
          arabic: 'بسم الله الرحمن الرحيم',
          page: 1,
        ),
        isTrue,
      );
      expect(store.goalMet, isFalse);
      store.toggleAyahRead(global: 2, arabic: 'الحمد لله', page: 1);
      expect(store.goalMet, isTrue);
      expect(store.totalVerses, 2);
      expect(store.claimBonus(), bonusForGoal(2));
      expect(store.claimBonus(), 0, reason: 'bonus only once per day');
      // Un-marking reduces today's count but not below zero.
      store.toggleAyahRead(global: 2, arabic: 'الحمد لله', page: 1);
      expect(store.today.verses, 1);
      expect(store.streak, 1);
    });

    test('export/import round-trips', () {
      final store = AppStore()
        ..onboarded = true
        ..goal = 20
        ..toggleAyahRead(global: 7, arabic: 'اهدنا الصراط المستقيم', page: 1)
        ..addBuddy('Amina')
        ..setNote(7, 'Guidance, daily.');
      final restored = AppStore()
        ..importJson(store.exportJson(), notify: false);
      expect(restored.onboarded, isTrue);
      expect(restored.goal, 20);
      expect(restored.totalVerses, 1);
      expect(restored.circle.single['name'], 'Amina');
      expect(restored.notes[7], 'Guidance, daily.');
    });
  });

  group('mushaf URLs', () {
    test('plain and tajweed, light and dark', () {
      expect(
        mushafPageUrl(page: 1, tajweed: false, dark: false),
        'https://cdn.jsdelivr.net/gh/SakinaDevGroup/mushaf-madani-cdn@main/light/p1.png',
      );
      expect(
        mushafPageUrl(page: 604, tajweed: true, dark: true),
        'https://cdn.jsdelivr.net/gh/SakinaDevGroup/mushaf-tajweed-cdn@main/dark/p604.png',
      );
    });
  });
}
