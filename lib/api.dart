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
      // Parse before caching: a malformed 200 must not poison the
      // cache that the offline fallback then re-reads.
      final decoded = jsonDecode(res.body);
      if (cacheKey != null) await prefs.setString(cacheKey, res.body);
      return decoded;
    } catch (e) {
      if (cacheKey != null) {
        final cached = prefs.getString(cacheKey);
        if (cached != null) {
          try {
            return jsonDecode(cached);
          } catch (_) {
            await prefs.remove(cacheKey);
          }
        }
      }
      rethrow;
    }
  }

  /// Surah list from bundled metadata — no network needed.
  Future<List<SurahMeta>> fetchSurahs() async {
    final quran = await BundledQuran.load();
    return quran.surahs.map(SurahMeta.fromInfo).toList();
  }

  /// Which API editions a surah open needs, or null when everything
  /// shown is bundled (Bengali default with transliteration off):
  /// then no request is made at all.
  String? _editionsPath(int number, String translation, bool includeTranslit) {
    final bundled = translation == kBengaliTranslationId;
    if (bundled) {
      return includeTranslit
          ? '/surah/$number/editions/en.transliteration'
          : null;
    }
    return includeTranslit
        ? '/surah/$number/editions/$translation,en.transliteration'
        : '/surah/$number/editions/$translation';
  }

  String _cacheKey(int number, String translation, bool includeTranslit) =>
      includeTranslit
          ? 'cache-surah-$number-$translation'
          : 'cache-surah-$number-$translation-notl';

  /// Validate an editions response against the surah's ayah count and
  /// sequential numberInSurah before zipping by index. Returns null
  /// for any shape mismatch, so a changed/malformed API response is
  /// discarded instead of silently blanking or misaligning ayahs.
  ({List<String> translation, List<String> translit})? _parseEditions(
    Object? decoded, {
    required int expectedAyahs,
    required bool bundled,
    required bool includeTranslit,
  }) {
    if (decoded is! Map) return null;
    final data = decoded['data'];
    if (data is! List) return null;
    final wanted = bundled ? 1 : (includeTranslit ? 2 : 1);
    if (data.length < wanted) return null;
    List<String>? textsOf(Object? edition) {
      if (edition is! Map) return null;
      final ayahs = edition['ayahs'];
      if (ayahs is! List || ayahs.length != expectedAyahs) return null;
      final texts = <String>[];
      for (var i = 0; i < ayahs.length; i++) {
        final a = ayahs[i];
        if (a is! Map) return null;
        if ((a['numberInSurah'] as num?)?.toInt() != i + 1) return null;
        final text = a['text'];
        if (text is! String) return null;
        texts.add(text);
      }
      return texts;
    }

    if (bundled) {
      final tl = textsOf(data[0]);
      if (tl == null) return null;
      return (translation: const <String>[], translit: tl);
    }
    final tr = textsOf(data[0]);
    if (tr == null) return null;
    if (!includeTranslit) return (translation: tr, translit: const <String>[]);
    final tl = textsOf(data[1]);
    if (tl == null) return null;
    return (translation: tr, translit: tl);
  }

  ({SurahMeta meta, List<Ayah> ayahs}) _buildSurah(
    BundledQuran quran,
    int number,
    String translation,
    ({List<String> translation, List<String> translit})? editions,
    List<BengaliAyah> bnAyahs,
  ) {
    final info = quran.surahInfo(number);
    final arabic = quran.ayahsOf(number);
    final bundled = translation == kBengaliTranslationId;
    String at(List<String> list, int i) => i < list.length ? list[i] : '';
    return (
      meta: SurahMeta.fromInfo(info),
      ayahs: [
        for (var i = 0; i < arabic.length; i++)
          Ayah(
            global: quran.globalNumber(number, i + 1),
            numberInSurah: i + 1,
            arabic: arabic[i],
            translation: bundled
                ? (i < bnAyahs.length ? bnAyahs[i].translation : '')
                : at(editions?.translation ?? const [], i),
            footnotes:
                bundled && i < bnAyahs.length ? bnAyahs[i].footnotes : '',
            translit: at(editions?.translit ?? const [], i),
            page: i < info.pages.length ? info.pages[i] : 0,
            juz: i < info.juzs.length ? info.juzs[i] : 0,
          ),
      ],
    );
  }

  Future<List<BengaliAyah>> _bnAyahs(int number, String translation) async =>
      translation == kBengaliTranslationId
          ? (await BundledBengali.load()).ayahsOf(number)
          : const <BengaliAyah>[];

  /// Offline-first surah load. Bundled Arabic (+ Bengali default) is
  /// returned immediately and never waits on the network:
  /// transliteration / other translations come from the on-device
  /// cache when present, and the reader fills them in via
  /// [refreshSurah] in the background. Only a non-bundled translation
  /// with nothing cached waits for the network, because there is no
  /// bundled text to show for it. With transliteration off and the
  /// bundled translation selected, no request is made at all.
  Future<({SurahMeta meta, List<Ayah> ayahs})> fetchSurah(
    int number,
    String translation, {
    bool includeTranslit = true,
  }) async {
    final quran = await BundledQuran.load();
    final bnAyahs = await _bnAyahs(number, translation);
    final bundled = translation == kBengaliTranslationId;
    final path = _editionsPath(number, translation, includeTranslit);
    if (path == null) {
      return _buildSurah(quran, number, translation, null, bnAyahs);
    }
    final expected = quran.surahInfo(number).numberOfAyahs;
    final prefs = await SharedPreferences.getInstance();
    final cacheKey = _cacheKey(number, translation, includeTranslit);
    final cached = prefs.getString(cacheKey);
    if (cached != null) {
      Object? decoded;
      try {
        decoded = jsonDecode(cached);
      } catch (_) {
        decoded = null;
      }
      final editions = _parseEditions(
        decoded,
        expectedAyahs: expected,
        bundled: bundled,
        includeTranslit: includeTranslit,
      );
      if (editions != null) {
        return _buildSurah(quran, number, translation, editions, bnAyahs);
      }
      await prefs.remove(cacheKey);
    }
    if (bundled) {
      // Show bundled Arabic + Bengali now; transliteration arrives
      // via refreshSurah without blocking reading.
      return _buildSurah(quran, number, translation, null, bnAyahs);
    }
    final refreshed = await refreshSurah(
      number,
      translation,
      includeTranslit: includeTranslit,
    );
    return refreshed ?? _buildSurah(quran, number, translation, null, bnAyahs);
  }

  /// Background refresh of the network editions (transliteration /
  /// non-bundled translation). Returns the rebuilt surah on success,
  /// null on any failure or invalid response; only validated
  /// responses are cached.
  Future<({SurahMeta meta, List<Ayah> ayahs})?> refreshSurah(
    int number,
    String translation, {
    bool includeTranslit = true,
  }) async {
    final path = _editionsPath(number, translation, includeTranslit);
    if (path == null) return null;
    try {
      final quran = await BundledQuran.load();
      final res = await _client
          .get(Uri.parse('$kApiBase$path'))
          .timeout(const Duration(seconds: 20));
      if (res.statusCode != 200) return null;
      final editions = _parseEditions(
        jsonDecode(res.body),
        expectedAyahs: quran.surahInfo(number).numberOfAyahs,
        bundled: translation == kBengaliTranslationId,
        includeTranslit: includeTranslit,
      );
      if (editions == null) return null;
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _cacheKey(number, translation, includeTranslit),
        res.body,
      );
      return _buildSurah(
        quran,
        number,
        translation,
        editions,
        await _bnAyahs(number, translation),
      );
    } catch (_) {
      return null;
    }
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
      translationText = (await BundledBengali.load())
              .ayah(loc.surah, loc.ayah)
              ?.translation ??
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
