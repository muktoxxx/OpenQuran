import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:open_quran_habit/api.dart';
import 'package:open_quran_habit/backup.dart';
import 'package:open_quran_habit/mushaf.dart';
import 'package:open_quran_habit/read.dart';
import 'package:open_quran_habit/state.dart';
import 'package:open_quran_habit/theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Data-integrity regressions (v1.0.16): monotonic resume across
/// sessions, offline-first reader, visible-only reading timer,
/// corrupt-state quarantine, atomic validated restore, and backup
/// merge that never rewinds the saved place.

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

Map<String, dynamic> payloadWithLastRead(int surah, int ayah) => {
      'version': 3,
      'onboarded': true,
      'goal': 10,
      'byDate': <String, dynamic>{},
      'readAyahs': <int>[],
      'bookmarks': <String, dynamic>{},
      'bookmarkCollections': <String>[],
      'notes': <String, dynamic>{},
      'lastRead': {'surah': surah, 'ayah': ayah, 'name': 'S$surah'},
      'circle': <dynamic>[],
      'freezesAvailable': 2,
      'frozenDates': <String>[],
      'pausedUntil': null,
      'challenges': <String, dynamic>{},
      'gemLikes': <String>[],
      'gemComments': <String, dynamic>{},
      'readPages': <int>[],
      'settings': {'translation': 'bn.rwwad'},
    };

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('monotonic resume across sessions', () {
    setUp(() => SharedPreferences.setMockInitialValues({}));

    test('opening an earlier surah in regular mode never rewinds place', () {
      final store = AppStore();
      store.setLastRead(36, 58, 'Yaa-Seen');
      // Reader dispose/background flush for an earlier surah opened
      // and left without advancing past the saved place.
      store.recordReadingProgress(surah: 2, ayah: 1, name: 'Al-Baqara');
      expect(store.lastRead, {'surah': 36, 'ayah': 58, 'name': 'Yaa-Seen'});
    });

    test('earlier ayah in the same surah never rewinds place', () {
      final store = AppStore();
      store.setLastRead(36, 58, 'Yaa-Seen');
      store.recordReadingProgress(surah: 36, ayah: 10, name: 'Yaa-Seen');
      expect(store.lastRead?['ayah'], 58);
    });

    test('advancing past the saved place still moves it forward', () {
      final store = AppStore();
      store.setLastRead(36, 58, 'Yaa-Seen');
      store.recordReadingProgress(surah: 36, ayah: 59, name: 'Yaa-Seen');
      expect(store.lastRead?['ayah'], 59);
      store.recordReadingProgress(surah: 37, ayah: 1, name: 'As-Saaffaat');
      expect(store.lastRead?['surah'], 37);
    });

    test('reading earlier ayahs still counts toward today', () {
      final store = AppStore();
      store.setLastRead(36, 58, 'Yaa-Seen');
      store.recordReadingProgress(
        surah: 2,
        ayah: 1,
        name: 'Al-Baqara',
        passedAyahs: [(global: 8, arabic: 'الم', page: 2)],
      );
      expect(store.today.verses, 1);
      expect(store.readAyahs, contains(8));
      expect(store.lastRead?['surah'], 36);
    });

    testWidgets('open earlier surah, leave, saved place unchanged',
        (tester) async {
      final store = AppStore();
      store.setLastRead(36, 58, 'Yaa-Seen');
      await tester.pumpWidget(
        MaterialApp(
          theme: oqTheme(Brightness.dark),
          home: ReaderScreen(
            store: store,
            api: FakeApi(),
            surah: 26,
            initialAyah: 1,
          ),
        ),
      );
      await tester.pumpAndSettle();
      // Leave without reading (dispose flush).
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
      expect(store.lastRead, {'surah': 36, 'ayah': 58, 'name': 'Yaa-Seen'});
    });
  });

  group('backup merge never rewinds resume', () {
    test('merging an older backup keeps the further place', () {
      final merged = mergePayloads(
        payloadWithLastRead(36, 58),
        payloadWithLastRead(2, 1),
      );
      expect((merged['lastRead'] as Map)['surah'], 36);
      expect((merged['lastRead'] as Map)['ayah'], 58);
    });

    test('merging a further-ahead backup takes its place', () {
      final merged = mergePayloads(
        payloadWithLastRead(2, 1),
        payloadWithLastRead(36, 58),
      );
      expect((merged['lastRead'] as Map)['surah'], 36);
    });

    test('invalid incoming place is ignored', () {
      final incoming = payloadWithLastRead(36, 58);
      incoming['lastRead'] = {'surah': 999, 'ayah': 1, 'name': 'Bad'};
      final merged = mergePayloads(payloadWithLastRead(2, 1), incoming);
      expect((merged['lastRead'] as Map)['surah'], 2);
    });
  });

  group('atomic validated restore', () {
    setUp(() => SharedPreferences.setMockInitialValues({}));

    test('bad notes key throws and leaves the store untouched', () {
      final store = AppStore();
      store.setLastRead(36, 58, 'Yaa-Seen');
      store.goal = 25;
      store.readAyahs = {1, 2, 3};
      final bad = payloadWithLastRead(2, 1);
      bad['goal'] = 99;
      bad['readAyahs'] = [7, 8];
      bad['notes'] = {'not-a-number': 'boom'};
      expect(() => store.importJson(bad), throwsA(anything));
      expect(store.goal, 25);
      expect(store.readAyahs, {1, 2, 3});
      expect(store.lastRead?['surah'], 36);
    });

    test('out-of-range values are clamped or dropped, not kept', () {
      final store = AppStore();
      final p = payloadWithLastRead(999, 1);
      p['goal'] = -5;
      p['readAyahs'] = [0, 1, 6236, 6237, 99999];
      p['readPages'] = [0, 1, 604, 605];
      p['mushafPage'] = 9999;
      p['settings'] = {
        'translation': 'xx.bad',
        'reciter': 'xx.bad',
        'fontSize': 500,
        'reminderTime': '99:99',
      };
      store.importJson(p);
      expect(store.goal, greaterThanOrEqualTo(1));
      expect(store.readAyahs, {1, 6236});
      expect(store.totalVerses, 2);
      expect(store.readPages, {1, 604});
      expect(store.mushafPage, 604);
      expect(store.translation, 'bn.rwwad');
      expect(store.reciter, 'ar.alafasy');
      expect(store.fontSize, 44);
      expect(store.reminderTime, '07:00');
      expect(store.lastRead, isNull);
    });
  });

  group('corrupt local state quarantine', () {
    test('corrupt document is quarantined, not silently wiped', () async {
      SharedPreferences.setMockInitialValues({
        'openquran-habit-v2': '{not json',
      });
      final store = AppStore();
      await store.load();
      final prefs = await SharedPreferences.getInstance();
      expect(store.recoveredFromCorruptState, isTrue);
      final quarantined = prefs
          .getKeys()
          .where((k) => k.startsWith(AppStore.quarantineKeyPrefix))
          .toList();
      expect(quarantined, isNotEmpty);
      expect(prefs.getString(quarantined.first), '{not json');
    });

    test('quarantined copies are capped at the newest three', () async {
      SharedPreferences.setMockInitialValues({
        'openquran-habit-v2': '{not json',
        '${AppStore.quarantineKeyPrefix}2026-01-01T00:00:00.000Z': 'a',
        '${AppStore.quarantineKeyPrefix}2026-01-02T00:00:00.000Z': 'b',
        '${AppStore.quarantineKeyPrefix}2026-01-03T00:00:00.000Z': 'c',
      });
      final store = AppStore();
      await store.load();
      final prefs = await SharedPreferences.getInstance();
      final quarantined = prefs
          .getKeys()
          .where((k) => k.startsWith(AppStore.quarantineKeyPrefix))
          .toList();
      expect(quarantined, hasLength(3));
      expect(
        prefs.getString(
          '${AppStore.quarantineKeyPrefix}2026-01-01T00:00:00.000Z',
        ),
        isNull,
      );
    });

    test('structurally invalid document is quarantined too', () async {
      SharedPreferences.setMockInitialValues({
        'openquran-habit-v2': jsonEncode({
          'notes': {'x': 'y'}
        }),
      });
      final store = AppStore();
      await store.load();
      expect(store.recoveredFromCorruptState, isTrue);
    });
  });

  group('offline-first reader data', () {
    test('bundled Bengali with transliteration off makes no request', () async {
      SharedPreferences.setMockInitialValues({});
      var requests = 0;
      final api = QuranApi(
        client: MockClient((_) async {
          requests++;
          throw const SocketExceptionStub();
        }),
      );
      final data = await api.fetchSurah(
        112,
        'bn.rwwad',
        includeTranslit: false,
      );
      expect(requests, 0);
      expect(data.ayahs.length, 4);
      expect(data.ayahs.first.arabic, isNotEmpty);
      expect(data.ayahs.first.translation, isNotEmpty);
      expect(data.ayahs.first.translit, isEmpty);
    });

    test('bundled reading does not wait on a hanging network', () async {
      SharedPreferences.setMockInitialValues({});
      final never = Completer<http.Response>();
      final api = QuranApi(client: MockClient((_) => never.future));
      final data = await api
          .fetchSurah(112, 'bn.rwwad')
          .timeout(const Duration(seconds: 5));
      expect(data.ayahs.length, 4);
      expect(data.ayahs.first.translation, isNotEmpty);
      expect(data.ayahs.first.translit, isEmpty);
    });

    test('cached transliteration is served without network', () async {
      final edition = {
        'data': [
          {
            'ayahs': [
              for (var i = 1; i <= 4; i++)
                {'numberInSurah': i, 'text': 'translit $i'},
            ],
          },
        ],
      };
      SharedPreferences.setMockInitialValues({
        'cache-surah-112-bn.rwwad': jsonEncode(edition),
      });
      final api = QuranApi(
        client: MockClient((_) async => throw const SocketExceptionStub()),
      );
      final data = await api.fetchSurah(112, 'bn.rwwad');
      expect(data.ayahs.first.translit, 'translit 1');
      expect(data.ayahs.last.translit, 'translit 4');
    });

    test('malformed edition is neither used nor cached on refresh', () async {
      SharedPreferences.setMockInitialValues({});
      final bad = {
        'data': [
          {
            'ayahs': [
              {'numberInSurah': 1, 'text': 'only one'},
            ],
          },
        ],
      };
      final api = QuranApi(
        client: MockClient(
          (_) async => http.Response(jsonEncode(bad), 200),
        ),
      );
      final refreshed = await api.refreshSurah(112, 'bn.rwwad');
      expect(refreshed, isNull);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('cache-surah-112-bn.rwwad'), isNull);
    });

    test('valid refresh returns transliteration and caches it', () async {
      SharedPreferences.setMockInitialValues({});
      final good = {
        'data': [
          {
            'ayahs': [
              for (var i = 1; i <= 4; i++)
                {'numberInSurah': i, 'text': 'translit $i'},
            ],
          },
        ],
      };
      final api = QuranApi(
        client: MockClient(
          (_) async => http.Response(jsonEncode(good), 200),
        ),
      );
      final refreshed = await api.refreshSurah(112, 'bn.rwwad');
      expect(refreshed, isNotNull);
      expect(refreshed!.ayahs.first.translit, 'translit 1');
      expect(refreshed.ayahs.first.translation, isNotEmpty);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('cache-surah-112-bn.rwwad'), isNotNull);
    });
  });

  group('visible-only reading timer', () {
    test('accumulator counts only visible foreground ticks', () {
      final acc = ReadingSecondsAccumulator();
      // Hidden tab / background: nothing counts, nothing flushes.
      for (var i = 0; i < 12; i++) {
        expect(acc.tick(visible: false, foreground: true), 0);
        expect(acc.tick(visible: true, foreground: false), 0);
      }
      expect(acc.flush(), 0);
      // Visible + foreground: batches, flushing at 30s.
      var flushed = 0;
      for (var i = 0; i < 6; i++) {
        flushed += acc.tick(visible: true, foreground: true);
      }
      expect(flushed, 30);
      expect(acc.tick(visible: true, foreground: true), 0);
      expect(acc.flush(), 5);
      expect(acc.flush(), 0);
    });

    test('only the topmost reading surface counts', () {
      final underneath = ReadingSurfaceGate.claim();
      final onTop = ReadingSurfaceGate.claim();
      expect(ReadingSurfaceGate.isTop(underneath), isFalse);
      expect(ReadingSurfaceGate.isTop(onTop), isTrue);
      ReadingSurfaceGate.release(onTop);
      expect(ReadingSurfaceGate.isTop(underneath), isTrue);
      ReadingSurfaceGate.release(underneath);
    });
  });
}

class SocketExceptionStub implements Exception {
  const SocketExceptionStub();
}
