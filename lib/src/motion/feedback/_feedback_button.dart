/// Shared pieces for the feedback buttons: the press, focus, hover and
/// semantics shell, the timing helpers their timelines are cut from, and the
/// stroke icon they draw with.
///
/// Package-internal. Not exported from `lib/beui.dart`.
library;

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../tokens/motion.dart';
import '../_engine.dart';
import '../_focus_ring.dart';
import '../_focusable_detector.dart';

/// What a [FeedbackButtonShell]'s child can read about pointer and focus.
@immutable
class FeedbackButtonState {
  /// Creates a snapshot of pointer and focus state.
  const FeedbackButtonState({
    required this.hovered,
    required this.focused,
    required this.pressed,
  });

  /// Whether a mouse pointer is over an enabled button.
  final bool hovered;

  /// Whether keyboard focus is showing on the button.
  final bool focused;

  /// Whether a pointer is down on an enabled button.
  final bool pressed;
}

/// The press, focus, hover and semantics shell shared by the feedback buttons.
///
/// Pressing squishes the child to [pressScale] on `SPRING_PRESS` (held at 1 under
/// reduced motion or when [pressScale] is null). Enter and Space activate it, a
/// focus ring is drawn outside layout, and the node reads as a button with
/// [label], optionally [toggled]. Disabled dims to half opacity and takes no
/// input.
class FeedbackButtonShell extends StatefulWidget {
  /// Creates a shell around the widget that [builder] returns.
  const FeedbackButtonShell({
    required this.label,
    required this.builder,
    this.onActivate,
    this.enabled = true,
    this.toggled,
    this.pressScale,
    this.focusRadius = const BorderRadius.all(Radius.circular(999)),
    this.focusNode,
    this.onFocusChange,
    this.onHoverChange,
    super.key,
  });

  /// The accessible name.
  final String label;

  /// Builds the visual, given the pointer and focus state.
  final Widget Function(BuildContext context, FeedbackButtonState state)
  builder;

  /// Runs when the button is pressed, tapped, or activated from the keyboard.
  final VoidCallback? onActivate;

  /// Whether the button takes input. Disabled dims and ignores everything.
  final bool enabled;

  /// The pressed state of a toggle button, or null for a plain button.
  final bool? toggled;

  /// Scale while pressed, or null for no press squish.
  final double? pressScale;

  /// The corner radius of the focus ring.
  final BorderRadius focusRadius;

  /// The focus node to use, so a parent can move focus here. Null uses one the
  /// shell makes itself.
  final FocusNode? focusNode;

  /// Called when keyboard focus arrives on or leaves the button.
  final ValueChanged<bool>? onFocusChange;

  /// Called when a mouse pointer enters or leaves the button.
  final ValueChanged<bool>? onHoverChange;

  @override
  State<FeedbackButtonShell> createState() => _FeedbackButtonShellState();
}

class _FeedbackButtonShellState extends State<FeedbackButtonShell> {
  bool _pressed = false;
  bool _focused = false;
  bool _hasFocus = false;
  bool _hovered = false;

  void _activate() {
    if (!widget.enabled) return;
    widget.onActivate?.call();
  }

  void _release() {
    if (_pressed) setState(() => _pressed = false);
  }

  @override
  Widget build(BuildContext context) {
    final reduce = MediaQuery.disableAnimationsOf(context);
    final enabled = widget.enabled;
    final pressScale = widget.pressScale;
    final pressTarget = (_pressed && enabled && !reduce && pressScale != null)
        ? pressScale
        : 1.0;
    final state = FeedbackButtonState(
      hovered: _hovered && enabled,
      focused: _focused,
      pressed: _pressed && enabled,
    );

    final control = Listener(
      onPointerDown: (_) {
        if (enabled) setState(() => _pressed = true);
      },
      onPointerUp: (_) => _release(),
      onPointerCancel: (_) => _release(),
      child: BeuiFocusableDetector(
        enabled: enabled,
        focusNode: widget.focusNode,
        onFocusChange: (value) {
          setState(() => _hasFocus = value);
          widget.onFocusChange?.call(value);
        },
        mouseCursor: enabled
            ? SystemMouseCursors.click
            : SystemMouseCursors.forbidden,
        shortcuts: const <ShortcutActivator, Intent>{
          SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
          SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
        },
        actions: <Type, Action<Intent>>{
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              _activate();
              return null;
            },
          ),
        },
        onShowFocusHighlight: (value) => setState(() => _focused = value),
        onShowHoverHighlight: (value) {
          setState(() => _hovered = value);
          widget.onHoverChange?.call(value);
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          // The Semantics above already describes the button.
          excludeFromSemantics: true,
          onTap: enabled ? _activate : null,
          child: SingleMotionBuilder(
            value: pressTarget,
            motion: beuiSpringPress,
            builder: (context, scale, child) =>
                Transform.scale(scale: scale, child: child),
            child: Opacity(
              opacity: enabled ? 1 : 0.5,
              child: BeuiFocusRing(
                focused: _focused,
                borderRadius: widget.focusRadius,
                child: widget.builder(context, state),
              ),
            ),
          ),
        ),
      ),
    );

    return Semantics(
      button: true,
      enabled: enabled,
      label: widget.label,
      toggled: widget.toggled,
      // The detector's own focus node is excluded with the rest below.
      focusable: enabled,
      focused: _hasFocus,
      excludeSemantics: true,
      onTap: enabled ? _activate : null,
      child: control,
    );
  }
}

/// Moves a number to [value] on [motion]. Reduced motion puts it there at once,
/// or fades it there when [fades] says the number is an opacity.
///
/// Not `motionFor` with a movement: that answers with `NoMotion`, which holds a
/// builder at the value it started on, so a change would never show.
class FeedbackSpring extends StatelessWidget {
  /// Creates a number that springs to [value].
  const FeedbackSpring({
    required this.value,
    required this.motion,
    required this.builder,
    this.fades = false,
    super.key,
  });

  /// The value to reach.
  final double value;

  /// How it gets there when motion is not reduced.
  final Motion motion;

  /// Whether reduced motion keeps a short fade.
  final bool fades;

  /// Builds the child from the value reached so far.
  final Widget Function(BuildContext context, double value) builder;

  @override
  Widget build(BuildContext context) {
    final reduce = MediaQuery.disableAnimationsOf(context);
    if (reduce && !fades) return builder(context, value);
    return SingleMotionBuilder(
      value: value,
      motion: reduce
          ? const CurvedMotion(Duration(milliseconds: 160), beuiEaseOut)
          : motion,
      builder: (context, shown, _) => builder(context, shown),
    );
  }
}

/// Holds [value] back by [delay] before it reaches [builder], so a spring (or any
/// [value]-driven child) can start late without a tween of its own. A value that
/// is set at first build is shown at once.
class FeedbackDelayedValue<T> extends StatefulWidget {
  /// Creates a delayed value.
  const FeedbackDelayedValue({
    required this.value,
    required this.delay,
    required this.builder,
    this.from,
    super.key,
  });

  /// The value to reach.
  final T value;

  /// What to show at first build, on the way to [value]. Null shows [value] at
  /// once.
  final T? from;

  /// How long to wait before a new [value] is passed on. Zero passes it on at
  /// once.
  final Duration delay;

  /// Builds the child from the value that has been passed on so far.
  final Widget Function(BuildContext context, T value) builder;

  @override
  State<FeedbackDelayedValue<T>> createState() =>
      _FeedbackDelayedValueState<T>();
}

class _FeedbackDelayedValueState<T> extends State<FeedbackDelayedValue<T>> {
  late T _shown = widget.from ?? widget.value;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    if (_shown != widget.value) _passOn();
  }

  void _passOn() {
    final next = widget.value;
    _timer = Timer(widget.delay, () {
      _timer = null;
      if (mounted) setState(() => _shown = next);
    });
  }

  @override
  void didUpdateWidget(FeedbackDelayedValue<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.value == widget.value && oldWidget.delay == widget.delay) {
      return;
    }
    _timer?.cancel();
    _timer = null;
    if (widget.delay == Duration.zero) {
      _shown = widget.value;
      return;
    }
    _passOn();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _shown);
}

/// Eases a number to [value] over [duration] with [curve], starting [delay] after
/// each change. Every change runs from the value it has reached, so a change
/// mid-way never jumps. The first value is shown without animating.
///
/// Pass [Duration.zero] to jump, as reduced motion does.
class FeedbackAnimatedValue extends StatefulWidget {
  /// Creates an eased value.
  const FeedbackAnimatedValue({
    required this.value,
    required this.builder,
    this.duration = const Duration(milliseconds: 160),
    this.curve = beuiEaseOut,
    this.delay = Duration.zero,
    super.key,
  });

  /// The value to ease to.
  final double value;

  /// How long each change takes.
  final Duration duration;

  /// The curve each change follows.
  final Curve curve;

  /// How long to wait after a change before it starts.
  final Duration delay;

  /// Builds the child from the eased value.
  final Widget Function(BuildContext context, double value) builder;

  @override
  State<FeedbackAnimatedValue> createState() => _FeedbackAnimatedValueState();
}

class _FeedbackAnimatedValueState extends State<FeedbackAnimatedValue>
    with SingleTickerProviderStateMixin {
  // Unbounded, so values such as a percentage or a count can be eased to.
  late final AnimationController _controller;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    // Unbounded, so values such as a percentage or a count can be eased to.
    _controller = AnimationController.unbounded(
      vsync: this,
      value: widget.value,
    );
  }

  @override
  void didUpdateWidget(FeedbackAnimatedValue oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.value == widget.value && oldWidget.delay == widget.delay) {
      return;
    }
    _timer?.cancel();
    _timer = null;
    if (widget.delay == Duration.zero) {
      _run();
    } else {
      _timer = Timer(widget.delay, _run);
    }
  }

  void _run() {
    _timer = null;
    if (!mounted) return;
    unawaited(
      _controller.animateTo(
        widget.value,
        duration: widget.duration,
        curve: widget.curve,
      ),
    );
  }

  @override
  void dispose() {
    _timer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) => widget.builder(context, _controller.value),
    );
  }
}

/// Fades its child in or out, [delay]ed. A child that is [shown] at first build
/// does not animate in.
class FeedbackFade extends StatelessWidget {
  /// Creates a delayed fade.
  const FeedbackFade({
    required this.shown,
    required this.child,
    this.delay = Duration.zero,
    this.duration = const Duration(milliseconds: 160),
    super.key,
  });

  /// Whether the child is visible.
  final bool shown;

  /// The child to fade.
  final Widget child;

  /// How long to wait before the fade starts.
  final Duration delay;

  /// How long the fade takes.
  final Duration duration;

  @override
  Widget build(BuildContext context) {
    return FeedbackAnimatedValue(
      value: shown ? 1 : 0,
      delay: delay,
      duration: duration,
      builder: (context, value) =>
          Opacity(opacity: value.clamp(0.0, 1.0), child: child),
    );
  }
}

/// The value at [progress] (0 to 1) of a keyframe track through [values], as
/// Framer's keyframe arrays. Keyframes are spaced evenly unless [times] gives
/// their stops. Each segment eases with its own curve from [curves]; a single
/// curve applies to every segment.
double feedbackKeyframe(
  double progress,
  List<double> values, {
  List<double>? times,
  List<Curve> curves = const [Curves.linear],
}) {
  final last = values.length - 1;
  final p = progress.clamp(0.0, 1.0);
  for (var i = 0; i < last; i++) {
    final from = times?[i] ?? i / last;
    final to = times?[i + 1] ?? (i + 1) / last;
    if (p <= to || i == last - 1) {
      final span = to - from;
      final local = span <= 0 ? 1.0 : ((p - from) / span).clamp(0.0, 1.0);
      final curve = curves[i < curves.length ? i : curves.length - 1];
      return values[i] + (values[i + 1] - values[i]) * curve.transform(local);
    }
  }
  return values.last;
}

/// Seconds elapsed on [controller], for timelines that are cut into windows.
double feedbackSeconds(AnimationController controller) {
  final total = controller.duration?.inMicroseconds ?? 0;
  return controller.value * total / Duration.microsecondsPerSecond;
}

/// The 0 to 1 progress of [seconds] through the window [begin] to [end], shaped
/// by [curve]. Before the window it is 0, after it is 1.
double feedbackWindow(
  double seconds,
  double begin,
  double end, [
  Curve curve = Curves.linear,
]) {
  if (end <= begin) return seconds >= begin ? 1 : 0;
  return curve.transform(((seconds - begin) / (end - begin)).clamp(0.0, 1.0));
}

/// The part of [path] between [start] and [end] (0 to 1 of its length), as a new
/// path. This is an SVG `pathLength` and `pathOffset` pair: the dash that draws
/// in or slides along. Both ends are clamped, so an empty range gives an empty
/// path.
Path feedbackPathRange(Path path, double start, double end) {
  final from = start.clamp(0.0, 1.0);
  final to = end.clamp(0.0, 1.0);
  final out = Path();
  if (to <= from) return out;
  for (final metric in path.computeMetrics()) {
    out.addPath(
      metric.extractPath(metric.length * from, metric.length * to),
      Offset.zero,
    );
  }
  return out;
}

/// Strokes [paths] in a square [size] box, scaled from a [viewBox] square of
/// design units, with round caps and joins. Use it for the icons that move their
/// parts on their own.
class FeedbackStrokes extends StatelessWidget {
  /// Creates a stroke icon.
  const FeedbackStrokes({
    required this.size,
    required this.color,
    required this.strokeWidth,
    required this.paths,
    this.viewBox = 24,
    super.key,
  });

  /// Width and height in logical pixels.
  final double size;

  /// Stroke colour.
  final Color color;

  /// Stroke width, in [viewBox] units.
  final double strokeWidth;

  /// The paths to stroke, in [viewBox] units.
  final List<Path> paths;

  /// The side of the square the [paths] are drawn in. Defaults to 24.
  final double viewBox;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size.square(size),
      painter: _FeedbackStrokesPainter(
        paths: paths,
        color: color,
        strokeWidth: strokeWidth,
        viewBox: viewBox,
      ),
    );
  }
}

class _FeedbackStrokesPainter extends CustomPainter {
  _FeedbackStrokesPainter({
    required this.paths,
    required this.color,
    required this.strokeWidth,
    required this.viewBox,
  });

  final List<Path> paths;
  final Color color;
  final double strokeWidth;
  final double viewBox;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / viewBox);
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..isAntiAlias = true;
    for (final path in paths) {
      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(_FeedbackStrokesPainter old) =>
      old.paths != paths ||
      old.color != color ||
      old.strokeWidth != strokeWidth ||
      old.viewBox != viewBox;
}
