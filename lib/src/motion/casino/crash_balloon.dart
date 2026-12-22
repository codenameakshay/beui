// BeuiCrashBalloon: crash drawn as a hot-air balloon on an altimeter. The
// multiplier is the altitude: the balloon lifts off and holds while the tape
// and clouds scroll past. Cash out to bail before the envelope pops. Ported
// from components/motion/crash/crash-balloon.tsx.

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';

import '../../locale/beui_locale.dart';
import '../../theme/beui_colors.dart';
import '../../tokens/motion.dart';
import '../_svg_path.dart';
import '_crash_game.dart';
import '_crash_parts.dart';
import '_game_parts.dart';
import 'crash_controller.dart';

// Stage geometry in viewBox units; the stage scales to its width.
const double _w = crashStageWidth;
const double _h = 280;
// The balloon sits centre right, clear of the readout; the tape runs down the
// right edge.
const double _bx = 262;
const double _tapeX = 348;
// The balloon's envelope centre once aloft, and the tape caret beside it.
const double _level = 112;
// The highest a target mark sits, so its flag stays on the stage.
const double _targetPin = 14;
const double _groundY = _h - 24;
// The basket's bottom is 51 units under the envelope centre.
const double _parked = _groundY - 51;
// Tape units per unit of ln(multiplier): 1× to 2× spans about 166 units.
const double _px = 240;
// Clouds stop speeding up past 100×.
final double _cloudCap = _px * math.log(100);
// The lift-off takes this long before the balloon holds and the world scrolls.
const double _lift = 1.2;
const double _span = _h + 40;
const Color _rose = Color(0xFFF43F5E);

/// A crash game drawn as a hot-air balloon on an altimeter. Props match
/// [BeuiCrash].
class BeuiCrashBalloon extends StatelessWidget {
  /// Creates a balloon crash game. Props match [BeuiCrash].
  const BeuiCrashBalloon({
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
        paint: (look, repaint) => _BalloonPainter(look: look, repaint: repaint),
        miniature: (miniature) => _MiniAltitude(miniature: miniature),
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

// Easing tokens the source uses, as functions of progress in [0, 1].
double _easeInOut(double t) => beuiEaseInOut.transform(t.clamp(0.0, 1.0));
double _easeOut(double t) => beuiEaseOut.transform(t.clamp(0.0, 1.0));
double _easeIn(double t) => beuiEaseIn.transform(t.clamp(0.0, 1.0));

/// A spring's position over time, from [from] to [to], for [spring] (the
/// same physics as the source's `spring({ duration, bounce })` token).
double _spring(
  SpringDescription spring,
  double from,
  double to,
  double? since,
) {
  if (since == null) return to;
  return SpringSimulation(spring, from, to, 0).x(math.max(0, since));
}

/// Runs [draw] inside a layer at [opacity], so overlapping shapes fade as one.
void _layer(Canvas canvas, double opacity, VoidCallback draw) {
  if (opacity <= 0) return;
  if (opacity >= 1) {
    draw();
    return;
  }
  canvas.saveLayer(null, Paint()..color = Color.fromRGBO(0, 0, 0, opacity));
  draw();
  canvas.restore();
}

class _BalloonPainter extends CustomPainter {
  _BalloonPainter({required this.look, required Listenable repaint})
    : super(repaint: repaint);

  final BeuiCrashStageLook look;

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.width / _w;
    canvas
      ..save()
      ..scale(scale);
    final c = look.controller;
    final clock = look.clock;
    final colors = look.colors;
    final reduce = look.reduce;
    final t = c.t;
    final cashed = c.cashed;
    final crashed = c.isCrashed;
    final lost = crashed && cashed == null;
    final m = beuiCrashGrowthAt(t);
    // Everything that scrolls derives from ln(m), so a skip just scrolls
    // faster.
    final climb = _px * math.log(m);
    final lift = t <= 0 ? 0.0 : (reduce ? 1.0 : _easeInOut(t / _lift));
    final by = _parked + (_level - _parked) * lift;
    // Sway eases in with the lift and freezes at the crash with the clock.
    final sway = reduce ? 0.0 : lift;
    final tilt = math.sin(t * 1.6) * 2 * sway;
    final drift = math.sin(t * 1.1 + 0.6) * 2 * sway;
    // Clouds speed up as the climb goes on, up to 100×, then hold that speed.
    final eased = math.min(climb, _cloudCap);
    final travel = reduce
        ? 0.0
        : climb + eased * eased / 600 + (eased / 300) * (climb - eased);
    final tone = lost
        ? _rose
        : cashed != null
        ? colors.mutedForeground
        : colors.primary;
    final sinceCrash = clock.sinceCrash;
    // Where an altitude sits on screen: the tape, its markers and the
    // landmarks share it.
    double at(double value) => _level - (math.log(value) - math.log(m)) * _px;

    // Clouds, ground and landmarks: they fade out while a skip runs.
    _layer(canvas, clock.sceneOpacity, () {
      for (final cloud in _clouds) {
        final y = _wrap(cloud.y + travel * cloud.speed, _span) - 20;
        canvas
          ..save()
          ..translate(cloud.x, y)
          ..scale(cloud.size);
        _layer(canvas, cloud.opacity, () {
          _cloudShape(canvas, colors.foreground);
        });
        canvas.restore();
      }
      final groundOpacity = reduce && t > 0 ? 0.0 : 1.0;
      _layer(canvas, groundOpacity, () {
        canvas.save();
        if (!reduce) canvas.translate(0, climb);
        canvas.drawRect(
          Rect.fromLTWH(0, _groundY, _w, _h - _groundY),
          Paint()..color = colors.foreground.withValues(alpha: 0.05),
        );
        canvas.drawLine(
          const Offset(0, _groundY),
          const Offset(_w, _groundY),
          Paint()
            ..color = colors.border
            ..strokeWidth = 1,
        );
        canvas.drawOval(
          Rect.fromCenter(
            center: const Offset(_bx, _groundY + 3),
            width: 28,
            height: 5,
          ),
          Paint()
            ..color = colors.foreground.withValues(alpha: 0.1 * (1 - lift)),
        );
        canvas.restore();
      });
      if (!reduce) _landmarks(canvas, t, at, colors.foreground, colors.primary);
    });

    // The tie: a dotted line from the balloon to its reading on the tape.
    _dashedLine(
      canvas,
      const Offset(_bx + 34, _level),
      const Offset(_tapeX - 10, _level),
      Paint()
        ..color = colors.foreground.withValues(alpha: 0.15 * lift)
        ..strokeWidth = 1,
      2,
      4,
    );

    _tape(canvas, m, colors, scale);

    // Last round's crash point: a quiet trace to climb past.
    final ghost = c.ghost;
    final target = c.target;
    if (ghost != null) {
      final fade = _spring(
        casinoSwapSpring,
        0,
        1,
        clock.sinceStart,
      ).clamp(0.0, 1.0);
      _layer(canvas, fade, () {
        canvas
          ..save()
          ..translate(_tapeX, at(ghost));
        final ink = colors.mutedForeground.withValues(alpha: 0.6);
        _dashedLine(
          canvas,
          Offset.zero,
          const Offset(12, 0),
          Paint()
            ..color = ink
            ..strokeWidth = 1,
          2,
          2,
        );
        canvas.drawPath(
          beuiSvgPath('M-8.5,-2.5L-3.5,2.5M-3.5,-2.5L-8.5,2.5'),
          Paint()
            ..color = ink
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.25,
        );
        // Dropped when it would print over the target's label.
        final clash =
            target != null &&
            (at(ghost) - math.max(at(target), _targetPin)).abs() < 12;
        if (!clash) {
          _label(
            canvas,
            beuiCasinoFormatShort(ghost),
            const Offset(-12, 0),
            10 / scale,
            colors.mutedForeground,
            TextAlign.right,
            look.fontFamily,
          );
        }
        canvas.restore();
      });
    }

    // The auto target, which fades in at the round's start. On the frame it
    // pays it fades out, while the cash-out flag takes over.
    final shownTarget =
        target ??
        (cashed != null && clock.sinceCashOut != null
            ? (clock.sinceCashOut! < casinoExitDuration.inMilliseconds / 1000
                  ? c.roundAuto
                  : null)
            : null);
    if (shownTarget != null) {
      final fade = target != null
          ? _spring(casinoSwapSpring, 0, 1, clock.sinceStart).clamp(0.0, 1.0)
          : 1 -
                (clock.sinceCashOut ?? 0) /
                    (casinoExitDuration.inMilliseconds / 1000);
      _layer(canvas, fade.clamp(0.0, 1.0), () {
        final y = math.max(at(shownTarget), _targetPin);
        canvas
          ..save()
          ..translate(_tapeX, y);
        final ink = colors.primary;
        if (at(shownTarget) >= _targetPin) {
          _dashedLine(
            canvas,
            Offset.zero,
            const Offset(_w - _tapeX, 0),
            Paint()
              ..color = ink.withValues(alpha: 0.7)
              ..strokeWidth = 1.25,
            3,
            3,
          );
        }
        canvas.drawPath(
          beuiSvgPath('M0,0V-10L8,-7L0,-4'),
          Paint()
            ..color = ink.withValues(alpha: 0.7)
            ..style = PaintingStyle.stroke
            ..strokeJoin = StrokeJoin.round,
        );
        final above = at(shownTarget) < _targetPin;
        _label(
          canvas,
          above
              ? '${look.text('targetMarkValue', {'multiplier': beuiCasinoFormatShort(shownTarget)})} ↑'
              : look.text('targetMark'),
          const Offset(-12, 0),
          10 / scale,
          ink,
          TextAlign.right,
          look.fontFamily,
          bold: true,
        );
        canvas.restore();
      });
    }

    // The cash-out flag: it springs out where the player bailed.
    if (cashed != null) {
      final flagY = at(cashed);
      final s = reduce
          ? 1.0
          : _spring(casinoSwapSpring, 0.25, 1, clock.sinceCashOut);
      canvas
        ..save()
        ..translate(_tapeX, flagY)
        ..scale(s);
      canvas.drawLine(
        Offset.zero,
        const Offset(14, 0),
        Paint()
          ..color = colors.primary
          ..strokeWidth = 1.5,
      );
      canvas.drawPath(
        beuiSvgPath('M0,0V-10L8,-7L0,-4Z'),
        Paint()..color = colors.primary,
      );
      canvas.restore();
    }

    // The tape's level line and its caret, which pulses on each milestone.
    canvas
      ..save()
      ..translate(_tapeX, _level);
    canvas.drawLine(
      Offset.zero,
      const Offset(_w - _tapeX, 0),
      Paint()
        ..color = tone.withValues(alpha: 0.5)
        ..strokeWidth = 1,
    );
    final pulse = c.pulse > 0 && !reduce
        ? _spring(casinoPulseSpring, 1.5, 1, clock.sincePulse)
        : 1.0;
    canvas
      ..save()
      ..scale(pulse);
    canvas.drawPath(
      beuiSvgPath('M-9,-4.5L-2,0L-9,4.5Z'),
      Paint()..color = tone,
    );
    canvas
      ..restore()
      ..restore();

    // The player bails out from the basket and drifts down under a chute, once
    // the balloon is aloft. A cash out on the ground has no drop.
    final since = clock.sinceCashOut;
    if (cashed != null &&
        !reduce &&
        since != null &&
        beuiCrashTimeAt(cashed) >= _lift) {
      canvas
        ..save()
        ..translate(_bx + 8, by + 48);
      _chute(canvas, since, colors.primary, colors.primary);
      canvas.restore();
    }

    // The balloon itself.
    canvas
      ..save()
      ..translate(_bx, by);
    if (crashed && !reduce && sinceCrash != null) {
      _burst(canvas, tone, sinceCrash);
    }
    final double alpha = crashed && reduce
        ? 1 - math.min(1.0, (sinceCrash ?? 0) / 0.2)
        : clock.sinceStart == null
        ? 1.0
        : math.min(1.0, clock.sinceStart! / 0.2);
    _layer(canvas, alpha, () {
      canvas
        ..save()
        ..translate(drift, 0)
        ..rotate(tilt * math.pi / 180);
      // The basket drops out of the sky and tips, accelerating.
      final drop = crashed && !reduce && sinceCrash != null
          ? _easeIn(sinceCrash / 0.6)
          : 0.0;
      canvas
        ..save()
        ..translate(0, (_h + 10 - (by + 42)) * lift * drop)
        ..rotate(14 * drop * math.pi / 180);
      _basket(canvas, colors.foreground);
      canvas.restore();
      // The envelope pops: it swells and fades in a moment.
      final pop = crashed && !reduce && sinceCrash != null
          ? _easeOut(sinceCrash / (casinoExitDuration.inMilliseconds / 1000))
          : 0.0;
      _layer(canvas, 1 - pop, () {
        canvas
          ..save()
          ..scale(1 + 0.15 * pop);
        _envelope(canvas, tone, colors.card);
        canvas.restore();
      });
      canvas.restore();
    });
    canvas.restore();

    canvas.restore();
  }

  void _chute(Canvas canvas, double since, Color paint, Color lines) {
    const seconds = 2.2;
    final p = math.min(1.0, since / seconds);
    // y: 96 units down, EASE_OUT. Rotate: four eased keyframes. Opacity: 0, 1,
    // 1, 0 at 0, 8%, 70%, 100%.
    final y = 96 * _easeOut(p);
    final rotation = _keyframes(const [-10, 8, -5, 3, 0], p);
    final opacity = _keyframeOpacity(p);
    canvas
      ..save()
      ..translate(0, y)
      ..rotate(rotation * math.pi / 180);
    final scale = _spring(casinoSwapSpring, 0.5, 1, since);
    _layer(canvas, opacity, () {
      canvas
        ..save()
        ..scale(scale);
      _parachute(canvas, paint, lines);
      canvas.restore();
    });
    canvas.restore();
  }

  void _burst(Canvas canvas, Color color, double since) {
    final p = math.min(1.0, since / 0.45);
    final e = _easeOut(p);
    canvas.drawCircle(
      Offset.zero,
      48 * (12 / 48 + (1 - 12 / 48) * e),
      Paint()
        ..color = color.withValues(alpha: 0.7 * (1 - e))
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
    final shard = beuiSvgPath('M-3,-2Q0,-4 3,-2L2,2Q0,1 -2,2Z');
    for (final s in _shards) {
      canvas
        ..save()
        ..translate(s.x0 + (s.x - s.x0) * e, s.y0 + (s.y - s.y0) * e)
        ..rotate(s.spin * e * math.pi / 180);
      canvas.drawPath(shard, Paint()..color = color.withValues(alpha: 1 - e));
      canvas.restore();
    }
  }

  void _tape(Canvas canvas, double m, BeuiColors colors, double scale) {
    // The finest step still 8 units apart where ticks sit widest; denser ticks
    // further up fade out by spacing, so steps hand over without a jump.
    final top = m * math.exp(_level / _px);
    final bottom = math.max(1.0, m * math.exp((_level - _h) / _px));
    final base = beuiCrashNiceAtLeast((bottom * 8) / _px);
    final ink = colors.mutedForeground;
    final bounds = Rect.fromLTWH(_tapeX, 0, _w - _tapeX, _h);
    canvas.saveLayer(bounds, Paint());
    canvas.drawRect(
      bounds,
      Paint()..color = colors.foreground.withValues(alpha: 0.03),
    );
    canvas.drawLine(
      const Offset(_tapeX, 0),
      const Offset(_tapeX, _h),
      Paint()
        ..color = colors.border
        ..strokeWidth = 1,
    );
    for (var k = (bottom / base - 1e-9).ceil(); k * base <= top; k++) {
      final value = double.parse((k * base).toStringAsPrecision(12));
      // A tick's weight is the coarsest step it lands on.
      var level = base;
      for (var step = base; step <= value; step = _nextStep(step)) {
        if ((value / step - (value / step).round()).abs() < 1e-6) level = step;
      }
      final gap = _px * math.log(1 + level / value);
      final tick = ((gap - 8) / 10).clamp(0.0, 1.0);
      if (tick == 0) continue;
      final label = ((gap - 56) / 16).clamp(0.0, 1.0);
      final y = _level - (math.log(value) - math.log(m)) * _px;
      canvas.drawLine(
        Offset(_tapeX, y),
        Offset(_tapeX + 5 + 7 * label, y),
        Paint()
          ..color = colors.foreground.withValues(alpha: 0.3 * tick)
          ..strokeWidth = 1,
      );
      if (label > 0) {
        _label(
          canvas,
          beuiCasinoFormatShort(value),
          Offset(_w - 2, y),
          10 / scale,
          ink.withValues(alpha: label),
          TextAlign.right,
          look.fontFamily,
        );
      }
    }
    // The tape fades out at its ends like a drum turning away.
    canvas.drawRect(
      bounds,
      Paint()
        ..blendMode = BlendMode.dstIn
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color(0x00FFFFFF),
            Color(0xFFFFFFFF),
            Color(0xFFFFFFFF),
            Color(0x00FFFFFF),
          ],
          stops: [0, 0.18, 0.82, 1],
        ).createShader(bounds),
    );
    canvas.restore();
  }

  void _landmarks(
    Canvas canvas,
    double t,
    double Function(double) at,
    Color ink,
    Color primary,
  ) {
    final jetT = beuiCrashTimeAt(10);
    // A flock at 3×, a jet at 10× (crossing the column, nose left) and a
    // satellite at 100×, each brightening as the balloon passes it.
    final sights = <(double, double)>[
      (3, 208),
      (10, 204 - (t - jetT) * 2.5),
      (100, 210),
    ];
    for (final (value, x) in sights) {
      final y = at(value);
      if (y < -30 || y > _h + 30) continue;
      // 0.4 at rest, peaking at 0.8 level with the balloon.
      final near = (y - _level).abs() < 40
          ? 0.5 + 0.5 * math.cos(math.pi * (y - _level) / 40)
          : 0.0;
      canvas
        ..save()
        ..translate(x, y);
      _layer(canvas, 0.4 + 0.4 * near, () {
        if (value == 3) {
          final stroke = Paint()
            ..color = ink
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.25
            ..strokeCap = StrokeCap.round
            ..strokeJoin = StrokeJoin.round;
          for (final bird in _flock) {
            final flap = math.sin(t * 9 + bird.phase) * 2.5;
            final tip = bird.y - flap;
            canvas.drawPath(
              Path()
                ..moveTo(bird.x - 4, tip)
                ..lineTo(bird.x, bird.y)
                ..lineTo(bird.x + 4, tip),
              stroke,
            );
          }
        } else if (value == 10) {
          canvas.drawLine(
            const Offset(9, 0),
            const Offset(30, 0),
            Paint()
              ..color = ink.withValues(alpha: 0.35)
              ..strokeWidth = 1.5
              ..strokeCap = StrokeCap.round,
          );
          final fill = Paint()..color = ink;
          canvas
            ..drawPath(beuiSvgPath('M-7,0L-4,-1.5H7L9,-4.5H10L9.5,0Z'), fill)
            ..drawPath(beuiSvgPath('M-1,-0.5L4,4.5H5.5L3.5,-0.5Z'), fill);
        } else {
          final fill = Paint()..color = ink;
          final stroke = Paint()
            ..color = ink
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1;
          canvas
            ..drawRect(const Rect.fromLTWH(-3, -2.5, 6, 5), fill)
            ..drawRect(const Rect.fromLTWH(-13, -2, 8, 4), stroke)
            ..drawRect(const Rect.fromLTWH(5, -2, 8, 4), stroke)
            ..drawPath(beuiSvgPath('M-5,0H-3M3,0H5M0,-2.5V-6'), stroke)
            ..drawCircle(
              const Offset(0, -7),
              1.25,
              Paint()
                ..color = primary.withValues(
                  alpha: math.sin(t * 5) > 0.2 ? 1 : 0.15,
                ),
            );
        }
      });
      canvas.restore();
    }
  }

  void _basket(Canvas canvas, Color ink) {
    canvas.drawPath(
      beuiSvgPath('M-6,31L-5,42M6,31L5,42'),
      Paint()
        ..color = ink.withValues(alpha: 0.6)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.75,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(-6, 42, 12, 9),
        const Radius.circular(1.5),
      ),
      Paint()..color = ink.withValues(alpha: 0.6),
    );
    canvas.drawLine(
      const Offset(-6.5, 42.5),
      const Offset(6.5, 42.5),
      Paint()
        ..color = ink.withValues(alpha: 0.7)
        ..strokeWidth = 1.5,
    );
  }

  void _envelope(Canvas canvas, Color tone, Color card) {
    canvas.drawPath(
      beuiSvgPath(
        'M0,-26C16,-26 26,-14 26,-2C26,12 12,20 7,28L-7,28C-12,20 -26,12 -26,-2C-26,-14 -16,-26 0,-26Z',
      ),
      Paint()..color = tone,
    );
    canvas.drawPath(
      beuiSvgPath('M0,-26C10,-12 10,14 4,28L-4,28C-10,14 -10,-12 0,-26Z'),
      Paint()..color = card.withValues(alpha: 0.25),
    );
    canvas.drawRect(
      const Rect.fromLTWH(-6, 28, 12, 3),
      Paint()..color = tone.withValues(alpha: 0.7),
    );
  }

  void _cloudShape(Canvas canvas, Color ink) {
    final paint = Paint()..color = ink;
    canvas
      ..drawRRect(
        RRect.fromRectAndRadius(
          const Rect.fromLTWH(-18, -4, 36, 10),
          const Radius.circular(5),
        ),
        paint,
      )
      ..drawCircle(const Offset(-5, -4), 8, paint)
      ..drawCircle(const Offset(7, -2), 6, paint);
  }

  @override
  bool shouldRepaint(covariant _BalloonPainter oldDelegate) => false;
}

// Keyframes spread evenly over [0, 1], each segment eased.
double _keyframes(List<double> values, double p) {
  final segments = values.length - 1;
  final scaled = p.clamp(0.0, 1.0) * segments;
  final index = math.min(scaled.floor(), segments - 1);
  final local = scaled - index;
  return values[index] +
      (values[index + 1] - values[index]) * _easeInOut(local);
}

// The chute's opacity: 0, 1, 1, 0 at 0%, 8%, 70% and 100%.
double _keyframeOpacity(double p) {
  if (p < 0.08) return p / 0.08;
  if (p < 0.7) return 1;
  return math.max(0, (1 - p) / 0.3);
}

// The parachute that opens at a cash out: a scalloped canopy, three lines and
// the player.
void _parachute(Canvas canvas, Color paint, Color lines) {
  canvas.drawPath(
    beuiSvgPath('M-9,0Q-9,-11 0,-11Q9,-11 9,0Q6,-3 3,0Q0,-3 -3,0Q-6,-3 -9,0Z'),
    Paint()..color = paint,
  );
  canvas.drawPath(
    beuiSvgPath('M-9,0L0,10M0,0L0,10M9,0L0,10'),
    Paint()
      ..color = lines.withValues(alpha: 0.6)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.75,
  );
  canvas.drawCircle(const Offset(0, 11.5), 2, Paint()..color = paint);
}

void _dashedLine(
  Canvas canvas,
  Offset from,
  Offset to,
  Paint paint,
  double dash,
  double gap,
) {
  final length = (to - from).distance;
  if (length == 0) return;
  final direction = (to - from) / length;
  var travelled = 0.0;
  while (travelled < length) {
    canvas.drawLine(
      from + direction * travelled,
      from + direction * math.min(travelled + dash, length),
      paint,
    );
    travelled += dash + gap;
  }
}

void _label(
  Canvas canvas,
  String text,
  Offset at,
  double size,
  Color color,
  TextAlign align,
  String? fontFamily, {
  bool bold = false,
}) {
  final painter = TextPainter(
    text: TextSpan(
      text: text,
      style: TextStyle(
        fontFamily: fontFamily,
        fontSize: size,
        color: color,
        fontWeight: bold ? FontWeight.w500 : FontWeight.w400,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
    ),
    textAlign: align,
    textDirection: TextDirection.ltr,
  )..layout();
  final dx = align == TextAlign.right ? -painter.width : 0.0;
  painter.paint(canvas, Offset(at.dx + dx, at.dy - painter.height / 2));
}

double _nextStep(double step) {
  final unit =
      (step / math.pow(10, (math.log(step) / math.ln10 + 1e-9).floor()))
          .round();
  return double.parse((step * (unit == 2 ? 2.5 : 2)).toStringAsPrecision(12));
}

double _wrap(double value, double span) => ((value % span) + span) % span;

class _Cloud {
  const _Cloud(this.x, this.y, this.size, this.speed, this.opacity);

  final double x;
  final double y;
  final double size;
  final double speed;
  final double opacity;
}

// Two depths: far clouds are small, faint and slow; near ones bigger and
// quicker.
const List<_Cloud> _clouds = [
  _Cloud(60, 40, 0.7, 0.45, 0.04),
  _Cloud(200, 150, 0.6, 0.45, 0.04),
  _Cloud(310, 250, 0.75, 0.45, 0.04),
  _Cloud(150, 90, 1.1, 1.4, 0.07),
  _Cloud(290, 20, 1.2, 1.4, 0.07),
  _Cloud(90, 220, 1, 1.4, 0.07),
];

class _Shard {
  const _Shard(this.x0, this.y0, this.x, this.y, this.spin);

  final double x0;
  final double y0;
  final double x;
  final double y;
  final double spin;
}

// Fabric torn from the envelope, thrown round it and pulled down a little.
final List<_Shard> _shards = [
  for (var i = 0; i < 8; i++)
    () {
      final angle = ((i * 45 + (i % 2) * 12) * math.pi) / 180;
      final reach = 30 + (i % 3) * 9;
      return _Shard(
        math.cos(angle) * 12,
        math.sin(angle) * 12,
        math.cos(angle) * reach,
        math.sin(angle) * reach + 14,
        (i.isOdd ? 1 : -1) * (120 + i * 25).toDouble(),
      );
    }(),
];

class _Bird {
  const _Bird(this.x, this.y, this.phase);

  final double x;
  final double y;
  final double phase;
}

const List<_Bird> _flock = [
  _Bird(0, 0, 0),
  _Bird(-11, 7, 1.3),
  _Bird(10, 9, 2.6),
];

/// The round as a tiny altimeter, on its own log scale so a skip to a huge
/// crash still reads: the climb rises up the tape, a parachute hangs where you
/// bailed out, the balloon pops at the crash height, and a missed target is a
/// dashed line above it. It replays once when the ticket opens.
class _MiniAltitude extends StatefulWidget {
  const _MiniAltitude({required this.miniature});

  final BeuiCrashMiniature miniature;

  @override
  State<_MiniAltitude> createState() => _MiniAltitudeState();
}

class _MiniAltitudeState extends State<_MiniAltitude>
    with SingleTickerProviderStateMixin {
  // The longest pop starts at 0.85s and springs for about 0.5s.
  static const double _total = 1.4;
  late final AnimationController _replay;

  @override
  void initState() {
    super.initState();
    _replay = AnimationController(
      vsync: this,
      duration: Duration(milliseconds: (_total * 1000).round()),
    );
    if (widget.miniature.reduce) {
      _replay.value = 1;
    } else {
      _replay.forward();
    }
  }

  @override
  void dispose() {
    _replay.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = BeuiColors.resolve(context);
    return AnimatedBuilder(
      animation: _replay,
      builder: (context, _) => CustomPaint(
        size: const Size(88, 48),
        painter: _MiniPainter(widget.miniature, colors, _replay.value * _total),
      ),
    );
  }
}

class _MiniPainter extends CustomPainter {
  _MiniPainter(this.miniature, this.colors, this.seconds);

  final BeuiCrashMiniature miniature;
  final BeuiColors colors;
  final double seconds;

  static const double _width = 88;
  static const double _height = 48;

  @override
  void paint(Canvas canvas, Size size) {
    const tape = 12.0;
    final top = math.max(
      miniature.crash,
      math.max(miniature.target ?? 1, 1.01),
    );
    double y(double value) =>
        _height - 4 - (math.log(value) / math.log(top)) * (_height - 14);
    final won = miniature.cashed != null;
    final reach = won ? miniature.cashed! : miniature.crash;
    // Each part starts at its delay (seconds on the shared timeline).
    double draw(double delay, double duration) =>
        miniature.reduce ? 1 : ((seconds - delay) / duration).clamp(0.0, 1.0);
    double pop(double delay) => miniature.reduce
        ? 1
        : _spring(casinoSwapSpring, 0.25, 1, seconds - delay).clamp(0.0, 1.0);
    final rose = _rose;
    final line = Paint()
      ..color = colors.border
      ..strokeWidth = 1;
    canvas.drawLine(
      const Offset(tape, 4),
      const Offset(tape, _height - 4),
      line,
    );
    canvas.drawLine(
      const Offset(tape - 3, _height - 4),
      const Offset(tape + 3, _height - 4),
      line,
    );
    if (miniature.target != null) {
      _dashedLine(
        canvas,
        Offset(tape, y(miniature.target!)),
        Offset(_width - 4, y(miniature.target!)),
        Paint()
          ..color = colors.mutedForeground.withValues(alpha: 0.6)
          ..strokeWidth = 1,
        2,
        3,
      );
    }
    // The climb up the tape, replayed.
    final climbed = draw(0.3, 0.6);
    canvas.drawLine(
      Offset(tape, y(1)),
      Offset(tape, y(1) + (y(reach) - y(1)) * climbed),
      Paint()
        ..color = won ? colors.primary : rose
        ..strokeWidth = 2.5
        ..strokeCap = StrokeCap.round,
    );
    if (won) {
      final cashY = y(miniature.cashed!);
      final drop = miniature.reduce
          ? 1.0
          : ((seconds - 0.5) / 0.25).clamp(0.0, 1.0);
      final dashed = Paint()
        ..color = colors.mutedForeground.withValues(alpha: 0.6)
        ..strokeWidth = 1.5;
      _dashedLine(
        canvas,
        Offset(tape, cashY),
        Offset(tape, cashY + (y(miniature.crash) - cashY) * drop),
        dashed,
        2,
        3,
      );
      canvas.drawLine(
        Offset(tape, cashY),
        Offset(34, cashY),
        Paint()
          ..color = colors.primary.withValues(alpha: 0.5)
          ..strokeWidth = 1,
      );
      final s = pop(0.45) * 0.6;
      canvas
        ..save()
        ..translate(40, cashY - 5)
        ..scale(s);
      _parachute(canvas, colors.primary, colors.primary);
      canvas.restore();
    }
    final crashY = y(miniature.crash);
    canvas.drawLine(
      Offset(tape, crashY),
      Offset(56, crashY),
      Paint()
        ..color = colors.mutedForeground.withValues(alpha: 0.5)
        ..strokeWidth = 1,
    );
    final popped = pop(0.55);
    canvas
      ..save()
      ..translate(64, crashY)
      ..scale(popped);
    // The popped balloon, faded, with the crash's cross over it.
    canvas
      ..save()
      ..scale(0.26);
    _layer(canvas, 0.45, () {
      _envelope(canvas, won ? colors.mutedForeground : rose, colors.card);
    });
    canvas.restore();
    canvas.drawPath(
      beuiSvgPath('M-3,-3L3,3M3,-3L-3,3'),
      Paint()
        ..color = rose
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.75
        ..strokeCap = StrokeCap.round,
    );
    canvas.restore();
  }

  void _envelope(Canvas canvas, Color tone, Color card) {
    canvas.drawPath(
      beuiSvgPath(
        'M0,-26C16,-26 26,-14 26,-2C26,12 12,20 7,28L-7,28C-12,20 -26,12 -26,-2C-26,-14 -16,-26 0,-26Z',
      ),
      Paint()..color = tone,
    );
  }

  @override
  bool shouldRepaint(covariant _MiniPainter oldDelegate) =>
      oldDelegate.seconds != seconds || oldDelegate.miniature != miniature;
}
