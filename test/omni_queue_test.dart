import 'dart:convert';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:open_quran_habit/free_reading.dart';
import 'package:open_quran_habit/omni_queue.dart';
import 'package:open_quran_habit/state.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  SharedPreferences.setMockInitialValues({});
  group('OmniQueue aggregation', () {
    test('one pending event per day with minutes/ayahs/pages/range', () {
      final queue = OmniQueue(random: Random(7));
      queue.record(
        date: '2026-12-16',
        ayahsDelta: 1,
        pages: [1],
        global: 1,
        surah: 1,
        ayah: 1,
      );
      queue.record(date: '2026-12-16', secondsDelta: 750);
      queue.record(
        date: '2026-12-16',
        ayahsDelta: 1,
        pages: [2, 1],
        global: 12,
        surah: 2,
        ayah: 5,
      );
      queue.record(date: '2026-12-17', secondsDelta: 60);

      expect(queue.pending, hasLength(2));
      final day = queue.eventForDate('2026-12-16')!;
      expect(day.ayahs, 2);
      expect(day.seconds, 750);
      expect(day.minutes, 12.5);
      expect(day.pages, {1, 2});
      expect(day.fromSurah, 1);
      expect(day.toSurah, 2);
      expect(day.toAyah, 5);

      final payload = queue.payload(appVersion: '1.0.3');
      expect(payload['schema'], kOmniSchema);
      expect(payload['version'], 1);
      final event = (payload['events'] as List).first as Map;
      expect(event['date'], '2026-12-16');
      expect(event['page_count'], 2);
      expect((event['surah_range'] as Map)['to'], {'surah': 2, 'ayah': 5});
    });

    test('un-marking never creates or negates an event', () {
      final queue = OmniQueue(random: Random(1));
      expect(queue.record(date: '2026-12-16', ayahsDelta: -1), isNull);
      expect(queue.pending, isEmpty);
      queue.record(date: '2026-12-16', ayahsDelta: 1);
      queue.record(date: '2026-12-16', ayahsDelta: -5);
      expect(queue.eventForDate('2026-12-16')!.ayahs, 0);
    });

    test('stored queue round-trips and ack clearing is selective', () {
      final queue = OmniQueue(random: Random(3));
      queue.record(date: '2026-12-16', secondsDelta: 300);
      queue.record(date: '2026-12-17', secondsDelta: 300);
      final restored = OmniQueue.decodeStored(queue.encodeStored());
      expect(restored.pending, hasLength(2));
      final firstId = restored.pending.first.id;
      expect(restored.clearAcked([firstId]), 1);
      expect(restored.pending.single.date, '2026-12-17');
      expect(OmniQueue.decodeStored('not json').pending, isEmpty);
    });
  });

  group('regular vs free reading', () {
    test('store activity fires for regular reading only', () {
      final store = AppStore();
      final queue = OmniQueue(random: Random(5));
      store.activityListener = ({
        int ayahsDelta = 0,
        int secondsDelta = 0,
        List<int> pages = const [],
        int? global,
        int? surah,
        int? ayah,
      }) {
        queue.record(
          date: '2026-12-16',
          ayahsDelta: ayahsDelta,
          secondsDelta: secondsDelta,
          pages: pages,
          global: global,
          surah: surah,
          ayah: ayah,
        );
      };

      // Free reading session: adopt moves last-read only, no activity.
      FreeReadingSession(store).adopt(surah: 36, ayah: 1, name: 'Yaa-Seen');
      expect(queue.pending, isEmpty);
      expect(store.totalVerses, 0);

      // Regular reading records.
      store.toggleAyahRead(
        global: 1,
        arabic: 'بسم الله',
        page: 1,
        surah: 1,
        ayah: 1,
      );
      store.addReadingSeconds(120);
      store.togglePageRead(2);
      final event = queue.eventForDate('2026-12-16')!;
      expect(event.ayahs, 1);
      expect(event.seconds, 120);
      expect(event.pages, {1, 2});
    });
  });

  group('OmniService sync', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
    });

    Future<OmniService> loadedService() async {
      final service = OmniService.instance;
      await service.wipe();
      await service.load();
      service.record(secondsDelta: 600, ayahsDelta: 5);
      return service;
    }

    test('2xx with accepted_ids clears only acknowledged', () async {
      final service = await loadedService();
      service.queue.record(date: '2026-12-15', secondsDelta: 60);
      await service.saveSettings(
        OmniSettings(
          serverUrl: 'https://omni.example.com/',
          token: 'scoped-token',
        ),
      );
      final ackId = service.queue.pending.first.id;
      Uri? seenUrl;
      Map<String, String>? seenHeaders;
      final result = await service.syncNow(
        appVersion: '1.0.3',
        post: (url, headers, body) async {
          seenUrl = url;
          seenHeaders = headers;
          final decoded = jsonDecode(body) as Map;
          expect(decoded['schema'], kOmniSchema);
          return http.Response(
            jsonEncode({
              'accepted_ids': [ackId],
            }),
            200,
          );
        },
      );
      expect(result.ok, isTrue);
      expect(result.cleared, 1);
      expect(result.remaining, 1);
      expect(
        seenUrl.toString(),
        'https://omni.example.com$kOmniSyncPath',
      );
      expect(seenHeaders!['Authorization'], 'Bearer scoped-token');
      expect(seenHeaders!['x-omnicore'], '1');
    });

    test('plain 2xx clears all; failure keeps the queue', () async {
      final service = await loadedService();
      await service.saveSettings(
        OmniSettings(serverUrl: 'https://omni.example.com', token: 't'),
      );
      final failed = await service.syncNow(
        appVersion: '1.0.3',
        post: (url, headers, body) async => http.Response('no', 500),
      );
      expect(failed.ok, isFalse);
      expect(service.queue.pending, hasLength(1));

      final offline = await service.syncNow(
        appVersion: '1.0.3',
        post: (url, headers, body) async => throw Exception('offline'),
      );
      expect(offline.ok, isFalse);
      expect(service.queue.pending, hasLength(1));

      final ok = await service.syncNow(
        appVersion: '1.0.3',
        post: (url, headers, body) async => http.Response('', 204),
      );
      expect(ok.ok, isTrue);
      expect(service.queue.pending, isEmpty);
    });

    test('unconfigured sync keeps queue and explains', () async {
      final service = await loadedService();
      final result = await service.syncNow(appVersion: '1.0.3');
      expect(result.ok, isFalse);
      expect(service.queue.pending, hasLength(1));
    });
  });
}
