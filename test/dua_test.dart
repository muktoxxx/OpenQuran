import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:open_quran_habit/dua.dart';
import 'package:open_quran_habit/theme.dart';

/// Content tests for the dua between the two sujood. The Arabic,
/// source and grading are pinned so an accidental edit cannot
/// silently change the dua; meanings must keep all five asks.
void main() {
  const dua = kDuaBetweenSujood;

  test('Arabic text is exact', () {
    expect(
      dua.arabic,
      'اللَّهُمَّ اغْفِرْ لِي وَارْحَمْنِي وَعَافِنِي وَاهْدِنِي وَارْزُقْنِي',
    );
  });

  test('transliteration covers all five asks in order', () {
    expect(dua.transliteration, contains('Allahumma-ghfir li'));
    expect(dua.transliteration, contains('warhamni'));
    expect(dua.transliteration, contains("'afini"));
    expect(dua.transliteration, contains('wahdini'));
    expect(dua.transliteration, contains('warzuqni'));
  });

  test('English meaning covers all five asks', () {
    final en = dua.english.toLowerCase();
    for (final ask in [
      'forgive me',
      'mercy',
      'well-being',
      'guide me',
      'provide for me',
    ]) {
      expect(en, contains(ask), reason: 'missing ask: $ask');
    }
  });

  test('Bengali meaning covers all five asks', () {
    for (final ask in ['ক্ষমা', 'দয়া', 'সুস্থতা', 'সঠিক পথ', 'রিজিক']) {
      expect(dua.bengali, contains(ask), reason: 'missing ask: $ask');
    }
  });

  test('five asks, each with Arabic, English and Bengali', () {
    expect(dua.asks, hasLength(5));
    for (final ask in dua.asks) {
      expect(ask.arabic.trim(), isNotEmpty);
      expect(ask.english.trim(), isNotEmpty);
      expect(ask.bengali.trim(), isNotEmpty);
      // Each ask's Arabic word appears in the full dua.
      expect(dua.arabic, contains(ask.arabic));
    }
  });

  test('significance names the five asks and dunya/akhirah', () {
    final text = dua.significance.toLowerCase();
    for (final word in [
      'forgiveness',
      'mercy',
      'well-being',
      'guidance',
      'provision',
      'dunya',
      'akhirah',
    ]) {
      expect(text, contains(word), reason: 'missing: $word');
    }
  });

  test('when to say: between the prostrations, every rakah, unhurried', () {
    final text = dua.whenToSay.toLowerCase();
    expect(text, contains('between the two prostrations'));
    expect(text, contains('every rakah'));
    expect(text, contains('do not rush'));
  });

  test('source: Abu Dawud 850, Ibn Abbas, hasan, variants noted', () {
    expect(dua.source, contains('Sunan Abi Dawud 850'));
    expect(dua.source, contains('Ibn Abbas'));
    expect(dua.source.toLowerCase(), contains('hasan'));
    expect(dua.source.toLowerCase(), contains('variant'));
  });

  test('dua list exposes the between-sujood dua', () {
    expect(kDuas, contains(dua));
    expect(dua.id, 'dua-between-sujood');
  });

  group('dua for my mother', () {
    const mother = kDuaForMother;

    test('Arabic text is exact', () {
      expect(
        mother.arabic,
        'اللَّهُمَّ ارْزُقْ أُمِّي بَرَكَةً فِي عُمْرِهَا',
      );
      expect(mother.id, 'dua-for-mother');
      expect(kDuas, contains(mother));
    });

    test('transliteration and meanings name mother and blessing', () {
      expect(mother.transliteration, contains('Allahumma-rzuq ummi'));
      expect(mother.transliteration, contains('barakatan'));
      expect(mother.english.toLowerCase(), contains('my mother'));
      expect(mother.english.toLowerCase(), contains('blessing'));
      expect(mother.bengali, contains('মায়ের'));
      expect(mother.bengali, contains('বরকত'));
    });

    test('word by word, each Arabic part appears in the dua', () {
      expect(mother.asks, hasLength(4));
      for (final ask in mother.asks) {
        expect(ask.arabic.trim(), isNotEmpty);
        expect(ask.english.trim(), isNotEmpty);
        expect(ask.bengali.trim(), isNotEmpty);
        expect(mother.arabic, contains(ask.arabic));
      }
    });

    test('significance and when: barakah, daily, alive vs passed', () {
      expect(mother.significance.toLowerCase(), contains('barakah'));
      expect(mother.significance, contains('17:24'));
      expect(mother.whenToSay.toLowerCase(), contains('every day'));
      expect(mother.whenToSay.toLowerCase(), contains('after salah'));
      expect(mother.whenToSay.toLowerCase(), contains('passed away'));
    });

    test('source is honest: personal dua, not Quran or hadith', () {
      final src = mother.source.toLowerCase();
      expect(src, contains('personal dua'));
      expect(src, contains('not a quran'));
      expect(src, contains('hadith'));
      expect(src, contains('17:24'));
      expect(src, contains('no special reward'));
    });
  });

  testWidgets('entry card opens the dua screen', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        theme: oqTheme(Brightness.light),
        home: const Scaffold(body: DuaEntryCard()),
      ),
    );
    expect(find.text('Dua between the two sujood'), findsOneWidget);
    expect(find.text(dua.arabic), findsOneWidget);

    await tester.tap(find.byType(DuaEntryCard));
    await tester.pumpAndSettle();

    expect(find.byType(DuaScreen), findsOneWidget);
    expect(find.text(dua.transliteration), findsOneWidget);
    expect(find.text(dua.bengali), findsOneWidget);

    // Source section is reachable by scrolling to the end.
    await tester.scrollUntilVisible(
      find.text(dua.source),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text(dua.source), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('mother dua card opens its screen', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        theme: oqTheme(Brightness.light),
        home: const Scaffold(
          body: DuaEntryCard(dua: kDuaForMother),
        ),
      ),
    );
    expect(find.text('Dua for my mother'), findsOneWidget);
    expect(find.text(kDuaForMother.arabic), findsOneWidget);

    await tester.tap(find.byType(DuaEntryCard));
    await tester.pumpAndSettle();

    expect(find.byType(DuaScreen), findsOneWidget);
    expect(find.text(kDuaForMother.transliteration), findsOneWidget);
    expect(find.text(kDuaForMother.bengali), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text(kDuaForMother.source),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text(kDuaForMother.source), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
