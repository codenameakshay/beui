// BeuiCrashTower: a block stacks on at every +8% and the tower sways harder the
// taller it gets, until the crash topples it. Cash out before it does; your
// block keeps a flag as the tower carries on without you. Ported from
// components/motion/crash/crash-tower.tsx.

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';

import '../../locale/beui_locale.dart';
import '../../theme/beui_colors.dart';
import '../../tokens/motion.dart';
import '_crash_game.dart';
import '_crash_parts.dart';
import '_game_parts.dart';
import 'crash_controller.dart';

// One block per +8% on the multiplier, so block k lands at exactly 1.08^k: one
// every 0.64s, while the readout keeps accelerating.
const double _step = 1.08;
final double _perSecond = crashGrowth / math.log(_step);
// Block geometry in px. The baseline is the slab's top, measured from the stage
// bottom.
const double _blockH = 13;
const double _pitch = 16;
const double _base = 28;
const double _topRoom = 24;
// Sway grows with height up to this many degrees.
const double _maxSway = 4;
const double _swayRate = 2.2;

// A block lands with a little give, which reads as stacked by hand: the source's
// DROP spring (0.35s, bounce 0.25). The mini rows use MINI_LAND (0.3s, 0.3).
final SpringDescription _drop = beuiCasinoSpringFor(0.35, 0.25);
final SpringDescription _landSpring = beuiCasinoSpringFor(0.3, 0.3);

/// The camera's follow threshold for a stage of [stageH] px: the top block
/// sits [_topRoom] under the stage edge.
int _followFor(double stageH) =>
    math.max(4, ((stageH - _base - _topRoom - _blockH) / _pitch).floor());

/// The block's slab width, slightly varied and fixed per index, so the stack
/// reads as hand-stacked.
double _width(int k) => 60 + ((k * 7) % 4) * 4;

/// The block's offset, alternating per index.
double _offset(int k) => (k.isOdd ? 1 : -1) * (2 + ((k * 5) % 3)).toDouble();

/// The block's fixed jagged crack: a path in a 100 × 13 box.
Path _crack(int k) {
  final x = 18.0 + ((k * 29) % 60);
  final lean = k.isOdd ? 6.0 : -6.0;
  final path = Path()..moveTo(x, 0);
  if (k % 3 != 0) {
    path
      ..lineTo(x + lean, 6)
      ..lineTo(x - lean / 2, 13);
  } else {
    path
      ..lineTo(x + lean, 4)
      ..lineTo(x - lean, 9)
      ..lineTo(x + lean / 2, 13);
  }
  return path;
}

/// The block on top when the multiplier reaches [m].
int _blockOf(double m) => (math.log(m) / math.log(_step) + 1e-9).floor();

/// The block on top at a time into the flight.
int _blockAt(double t) => (t * _perSecond + 1e-9).floor();

/// Where a mark at [m] sits above the baseline, in px.
double _markRise(double m, double cam) =>
    (_blockOf(m) - cam) * _pitch + _blockH;

/// A crash game drawn as a tower. Props match [BeuiCrash].
class BeuiCrashTower extends StatelessWidget {
  /// Creates a tower crash game. Props match [BeuiCrash].
  const BeuiCrashTower({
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
        paint: (look, repaint) => _TowerPainter(look: look, repaint: repaint),
        miniature: (miniature) => _MiniTower(miniature: miniature),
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

class _TowerPainter extends CustomPainter {
  _TowerPainter({required this.look, required Listenable repaint})
    : super(repaint: repaint);

  final BeuiCrashStageLook look;

  @override
  void paint(Canvas canvas, Size size) {
    final c = look.controller;
    final clock = look.clock;
    final colors = look.colors;
    final reduce = look.reduce;
    final w = size.width;
    final stageH = size.height;
    final follow = _followFor(stageH);
    final t = c.t;
    final b = t * _perSecond;
    final top = (b + 1e-9).floor();
    // Continuous, so the stack sinks smoothly between landings.
    final cam = math.max(0.0, b - follow);
    // Blocks below this are past the stage bottom.
    final lowest = math.max(0, cam.floor() - 3);
    // Cracks need some height first, then spread up from the base.
    final strain = ((b - 8) / 12).clamp(0.0, 1.0);

    final amp = reduce ? 0.0 : math.min(_maxSway, b * 0.22);
    final phase = t * _swayRate;
    final angle =
        amp * (0.8 * math.sin(phase) + 0.2 * math.sin(phase * 1.7 + 1));
    // The upper blocks lag the sway a little, so the tower bends.
    final bend = amp * 1.5 * math.sin(phase - 0.9);

    final cashedT = c.cashedT;
    final cashK = cashedT == null ? null : _blockAt(cashedT);
    final ghost = c.ghost;
    final target = c.target;
    // A mark's line sits on top of its block, so the labels of that block and
    // the next would print over the mark's own.
    final marked = [
      if (ghost != null) _blockOf(ghost),
      if (target != null) _blockOf(target),
    ];
    final crashed = c.isCrashed;
    final lost = crashed && c.cashed == null;
    final breakK = math.max(0, top - 4 - (c.round % 3));
    final dir = angle < 0 ? -1.0 : 1.0;
    final ceiling = stageH - _base - 10;
    final sinceCrash = clock.sinceCrash;
    final skipping = c.skipping;

    // Ground and slab sink with the camera but never sway.
    final groundTop = stageH - _base + cam * _pitch;
    canvas.drawLine(
      Offset(0, groundTop + 8),
      Offset(w, groundTop + 8),
      Paint()
        ..color = colors.border
        ..strokeWidth = 1,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.72 - 56, groundTop, 112, 8),
        const Radius.circular(3),
      ),
      Paint()..color = colors.foreground.withValues(alpha: 0.2),
    );

    // Marks: last round's crash point, and the auto target.
    if (ghost != null &&
        (target == null ||
            ((math.min(_markRise(ghost, cam), ceiling) -
                        math.min(_markRise(target, cam), ceiling))
                    .abs() >=
                12))) {
      _mark(
        canvas,
        w,
        stageH,
        _markRise(ghost, cam),
        ceiling,
        look.text('lastMark', {'multiplier': beuiCasinoFormatShort(ghost)}),
        colors.mutedForeground.withValues(alpha: 0.3),
        colors.mutedForeground,
        look.fontFamily,
        bold: false,
      );
    }
    if (target != null) {
      _mark(
        canvas,
        w,
        stageH,
        _markRise(target, cam),
        ceiling,
        look.text('targetMarkTower', {
          'multiplier': beuiCasinoFormatShort(target),
        }),
        colors.primary.withValues(alpha: 0.7),
        colors.primary,
        look.fontFamily,
        bold: true,
      );
    }

    // The stack: each block, bottom first, on a sway anchored at the baseline.
    final anchorX = w * 0.72;
    final anchorY = stageH - _base;
    canvas
      ..save()
      ..translate(anchorX, anchorY)
      ..rotate(angle * math.pi / 180);
    for (var k = lowest; k <= top; k++) {
      final rise = k - cam;
      final lift = rise / follow;
      final bw = _width(k);
      final x = _offset(k) + bend * lift * lift - bw / 2;
      final y = -rise * _pitch - _blockH;
      final falling = crashed && k >= breakK;
      final n = k - breakK;
      final load = ((top - k - 4) / 10).clamp(0.0, 1.0) * strain;

      // A landing block springs down from above; a skip lands them at once.
      final landed = t - k / _perSecond;
      var drop = 1.0;
      if (!skipping && !reduce && top > 0) {
        drop = _springProgress(_drop, landed).clamp(0.0, 1.0);
      }
      var offsetY = -24 * (1 - drop);
      var alpha = reduce
          ? (top > 0 ? (landed / 0.15).clamp(0.0, 1.0) : 1.0)
          : drop;
      var dx = 0.0;
      var dy = 0.0;
      var rot = 0.0;
      if (falling && !reduce && sinceCrash != null) {
        // The top lets go first, then the blocks tumble away accelerating.
        final since = sinceCrash - (top - k) * 0.025;
        final p = (since / 0.6).clamp(0.0, 1.0);
        final e = beuiEaseIn.transform(p);
        dx = dir * (20 + n * 12) * e;
        dy = (160 + n * 6) * e;
        rot = dir * (50 + n * 18 + (k % 3) * 12) * e;
        alpha = since <= 0
            ? 1
            : p < 0.7
            ? 1
            : math.max(0, (1 - p) / 0.3);
        offsetY = 0;
      } else if (falling) {
        // Under reduced motion the broken top fades instead of falling.
        alpha = 0.35;
        offsetY = 0;
      }

      canvas
        ..save()
        ..translate(bw / 2 + x + dx, y + _blockH / 2 + dy + offsetY);
      canvas
        ..rotate(rot * math.pi / 180)
        ..translate(-bw / 2, -_blockH / 2);
      final fill = k == cashK
          ? colors.primary
          : falling
          ? (lost
                ? const Color(0xFFF43F5E)
                : colors.mutedForeground.withValues(alpha: 0.4))
          : k.isOdd
          ? colors.foreground.withValues(alpha: 0.15)
          : colors.foreground.withValues(alpha: 0.1);
      final rect = Rect.fromLTWH(0, 0, bw, _blockH);
      _layer(canvas, alpha.clamp(0.0, 1.0), () {
        canvas.drawRRect(
          RRect.fromRectAndRadius(rect, const Radius.circular(4)),
          Paint()..color = fill,
        );
        if (load > 0) {
          canvas
            ..save()
            ..scale(bw / 100, 1);
          canvas.drawPath(
            _crack(k),
            Paint()
              ..color = colors.foreground.withValues(alpha: 0.35 * load)
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1
              ..strokeJoin = StrokeJoin.round,
          );
          canvas.restore();
        }
        final labelled =
            k > 0 && k % 5 == 0 && !marked.any((g) => k == g || k == g + 1);
        if (labelled) {
          _label(
            canvas,
            beuiCasinoFormatShort(math.pow(_step, k).toDouble()),
            Offset(bw + (k == cashK ? 24 : 8), _blockH / 2),
            11,
            colors.mutedForeground,
            look.fontFamily,
            bold: false,
          );
        }
        if (k == cashK) {
          // The pennant springs out from the block's right side.
          final s = reduce || clock.sinceCashOut == null
              ? 1.0
              : 0.25 +
                    0.75 *
                        _springProgress(casinoSwapSpring, clock.sinceCashOut!);
          canvas
            ..save()
            ..translate(bw + 2, _blockH / 2)
            ..scale(s, 1);
          canvas.drawPath(
            Path()
              ..moveTo(0, -5)
              ..lineTo(0, 5)
              ..lineTo(14, 0)
              ..close(),
            Paint()..color = colors.primary,
          );
          canvas.restore();
        }
      });
      canvas.restore();
    }
    canvas.restore();

    // Labels for the stack's blocks are drawn with the blocks; the cash-out
    // flag and the label above use the same spring as the source's SWAP.
  }

  void _mark(
    Canvas canvas,
    double w,
    double stageH,
    double rise,
    double ceiling,
    String label,
    Color line,
    Color ink,
    String? fontFamily, {
    required bool bold,
  }) {
    final pinned = rise > ceiling;
    final y = stageH - _base - math.min(rise, ceiling);
    canvas.drawLine(
      Offset(w * 0.72 - 56, y),
      Offset(w - 12, y),
      Paint()
        ..color = line
        ..strokeWidth = 1,
    );
    _label(
      canvas,
      '${pinned ? '↑ ' : ''}$label',
      Offset(w - 12, y - 3),
      11,
      ink,
      fontFamily,
      bold: bold,
      alignRight: true,
    );
  }

  @override
  bool shouldRepaint(covariant _TowerPainter oldDelegate) => false;
}

/// A spring's progress [since] seconds in, running from 0 to 1.
double _springProgress(SpringDescription spring, double since) =>
    since <= 0 ? 0 : SpringSimulation(spring, 0, 1, 0).x(since);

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

void _label(
  Canvas canvas,
  String text,
  Offset at,
  double size,
  Color color,
  String? fontFamily, {
  required bool bold,
  bool alignRight = false,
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
    textDirection: TextDirection.ltr,
  )..layout();
  final dx = alignRight ? -painter.width : 0.0;
  painter.paint(canvas, Offset(at.dx + dx, at.dy - painter.height / 2));
}

/// The round as a tiny tower, rebuilt row by row: a row stands for one or more
/// blocks so any height fits, your cash-out row is blue with a pennant, a
/// missed target is a dashed line, and the top rows topple off at the crash.
/// It replays once when the ticket opens.
class _MiniTower extends StatefulWidget {
  const _MiniTower({required this.miniature});

  final BeuiCrashMiniature miniature;

  @override
  State<_MiniTower> createState() => _MiniTowerState();
}

class _MiniTowerState extends State<_MiniTower>
    with SingleTickerProviderStateMixin {
  static const double _total = 1.6;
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
        painter: _MiniTowerPainter(
          widget.miniature,
          colors,
          _replay.value * _total,
        ),
      ),
    );
  }
}

class _MiniTowerPainter extends CustomPainter {
  _MiniTowerPainter(this.miniature, this.colors, this.seconds);

  final BeuiCrashMiniature miniature;
  final BeuiColors colors;
  final double seconds;

  @override
  void paint(Canvas canvas, Size size) {
    const miniHeight = 48.0;
    final blocks = _blockOf(miniature.crash) + 1;
    final per = (blocks / 10).ceil();
    final rows = (blocks / per).ceil();
    int rowOf(int block) => math.min(rows - 1, block ~/ per);
    final cashedT = miniature.cashedT;
    final cashRow = cashedT == null ? null : rowOf(_blockAt(cashedT));
    final fallen = rows > 1 ? math.min(3, rows - 1) : 0;
    const base = miniHeight - 4;
    double rowY(int r) => base - 4 * (r + 1);
    const cx = 40.0;
    // Rows land over at most 0.5s however tall the tower got.
    final step = math.min(0.05, 0.5 / rows);
    final built = miniature.reduce ? 0.0 : 0.3 + rows * step;
    final lost = miniature.cashed == null;
    const rose = Color(0xFFF43F5E);

    canvas.drawRect(
      Rect.fromLTWH(cx - 16, base, 32, 2),
      Paint()..color = colors.foreground.withValues(alpha: 0.3),
    );
    final target = miniature.target;
    if (target != null) {
      final ty = math
          .max(2, math.min(rowY(_blockOf(target) ~/ per), rowY(rows - 1) - 3))
          .toDouble();
      _dashed(
        canvas,
        Offset(6, ty),
        Offset(size.width - 6, ty),
        Paint()
          ..color = colors.mutedForeground.withValues(alpha: 0.6)
          ..strokeWidth = 1,
      );
    }
    for (var r = 0; r < rows; r++) {
      final w = (_width(r) / 72) * 28;
      final x = cx + _offset(r) * 0.4 - w / 2;
      final topple = r >= rows - fallen;
      // Fallen rows land in a pile beside the tower: the lowest falls first.
      final pile = r - (rows - fallen);
      final delay = miniature.reduce ? 0.0 : 0.3 + r * step;
      final since = seconds - delay;
      final y = rowY(r);
      final rowRect = Rect.fromLTWH(x, y, w, 3);
      final pivot = rowRect.center;
      canvas.save();
      if (topple && !miniature.reduce) {
        final k = _toppleAt(since, pile, y);
        canvas
          ..translate(pivot.dx + k.x, pivot.dy + k.y)
          ..rotate(k.rot * math.pi / 180)
          ..translate(-pivot.dx, -pivot.dy);
        _layer(
          canvas,
          k.alpha,
          () => _row(canvas, rowRect, r == cashRow, true, lost, rose, built),
        );
      } else {
        final landed = miniature.reduce
            ? 1.0
            : _springProgress(_landSpring, since).clamp(0.0, 1.0);
        canvas.translate(0, -4 * (1 - landed));
        _layer(
          canvas,
          landed,
          () => _row(canvas, rowRect, r == cashRow, topple, lost, rose, built),
        );
      }
      canvas.restore();
    }
  }

  /// A toppling row at [since] seconds into its fall: opacity, offset and turn
  /// from the source's keyframes (0, 40%, 50%, 100% of 0.75s, EASE_IN per
  /// segment): it lands, holds, then drops, drifts and turns.
  ({double alpha, double x, double y, double rot}) _toppleAt(
    double since,
    int pile,
    double y,
  ) {
    if (since <= 0) return (alpha: 0, x: 0, y: -4, rot: 0);
    final p = (since / 0.75).clamp(0.0, 1.0);
    double seg(double from, double to, double start, double end) {
      final local = ((p - start) / (end - start)).clamp(0.0, 1.0);
      return from + (to - from) * beuiEaseIn.transform(local);
    }

    final dropY = (_base - 3 - pile * 3.5) - y;
    final sideX = 33 + pile * 2.0;
    final spin = pile.isOdd ? -3.0 : 4.0;
    if (p < 0.4) {
      return (alpha: seg(0, 1, 0, 0.4), x: 0, y: seg(-4, 0, 0, 0.4), rot: 0);
    }
    if (p < 0.5) return (alpha: 1, x: 0, y: 0, rot: 0);
    return (
      alpha: seg(1, 0.7, 0.5, 1),
      x: seg(0, sideX, 0.5, 1),
      y: seg(0, dropY, 0.5, 1),
      rot: seg(0, spin, 0.5, 1),
    );
  }

  void _row(
    Canvas canvas,
    Rect rowRect,
    bool isCash,
    bool topple,
    bool lost,
    Color rose,
    double built,
  ) {
    final fill = isCash
        ? colors.primary
        : topple
        ? (lost ? rose : colors.mutedForeground.withValues(alpha: 0.6))
        : colors.foreground.withValues(alpha: 0.25);
    canvas.drawRRect(
      RRect.fromRectAndRadius(rowRect, const Radius.circular(1)),
      Paint()..color = fill,
    );
    if (isCash) {
      final s = miniature.reduce
          ? 1.0
          : 0.25 + 0.75 * _springProgress(casinoSwapSpring, seconds - built);
      canvas
        ..save()
        ..translate(rowRect.left - 1, rowRect.top + 1.5)
        ..scale(s, 1);
      canvas.drawPath(
        Path()
          ..moveTo(0, 0)
          ..lineTo(-6, -3)
          ..lineTo(-6, 3)
          ..close(),
        Paint()..color = colors.primary,
      );
      canvas.restore();
    }
  }

  void _dashed(Canvas canvas, Offset from, Offset to, Paint paint) {
    final length = (to - from).distance;
    if (length == 0) return;
    final direction = (to - from) / length;
    var travelled = 0.0;
    while (travelled < length) {
      canvas.drawLine(
        from + direction * travelled,
        from + direction * math.min(travelled + 2, length),
        paint,
      );
      travelled += 5;
    }
  }

  @override
  bool shouldRepaint(covariant _MiniTowerPainter oldDelegate) =>
      oldDelegate.seconds != seconds || oldDelegate.miniature != miniature;
}
