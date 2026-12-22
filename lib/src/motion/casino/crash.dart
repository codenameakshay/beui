// BeuiCrash: a paper plane flies the multiplier up a curve until it crashes at
// a random point. Cash out before it does. After a cash out the flight keeps
// going, so the player sees what they left on the table. Ported from
// components/motion/crash.tsx.

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../locale/beui_locale.dart';
import '../../theme/beui_colors.dart';
import '_crash_parts.dart';
import '_game_parts.dart';
import 'crash_controller.dart';

// Graph geometry in viewBox units, matching the 10:7 stage.
const double _w = crashStageWidth;
const double _h = 280;
const double _padLeft = 18;
const double _padRight = 40;
const double _padTop = 20;
const double _padBottom = 24;
// The axes start at 8s and 2.2×, then grow so the head stays near 82% across
// and 72% up, continuous with no rescale jumps.
const double _xMin = 8;
const double _yMin = 2.2;
const double _headX = 0.82;
const double _headY = 0.72;

/// A crash game: a paper plane flies the multiplier up a curve until it crashes
/// at a random point. Cash out before it does.
class BeuiCrash extends StatefulWidget {
  /// Creates a plane crash game.
  const BeuiCrash({
    this.autoCashOut,
    this.controlled,
    this.defaultAutoCashOut,
    this.onAutoCashOutChange,
    this.getCrashPoint,
    this.live = false,
    this.crashAt,
    this.onStart,
    this.onCashOut,
    this.onCrash,
    this.sound,
    this.defaultSound = false,
    this.onSoundChange,
    this.semanticLabel,
    this.labels,
    this.random,
    this.houseEdge = 0,
    super.key,
  });

  /// The Auto cash-out target, or null for off. Used when [controlled].
  final double? autoCashOut;

  /// Whether [autoCashOut] controls the target. Defaults to true when
  /// [autoCashOut] is not null. Pass true to make null mean "no target" rather
  /// than "uncontrolled".
  final bool? controlled;

  /// The initial auto target when uncontrolled. Null is off.
  final double? defaultAutoCashOut;

  /// Called when the Auto menu changes between rounds.
  final ValueChanged<double?>? onAutoCashOutChange;

  /// Decides each round's crash point; may return a future. Null uses the
  /// built-in fair crash point, drawn from [random].
  final FutureOr<double> Function()? getCrashPoint;

  /// Whether rounds are server-decided: their crash point arrives through
  /// [crashAt] while flying.
  final bool live;

  /// The live reveal for the round [onStart] reported, or null.
  final BeuiCrashReveal? crashAt;

  /// Called when a round starts, with the round's number.
  final ValueChanged<int>? onStart;

  /// Called when a cash out stands.
  final ValueChanged<double>? onCashOut;

  /// Called when the round crashes, with the crash point and the cash-out
  /// multiplier or null.
  final void Function(double crashPoint, double? cashedOut)? onCrash;

  /// Whether sounds play (controlled). Null uses the internal state.
  final bool? sound;

  /// The initial sound state when uncontrolled.
  final bool defaultSound;

  /// Called when the sound button is pressed.
  final ValueChanged<bool>? onSoundChange;

  /// The game's accessible name. Default "Crash".
  final String? semanticLabel;

  /// Per-instance strings.
  final BeuiMessages? labels;

  /// Random source for the fair crash point; pass a seeded one in tests.
  final math.Random? random;

  /// House edge of the fair crash point, 0 to 1.
  final double houseEdge;

  @override
  State<BeuiCrash> createState() => _BeuiCrashState();
}

class _BeuiCrashState extends State<BeuiCrash> {
  late bool _internalSound;
  late double? _internalAuto;

  @override
  void initState() {
    super.initState();
    _internalSound = widget.defaultSound;
    _internalAuto = widget.defaultAutoCashOut;
  }

  /// Whether the Auto target is controlled by the parent.
  bool get _controlled => widget.controlled ?? widget.autoCashOut != null;

  @override
  Widget build(BuildContext context) {
    final label =
        widget.semanticLabel ??
        BeuiTranslator.of(context, 'Crash', crashMessages, widget.labels)(
          'region',
        );
    return BeuiCrashShell(
      config: BeuiCrashShellConfig(
        paint: (look, repaint) => _PlanePainter(look: look, repaint: repaint),
        miniature: (miniature) => _MiniFlight(miniature: miniature),
      ),
      sound: widget.sound ?? _internalSound,
      onSoundChanged: (value) {
        if (widget.sound == null) setState(() => _internalSound = value);
        widget.onSoundChange?.call(value);
      },
      semanticLabel: label,
      labels: widget.labels,
      live: widget.live,
      autoCashOut: _controlled ? widget.autoCashOut : _internalAuto,
      onAutoChanged: (value) {
        if (!_controlled) setState(() => _internalAuto = value);
        widget.onAutoCashOutChange?.call(value);
      },
      onStart: widget.onStart,
      onCashOut: widget.onCashOut,
      onCrash: widget.onCrash,
      getCrashPoint: widget.getCrashPoint,
      reveal: widget.crashAt,
      random: widget.random,
      houseEdge: widget.houseEdge,
    );
  }
}

/// The flight: a curve from 1× at 0s to the current multiplier, on axes that
/// grow with it.
class _PlanePainter extends CustomPainter {
  _PlanePainter({required this.look, required Listenable repaint})
    : super(repaint: repaint);

  final BeuiCrashStageLook look;

  BeuiCrashController get _c => look.controller;

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.width / _w;
    canvas
      ..save()
      ..scale(scale);
    final t = _c.t;
    final cashed = _c.cashed;
    final crashed = _c.isCrashed;
    final crashAt = _c.multiplier;
    final m = beuiCrashGrowthAt(t);
    final xMax = math.max(_xMin, t / _headX);
    final yMax = math.max(_yMin, 1 + (m - 1) / _headY);
    final plotW = _w - _padLeft - _padRight;
    final plotH = _h - _padTop - _padBottom;
    double x(double seconds) => _padLeft + (seconds / xMax) * plotW;
    double y(double value) =>
        _h - _padBottom - ((value - 1) / (yMax - 1)) * plotH;
    final base = y(1);
    final colors = look.colors;
    final lost = crashed && cashed == null;
    final flying = t > 0 && !crashed;
    final skipping = _c.skipping;
    final reduce = look.reduce;
    final muted = colors.mutedForeground;

    Path path(double from, double to) {
      final p = Path();
      for (var i = 0; i <= 48; i++) {
        final s = from + ((to - from) * i) / 48;
        final px = x(s);
        final py = y(beuiCrashGrowthAt(s));
        if (i == 0) {
          p.moveTo(px, py);
        } else {
          p.lineTo(px, py);
        }
      }
      return p;
    }

    final cashT = cashed == null ? null : beuiCrashTimeAt(cashed);
    final flown = cashT == null ? t : math.min(t, cashT);
    final line = path(0, flown);

    // Speed field: far dots and near streaks stream past, faster as the plane
    // climbs. Hidden under a skip and once the round is over.
    final fieldAlpha = flying && !skipping ? 1.0 : 0.0;
    if (fieldAlpha > 0 && !reduce) {
      final travel =
          30 * t +
          9 * math.pow(math.min(t, 20), 2).toDouble() +
          360 * math.max(0, t - 20);
      final far = travel * 0.35;
      final streak = 4 + math.min(14, (30 + 18 * math.min(t, 20)) * 0.035);
      final dot = Paint()..color = colors.foreground.withValues(alpha: 0.15);
      for (final p in _far) {
        canvas.drawCircle(Offset(_wrap(p.dx - far, _w), p.dy), 1, dot);
      }
      final lineP = Paint()
        ..color = colors.foreground.withValues(alpha: 0.10)
        ..strokeWidth = 1.5
        ..strokeCap = StrokeCap.round;
      for (final p in _near) {
        final from = _wrap(p.dx - travel, _w);
        canvas.drawLine(Offset(from, p.dy), Offset(from + streak, p.dy), lineP);
      }
    }

    // Axes and labels.
    final labelSize = 10 / scale;
    final muteStroke = Paint()..strokeWidth = 1;
    final yStep = beuiCrashNiceAtLeast((yMax - 1) / 4);
    final yTicks = <double>[1];
    for (var k = (1 / yStep + 1e-9).ceil(); k * yStep <= yMax + 1e-9; k++) {
      if (k * yStep - 1 >= yStep * 0.5) {
        yTicks.add(double.parse((k * yStep).toStringAsFixed(6)));
      }
    }
    for (final value in yTicks) {
      muteStroke.color = value == 1
          ? colors.border
          : colors.foreground.withValues(alpha: 0.07);
      canvas.drawLine(
        Offset(_padLeft, y(value)),
        Offset(_w - _padRight, y(value)),
        muteStroke,
      );
      _label(
        canvas,
        beuiCasinoFormatShort(value),
        Offset(_w - 2, y(value)),
        labelSize,
        muted,
        TextAlign.right,
      );
    }
    final xStep = beuiCrashNiceAtLeast(xMax / 4);
    final xCount = (xMax / xStep + 1e-9).floor();
    for (var i = 1; i <= xCount; i++) {
      final value = i * xStep;
      _label(
        canvas,
        look.text('seconds', {
          'seconds': '${double.parse(value.toStringAsFixed(1))}',
        }),
        Offset(x(value), _h - 8),
        labelSize,
        muted,
        TextAlign.center,
      );
    }

    // The auto target, ahead of the plane.
    final target = _c.isFlying && _c.roundAuto != null
        ? _c.roundAuto
        : (cashed == null && !crashed ? _c.autoCashOut : null);
    if (target != null && cashed == null && !crashed) {
      final above = target > yMax;
      final ty = y(math.min(target, yMax));
      if (!above) {
        final dash = Paint()
          ..color = colors.primary.withValues(alpha: 0.75)
          ..strokeWidth = 1.5;
        _dashed(
          canvas,
          Offset(_padLeft, ty),
          Offset(_w - _padRight, ty),
          dash,
          5,
          4,
        );
      }
      _label(
        canvas,
        look.text('autoMark', {'multiplier': beuiCasinoFormatShort(target)}) +
            (above ? ' ↑' : ''),
        Offset(_w - _padRight - 4, above ? _padTop + 4 : ty - 6),
        labelSize,
        colors.primary,
        TextAlign.right,
        bold: true,
      );
    }

    // The area under the curve and the curve itself.
    final lineColor = lost ? const Color(0xFFF43F5E) : colors.primary;
    final area = Path()
      ..addPath(line, Offset.zero)
      ..lineTo(x(flown), base)
      ..lineTo(x(0), base)
      ..close();
    canvas.drawPath(
      area,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            lineColor.withValues(alpha: 0.22),
            lineColor.withValues(alpha: 0),
          ],
        ).createShader(Rect.fromLTWH(0, _padTop, _w, _h)),
    );
    canvas.drawPath(
      line,
      Paint()
        ..color = lineColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );

    // After a cash out, the trail shows what was left on the table.
    if (cashT != null && t > cashT && !crashed) {
      final trail = Paint()
        ..color = muted.withValues(alpha: 0.5)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round;
      _dashedPath(canvas, path(cashT, t), trail);
    }

    // The marker where the player cashed out, and the parachute.
    if (cashT != null && cashed != null) {
      final mx = x(cashT);
      final my = y(cashed);
      if (!reduce && look.clock.sinceCashOut != null) {
        _parachute(canvas, Offset(mx, my), look.clock.sinceCashOut!);
      }
      canvas.drawCircle(Offset(mx, my), 4.5, Paint()..color = colors.card);
      canvas.drawCircle(
        Offset(mx, my),
        4.5,
        Paint()
          ..color = colors.primary
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5,
      );
    }

    // The head: the plane, its crash burst and the end mark.
    final headX = x(t);
    final headY = y(m);
    final headColor = lost
        ? const Color(0xFFF43F5E)
        : cashed != null
        ? muted
        : colors.primary;
    final slope = math.atan2(
      -(plotH / (yMax - 1)) * crashGrowth * m,
      plotW / xMax,
    );
    final since = look.clock.sinceCrash;
    final bob = flying && !reduce ? math.sin(t * 6) * 3 : 0.0;
    final takeOff = reduce ? (t > 0 ? 1.0 : 0.0) : math.min(1.0, t / 0.6);
    final bank = math.max(-70, slope * 180 / math.pi) * takeOff + bob;
    canvas
      ..save()
      ..translate(headX, headY);
    if (crashed && !reduce && since != null) {
      _burst(canvas, headColor, since);
    }
    final planeAlpha = crashed && !reduce && since != null
        ? _fallOpacity(since)
        : (crashed && reduce ? 0.0 : 1.0);
    if (planeAlpha > 0) {
      canvas
        ..save()
        ..translate(
          crashed && !reduce && since != null ? 16 * _fallEase(since) : 0,
          crashed && !reduce && since != null ? 70 * _fallEase(since) : 0,
        );
      if (crashed && !reduce && since != null) {
        final fall = _fallEase(since);
        canvas
          ..rotate(150 * fall * math.pi / 180)
          ..scale(1 - 0.25 * fall);
      }
      canvas
        ..rotate(bank * math.pi / 180)
        ..translate(0, -3);
      final paint = Paint()..color = headColor.withValues(alpha: planeAlpha);
      _plane(canvas, paint, colors.card);
      canvas.restore();
    }
    canvas.restore();

    if (crashed) {
      final endAt = since == null
          ? 1.0
          : ((since - 0.35) / 0.3).clamp(0.0, 1.0);
      final endX = x(crashT);
      final endY = y(crashAt);
      if (endAt > 0) {
        final c = Paint()..color = headColor.withValues(alpha: 0.15 * endAt);
        canvas.drawCircle(Offset(endX, endY), 7 * (0.25 + 0.75 * endAt), c);
        final cross = Paint()
          ..color = headColor.withValues(alpha: endAt)
          ..strokeWidth = 2
          ..strokeCap = StrokeCap.round;
        canvas
          ..drawLine(
            Offset(endX - 3, endY - 3),
            Offset(endX + 3, endY + 3),
            cross,
          )
          ..drawLine(
            Offset(endX + 3, endY - 3),
            Offset(endX - 3, endY + 3),
            cross,
          );
      }
    }
    canvas.restore();
  }

  double get crashT => beuiCrashTimeAt(_c.multiplier);

  void _label(
    Canvas canvas,
    String text,
    Offset at,
    double size,
    Color color,
    TextAlign align, {
    bool bold = false,
  }) {
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          fontFamily: look.fontFamily,
          fontSize: size,
          color: color,
          fontWeight: bold ? FontWeight.w500 : FontWeight.w400,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
      textAlign: align,
      textDirection: TextDirection.ltr,
    )..layout();
    final dx = switch (align) {
      TextAlign.right => -painter.width,
      TextAlign.center => -painter.width / 2,
      _ => 0.0,
    };
    painter.paint(canvas, Offset(at.dx + dx, at.dy - painter.height / 2));
  }

  /// A dashed stroke along a path: 4 on, 5 off, as the source's dasharray.
  void _dashedPath(Canvas canvas, Path path, Paint paint) {
    for (final metric in path.computeMetrics()) {
      var distance = 0.0;
      while (distance < metric.length) {
        canvas.drawPath(
          metric.extractPath(distance, math.min(distance + 4, metric.length)),
          paint,
        );
        distance += 9;
      }
    }
  }

  /// A dashed straight line, [dash] on and [gap] off.
  void _dashed(
    Canvas canvas,
    Offset from,
    Offset to,
    Paint paint,
    double dash,
    double gap,
  ) {
    final length = (to - from).distance;
    final direction = length == 0 ? Offset.zero : (to - from) / length;
    var travelled = 0.0;
    while (travelled < length) {
      final start = from + direction * travelled;
      final end = from + direction * math.min(travelled + dash, length);
      canvas.drawLine(start, end, paint);
      travelled += dash + gap;
    }
  }

  void _burst(Canvas canvas, Color color, double since) {
    final p = (since / 0.45).clamp(0.0, 1.0);
    final ease = _easeOut(p);
    final ring = Paint()
      ..color = color.withValues(alpha: 0.7 * (1 - ease))
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    canvas.drawCircle(Offset.zero, (5 + (28 - 5) * ease), ring);
    final shred = Paint()..color = color.withValues(alpha: 1 - ease);
    for (final s in _shreds) {
      canvas
        ..save()
        ..translate(s.dx * ease, s.dy * ease)
        ..rotate(s.spin * ease * math.pi / 180);
      final shape = Path()
        ..moveTo(0, -2.5)
        ..lineTo(3, 2)
        ..lineTo(-3, 2)
        ..close();
      canvas
        ..drawPath(shape, shred)
        ..restore();
    }
  }

  void _parachute(Canvas canvas, Offset at, double since) {
    // Opens at the cash point and drifts down, swaying, before it fades.
    final p = (since / 2.2).clamp(0.0, 1.0);
    if (p >= 1) return;
    final fade = p < 0.08
        ? p / 0.08
        : p < 0.7
        ? 1.0
        : (1 - p) / 0.3;
    final drop = 2 + 38 * _easeOut(p);
    final sway = (-12 + 21 * math.sin(p * math.pi * 2)) * (1 - p);
    final paint = Paint()..color = _primaryTint(look, fade.clamp(0.0, 1.0));
    canvas
      ..save()
      ..translate(at.dx, at.dy + drop)
      ..rotate(sway * math.pi / 180);
    final canopy = Path()
      ..moveTo(-9, 0)
      ..quadraticBezierTo(-9, -11, 0, -11)
      ..quadraticBezierTo(9, -11, 9, 0)
      ..quadraticBezierTo(6, -3, 3, 0)
      ..quadraticBezierTo(0, -3, -3, 0)
      ..quadraticBezierTo(-6, -3, -9, 0)
      ..close();
    canvas
      ..drawPath(canopy, paint)
      ..drawCircle(const Offset(0, 11.5), 2, paint)
      ..restore();
  }

  void _plane(Canvas canvas, Paint body, Color card) {
    final dark = Path()
      ..moveTo(13, 0)
      ..lineTo(-4, -1)
      ..lineTo(-8, 6)
      ..close();
    final light = Path()
      ..moveTo(13, 0)
      ..lineTo(-11, -9)
      ..lineTo(-4, -1)
      ..close();
    canvas
      ..drawPath(
        dark,
        Paint()..color = body.color.withValues(alpha: body.color.a * 0.55),
      )
      ..drawPath(light, body)
      ..drawLine(
        const Offset(13, 0),
        const Offset(-4, -1),
        Paint()
          ..color = card.withValues(alpha: 0.4)
          ..strokeWidth = 0.75,
      );
  }

  @override
  bool shouldRepaint(covariant _PlanePainter oldDelegate) => false;
}

/// The fall after a crash: tumble and drop out of the sky, accelerating.
double _fallEase(double since) => _easeIn((since / 0.6).clamp(0.0, 1.0));

double _fallOpacity(double since) {
  final p = (since / 0.6).clamp(0.0, 1.0);
  return p < 0.6 ? 1 : 1 - (p - 0.6) / 0.4;
}

double _easeIn(double t) => t * t;
double _easeOut(double t) => 1 - (1 - t) * (1 - t) * (1 - t);

double _wrap(double value, double span) => ((value % span) + span) % span;

Color _primaryTint(BeuiCrashStageLook look, double alpha) =>
    look.colors.primary.withValues(alpha: alpha);

/// A tick step of 1, 2 or 5 times a power of ten, at least [min]. Float noise
/// is dropped, so steps add up cleanly.
double beuiCrashNiceAtLeast(double min) {
  final power = math.pow(10, (math.log(min) / math.ln10).floor()).toDouble();
  for (final unit in const [1, 2, 5, 10]) {
    if (unit * power >= min) {
      return double.parse((unit * power).toStringAsPrecision(12));
    }
  }
  return double.parse((10 * power).toStringAsPrecision(12));
}

/// Points scattered over the plot by fixed strides.
const double _plotH = _h - _padTop - _padBottom;
final List<Offset> _far = [
  for (var i = 0; i < 22; i++)
    Offset((i * 97.3) % _w, _padTop + ((i * 53.7) % _plotH)),
];
final List<Offset> _near = [
  for (var i = 0; i < 9; i++)
    Offset((i * 151.9) % _w, _padTop + 8 + ((i * 71.3) % (_plotH - 16))),
];

// Paper shreds thrown out by the crash: fixed, so every crash is the same shape.
final List<({double dx, double dy, double spin})> _shreds = [
  for (var i = 0; i < 7; i++)
    (
      dx:
          math.cos(((-160 + i * 50 + (i % 2) * 14) * math.pi) / 180) *
          (20 + (i % 3) * 8),
      dy:
          math.sin(((-160 + i * 50 + (i % 2) * 14) * math.pi) / 180) *
              (20 + (i % 3) * 8) +
          12,
      spin: (i.isOdd ? 1 : -1) * (140 + i * 30).toDouble(),
    ),
];

/// The round's flight in miniature: the curve replays to your cash out, runs on
/// dashed to the crash and ends in a cross. A missed target is a dashed line.
class _MiniFlight extends StatelessWidget {
  const _MiniFlight({required this.miniature});

  final BeuiCrashMiniature miniature;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: const Size(88, 48),
      painter: _MiniPainter(miniature, BeuiColors.resolve(context)),
    );
  }
}

class _MiniPainter extends CustomPainter {
  _MiniPainter(this.miniature, this.colors);

  final BeuiCrashMiniature miniature;
  final BeuiColors colors;

  @override
  void paint(Canvas canvas, Size size) {
    final top = math.max(
      miniature.crash,
      math.max(miniature.target ?? 1, 1.01),
    );
    final end = beuiCrashTimeAt(top);
    double x(double s) => 4 + (s / end) * (size.width - 8);
    double y(double v) =>
        size.height - 4 - ((v - 1) / (top - 1)) * (size.height - 8);
    Path path(double from, double to) {
      final p = Path();
      for (var i = 0; i <= 24; i++) {
        final s = from + ((to - from) * i) / 24;
        if (i == 0) {
          p.moveTo(x(s), y(beuiCrashGrowthAt(s)));
        } else {
          p.lineTo(x(s), y(beuiCrashGrowthAt(s)));
        }
      }
      return p;
    }

    final crashT = beuiCrashTimeAt(miniature.crash);
    final cashT = miniature.cashed == null
        ? null
        : beuiCrashTimeAt(miniature.cashed!);
    canvas.drawLine(
      Offset(4, size.height - 4),
      Offset(size.width - 4, size.height - 4),
      Paint()..color = colors.border,
    );
    if (miniature.target != null) {
      final ty = y(miniature.target!);
      final p = Paint()
        ..color = colors.mutedForeground.withValues(alpha: 0.6)
        ..strokeWidth = 1;
      for (var dx = 4.0; dx < size.width - 4; dx += 5) {
        canvas.drawLine(
          Offset(dx, ty),
          Offset(math.min(dx + 2, size.width - 4), ty),
          p,
        );
      }
    }
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    if (cashT == null) {
      canvas.drawPath(
        path(0, crashT),
        stroke
          ..color = const Color(0xFFF43F5E)
          ..strokeWidth = 2,
      );
    } else {
      canvas.drawPath(
        path(0, cashT),
        stroke
          ..color = colors.primary
          ..strokeWidth = 2,
      );
      canvas.drawPath(
        path(cashT, crashT),
        stroke
          ..color = colors.mutedForeground.withValues(alpha: 0.6)
          ..strokeWidth = 1.5,
      );
      canvas.drawCircle(
        Offset(x(cashT), y(miniature.cashed!)),
        3,
        Paint()..color = colors.card,
      );
    }
    final cross = Paint()
      ..color = const Color(0xFFF43F5E)
      ..strokeWidth = 1.75
      ..strokeCap = StrokeCap.round;
    final cx = x(crashT);
    final cy = y(miniature.crash);
    canvas
      ..drawLine(Offset(cx - 2.5, cy - 2.5), Offset(cx + 2.5, cy + 2.5), cross)
      ..drawLine(Offset(cx + 2.5, cy - 2.5), Offset(cx - 2.5, cy + 2.5), cross);
  }

  @override
  bool shouldRepaint(covariant _MiniPainter oldDelegate) => false;
}
