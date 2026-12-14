import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'bengali_text.dart';
import 'quran_text.dart';

/// Quran data access.
///
/// Arabic text is read from the bundled, verified Tanzil Uthmani text
/// (see quran_text.dart / VERIFICATION.md) — always available offline and
/// never fetched from the network. The Bengali translation (Rowwad
/// Translation Center v1.1.4 via QuranEnc.com) is likewise bundled
/// offline and is the default. The AlQuran Cloud API is used only for
/// other translations and transliteration (named editions, cached on
/// device); if it is unreachable, Arabic + Bengali reading still works.
const String kApiBase = 'https://api.alquran.cloud/v1';

String audioUrl(String reciter, int globalAyah) =>
    'https://cdn.islamic.network/quran/audio/128/$reciter/$globalAyah.mp3';

class SurahMeta {
  const SurahMeta({
    required this.number,
    required this.name,
    required this.englishName,
    required this.englishNameTranslation,
    required this.revelationType,
    required this.numberOfAyahs,
  });

  final int number;
  final String name;
  final String englishName;
  final String englishNameTranslation;
  final String revelationType;
  final int numberOfAyahs;

  factory SurahMeta.fromJson(Map<String, dynamic> j) => SurahMeta(
        number: (j['number'] as num).toInt(),
        name: j['name'] as String? ?? '',
        englishName: j['englishName'] as String? ?? '',
        englishNameTranslation: j['englishNameTranslation'] as String? ?? '',
        revelationType: j['revelationType'] as String? ?? '',
        numberOfAyahs: (j['numberOfAyahs'] as num?)?.toInt() ?? 0,
      );

  factory SurahMeta.fromInfo(SurahInfo i) => SurahMeta(
        number: i.number,
        name: i.name,
        englishName: i.englishName,
        englishNameTranslation: i.englishNameTranslation,
        revelationType: i.revelationType,
        numberOfAyahs: i.numberOfAyahs,
      );
}

class Ayah {
  const Ayah({
    required this.global,
    required this.numberInSurah,
    required this.arabic,
    required this.translation,
    this.footnotes = '',
    required this.translit,
    required this.page,
    required this.juz,
  });

  final int global;
  final int numberInSurah;

  /// Verbatim Tanzil Uthmani text from the bundled asset.
  final String arabic;
  final String translation;

  /// Translator footnotes (bundled Bengali edition), unmodified.
  final String footnotes;
  final String translit;
  final int page;
  final int juz;
}

class SearchHit {
  const SearchHit({
    required this.surah,
    required this.surahName,
    required this.ayah,
    required this.text,
  });

  final int surah;
  final String surahName;
  final int ayah;
  final String text;
}

class QuranApi {
  QuranApi({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;

  Future<dynamic> _getJson(String path, {String? cacheKey}) async {
    final prefs = await SharedPreferences.getInstance();
    try {
      final res = await _client
          .get(Uri.parse('$kApiBase$path'))
          .timeout(const Duration(seconds: 20));
      if (res.statusCode != 200) {
        throw Exception('Request failed (${res.statusCode})');
      }
      if (cacheKey != null) await prefs.setString(cacheKey, res.body);
      return jsonDecode(res.body);
    } catch (e) {
      if (cacheKey != null) {
        final cached = prefs.getString(cacheKey);
        if (cached != null) return jsonDecode(cached);
      }
      rethrow;
    }
  }

  /// Surah list from bundled metadata — no network needed.
  Future<List<SurahMeta>> fetchSurahs() async {
    final quran = await BundledQuran.load();
    return quran.surahs.map(SurahMeta.fromInfo).toList();
  }

  Future<({SurahMeta meta, List<Ayah> ayahs})> fetchSurah(
    int number,
    String translation,
  ) async {
    final quran = await BundledQuran.load();
    final info = quran.surahInfo(number);
    final arabic = quran.ayahsOf(number);

    // Bundled Bengali translation (offline, default). Other translations
    // + transliteration come from the API (cached); failure is non-fatal
    // because Arabic and Bengali are bundled.
    final bundled = translation == kBengaliTranslationId;
    final bnAyahs =
        bundled ? (await BundledBengali.load()).ayahsOf(number) : const <BengaliAyah>[];
    var trAyahs = const <Map<String, dynamic>>[];
    var tlAyahs = const <Map<String, dynamic>>[];
    try {
      final editionsPath = bundled
          ? '/surah/$number/editions/en.transliteration'
          : '/surah/$number/editions/$translation,en.transliteration';
      final j = await _getJson(
        editionsPath,
        cacheKey: 'cache-surah-$number-$translation',
      ) as Map<String, dynamic>;
      final editions = (j['data'] as List).cast<Map<String, dynamic>>();
      if (bundled) {
        if (editions.isNotEmpty) {
          tlAyahs = (editions[0]['ayahs'] as List).cast<Map<String, dynamic>>();
        }
      } else {
        if (editions.isNotEmpty) {
          trAyahs = (editions[0]['ayahs'] as List).cast<Map<String, dynamic>>();
        }
        if (editions.length > 1) {
          tlAyahs = (editions[1]['ayahs'] as List).cast<Map<String, dynamic>>();
        }
      }
    } catch (_) {
      // Offline / API down: bundled Arabic (+ Bengali) still reads.
    }

    final ayahs = <Ayah>[
      for (var i = 0; i < arabic.length; i++)
        Ayah(
          global: quran.globalNumber(number, i + 1),
          numberInSurah: i + 1,
          arabic: arabic[i],
          translation: bundled
              ? (i < bnAyahs.length ? bnAyahs[i].translation : '')
              : (i < trAyahs.length ? trAyahs[i]['text'] as String? ?? '' : ''),
          footnotes: bundled && i < bnAyahs.length ? bnAyahs[i].footnotes : '',
          translit:
              i < tlAyahs.length ? tlAyahs[i]['text'] as String? ?? '' : '',
          page: i < info.pages.length ? info.pages[i] : 0,
          juz: i < info.juzs.length ? info.juzs[i] : 0,
        ),
    ];
    return (meta: SurahMeta.fromInfo(info), ayahs: ayahs);
  }

  Future<({String arabic, String translation, String ref, int surah, int ayah})>
      fetchDailyVerse(String translation) async {
    final quran = await BundledQuran.load();
    final now = DateTime.now();
    final dayOfYear = now.difference(DateTime(now.year)).inDays;
    final n = (dayOfYear % 6236) + 1;
    final loc = quran.locate(n);
    final info = quran.surahInfo(loc.surah);
    var translationText = '';
    if (translation == kBengaliTranslationId) {
      translationText =
          (await BundledBengali.load()).ayah(loc.surah, loc.ayah)?.translation ??
              '';
    } else {
      try {
        final j = await _getJson(
          '/ayah/$n/editions/$translation',
          cacheKey: 'cache-daily-$n-$translation',
        ) as Map<String, dynamic>;
        final editions = (j['data'] as List).cast<Map<String, dynamic>>();
        if (editions.isNotEmpty) {
          translationText = editions[0]['text'] as String? ?? '';
        }
      } catch (_) {
        // Offline: Arabic daily verse still shows.
      }
    }
    return (
      arabic: quran.ayahText(loc.surah, loc.ayah),
      translation: translationText,
      ref: '${info.englishName} ${loc.surah}:${loc.ayah}',
      surah: loc.surah,
      ayah: loc.ayah,
    );
  }

  Future<List<SearchHit>> search(String query, String translation) async {
    if (translation == kBengaliTranslationId) {
      // Offline substring search in the bundled Bengali translation;
      // fall through to Arabic substring search if nothing matches.
      final quran = await BundledQuran.load();
      final bn = await BundledBengali.load();
      final hits = bn.search(query);
      if (hits.isNotEmpty) {
        return hits
            .map((h) => SearchHit(
                  surah: h.surah,
                  surahName: quran.surahInfo(h.surah).englishName,
                  ayah: h.ayah,
                  text: h.text,
                ))
            .toList();
      }
    }
    try {
      final j = await _getJson(
        '/search/${Uri.encodeComponent(query.trim())}/all/${translation == kBengaliTranslationId ? 'bn.bengali' : translation}',
      ) as Map<String, dynamic>;
      final data = j['data'] as Map<String, dynamic>?;
      final matches = (data?['matches'] as List?) ?? const [];
      return matches.take(50).map((e) {
        final m = Map<String, dynamic>.from(e as Map);
        final surah = Map<String, dynamic>.from(m['surah'] as Map);
        return SearchHit(
          surah: (surah['number'] as num).toInt(),
          surahName: surah['englishName'] as String? ?? '',
          ayah: (m['numberInSurah'] as num).toInt(),
          text: m['text'] as String? ?? '',
        );
      }).toList();
    } catch (_) {
      // Offline fallback: exact-substring search in the bundled Arabic.
      final quran = await BundledQuran.load();
      return quran
          .searchArabic(query)
          .map((h) => SearchHit(
                surah: h.surah,
                surahName: quran.surahInfo(h.surah).englishName,
                ayah: h.ayah,
                text: h.text,
              ))
          .toList();
    }
  }
}
