import 'package:flutter_test/flutter_test.dart';
import 'package:open_quran_habit/reading_position.dart';

void main() {
  test('resume is furthest reached, not topmost visible', () {
    // Ayahs 10..14 on an 800px screen; 10 at top, 14 lower half.
    final extents = [
      for (var i = 0; i < 5; i++)
        AyahExtent(index: 10 + i, top: i * 160.0, bottom: i * 160.0 + 150),
    ];
    expect(furthestReachedIndex(extents, 800), 13);
  });

  test('card peeking at very bottom does not jump ahead', () {
    final extents = [
      const AyahExtent(index: 5, top: 0, bottom: 300),
      const AyahExtent(index: 6, top: 760, bottom: 900),
    ];
    expect(furthestReachedIndex(extents, 800), 5);
  });

  test('scrolled-past cards count even above viewport', () {
    final extents = [
      const AyahExtent(index: 20, top: -400, bottom: -100),
      const AyahExtent(index: 21, top: 100, bottom: 400),
    ];
    expect(furthestReachedIndex(extents, 800), 21);
  });

  test('nothing measured returns null', () {
    expect(furthestReachedIndex(const [], 800), isNull);
  });
}
