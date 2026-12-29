/// Hand-drawn puppet icons for [BeuiArcDock].
///
/// Package-internal. Not exported from `lib/beui.dart`.
///
/// Exact port of `components/motion/arc-dock/icons.tsx`: each icon is drawn on
/// a `24 × 24` grid with an outline that fills with ink from the bottom when
/// selected. Interior lines and marks flip to paper colour where the ink has
/// reached; bare strokes outside the shape tint to the rising ink gradient.
library;

import 'dart:math' as math;

import 'package:flutter/rendering.dart';

import '_arc_dock_geometry.dart';

/// Pointer offset relative to an icon's center, on the 24×24 grid.
class ArcDockLook {
  /// Creates a look vector.
  const ArcDockLook({this.x = 0, this.y = 0, this.near = 0});

  /// Horizontal offset in icon units.
  final double x;

  /// Vertical offset in icon units.
  final double y;

  /// Proximity from 0 (away) to 1 (directly over).
  final double near;

  /// Resting look state.
  static const ArcDockLook away = ArcDockLook();
}

/// Geometry of a single icon frame on the 24×24 grid.
class _Drawing {
  const _Drawing({
    required this.shape,
    this.move = 0,
    this.line,
    this.mark,
    this.bare = const [],
  });

  final Path shape;
  final double move;
  final Path? line;
  final Path? mark;
  final List<(Path path, double alpha)> bare;
}

double _part(double c) => c - c.floorToDouble();

double _there(double c) => math.sin(math.pi * c).abs();

Path _box(double x, double y, double w, double h, double r) => Path()
  ..addRRect(
    RRect.fromRectAndRadius(Rect.fromLTWH(x, y, w, h), Radius.circular(r)),
  );

Path _disc(double x, double y, double r) =>
    Path()
      ..addOval(Rect.fromCircle(center: Offset(x, y), radius: math.max(0, r)));

/// Builds the animated drawing for built-in icon [id].
_Drawing _drawIcon(String id, double c, ArcDockLook look) {
  switch (id) {
    // Needle points at the cursor and spins right round when touched.
    case 'discover':
      final a = math.pi / 4 + math.pi * c;
      Offset at(double r, double b) =>
          Offset(12 + r * math.sin(a + b), 12 - r * math.cos(a + b));
      final p0 = at(5.1, 0);
      final p1 = at(1.7, math.pi / 2);
      final p2 = at(5.1, math.pi);
      final p3 = at(1.7, -math.pi / 2);
      return _Drawing(
        shape: _disc(12, 12, 9.4),
        mark: Path()
          ..moveTo(p0.dx, p0.dy)
          ..lineTo(p1.dx, p1.dy)
          ..lineTo(p2.dx, p2.dy)
          ..lineTo(p3.dx, p3.dy)
          ..close(),
      );

    // Cards behind lean towards the cursor. Touched, each steps back.
    case 'layers':
      const slots = [(11.6, 6.4), (7.0, 6.2), (3.4, 3.4), (1.6, 0.6)];
      final t = _part(c);
      final lean = look.near * (look.x / 10).clamp(-1.0, 1.0);
      final bare = <(Path, double)>[];
      for (var i = 0; i < 3; i++) {
        final half = arcDockMix(slots[i].$2, slots[i + 1].$2, t);
        final y = arcDockMix(slots[i].$1, slots[i + 1].$1, t);
        final x0 = 12 - half + lean * 2.3 * (i + t);
        bare.add((
          Path()
            ..moveTo(x0, y)
            ..lineTo(x0 + 2 * half, y),
          i == 2 ? 1 - t : 1,
        ));
      }
      return _Drawing(shape: _box(3, 10.6, 18, 10.4, 3.2), bare: bare);

    // Dots lift under the cursor. Touched, someone is typing.
    case 'messages':
      final shape = Path()
        ..moveTo(8, 3.4)
        ..lineTo(16, 3.4)
        ..arcToPoint(
          const Offset(21.2, 8.6),
          radius: const Radius.circular(5.2),
        )
        ..lineTo(21.2, 12.6)
        ..arcToPoint(const Offset(16, 17.8), radius: const Radius.circular(5.2))
        ..lineTo(12.6, 17.8)
        ..lineTo(8.5, 21.1)
        ..quadraticBezierTo(7.2, 22, 7.2, 20.4)
        ..lineTo(7.2, 17.7)
        ..arcToPoint(
          const Offset(2.8, 12.6),
          radius: const Radius.circular(5.2),
        )
        ..lineTo(2.8, 8.6)
        ..arcToPoint(const Offset(8, 3.4), radius: const Radius.circular(5.2))
        ..close();
      final mark = Path();
      for (var i = 0; i < 3; i++) {
        final dist = (look.x - 4 * (i - 1)) / 3.6;
        final up =
            2.2 * look.near * look.near * math.exp(-(dist * dist)) +
            3 * math.sin(math.pi * arcDockClamp((_part(c) - 0.18 * i) / 0.64));
        mark.addOval(
          Rect.fromCircle(
            center: Offset(8.0 + 4 * i, 10.6 - math.min(3.2, up)),
            radius: 0.85,
          ),
        );
      }
      return _Drawing(shape: shape, mark: mark);

    // Faders follow the cursor vertically; touched, they swap places.
    case 'studio':
      final t = (c - 2 * (c / 2).round()).abs();
      final by = look.near * (look.y / 10).clamp(-1.0, 1.0) * 2.2;
      double at(double rest) => (rest + by).clamp(9.0, 15.0);
      final line = Path()
        ..moveTo(8.6, 7.5)
        ..lineTo(8.6, 16.5)
        ..moveTo(15.4, 7.5)
        ..lineTo(15.4, 16.5);
      final mark = Path()
        ..addOval(
          Rect.fromCircle(
            center: Offset(8.6, at(arcDockMix(13.8, 10.2, t))),
            radius: 1.75,
          ),
        )
        ..addOval(
          Rect.fromCircle(
            center: Offset(15.4, at(arcDockMix(10.2, 13.8, t))),
            radius: 1.75,
          ),
        );
      return _Drawing(shape: _box(3, 3, 18, 18, 5.4), line: line, mark: mark);

    // Line is rubbed out and rewritten while the pen moves along.
    case 'draft':
      final h = _part(c);
      final a = h < 0.4 ? h / 0.4 : 0.0;
      final b = h < 0.4 ? 1.0 : (h - 0.4) / 0.6;
      final shape = Path()
        ..moveTo(14.6, 3.9)
        ..quadraticBezierTo(16.1, 2.4, 17.6, 3.9)
        ..lineTo(20.1, 6.4)
        ..quadraticBezierTo(21.6, 7.9, 20.1, 9.4)
        ..lineTo(9.5, 20)
        ..quadraticBezierTo(9, 20.5, 8.3, 20.6)
        ..lineTo(4.7, 21.2)
        ..quadraticBezierTo(2.6, 21.5, 2.8, 19.3)
        ..lineTo(3.4, 15.7)
        ..quadraticBezierTo(3.5, 15, 4, 14.5)
        ..close();
      final line = Path()
        ..moveTo(12.6, 5.9)
        ..lineTo(18.1, 11.4);
      final x0 = arcDockMix(14.4, 20.6, a);
      final x1 = arcDockMix(14.4, 20.6, b);
      final alpha = arcDockClamp((b - a) * 6);
      return _Drawing(
        shape: shape,
        line: line,
        move: 1.4 * _there(c),
        bare: [
          (
            Path()
              ..moveTo(x0, 20.4)
              ..lineTo(x1, 20.4),
            alpha,
          ),
        ],
      );

    // Shutter closes and opens.
    case 'capture':
      final shape = Path()
        ..moveTo(8.2, 5.7)
        ..lineTo(9, 4.4)
        ..quadraticBezierTo(9.7, 3.3, 11, 3.3)
        ..lineTo(13, 3.3)
        ..quadraticBezierTo(14.3, 3.3, 15, 4.4)
        ..lineTo(15.8, 5.7)
        ..lineTo(17.4, 5.7)
        ..arcToPoint(const Offset(21.4, 9.7), radius: const Radius.circular(4))
        ..lineTo(21.4, 16.3)
        ..arcToPoint(const Offset(17.4, 20.3), radius: const Radius.circular(4))
        ..lineTo(6.6, 20.3)
        ..arcToPoint(const Offset(2.6, 16.3), radius: const Radius.circular(4))
        ..lineTo(2.6, 9.7)
        ..arcToPoint(const Offset(6.6, 5.7), radius: const Radius.circular(4))
        ..close();
      return _Drawing(
        shape: shape,
        line: _disc(12, 12.9, 3.5 - 2.3 * _there(c)),
      );

    // Cradle folds down to the stem and opens again.
    case 'voice':
    default:
      final a = (math.pi / 2) * (1 - 0.86 * _there(c));
      final x = 7 * math.sin(a);
      final y = 11.2 + 7 * math.cos(a);
      final bare = Path()
        ..moveTo(12 - x, y)
        ..arcToPoint(
          Offset(12 + x, y),
          radius: const Radius.circular(7),
          clockwise: false,
        )
        ..moveTo(12, 18.4)
        ..lineTo(12, 21.4);
      return _Drawing(shape: _box(8.2, 2.4, 7.6, 12.4, 3.8), bare: [(bare, 1)]);
  }
}

/// The ink front moves from under the icon (`25`) to clear of its top (`-13`).
double arcDockInkFront(double fill) => arcDockMix(25, -13, fill);

/// Paints one animated built-in icon from its live motion readings.
class ArcDockIconPainter extends CustomPainter {
  /// Creates a painter for icon [id].
  ArcDockIconPainter({
    required this.id,
    required this.color,
    required this.lit,
    required this.inkOn,
    required this.paper,
    required this.readFill,
    required this.readTurns,
    required this.readLook,
    super.repaint,
  });

  /// Built-in icon identifier.
  final String id;

  /// Base stroke/fill colour (`currentColor`).
  final Color color;

  /// Leading colour at the rising ink front (`--arc-lit`).
  final Color lit;

  /// Settled ink colour behind the front (`--arc-ink-on`).
  final Color inkOn;

  /// Interior mark colour over ink (`--arc-paper`).
  final Color paper;

  /// Live ink fill reading (`0..1`).
  final double Function() readFill;

  /// Live touch/spin counter.
  final double Function() readTurns;

  /// Live cursor look offset.
  final ArcDockLook Function() readLook;

  @override
  void paint(Canvas canvas, Size size) {
    final fill = readFill();
    final turns = readTurns();
    final look = readLook();
    final d = _drawIcon(id, turns, look);
    final frontY = arcDockInkFront(fill);
    final scale = size.width / 24.0;

    canvas.save();
    canvas.scale(scale, size.height / 24.0);

    final strokePaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    // 1. Unfilled base layer.
    for (final (path, alpha) in d.bare) {
      if (alpha <= 0.001) continue;
      strokePaint.color = color.withValues(alpha: color.a * alpha);
      canvas.drawPath(path, strokePaint);
    }

    canvas.save();
    if (d.move != 0) canvas.translate(d.move, 0);

    if (d.line != null) {
      canvas.save();
      canvas.clipPath(d.shape);
      strokePaint.color = color;
      canvas.drawPath(d.line!, strokePaint);
      canvas.restore();
    }

    if (d.mark != null) {
      canvas.drawPath(
        d.mark!,
        Paint()
          ..style = PaintingStyle.fill
          ..color = color,
      );
      canvas.drawPath(
        d.mark!,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..color = color,
      );
    }

    // Stroking at width 4 clipped to the shape gives an exact 2px inner stroke.
    canvas.save();
    canvas.clipPath(d.shape);
    canvas.drawPath(
      d.shape,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.miter
        ..color = color,
    );
    canvas.restore();

    canvas.restore();

    // 2. Ink-filled layer masked by a soft front rising from the bottom.
    if (frontY < 23.5) {
      final inkShader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [lit, inkOn],
      ).createShader(Rect.fromLTWH(0, frontY, 24, 15));

      final maskBounds = const Rect.fromLTWH(-2, -2, 28, 28);
      canvas.saveLayer(maskBounds, Paint());

      final inkStroke = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..shader = inkShader;

      for (final (path, alpha) in d.bare) {
        if (alpha <= 0.001) continue;
        // Blend opacity with a layer only when partially transparent.
        if (alpha < 0.999) {
          canvas.saveLayer(
            maskBounds,
            Paint()..color = Color.fromRGBO(255, 255, 255, alpha),
          );
          canvas.drawPath(path, inkStroke);
          canvas.restore();
        } else {
          canvas.drawPath(path, inkStroke);
        }
      }

      canvas.save();
      if (d.move != 0) canvas.translate(d.move, 0);

      canvas.drawPath(
        d.shape,
        Paint()
          ..style = PaintingStyle.fill
          ..shader = inkShader,
      );

      if (d.line != null || d.mark != null) {
        canvas.save();
        canvas.clipPath(d.shape);
        if (d.line != null) {
          canvas.drawPath(
            d.line!,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 2
              ..strokeCap = StrokeCap.round
              ..strokeJoin = StrokeJoin.round
              ..color = paper,
          );
        }
        if (d.mark != null) {
          canvas.drawPath(
            d.mark!,
            Paint()
              ..style = PaintingStyle.fill
              ..color = paper,
          );
          canvas.drawPath(
            d.mark!,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1
              ..strokeCap = StrokeCap.round
              ..strokeJoin = StrokeJoin.round
              ..color = paper,
          );
        }
        canvas.restore();
      }

      canvas.restore();

      // Apply the vertical alpha ramp (`0` at top of rect -> `1` at 16% of 44).
      final maskShader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(0x00FFFFFF), Color(0xFFFFFFFF), Color(0xFFFFFFFF)],
        stops: [0.0, 0.16, 1.0],
      ).createShader(Rect.fromLTWH(-2, frontY, 28, 44));

      canvas.drawRect(
        maskBounds,
        Paint()
          ..blendMode = BlendMode.dstIn
          ..shader = maskShader,
      );

      canvas.restore();
    }

    canvas.restore();
  }

  @override
  bool shouldRepaint(ArcDockIconPainter oldDelegate) =>
      id != oldDelegate.id ||
      color != oldDelegate.color ||
      lit != oldDelegate.lit ||
      inkOn != oldDelegate.inkOn ||
      paper != oldDelegate.paper;
}
