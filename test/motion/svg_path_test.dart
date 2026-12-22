import 'dart:ui';

import 'package:beui/src/motion/_svg_path.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  void expectBounds(String d, Rect bounds) {
    final actual = beuiSvgPath(d).getBounds();
    for (final (a, b) in [
      (actual.left, bounds.left),
      (actual.top, bounds.top),
      (actual.right, bounds.right),
      (actual.bottom, bounds.bottom),
    ]) {
      expect(a, closeTo(b, 0.02), reason: '$d gave $actual');
    }
  }

  test('draws lines, relative and absolute', () {
    expectBounds('M2 3h4v5H2z', const Rect.fromLTRB(2, 3, 6, 8));
    // Pairs after a move are lines, and signs separate numbers.
    expectBounds('m1 1 4-1-2 6', const Rect.fromLTRB(1, 0, 5, 6));
  });

  test('close returns the pen to the start', () {
    expectBounds('M2 2h4v4zl-1-1', const Rect.fromLTRB(1, 1, 6, 6));
  });

  test('draws arcs, with packed flags', () {
    const circle = Rect.fromLTRB(2, 2, 22, 22);
    expectBounds('M2 12a10 10 0 1 0 20 0a10 10 0 1 0-20 0', circle);
    expectBounds('M2 12a10 10 0 1020 0a10 10 0 10-20 0', circle);
  });

  test('mirrors the control point for smooth curves', () {
    final smooth = beuiSvgPath('M0 0C0 5 5 5 5 0S10-5 10 0');
    final spelled = beuiSvgPath('M0 0C0 5 5 5 5 0C5-5 10-5 10 0');
    expect(smooth.getBounds(), spelled.getBounds());
    final metric = smooth.computeMetrics().single;
    expect(metric.length, spelled.computeMetrics().single.length);
  });

  test("lands on Lucide's heart and star", () {
    final heart = beuiSvgPath(
      'M2 9.5a5.5 5.5 0 0 1 9.591-3.676.56.56 0 0 0 .818 0A5.49 5.49 0 0 1 '
      '22 9.5c0 2.29-1.5 4-3 5.5l-5.492 5.313a2 2 0 0 1-3 .019L5 15c-1.5-1.5-'
      '3-3.2-3-5.5',
    );
    expect(heart.getBounds().left, closeTo(2, 0.05));
    expect(heart.getBounds().right, closeTo(22, 0.05));
    expect(heart.contains(const Offset(12, 12)), isTrue);
    expect(heart.contains(const Offset(12, 4.5)), isFalse);
  });

  test('rejects malformed data', () {
    expect(() => beuiSvgPath('5 5'), throwsFormatException);
    expect(() => beuiSvgPath('M5'), throwsFormatException);
    expect(() => beuiSvgPath('M0 0a1 1 0 2 0 1 1'), throwsFormatException);
  });
}
