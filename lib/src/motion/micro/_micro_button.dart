/// Shared shell and motion helpers for the micro-interaction buttons.
///
/// Package-internal. Not exported from `lib/beui.dart`.
///
/// Every button in this folder has the same outer behaviour, so
/// [MicroPressable] owns it: a spring press, a keyboard focus ring that never
/// moves the content, a hit area of at least 44px, and one button semantics
/// node. The helpers below cover what the buttons share: [MicroTween] (a value
/// that springs or eases to a target and can jump and replay), [MicroSwitch]
/// (one face leaves while the next enters), [MicroMorphWidth] (a box that
/// springs to the width of its content) and [MicroGlyph] (a 24-unit glyph).
library;

import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../tokens/motion.dart';
import '../_engine.dart';
import '../_focus_ring.dart';
import '../_hit_target.dart';

/// Faces that leave: 120ms, ease-out, the same curve as entrances.
const microExit = CurvedMotion(Duration(milliseconds: 120), beuiEaseOut);

/// Opacity-only fade used where a spring would move. Reduced motion keeps it.
const microFade = CurvedMotion(Duration(milliseconds: 120), beuiEaseOut);

/// Lucide's heart, sampled to a closed polygon in 24-unit space. The fill sits
/// under the Lucide outline, so the two only need to agree at the edge.
final List<Offset> microHeartPoints = [
  const Offset(12, 20.5),
  ..._cubic(
    const Offset(12, 20.5),
    const Offset(12, 20.5),
    const Offset(3, 15),
    const Offset(3, 8.5),
  ),
  ..._cubic(
    const Offset(3, 8.5),
    const Offset(3, 5.5),
    const Offset(5.2, 3.5),
    const Offset(7.8, 3.5),
  ),
  ..._cubic(
    const Offset(7.8, 3.5),
    const Offset(9.6, 3.5),
    const Offset(11.2, 4.5),
    const Offset(12, 6),
  ),
  ..._cubic(
    const Offset(12, 6),
    const Offset(12.8, 4.5),
    const Offset(14.4, 3.5),
    const Offset(16.2, 3.5),
  ),
  ..._cubic(
    const Offset(16.2, 3.5),
    const Offset(18.8, 3.5),
    const Offset(21, 5.5),
    const Offset(21, 8.5),
  ),
  ..._cubic(
    const Offset(21, 8.5),
    const Offset(21, 15),
    const Offset(12, 20.5),
    const Offset(12, 20.5),
  ),
];

/// Lucide's star as a ten-point polygon in 24-unit space.
final List<Offset> microStarPoints = [
  for (var i = 0; i < 10; i++)
    Offset(
      12 + (i.isEven ? 10.0 : 4.6) * math.cos(-math.pi / 2 + i * math.pi / 5),
      12.3 + (i.isEven ? 10.0 : 4.6) * math.sin(-math.pi / 2 + i * math.pi / 5),
    ),
];

/// Lucide's arrow-big-up as a polygon in 24-unit space.
const microArrowPoints = [
  Offset(9, 18),
  Offset(9, 12),
  Offset(5, 12),
  Offset(12, 5),
  Offset(19, 12),
  Offset(15, 12),
  Offset(15, 18),
  Offset(14, 19),
  Offset(10, 19),
];

/// The bookmark ribbon in 24-unit space, with its corners as straight edges.
const microRibbonPoints = [
  Offset(7, 3.5),
  Offset(17, 3.5),
  Offset(18.5, 5),
  Offset(18.5, 20.5),
  Offset(12, 16.5),
  Offset(5.5, 20.5),
  Offset(5.5, 5),
];

/// The check mark used by the confirm states, in 24-unit space.
const microCheckPoints = [
  Offset(4.5, 12.5),
  Offset(9.5, 17.5),
  Offset(19.5, 7),
];

/// Samples a cubic Bézier into [steps] points, excluding the start point.
List<Offset> _cubic(
  Offset p0,
  Offset p1,
  Offset p2,
  Offset p3, {
  int steps = 8,
}) {
  return [
    for (var i = 1; i <= steps; i++)
      () {
        final t = i / steps;
        final u = 1 - t;
        return p0 * (u * u * u) +
            p1 * (3 * u * u * t) +
            p2 * (3 * u * t * t) +
            p3 * (t * t * t);
      }(),
  ];
}

/// Shell for one micro button: press spring, focus ring, hover, keyboard
/// activation and button semantics. [child] is the visual, with no semantics
/// of its own.
class MicroPressable extends StatefulWidget {
  /// Wraps [child] as one button. [onActivate] runs on tap, Enter or Space.
  const MicroPressable({
    required this.child,
    required this.onActivate,
    required this.label,
    this.enabled = true,
    this.toggled,
    this.pressScale = 0.94,
    this.borderRadius,
    this.onHoverChanged,
    this.extraShortcuts = const {},
    this.extraActions = const {},
    this.focusNode,
    super.key,
  });

  /// The visual. It is painted and laid out unchanged by the shell.
  final Widget child;

  /// Focus node, for callers that move focus between buttons.
  final FocusNode? focusNode;

  /// Runs when the button is activated while [enabled].
  final VoidCallback onActivate;

  /// Accessible name.
  final String label;

  /// Whether the button responds to input. Disabled dims it to 50%.
  final bool enabled;

  /// Pressed state for toggles, or null for a plain button.
  final bool? toggled;

  /// Scale while pressed. Reduced motion holds it at 1.
  final double pressScale;

  /// Corner radius of the focus ring, so it hugs the visual.
  final BorderRadius? borderRadius;

  /// Reports pointer entry (true) and exit (false).
  final ValueChanged<bool>? onHoverChanged;

  /// Extra keyboard shortcuts for this button.
  final Map<ShortcutActivator, Intent> extraShortcuts;

  /// Extra actions for [extraShortcuts].
  final Map<Type, Action<Intent>> extraActions;

  @override
  State<MicroPressable> createState() => _MicroPressableState();
}

class _MicroPressableState extends State<MicroPressable> {
  bool _pressed = false;
  bool _focused = false;

  void _activate() {
    if (widget.enabled) widget.onActivate();
  }

  void _release() {
    if (_pressed) setState(() => _pressed = false);
  }

  @override
  Widget build(BuildContext context) {
    final reduce = MediaQuery.disableAnimationsOf(context);
    final enabled = widget.enabled;
    final pressing = _pressed && enabled && !reduce;

    final shell = FocusableActionDetector(
      enabled: enabled,
      focusNode: widget.focusNode,
      mouseCursor: enabled
          ? SystemMouseCursors.click
          : SystemMouseCursors.basic,
      shortcuts: <ShortcutActivator, Intent>{
        const SingleActivator(LogicalKeyboardKey.enter): const ActivateIntent(),
        const SingleActivator(LogicalKeyboardKey.space): const ActivateIntent(),
        ...widget.extraShortcuts,
      },
      actions: <Type, Action<Intent>>{
        ActivateIntent: CallbackAction<ActivateIntent>(
          onInvoke: (_) {
            _activate();
            return null;
          },
        ),
        ...widget.extraActions,
      },
      onShowFocusHighlight: (value) {
        if (mounted) setState(() => _focused = value);
      },
      child: Semantics(
        button: true,
        enabled: enabled,
        toggled: widget.toggled,
        label: widget.label,
        onTap: enabled ? _activate : null,
        excludeSemantics: true,
        child: MouseRegion(
          onEnter: (_) => widget.onHoverChanged?.call(true),
          onExit: (_) => widget.onHoverChanged?.call(false),
          child: Listener(
            onPointerDown: enabled
                ? (_) {
                    if (!_pressed) setState(() => _pressed = true);
                  }
                : null,
            onPointerUp: (_) => _release(),
            onPointerCancel: (_) => _release(),
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: enabled ? _activate : null,
              child: SingleMotionBuilder(
                value: pressing ? widget.pressScale : 1,
                motion: beuiSpringPress,
                builder: (context, scale, child) =>
                    Transform.scale(scale: scale, child: child),
                child: BeuiFocusRing(
                  focused: _focused,
                  borderRadius: widget.borderRadius,
                  child: widget.child,
                ),
              ),
            ),
          ),
        ),
      ),
    );

    return BeuiMinHitTarget(
      child: Opacity(opacity: enabled ? 1 : 0.5, child: shell),
    );
  }
}

/// Animates one double to [target] with [motion], optionally after [delay].
///
/// The builder gets the live value. Three behaviours cover the keyframe-style
/// motions in the source:
///
/// * [restartKey] changes replay the motion. With [from] set the value jumps
///   there first, so "jump to the first keyframe, then spring to the last" is
///   one widget.
/// * [animateOnMount] runs from [from] on mount. Without it the value starts
///   at [target], so a resting state never animates on first build.
/// * [reduce] jumps straight to [target], for reduced motion.
class MicroTween extends StatefulWidget {
  /// Creates a tween that settles on [target].
  const MicroTween({
    required this.target,
    required this.motion,
    required this.builder,
    this.from,
    this.restartKey,
    this.delay = Duration.zero,
    this.reduce = false,
    this.animateOnMount = false,
    super.key,
  });

  /// The value to settle on.
  final double target;

  /// Motion used for the move to [target].
  final Motion motion;

  /// Builds the widget for the current value.
  final Widget Function(BuildContext context, double value) builder;

  /// Value jumped to when [restartKey] changes, or on mount with
  /// [animateOnMount].
  final double? from;

  /// Changing this value replays the motion from [from].
  final Object? restartKey;

  /// How long to wait before starting the move.
  final Duration delay;

  /// Jumps straight to [target] when true.
  final bool reduce;

  /// Plays from [from] on mount instead of starting at [target].
  final bool animateOnMount;

  @override
  State<MicroTween> createState() => _MicroTweenState();
}

class _MicroTweenState extends State<MicroTween>
    with SingleTickerProviderStateMixin {
  late final SingleMotionController _controller;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    final start = widget.reduce || !widget.animateOnMount
        ? widget.target
        : (widget.from ?? widget.target);
    _controller = SingleMotionController(
      motion: widget.motion,
      vsync: this,
      initialValue: start,
    );
    if (start != widget.target) _run();
  }

  @override
  void didUpdateWidget(MicroTween oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.reduce) {
      _timer?.cancel();
      _controller.value = widget.target;
      return;
    }
    final restart = widget.restartKey != oldWidget.restartKey;
    if (restart && widget.from != null) _controller.value = widget.from!;
    if (restart || widget.target != oldWidget.target) _run();
  }

  void _run() {
    _timer?.cancel();
    _controller.motion = widget.motion;
    final target = widget.target;
    if (widget.delay == Duration.zero) {
      _controller.animateTo(target);
    } else {
      _timer = Timer(widget.delay, () {
        if (mounted) _controller.animateTo(target);
      });
    }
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

/// One face of a [MicroSwitch]. Keeps the builder it last rendered, so a face
/// that is leaving shows the content it had, not the new content.
class _MicroFace {
  _MicroFace(this.id, this.build, this.controller);

  final Object id;
  Widget Function(double progress) build;
  final SingleMotionController controller;
  bool _disposed = false;

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    controller.dispose();
  }
}

/// Swaps faces the way `AnimatePresence` does: the new face enters on
/// [enter], the old one leaves on [exit] and is removed once it has gone.
///
/// [face] receives a progress from 0 to 1 for the face's own transition, so
/// each face decides what opacity, scale, blur or offset means for it.
class MicroSwitch extends StatefulWidget {
  /// Creates a switch showing the face for [id].
  const MicroSwitch({
    required this.id,
    required this.face,
    this.enter = beuiSpringSwap,
    this.exit = microExit,
    super.key,
  });

  /// Identifies the face to show. A change swaps faces.
  final Object id;

  /// Builds the face. Progress is 1 when fully shown.
  final Widget Function(double progress) face;

  /// Motion for the entering face.
  final Motion enter;

  /// Motion for the leaving face.
  final Motion exit;

  @override
  State<MicroSwitch> createState() => _MicroSwitchState();
}

class _MicroSwitchState extends State<MicroSwitch>
    with TickerProviderStateMixin {
  late _MicroFace _current = _newFace(widget.id, widget.face, 1);
  final List<_MicroFace> _leaving = [];

  _MicroFace _newFace(
    Object id,
    Widget Function(double progress) face,
    double start,
  ) {
    return _MicroFace(
      id,
      face,
      SingleMotionController(
        motion: widget.enter,
        vsync: this,
        initialValue: start,
      ),
    );
  }

  @override
  void didUpdateWidget(MicroSwitch oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.id == _current.id) {
      _current.build = widget.face;
      return;
    }
    final previous = _current;
    _leaving.add(previous);
    previous.controller.motion = widget.exit;
    // Motor reports `dismissed` only against the controller's own start value,
    // which an outgoing face never returns to, so the ticker's completion is
    // what removes it.
    previous.controller.animateTo(0).whenCompleteOrCancel(() {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !_leaving.contains(previous)) return;
        setState(() => _leaving.remove(previous));
        previous.dispose();
      });
    });

    _current = _newFace(widget.id, widget.face, 0);
    _current.controller.animateTo(1);
  }

  @override
  void dispose() {
    _current.dispose();
    for (final face in _leaving) {
      face.dispose();
    }
    super.dispose();
  }

  Widget _faceWidget(_MicroFace face) {
    return AnimatedBuilder(
      animation: face.controller,
      builder: (context, _) => face.build(face.controller.value),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      alignment: Alignment.center,
      clipBehavior: Clip.none,
      children: [
        // A leaving face keeps its own size. It is centred over the current
        // face, which may be narrower, so it must not be squeezed to fit.
        for (final face in _leaving)
          Positioned.fill(
            key: ObjectKey(face),
            child: Center(
              child: OverflowBox(
                minWidth: 0,
                maxWidth: double.infinity,
                minHeight: 0,
                maxHeight: double.infinity,
                child: _faceWidget(face),
              ),
            ),
          ),
        KeyedSubtree(key: ObjectKey(_current), child: _faceWidget(_current)),
      ],
    );
  }
}

/// Springs its child's width to the natural width of its content, the way a
/// pill morphs between two faces. Measures after layout, so the first build
/// has no width to spring from.
class MicroMorphWidth extends StatefulWidget {
  /// Wraps [child] so its width animates when the content changes width.
  const MicroMorphWidth({required this.child, this.reduce = false, super.key});

  /// The content whose natural width is followed.
  final Widget child;

  /// Jumps to the new width instead of springing.
  final bool reduce;

  @override
  State<MicroMorphWidth> createState() => _MicroMorphWidthState();
}

class _MicroMorphWidthState extends State<MicroMorphWidth> {
  double? _width;

  void _onSize(Size size) {
    if (!mounted || _width == size.width) return;
    setState(() => _width = size.width);
  }

  @override
  Widget build(BuildContext context) {
    // Unconstrained so the child reports its natural size; the outer SizedBox
    // is the width that animates, and the clip hides what overflows it.
    final inner = UnconstrainedBox(
      clipBehavior: Clip.hardEdge,
      child: _SizeReport(onSize: _onSize, child: widget.child),
    );
    final width = _width;
    final Widget body;
    if (width == null) {
      body = inner;
    } else if (widget.reduce) {
      body = SizedBox(width: width, child: inner);
    } else {
      body = SingleMotionBuilder(
        value: width,
        motion: beuiSpringSwap,
        builder: (context, w, child) => SizedBox(width: w, child: child),
        child: inner,
      );
    }
    return ClipRect(child: body);
  }
}

class _SizeReport extends SingleChildRenderObjectWidget {
  const _SizeReport({required this.onSize, required super.child});

  final ValueChanged<Size> onSize;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderSizeReport(onSize);

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderSizeReport renderObject,
  ) {
    renderObject.onSize = onSize;
  }
}

class _RenderSizeReport extends RenderProxyBox {
  _RenderSizeReport(this.onSize);

  ValueChanged<Size> onSize;
  Size? _reported;

  @override
  void performLayout() {
    super.performLayout();
    if (size == _reported) return;
    _reported = size;
    final reported = size;
    // Setting state during layout is not allowed; report once the frame ends.
    WidgetsBinding.instance.addPostFrameCallback((_) => onSize(reported));
  }
}

/// A 24-unit glyph: filled polygons, then stroked polylines. [progress] draws
/// each stroke over its own length, so a check can draw itself on.
class MicroGlyph extends StatelessWidget {
  /// Creates a glyph of [size] logical pixels.
  const MicroGlyph({
    this.polygons = const [],
    this.strokes = const [],
    this.fillColor,
    this.strokeColor,
    this.strokeWidth = 2,
    this.progress = 1,
    this.size = 16,
    super.key,
  });

  /// Closed shapes to fill, in 24-unit space.
  final List<List<Offset>> polygons;

  /// Open polylines to stroke, in 24-unit space.
  final List<List<Offset>> strokes;

  /// Fill colour for [polygons]. Null draws no fill.
  final Color? fillColor;

  /// Stroke colour for [strokes]. Null draws no stroke.
  final Color? strokeColor;

  /// Stroke width, in 24-unit space.
  final double strokeWidth;

  /// How much of each stroke is drawn, from 0 to 1.
  final double progress;

  /// Edge length in logical pixels.
  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: size,
      child: CustomPaint(
        painter: _GlyphPainter(
          polygons: polygons,
          strokes: strokes,
          fillColor: fillColor,
          strokeColor: strokeColor,
          strokeWidth: strokeWidth,
          progress: progress,
        ),
      ),
    );
  }
}

class _GlyphPainter extends CustomPainter {
  const _GlyphPainter({
    required this.polygons,
    required this.strokes,
    required this.fillColor,
    required this.strokeColor,
    required this.strokeWidth,
    required this.progress,
  });

  final List<List<Offset>> polygons;
  final List<List<Offset>> strokes;
  final Color? fillColor;
  final Color? strokeColor;
  final double strokeWidth;
  final double progress;

  static Path _path(List<Offset> points, {required bool close}) {
    final path = Path();
    if (points.isEmpty) return path;
    path.moveTo(points.first.dx, points.first.dy);
    for (final point in points.skip(1)) {
      path.lineTo(point.dx, point.dy);
    }
    if (close) path.close();
    return path;
  }

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 24);
    final fill = fillColor;
    if (fill != null) {
      final paint = Paint()..color = fill;
      for (final polygon in polygons) {
        canvas.drawPath(_path(polygon, close: true), paint);
      }
    }
    final stroke = strokeColor;
    if (stroke != null) {
      final paint = Paint()
        ..color = stroke
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round;
      final t = progress.clamp(0.0, 1.0);
      for (final line in strokes) {
        final path = _path(line, close: false);
        if (t >= 1) {
          canvas.drawPath(path, paint);
          continue;
        }
        for (final metric in path.computeMetrics()) {
          canvas.drawPath(metric.extractPath(0, metric.length * t), paint);
        }
      }
    }
  }

  @override
  bool shouldRepaint(_GlyphPainter oldDelegate) => true;
}

/// Clips to a circle: `clip-path: circle(r at x y)` in the source.
class MicroCircleClipper extends CustomClipper<Path> {
  /// Creates a clipper for a circle of [radius] around [centre].
  const MicroCircleClipper({required this.radius, required this.centre});

  /// Radius in logical pixels.
  final double radius;

  /// Centre in logical pixels, relative to the clipped box.
  final Offset centre;

  @override
  Path getClip(Size size) =>
      Path()..addOval(Rect.fromCircle(center: centre, radius: radius));

  @override
  bool shouldReclip(MicroCircleClipper oldClipper) =>
      oldClipper.radius != radius || oldClipper.centre != centre;
}

/// The three-quarter spinner used while an action is in flight. Under
/// [spin] false it sits still.
class MicroSpinner extends StatefulWidget {
  /// Creates a spinner of [size] logical pixels in [color].
  const MicroSpinner({
    required this.color,
    this.size = 16,
    this.spin = true,
    super.key,
  });

  /// Colour of the arc. The track is the same colour at 30%.
  final Color color;

  /// Edge length in logical pixels.
  final double size;

  /// Whether the arc turns. One turn every 0.8s, evenly.
  final bool spin;

  @override
  State<MicroSpinner> createState() => _MicroSpinnerState();
}

class _MicroSpinnerState extends State<MicroSpinner>
    with SingleTickerProviderStateMixin {
  late final AnimationController _turn = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 800),
  );

  @override
  void initState() {
    super.initState();
    if (widget.spin) _turn.repeat();
  }

  @override
  void didUpdateWidget(MicroSpinner oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.spin == oldWidget.spin) return;
    if (widget.spin) {
      _turn.repeat();
    } else {
      _turn.stop();
      _turn.value = 0;
    }
  }

  @override
  void dispose() {
    _turn.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RotationTransition(
      turns: _turn,
      child: SizedBox.square(
        dimension: widget.size,
        child: CustomPaint(painter: _SpinnerPainter(widget.color)),
      ),
    );
  }
}

class _SpinnerPainter extends CustomPainter {
  const _SpinnerPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 24);
    const centre = Offset(12, 12);
    final track = Paint()
      ..color = color.withValues(alpha: 0.3)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5;
    canvas.drawCircle(centre, 8, track);
    final arc = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(
      Rect.fromCircle(center: centre, radius: 8),
      -math.pi / 2,
      math.pi / 2,
      false,
      arc,
    );
  }

  @override
  bool shouldRepaint(_SpinnerPainter oldDelegate) => oldDelegate.color != color;
}

/// Re-exported so the image filter for blurred faces is built one way.
ui.ImageFilter microBlur(double cssPx) {
  final sigma = beuiBlurSigma(cssPx);
  return ui.ImageFilter.blur(sigmaX: sigma, sigmaY: sigma);
}

/// Stops a flat polyline so it draws as a closed shape.
List<Offset> microClosed(List<Offset> points) => [...points, points.first];
