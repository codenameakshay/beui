/// OKLab colour mixing, as CSS `color-mix(in oklab, ...)` does it.
///
/// Package-internal. Not exported from `lib/beui.dart`.
library;

import 'dart:math' as math;
import 'dart:ui';

double _toLinear(double c) =>
    c <= 0.04045 ? c / 12.92 : math.pow((c + 0.055) / 1.055, 2.4).toDouble();

double _toSrgb(double c) => c <= 0.0031308
    ? c * 12.92
    : 1.055 * math.pow(c, 1 / 2.4).toDouble() - 0.055;

(double, double, double) _toOklab(Color color) {
  final r = _toLinear(color.r);
  final g = _toLinear(color.g);
  final b = _toLinear(color.b);
  double cbrt(double c) => math.pow(math.max(0, c), 1 / 3).toDouble();
  final l = cbrt(0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b);
  final m = cbrt(0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b);
  final s = cbrt(0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b);
  return (
    0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s,
    1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s,
    0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s,
  );
}

Color _fromOklab(double lightness, double a, double b, double alpha) {
  double cube(double c) => c * c * c;
  final l = cube(lightness + 0.3963377774 * a + 0.2158037573 * b);
  final m = cube(lightness - 0.1055613458 * a - 0.0638541728 * b);
  final s = cube(lightness - 0.0894841775 * a - 1.2914855480 * b);
  double channel(double c) => _toSrgb(c.clamp(0.0, 1.0)).clamp(0.0, 1.0);
  return Color.from(
    alpha: alpha.clamp(0.0, 1.0),
    red: channel(4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s),
    green: channel(-1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s),
    blue: channel(-0.0041960863 * l - 0.7034186147 * m + 1.7076147010 * s),
  );
}

/// CSS `color-mix(in oklab, a share, b)`, with [share] of [a] from 0 to 1.
///
/// Colours count by how opaque they are, so mixing with a transparent one only
/// thins the other out.
Color beuiMixOklab(Color a, double share, Color b) {
  final alpha = a.a * share + b.a * (1 - share);
  if (alpha <= 0) return const Color(0x00000000);
  final (l1, a1, b1) = _toOklab(a);
  final (l2, a2, b2) = _toOklab(b);
  final ka = a.a * share / alpha;
  double mix(double x, double y) => x * ka + y * (1 - ka);
  return _fromOklab(mix(l1, l2), mix(a1, a2), mix(b1, b2), alpha);
}
