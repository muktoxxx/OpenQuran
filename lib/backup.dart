import 'dart:convert';

import 'package:crypto/crypto.dart';

import 'state.dart';

/// Versioned backup file format, shared by local file export and cloud
/// restore points:
///
/// ```json
/// {
///   "schema_version": 1,
///   "app_version": "1.0.0",
///   "exported_at": "2026-12-11T16:00:00.000Z",
///   "checksum": "<sha256 of canonical payload JSON>",
///   "payload": { ...AppStore.exportJson()... }
/// }
/// ```
///
/// A backup contains the user's progress, bookmarks and notes. Treat the
/// file like a diary: anyone with the file can read it.
const int kBackupSchemaVersion = 1;
const String kAppVersion = '1.0.16';

class BackupException implements Exception {
  BackupException(this.message);
  final String message;
  @override
  String toString() => message;
}

class BackupFile {
  BackupFile({
    required this.schemaVersion,
    required this.appVersion,
    required this.exportedAt,
    required this.checksum,
    required this.payload,
  });

  final int schemaVersion;
  final String appVersion;
  final DateTime exportedAt;
  final String checksum;
  final Map<String, dynamic> payload;

  Map<String, dynamic> toJson() => {
        'schema_version': schemaVersion,
        'app_version': appVersion,
        'exported_at': exportedAt.toUtc().toIso8601String(),
        'checksum': checksum,
        'payload': payload,
      };

  String encode() => const JsonEncoder.withIndent('  ').convert(toJson());

  BackupSummary get summary => summarizePayload(payload, exportedAt);
}

class BackupSummary {
  const BackupSummary({
    required this.exportedAt,
    required this.readVerses,
    required this.bookmarks,
    required this.notes,
    required this.readingDays,
    required this.goal,
  });

  final DateTime exportedAt;
  final int readVerses;
  final int bookmarks;
  final int notes;
  final int readingDays;
  final int goal;

  String describe() =>
      'Exported ${dayKey(exportedAt)} · $readVerses verses read · '
      '$readingDays reading days · $bookmarks bookmarks · $notes notes · '
      'goal $goal/day';
}

String backupChecksum(Map<String, dynamic> payload) =>
    sha256.convert(utf8.encode(jsonEncode(payload))).toString();

BackupFile makeBackup(Map<String, dynamic> payload, {DateTime? now}) {
  return BackupFile(
    schemaVersion: kBackupSchemaVersion,
    appVersion: kAppVersion,
    exportedAt: now ?? DateTime.now(),
    checksum: backupChecksum(payload),
    payload: payload,
  );
}

/// Parse + validate a backup. Throws [BackupException] with a clear,
/// user-facing message on any problem; never returns partial data.
BackupFile parseBackup(String text) {
  final Object? decoded;
  try {
    decoded = jsonDecode(text);
  } catch (_) {
    throw BackupException(
      'That file is not valid JSON, so it is not an OpenQuran Habit backup.',
    );
  }
  if (decoded is! Map) {
    throw BackupException('That file is not an OpenQuran Habit backup.');
  }
  final j = Map<String, dynamic>.from(decoded);

  // Accept a bare payload (the old clipboard export) by wrapping it.
  if (!j.containsKey('payload') && j.containsKey('byDate')) {
    final payload = j;
    _validatePayloadShape(payload);
    return BackupFile(
      schemaVersion: kBackupSchemaVersion,
      appVersion: 'legacy',
      exportedAt: DateTime.now(),
      checksum: backupChecksum(payload),
      payload: payload,
    );
  }

  final schema = (j['schema_version'] as num?)?.toInt();
  if (schema == null) {
    throw BackupException(
      'That file is missing its backup schema version. '
      'It may not be an OpenQuran Habit backup.',
    );
  }
  if (schema > kBackupSchemaVersion) {
    throw BackupException(
      'That backup was made by a newer version of the app '
      '(schema $schema). Update the app, then try again.',
    );
  }
  final payloadRaw = j['payload'];
  if (payloadRaw is! Map) {
    throw BackupException('That backup file is corrupt (missing payload).');
  }
  final payload = Map<String, dynamic>.from(payloadRaw);
  _validatePayloadShape(payload);

  final checksum = j['checksum'] as String?;
  if (checksum == null || checksum != backupChecksum(payload)) {
    throw BackupException(
      'That backup file failed its integrity check (checksum mismatch). '
      'It may be corrupted or edited, so nothing was restored.',
    );
  }
  return BackupFile(
    schemaVersion: schema,
    appVersion: j['app_version'] as String? ?? 'unknown',
    exportedAt:
        DateTime.tryParse(j['exported_at'] as String? ?? '') ?? DateTime.now(),
    checksum: checksum,
    payload: payload,
  );
}

void _validatePayloadShape(Map<String, dynamic> p) {
  bool isMapOrNull(Object? v) => v == null || v is Map;
  bool isListOrNull(Object? v) => v == null || v is List;
  if (!isMapOrNull(p['byDate']) ||
      !isListOrNull(p['readAyahs']) ||
      !isMapOrNull(p['bookmarks']) ||
      !isListOrNull(p['bookmarkCollections']) ||
      !isMapOrNull(p['notes']) ||
      !isMapOrNull(p['settings'])) {
    throw BackupException(
      'That backup file has an unexpected shape and cannot be restored.',
    );
  }
  final byDate = (p['byDate'] as Map?) ?? const {};
  for (final v in byDate.values) {
    if (v is! Map) {
      throw BackupException('That backup file is corrupt (reading days).');
    }
  }
}

BackupSummary summarizePayload(
  Map<String, dynamic> payload,
  DateTime exportedAt,
) {
  return BackupSummary(
    exportedAt: exportedAt,
    readVerses: ((payload['readAyahs'] as List?) ?? const []).length,
    bookmarks: ((payload['bookmarks'] as Map?) ?? const {}).length,
    notes: ((payload['notes'] as Map?) ?? const {}).length,
    readingDays: ((payload['byDate'] as Map?) ?? const {}).length,
    goal: (payload['goal'] as num?)?.toInt() ?? 10,
  );
}

enum RestoreMode { replace, merge }

/// Merge two export payloads. Rules (documented for users):
/// - read ayahs, read pages, frozen dates, gem likes: union
/// - bookmarks, notes: union; the incoming copy wins on conflict
///   (legacy global-keyed bookmarks migrate on import; if both a
///   legacy and a new entry exist for one ayah, the new one wins)
/// - bookmark collections: union
/// - reading days: per day, the maximum of verses/seconds/hasanat/bonus,
///   pages unioned (so restoring never reduces a day's progress)
/// - local circle: union by name, maximum verses
/// - challenges: union, earliest start date kept
/// - gem comments: union, duplicates removed
/// - goal, settings, reminder, theme: **current device wins** (restore
///   should not silently change how this device is set up)
/// - last-read place: whichever side is further through the Quran;
///   merging an older backup never rewinds Continue
/// - onboarding: complete if either side completed it
Map<String, dynamic> mergePayloads(
  Map<String, dynamic> current,
  Map<String, dynamic> incoming,
) {
  List<dynamic> unionList(String key) {
    final seen = <String>{};
    final out = <dynamic>[];
    for (final v in [
      ...((current[key] as List?) ?? const []),
      ...((incoming[key] as List?) ?? const []),
    ]) {
      if (seen.add('$v')) out.add(v);
    }
    return out;
  }

  Map<String, dynamic> unionMap(String key) => {
        ...((current[key] as Map?) ?? const {}).map(
          (k, v) => MapEntry('$k', v),
        ),
        ...((incoming[key] as Map?) ?? const {}).map(
          (k, v) => MapEntry('$k', v),
        ),
      };

  // Reading days: max per field, pages union.
  final byDate = <String, dynamic>{};
  final allDays = <String>{
    ...((current['byDate'] as Map?) ?? const {}).keys.map((e) => '$e'),
    ...((incoming['byDate'] as Map?) ?? const {}).keys.map((e) => '$e'),
  };
  for (final day in allDays) {
    final a = Map<String, dynamic>.from(
      ((current['byDate'] as Map?)?[day] as Map?) ?? const {},
    );
    final b = Map<String, dynamic>.from(
      ((incoming['byDate'] as Map?)?[day] as Map?) ?? const {},
    );
    int maxField(String f) {
      final av = (a[f] as num?)?.toInt() ?? 0;
      final bv = (b[f] as num?)?.toInt() ?? 0;
      return av > bv ? av : bv;
    }

    final pages = <int>{
      ...((a['pages'] as List?) ?? const []).map((e) => (e as num).toInt()),
      ...((b['pages'] as List?) ?? const []).map((e) => (e as num).toInt()),
    }.toList()
      ..sort();
    final readGlobals = <int>{
      ...((a['readGlobals'] as List?) ?? const [])
          .map((e) => (e as num).toInt()),
      ...((b['readGlobals'] as List?) ?? const [])
          .map((e) => (e as num).toInt()),
    }.toList()
      ..sort();
    final mergedVerses = maxField('verses');
    byDate[day] = {
      'verses':
          mergedVerses > readGlobals.length ? mergedVerses : readGlobals.length,
      'seconds': maxField('seconds'),
      'hasanat': maxField('hasanat'),
      'bonus': maxField('bonus'),
      'pages': pages,
      'readGlobals': readGlobals,
    };
  }

  // Circle: union by name, max verses.
  final circleByName = <String, Map<String, dynamic>>{};
  for (final raw in [
    ...((current['circle'] as List?) ?? const []),
    ...((incoming['circle'] as List?) ?? const []),
  ]) {
    final member = Map<String, dynamic>.from(raw as Map);
    final name = '${member['name']}';
    final existing = circleByName[name];
    if (existing == null) {
      circleByName[name] = member;
    } else {
      for (final f in ['verses', 'weekVerses']) {
        final av = (existing[f] as num?)?.toInt() ?? 0;
        final bv = (member[f] as num?)?.toInt() ?? 0;
        existing[f] = av > bv ? av : bv;
      }
    }
  }

  // Challenges: union, earliest start.
  final challenges = unionMap('challenges');
  final currentChallenges = (current['challenges'] as Map?) ?? const {};
  for (final entry in challenges.entries) {
    final cur = currentChallenges[entry.key];
    if (cur is Map && entry.value is Map) {
      final curStart = '${cur['start']}';
      final incStart = '${(entry.value as Map)['start']}';
      if (curStart.compareTo(incStart) < 0) {
        challenges[entry.key] = Map<String, dynamic>.from(cur);
      }
    }
  }

  // Gem comments: union with dedupe, order preserved.
  final gemComments = <String, List<String>>{};
  for (final source in [current, incoming]) {
    final map = (source['gemComments'] as Map?) ?? const {};
    for (final e in map.entries) {
      final list = gemComments.putIfAbsent('${e.key}', () => []);
      for (final c in (e.value as List?) ?? const []) {
        if (!list.contains('$c')) list.add('$c');
      }
    }
  }

  final merged = Map<String, dynamic>.from(current);
  merged['version'] = current['version'] ?? incoming['version'] ?? 2;
  merged['onboarded'] = (current['onboarded'] as bool? ?? false) ||
      (incoming['onboarded'] as bool? ?? false);
  // goal + settings: current device wins (see doc comment).
  merged['byDate'] = byDate;
  merged['readAyahs'] = unionList('readAyahs');
  merged['bookmarks'] = unionMap('bookmarks');
  merged['bookmarkCollections'] = unionList('bookmarkCollections');
  merged['notes'] = unionMap('notes');
  final currentGlobal = lastReadGlobalOf(current['lastRead']);
  final incomingGlobal = lastReadGlobalOf(incoming['lastRead']);
  merged['lastRead'] = incomingGlobal != null &&
          (currentGlobal == null || incomingGlobal > currentGlobal)
      ? incoming['lastRead']
      : current['lastRead'];
  merged['circle'] = circleByName.values.toList();
  final curFreezes = (current['freezesAvailable'] as num?)?.toInt() ?? 0;
  final incFreezes = (incoming['freezesAvailable'] as num?)?.toInt() ?? 0;
  merged['freezesAvailable'] =
      curFreezes > incFreezes ? curFreezes : incFreezes;
  merged['frozenDates'] = unionList('frozenDates');
  merged['pausedUntil'] = current['pausedUntil'] ?? incoming['pausedUntil'];
  merged['challenges'] = challenges;
  merged['gemLikes'] = unionList('gemLikes');
  merged['gemComments'] = gemComments;
  merged['readPages'] = unionList('readPages');
  return merged;
}

/// Rank leaderboard rows (verses desc, goal days desc, name asc) and
/// assign competition ranks. Pure logic, mirrored by the SQL RPC.
List<Map<String, dynamic>> rankLeaderboard(
  List<Map<String, dynamic>> rows,
) {
  final sorted = [...rows]..sort((a, b) {
      final byVerses = ((b['verses'] as num?)?.toInt() ?? 0).compareTo(
        (a['verses'] as num?)?.toInt() ?? 0,
      );
      if (byVerses != 0) return byVerses;
      final byGoal = ((b['goal_days'] as num?)?.toInt() ?? 0).compareTo(
        (a['goal_days'] as num?)?.toInt() ?? 0,
      );
      if (byGoal != 0) return byGoal;
      return '${a['display_name']}'.compareTo('${b['display_name']}');
    });
  var rank = 0;
  int? lastVerses;
  int? lastGoal;
  for (var i = 0; i < sorted.length; i++) {
    final verses = (sorted[i]['verses'] as num?)?.toInt() ?? 0;
    final goalDays = (sorted[i]['goal_days'] as num?)?.toInt() ?? 0;
    if (verses != lastVerses || goalDays != lastGoal) {
      rank = i + 1;
      lastVerses = verses;
      lastGoal = goalDays;
    }
    sorted[i] = {...sorted[i], 'rank': rank};
  }
  return sorted;
}

/// Merge a remote reading-day row into a local one (max wins), used when
/// pulling synced stats so a sync never reduces local progress.
DayStats mergeDayStats(DayStats local, Map<String, dynamic> remote) {
  int maxInt(int a, Object? b) {
    final bv = (b as num?)?.toInt() ?? 0;
    return a > bv ? a : bv;
  }

  return DayStats(
    verses: maxInt(local.verses, remote['verses']),
    seconds: maxInt(local.seconds, remote['seconds']),
    hasanat: maxInt(local.hasanat, remote['hasanat']),
    bonus: local.bonus,
    pages: {...local.pages}.toList()..sort(),
  );
}
