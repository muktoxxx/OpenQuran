/// Pure resume-position logic for the reader.
///
/// Bug fixed: resume used the *topmost* visible ayah, so after reading
/// down a screen Continue reopened several ayahs back, and the ayah
/// being read never counted. Resume is now the furthest ayah the
/// reader has actually reached on screen, and every ayah up to it
/// counts as read.
class AyahExtent {
  const AyahExtent(
      {required this.index, required this.top, required this.bottom});
  final int index;
  final double top;
  final double bottom;
}

/// Furthest ayah index reached: the last card whose top has entered
/// the lower three-quarters of the viewport (so a card barely peeking
/// at the very bottom does not jump the place ahead), or any card
/// already scrolled above. Returns null when nothing is measured.
int? furthestReachedIndex(List<AyahExtent> extents, double viewportHeight) {
  int? furthest;
  for (final e in extents) {
    final reached = e.bottom <= 140 || e.top < viewportHeight * 0.75;
    if (reached && (furthest == null || e.index > furthest)) {
      furthest = e.index;
    }
  }
  return furthest;
}
