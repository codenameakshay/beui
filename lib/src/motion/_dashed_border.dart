import 'dart:math' as math;

import 'package:flutter/widgets.dart';

/// Paints a CSS `border-dashed` frame around a rounded rectangle.
///
/// CSS dashed borders have no Flutter analog, so the stroke is walked with
/// `PathMetric`. Package-internal: shared by the upload widgets' dropzones.
class BeuiDashedFramePainter extends CustomPainter {
  /// Creates a dashed frame of [radius] in [color], over an optional [fill].
  const BeuiDashedFramePainter({
    required this.color,
    required this.radius,
    this.fill,
    this.strokeWidth = 1,
  });

  /// Dash colour.
  final Color color;

  /// Corner radius of the frame, in logical pixels.
  final double radius;

  /// Optional fill painted under the dashes, inside the frame.
  final Color? fill;

  /// Stroke width. A 1px CSS dashed border is 1.
  final double strokeWidth;

  /// Dash and gap length for a 1px border, in logical pixels.
  static const double dash = 3;

  /// Gap between dashes for a 1px border, in logical pixels.
  static const double gap = 3;

  @override
  void paint(Canvas canvas, Size size) {
    final rrect = RRect.fromRectAndRadius(
      Offset.zero & size,
      Radius.circular(radius),
    );
    final fillColor = fill;
    if (fillColor != null) {
      canvas.drawRRect(rrect, Paint()..color = fillColor);
    }

    final inset = strokeWidth / 2;
    final path = Path()..addRRect(rrect.deflate(inset));
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth;
    for (final metric in path.computeMetrics()) {
      var distance = 0.0;
      while (distance < metric.length) {
        final end = math.min(distance + dash, metric.length);
        canvas.drawPath(metric.extractPath(distance, end), stroke);
        distance = end + gap;
      }
    }
  }

  @override
  bool shouldRepaint(BeuiDashedFramePainter old) =>
      old.color != color ||
      old.radius != radius ||
      old.fill != fill ||
      old.strokeWidth != strokeWidth;
}
