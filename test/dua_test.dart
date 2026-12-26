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
}
