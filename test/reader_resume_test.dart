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
    String translation,
  ) async {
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
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  SharedPreferences.setMockInitialValues({});

  Future<void> pumpReader(
    WidgetTester tester,
    AppStore store,
    int initialAyah,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: oqTheme(Brightness.dark),
        home: ReaderScreen(
          store: store,
          api: FakeApi(),
          surah: 26,
          initialAyah: initialAyah,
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
  });
}
