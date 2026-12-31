import 'dart:math';

import 'state.dart';

export 'state.dart' show globalAyah, kSurahAyahCounts, kTotalAyahs;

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
