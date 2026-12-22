// Until BeuiBeforeAfterSlider is exported from beui.dart, the demo reaches into src.
// ignore: implementation_imports
import 'package:beui/src/motion/before_after_slider.dart';
import 'package:flutter/material.dart';

/// Gallery route for [BeuiBeforeAfterSlider], mirroring
/// `before-after-slider.preview.tsx`: one photo, with the before side
/// unedited (dim, low contrast, grey) and the after side colour graded.
///
/// The upstream preview loads a photograph. This repo ships no photos, so the
/// same scene is painted, and the "before" grade is the source's own
/// `brightness(90%) contrast(75%) grayscale(100%)` chain, folded into one matrix.
Widget beforeAfterSliderDemo(BuildContext context) => Center(
  child: ConstrainedBox(
    constraints: BoxConstraints(maxWidth: 576),
    child: Padding(
      padding: EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      child: BeuiBeforeAfterSlider(
        before: ColorFiltered(
          colorFilter: ColorFilter.matrix(_beforeGrade),
          child: CustomPaint(painter: _LakeDawn(), size: Size.infinite),
        ),
        after: CustomPaint(painter: _LakeDawn(), size: Size.infinite),
      ),
    ),
  ),
);

// brightness(0.9) then contrast(0.75) then grayscale(1), per channel:
// contrast(0.9 x) = 0.675 x + 0.125, and grayscale weights sum to 1.
const List<double> _beforeGrade = [
  0.675 * 0.2126, 0.675 * 0.7152, 0.675 * 0.0722, 0, 0.125 * 255, //
  0.675 * 0.2126, 0.675 * 0.7152, 0.675 * 0.0722, 0, 0.125 * 255, //
  0.675 * 0.2126, 0.675 * 0.7152, 0.675 * 0.0722, 0, 0.125 * 255, //
  0, 0, 0, 1, 0, //
];

/// A dawn over a lake, with a house on the shore.
class _LakeDawn extends CustomPainter {
  const _LakeDawn();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final horizon = h * 0.56;

    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF4E6E92), Color(0xFF9FB4C4), Color(0xFFF7C7A0)],
          stops: [0, 0.8, 1],
        ).createShader(Rect.fromLTWH(0, 0, w, horizon)),
    );

    // The sun, with a soft halo.
    final sun = Offset(w * 0.7, horizon - h * 0.08);
    canvas.drawCircle(
      sun,
      w * 0.22,
      Paint()
        ..shader = RadialGradient(
          colors: const [Color(0x66FFE7A3), Color(0x00FFE7A3)],
        ).createShader(Rect.fromCircle(center: sun, radius: w * 0.22)),
    );
    canvas.drawCircle(sun, w * 0.05, Paint()..color = const Color(0xFFFFF0C2));

    // Far hills, then a nearer ridge.
    final far = Path()
      ..moveTo(0, horizon)
      ..lineTo(0, horizon - h * 0.10)
      ..quadraticBezierTo(
        w * 0.22,
        horizon - h * 0.22,
        w * 0.45,
        horizon - h * 0.09,
      )
      ..quadraticBezierTo(w * 0.7, horizon - h * 0.02, w, horizon - h * 0.12)
      ..lineTo(w, horizon)
      ..close();
    canvas.drawPath(far, Paint()..color = const Color(0xFF3B5870));
    final near = Path()
      ..moveTo(0, horizon)
      ..lineTo(0, horizon - h * 0.03)
      ..quadraticBezierTo(
        w * 0.3,
        horizon - h * 0.09,
        w * 0.6,
        horizon - h * 0.02,
      )
      ..lineTo(w, horizon - h * 0.05)
      ..lineTo(w, horizon)
      ..close();
    canvas.drawPath(near, Paint()..color = const Color(0xFF2A4A48));

    // The lake, with the sun laid across it.
    canvas.drawRect(
      Rect.fromLTWH(0, horizon, w, h - horizon),
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF6F93B0), Color(0xFF334F6B)],
        ).createShader(Rect.fromLTWH(0, horizon, w, h - horizon)),
    );
    final glint = Paint()..color = const Color(0x55FFF0C2);
    for (var i = 0; i < 6; i++) {
      final y = horizon + h * (0.06 + i * 0.065);
      final half = w * (0.18 - i * 0.02);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: Offset(sun.dx, y),
            width: half * 2,
            height: h * 0.012,
          ),
          Radius.circular(h * 0.006),
        ),
        glint,
      );
    }

    // A house on the shore, with two lit windows.
    final base = horizon + h * 0.02;
    final left = w * 0.16;
    final width = w * 0.24;
    final wall = Rect.fromLTWH(left, base - h * 0.14, width, h * 0.14);
    canvas.drawRect(wall, Paint()..color = const Color(0xFFEFE6D8));
    canvas.drawPath(
      Path()
        ..moveTo(left - w * 0.02, wall.top)
        ..lineTo(left + width / 2, wall.top - h * 0.1)
        ..lineTo(left + width + w * 0.02, wall.top)
        ..close(),
      Paint()..color = const Color(0xFF3A3A3A),
    );
    for (final x in [left + width * 0.2, left + width * 0.6]) {
      canvas.drawRect(
        Rect.fromLTWH(x, wall.top + h * 0.04, width * 0.2, h * 0.04),
        Paint()..color = const Color(0xFFFFD37A),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _LakeDawn oldDelegate) => false;
}
