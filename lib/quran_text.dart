import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart' show rootBundle;

/// Bundled, verified Arabic Quran text.
///
/// Source: Tanzil Project, Quran Text (Uthmani, Version 1.1, Feb 2021),
/// downloaded verbatim from tanzil.net — see VERIFICATION.md for the exact
/// export URL/options, the ayah-by-ayah comparison against the previously
/// used AlQuran Cloud `quran-uthmani` edition, and hashes.
///
/// License: Creative Commons Attribution 3.0. Verbatim copies only;
/// changing the text is not allowed. Source must be indicated with a link
/// to https://tanzil.net so users can track updates. The Tanzil copyright
/// block is retained inside the asset file itself.
const String kTanzilAsset = 'assets/quran/tanzil-uthmani.txt';
const String kSurahsAsset = 'assets/quran/surahs.json';

/// SHA-256 of [kTanzilAsset] as downloaded from Tanzil. A unit test
/// (test/quran_text_test.dart) fails if the bundled file ever differs.
const String kTanzilSha256 =
    'b9027e22eb7e69d326f1eb7467fed8b7bc1eccbe1a894887ed2b3feb4ef5fc90';

const String kTanzilAttribution =
    'Arabic Quran text: Tanzil Project (Uthmani, v1.1), '
    'bundled verbatim in the app for offline reading. '
    'Source: https://tanzil.net (CC Attribution 3.0).';

/// Parses Tanzil `txt-2` format (`surah|ayah|text` lines, `#` comments).
/// Returns surah number -> ayah texts in order. Text is returned exactly
/// as stored; nothing is normalized or modified.
///
/// Note on counting: 114 surahs, 6,236 ayahs. The basmala is prefixed to
/// ayah 1 of every surah except 1 (where it is ayah 1 itself) and 9
/// (which has none), matching the Tanzil/Madinah mushaf convention.
Map<int, List<String>> parseTanzil(String content) {
  final surahs = <int, List<String>>{};
  for (final line in const LineSplitter().convert(content)) {
    if (line.isEmpty || line.startsWith('#')) continue;
    final first = line.indexOf('|');
    final second = first < 0 ? -1 : line.indexOf('|', first + 1);
    if (second < 0) continue;
    final surah = int.tryParse(line.substring(0, first));
    final ayah = int.tryParse(line.substring(first + 1, second));
    if (surah == null || ayah == null) continue;
    final list = surahs.putIfAbsent(surah, () => <String>[]);
    // Ayahs arrive in order; pad defensively so index == ayah - 1.
    while (list.length < ayah - 1) {
      list.add('');
    }
    if (list.length == ayah - 1) {
      list.add(line.substring(second + 1));
    } else {
      list[ayah - 1] = line.substring(second + 1);
    }
  }
  return surahs;
}

class SurahInfo {
  const SurahInfo({
    required this.number,
    required this.name,
    required this.englishName,
    required this.englishNameTranslation,
    required this.revelationType,
    required this.numberOfAyahs,
    required this.pages,
    required this.juzs,
  });

  final int number;
  final String name;
  final String englishName;
  final String englishNameTranslation;
  final String revelationType;
  final int numberOfAyahs;

  /// Madinah mushaf page / juz per ayah (metadata, cross-checked counts).
  final List<int> pages;
  final List<int> juzs;

  factory SurahInfo.fromJson(Map<String, dynamic> j) => SurahInfo(
        number: (j['number'] as num).toInt(),
        name: j['name'] as String? ?? '',
        englishName: j['englishName'] as String? ?? '',
        englishNameTranslation: j['englishNameTranslation'] as String? ?? '',
        revelationType: j['revelationType'] as String? ?? '',
        numberOfAyahs: (j['numberOfAyahs'] as num?)?.toInt() ?? 0,
        pages: ((j['pages'] as List?) ?? const [])
            .map((e) => (e as num).toInt())
            .toList(),
        juzs: ((j['juzs'] as List?) ?? const [])
            .map((e) => (e as num).toInt())
            .toList(),
      );
}

/// Offline Quran text + metadata, loaded once from bundled assets.
class BundledQuran {
  BundledQuran._(this._ayahs, this.surahs);

  final Map<int, List<String>> _ayahs;
  final List<SurahInfo> surahs;

  static BundledQuran? _instance;
  static Future<BundledQuran>? _loading;

  static Future<BundledQuran> load() {
    if (_instance != null) return Future.value(_instance);
    return _loading ??= () async {
      final text = await rootBundle.loadString(kTanzilAsset);
      final meta = await rootBundle.loadString(kSurahsAsset);
      final surahs = ((jsonDecode(meta) as Map<String, dynamic>)['surahs']
              as List)
          .map((e) => SurahInfo.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
      return _instance = BundledQuran._(parseTanzil(text), surahs);
    }();
  }

  int get totalAyahs =>
      _ayahs.values.fold(0, (sum, list) => sum + list.length);

  SurahInfo surahInfo(int number) => surahs[number - 1];

  /// Verbatim Arabic ayahs of a surah, in order.
  List<String> ayahsOf(int surah) => _ayahs[surah] ?? const [];

  String ayahText(int surah, int ayah) {
    final list = ayahsOf(surah);
    return (ayah >= 1 && ayah <= list.length) ? list[ayah - 1] : '';
  }

  /// Global ayah number (1..6236) for surah:ayah.
  int globalNumber(int surah, int ayah) {
    var n = ayah;
    for (var s = 1; s < surah; s++) {
      n += surahInfo(s).numberOfAyahs;
    }
    return n;
  }

  /// (surah, ayah) for a global ayah number (1..6236).
  ({int surah, int ayah}) locate(int global) {
    var remaining = global;
    for (final info in surahs) {
      if (remaining <= info.numberOfAyahs) {
        return (surah: info.number, ayah: remaining);
      }
      remaining -= info.numberOfAyahs;
    }
    return (surah: 114, ayah: surahInfo(114).numberOfAyahs);
  }

  /// Exact-substring search over the bundled Arabic text (offline).
  /// Matching only — displayed text is always the verbatim ayah.
  List<({int surah, int ayah, String text})> searchArabic(String query,
      {int limit = 50}) {
    final q = query.trim();
    if (q.isEmpty) return const [];
    final hits = <({int surah, int ayah, String text})>[];
    for (var s = 1; s <= 114 && hits.length < limit; s++) {
      final list = ayahsOf(s);
      for (var i = 0; i < list.length && hits.length < limit; i++) {
        if (list[i].contains(q)) {
          hits.add((surah: s, ayah: i + 1, text: list[i]));
        }
      }
    }
    return hits;
  }
}

/// SHA-256 (hex) of raw asset bytes — used by the integrity test.
String sha256Hex(List<int> bytes) => sha256.convert(bytes).toString();
