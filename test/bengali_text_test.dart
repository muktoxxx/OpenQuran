import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_test/flutter_test.dart';
import 'package:open_quran_habit/bengali_text.dart';
import 'package:open_quran_habit/quran_text.dart';

/// Integrity tests for the bundled Bengali translation (Rowwad
/// Translation Center v1.1.4 via QuranEnc.com). See VERIFICATION.md.
/// The translation must remain unmodified (QuranEnc terms); if the
/// asset changes, re-verify against QuranEnc and update the pinned
/// hash + VERIFICATION.md together.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('bundled asset hash matches the verified QuranEnc download',
      () async {
    final data = await rootBundle.load(kBengaliAsset);
    expect(sha256Hex(data.buffer.asUint8List()), kBengaliSha256);
  });

  test('114 surahs, 6,236 ayahs, counts match Arabic metadata', () async {
    final bn = await BundledBengali.load();
    final quran = await BundledQuran.load();
    expect(bn.totalAyahs, 6236);
    for (final info in quran.surahs) {
      final list = bn.ayahsOf(info.number);
      expect(list.length, info.numberOfAyahs,
          reason: 'surah ${info.number} ayah count');
      expect(list.every((a) => a.translation.trim().isNotEmpty), isTrue,
          reason: 'surah ${info.number} has an empty translation');
    }
  });

  test('spot-check Bengali ayahs', () async {
    final bn = await BundledBengali.load();
    expect(bn.ayah(1, 1)?.translation,
        'পরম করুণাময় অতি দয়ালু আল্লাহর নামে।');
    expect(bn.ayah(2, 255)?.translation,
        startsWith('আল্লাহ, তিনি ছাড়া কোনো সত্য ইলাহ নেই।'));
    expect(bn.ayah(112, 1)?.translation,
        'হে রাসূল! তুমি বলো: তিনিই আল্লাহ, এক-অদ্বিতীয়।');
    expect(bn.ayah(114, 6)?.translation, contains('জিনদের'));
  });
}
