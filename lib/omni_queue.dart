import 'dart:convert';
import 'dart:math';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'state.dart';

/// One-way OpenQuran -> Omni-Core reading integration, offline-first.
///
/// Regular reading only: activity reaches this queue through
/// [AppStore.activityListener], which is emitted by the store methods
/// that regular reading uses (mark ayah read, reading timer, mark
/// mushaf page read). Free reading never calls those methods (see
/// free_reading.dart / ReaderScreen.freeMode), so free reading writes
/// nothing here and cannot disturb regular history or Omni stats.
///
/// Events are aggregated into one pending event per calendar day and
/// persisted on-device (SharedPreferences) until exported or synced.
/// Nothing is sent anywhere unless the user configures an Omni server
/// URL + scoped token and syncs (manually, or automatically on app
/// start when configured). The integration is one-way: OpenQuran
/// never reads anything back from Omni.
///
/// ## Payload format (version 1)
///
/// Export/share and the sync POST body use the same JSON document:
///
/// ```json
/// {
///   "schema": "openquran.omni.reading-events",
///   "version": 1,
///   "exported_at": "2026-12-16T19:30:00.000Z",
///   "source": {"app": "OpenQuran", "app_version": "1.0.3"},
///   "events": [
///     {
///       "id": "oq-2026-12-16-9f3ac21b",
///       "date": "2026-12-16",
///       "minutes": 12.5,
///       "seconds": 750,
///       "ayahs": 20,
///       "pages": [1, 2],
///       "page_count": 2,
///       "surah_range": {
///         "from": {"surah": 1, "ayah": 1},
///         "to": {"surah": 2, "ayah": 5}
///       }
///     }
///   ]
/// }
/// ```
///
/// - `id` is stable for a pending day-event and unique per event, so
///   Omni can deduplicate retries by id. After an event is
///   acknowledged and cleared, later reading the same day creates a
///   new event with a new id.
/// - `date` is the reader's local calendar day (yyyy-MM-dd).
/// - `minutes` is `seconds / 60` rounded to 2 decimals; `seconds` is
///   the exact accumulated regular-reading time.
/// - `ayahs` counts ayahs newly marked read that day (un-marking
///   decrements, floored at 0). `pages` is the sorted set of mushaf
///   pages touched; `page_count` is its length.
/// - `surah_range` spans the lowest to highest ayah marked read that
///   day, or null if no ayah was marked (e.g. mushaf-only reading).
///
/// ## Sync contract
///
/// `POST {serverUrl}/api/integrations/openquran/reading-events` with
/// headers `Authorization: Bearer <scoped token>`, `x-omnicore: 1`,
/// `Content-Type: application/json`, body as above. Any 2xx response
/// acknowledges delivery: if the JSON response body contains
/// `accepted_ids` (or `acked_ids`), only those events are cleared;
/// otherwise all sent events are cleared. Non-2xx or a network error
/// keeps the whole queue for a later retry. See
/// docs/OMNI_INTEGRATION.md.

const String kOmniSchema = 'openquran.omni.reading-events';
const int kOmniPayloadVersion = 1;
const String kOmniSyncPath = '/api/integrations/openquran/reading-events';

class OmniReadingEvent {
  OmniReadingEvent({
    required this.id,
    required this.date,
    this.seconds = 0,
    this.ayahs = 0,
    Set<int>? pages,
    this.fromGlobal,
    this.fromSurah,
    this.fromAyah,
    this.toGlobal,
    this.toSurah,
    this.toAyah,
  }) : pages = pages ?? <int>{};

  final String id;

  /// Local calendar day, yyyy-MM-dd.
  final String date;
  int seconds;
  int ayahs;
  Set<int> pages;
  int? fromGlobal;
  int? fromSurah;
  int? fromAyah;
  int? toGlobal;
  int? toSurah;
  int? toAyah;

  double get minutes => (seconds / 60 * 100).round() / 100;
  bool get isEmpty => seconds <= 0 && ayahs <= 0 && pages.isEmpty;

  Map<String, dynamic> toJson() => {
        'id': id,
        'date': date,
        'minutes': minutes,
        'seconds': seconds,
        'ayahs': ayahs,
        'pages': pages.toList()..sort(),
        'page_count': pages.length,
        'surah_range': fromSurah == null
            ? null
            : {
                'from': {'surah': fromSurah, 'ayah': fromAyah},
                'to': {'surah': toSurah, 'ayah': toAyah},
              },
      };

  /// Full internal form (queue persistence; keeps global numbers so
  /// the range can keep widening after an app restart).
  Map<String, dynamic> toStoredJson() => {
        ...toJson(),
        'from_global': fromGlobal,
        'to_global': toGlobal,
      };

  factory OmniReadingEvent.fromStoredJson(Map<String, dynamic> j) {
    final range = j['surah_range'] as Map?;
    final from = range?['from'] as Map?;
    final to = range?['to'] as Map?;
    return OmniReadingEvent(
      id: '${j['id']}',
      date: '${j['date']}',
      seconds: (j['seconds'] as num?)?.toInt() ?? 0,
      ayahs: (j['ayahs'] as num?)?.toInt() ?? 0,
      pages: ((j['pages'] as List?) ?? const [])
          .map((e) => (e as num).toInt())
          .toSet(),
      fromGlobal: (j['from_global'] as num?)?.toInt(),
      fromSurah: (from?['surah'] as num?)?.toInt(),
      fromAyah: (from?['ayah'] as num?)?.toInt(),
      toGlobal: (j['to_global'] as num?)?.toInt(),
      toSurah: (to?['surah'] as num?)?.toInt(),
      toAyah: (to?['ayah'] as num?)?.toInt(),
    );
  }
}

/// Pure queue logic: aggregation, payload building, ack clearing.
/// Persistence and HTTP live in [OmniService].
class OmniQueue {
  OmniQueue({List<OmniReadingEvent>? events, Random? random})
      : events = events ?? [],
        _random = random ?? Random.secure();

  final List<OmniReadingEvent> events;
  final Random _random;

  OmniReadingEvent? eventForDate(String date) {
    for (final e in events) {
      if (e.date == date) return e;
    }
    return null;
  }

  String _newId(String date) {
    final suffix = List.generate(
      4,
      (_) => _random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
    return 'oq-$date-$suffix';
  }

  /// Record one regular-reading activity update into [date]'s pending
  /// event (created on first activity). Returns the event, or null if
  /// the update carried nothing (e.g. un-marking with no pending
  /// event, which must not create a negative/empty event).
  OmniReadingEvent? record({
    required String date,
    int ayahsDelta = 0,
    int secondsDelta = 0,
    List<int> pages = const [],
    int? global,
    int? surah,
    int? ayah,
  }) {
    var event = eventForDate(date);
    if (event == null) {
      if (ayahsDelta <= 0 && secondsDelta <= 0 && pages.isEmpty) return null;
      event = OmniReadingEvent(id: _newId(date), date: date);
      events.add(event);
    }
    event.seconds = max(0, event.seconds + secondsDelta);
    event.ayahs = max(0, event.ayahs + ayahsDelta);
    event.pages.addAll(pages.where((p) => p >= 1 && p <= 604));
    if (global != null && surah != null && ayah != null && ayahsDelta > 0) {
      if (event.fromGlobal == null || global < event.fromGlobal!) {
        event.fromGlobal = global;
        event.fromSurah = surah;
        event.fromAyah = ayah;
      }
      if (event.toGlobal == null || global > event.toGlobal!) {
        event.toGlobal = global;
        event.toSurah = surah;
        event.toAyah = ayah;
      }
    }
    return event;
  }

  List<OmniReadingEvent> get pending => events.where((e) => !e.isEmpty).toList()
    ..sort((a, b) => a.date.compareTo(b.date));

  Map<String, dynamic> payload({required String appVersion, DateTime? now}) => {
        'schema': kOmniSchema,
        'version': kOmniPayloadVersion,
        'exported_at': (now ?? DateTime.now()).toUtc().toIso8601String(),
        'source': {'app': 'OpenQuran', 'app_version': appVersion},
        'events': pending.map((e) => e.toJson()).toList(),
      };

  String payloadJson({required String appVersion, DateTime? now}) =>
      const JsonEncoder.withIndent('  ')
          .convert(payload(appVersion: appVersion, now: now));

  /// Clear acknowledged events by id. Returns how many were removed.
  int clearAcked(Iterable<String> ids) {
    final idSet = ids.toSet();
    final before = events.length;
    events.removeWhere((e) => idSet.contains(e.id));
    return before - events.length;
  }

  String encodeStored() =>
      jsonEncode(events.map((e) => e.toStoredJson()).toList());

  static OmniQueue decodeStored(String? raw) {
    if (raw == null || raw.isEmpty) return OmniQueue();
    try {
      final list = jsonDecode(raw) as List;
      return OmniQueue(
        events: list
            .whereType<Map>()
            .map((e) => OmniReadingEvent.fromStoredJson(
                  Map<String, dynamic>.from(e),
                ))
            .toList(),
      );
    } catch (_) {
      // Corrupt queue file: start empty rather than crash reading.
      return OmniQueue();
    }
  }
}

class OmniSettings {
  OmniSettings({this.serverUrl = '', this.token = ''});

  String serverUrl;

  /// Scoped Omni token. Stored only on this device, never included in
  /// backups/exports. Use a scoped, revocable token, not a main token.
  String token;

  bool get isConfigured =>
      serverUrl.trim().isNotEmpty && token.trim().isNotEmpty;

  Uri? get syncUri {
    final base = serverUrl.trim().replaceAll(RegExp(r'/+$'), '');
    if (base.isEmpty) return null;
    return Uri.tryParse('$base$kOmniSyncPath');
  }

  Map<String, dynamic> toJson() => {'serverUrl': serverUrl, 'token': token};

  factory OmniSettings.fromJson(Map<String, dynamic> j) => OmniSettings(
        serverUrl: j['serverUrl'] as String? ?? '',
        token: j['token'] as String? ?? '',
      );
}

class OmniSyncResult {
  const OmniSyncResult({
    required this.ok,
    required this.message,
    this.cleared = 0,
    this.remaining = 0,
  });

  final bool ok;
  final String message;
  final int cleared;
  final int remaining;
}

/// Injectable HTTP sender so sync logic is testable offline.
typedef OmniHttpPost = Future<http.Response> Function(
  Uri url,
  Map<String, String> headers,
  String body,
);

Future<http.Response> _defaultPost(
  Uri url,
  Map<String, String> headers,
  String body,
) =>
    http
        .post(url, headers: headers, body: body)
        .timeout(const Duration(seconds: 20));

/// Device service: owns the persisted queue + settings and sync.
/// Deliberately separate from AppStore.exportJson so the Omni token
/// and queue never leak into backup files.
class OmniService {
  OmniService._();
  static final OmniService instance = OmniService._();

  static const _queueKey = 'openquran-omni-queue-v1';
  static const _settingsKey = 'openquran-omni-settings-v1';

  OmniQueue queue = OmniQueue();
  OmniSettings settings = OmniSettings();
  bool _loaded = false;
  String? lastStatus;

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    queue = OmniQueue.decodeStored(prefs.getString(_queueKey));
    final rawSettings = prefs.getString(_settingsKey);
    if (rawSettings != null) {
      try {
        settings = OmniSettings.fromJson(
          Map<String, dynamic>.from(jsonDecode(rawSettings) as Map),
        );
      } catch (_) {
        settings = OmniSettings();
      }
    }
    _loaded = true;
  }

  Future<void> _persistQueue() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_queueKey, queue.encodeStored());
  }

  Future<void> saveSettings(OmniSettings value) async {
    settings = value;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_settingsKey, jsonEncode(value.toJson()));
  }

  /// [AppStore.activityListener] target. Regular reading only; free
  /// reading never triggers this (see file doc).
  void record({
    int ayahsDelta = 0,
    int secondsDelta = 0,
    List<int> pages = const [],
    int? global,
    int? surah,
    int? ayah,
  }) {
    if (!_loaded) return;
    final event = queue.record(
      date: dayKey(DateTime.now()),
      ayahsDelta: ayahsDelta,
      secondsDelta: secondsDelta,
      pages: pages,
      global: global,
      surah: surah,
      ayah: ayah,
    );
    if (event != null) _persistQueue();
  }

  Future<void> clearQueue() async {
    queue.events.clear();
    await _persistQueue();
  }

  /// Remove queue + settings (token) from this device. Used by
  /// "Reset everything".
  Future<void> wipe() async {
    queue = OmniQueue();
    settings = OmniSettings();
    lastStatus = null;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_queueKey);
    await prefs.remove(_settingsKey);
  }

  /// POST the pending queue to Omni. Clears only acknowledged events.
  Future<OmniSyncResult> syncNow({
    required String appVersion,
    OmniHttpPost post = _defaultPost,
  }) async {
    final pending = queue.pending;
    if (pending.isEmpty) {
      return const OmniSyncResult(
        ok: true,
        message: 'Nothing waiting to send to Omni.',
      );
    }
    final uri = settings.syncUri;
    if (!settings.isConfigured || uri == null) {
      return OmniSyncResult(
        ok: false,
        message: 'Set your Omni server URL and scoped token first. '
            '${pending.length} day(s) stay queued on this device.',
        remaining: pending.length,
      );
    }
    final sentIds = pending.map((e) => e.id).toList();
    final http.Response response;
    try {
      response = await post(
        uri,
        {
          'Authorization': 'Bearer ${settings.token.trim()}',
          'x-omnicore': '1',
          'Content-Type': 'application/json',
        },
        queue.payloadJson(appVersion: appVersion),
      );
    } catch (e) {
      // Offline / unreachable: keep everything queued.
      lastStatus = 'Omni unreachable; queue kept for retry.';
      return OmniSyncResult(
        ok: false,
        message: 'Could not reach Omni ($e). '
            '${pending.length} day(s) stay queued; nothing was lost.',
        remaining: pending.length,
      );
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      lastStatus = 'Omni returned HTTP ${response.statusCode}; queue kept.';
      return OmniSyncResult(
        ok: false,
        message: 'Omni returned HTTP ${response.statusCode}. '
            'Check the server URL and scoped token. Queue kept.',
        remaining: pending.length,
      );
    }
    // Acknowledged: honour an explicit accepted-id list if present.
    var acked = sentIds;
    try {
      final body = jsonDecode(response.body);
      if (body is Map) {
        final ids = body['accepted_ids'] ?? body['acked_ids'];
        if (ids is List) acked = ids.map((e) => '$e').toList();
      }
    } catch (_) {
      // Empty/plain 2xx body acknowledges everything sent.
    }
    final cleared = queue.clearAcked(acked);
    await _persistQueue();
    final remaining = queue.pending.length;
    lastStatus = 'Sent $cleared day(s) to Omni.';
    return OmniSyncResult(
      ok: true,
      message: remaining == 0
          ? 'Sent $cleared day(s) of reading to Omni. Queue is empty.'
          : 'Omni accepted $cleared day(s); $remaining still queued.',
      cleared: cleared,
      remaining: remaining,
    );
  }
}
