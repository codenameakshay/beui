/// Hand-drawn animated stamp icons for [BeuiVolvelle], on a 24-unit grid.
///
/// Port of `components/motion/volvelle/icons.ts`. Each icon maps progress
/// `0..1` to a fixed list of layers built directly as [Path] objects so
/// animating icons never format or cache SVG strings per frame.
library;

import 'dart:math' as math;
import 'dart:ui';

import '_volvelle_geometry.dart';

/// How one layer of a [BeuiVolvelleIcon] is painted.
enum BeuiVolvelleLayerKind {
  /// Filled in the icon's foreground color.
  ink,

  /// Stroked in the icon's foreground color.
  line,

  /// Stroked in the color behind the icon, cutting out the shape beneath it.
  cut,
}

/// One vector layer of a [BeuiVolvelleIcon], on a 24-unit grid.
class BeuiVolvelleLayer {
  /// Creates a layer of [kind] drawn with [path].
  const BeuiVolvelleLayer(this.kind, this.path);

  /// Creates a filled [BeuiVolvelleLayerKind.ink] layer.
  const BeuiVolvelleLayer.ink(this.path) : kind = BeuiVolvelleLayerKind.ink;

  /// Creates a stroked [BeuiVolvelleLayerKind.line] layer.
  const BeuiVolvelleLayer.line(this.path) : kind = BeuiVolvelleLayerKind.line;

  /// Creates a cutout [BeuiVolvelleLayerKind.cut] layer.
  const BeuiVolvelleLayer.cut(this.path) : kind = BeuiVolvelleLayerKind.cut;

  /// Fill, stroke, or background cutout.
  final BeuiVolvelleLayerKind kind;

  /// Geometry in the icon's 24-by-24 coordinate space.
  final Path path;
}

/// Function from progress (`0` at rest to `1` active) to a fixed list of
/// layers drawn on a 24-unit grid.
typedef BeuiVolvelleIcon = List<BeuiVolvelleLayer> Function(double progress);

double _seg(double h, double a, double b) => volvelleClamp((h - a) / (b - a));

double _io(double t) =>
    t < 0.5 ? 4 * t * t * t : 1 - math.pow(-2 * t + 2, 3).toDouble() / 2;

double _out(double t) {
  final u = 1 - t;
  return 1 - u * u * u;
}

double _back(double t) {
  final u = t - 1;
  return 1 + 2.4 * u * u * u + 1.4 * u * u;
}

Path _box(double x, double y, double w, double h, double r) {
  final q = math.min(r, math.min(w / 2, h / 2));
  return Path()..addRRect(
    RRect.fromRectAndRadius(Rect.fromLTWH(x, y, w, h), Radius.circular(q)),
  );
}

Path _disc(double x, double y, double r) =>
    Path()..addOval(Rect.fromCircle(center: Offset(x, y), radius: r));

void _addDot(Path path, double x, double y) {
  path
    ..moveTo(x, y)
    ..lineTo(x + 0.01, y);
}

/// A line that runs out of its far end, then is drawn again from the start.
(double, double) _again(double h) {
  if (h <= 0 || h >= 1) return (0, 1);
  if (h < 0.38) return (_io(h / 0.38), 1);
  return (0, _io((h - 0.38) / 0.62));
}

void _addRun(Path path, double x0, double y, double x1, (double, double) span) {
  final (a, b) = span;
  if (b - a < 0.03) return;
  path
    ..moveTo(volvelleMix(x0, x1, a), y)
    ..lineTo(volvelleMix(x0, x1, b), y);
}

/// Built-in animated stamp icons for [BeuiVolvelle], ported from
/// `volvelleIcons`.
abstract final class BeuiVolvelleIcons {
  /// Envelope whose flap swings up as the letter inside is written.
  static List<BeuiVolvelleLayer> mail(double h) {
    final apex = volvelleMix(13.6, 1.9, _io(_seg(h, 0, 0.55)));
    const lip = 6.9;

    final flap = Path();
    final seam = Path();
    if (apex < lip) {
      flap
        ..moveTo(4.6, lip)
        ..lineTo(11, apex + 0.9)
        ..quadraticBezierTo(12, apex, 13, apex + 0.9)
        ..lineTo(19.4, lip)
        ..close();
    } else {
      seam
        ..moveTo(4.4, 7.9)
        ..lineTo(12, apex)
        ..lineTo(19.6, 7.9);
    }

    final lines = Path();
    _addRun(lines, 7.4, 11, 16.6, (0, _io(_seg(h, 0.45, 0.8))));
    _addRun(lines, 7.4, 14.8, 13, (0, _io(_seg(h, 0.62, 1))));

    return [
      BeuiVolvelleLayer.ink(_box(2.8, 6, 18.4, 13.6, 3)),
      BeuiVolvelleLayer.ink(flap),
      BeuiVolvelleLayer.cut(seam),
      BeuiVolvelleLayer.cut(lines),
    ];
  }

  /// Calendar whose day hops along the week and leaves visited days behind.
  static List<BeuiVolvelleLayer> calendar(double h) {
    final t = _io(_seg(h, 0.05, 0.95)) * 2;
    final hop = math.sin(math.pi * t).abs();
    final x = 7.8 + 4.2 * t;

    final pins = Path()
      ..moveTo(8, 2.9)
      ..lineTo(8, 5.3)
      ..moveTo(16, 2.9)
      ..lineTo(16, 5.3);

    final rule = Path()
      ..moveTo(3.4, 9.5)
      ..lineTo(20.6, 9.5);

    final dots = Path();
    _addDot(dots, x, 15.6 - 2.6 * hop);
    if (t > 0.55) _addDot(dots, 7.8, 15.6);
    if (t > 1.55) _addDot(dots, 12, 15.6);

    return [
      BeuiVolvelleLayer.ink(_box(3.2, 4.6, 17.6, 16, 3.4)),
      BeuiVolvelleLayer.line(pins),
      BeuiVolvelleLayer.cut(rule),
      BeuiVolvelleLayer.cut(dots),
    ];
  }

  /// Task checkbox that rounds itself off as the tick is drawn again.
  static List<BeuiVolvelleLayer> tasks(double h) {
    final k = math.sin(math.pi * _io(h));
    final half = 8.7 - 0.7 * k;
    final (a, b) = _again(h);

    Offset pt(double t) => t < 0.36
        ? Offset(7.9 + (t / 0.36) * 2.9, 12.3 + (t / 0.36) * 2.9)
        : Offset(
            10.8 + ((t - 0.36) / 0.64) * 5.4,
            15.2 - ((t - 0.36) / 0.64) * 6.2,
          );

    final tick = Path();
    if (b - a > 0.03) {
      for (var i = 0; i <= 16; i++) {
        final p = pt(volvelleMix(a, b, i / 16));
        if (i == 0) {
          tick.moveTo(p.dx, p.dy);
        } else {
          tick.lineTo(p.dx, p.dy);
        }
      }
    }

    return [
      BeuiVolvelleLayer.ink(
        _box(
          12 - half,
          12 - half,
          half * 2,
          half * 2,
          volvelleMix(4.6, half, _io(h)),
        ),
      ),
      BeuiVolvelleLayer.cut(tick),
    ];
  }

  /// Page with three lines rubbed out and written again one after another.
  static List<BeuiVolvelleLayer> notes(double h) {
    final lines = Path();
    _addRun(lines, 8, 8, 16, _again(_seg(h, 0, 0.7)));
    _addRun(lines, 8, 12, 16, _again(_seg(h, 0.12, 0.85)));
    _addRun(lines, 8, 16, 12.6, _again(_seg(h, 0.26, 1)));
    return [
      BeuiVolvelleLayer.ink(_box(4.2, 2.9, 15.6, 18.2, 3.2)),
      BeuiVolvelleLayer.cut(lines),
    ];
  }

  /// Folder whose front leans out while a sheet rises from inside.
  static List<BeuiVolvelleLayer> files(double h) {
    final t = _back(_seg(h, 0, 0.7));
    final up = _back(_seg(h, 0.18, 1));
    final top = volvelleMix(10, 12.2, t);
    final lean = 1.9 * t;

    final backTab = Path()
      ..moveTo(3, 7)
      ..quadraticBezierTo(3, 4.4, 5.6, 4.4)
      ..lineTo(8.8, 4.4)
      ..quadraticBezierTo(9.9, 4.4, 10.6, 5.2)
      ..lineTo(11.6, 6.4)
      ..lineTo(17.4, 6.4)
      ..quadraticBezierTo(20, 6.4, 20, 9)
      ..lineTo(20, 17)
      ..lineTo(3, 17)
      ..close();

    final sheet = _box(6.6, 9.2 - 5.4 * up, 10, 9, 1.4);

    final front = Path()
      ..moveTo(3 + lean, top + 1.6)
      ..quadraticBezierTo(3.2 + lean, top, 4.8 + lean, top)
      ..lineTo(19.4 + lean * 0.8, top)
      ..quadraticBezierTo(21.4 + lean * 0.8, top, 21 + lean * 0.7, top + 1.7)
      ..lineTo(19.9, 18.2)
      ..quadraticBezierTo(19.4, 20.2, 17.4, 20.2)
      ..lineTo(5.2, 20.2)
      ..quadraticBezierTo(3, 20.2, 3, 18)
      ..close();

    return [
      BeuiVolvelleLayer.ink(backTab),
      BeuiVolvelleLayer.cut(sheet),
      BeuiVolvelleLayer.ink(sheet),
      BeuiVolvelleLayer.cut(front),
      BeuiVolvelleLayer.ink(front),
    ];
  }

  static void _addBody(Path path, double x, double y) {
    path
      ..moveTo(x - 5.6, y + 7.4)
      ..cubicTo(x - 5.6, y - 0.6, x + 5.6, y - 0.6, x + 5.6, y + 7.4)
      ..quadraticBezierTo(x + 5.6, y + 8.4, x + 4.6, y + 8.4)
      ..lineTo(x - 4.6, y + 8.4)
      ..quadraticBezierTo(x - 5.6, y + 8.4, x - 5.6, y + 7.4)
      ..close();
  }

  /// Two figures: one nods, the other steps out from behind and nods back.
  static List<BeuiVolvelleLayer> people(double h) {
    final step = _io(_seg(h, 0.2, 0.75));
    double nod(double a, double b) => 1.5 * math.sin(math.pi * _seg(h, a, b));
    final fx = volvelleMix(9.4, 7.8, step);
    final bx = volvelleMix(14.8, 16.6, step);

    final front = _disc(fx + nod(0, 0.35) * 0.4, 7.6 + nod(0, 0.35), 3.5);
    _addBody(front, fx, 11.4);

    final rear = _disc(bx - nod(0.65, 1) * 0.4, 8.2 + nod(0.65, 1), 3.1);
    _addBody(rear, bx, 11.4);

    return [
      BeuiVolvelleLayer.ink(rear),
      BeuiVolvelleLayer.cut(front),
      BeuiVolvelleLayer.ink(front),
    ];
  }

  /// Timer that presses, winds right up, and runs down again.
  static List<BeuiVolvelleLayer> focus(double h) {
    final press = math.sin(math.pi * _seg(h, 0, 0.28));
    final full = h < 0.55
        ? volvelleMix(0.26, 0.998, _io(_seg(h, 0.1, 0.55)))
        : volvelleMix(0.998, 0.62, _out(_seg(h, 0.55, 1)));
    final a = full * volvelleTau;
    final x = 12 + 5.4 * math.sin(a);
    final y = 13.2 - 5.4 * math.cos(a);

    final button = Path()
      ..moveTo(10, 2.4 + 1.1 * press)
      ..lineTo(14, 2.4 + 1.1 * press);

    final wedge = Path()
      ..moveTo(12, 13.2)
      ..lineTo(12, 7.8)
      ..arcToPoint(
        Offset(x, y),
        radius: const Radius.circular(5.4),
        largeArc: full > 0.5,
      )
      ..close();

    return [
      BeuiVolvelleLayer.line(_disc(12, 13.2, 7.9)),
      BeuiVolvelleLayer.line(button),
      BeuiVolvelleLayer.ink(wedge),
    ];
  }

  /// Magnifying glass that looks around while what it finds grows.
  static List<BeuiVolvelleLayer> search(double h) {
    final a = volvelleTau * _io(h);
    final r = 1.7 * math.sin(math.pi * h);
    final x = 10.4 + r * math.sin(a);
    final y = 10.4 - r * math.cos(a);
    final g = 2 + 1.5 * _back(_seg(h, 0.5, 1));

    final handle = Path()
      ..moveTo(x + 5.1, y + 5.1)
      ..lineTo(20.4 + (x - 10.4) * 0.6, 20.4 + (y - 10.4) * 0.6);

    return [
      BeuiVolvelleLayer.line(_disc(x, y, 6.9)),
      BeuiVolvelleLayer.line(handle),
      BeuiVolvelleLayer.ink(
        _disc(x - r * 0.9 * math.sin(a), y + r * 0.9 * math.cos(a), g),
      ),
    ];
  }
}
