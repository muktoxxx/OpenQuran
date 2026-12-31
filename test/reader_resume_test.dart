import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_quran_habit/api.dart';
import 'package:open_quran_habit/read.dart';
import 'package:open_quran_habit/state.dart';
import 'package:open_quran_habit/theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Surah 26 (227 ayahs) without network, for the exact reported
/// scenario: Continue at 26:14, read forward, go back to re-read,
/// leave, and Continue must reopen forward — never backwards.
class FakeApi extends QuranApi {
  @override
  Future<({SurahMeta meta, List<Ayah> ayahs})> fetchSurah(
    int number,
    String translation, {
    bool includeTranslit = true,
  }) async {
    const meta = SurahMeta(
      number: 26,
      name: 'الشعراء',
      englishName: 'Ash-Shuara',
      englishNameTranslation: 'The Poets',
      revelationType: 'Meccan',
      numberOfAyahs: 227,
    );
    return (
      meta: meta,
      ayahs: [
        for (var i = 1; i <= 227; i++)
          Ayah(
            global: 3000 + i,
            numberInSurah: i,
            arabic: 'وَلَهُمْ عَلَىَّ ذَنۢبٌۭ فَأَخَافُ أَن يَقْتُلُونِ',
            translation: 'Translation of ayah $i',
            translit: 'Transliteration of ayah $i',
            page: 367,
            juz: 19,
          ),
      ],
    );
  }

  @override
  Future<({SurahMeta meta, List<Ayah> ayahs})?> refreshSurah(
    int number,
    String translation, {
    bool includeTranslit = true,
  }) async =>
      null;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  SharedPreferences.setMockInitialValues({});

  Future<void> pumpReader(
    WidgetTester tester,
    AppStore store,
    int initialAyah, {
    bool freeMode = false,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: oqTheme(Brightness.dark),
        home: ReaderScreen(
          store: store,
          api: FakeApi(),
          surah: 26,
          initialAyah: initialAyah,
          freeMode: freeMode,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets(
    'Continue 26:14, Next, back to re-read, Done, reopen forward',
    (tester) async {
      final store = AppStore();
      store.setLastRead(26, 14, 'Ash-Shuara');

      // Continue reopens exactly at 14, not several ayahs back.
      await pumpReader(tester, store, 14);
      expect(find.text('26:14  ·  Juz 19  ·  Page 367'), findsOneWidget);
      expect(find.text('14/227'), findsOneWidget);
      // Opening alone must not move the saved place.
      expect(store.lastRead?['ayah'], 14);

      // Next: ayah 14 counts read, place moves to 15 immediately.
      await tester.tap(find.byIcon(Icons.arrow_forward));
      await tester.pumpAndSettle();
      expect(find.text('15/227'), findsOneWidget);
      expect(store.lastRead?['ayah'], 15);
      expect(store.readAyahs.contains(3014), isTrue);

      // Previous twice to re-read 13: view moves, place does not.
      await tester.tap(find.byIcon(Icons.arrow_back).last);
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.arrow_back).last);
      await tester.pumpAndSettle();
      expect(find.text('13/227'), findsOneWidget);
      expect(store.lastRead?['ayah'], 15);

      // I'm Done: furthest reached (15) counts read, Continue = 16.
      await tester.tap(find.text("I'm Done"));
      await tester.pumpAndSettle();
      expect(store.lastRead?['ayah'], 16);
      expect(store.readAyahs.contains(3015), isTrue);
      // Verse count: only the ayahs read in this session (14 and 15)
      // count. Done must not count ayahs 1-13 of the surah that were
      // never opened.
      expect(store.today.verses, 2);
      expect(store.totalVerses, 2);

      // Reopen via Continue: lands on 16, never backwards. Unmount
      // first so this is a fresh reader, like a new route push.
      await tester.pumpWidget(const SizedBox());
      await pumpReader(tester, store, store.lastRead!['ayah'] as int);
      expect(find.text('16/227'), findsOneWidget);
      expect(store.lastRead?['ayah'], 16);
    },
  );

  testWidgets('leaving without Next keeps the Continue place', (tester) async {
    final store = AppStore();
    store.setLastRead(26, 14, 'Ash-Shuara');
    await pumpReader(tester, store, 14);
    // Go back to re-read 12, then leave via back button.
    await tester.tap(find.byIcon(Icons.arrow_back).last);
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.arrow_back).last);
    await tester.pumpAndSettle();
    expect(find.text('12/227'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.arrow_back).first);
    await tester.pumpAndSettle();
    expect(store.lastRead?['ayah'], 14);
    // Leaving without advancing counts nothing: opening and
    // re-reading earlier ayahs is not credited.
    expect(store.today.verses, 0);
    expect(store.totalVerses, 0);
  });

  testWidgets("I'm Done at session start counts only that ayah",
      (tester) async {
    final store = AppStore();
    store.setLastRead(26, 14, 'Ash-Shuara');
    await pumpReader(tester, store, 14);
    await tester.tap(find.text("I'm Done"));
    await tester.pumpAndSettle();
    // The ayah finished on counts; ayahs 1-13 before the start
    // of the session do not.
    expect(store.today.verses, 1);
    expect(store.totalVerses, 1);
    expect(store.readAyahs, {3014});
    expect(store.lastRead?['ayah'], 15);
  });

  testWidgets('Next surah from last ayah counts only that ayah',
      (tester) async {
    final store = AppStore();
    await pumpReader(tester, store, 227);
    expect(find.text('227/227'), findsOneWidget);
    await tester.tap(find.text('Next surah'));
    await tester.pumpAndSettle();
    expect(store.today.verses, 1);
    expect(store.totalVerses, 1);
    expect(store.readAyahs, {3227});
  });

  testWidgets("free reading I'm Done counts nothing", (tester) async {
    final store = AppStore();
    store.setLastRead(26, 14, 'Ash-Shuara');
    await pumpReader(tester, store, 14, freeMode: true);
    await tester.tap(find.byIcon(Icons.arrow_forward));
    await tester.pumpAndSettle();
    await tester.tap(find.text("I'm Done"));
    await tester.pumpAndSettle();
    expect(store.today.verses, 0);
    expect(store.totalVerses, 0);
    expect(store.lastRead?['ayah'], 14);
  });
}
