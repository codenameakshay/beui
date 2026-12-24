import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/scheduler.dart' show Ticker;
import 'package:flutter/widgets.dart';

import '../../theme/beui_colors.dart';
import '../_random.dart';

/// Accent colours after the theme's primary, as the source's `ACCENTS`.
const _accents = <Color>[
  Color(0xFFF97316),
  Color(0xFFFACC15),
  Color(0xFF22C55E),
  Color(0xFF38BDF8),
  Color(0xFFF43F5E),
];

// Paper physics, tuned per frame at 60 fps and scaled by real frame time, so
// every screen plays the same. See confetti.tsx for the derivation.
const _gravity = 0.22;
const _drag = 0.94;
// Launch speed in px a frame, before `power`.
const _speedMin = 11.0;
const _speedRange = 9.0;
// Pieces leave over this many ms, so the burst blooms instead of one dot.
const _staggerMs = 70.0;
const _fadeMs = 600.0;

/// One piece of paper. Positions are in the host's local pixels.
class _Piece {
  _Piece({
    required this.x,
    required this.y,
    required this.vx,
    required this.vy,
    required this.rotation,
    required this.spin,
    required this.flip,
    required this.flipSpeed,
    required this.sway,
    required this.swaySpeed,
    required this.swayWidth,
    required this.width,
    required this.height,
    required this.round,
    required this.color,
    required this.born,
    required this.life,
  });

  double x;
  double y;
  double vx;
  double vy;
  double rotation;
  final double spin;
  double flip;
  final double flipSpeed;
  double sway;
  final double swaySpeed;
  final double swayWidth;
  final double width;
  final double height;
  final bool round;
  final Color color;

  /// Time in ms, on the frame clock, when the piece leaves.
  final double born;

  /// How long the piece lives after it is thrown, in ms.
  final double life;
}

/// The shared state the painter reads. The host updates it once a frame and
/// notifies, so only the painter repaints; nothing rebuilds per frame.
class _Frame extends ChangeNotifier {
  final List<_Piece> pieces = [];
  double now = 0;

  /// Tells the painter that the pieces moved.
  void touch() => notifyListeners();
}

class _ConfettiPainter extends CustomPainter {
  _ConfettiPainter(this.frame) : super(repaint: frame);

  final _Frame frame;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint();
    for (final piece in frame.pieces) {
      final age = frame.now - piece.born;
      // Not launched yet: keep it, draw nothing.
      if (age < 0) continue;
      final fade = math.min(1.0, (piece.life - age) / _fadeMs);
      canvas.save();
      canvas.translate(piece.x, piece.y);
      canvas.rotate(piece.rotation);
      // Turning about one axis: the piece narrows to an edge and back, which
      // reads as paper tumbling.
      canvas.scale(1, math.cos(piece.flip));
      paint.color = piece.color.withValues(
        alpha: piece.color.a * math.max(0.0, fade),
      );
      if (piece.round) {
        canvas.drawCircle(Offset.zero, piece.width / 2, paint);
      } else {
        canvas.drawRect(
          Rect.fromCenter(
            center: Offset.zero,
            width: piece.width,
            height: piece.height,
          ),
          paint,
        );
      }
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant _ConfettiPainter oldDelegate) =>
      oldDelegate.frame != frame;
}

/// A burst of confetti over its [child]. Call [BeuiConfetti.burst] from any
/// event handler below this widget; there is no controller to hold.
///
/// The pieces are drawn in one portal over the whole host, so nothing clips
/// them, and the portal takes no pointer events, so the page keeps its taps.
/// The ticker runs only while pieces are in the air. With reduced motion
/// nothing is drawn, as in the source.
class BeuiConfetti extends StatefulWidget {
  /// Wraps [child] as the area the confetti flies over.
  const BeuiConfetti({required this.child, this.seed, super.key});

  /// The page or area the confetti falls across.
  final Widget child;

  /// Seeds the random draws, so tests and screenshots repeat exactly. Null
  /// draws a fresh seed.
  final int? seed;

  /// Throws a burst of confetti from [origin] and completes when the last
  /// piece has fallen.
  ///
  /// [origin] is a point in global coordinates; null starts from the centre of
  /// the nearest [BeuiConfetti]. [count] is how many pieces to throw. [colors]
  /// defaults to the theme's primary followed by five accents. [angle] is the
  /// throw in degrees (90 is straight up), [spread] how far it fans out, and
  /// [power] the launch speed (0.5 is a small pop). Completes at once when no
  /// [BeuiConfetti] is above [context] or motion is reduced.
  static Future<void> burst(
    BuildContext context, {
    Offset? origin,
    int count = 80,
    List<Color>? colors,
    double angle = 90,
    double spread = 70,
    double power = 1,
  }) {
    if (MediaQuery.maybeOf(context)?.disableAnimations ?? false) {
      return Future.value();
    }
    final host = context.findAncestorStateOfType<_BeuiConfettiState>();
    if (host == null) return Future.value();
    return host._fire(
      origin: origin,
      count: count,
      colors: colors,
      angle: angle,
      spread: spread,
      power: power,
    );
  }

  @override
  State<BeuiConfetti> createState() => _BeuiConfettiState();
}

class _BeuiConfettiState extends State<BeuiConfetti>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  late final OverlayPortalController _portal;
  late final math.Random _random;
  final LayerLink _link = LayerLink();
  final _Frame _frame = _Frame();
  final List<Completer<void>> _settled = [];
  Size _size = Size.zero;
  double _last = 0;

  @override
  void initState() {
    super.initState();
    _random = widget.seed == null ? beuiRandom() : math.Random(widget.seed);
    _ticker = createTicker(_onTick);
    _portal = OverlayPortalController(debugLabel: 'BeuiConfetti');
  }

  Future<void> _fire({
    required Offset? origin,
    required int count,
    required List<Color>? colors,
    required double angle,
    required double spread,
    required double power,
  }) {
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.hasSize || count <= 0) {
      return Future.value();
    }
    _size = box.size;
    final start = origin == null
        ? box.size.center(Offset.zero)
        : box.globalToLocal(origin);
    final palette =
        colors ?? [BeuiColors.resolve(context).primary, ..._accents];
    // An idle ticker starts again from zero, so its clock must too, before the
    // pieces are stamped with it. The last run's time would hold them back.
    if (!_ticker.isActive) {
      _frame.now = 0;
      _last = 0;
    }
    final now = _frame.now;
    for (var index = 0; index < count; index++) {
      final direction =
          (angle + (_random.nextDouble() - 0.5) * spread) * math.pi / 180;
      final speed = (_speedMin + _random.nextDouble() * _speedRange) * power;
      final width = 5 + _random.nextDouble() * 5;
      _frame.pieces.add(
        _Piece(
          // A few px of scatter, so pieces do not all leave from one pixel.
          x: start.dx + (_random.nextDouble() - 0.5) * 8,
          y: start.dy + (_random.nextDouble() - 0.5) * 8,
          vx: math.cos(direction) * speed,
          vy: -math.sin(direction) * speed,
          rotation: _random.nextDouble() * math.pi * 2,
          spin: (_random.nextDouble() - 0.5) * 0.24,
          flip: _random.nextDouble() * math.pi,
          flipSpeed: 0.06 + _random.nextDouble() * 0.1,
          sway: _random.nextDouble() * math.pi * 2,
          swaySpeed: 0.05 + _random.nextDouble() * 0.06,
          swayWidth: 0.4 + _random.nextDouble() * 0.7,
          width: width,
          height: width * (1.4 + _random.nextDouble() * 0.6),
          round: _random.nextDouble() < 0.25,
          color: palette[index % palette.length],
          born: now + _random.nextDouble() * _staggerMs,
          life: 2400 + _random.nextDouble() * 1000,
        ),
      );
    }
    final settled = Completer<void>();
    _settled.add(settled);
    if (!_ticker.isActive) _ticker.start();
    if (!_portal.isShowing) _portal.show();
    return settled.future;
  }

  void _onTick(Duration elapsed) {
    final now = elapsed.inMicroseconds / 1000;
    // A frame's timestamp can lag the burst a little; never step backwards,
    // and never leap after a stall.
    final step = math.min(math.max(0.0, (now - _last) / (1000 / 60)), 3.0);
    _last = math.max(_last, now);
    _frame.now = now;
    final floor = _size.height + 40;
    _frame.pieces.removeWhere((piece) {
      final age = now - piece.born;
      if (age < 0) return false;
      return age > piece.life || piece.y > floor;
    });
    for (final piece in _frame.pieces) {
      if (now - piece.born < 0) continue;
      final drag = math.pow(_drag, step).toDouble();
      piece.vx *= drag;
      piece.vy = piece.vy * drag + _gravity * step;
      piece.sway += piece.swaySpeed * step;
      piece.x += (piece.vx + math.sin(piece.sway) * piece.swayWidth) * step;
      piece.y += piece.vy * step;
      piece.rotation += piece.spin * step;
      piece.flip += piece.flipSpeed * step;
    }
    _frame.touch();
    if (_frame.pieces.isEmpty) _finish();
  }

  void _finish() {
    _ticker.stop();
    _portal.hide();
    final waiting = List<Completer<void>>.of(_settled);
    _settled.clear();
    for (final completer in waiting) {
      if (!completer.isCompleted) completer.complete();
    }
  }

  /// The pieces, laid over the host: a follower at the host's top left, with a
  /// box of the host's size, so the canvas covers exactly the area and nothing
  /// is clipped.
  Widget _overlay(BuildContext context) {
    return CompositedTransformFollower(
      link: _link,
      showWhenUnlinked: false,
      child: Align(
        alignment: Alignment.topLeft,
        child: IgnorePointer(
          child: SizedBox(
            width: _size.width,
            height: _size.height,
            child: CustomPaint(painter: _ConfettiPainter(_frame)),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return OverlayPortal(
      controller: _portal,
      overlayChildBuilder: _overlay,
      child: CompositedTransformTarget(link: _link, child: widget.child),
    );
  }

  @override
  void dispose() {
    // The portal goes with this element, so only the ticker and the futures
    // need releasing here.
    _ticker.dispose();
    final waiting = List<Completer<void>>.of(_settled);
    _settled.clear();
    for (final completer in waiting) {
      if (!completer.isCompleted) completer.complete();
    }
    _frame.dispose();
    super.dispose();
  }
}
