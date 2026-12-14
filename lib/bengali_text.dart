import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;

/// Bundled Bengali translation of the meanings of the Quran.
///
/// Edition: "Bengali Translation - Rowwad Translation Center"
/// (QuranEnc key `bengali_rwwad`, version 1.1.4), translated by the
/// Rowwad Translation Center team in cooperation with the Dawah
/// Association in Rabwah, the Islamic Content Service Association in
/// Languages, and IslamHouse.com. Source: QuranEnc.com
/// (https://quranenc.com/en/browse/bengali_rwwad), retrieved 2026-12-13.
///
/// Republished unmodified under QuranEnc.com translation terms:
/// no modification/addition/deletion; publisher and source credited;
/// version stated; transcript information retained (inside the asset
/// metadata); notes reported to QuranEnc.com; update to the latest
/// version; no inappropriate advertisements. This asset is NOT covered
/// by the app's MIT code licence. See VERIFICATION.md.
const String kBengaliAsset = 'assets/quran/bengali-rwwad.json';

/// Translation id used in settings for the bundled Bengali edition.
const String kBengaliTranslationId = 'bn.rwwad';

/// SHA-256 of [kBengaliAsset]. Pinned by test/bengali_text_test.dart;
/// if the asset changes, re-verify against QuranEnc and update
/// VERIFICATION.md together.
const String kBengaliSha256 =
    'cb792f7c11ac245a61a0d9dfac1a52bbc2666471519110b4e927f2fe946ab141';

const String kBengaliAttribution =
    'Bengali translation: Rowwad Translation Center (v1.1.4), '
    'bundled unmodified for offline reading. '
    'Source: QuranEnc.com — https://quranenc.com/en/browse/bengali_rwwad';

class BengaliAyah {
  const BengaliAyah(this.translation, this.footnotes);
  final String translation;

  /// Translator footnotes as published (may be empty). Shown unmodified.
  final String footnotes;
}

/// Offline Bengali translation, loaded once from the bundled asset.
class BundledBengali {
  BundledBengali._(this._surahs);

  final List<List<BengaliAyah>> _surahs;

  static BundledBengali? _instance;
  static Future<BundledBengali>? _loading;

  static Future<BundledBengali> load() {
    if (_instance != null) return Future.value(_instance);
    return _loading ??= () async {
      final raw = await rootBundle.loadString(kBengaliAsset);
      final doc = jsonDecode(raw) as Map<String, dynamic>;
      final surahs = <List<BengaliAyah>>[
        for (final s in doc['surahs'] as List)
          [
            for (final a in (s as Map<String, dynamic>)['ayahs'] as List)
              BengaliAyah(
                (a as Map<String, dynamic>)['translation'] as String? ?? '',
                a['footnotes'] as String? ?? '',
              ),
          ],
      ];
      return _instance = BundledBengali._(surahs);
    }();
  }

  int get totalAyahs => _surahs.fold(0, (sum, s) => sum + s.length);

  List<BengaliAyah> ayahsOf(int surah) =>
      (surah >= 1 && surah <= _surahs.length) ? _surahs[surah - 1] : const [];

  BengaliAyah? ayah(int surah, int ayah) {
    final list = ayahsOf(surah);
    return (ayah >= 1 && ayah <= list.length) ? list[ayah - 1] : null;
  }

  /// Exact-substring search over the bundled Bengali (offline).
  List<({int surah, int ayah, String text})> search(String query,
      {int limit = 50}) {
    final q = query.trim();
    if (q.isEmpty) return const [];
    final hits = <({int surah, int ayah, String text})>[];
    for (var s = 1; s <= _surahs.length && hits.length < limit; s++) {
      final list = ayahsOf(s);
      for (var i = 0; i < list.length && hits.length < limit; i++) {
        if (list[i].translation.contains(q)) {
          hits.add((surah: s, ayah: i + 1, text: list[i].translation));
        }
      }
    }
    return hits;
  }
}
