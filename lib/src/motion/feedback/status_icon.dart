import 'dart:math' as math;

import 'package:flutter/physics.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import '../../locale/beui_locale.dart';
import '../../theme/beui_colors.dart';
import '../../tokens/motion.dart';
import '../_svg_path.dart';
import '_feedback_button.dart';

/// English strings for [BeuiStatusIcon]. Override per instance with `labels`, or
/// app-wide with `BeuiLocaleProvider` under the `statusIcon` namespace.
const beuiStatusIconMessages = <String, String>{
  'idle': 'Idle',
  'syncing': 'Syncing',
  'success': 'Done',
  'warning': 'Needs attention',
  'error': 'Failed',
};

/// The state a [BeuiStatusIcon] shows.
enum BeuiStatusIconStatus {
  /// Nothing happening: a faint ring.
  idle,

  /// Working: an arc that turns and breathes.
  syncing,

  /// Finished: a green filled ring with a tick.
  success,

  /// Needs a look: an amber filled ring with an exclamation mark.
  warning,

  /// Failed: a rose filled ring with a cross.
  error,
}

// Settled colours: the source's emerald-500, amber-500 and rose-500.
const _successColor = Color(0xFF10B981);
const _warningColor = Color(0xFFF59E0B);
const _errorColor = Color(0xFFF43F5E);

// The arc turns like a wheel: syncing spins it up to a steady speed, and when the
// work settles it coasts on with the speed it had and eases to a stop at the top.
const _speed = 420.0; // degrees per second at full spin
const _spinUpS = 0.4;
// Coasting: an ease-out quad starts at twice its average speed, so a coast of
// COAST_S seconds over (speed × COAST_S / 2) degrees leaves at exactly the speed
// the wheel had and slows to rest. The curve is local because its starting slope
// (2) is what makes the hand-off seamless.
const _coastS = 0.42;
const _coastCurve = Cubic(0.5, 1, 0.89, 1);
// Settling is one motion: the ring closes on the source's
// `{ type: "spring", duration: 0.5, bounce: 0 }`, as motion resolves it.
const _closeSpring = SpringDescription(
  mass: 1,
  stiffness: 341.024,
  damping: 36.934,
);
const _arcShort = 0.16;
const _arcLong = 0.62;
const _breathMs = 1400;
const _openMs = 300;
const _outMs = 140;
const _markInMs = 240;
const _markDelayMs = 180;
const _fillDelayMs = 100;

const _arcViewBox = 24.0;

/// One status icon that morphs instead of swapping glyphs. Syncing turns an arc
/// whose length breathes. On success, warning or error the arc carries on from
/// wherever it is and sweeps round to close the ring, the ring fills in that
/// state's colour with a small spring, and a white check, exclamation or cross
/// draws in. Going back to syncing empties it and the arc opens again. Idle is a
/// faint ring.
///
/// Set [decorative] when nearby text already names the status. Otherwise the icon
/// is an image named for its state.
///
/// The spin runs only while the icon is syncing or coasting to a stop, and reduced
/// motion keeps a static indicator: an arc of fixed length, or the settled ring.
class BeuiStatusIcon extends StatefulWidget {
  /// Creates a status icon.
  const BeuiStatusIcon({
    this.status = BeuiStatusIconStatus.idle,
    this.size = 20,
    this.decorative = false,
    this.labels,
    super.key,
  });

  /// The state to show. The icon morphs from one state to the next.
  final BeuiStatusIconStatus status;

  /// Width and height in logical pixels. Default: 20.
  final double size;

  /// Hides the icon from assistive technology, for when nearby text already says
  /// the status. Default: false.
  final bool decorative;

  /// Overrides for any built-in string, for example translations. Keys are
  /// `idle`, `syncing`, `success`, `warning` and `error`.
  final Map<String, String>? labels;

  @override
  State<BeuiStatusIcon> createState() => _BeuiStatusIconState();
}

class _BeuiStatusIconState extends State<BeuiStatusIcon>
    with TickerProviderStateMixin {
  // The arc's angle in degrees, and its length, 0 to 1. Both repaint the arc.
  final ValueNotifier<double> _angle = ValueNotifier(0);
  final ValueNotifier<double> _arcLength = ValueNotifier(_arcShort);

  // Open to the short length from wherever the arc was, then breathe.
  late final AnimationController _open;
  late final AnimationController _breath;
  // The spring that closes the ring when the work settles.
  late final AnimationController _close;

  late final Ticker _ticker;

  Duration _lastTick = Duration.zero;

  bool _spinning = false;
  double _spinElapsed = 0;
  double _speedFrom = 0;
  double _speedNow = 0;

  bool _coasting = false;
  double _coastElapsed = 0;
  double _coastFrom = 0;
  double _coastTo = 0;

  bool _breathing = false;
  double _openFrom = _arcShort;

  // Set in initState: a late initializer would run after the widget has
  // already changed, and so would miss the first change.
  late BeuiStatusIconStatus _seen;
  bool _started = false;
  bool _reduceSeen = false;

  @override
  void initState() {
    super.initState();
    _open =
        AnimationController(
            vsync: this,
            duration: const Duration(milliseconds: _openMs),
          )
          ..addListener(_onOpen)
          ..addStatusListener(_onOpened);
    _breath = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: _breathMs),
    )..addListener(_onBreath);
    _close = AnimationController(vsync: this, value: _arcShort)
      ..addListener(() => _arcLength.value = _close.value);
    _ticker = createTicker(_onTick);
    _seen = widget.status;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduce = MediaQuery.disableAnimationsOf(context);
    final changed = reduce != _reduceSeen;
    _reduceSeen = reduce;
    // The first state is entered here, where the media query can be read, so
    // a icon that mounts already syncing respects reduced motion.
    if (!_started) {
      _started = true;
      _enter(widget.status, reduce: reduce, first: true);
    } else if (changed) {
      // The setting can change while it turns.
      if (reduce) {
        _spinning = false;
        _coasting = false;
        _open.stop();
      }
      _enter(widget.status, reduce: reduce, first: false);
    }
  }

  @override
  void didUpdateWidget(BeuiStatusIcon oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.status != _seen) {
      _seen = widget.status;
      _enter(widget.status, reduce: _reduceSeen, first: false);
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    _open.dispose();
    _breath.dispose();
    _close.dispose();
    _angle.dispose();
    _arcLength.dispose();
    super.dispose();
  }

  // ---- The timelines --------------------------------------------------------

  void _onOpen() {
    if (!_breathing) {
      _arcLength.value =
          _openFrom +
          (_arcShort - _openFrom) * beuiEaseOut.transform(_open.value);
    }
  }

  void _onOpened(AnimationStatus status) {
    if (status == AnimationStatus.completed &&
        widget.status == BeuiStatusIconStatus.syncing &&
        mounted) {
      _breathing = true;
      _breath.repeat(reverse: true);
    }
  }

  void _onBreath() {
    if (_breathing) {
      _arcLength.value =
          _arcShort +
          (_arcLong - _arcShort) * beuiEaseInOut.transform(_breath.value);
    }
  }

  void _onTick(Duration elapsed) {
    var dt =
        (elapsed - _lastTick).inMicroseconds / Duration.microsecondsPerSecond;
    _lastTick = elapsed;
    dt = math.min(dt, 0.05);
    if (_spinning) {
      _spinElapsed += dt;
      final up = beuiEaseOut.transform(math.min(_spinElapsed / _spinUpS, 1));
      _speedNow = _speedFrom + (_speed - _speedFrom) * up;
      _angle.value = _angle.value + _speedNow * dt;
    } else if (_coasting) {
      _coastElapsed += dt;
      final t = math.min(_coastElapsed / _coastS, 1.0);
      _angle.value =
          _coastFrom + (_coastTo - _coastFrom) * _coastCurve.transform(t);
      if (t >= 1) _coasting = false;
    }
    if (!_spinning && !_coasting) _ticker.stop();
  }

  void _startTicker() {
    // A running ticker keeps its clock: zeroing it would make the next frame
    // look as long as the whole spin so far.
    if (_ticker.isActive) return;
    _lastTick = Duration.zero;
    _ticker.start();
  }

  /// Hands the wheel's momentum to a coast that eases it to rest.
  void _coast() {
    final velocity = _spinning ? _speedNow : 0.0;
    _spinning = false;
    if (velocity <= 0) return;
    _coastFrom = _angle.value;
    _coastTo = _angle.value + velocity * _coastS / 2;
    _coastElapsed = 0;
    _coasting = true;
    _startTicker();
  }

  void _enter(
    BeuiStatusIconStatus status, {
    required bool reduce,
    required bool first,
  }) {
    final syncing = status == BeuiStatusIconStatus.syncing;
    final settled =
        status == BeuiStatusIconStatus.success ||
        status == BeuiStatusIconStatus.warning ||
        status == BeuiStatusIconStatus.error;

    if (syncing) {
      _close.stop();
      _breath.stop();
      _breathing = false;
      if (reduce) {
        _arcLength.value = 0.3;
        return;
      }
      // Spin up from whatever speed it has, never from a standing jolt.
      _speedFrom = _spinning ? _speedNow : 0;
      _spinElapsed = 0;
      _spinning = true;
      _coasting = false;
      _startTicker();
      // Coming from a closed ring, the arc first opens to its short length.
      _openFrom = _arcLength.value;
      if (first) {
        _arcLength.value = _arcShort;
        _breathing = true;
        _breath.repeat(reverse: true);
      } else {
        _open.forward(from: 0);
      }
    } else if (settled) {
      _breath.stop();
      _open.stop();
      _breathing = false;
      if (reduce || first) {
        _coast();
        _close.stop();
        _arcLength.value = 1;
        return;
      }
      _coast();
      _close.value = _arcLength.value;
      _close.animateWith(
        SpringSimulation(_closeSpring, _arcLength.value, 1, 0),
      );
    } else {
      _breath.stop();
      _open.stop();
      _breathing = false;
      if (!reduce) _coast();
    }
  }

  // ---- Build ----------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final t = BeuiTranslator.of(
      context,
      'statusIcon',
      beuiStatusIconMessages,
      widget.labels,
    );
    final colors = BeuiColors.resolve(context);
    final reduce = MediaQuery.disableAnimationsOf(context);
    final status = widget.status;
    final syncing = status == BeuiStatusIconStatus.syncing;
    final settled =
        status == BeuiStatusIconStatus.success ||
        status == BeuiStatusIconStatus.warning ||
        status == BeuiStatusIconStatus.error;
    final idle = status == BeuiStatusIconStatus.idle;

    final color = switch (status) {
      BeuiStatusIconStatus.idle => colors.mutedForeground.withValues(
        alpha: 0.45,
      ),
      BeuiStatusIconStatus.syncing => colors.foreground,
      BeuiStatusIconStatus.success => _successColor,
      BeuiStatusIconStatus.warning => _warningColor,
      BeuiStatusIconStatus.error => _errorColor,
    };
    final key = switch (status) {
      BeuiStatusIconStatus.idle => 'idle',
      BeuiStatusIconStatus.syncing => 'syncing',
      BeuiStatusIconStatus.success => 'success',
      BeuiStatusIconStatus.warning => 'warning',
      BeuiStatusIconStatus.error => 'error',
    };

    // Every part takes the colour from the transition, so a state change eases
    // its colour over 200ms, as the source's transition-colors does.
    final icon = _ColorTransition(
      color: color,
      builder: (color) => SizedBox(
        width: widget.size,
        height: widget.size,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            // The arc: turns as a whole and breathes in length.
            FeedbackAnimatedValue(
              value: syncing || settled ? 1 : 0,
              duration: const Duration(milliseconds: _outMs),
              builder: (context, arcOpacity) => AnimatedBuilder(
                animation: Listenable.merge([_angle, _arcLength]),
                builder: (context, _) => CustomPaint(
                  size: Size.square(widget.size),
                  painter: _ArcPainter(
                    color: colors.foreground,
                    angle: _angle.value,
                    length: _arcLength.value,
                    opacity: arcOpacity.clamp(0.0, 1.0),
                    tint: color,
                  ),
                ),
              ),
            ),
            // Idle: a faint ring.
            FeedbackAnimatedValue(
              value: idle ? 0.9 : 0,
              duration: const Duration(milliseconds: _outMs),
              builder: (context, ringOpacity) => FeedbackStrokes(
                size: widget.size,
                color: color.withValues(
                  alpha: color.a * ringOpacity.clamp(0.0, 1.0),
                ),
                strokeWidth: 2,
                viewBox: _arcViewBox,
                paths: [
                  Path()..addOval(
                    Rect.fromCircle(center: const Offset(12, 12), radius: 9.5),
                  ),
                ],
              ),
            ),
            // The fill: pops in once the ring has closed.
            FeedbackDelayedValue<double>(
              value: settled ? 1 : 0,
              delay: settled && !reduce
                  ? const Duration(milliseconds: _fillDelayMs)
                  : Duration.zero,
              builder: (context, fill) => FeedbackSpring(
                value: fill,
                motion: beuiSpringSwap,
                fades: true,
                builder: (context, p) => Opacity(
                  opacity: p.clamp(0.0, 1.0),
                  child: Transform.scale(
                    scale: reduce ? 1 : 0.6 + 0.4 * p.clamp(0.0, 1.0),
                    child: CustomPaint(
                      size: Size.square(widget.size),
                      painter: _DiskPainter(color: color, radius: 10.5),
                    ),
                  ),
                ),
              ),
            ),
            // The marks, white on the fill. Each draws while its state shows.
            _Mark(
              shown: status == BeuiStatusIconStatus.success,
              reduce: reduce,
              size: widget.size,
              strokeWidth: 2.2,
              path: beuiSvgPath('M7.8 12.3l2.8 2.8 5.6-5.8'),
            ),
            _Mark(
              shown: status == BeuiStatusIconStatus.warning,
              reduce: reduce,
              size: widget.size,
              strokeWidth: 2.2,
              path: beuiSvgPath('M12 7.4v5.2'),
            ),
            _Mark(
              shown: status == BeuiStatusIconStatus.warning,
              reduce: reduce,
              size: widget.size,
              strokeWidth: 2.6,
              path: beuiSvgPath('M12 16.3v.01'),
            ),
            _Mark(
              shown: status == BeuiStatusIconStatus.error,
              reduce: reduce,
              size: widget.size,
              strokeWidth: 2.2,
              path: beuiSvgPath('M9.2 9.2l5.6 5.6M14.8 9.2l-5.6 5.6'),
            ),
          ],
        ),
      ),
    );

    final frame = SizedBox(
      width: widget.size,
      height: widget.size,
      child: icon,
    );
    if (widget.decorative) {
      return ExcludeSemantics(child: frame);
    }
    return Semantics(
      label: t(key),
      image: true,
      child: ExcludeSemantics(child: frame),
    );
  }
}

/// The source's transition-colors: when [color] changes, the colour eases from
/// where it was over 200ms, on Tailwind's default ease.
class _ColorTransition extends StatefulWidget {
  const _ColorTransition({required this.color, required this.builder});

  final Color color;
  final Widget Function(Color color) builder;

  @override
  State<_ColorTransition> createState() => _ColorTransitionState();
}

class _ColorTransitionState extends State<_ColorTransition>
    with SingleTickerProviderStateMixin {
  // Built at mount, so disposing before any change is safe.
  late final AnimationController _controller;
  late Color _from;
  late Color _to;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 200),
      value: 1,
    );
    _from = widget.color;
    _to = widget.color;
  }

  @override
  void didUpdateWidget(_ColorTransition oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.color == _to) return;
    _from = _current;
    _to = widget.color;
    _controller.forward(from: 0);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Color get _current => Color.lerp(
    _from,
    _to,
    const Cubic(0.4, 0, 0.2, 1).transform(_controller.value),
  )!;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) => widget.builder(_current),
    );
  }
}

/// A filled disc about the centre of the 24-unit box.
class _DiskPainter extends CustomPainter {
  _DiskPainter({required this.color, required this.radius});

  final Color color;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / _arcViewBox);
    canvas.drawCircle(
      const Offset(12, 12),
      radius,
      Paint()
        ..color = color
        ..style = PaintingStyle.fill
        ..isAntiAlias = true,
    );
  }

  @override
  bool shouldRepaint(_DiskPainter old) =>
      old.color != color || old.radius != radius;
}

class _ArcPainter extends CustomPainter {
  _ArcPainter({
    required this.color,
    required this.angle,
    required this.length,
    required this.opacity,
    required this.tint,
  });

  final Color color;
  final double angle;
  final double length;
  final double opacity;
  final Color tint;

  @override
  void paint(Canvas canvas, Size size) {
    if (opacity <= 0 || length <= 0) return;
    canvas.scale(size.width / _arcViewBox);
    canvas.translate(12, 12);
    canvas.rotate(angle * math.pi / 180);
    canvas.translate(-12, -12);
    // The ring starts at the top and runs clockwise, as the rotated svg does.
    final ring = Path()
      ..addArc(
        Rect.fromCircle(center: const Offset(12, 12), radius: 9.5),
        -math.pi / 2,
        2 * math.pi,
      );
    canvas.drawPath(
      feedbackPathRange(ring, 0, length),
      Paint()
        ..color = tint.withValues(alpha: tint.a * opacity)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round
        ..isAntiAlias = true,
    );
  }

  @override
  bool shouldRepaint(_ArcPainter old) =>
      old.angle != angle ||
      old.length != length ||
      old.opacity != opacity ||
      old.tint != tint ||
      old.color != color;
}

/// One white mark that draws in while its state shows and fades when it leaves.
class _Mark extends StatelessWidget {
  const _Mark({
    required this.shown,
    required this.reduce,
    required this.size,
    required this.strokeWidth,
    required this.path,
  });

  final bool shown;
  final bool reduce;
  final double size;
  final double strokeWidth;
  final Path path;

  @override
  Widget build(BuildContext context) {
    return FeedbackAnimatedValue(
      value: shown ? 1 : 0,
      duration: Duration(milliseconds: shown ? _markInMs : _outMs),
      delay: shown ? const Duration(milliseconds: _markDelayMs) : Duration.zero,
      builder: (context, v) {
        final p = v.clamp(0.0, 1.0);
        return FeedbackStrokes(
          size: size,
          color: const Color(0xFFFFFFFF),
          strokeWidth: strokeWidth,
          viewBox: _arcViewBox,
          paths: [feedbackPathRange(path, 0, reduce ? (shown ? 1 : 0) : p)],
        );
      },
    );
  }
}
