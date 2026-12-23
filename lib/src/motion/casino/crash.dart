// BeuiCrash: a paper plane flies the multiplier up a curve until it crashes at
// a random point. Cash out before it does. After a cash out the flight keeps
// going, so the player sees what they left on the table. Ported from
// components/motion/crash.tsx.

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../locale/beui_locale.dart';
import '../../theme/beui_colors.dart';
import '../../tokens/motion.dart';
import '_crash_parts.dart';
import '_game_parts.dart';
import '_game_widgets.dart';
import '_crash_game.dart';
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
class BeuiCrash extends StatelessWidget {
  /// Creates a plane crash game. See [BeuiCrashGame] for the props.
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

  /// The Auto cash-out target, or null for off.
  final double? autoCashOut;

  /// Whether [autoCashOut] controls the target.
  final bool? controlled;

  /// The initial auto target when uncontrolled.
  final double? defaultAutoCashOut;

  /// Called when the Auto menu changes between rounds.
  final ValueChanged<double?>? onAutoCashOutChange;

  /// Decides each round's crash point.
  final FutureOr<double> Function()? getCrashPoint;

  /// Whether rounds are server-decided.
  final bool live;

  /// The live reveal for the round [onStart] reported.
  final BeuiCrashReveal? crashAt;

  /// Called when a round starts.
  final ValueChanged<int>? onStart;

  /// Called when a cash out stands.
  final ValueChanged<double>? onCashOut;

  /// Called when the round crashes.
  final void Function(double crashPoint, double? cashedOut)? onCrash;

  /// Whether sounds play (controlled).
  final bool? sound;

  /// The initial sound state when uncontrolled.
  final bool defaultSound;

  /// Called when the sound button is pressed.
  final ValueChanged<bool>? onSoundChange;

  /// The game's accessible name.
  final String? semanticLabel;

  /// Per-instance strings.
  final BeuiMessages? labels;

  /// Random source for the fair crash point.
  final math.Random? random;

  /// House edge of the fair crash point, 0 to 1.
  final double houseEdge;

  @override
  Widget build(BuildContext context) {
    return BeuiCrashGame(
      config: BeuiCrashShellConfig(
        paint: (look, repaint) => _PlanePainter(look: look, repaint: repaint),
        miniature: (miniature) => _MiniFlight(miniature: miniature),
      ),
      autoCashOut: autoCashOut,
      controlled: controlled,
      defaultAutoCashOut: defaultAutoCashOut,
      onAutoCashOutChange: onAutoCashOutChange,
      getCrashPoint: getCrashPoint,
      live: live,
      crashAt: crashAt,
      onStart: onStart,
      onCashOut: onCashOut,
      onCrash: onCrash,
      sound: sound,
      defaultSound: defaultSound,
      onSoundChange: onSoundChange,
      semanticLabel: semanticLabel,
      labels: labels,
      random: random,
      houseEdge: houseEdge,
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
    // climbs. It fades out under a skip, where it would only flicker, and once
    // the round is over. Reduced motion holds it still.
    final fieldAlpha = flying
        ? look.clock.sceneOpacity
        : crashed
        ? (1 - (look.clock.sinceCrash ?? 1) / 0.2).clamp(0.0, 1.0) *
              look.clock.sceneOpacity
        : 0.0;
    if (fieldAlpha > 0) {
      final travel = reduce
          ? 0.0
          : 30 * t +
                9 * math.pow(math.min(t, 20), 2).toDouble() +
                360 * math.max(0, t - 20);
      final far = travel * 0.35;
      final streak = 4 + math.min(14, (30 + 18 * math.min(t, 20)) * 0.035);
      final dot = Paint()
        ..color = colors.foreground.withValues(alpha: 0.15 * fieldAlpha);
      for (final p in _far) {
        canvas.drawCircle(Offset(_wrap(p.dx - far, _w), p.dy), 1, dot);
      }
      final lineP = Paint()
        ..color = colors.foreground.withValues(alpha: 0.10 * fieldAlpha)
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
    // Grid lines fade in from the left, leaving the readout's corner clear.
    Shader fadeIn(Color color) => LinearGradient(
      colors: [color.withValues(alpha: 0), color],
      stops: const [0.2, 0.6],
    ).createShader(const Rect.fromLTWH(0, 0, _w, _h));
    final yStep = beuiCrashNiceAtLeast((yMax - 1) / 4);
    final yTicks = <double>[1];
    for (var k = (1 / yStep + 1e-9).ceil(); k * yStep <= yMax + 1e-9; k++) {
      if (k * yStep - 1 >= yStep * 0.5) {
        yTicks.add(double.parse((k * yStep).toStringAsFixed(6)));
      }
    }
    for (final value in yTicks) {
      muteStroke
        ..color = colors.border
        ..shader = value == 1
            ? null
            : fadeIn(colors.foreground.withValues(alpha: 0.07));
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
          // 2s, not 2.0s.
          'seconds': value.toStringAsFixed(1).replaceFirst('.0', ''),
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
          ..shader = fadeIn(colors.primary.withValues(alpha: 0.75))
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
        beuiCasinoPrimaryText(colors, look.brightness),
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
        ..shader =
            LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                lineColor.withValues(alpha: 0.22),
                lineColor.withValues(alpha: 0),
              ],
            ).createShader(
              // The fill's own box, as the source's gradient measures it.
              Rect.fromLTRB(x(0), y(beuiCrashGrowthAt(flown)) - 0.01, _w, base),
            ),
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
      // The badge in the readout names the value; the curve marks where.
      final pop = beuiCrashSpringAt(
        casinoSwapSpring,
        0,
        1,
        look.clock.sinceCashOut,
      );
      final shown = pop.clamp(0.0, 1.0);
      final size = reduce ? 1.0 : 0.25 + 0.75 * pop;
      canvas
        ..save()
        ..translate(mx, my)
        ..scale(size)
        ..drawCircle(
          Offset.zero,
          4.5,
          Paint()..color = colors.card.withValues(alpha: shown),
        )
        ..drawCircle(
          Offset.zero,
          4.5,
          Paint()
            ..color = colors.primary.withValues(alpha: shown)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.5,
        )
        ..restore();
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
      // Where the flight ended, left behind once the plane has fallen.
      final end = since == null
          ? 1.0
          : beuiCrashSpringAt(
              casinoSwapSpring,
              0,
              1,
              since - (reduce ? 0 : 0.35),
            );
      final alpha = end.clamp(0.0, 1.0);
      final cross = Paint()
        ..color = headColor.withValues(alpha: alpha)
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round;
      canvas
        ..save()
        ..translate(x(crashT), y(crashAt))
        ..scale(reduce ? 1 : 0.25 + 0.75 * end)
        ..drawCircle(
          Offset.zero,
          7,
          Paint()..color = headColor.withValues(alpha: 0.15 * alpha),
        )
        ..drawLine(const Offset(-3, -3), const Offset(3, 3), cross)
        ..drawLine(const Offset(3, -3), const Offset(-3, 3), cross)
        ..restore();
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
    final ease = beuiEaseOut.transform(p);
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
    // Opens at the cash point and drifts down over 2.2s, swinging like a
    // pendulum from the canopy, before it fades.
    final p = (since / 2.2).clamp(0.0, 1.0);
    if (p >= 1) return;
    final color = look.colors.primary.withValues(
      alpha: beuiCrashChuteOpacity(p),
    );
    canvas
      ..save()
      ..translate(at.dx, at.dy + 2 + 38 * beuiEaseOut.transform(p) - 11)
      ..rotate(beuiCrashKeyframes(const [-12, 9, -6, 4, 0], p) * math.pi / 180)
      ..translate(0, 11)
      ..scale(beuiCrashSpringAt(casinoSwapSpring, 0.6, 1, since));
    beuiCrashParachute(canvas, color);
    canvas.restore();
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
double _fallEase(double since) =>
    beuiEaseIn.transform((since / 0.6).clamp(0.0, 1.0));

double _fallOpacity(double since) {
  final p = (since / 0.6).clamp(0.0, 1.0);
  return p < 0.6 ? 1 : 1 - (p - 0.6) / 0.4;
}

double _wrap(double value, double span) => ((value % span) + span) % span;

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
class _MiniFlight extends StatefulWidget {
  const _MiniFlight({required this.miniature});

  final BeuiCrashMiniature miniature;

  @override
  State<_MiniFlight> createState() => _MiniFlightState();
}

class _MiniFlightState extends State<_MiniFlight>
    with SingleTickerProviderStateMixin {
  // Its last part, the cross, starts at 0.85s on a 0.3s spring.
  static const double _total = 1.4;
  late final AnimationController _replay;

  @override
  void initState() {
    super.initState();
    _replay = AnimationController(
      vsync: this,
      upperBound: _total,
      duration: Duration(milliseconds: (_total * 1000).round()),
    )..forward();
  }

  @override
  void dispose() {
    _replay.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: const Size(88, 48),
    painter: _MiniPainter(
      widget.miniature,
      BeuiColors.resolve(context),
      _replay,
    ),
  );
}

class _MiniPainter extends CustomPainter {
  _MiniPainter(this.miniature, this.colors, this.seconds)
    : super(repaint: seconds);

  final BeuiCrashMiniature miniature;
  final BeuiColors colors;

  /// Seconds since the ticket opened.
  final Animation<double> seconds;

  @override
  void paint(Canvas canvas, Size size) {
    final now = seconds.value;
    final reduce = miniature.reduce;
    // Draws along the curve from 0.3s, over 0.6s.
    final drawn = reduce
        ? 1.0
        : beuiEaseOut.transform(((now - 0.3) / 0.6).clamp(0.0, 1.0));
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

    void replay(Path path, Color color) {
      for (final metric in path.computeMetrics()) {
        canvas.drawPath(
          metric.extractPath(0, metric.length * drawn),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeCap = StrokeCap.round
            ..strokeWidth = 2
            ..color = color,
        );
      }
    }

    final crashT = beuiCrashTimeAt(miniature.crash);
    final cashed = miniature.cashed;
    canvas.drawLine(
      Offset(4, size.height - 4),
      Offset(size.width - 4, size.height - 4),
      Paint()..color = colors.border,
    );
    final muted = colors.mutedForeground;
    if (miniature.target != null) {
      final ty = y(miniature.target!);
      _dash(
        canvas,
        Path()
          ..moveTo(4, ty)
          ..lineTo(size.width - 4, ty),
        Paint()
          ..color = muted.withValues(alpha: 0.6)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1,
      );
    }
    if (cashed == null) {
      replay(path(0, crashT), const Color(0xFFF43F5E));
    } else {
      final cashT = beuiCrashTimeAt(cashed);
      replay(path(0, cashT), colors.primary);
      // The rest of the flight fades in, dashed, once the climb is drawn.
      final rest = beuiEaseOut.transform(
        ((now - (reduce ? 0 : 0.8)) / 0.25).clamp(0.0, 1.0),
      );
      _dash(
        canvas,
        path(cashT, crashT),
        Paint()
          ..color = muted.withValues(alpha: 0.6 * rest)
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeWidth = 1.5,
      );
      final at = Offset(x(cashT), y(cashed));
      canvas
        ..drawCircle(at, 3, Paint()..color = colors.card)
        ..drawCircle(
          at,
          3,
          Paint()
            ..color = colors.primary
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.5,
        );
    }
    final pop = beuiCrashSpringAt(
      casinoSwapSpring,
      0,
      1,
      now - (reduce ? 0 : 0.85),
    );
    final cross = Paint()
      ..color = const Color(0xFFF43F5E).withValues(alpha: pop.clamp(0.0, 1.0))
      ..strokeWidth = 1.75
      ..strokeCap = StrokeCap.round;
    canvas
      ..save()
      ..translate(x(crashT), y(miniature.crash))
      ..scale(reduce ? 1 : 0.25 + 0.75 * pop)
      ..drawLine(const Offset(-2.5, -2.5), const Offset(2.5, 2.5), cross)
      ..drawLine(const Offset(2.5, -2.5), const Offset(-2.5, 2.5), cross)
      ..restore();
  }

  /// 2 on, 3 off, as the source's dasharray.
  static void _dash(Canvas canvas, Path path, Paint paint) {
    for (final metric in path.computeMetrics()) {
      for (var at = 0.0; at < metric.length; at += 5) {
        canvas.drawPath(
          metric.extractPath(at, math.min(at + 2, metric.length)),
          paint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _MiniPainter oldDelegate) =>
      oldDelegate.miniature != miniature || oldDelegate.colors != colors;
}
