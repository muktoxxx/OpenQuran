import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'bookmarks.dart';

/// Local-first app state + pure habit logic.
///
/// Everything is stored on-device as one JSON document in
/// SharedPreferences. No account, no analytics, no ads.

const List<List<String>> kTranslations = [
  // Bundled offline (default): Rowwad Translation Center via QuranEnc.
  ['bn.rwwad', 'Bengali — Rowwad (offline)'],
  ['en.sahih', 'English — Saheeh International'],
  ['en.asad', 'English — Muhammad Asad'],
  ['en.yusufali', 'English — Yusuf Ali'],
  ['ur.jalandhry', 'Urdu — Fateh Muhammad Jalandhry'],
  ['bn.bengali', 'Bengali — Muhiuddin Khan'],
  ['hi.farooq', 'Hindi — Muhammad Farooq Khan'],
  ['id.indonesian', 'Indonesian'],
  ['ms.basmeih', 'Malay — Abdullah Muhammad Basmeih'],
  ['tr.diyanet', 'Turkish — Diyanet'],
  ['fr.hamidullah', 'French — Muhammad Hamidullah'],
  ['es.cortes', 'Spanish — Julio Cortes'],
  ['de.aburida', 'German — Abu Rida'],
  ['ru.kuliev', 'Russian — Elmir Kuliev'],
  ['fa.makarem', 'Persian — Makarem Shirazi'],
  ['sw.barwani', 'Swahili — Ali Muhsin Al-Barwani'],
  ['ta.tamil', 'Tamil — Jan Turst Foundation'],
  ['ml.abdulhameed', 'Malayalam — Abdul Hameed'],
  ['so.abduh', 'Somali — Mahmud Muhammad Abduh'],
];

const List<List<String>> kReciters = [
  ['ar.alafasy', 'Mishary Rashid Alafasy'],
  ['ar.husary', 'Mahmoud Khalil Al-Husary'],
  ['ar.minshawi', 'Mohamed Siddiq El-Minshawi'],
  ['ar.ahmedajamy', 'Ahmed ibn Ali al-Ajamy'],
  ['ar.mahermuaiqly', 'Maher Al Muaiqly'],
];

const List<List<Object>> kLevels = [
  [0, 'First Step'],
  [50, 'Seedling'],
  [150, 'Consistent'],
  [400, 'Steady Reader'],
  [1000, 'Deep Roots'],
  [2500, 'Halfway Light'],
  [4500, 'Nearly There'],
  [6236, 'Khatm Complete'],
];

String dayKey(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

int arabicLetters(String text) =>
    RegExp(r'[\u0621-\u064A]').allMatches(text).length;

/// Motivational estimate only (10 per Arabic letter). Allah knows best.
int hasanatEstimate(String arabic) => arabicLetters(arabic) * 10;

class DayStats {
  DayStats({
    this.verses = 0,
    this.seconds = 0,
    this.hasanat = 0,
    this.bonus = 0,
    List<int>? pages,
    Set<int>? readGlobals,
  })  : pages = pages ?? <int>[],
        readGlobals = readGlobals ?? <int>{};

  int verses;
  int seconds;
  int hasanat;
  int bonus;
  List<int> pages;

  /// Ayahs counted toward this day. An ayah counts once per day:
  /// re-reading it tomorrow counts toward tomorrow's goal again,
  /// while total progress ([AppStore.readAyahs]) stays unique.
  Set<int> readGlobals;

  Map<String, dynamic> toJson() => {
        'verses': verses,
        'seconds': seconds,
        'hasanat': hasanat,
        'bonus': bonus,
        'pages': pages,
        'readGlobals': readGlobals.toList(),
      };

  factory DayStats.fromJson(Map<String, dynamic> j) => DayStats(
        verses: (j['verses'] as num?)?.toInt() ?? 0,
        seconds: (j['seconds'] as num?)?.toInt() ?? 0,
        hasanat: (j['hasanat'] as num?)?.toInt() ?? 0,
        bonus: (j['bonus'] as num?)?.toInt() ?? 0,
        pages: ((j['pages'] as List?) ?? const [])
            .map((e) => (e as num).toInt())
            .toList(),
        readGlobals: ((j['readGlobals'] as List?) ?? const [])
            .map((e) => (e as num).toInt())
            .toSet(),
      );
}

/// Consecutive days with reading (or a streak freeze), ending today or
/// yesterday. A paused streak is preserved, not extended.
int streakFor(
  Map<String, DayStats> byDate, {
  Set<String> frozenDates = const {},
  DateTime? now,
}) {
  var d = now ?? DateTime.now();
  bool active(DateTime day) =>
      (byDate[dayKey(day)]?.verses ?? 0) > 0 ||
      frozenDates.contains(dayKey(day));
  if (!active(d)) d = d.subtract(const Duration(days: 1));
  var streak = 0;
  while (active(d)) {
    streak++;
    d = d.subtract(const Duration(days: 1));
  }
  return streak;
}

({String name, int? nextAt, String? nextName}) levelFor(int totalVerses) {
  var name = kLevels.first[1] as String;
  int? nextAt;
  String? nextName;
  for (var i = 0; i < kLevels.length; i++) {
    if (totalVerses >= (kLevels[i][0] as int)) {
      name = kLevels[i][1] as String;
      if (i + 1 < kLevels.length) {
        nextAt = kLevels[i + 1][0] as int;
        nextName = kLevels[i + 1][1] as String;
      } else {
        nextAt = null;
        nextName = null;
      }
    }
  }
  return (name: name, nextAt: nextAt, nextName: nextName);
}

class BadgeDef {
  const BadgeDef(
    this.id,
    this.title,
    this.description,
    this.metric,
    this.threshold,
  );
  final String id;
  final String title;
  final String description;
  final String metric; // verses | streak | pages | minutes
  final int threshold;
}

const List<BadgeDef> kBadges = [
  BadgeDef('first-ayah', 'First Ayah', 'Read your first ayah', 'verses', 1),
  BadgeDef('fifty', 'Fifty Verses', 'Read 50 verses in total', 'verses', 50),
  BadgeDef(
    'five-hundred',
    'Five Hundred',
    'Read 500 verses in total',
    'verses',
    500,
  ),
  BadgeDef('khatm', 'Khatm', 'Read all 6,236 verses', 'verses', 6236),
  BadgeDef('streak-3', 'Three Days', 'Keep a 3-day streak', 'streak', 3),
  BadgeDef('streak-7', 'One Week', 'Keep a 7-day streak', 'streak', 7),
  BadgeDef('streak-30', 'One Month', 'Keep a 30-day streak', 'streak', 30),
  BadgeDef('pages-20', 'Twenty Pages', 'Read 20 mushaf pages', 'pages', 20),
  BadgeDef('pages-100', 'Hundred Pages', 'Read 100 mushaf pages', 'pages', 100),
  BadgeDef('hour', 'One Hour', 'Spend 60 minutes reading', 'minutes', 60),
  BadgeDef(
    'ten-hours',
    'Ten Hours',
    'Spend 600 minutes reading',
    'minutes',
    600,
  ),
];

bool badgeUnlocked(
  BadgeDef b, {
  required int verses,
  required int streak,
  required int pages,
  required int minutes,
}) {
  final value = switch (b.metric) {
    'verses' => verses,
    'streak' => streak,
    'pages' => pages,
    _ => minutes,
  };
  return value >= b.threshold;
}

/// Bonus hasanat (estimate) for meeting the daily goal, scaled a little
/// with the goal so bigger goals feel rewarding.
int bonusForGoal(int goal) => 50 + goal * 2;

/// One regular-reading activity update, emitted by [AppStore] for the
/// one-way Omni integration (see omni_queue.dart). Free reading never
/// calls the store methods that emit this, so it never reaches Omni.
typedef ReadingActivity = void Function({
  int ayahsDelta,
  int secondsDelta,
  List<int> pages,
  int? global,
  int? surah,
  int? ayah,
});

class AppStore extends ChangeNotifier {
  static const _prefsKey = 'openquran-habit-v2';

  bool onboarded = false;
  int goal = 10;
  Map<String, DayStats> byDate = {};
  Set<int> readAyahs = {};
  List<Bookmark> bookmarks = [];
  List<String> bookmarkCollections = [];
  Map<int, String> notes = {};
  Map<String, dynamic>? lastRead; // {surah, ayah, name}
  List<Map<String, dynamic>> circle = []; // {name, verses, weekVerses}
  int freezesAvailable = 2;
  Set<String> frozenDates = {};
  String? pausedUntil; // dayKey
  Map<String, Map<String, dynamic>> challenges = {}; // id -> {start, ramadan}
  Set<String> gemLikes = {};
  Map<String, List<String>> gemComments = {};
  int mushafPage = 1;
  bool mushafTajweed = false;
  bool mushafDarkPage = false;
  Set<int> readPages = {};

  // Settings
  String translation = 'bn.rwwad'; // Bengali default (bundled offline)
  String reciter = 'ar.alafasy';
  double fontSize = 30;
  bool darkTheme = true;
  bool showTranslit = true;
  String reminderTime = '07:00';
  bool remindersEnabled = false;

  // Backup bookkeeping (not part of the backup payload itself).
  String? lastBackupAt; // ISO timestamp of last local/cloud backup
  String? backupReminderDismissedAt;

  /// Optional listener for regular-reading activity (Omni queue).
  /// Set by main(); null in tests and when integration is unused.
  ReadingActivity? activityListener;

  DayStats get today => byDate[dayKey(DateTime.now())] ?? DayStats();
  int get totalVerses => readAyahs.length;
  int get totalHasanat =>
      byDate.values.fold(0, (s, d) => s + d.hasanat + d.bonus);
  int get totalSeconds => byDate.values.fold(0, (s, d) => s + d.seconds);
  int get totalMinutes => totalSeconds ~/ 60;
  Set<int> get allPages => {
        for (final d in byDate.values) ...d.pages,
        ...readPages,
      };
  int get streak => streakFor(byDate, frozenDates: frozenDates);
  bool get isPaused =>
      pausedUntil != null &&
      pausedUntil!.compareTo(dayKey(DateTime.now())) >= 0;
  double get goalProgress =>
      goal <= 0 ? 0 : (today.verses / goal).clamp(0.0, 1.0);
  bool get goalMet => today.verses >= goal;
  bool get bonusClaimedToday => today.bonus > 0;

  List<({String label, int verses})> get week {
    final now = DateTime.now();
    const labels = ['S', 'M', 'T', 'W', 'T', 'F', 'S'];
    return List.generate(7, (i) {
      final d = now.subtract(Duration(days: 6 - i));
      return (
        label: labels[d.weekday % 7],
        verses: byDate[dayKey(d)]?.verses ?? 0,
      );
    });
  }

  int get weekVerses => week.fold(0, (s, d) => s + d.verses);

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_prefsKey);
    if (raw != null) {
      try {
        importJson(jsonDecode(raw) as Map<String, dynamic>, notify: false);
      } catch (_) {
        // Corrupt local data: start fresh rather than crash.
      }
    }
    notifyListeners();
  }

  Future<void> _save() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefsKey, jsonEncode(exportJson()));
  }

  void _changed() {
    notifyListeners();
    _save();
  }

  Map<String, dynamic> exportJson() => {
        'version': 3,
        'onboarded': onboarded,
        'goal': goal,
        'byDate': byDate.map((k, v) => MapEntry(k, v.toJson())),
        'readAyahs': readAyahs.toList(),
        'bookmarks': {for (final b in bookmarks) b.id: b.toJson()},
        'bookmarkCollections': bookmarkCollections,
        'notes': notes.map((k, v) => MapEntry('$k', v)),
        'lastRead': lastRead,
        'circle': circle,
        'freezesAvailable': freezesAvailable,
        'frozenDates': frozenDates.toList(),
        'pausedUntil': pausedUntil,
        'challenges': challenges,
        'gemLikes': gemLikes.toList(),
        'gemComments': gemComments,
        'mushafPage': mushafPage,
        'mushafTajweed': mushafTajweed,
        'mushafDarkPage': mushafDarkPage,
        'readPages': readPages.toList(),
        'settings': {
          'translation': translation,
          'reciter': reciter,
          'fontSize': fontSize,
          'darkTheme': darkTheme,
          'showTranslit': showTranslit,
          'reminderTime': reminderTime,
          'remindersEnabled': remindersEnabled,
        },
        'lastBackupAt': lastBackupAt,
        'backupReminderDismissedAt': backupReminderDismissedAt,
      };

  void importJson(Map<String, dynamic> j, {bool notify = true}) {
    onboarded = j['onboarded'] as bool? ?? onboarded;
    goal = (j['goal'] as num?)?.toInt() ?? goal;
    byDate = ((j['byDate'] as Map?) ?? const {}).map(
      (k, v) => MapEntry(
        '$k',
        DayStats.fromJson(Map<String, dynamic>.from(v as Map)),
      ),
    );
    readAyahs = ((j['readAyahs'] as List?) ?? const [])
        .map((e) => (e as num).toInt())
        .toSet();
    // Legacy data (before per-day ayah sets): today's counted ayahs
    // are unknown, so seed today with every ayah already read.
    // Today's verses/hasanat numbers are left as stored (not
    // inflated); the seed only stops an ayah read before the update
    // counting again today, at the cost of not counting a re-read
    // of an older ayah on update day. New ayahs still count today,
    // and from tomorrow re-reading counts normally.
    final rawToday = (j['byDate'] as Map?)?[dayKey(DateTime.now())];
    if (rawToday is Map &&
        rawToday['readGlobals'] == null &&
        ((rawToday['verses'] as num?)?.toInt() ?? 0) > 0) {
      byDate[dayKey(DateTime.now())]?.readGlobals = {...readAyahs};
    }
    bookmarks = parseBookmarks(j['bookmarks'] as Map?);
    bookmarkCollections = ((j['bookmarkCollections'] as List?) ?? const [])
        .map((e) => '$e'.trim())
        .where((e) => e.isNotEmpty)
        .toList();
    notes = ((j['notes'] as Map?) ?? const {}).map(
      (k, v) => MapEntry(int.parse('$k'), '$v'),
    );
    lastRead = j['lastRead'] == null
        ? null
        : Map<String, dynamic>.from(j['lastRead'] as Map);
    circle = ((j['circle'] as List?) ?? const [])
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
    freezesAvailable =
        (j['freezesAvailable'] as num?)?.toInt() ?? freezesAvailable;
    frozenDates =
        ((j['frozenDates'] as List?) ?? const []).map((e) => '$e').toSet();
    pausedUntil = j['pausedUntil'] as String?;
    challenges = ((j['challenges'] as Map?) ?? const {}).map(
      (k, v) => MapEntry('$k', Map<String, dynamic>.from(v as Map)),
    );
    gemLikes = ((j['gemLikes'] as List?) ?? const []).map((e) => '$e').toSet();
    gemComments = ((j['gemComments'] as Map?) ?? const {}).map(
      (k, v) =>
          MapEntry('$k', ((v as List?) ?? const []).map((e) => '$e').toList()),
    );
    mushafPage = (j['mushafPage'] as num?)?.toInt() ?? mushafPage;
    mushafTajweed = j['mushafTajweed'] as bool? ?? mushafTajweed;
    mushafDarkPage = j['mushafDarkPage'] as bool? ?? mushafDarkPage;
    readPages = ((j['readPages'] as List?) ?? const [])
        .map((e) => (e as num).toInt())
        .toSet();
    final s = (j['settings'] as Map?) ?? const {};
    translation = s['translation'] as String? ?? translation;
    reciter = s['reciter'] as String? ?? reciter;
    fontSize = (s['fontSize'] as num?)?.toDouble() ?? fontSize;
    darkTheme = s['darkTheme'] as bool? ?? darkTheme;
    showTranslit = s['showTranslit'] as bool? ?? showTranslit;
    reminderTime = s['reminderTime'] as String? ?? reminderTime;
    remindersEnabled = s['remindersEnabled'] as bool? ?? remindersEnabled;
    lastBackupAt = j['lastBackupAt'] as String? ?? lastBackupAt;
    backupReminderDismissedAt =
        j['backupReminderDismissedAt'] as String? ?? backupReminderDismissedAt;
    if (notify) _changed();
  }

  void completeOnboarding({required int goalVerses, required String reminder}) {
    goal = goalVerses;
    reminderTime = reminder;
    onboarded = true;
    _changed();
  }

  void setGoal(int g) {
    goal = g;
    _changed();
  }

  DayStats _todayStats() =>
      byDate.putIfAbsent(dayKey(DateTime.now()), () => DayStats());

  /// Toggle an ayah read/unread, updating today's stats. Returns true if
  /// it is now read.
  bool toggleAyahRead({
    required int global,
    required String arabic,
    int? page,
    int? surah,
    int? ayah,
    bool onlyAdd = false,
  }) {
    final day = _todayStats();
    final estimate = hasanatEstimate(arabic);
    if (readAyahs.contains(global) && !onlyAdd) {
      readAyahs.remove(global);
      if (day.readGlobals.remove(global)) {
        day.verses = (day.verses - 1).clamp(0, 1 << 30);
        day.hasanat = (day.hasanat - estimate).clamp(0, 1 << 30);
        activityListener?.call(ayahsDelta: -1);
      }
      _changed();
      return false;
    }
    readAyahs.add(global);
    if (!day.readGlobals.add(global)) {
      // Already counted toward today (e.g. merged from a backup);
      // total progress may still have changed, so persist it.
      _changed();
      return true;
    }
    day.verses += 1;
    day.hasanat += estimate;
    if (page != null && !day.pages.contains(page)) day.pages.add(page);
    activityListener?.call(
      ayahsDelta: 1,
      pages: page == null ? const [] : [page],
      global: global,
      surah: surah,
      ayah: ayah,
    );
    _changed();
    return true;
  }

  void addReadingSeconds(int seconds) {
    _todayStats().seconds += seconds;
    activityListener?.call(secondsDelta: seconds);
    _changed();
  }

  void setLastRead(int surah, int ayah, String name) {
    if (lastRead?['surah'] == surah &&
        lastRead?['ayah'] == ayah &&
        lastRead?['name'] == name) {
      return;
    }
    lastRead = {'surah': surah, 'ayah': ayah, 'name': name};
    _changed();
  }

  /// Record normal-reading progress in one save: ayahs the reader has
  /// scrolled past (or listened to) count as read, and [ayah] becomes
  /// the position Continue resumes from. Called on scroll (debounced),
  /// when the app is backgrounded, and when the reader is closed, so
  /// leaving mid-surah never loses the place. Free reading never
  /// calls this.
  void recordReadingProgress({
    required int surah,
    required int ayah,
    required String name,
    List<({int global, String arabic, int page})> passedAyahs = const [],
  }) {
    final day = _todayStats();
    var added = 0;
    var totalChanged = false;
    final newPages = <int>[];
    for (final a in passedAyahs) {
      // Total progress is unique-ever; today's count is once per
      // day, so re-reading an ayah on a later day counts toward
      // that day's goal, week and hasanat again.
      if (readAyahs.add(a.global)) totalChanged = true;
      if (!day.readGlobals.add(a.global)) continue;
      added++;
      day.verses += 1;
      day.hasanat += hasanatEstimate(a.arabic);
      if (a.page > 0 && !day.pages.contains(a.page)) {
        day.pages.add(a.page);
        newPages.add(a.page);
      }
    }
    final moved = lastRead?['surah'] != surah ||
        lastRead?['ayah'] != ayah ||
        lastRead?['name'] != name;
    if (added == 0 && !moved && !totalChanged) return;
    lastRead = {'surah': surah, 'ayah': ayah, 'name': name};
    if (added > 0) {
      activityListener?.call(
        ayahsDelta: added,
        pages: newPages,
        surah: surah,
        ayah: ayah,
      );
    }
    _changed();
  }

  /// Set where regular reading continues from, e.g. progress made in
  /// another app. With [countPreviousAsRead], every ayah before this
  /// point counts toward total progress, but not toward today's goal,
  /// streak, or hasanat, since it was not read here today. Returns how
  /// many ayahs were newly counted.
  int setStartingPoint({
    required int surah,
    required int ayah,
    required String name,
    required int globalAyah,
    bool countPreviousAsRead = true,
  }) {
    var added = 0;
    if (countPreviousAsRead) {
      for (var g = 1; g < globalAyah; g++) {
        if (readAyahs.add(g)) added++;
      }
    }
    lastRead = {'surah': surah, 'ayah': ayah, 'name': name};
    _changed();
    return added;
  }

  // --- Bookmarks (ayah / surah / page, collections, notes) ---

  Bookmark? bookmarkById(String id) {
    for (final b in bookmarks) {
      if (b.id == id) return b;
    }
    return null;
  }

  bool isBookmarked(String id) => bookmarkById(id) != null;
  bool isAyahBookmarked(int global) => isBookmarked(ayahBookmarkId(global));
  bool isSurahBookmarked(int surah) => isBookmarked(surahBookmarkId(surah));
  bool isPageBookmarked(int page) => isBookmarked(pageBookmarkId(page));

  List<String> get collections =>
      allCollections(bookmarkCollections, bookmarks);

  /// Add or replace a bookmark (same id replaces, keeping position
  /// roughly newest-first).
  void upsertBookmark(Bookmark bookmark) {
    bookmarks.removeWhere((b) => b.id == bookmark.id);
    bookmarks.insert(0, bookmark);
    final collection = bookmark.collection;
    if (collection != null && !bookmarkCollections.contains(collection)) {
      bookmarkCollections.add(collection);
    }
    _changed();
  }

  void removeBookmark(String id) {
    bookmarks.removeWhere((b) => b.id == id);
    _changed();
  }

  /// Toggle a bookmark. Returns true if it is now bookmarked.
  bool toggleBookmarkItem(Bookmark bookmark) {
    if (isBookmarked(bookmark.id)) {
      removeBookmark(bookmark.id);
      return false;
    }
    upsertBookmark(bookmark);
    return true;
  }

  /// Legacy ayah-bookmark toggle (pre-collections API), kept so older
  /// call sites/data keep working.
  void toggleBookmark(int global, Map<String, dynamic> data) {
    toggleBookmarkItem(
      Bookmark.fromJson({...data, 'global': global}),
    );
  }

  void updateBookmark(
    String id, {
    String? collection,
    bool clearCollection = false,
    String? note,
  }) {
    final existing = bookmarkById(id);
    if (existing == null) return;
    upsertBookmark(
      existing.copyWith(
        collection: collection,
        clearCollection: clearCollection,
        note: note,
      ),
    );
  }

  /// Create a collection. Returns the trimmed name, or null if empty
  /// or already present.
  String? createCollection(String name) {
    final trimmed = name.trim();
    if (trimmed.isEmpty || collections.contains(trimmed)) return null;
    bookmarkCollections.add(trimmed);
    _changed();
    return trimmed;
  }

  void renameCollection(String from, String to) {
    final trimmed = to.trim();
    if (trimmed.isEmpty || from == trimmed) return;
    bookmarkCollections = [
      for (final c in bookmarkCollections) c == from ? trimmed : c,
    ];
    if (!bookmarkCollections.contains(trimmed)) {
      bookmarkCollections.add(trimmed);
    }
    for (final b in bookmarks) {
      if (b.collection == from) b.collection = trimmed;
    }
    _changed();
  }

  /// Delete a collection; its bookmarks are kept, unfiled.
  void deleteCollection(String name) {
    bookmarkCollections.remove(name);
    for (final b in bookmarks) {
      if (b.collection == name) b.collection = null;
    }
    _changed();
  }

  void setNote(int global, String text) {
    if (text.trim().isEmpty) {
      notes.remove(global);
    } else {
      notes[global] = text.trim();
    }
    _changed();
  }

  /// Claim today's goal bonus. Returns the amount, or 0 if not eligible.
  int claimBonus() {
    if (!goalMet || bonusClaimedToday) return 0;
    final amount = bonusForGoal(goal);
    _todayStats().bonus += amount;
    _changed();
    return amount;
  }

  /// Use a streak freeze for yesterday (or today if nothing read yet).
  bool useFreeze() {
    if (freezesAvailable <= 0) return false;
    final now = DateTime.now();
    final target = (byDate[dayKey(now)]?.verses ?? 0) > 0
        ? now.subtract(const Duration(days: 1))
        : now;
    final key = dayKey(target);
    if (frozenDates.contains(key) || (byDate[key]?.verses ?? 0) > 0) {
      return false;
    }
    frozenDates.add(key);
    freezesAvailable -= 1;
    _changed();
    return true;
  }

  void pauseStreak(int days) {
    pausedUntil = dayKey(DateTime.now().add(Duration(days: days)));
    _changed();
  }

  void resumeStreak() {
    pausedUntil = null;
    _changed();
  }

  void addBuddy(String name) {
    if (name.trim().isEmpty) return;
    circle.add({'name': name.trim(), 'verses': 0, 'weekVerses': 0});
    _changed();
  }

  void buddyAddVerse(int index) {
    if (index < 0 || index >= circle.length) return;
    circle[index]['verses'] =
        ((circle[index]['verses'] as num?)?.toInt() ?? 0) + 1;
    circle[index]['weekVerses'] =
        ((circle[index]['weekVerses'] as num?)?.toInt() ?? 0) + 1;
    _changed();
  }

  void removeBuddy(int index) {
    if (index < 0 || index >= circle.length) return;
    circle.removeAt(index);
    _changed();
  }

  void joinChallenge(String id, {bool ramadan = false}) {
    challenges[id] = {'start': dayKey(DateTime.now()), 'ramadan': ramadan};
    _changed();
  }

  void leaveChallenge(String id) {
    challenges.remove(id);
    _changed();
  }

  /// Days in a challenge window where the daily goal was met.
  int challengeGoalDays(String id, int windowDays) {
    final start = challenges[id]?['start'] as String?;
    if (start == null) return 0;
    final startDate = DateTime.tryParse(start);
    if (startDate == null) return 0;
    var count = 0;
    for (var i = 0; i < windowDays; i++) {
      final d = startDate.add(Duration(days: i));
      if (d.isAfter(DateTime.now())) break;
      if ((byDate[dayKey(d)]?.verses ?? 0) >= goal) count++;
    }
    return count;
  }

  void toggleGemLike(String id) {
    if (gemLikes.contains(id)) {
      gemLikes.remove(id);
    } else {
      gemLikes.add(id);
    }
    _changed();
  }

  void addGemComment(String id, String text) {
    if (text.trim().isEmpty) return;
    gemComments.putIfAbsent(id, () => []).add(text.trim());
    _changed();
  }

  void setMushaf({int? page, bool? tajweed, bool? darkPage}) {
    if (page != null) mushafPage = page.clamp(1, 604);
    if (tajweed != null) mushafTajweed = tajweed;
    if (darkPage != null) mushafDarkPage = darkPage;
    _changed();
  }

  void togglePageRead(int page) {
    if (readPages.contains(page)) {
      readPages.remove(page);
    } else {
      readPages.add(page);
      final day = _todayStats();
      if (!day.pages.contains(page)) day.pages.add(page);
      activityListener?.call(pages: [page]);
    }
    _changed();
  }

  void updateSettings({
    String? translation,
    String? reciter,
    double? fontSize,
    bool? darkTheme,
    bool? showTranslit,
    String? reminderTime,
    bool? remindersEnabled,
  }) {
    if (translation != null) this.translation = translation;
    if (reciter != null) this.reciter = reciter;
    if (fontSize != null) this.fontSize = fontSize;
    if (darkTheme != null) this.darkTheme = darkTheme;
    if (showTranslit != null) this.showTranslit = showTranslit;
    if (reminderTime != null) this.reminderTime = reminderTime;
    if (remindersEnabled != null) this.remindersEnabled = remindersEnabled;
    _changed();
  }

  void markBackupDone() {
    lastBackupAt = DateTime.now().toUtc().toIso8601String();
    backupReminderDismissedAt = null;
    _changed();
  }

  void dismissBackupReminder() {
    backupReminderDismissedAt = DateTime.now().toUtc().toIso8601String();
    _changed();
  }

  /// Gentle nudge: no backup ever, or none in 30 days, and not dismissed
  /// in the last 30 days. Only once the user actually has progress.
  bool get backupDue {
    if (totalVerses == 0 && bookmarks.isEmpty) return false;
    final now = DateTime.now();
    final dismissed = DateTime.tryParse(backupReminderDismissedAt ?? '');
    if (dismissed != null && now.difference(dismissed).inDays < 30) {
      return false;
    }
    final last = DateTime.tryParse(lastBackupAt ?? '');
    return last == null || now.difference(last).inDays >= 30;
  }

  static const _snapshotKey = 'openquran-habit-pre-restore-snapshot';

  /// Keep a safety copy of current state before a restore, so a bad
  /// restore can be undone. Stored separately from the main document.
  Future<void> saveSafetySnapshot() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_snapshotKey, jsonEncode(exportJson()));
  }

  Future<bool> get hasSafetySnapshot async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.containsKey(_snapshotKey);
  }

  Future<bool> restoreSafetySnapshot() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_snapshotKey);
    if (raw == null) return false;
    try {
      importJson(jsonDecode(raw) as Map<String, dynamic>);
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Apply a merged remote reading day (sync pull). Never reduces local
  /// progress; caller computes the merged values.
  void applySyncedDay(String day, DayStats stats) {
    byDate[day] = stats;
    _changed();
  }

  Future<void> resetAll() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_prefsKey);
    onboarded = false;
    goal = 10;
    byDate = {};
    readAyahs = {};
    bookmarks = [];
    bookmarkCollections = [];
    notes = {};
    lastRead = null;
    circle = [];
    freezesAvailable = 2;
    frozenDates = {};
    pausedUntil = null;
    challenges = {};
    gemLikes = {};
    gemComments = {};
    mushafPage = 1;
    readPages = {};
    lastBackupAt = null;
    backupReminderDismissedAt = null;
    notifyListeners();
  }
}
