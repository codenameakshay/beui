/// Radial math and path builders for [BeuiVolvelle].
///
/// Package-internal. Not exported from `lib/beui.dart`.
///
/// Port of `components/motion/volvelle/geometry.ts`. Angles are clockwise from
/// the top, and everything is drawn round (0, 0). Builds [Path] objects
/// directly so animations never format or cache SVG strings per frame.
library;

import 'dart:math' as math;
import 'dart:ui';

/// Full circle in radians.
const double volvelleTau = math.pi * 2;

/// Radius as a function of angle (clockwise from the top).
typedef VolvelleRadiusFn = double Function(double angle);

/// Linear interpolation between [a] and [b].
double volvelleMix(double a, double b, double t) => a + (b - a) * t;

/// Clamps [v] to [[a], [b]].
double volvelleClamp(double v, [double a = 0, double b = 1]) =>
    math.min(b, math.max(a, v));

/// Smoothstep interpolation between edges [a] and [b].
double volvelleSmooth(double a, double b, double v) {
  final t = volvelleClamp((v - a) / (b - a));
  return t * t * (3 - 2 * t);
}

/// Wraps an angle into `[-pi, pi)`.
double volvelleWrap(double a) =>
    ((((a + math.pi) % volvelleTau) + volvelleTau) % volvelleTau) - math.pi;

/// Polar coordinates clockwise from top to Cartesian [Offset].
Offset volvelleAt(double r, double a) =>
    Offset(r * math.sin(a), -r * math.cos(a));

/// Gaussian bell centered at 0 with spread [s].
double volvelleBell(double d, double s) => math.exp(-math.pow(d / s, 2));

/// A fisheye bent round a circle (Leung and Apperley's one-dimensional form, on
/// angles). Room is made at the focus and taken from the far side, and the
/// whole is always one full turn.
double volvelleFisheye(double d, double power) {
  final s = d.sign;
  final x = d.abs() / math.pi;
  if (x > 1) {
    return s * (volvelleTau - volvelleFisheye(volvelleTau - d.abs(), power));
  }
  return (s * math.pi * (power + 1) * x) / (power * x + 1);
}

const double _kCornerHandle = 0.56;

/// A piece of a ring whose edges may swell. The gap to the next piece is the
/// same width all the way in. Returns an empty [Path] when too narrow.
Path volvellePiece(
  double a0,
  double a1,
  VolvelleRadiusFn inner,
  VolvelleRadiusFn outer,
  double gap,
  double corner,
) {
  final path = Path();
  final mid = (a0 + a1) / 2;
  final ri = inner(mid);
  final ro = outer(mid);
  double tuck(double r) =>
      math.asin(math.min(0.99, gap / 2 / math.max(r, 1.0)));
  final wide = (a1 - a0 - 2 * tuck(ri)) * ri;
  if (wide < 1.5 || ro - ri < 1) return path;

  final c = math.min(corner, math.min(wide / 2.05, (ro - ri) / 2.05));
  void arc(VolvelleRadiusFn r, double from, double to) {
    final n = math.max(3, ((to - from).abs() / 0.045).ceil());
    for (var i = 1; i <= n; i++) {
      final a = volvelleMix(from, to, i / n);
      final pt = volvelleAt(r(a), a);
      path.lineTo(pt.dx, pt.dy);
    }
  }

  void bend(double r0, double t0, double rc, double tc, double r1, double t1) {
    final c1 = volvelleAt(
      volvelleMix(r0, rc, _kCornerHandle),
      volvelleMix(t0, tc, _kCornerHandle),
    );
    final c2 = volvelleAt(
      volvelleMix(r1, rc, _kCornerHandle),
      volvelleMix(t1, tc, _kCornerHandle),
    );
    final end = volvelleAt(r1, t1);
    path.cubicTo(c1.dx, c1.dy, c2.dx, c2.dy, end.dx, end.dy);
  }

  final ol = a0 + tuck(ro);
  final or = a1 - tuck(ro);
  final il = a0 + tuck(ri);
  final ir = a1 - tuck(ri);
  final outerL = outer(ol);
  final outerR = outer(or);
  final innerL = inner(il);
  final innerR = inner(ir);
  double side(double r, bool left) => left ? a0 + tuck(r) : a1 - tuck(r);

  final startAngle = ol + c / outerL;
  final startPt = volvelleAt(outer(startAngle), startAngle);
  path.moveTo(startPt.dx, startPt.dy);

  final outerEndAngle = or - c / outerR;
  arc(outer, startAngle, outerEndAngle);
  bend(
    outer(outerEndAngle),
    outerEndAngle,
    outerR,
    or,
    outerR - c,
    side(outerR - c, false),
  );

  final rightInnerStart = volvelleAt(innerR + c, side(innerR + c, false));
  path.lineTo(rightInnerStart.dx, rightInnerStart.dy);

  final innerEndAngle = ir - c / innerR;
  bend(
    innerR + c,
    side(innerR + c, false),
    innerR,
    ir,
    inner(innerEndAngle),
    innerEndAngle,
  );

  final innerStartAngle = il + c / innerL;
  arc(inner, innerEndAngle, innerStartAngle);
  bend(
    inner(innerStartAngle),
    innerStartAngle,
    innerL,
    il,
    innerL + c,
    side(innerL + c, true),
  );

  final leftOuterStart = volvelleAt(outerL - c, side(outerL - c, true));
  path.lineTo(leftOuterStart.dx, leftOuterStart.dy);
  bend(
    outerL - c,
    side(outerL - c, true),
    outerL,
    ol,
    outer(startAngle),
    startAngle,
  );
  path.close();
  return path;
}

/// A closed outline from a radius for every angle.
Path volvelleBlob(VolvelleRadiusFn r, [int n = 120]) {
  final path = Path();
  for (var i = 0; i < n; i++) {
    final a = (i / n) * volvelleTau;
    final pt = volvelleAt(r(a), a);
    if (i == 0) {
      path.moveTo(pt.dx, pt.dy);
    } else {
      path.lineTo(pt.dx, pt.dy);
    }
  }
  path.close();
  return path;
}

/// How far the edge of a pill is from its middle, in any direction.
VolvelleRadiusFn volvellePill(double halfW, double halfH) => (a) {
  final x = math.sin(a).abs();
  final y = math.cos(a).abs();
  final run = halfW - halfH;
  if (y > 1e-6 && (halfH / y) * x <= run) return halfH / y;
  return run * x + math.sqrt(math.max(0.0, halfH * halfH - run * run * y * y));
};
