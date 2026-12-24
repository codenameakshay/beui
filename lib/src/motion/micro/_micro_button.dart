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
/// springs to the width of its content), [MicroGlyph] (exact icon paths) and
/// the clippers the fills use.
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
import '../_focusable_detector.dart';
import '../_hit_target.dart';
import '../_svg_path.dart';

/// Faces that leave: 120ms, ease-out, the same curve as entrances.
const microExit = CurvedMotion(Duration(milliseconds: 120), beuiEaseOut);

/// Opacity-only fade used where a spring would move. Reduced motion keeps it.
const microFade = CurvedMotion(Duration(milliseconds: 120), beuiEaseOut);

// Exact path data. Lucide's icons are 24 units with a 2-unit stroke, so these
// go through [MicroGlyph] at the same scale as the icon font. The strings are
// the source's own: Lucide's for the icons, bookmark-button.tsx's for the
// bookmark, and copy-button.tsx's, download-button.tsx's and
// follow-button.tsx's for the rest.

/// Lucide `heart`.
const microHeartD =
    'M2 9.5a5.5 5.5 0 0 1 9.591-3.676.56.56 0 0 0 .818 0A5.49 5.49 0 0 1 22 9.5c0 2.29-1.5 4-3 5.5l-5.492 5.313a2 2 0 0 1-3 .019L5 15c-1.5-1.5-3-3.2-3-5.5';

/// Lucide `star`.
const microStarD =
    'M11.525 2.295a.53.53 0 0 1 .95 0l2.31 4.679a2.123 2.123 0 0 0 1.595 1.16l5.166.756a.53.53 0 0 1 .294.904l-3.736 3.638a2.123 2.123 0 0 0-.611 1.878l.882 5.14a.53.53 0 0 1-.771.56l-4.618-2.428a2.122 2.122 0 0 0-1.973 0L6.396 21.01a.53.53 0 0 1-.77-.56l.881-5.139a2.122 2.122 0 0 0-.611-1.879L2.16 9.795a.53.53 0 0 1 .294-.906l5.165-.755a2.122 2.122 0 0 0 1.597-1.16z';

/// Lucide `arrow-big-up`.
const microArrowUpD =
    'M9 19a1 1 0 0 0 1 1h4a1 1 0 0 0 1-1v-6a1 1 0 0 1 1-1h3.293a.707.707 0 0 0 .5-1.207l-7.086-7.086a1 1 0 0 0-1.414 0l-7.086 7.086a.707.707 0 0 0 .5 1.207H8a1 1 0 0 1 1 1z';

/// bookmark-button.tsx `RIBBON`.
const microRibbonD =
    'M7 3.5h10a1.5 1.5 0 0 1 1.5 1.5v15.5L12 16.5l-6.5 4V5A1.5 1.5 0 0 1 7 3.5z';

/// bookmark-button.tsx `CHECK`, cut into the ribbon when saved.
const microBookmarkCheckD = 'M9 9.75l2.1 2.1L15 8';

/// copy-button.tsx and delete-button.tsx check.
const microCheckD = 'M4.5 12.5l5 5L19.5 7';

/// download-button.tsx tray, arrow shaft and arrow head.
const microTrayD = 'M4 15v3a2 2 0 0 0 2 2h12a2 2 0 0 0 2-2v-3';
const microShaftD = 'M12 3v11';
const microHeadD = 'M7.5 9.5L12 14l4.5-4.5';

/// follow-button.tsx and delete-button.tsx spinner arc.
const microSpinnerArcD = 'M12 4a8 8 0 0 1 8 8';

/// The parsed paths, shared by every button that draws them.
final Path microHeart = beuiSvgPath(microHeartD);
final Path microStar = beuiSvgPath(microStarD);
final Path microArrowUp = beuiSvgPath(microArrowUpD);
final Path microRibbon = beuiSvgPath(microRibbonD);
final Path microBookmarkCheck = beuiSvgPath(microBookmarkCheckD);
final Path microCheck = beuiSvgPath(microCheckD);
final Path microTray = beuiSvgPath(microTrayD);
final Path microShaft = beuiSvgPath(microShaftD);
final Path microHead = beuiSvgPath(microHeadD);

/// An open polyline through [points], in the same units as the paths above.
/// Used only where a glyph morphs between point sets.
Path microLine(List<Offset> points) {
  final path = Path();
  if (points.isEmpty) return path;
  path.moveTo(points.first.dx, points.first.dy);
  for (final point in points.skip(1)) {
    path.lineTo(point.dx, point.dy);
  }
  return path;
}

/// Evaluates a keyframe track at [t] in 0..1, the way the source's
/// `animate={{ x: [a, b, c] }}` does: one value per stop, stops at [times]
/// (evenly spaced when null), and one easing per segment. A single [curves]
/// entry repeats for every segment.
double microKeyframe(
  double t,
  List<double> values, {
  List<double>? times,
  List<Curve> curves = const [Curves.linear],
}) {
  if (values.length == 1) return values.first;
  final stops =
      times ??
      List<double>.generate(values.length, (i) => i / (values.length - 1));
  final x = t.clamp(0.0, 1.0);
  for (var i = 0; i < values.length - 1; i++) {
    if (x <= stops[i + 1]) {
      final span = stops[i + 1] - stops[i];
      final local = span <= 0 ? 1.0 : (x - stops[i]) / span;
      final curve = curves[math.min(i, curves.length - 1)];
      return ui.lerpDouble(values[i], values[i + 1], curve.transform(local))!;
    }
  }
  return values.last;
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
    this.hint,
    this.enabled = true,
    this.available = true,
    this.dim = true,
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

  /// Accessible description, read after [label].
  final String? hint;

  /// Whether the button responds to input. Disabled dims it to 50%.
  final bool enabled;

  /// False while the button is focusable but waiting, such as a cooldown: it
  /// ignores presses and says it is unavailable, without being dimmed (the
  /// source's `aria-disabled`).
  final bool available;

  /// Whether disabled dims the button. Turn it off where the pill around it
  /// already does, or the two multiply.
  final bool dim;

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
    if (widget.enabled && widget.available) widget.onActivate();
  }

  void _release() {
    if (_pressed) setState(() => _pressed = false);
  }

  @override
  Widget build(BuildContext context) {
    final reduce = MediaQuery.disableAnimationsOf(context);
    final enabled = widget.enabled;
    final live = enabled && widget.available;
    final pressing = _pressed && live && !reduce;

    final shell = BeuiFocusableDetector(
      enabled: enabled,
      focusNode: widget.focusNode,
      mouseCursor: !widget.available
          ? SystemMouseCursors.forbidden
          : enabled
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
        enabled: live,
        toggled: widget.toggled,
        label: widget.label,
        hint: widget.hint,
        onTap: live ? _activate : null,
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
      child: Opacity(opacity: enabled || !widget.dim ? 1 : 0.5, child: shell),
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
///
/// A new [target] mid-move continues from the current value, since the
/// controller retargets from wherever it is.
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
    this.onSettled,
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

  /// Runs when a move reaches its target and settles. Not called when a move is
  /// interrupted by a new target. Optional, so existing callers are unchanged.
  final VoidCallback? onSettled;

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
      _settle(_controller.animateTo(target));
    } else {
      _timer = Timer(widget.delay, () {
        if (mounted) _settle(_controller.animateTo(target));
      });
    }
  }

  void _settle(Future<void> move) {
    if (widget.onSettled == null) return;
    move.then((_) {
      if (mounted) widget.onSettled?.call();
    }, onError: (_) {});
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

/// One face of a [MicroSwitch]. Keeps the builders it last rendered, so a face
/// that is leaving shows the content it had, not the new content.
class _MicroFace {
  _MicroFace(this.id, this.build, this.leave, this.controller);

  final Object id;
  Widget Function(double progress) build;
  Widget Function(double progress)? leave;
  final SingleMotionController controller;

  /// Carries the face's state from the current slot to a leaving one, so a
  /// check that has drawn itself does not start again on its way out.
  final GlobalKey slot = GlobalKey();
  bool leaving = false;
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
/// each face decides what opacity, scale, blur or offset means for it. A face
/// that leaves may use [leave] instead, when it must move the other way.
class MicroSwitch extends StatefulWidget {
  /// Creates a switch showing the face for [id].
  const MicroSwitch({
    required this.id,
    required this.face,
    this.leave,
    this.enter = beuiSpringSwap,
    this.exit = microExit,
    super.key,
  });

  /// Identifies the face to show. A change swaps faces.
  final Object id;

  /// Builds the face. Progress is 1 when fully shown.
  final Widget Function(double progress) face;

  /// Builds the face while it leaves, with progress running from 1 to 0. Null
  /// reuses [face].
  final Widget Function(double progress)? leave;

  /// Motion for the entering face.
  final Motion enter;

  /// Motion for the leaving face.
  final Motion exit;

  @override
  State<MicroSwitch> createState() => _MicroSwitchState();
}

class _MicroSwitchState extends State<MicroSwitch>
    with TickerProviderStateMixin {
  late _MicroFace _current = _newFace(widget.id, widget.face, widget.leave, 1);
  final List<_MicroFace> _leaving = [];

  _MicroFace _newFace(
    Object id,
    Widget Function(double progress) face,
    Widget Function(double progress)? leave,
    double start,
  ) {
    return _MicroFace(
      id,
      face,
      leave,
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
      _current
        ..build = widget.face
        ..leave = widget.leave;
      return;
    }
    final previous = _current..leaving = true;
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

    _current = _newFace(widget.id, widget.face, widget.leave, 0);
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
      key: face.slot,
      animation: face.controller,
      builder: (context, _) {
        final build = face.leaving && face.leave != null
            ? face.leave!
            : face.build;
        return build(face.controller.value);
      },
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
            // On its way out it takes no taps: a second press on a button that
            // has already acted must not act again.
            child: IgnorePointer(
              child: ExcludeSemantics(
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

/// A 24-unit icon drawn from exact paths. Each path is filled with [fillColor]
/// (when set) and then stroked with [strokeColor] (when set), so a filled
/// Lucide icon is its path with both, in one colour. [progress] draws each
/// path's stroke over its own length; a shorter list repeats its last value.
class MicroGlyph extends StatelessWidget {
  /// Creates a glyph of [size] logical pixels.
  const MicroGlyph({
    this.paths = const [],
    this.fillColor,
    this.strokeColor,
    this.strokeWidth = 2,
    this.progress = const [1],
    this.size = 16,
    super.key,
  });

  /// Paths in 24-unit space, as returned by [beuiSvgPath].
  final List<Path> paths;

  /// Fill colour for [paths]. Null draws no fill.
  final Color? fillColor;

  /// Stroke colour for [paths]. Null draws no stroke.
  final Color? strokeColor;

  /// Stroke width, in 24-unit space.
  final double strokeWidth;

  /// How much of each path's stroke is drawn, from 0 to 1, per path.
  final List<double> progress;

  /// Edge length in logical pixels.
  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: size,
      child: CustomPaint(
        painter: _GlyphPainter(
          paths: paths,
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
    required this.paths,
    required this.fillColor,
    required this.strokeColor,
    required this.strokeWidth,
    required this.progress,
  });

  final List<Path> paths;
  final Color? fillColor;
  final Color? strokeColor;
  final double strokeWidth;
  final List<double> progress;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 24);
    final fill = fillColor;
    if (fill != null) {
      final paint = Paint()..color = fill;
      for (final path in paths) {
        canvas.drawPath(path, paint);
      }
    }
    final stroke = strokeColor;
    if (stroke == null) return;
    final paint = Paint()
      ..color = stroke
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    for (var i = 0; i < paths.length; i++) {
      final t =
          (progress.isEmpty ? 1.0 : progress[math.min(i, progress.length - 1)])
              .clamp(0.0, 1.0);
      if (t >= 1) {
        canvas.drawPath(paths[i], paint);
        continue;
      }
      for (final metric in paths[i].computeMetrics()) {
        canvas.drawPath(metric.extractPath(0, metric.length * t), paint);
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

/// Reveals the bottom [level] of a box: `clip-path: inset(100-level% 0 0 0)`.
/// Level 0 reveals nothing; level 1 reveals everything.
class MicroRiseClipper extends CustomClipper<Rect> {
  /// Creates a clipper that reveals [level] of the height, from the bottom.
  const MicroRiseClipper(this.level);

  /// Fraction of the height revealed, from 0 to 1.
  final double level;

  @override
  Rect getClip(Size size) {
    final visible = size.height * level.clamp(0.0, 1.0);
    return Rect.fromLTWH(0, size.height - visible, size.width, visible);
  }

  @override
  bool shouldReclip(MicroRiseClipper oldClipper) => oldClipper.level != level;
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
    canvas.drawPath(beuiSvgPath(microSpinnerArcD), arc);
  }

  @override
  bool shouldRepaint(_SpinnerPainter oldDelegate) => oldDelegate.color != color;
}

/// The image filter for a blurred face, from its CSS blur radius in pixels.
ui.ImageFilter microBlur(double cssPx) {
  final sigma = beuiBlurSigma(cssPx);
  return ui.ImageFilter.blur(sigmaX: sigma, sigmaY: sigma);
}
