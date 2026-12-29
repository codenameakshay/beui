/// Geometry, math helpers and surface paths for [BeuiArcDock].
///
/// Package-internal. Not exported from `lib/beui.dart`.
///
/// Port of `components/motion/arc-dock/geometry.ts`, `math.ts`, and the path
/// builders in `surface.tsx`.
library;

import 'dart:math' as math;
import 'dart:ui';

import '_svg_path.dart';

/// Tile width and height in dock units.
const double kArcDockTile = 60;

/// Padding round every raised shape: tiles, center button, cone.
const double kArcDockPad = 10;

/// Gap between two adjacent tiles.
const double kArcDockGap = 6;

/// Corner radius of a tile and of a sweeping sheet's leading edge.
const double kArcDockCorner = 20;

/// Outer corner radius of the bar itself.
const double kArcDockRound = kArcDockCorner + kArcDockPad; // 30

/// Radius of the raised center button.
const double kArcDockPlus = kArcDockTile / 2; // 30

/// Radius of the bar's collar and concave shoulders round the button.
const double kArcDockCollar = kArcDockPlus + kArcDockPad; // 40

/// How far the center of the plus button sits below the bar's top edge.
const double kArcDockDrop = kArcDockPad / 2; // 5

/// Natural width of the dock bar (352).
const double kArcDockBarWidth =
    4 * kArcDockTile + 2 * kArcDockGap + 2 * kArcDockCollar + 2 * kArcDockPad;

/// Natural height of the dock bar (80).
const double kArcDockBarHeight = kArcDockTile + 2 * kArcDockPad;

/// Outer radius of the expanded fan (85), so the arc stands as high above the
/// bar as the bar is tall.
const double kArcDockArc = kArcDockBarHeight + kArcDockDrop;

/// Total natural height of the dock including the open fan (160).
const double kArcDockHeight = kArcDockBarHeight + kArcDockArc - kArcDockDrop;

/// Outer radius of a tool's highlight cone (75).
const double kArcDockCone = kArcDockArc - kArcDockPad;

/// Angle spanned by one of the three tools (`pi / 3`).
const double kArcDockThird = math.pi / 3;

/// Radius at the centroid of a tool's cone sector, not halfway along it.
final double kArcDockOrbit =
    ((2 / 3) *
        (math.pow(kArcDockCone, 3) - math.pow(kArcDockPlus, 3)) *
        math.sin(kArcDockThird / 2)) /
    ((math.pow(kArcDockCone, 2) - math.pow(kArcDockPlus, 2)) *
        (kArcDockThird / 2));

/// How far past level the sheets turn so the last degrees are not a crawl.
const double kArcDockPast = 0.3;

/// Fraction of a sheet's turn where it meets the bar on the far side.
const double kArcDockEdge = math.pi / (math.pi + kArcDockPast);

/// Built-in destination IDs from left to right.
const List<String> kArcDockTabIds = [
  'discover',
  'layers',
  'messages',
  'studio',
];

/// Built-in tool definitions from left to right.
///
/// `at` is the center angle of the tool's third, anticlockwise from the right.
const List<({String id, double at})> kArcDockTools = [
  (id: 'draft', at: 2.5 * kArcDockThird),
  (id: 'capture', at: 1.5 * kArcDockThird),
  (id: 'voice', at: 0.5 * kArcDockThird),
];

/// Linear interpolation from [a] to [b] by [t].
double arcDockMix(double a, double b, double t) => a + (b - a) * t;

/// Clamps [v] to `[min, max]`.
double arcDockClamp(double v, [double min = 0, double max = 1]) =>
    v < min ? min : (v > max ? max : v);

/// Rounds [v] to two decimal places, matching the source's `round`.
double arcDockRound(double v) => (v * 100).roundToDouble() / 100;

/// Built-in closed tray silhouette, sharing the plus button's center `(0, 0)`.
final Path kArcDockClosedTray = arcDockTrayPath(kArcDockCollar);

/// Built-in expanded tray silhouette, sharing the plus button's center `(0, 0)`.
final Path kArcDockExpandedTray = arcDockTrayPath(kArcDockArc);

/// Highlight cone silhouette from `surface.tsx`.
final Path kArcDockConePath = beuiSvgPath(
  'M0 -7L-26 -52Q-36 -71 -13 -74A$kArcDockCone $kArcDockCone 0 0 1 13 -74Q36 -71 26 -52Z',
);

/// Builds the tray outline for crown radius [radius] in surface coordinates
/// (origin at the plus button center).
Path arcDockTrayPath(double radius) {
  const shoulder = kArcDockCollar;
  const dy = shoulder + kArcDockDrop;
  final dx = math.sqrt((radius + shoulder) * (radius + shoulder) - dy * dy);
  final x = (dx * radius) / (radius + shoulder);
  final y = (-dy * radius) / (radius + shoulder);
  const w = kArcDockBarWidth / 2;
  const h = kArcDockBarHeight - kArcDockDrop;
  const r = kArcDockRound;

  return Path()
    ..moveTo(-w + r, -kArcDockDrop)
    ..lineTo(-dx, -kArcDockDrop)
    ..arcToPoint(
      Offset(-x, y),
      radius: const Radius.circular(shoulder),
      clockwise: false,
    )
    ..arcToPoint(Offset(x, y), radius: Radius.circular(radius), clockwise: true)
    ..arcToPoint(
      Offset(dx, -kArcDockDrop),
      radius: const Radius.circular(shoulder),
      clockwise: false,
    )
    ..lineTo(w - r, -kArcDockDrop)
    ..arcToPoint(
      const Offset(w, r - kArcDockDrop),
      radius: const Radius.circular(r),
      clockwise: true,
    )
    ..lineTo(w, h - r)
    ..arcToPoint(
      const Offset(w - r, h),
      radius: const Radius.circular(r),
      clockwise: true,
    )
    ..lineTo(-w + r, h)
    ..arcToPoint(
      const Offset(-w, h - r),
      radius: const Radius.circular(r),
      clockwise: true,
    )
    ..lineTo(-w, r - kArcDockDrop)
    ..arcToPoint(
      const Offset(-w + r, -kArcDockDrop),
      radius: const Radius.circular(r),
      clockwise: true,
    )
    ..close();
}

/// Builds the sweeping sheet path for angle [turn] and radius [r].
///
/// The leading corner rolls around the pivot as each sheet clears the button.
Path arcDockSweepPath(double turn, double r) {
  if (turn <= 0 || r <= 0) return Path();
  final angle = math.min(math.pi, turn);
  final corner = math.min(kArcDockCorner, (r * angle) / 3);
  if (corner <= 1e-4 || r <= 2 * corner) {
    final end = Offset(-r * math.cos(angle), -r * math.sin(angle));
    return Path()
      ..moveTo(0, 0)
      ..lineTo(-r, 0)
      ..arcToPoint(end, radius: Radius.circular(r), clockwise: true)
      ..close();
  }
  final a = angle - math.asin((corner / (r - corner)).clamp(-1.0, 1.0));
  final edge = math.sqrt(r * (r - 2 * corner));
  final mid = Offset(-r * math.cos(a), -r * math.sin(a));
  final end = Offset(-edge * math.cos(angle), -edge * math.sin(angle));
  return Path()
    ..moveTo(0, 0)
    ..lineTo(-r, 0)
    ..arcToPoint(mid, radius: Radius.circular(r), clockwise: true)
    ..arcToPoint(end, radius: Radius.circular(corner), clockwise: true)
    ..close();
}

/// Builds the clickable pie sector for a tool centered at angle [at], in the
/// `2 * ARC × ARC` tools coordinate space.
Path arcDockThirdPath(double at) {
  Offset spot(double r, double a) =>
      Offset(kArcDockArc + r * math.cos(a), kArcDockArc - r * math.sin(a));
  final start = spot(kArcDockArc, at + kArcDockThird / 2);
  final end = spot(kArcDockArc, at - kArcDockThird / 2);
  return Path()
    ..moveTo(kArcDockArc, kArcDockArc)
    ..lineTo(start.dx, start.dy)
    ..arcToPoint(
      end,
      radius: const Radius.circular(kArcDockArc),
      clockwise: true,
    )
    ..close();
}
