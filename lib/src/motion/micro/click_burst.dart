import 'dart:math' as math;

import 'package:flutter/scheduler.dart' show Ticker;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../theme/beui_colors.dart';
import '../../tokens/motion.dart';
import '../_svg_path.dart';
import '../_random.dart';

/// Where a [BeuiClickBurst] starts its pieces.
enum BeuiBurstOrigin {
  /// From the point that was clicked. Keyboard activations use the centre.
  pointer,

  /// Always from the centre of the child.
  center,
}

/// A four-point star with concave sides, drawn in a 24 box, as the source.
const _starD =
    'M12 0C12.6 7.4 16.6 11.4 24 12C16.6 12.6 12.6 16.6 12 24C11.4 16.6 7.4 12.6 0 12C7.4 11.4 11.4 7.4 12 0Z';

/// The burst's lifetime in ms: its slowest piece has finished by then.
const _lifetimeMs = 760.0;

/// How far the pointer may move between down and up and still count as a click.
const _clickSlop = 8.0;

/// One piece of a burst, relative to where the burst started.
class _BurstPiece {
  const _BurstPiece({
    required this.x,
    required this.y,
    required this.star,
    required this.size,
    required this.spin,
    required this.color,
    required this.delay,
  });

  final double x;
  final double y;
  final bool star;
  final double size;

  /// Total turn over the flight, in degrees.
  final double spin;
  final Color color;

  /// Seconds before this piece leaves.
  final double delay;
}

class _Burst {
  _Burst(this.start, this.origin, this.pieces);

  /// Frame time in ms when the burst was thrown.
  final double start;
  final Offset origin;
  final List<_BurstPiece> pieces;
}

class _BurstFrame extends ChangeNotifier {
  final List<_Burst> bursts = [];
  double now = 0;

  /// Tells the painter that the bursts moved.
  void touch() => notifyListeners();
}

final Path _starPath = beuiSvgPath(_starD);

class _BurstPainter extends CustomPainter {
  _BurstPainter(this.frame) : super(repaint: frame);

  final _BurstFrame frame;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint();
    for (final burst in frame.bursts) {
      final elapsed = frame.now - burst.start;
      for (final piece in burst.pieces) {
        final t = elapsed / 1000 - piece.delay;
        if (t < 0) continue;
        // Position and spin run once on the source's ease-out over 0.6s.
        final position = beuiEaseOut.transform(math.min(t / 0.6, 1));
        // Scale and opacity are two keyframes, each 0.3s on the same curve:
        // swell and fade in, then shrink and fade out.
        final double scale;
        final double opacity;
        if (t < 0.3) {
          final q = beuiEaseOut.transform(t / 0.3);
          scale = 0.4 + 0.6 * q;
          opacity = q;
        } else if (t < 0.6) {
          final q = beuiEaseOut.transform((t - 0.3) / 0.3);
          scale = 1 - 0.5 * q;
          opacity = 1 - q;
        } else {
          scale = 0.5;
          opacity = 0;
        }
        if (opacity <= 0) continue;
        canvas.save();
        canvas.translate(
          burst.origin.dx + piece.x * position,
          burst.origin.dy + piece.y * position,
        );
        canvas.rotate(piece.spin * position * math.pi / 180);
        canvas.scale(scale);
        paint.color = piece.color.withValues(alpha: piece.color.a * opacity);
        if (piece.star) {
          canvas.translate(-piece.size / 2, -piece.size / 2);
          canvas.scale(piece.size / 24);
          canvas.drawPath(_starPath, paint);
        } else {
          canvas.drawCircle(Offset.zero, piece.size / 2, paint);
        }
        canvas.restore();
      }
    }
  }

  @override
  bool shouldRepaint(covariant _BurstPainter oldDelegate) =>
      oldDelegate.frame != frame;
}

/// Wraps [child] and throws a small burst of stars and dots when it is clicked:
/// a moment of delight on a check, a like or a save.
///
/// The child keeps its own behaviour; the listener only watches the pointer.
/// The burst is drawn over the child and takes no pointer events. A keyboard
/// activation inside the child bursts from its centre. Nothing is drawn with
/// reduced motion.
class BeuiClickBurst extends StatefulWidget {
  /// Wraps [child] as the element the burst starts from.
  const BeuiClickBurst({
    required this.child,
    this.enabled = true,
    this.origin = BeuiBurstOrigin.pointer,
    this.count = 12,
    this.spread = 34,
    this.colors,
    this.seed,
    super.key,
  });

  /// The element to burst from: a checkbox, a button, a card. Its own clicks
  /// still work.
  final Widget child;

  /// Whether a click bursts right now, e.g. only when a task is being checked
  /// and not unchecked. Default: true.
  final bool enabled;

  /// Where the burst starts. Default: [BeuiBurstOrigin.pointer].
  final BeuiBurstOrigin origin;

  /// How many pieces fly out. Default: 12.
  final int count;

  /// How far the pieces fly, in logical pixels. Default: 34.
  final double spread;

  /// Piece colours. Null uses green, amber, sky and the theme's primary.
  final List<Color>? colors;

  /// Seeds the random draws, so tests and screenshots repeat exactly.
  final int? seed;

  @override
  State<BeuiClickBurst> createState() => _BeuiClickBurstState();
}

class _BeuiClickBurstState extends State<BeuiClickBurst>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  late final _BurstFrame _frame;
  late final math.Random _random;
  Offset? _downAt;

  @override
  void initState() {
    super.initState();
    _random = widget.seed == null ? beuiRandom() : math.Random(widget.seed);
    _frame = _BurstFrame();
    _ticker = createTicker(_onTick);
    HardwareKeyboard.instance.addHandler(_onKey);
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_onKey);
    _ticker.dispose();
    _frame.dispose();
    super.dispose();
  }

  void _onTick(Duration elapsed) {
    _frame.now = elapsed.inMicroseconds / 1000;
    _frame.bursts.removeWhere((b) => _frame.now - b.start > _lifetimeMs);
    _frame.touch();
    if (_frame.bursts.isEmpty) _ticker.stop();
  }

  /// A keyboard activation inside this widget is a click from the centre. The
  /// key is not consumed, so the child still acts on it.
  bool _onKey(KeyEvent event) {
    if (event is KeyDownEvent &&
        (event.logicalKey == LogicalKeyboardKey.enter ||
            event.logicalKey == LogicalKeyboardKey.space) &&
        _focusWithin()) {
      final box = context.findRenderObject();
      if (box is RenderBox && box.hasSize) {
        _fire(box.size.center(Offset.zero));
      }
    }
    return false;
  }

  bool _focusWithin() {
    final focused = FocusManager.instance.primaryFocus?.context;
    if (focused == null) return false;
    final self = context as Element;
    if (identical(focused, self)) return true;
    var inside = false;
    focused.visitAncestorElements((element) {
      if (identical(element, self)) {
        inside = true;
        return false;
      }
      return true;
    });
    return inside;
  }

  void _fire(Offset at) {
    if (!widget.enabled) return;
    if (MediaQuery.maybeOf(context)?.disableAnimations ?? false) return;
    final colors =
        widget.colors ??
        [
          const Color(0xFF10B981),
          const Color(0xFFF59E0B),
          const Color(0xFF38BDF8),
          BeuiColors.resolve(context).primary,
        ];
    final pieces = List<_BurstPiece>.generate(widget.count, (index) {
      // Even angles with a little jitter, so the burst is round, not mechanical.
      final angle =
          (index / widget.count) * math.pi * 2 +
          (_random.nextDouble() - 0.5) * 0.5;
      final distance = widget.spread * (0.55 + _random.nextDouble() * 0.55);
      final star = index % 3 != 2;
      final size = star
          ? 7 + _random.nextDouble() * 4
          : 3 + _random.nextDouble() * 1.5;
      return _BurstPiece(
        x: math.cos(angle) * distance,
        y: math.sin(angle) * distance,
        star: star,
        size: size,
        spin: (_random.nextDouble() - 0.5) * 160,
        color: colors[index % colors.length],
        delay: _random.nextDouble() * 0.06,
      );
    });
    // An idle ticker restarts its clock at zero, so a new burst starts there.
    if (!_ticker.isActive) _frame.now = 0;
    _frame.bursts.add(_Burst(_frame.now, at, pieces));
    if (!_ticker.isActive) _ticker.start();
    _frame.touch();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Listener(
          onPointerDown: (event) => _downAt = event.localPosition,
          onPointerUp: (event) {
            final down = _downAt;
            _downAt = null;
            if (down == null) return;
            if ((event.localPosition - down).distance > _clickSlop) return;
            _fire(
              widget.origin == BeuiBurstOrigin.center
                  ? (context.findRenderObject()! as RenderBox).size.center(
                      Offset.zero,
                    )
                  : event.localPosition,
            );
          },
          onPointerCancel: (_) => _downAt = null,
          child: widget.child,
        ),
        Positioned.fill(
          child: IgnorePointer(
            child: CustomPaint(painter: _BurstPainter(_frame)),
          ),
        ),
      ],
    );
  }
}
