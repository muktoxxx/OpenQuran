import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:open_quran_habit/backup.dart';
import 'package:open_quran_habit/drive_backup.dart';
import 'package:open_quran_habit/state.dart';

Map<String, dynamic> samplePayload() => {
      'version': 2,
      'onboarded': true,
      'goal': 10,
      'byDate': {
        '2026-12-10': {
          'verses': 12,
          'seconds': 600,
          'hasanat': 1200,
          'bonus': 70,
          'pages': [1, 2],
        },
      },
      'readAyahs': [1, 2, 3],
      'bookmarks': {
        '2': {'surah': 1, 'ayah': 2},
      },
      'notes': {'2': 'a note'},
      'lastRead': {'surah': 1, 'ayah': 3, 'name': 'Al-Faatiha'},
      'circle': [
        {'name': 'Aisha', 'verses': 40, 'weekVerses': 12},
      ],
      'freezesAvailable': 2,
      'frozenDates': <String>[],
      'pausedUntil': null,
      'challenges': {
        'challenge-7': {'start': '2026-12-10', 'ramadan': false},
      },
      'gemLikes': ['gem-mercy'],
      'gemComments': {
        'gem-mercy': ['SubhanAllah'],
      },
      'readPages': [1],
      'settings': {'translation': 'en.sahih', 'darkTheme': true},
    };

void main() {
  group('backup format', () {
    test('encode/decode round-trip preserves payload and summary', () {
      final backup = makeBackup(
        samplePayload(),
        now: DateTime.utc(2026, 12, 11, 16),
      );
      final parsed = parseBackup(backup.encode());
      expect(parsed.schemaVersion, kBackupSchemaVersion);
      expect(parsed.payload['goal'], 10);
      expect(parsed.summary.readVerses, 3);
      expect(parsed.summary.bookmarks, 1);
      expect(parsed.summary.notes, 1);
      expect(parsed.summary.readingDays, 1);
    });

    test('tampered payload fails checksum', () {
      final backup = makeBackup(samplePayload());
      final j = jsonDecode(backup.encode()) as Map<String, dynamic>;
      (j['payload'] as Map)['goal'] = 999;
      expect(
        () => parseBackup(jsonEncode(j)),
        throwsA(isA<BackupException>()),
      );
    });

    test('corrupt and wrong files are rejected clearly', () {
      expect(() => parseBackup('not json'), throwsA(isA<BackupException>()));
      expect(
        () => parseBackup('{"hello": "world"}'),
        throwsA(isA<BackupException>()),
      );
      expect(
        () => parseBackup(
          jsonEncode({
            'schema_version': 99,
            'checksum': 'x',
            'payload': samplePayload(),
          }),
        ),
        throwsA(isA<BackupException>()),
      );
    });

    test('legacy bare payload export is accepted', () {
      final parsed = parseBackup(jsonEncode(samplePayload()));
      expect(parsed.summary.readVerses, 3);
    });

    test('backup filename is cloud-friendly', () {
      expect(
        backupFileName(DateTime(2026, 12, 11, 16, 5)),
        'openquran-backup-20261211-1605.json',
      );
    });
  });

  group('merge logic', () {
    test('merge never reduces progress and unions collections', () {
      final current = samplePayload();
      final incoming = samplePayload();
      incoming['goal'] = 50; // current device settings win
      incoming['readAyahs'] = [3, 4, 5];
      incoming['notes'] = {'5': 'new note'};
      (incoming['byDate'] as Map)['2026-12-10'] = {
        'verses': 5, // less than current 12 -> max wins
        'seconds': 900, // more -> wins
        'hasanat': 100,
        'bonus': 0,
        'pages': [2, 3],
      };
      (incoming['byDate'] as Map)['2026-12-11'] = {
        'verses': 10,
        'seconds': 300,
        'hasanat': 900,
        'bonus': 70,
        'pages': [4],
      };

      final merged = mergePayloads(current, incoming);
      expect(merged['goal'], 10);
      expect((merged['readAyahs'] as List).toSet(), {1, 2, 3, 4, 5});
      expect((merged['notes'] as Map).keys.toSet(), {'2', '5'});
      final day10 = (merged['byDate'] as Map)['2026-12-10'] as Map;
      expect(day10['verses'], 12);
      expect(day10['seconds'], 900);
      expect(day10['hasanat'], 1200);
      expect(day10['pages'], [1, 2, 3]);
      expect((merged['byDate'] as Map).containsKey('2026-12-11'), isTrue);
    });

    test('merge unions per-day readGlobals, verses never drops', () {
      Map<String, dynamic> payload(Map<String, dynamic> day) => {
            'byDate': {'2026-12-10': day},
            'readAyahs': <int>[],
          };
      // New + new, disjoint ayahs same day: union counts both,
      // even though each side's verses field is only 1.
      var merged = mergePayloads(
        payload({
          'verses': 1,
          'pages': <int>[],
          'readGlobals': [8],
        }),
        payload({
          'verses': 1,
          'pages': <int>[],
          'readGlobals': [9],
        }),
      );
      var day = (merged['byDate'] as Map)['2026-12-10'] as Map;
      expect(day['readGlobals'], [8, 9]);
      expect(day['verses'], 2);
      // Old backup (no readGlobals, verses 5) + new (2 ayahs):
      // verses keeps the higher stored number, set is kept.
      merged = mergePayloads(
        payload({'verses': 5, 'pages': <int>[]}),
        payload({
          'verses': 2,
          'pages': <int>[],
          'readGlobals': [8, 9],
        }),
      );
      day = (merged['byDate'] as Map)['2026-12-10'] as Map;
      expect(day['verses'], 5);
      expect(day['readGlobals'], [8, 9]);
      // Old + old: no readGlobals on either side, max verses wins.
      merged = mergePayloads(
        payload({'verses': 3, 'pages': <int>[]}),
        payload({'verses': 7, 'pages': <int>[]}),
      );
      day = (merged['byDate'] as Map)['2026-12-10'] as Map;
      expect(day['verses'], 7);
      expect(day['readGlobals'], <int>[]);
    });

    test('merged payload imports into AppStore', () {
      final store = AppStore();
      store.importJson(samplePayload(), notify: false);
      final merged = mergePayloads(store.exportJson(), samplePayload());
      store.importJson(merged, notify: false);
      expect(store.totalVerses, 3);
      expect(store.notes[2], 'a note');
      expect(store.today.verses, 0); // sample day is in the past
    });
  });

  group('leaderboard ranking', () {
    test('ranks by verses then goal days, ties share rank', () {
      final ranked = rankLeaderboard([
        {'display_name': 'Bilal', 'verses': 50, 'goal_days': 5},
        {'display_name': 'Aisha', 'verses': 70, 'goal_days': 4},
        {'display_name': 'Yusuf', 'verses': 50, 'goal_days': 5},
        {'display_name': 'Maryam', 'verses': 10, 'goal_days': 1},
      ]);
      expect(ranked.map((r) => r['display_name']).toList(), [
        'Aisha',
        'Bilal',
        'Yusuf',
        'Maryam',
      ]);
      expect(ranked.map((r) => r['rank']).toList(), [1, 2, 2, 4]);
    });

    test('mergeDayStats takes max and never reduces', () {
      final local = DayStats(verses: 12, seconds: 100, hasanat: 500);
      final merged = mergeDayStats(local, {
        'verses': 5,
        'seconds': 900,
        'hasanat': 100,
      });
      expect(merged.verses, 12);
      expect(merged.seconds, 900);
      expect(merged.hasanat, 500);
    });
  });
}
