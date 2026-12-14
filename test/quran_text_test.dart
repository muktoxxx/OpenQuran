import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_test/flutter_test.dart';
import 'package:open_quran_habit/quran_text.dart';

/// Integrity tests for the bundled Tanzil Uthmani text.
/// See VERIFICATION.md — these must never be weakened to make a
/// modified text pass; if the asset changes, re-verify against
/// tanzil.net and update the hash + VERIFICATION.md together.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('bundled asset hash matches the verified Tanzil download', () async {
    final data = await rootBundle.load(kTanzilAsset);
    final bytes = data.buffer.asUint8List();
    expect(sha256Hex(bytes), kTanzilSha256);
  });

  test('114 surahs, 6,236 ayahs, counts match metadata', () async {
    final quran = await BundledQuran.load();
    expect(quran.surahs.length, 114);
    expect(quran.totalAyahs, 6236);
    for (final info in quran.surahs) {
      expect(quran.ayahsOf(info.number).length, info.numberOfAyahs,
          reason: 'surah ${info.number} ayah count');
      expect(quran.ayahsOf(info.number).every((a) => a.isNotEmpty), isTrue,
          reason: 'surah ${info.number} has an empty ayah');
    }
  });

  test('spot-check ayahs against Tanzil strings', () async {
    final quran = await BundledQuran.load();
    // 1:1 — basmala is ayah 1 of Al-Fatiha.
    expect(quran.ayahText(1, 1), 'بِسْمِ ٱللَّهِ ٱلرَّحْمَٰنِ ٱلرَّحِيمِ');
    // 2:255 (Ayat al-Kursi) opening.
    expect(quran.ayahText(2, 255),
        startsWith('ٱللَّهُ لَآ إِلَٰهَ إِلَّا هُوَ ٱلْحَىُّ ٱلْقَيُّومُ'));
    // 112:1 — basmala prefixed to ayah 1 (Tanzil/Madinah convention).
    expect(quran.ayahText(112, 1),
        'بِسْمِ ٱللَّهِ ٱلرَّحْمَٰنِ ٱلرَّحِيمِ قُلْ هُوَ ٱللَّهُ أَحَدٌ');
    // 9:1 — At-Tawbah has no basmala.
    expect(quran.ayahText(9, 1), startsWith('بَرَآءَةٌ'));
    // Last ayah of the mushaf.
    expect(quran.ayahText(114, 6), 'مِنَ ٱلْجِنَّةِ وَٱلنَّاسِ');
  });

  test('global numbering round-trips', () async {
    final quran = await BundledQuran.load();
    expect(quran.globalNumber(1, 1), 1);
    expect(quran.globalNumber(2, 1), 8);
    expect(quran.globalNumber(114, 6), 6236);
    expect(quran.locate(1), (surah: 1, ayah: 1));
    expect(quran.locate(6236), (surah: 114, ayah: 6));
    expect(quran.locate(262), (surah: 2, ayah: 255));
  });
}
