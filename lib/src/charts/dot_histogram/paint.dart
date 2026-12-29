/// Batched canvas renderer for [BeuiDotHistogram].
///
/// Reuses typed point buffers across frames and buckets dots by opacity shade
/// and quantized radius so ~7,000 dots render in a handful of drawRawPoints
/// calls with zero async texture setup.
library;

import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../_xy.dart' show beuiXYLabelStride;
import 'simulation.dart';

const List<int> _niceYearSteps = [1, 2, 5, 10, 20, 50, 100];
const int _shades = 12;
const int _glowShades = 6;

bool _isLightInk(Color color) => (color.r + color.g + color.b) / 3 > 128 / 255;

/// Reusable per-frame typed buffers keyed by `(shade, radiusBucket)`.
class _PointBucket {
  _PointBucket(this.capacity) : coords = Float32List(capacity * 2);

  int capacity;
  Float32List coords;
  int length = 0;
  double radiusSum = 0;

  void add(double x, double y, double r) {
    if (length >= capacity) {
      capacity = capacity * 2;
      final next = Float32List(capacity * 2);
      next.setRange(0, length * 2, coords);
      coords = next;
    }
    final offset = length * 2;
    coords[offset] = x;
    coords[offset + 1] = y;
    length += 1;
    radiusSum += r;
  }

  void clear() {
    length = 0;
    radiusSum = 0;
  }
}

/// Holds reusable typed point buckets and cached year labels across repaints.
class DotPaintCache {
  final Map<int, _PointBucket> _plainBuckets = {};
  final Map<int, _PointBucket> _pickedBuckets = {};
  final Map<int, _PointBucket> _glowBuckets = {};
  final Paint _dotPaint = Paint()..style = PaintingStyle.stroke;
  final Paint _glowPaint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.square
    ..blendMode = BlendMode.plus;
  final Paint _fillPaint = Paint()..style = PaintingStyle.fill;
  final Paint _strokePaint = Paint()..style = PaintingStyle.stroke;
  final Path _cornerPath = Path();
  final Path _gripPath = Path();

  int? _cachedInkArgb;
  String? _cachedFontFamily;
  List<String>? _cachedFallback;
  final Map<int, TextPainter> _yearPainters = {};

  static int _key(int shade, double r) {
    // Quantize radius to 0.25px so resting piles collapse to one call per shade
    // while mid-flight dots still scale smoothly between pile and timeline.
    final q = r < 1.1 ? (r * 4).round() : 1000 + (r * 4).round();
    return (shade << 16) | (q & 0xffff);
  }

  void _add(
    Map<int, _PointBucket> map,
    int shade,
    double x,
    double y,
    double r,
  ) {
    if (shade <= 0) return;
    final key = _key(shade, r);
    var bucket = map[key];
    if (bucket == null) {
      bucket = _PointBucket(64);
      map[key] = bucket;
    }
    bucket.add(x, y, r);
  }

  void _flush(
    Canvas canvas,
    Map<int, _PointBucket> map,
    Color baseColor,
    int maxShades,
    Paint paint, {
    bool forceSquare = false,
    double alphaScale = 1.0,
    double diameterScale = 2.0,
  }) {
    if (map.isEmpty) return;
    for (final entry in map.entries) {
      final bucket = entry.value;
      if (bucket.length == 0) continue;
      final shade = entry.key >> 16;
      final avgR = bucket.radiusSum / bucket.length;
      final alpha = (shade / maxShades * alphaScale).clamp(0.0, 1.0);
      paint
        ..color = baseColor.withValues(alpha: alpha)
        ..strokeWidth = avgR * diameterScale
        ..strokeCap = forceSquare || avgR < 1.1
            ? StrokeCap.square
            : StrokeCap.round;
      final view = Float32List.sublistView(bucket.coords, 0, bucket.length * 2);
      canvas.drawRawPoints(ui.PointMode.points, view, paint);
      bucket.clear();
    }
  }

  TextPainter _yearPainter(
    int year,
    Color ink,
    String fontFamily,
    List<String> fontFamilyFallback,
  ) {
    if (_cachedInkArgb != ink.toARGB32() ||
        _cachedFontFamily != fontFamily ||
        _cachedFallback != fontFamilyFallback) {
      dispose();
      _cachedInkArgb = ink.toARGB32();
      _cachedFontFamily = fontFamily;
      _cachedFallback = fontFamilyFallback;
    }
    return _yearPainters.putIfAbsent(
      year,
      () => TextPainter(
        text: TextSpan(
          text: '$year',
          style: TextStyle(
            fontSize: 11,
            fontFamily: fontFamily,
            fontFamilyFallback: fontFamilyFallback,
            color: ink,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout(),
    );
  }

  /// Frees the cached labels.
  void dispose() {
    for (final painter in _yearPainters.values) {
      painter.dispose();
    }
    _yearPainters.clear();
  }

  /// Renders dots, optional dark-theme stream glow, timeline axis, and brush box.
  void paint(
    Canvas canvas,
    Size size, {
    required DotSimulation sim,
    required Color ink,
    required Color selectedColor,
    required int yearFrom,
    required int yearTo,
    required double timelineBase,
    required String monoFamily,
    required List<String> monoFallback,
  }) {
    final width = size.width;
    final height = size.height;
    if (width <= 0 || height <= 0 || !sim.started) return;

    canvas.save();
    // Falling and streaming dots drift past the edges, where the source's
    // canvas ends.
    canvas.clipRect(Offset.zero & size);
    final lightInk = _isLightInk(ink);
    final baseAlpha = 0.5 - 0.32 * sim.dim;
    for (var i = 0; i < sim.count; i++) {
      final y = sim.y[i];
      if (y < -4) continue;
      final x = sim.x[i];
      final r = sim.r[i];
      final heat = sim.heat[i];
      final plainAlpha =
          (baseAlpha + (0.92 - baseAlpha) * sim.lit[i]) * (1 - heat);
      final plainShade = (plainAlpha * _shades).round();
      if (plainShade > 0) _add(_plainBuckets, plainShade, x, y, r);

      // Two tones keep loose dots lively; they even out once the timeline lands.
      final loose = sim.away && sim.stream[i] == 1 ? sim.travel[i] : 1.0;
      final toneScale = sim.tone[i] < 1.0 ? 1.0 - 0.42 * loose : 1.0;
      final pickedShade = (heat * toneScale * _shades).round();
      if (pickedShade > 0) _add(_pickedBuckets, pickedShade, x, y, r);

      if (lightInk) {
        final glow = sim.travel[i] * heat;
        if (glow >= 0.05) {
          final glowShade = (glow * _glowShades).round();
          if (glowShade > 0) _add(_glowBuckets, glowShade, x, y, r);
        }
      }
    }

    _flush(canvas, _plainBuckets, ink, _shades, _dotPaint);
    _flush(canvas, _pickedBuckets, selectedColor, _shades, _dotPaint);
    if (lightInk) {
      // Upstream draws 3r × 3r squares with globalCompositeOperation = 'lighter'.
      _flush(
        canvas,
        _glowBuckets,
        selectedColor,
        _glowShades,
        _glowPaint,
        forceSquare: true,
        alphaScale: 0.4,
        diameterScale: 3.0,
      );
    }

    if (sim.axis > 0.01) {
      final count = math.max(1, yearTo - yearFrom + 1);
      final stride = beuiXYLabelStride(count, width, minGap: 44);
      final every = _niceYearSteps.firstWhere(
        (s) => s >= stride,
        orElse: () => stride,
      );
      _fillPaint.color = ink.withValues(
        alpha: (sim.axis * 0.12).clamp(0.0, 1.0),
      );
      canvas.drawRect(Rect.fromLTWH(0, timelineBase + 1, width, 1), _fillPaint);

      final labelAlpha = (sim.axis * 0.6).clamp(0.0, 1.0);
      final needsLayer = labelAlpha < 0.999;
      if (needsLayer) {
        canvas.saveLayer(
          Rect.fromLTWH(0, timelineBase + 2, width, 20),
          Paint()..color = Color.fromRGBO(0, 0, 0, labelAlpha),
        );
      }
      for (var year = yearFrom; year <= yearTo; year++) {
        if (year % every != 0 && count > every) continue;
        final tp = _yearPainter(year, ink, monoFamily, monoFallback);
        final half = tp.width / 2;
        final cx = ((year - yearFrom + 0.5) * width) / count;
        final x = math.min(width - half, math.max(half, cx)) - half;
        tp.paint(canvas, Offset(x, timelineBase + 6));
      }
      if (needsLayer) canvas.restore();
    }

    final box = sim.box;
    if (box.alpha > 0.01) {
      final left = math.max(0.75, box.left);
      final right = math.min(width - 0.75, box.right);
      final top = math.max(0.75, box.top);
      final bottom = height - 0.75;
      if (right > left && bottom > top) {
        _fillPaint.color = ink.withValues(
          alpha: (box.alpha * 0.04).clamp(0.0, 1.0),
        );
        canvas.drawRect(Rect.fromLTRB(left, top, right, bottom), _fillPaint);

        final arm = math.min(
          8.0,
          math.min((right - left) / 2, (bottom - top) / 2),
        );
        _cornerPath.reset();
        for (final (x, sx) in [(left, 1.0), (right, -1.0)]) {
          for (final (y, sy) in [(top, 1.0), (bottom, -1.0)]) {
            _cornerPath
              ..moveTo(x + arm * sx, y)
              ..lineTo(x, y)
              ..lineTo(x, y + arm * sy);
          }
        }
        _strokePaint
          ..color = ink.withValues(alpha: (box.alpha * 0.75).clamp(0.0, 1.0))
          ..strokeWidth = 1.5
          ..strokeCap = StrokeCap.butt;
        canvas.drawPath(_cornerPath, _strokePaint);

        final grip = math.min(18.0, bottom - top - arm * 2 - 6);
        if (grip >= 6 && right - left > 10) {
          final middle = (top + bottom) / 2;
          _gripPath
            ..reset()
            ..moveTo(math.max(1.5, left), middle - grip / 2)
            ..lineTo(math.max(1.5, left), middle + grip / 2)
            ..moveTo(math.min(width - 1.5, right), middle - grip / 2)
            ..lineTo(math.min(width - 1.5, right), middle + grip / 2);
          _strokePaint
            ..strokeWidth = 3
            ..strokeCap = StrokeCap.round;
          canvas.drawPath(_gripPath, _strokePaint);
        }
      }
    }
    canvas.restore();
  }
}

/// [CustomPainter] wired directly to a repaint [Listenable] so frames never
/// trigger widget rebuilds.
class DotHistogramPainter extends CustomPainter {
  /// Creates a painter backed by [cache] and [sim].
  DotHistogramPainter({
    required super.repaint,
    required this.cache,
    required this.sim,
    required this.ink,
    required this.selectedColor,
    required this.yearFrom,
    required this.yearTo,
    required this.timelineBase,
    required this.monoFamily,
    required this.monoFallback,
  });

  /// Shared typed-list and label cache.
  final DotPaintCache cache;

  /// Active simulation state.
  final DotSimulation? sim;

  /// Neutral dot and box ink color.
  final Color ink;

  /// Selected dot color.
  final Color selectedColor;

  /// Earliest year on the timeline axis.
  final int yearFrom;

  /// Latest year on the timeline axis.
  final int yearTo;

  /// Baseline Y coordinate of the timeline axis.
  final double timelineBase;

  /// Monospace font family for year ticks.
  final String monoFamily;

  /// Monospace font fallbacks.
  final List<String> monoFallback;

  @override
  void paint(Canvas canvas, Size size) {
    final current = sim;
    if (current == null) return;
    cache.paint(
      canvas,
      size,
      sim: current,
      ink: ink,
      selectedColor: selectedColor,
      yearFrom: yearFrom,
      yearTo: yearTo,
      timelineBase: timelineBase,
      monoFamily: monoFamily,
      monoFallback: monoFallback,
    );
  }

  @override
  bool shouldRepaint(covariant DotHistogramPainter oldDelegate) =>
      oldDelegate.sim != sim ||
      oldDelegate.ink != ink ||
      oldDelegate.selectedColor != selectedColor ||
      oldDelegate.yearFrom != yearFrom ||
      oldDelegate.yearTo != yearTo ||
      oldDelegate.timelineBase != timelineBase ||
      oldDelegate.monoFamily != monoFamily;
}
