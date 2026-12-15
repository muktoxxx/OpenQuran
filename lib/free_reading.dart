import 'dart:math';

import 'state.dart';

/// Free reading: irregular, off-plan reading (a random surah or ayah, or
/// browsing anywhere) that must not disturb regular progress.
///
/// The contract is enforced by construction: a [FreeReadingSession] holds
/// no reference that writes progress. Reading, listening, and time spent
/// in free mode never touch streak, daily goal, hasanat, read ayahs, or
/// last-read position. The only way free reading changes regular
/// progress is the explicit [FreeReadingSession.adopt] action
/// ("Continue from here"), which moves the last-read position only; it
/// does not mark anything read or count toward today's goal.

/// Ayah counts per surah, in order (standard Madani mushaf numbering).
const List<int> kSurahAyahCounts = [
  7, 286, 200, 176, 120, 165, 206, 75, 129, 109, // 1-10
  123, 111, 43, 52, 99, 128, 111, 110, 98, 135, // 11-20
  112, 78, 118, 64, 77, 227, 93, 88, 69, 60, // 21-30
  34, 30, 73, 54, 45, 83, 182, 88, 75, 85, // 31-40
  54, 53, 89, 59, 37, 35, 38, 29, 18, 45, // 41-50
  60, 49, 62, 55, 78, 96, 29, 22, 24, 13, // 51-60
  14, 11, 11, 18, 12, 12, 30, 52, 52, 44, // 61-70
  28, 28, 20, 56, 40, 31, 50, 40, 46, 42, // 71-80
  29, 19, 36, 25, 22, 17, 19, 26, 30, 20, // 81-90
  15, 21, 11, 8, 8, 19, 5, 8, 8, 11, // 91-100
  11, 8, 3, 9, 5, 4, 7, 3, 6, 3, // 101-110
  5, 4, 5, 6, // 111-114
];

int get kTotalAyahs => kSurahAyahCounts.fold(0, (a, b) => a + b);

/// Global ayah number (1..6236) for a surah:ayah reference.
int globalAyah(int surah, int ayah) {
  var sum = ayah;
  for (var i = 0; i < surah - 1; i++) {
    sum += kSurahAyahCounts[i];
  }
  return sum;
}

/// A uniformly random ayah across the whole Quran (weighted by surah
/// length, so every ayah is equally likely).
({int surah, int ayah, int global}) randomAyah(Random rng) {
  var pick = rng.nextInt(kTotalAyahs) + 1; // 1..6236
  for (var i = 0; i < kSurahAyahCounts.length; i++) {
    if (pick <= kSurahAyahCounts[i]) {
      return (surah: i + 1, ayah: pick, global: globalAyah(i + 1, pick));
    }
    pick -= kSurahAyahCounts[i];
  }
  // Unreachable: counts sum to kTotalAyahs.
  return (surah: 114, ayah: 6, global: kTotalAyahs);
}

/// A uniformly random surah (each surah equally likely).
int randomSurah(Random rng) => rng.nextInt(kSurahAyahCounts.length) + 1;

/// One free-reading visit. Deliberately has no progress-writing methods
/// except [adopt].
class FreeReadingSession {
  FreeReadingSession(this.store);

  final AppStore store;

  /// Snapshot of regular progress, for tests and for the UI to prove
  /// nothing moved.
  ({
    int totalVerses,
    int streak,
    int todayVerses,
    int todayHasanat,
    int todaySeconds,
    Map<String, dynamic>? lastRead,
  }) get progressSnapshot => (
        totalVerses: store.totalVerses,
        streak: store.streak,
        todayVerses: store.today.verses,
        todayHasanat: store.today.hasanat + store.today.bonus,
        todaySeconds: store.today.seconds,
        lastRead: store.lastRead == null
            ? null
            : Map<String, dynamic>.from(store.lastRead!),
      );

  /// Explicit user action: make this the regular reading position.
  /// Moves last-read only. Does not mark ayahs read, does not count
  /// toward today's goal, streak, or hasanat.
  void adopt({required int surah, required int ayah, required String name}) {
    store.setLastRead(surah, ayah, name);
  }
}
