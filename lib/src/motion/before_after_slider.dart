/// Before and after comparison: two layers under a draggable divider.
///
/// Port of `components/motion/before-after-slider.tsx`.
library;

import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../locale/beui_locale.dart';
import '../theme/beui_colors.dart';
import '../tokens/motion.dart';
import '_engine.dart';
import '_svg_path.dart';
import 'micro/_micro_button.dart' show microKeyframe;

/// English defaults for [BeuiBeforeAfterSlider]. Override per instance with
/// `labels`, or app-wide with a locale provider.
const Map<String, String> beuiBeforeAfterSliderMessages = {
  'label': 'Before and after comparison',
  'before': 'Before',
  'after': 'After',
  'valueText': '{value}% before',
};

// Distance, in percent of the width, each way from the divider within which a
// press grabs the handle instead of jumping to the pointer.
const double _handleRadius = 20;

// Movement, in logical pixels, before a touch counts as a horizontal drag.
const double _touchSlop = 6;

// Divider speed (percent of the width per second) that reaches the full bend.
const double _bendSpeed = 250;

// How far the line's ends trail its middle at full bend, as a share of the
// height.
const double _bendMax = 0.12;

// Chevron spread in logical pixels at rest, hovered and dragged.
const double _splitHover = 1.5;
const double _splitDrag = 3;

// Handle scale at hover and drag.
const double _scaleHover = 1.04;
const double _scaleDrag = 1.08;

// Hint: how far the divider sweeps each way (percent), when it starts, and
// how long it takes.
const double _hintReach = 10;
const Duration _hintDelay = Duration(milliseconds: 250);
const Duration _hintLength = Duration(milliseconds: 1600);

// A gap longer than this between two position changes is a standstill.
const int _stillMicros = 40000;

// The chip blur: backdrop-blur-sm is blur(4px).
final double _chipSigma = beuiBlurSigma(4);

// Lucide's chevron paths, as in lucide-react 1.16.0.
const String _chevronLeftD = 'm15 18-6-6 6-6';
const String _chevronRightD = 'm9 18 6-6-6-6';

/// Compares two layers with a draggable divider.
///
/// Drag the handle, or press anywhere on the frame to glide the divider there.
/// The arrow keys, Page Up and Page Down, Home and End move it from the
/// keyboard, and the handle is a slider to screen readers that speaks its
/// value. A press that starts as a vertical touch scrolls the page instead.
///
/// The frame fills the width it is given at 3:2. Pass `value` and
/// [onChanged] to control the position; otherwise [defaultValue] starts it.
///
/// ```dart
/// BeuiBeforeAfterSlider(
///   before: Image.asset('before.jpg', fit: BoxFit.cover),
///   after: Image.asset('after.jpg', fit: BoxFit.cover),
/// )
/// ```
class BeuiBeforeAfterSlider extends StatefulWidget {
  /// Creates a comparison of [before] and [after].
  const BeuiBeforeAfterSlider({
    required this.before,
    required this.after,
    this.value,
    this.defaultValue = 50,
    this.onChanged,
    this.showLabels = true,
    this.hint = true,
    this.disabled = false,
    this.labels,
    super.key,
  });

  /// Shown on the left of the divider, usually an image.
  final Widget before;

  /// Shown on the right of the divider, usually an image of the same size.
  final Widget after;

  /// The divider position as a percent of the width, 0 to 100. Makes the
  /// slider controlled.
  final double? value;

  /// The starting position when uncontrolled, as a percent of the width.
  final double defaultValue;

  /// Called with the new position, as a percent, when the divider moves.
  final ValueChanged<double>? onChanged;

  /// Shows the Before and After labels in the top corners.
  final bool showLabels;

  /// Sweeps the divider once when the slider first scrolls into view, to show
  /// that it moves. The sweep moves the picture only: [onChanged] is not called.
  final bool hint;

  /// Locks the divider in place and skips the hint.
  final bool disabled;

  /// Overrides any built-in string, for example to translate it. Keys are
  /// `label`, `before`, `after` and `valueText` (with a `{value}` placeholder).
  final Map<String, String>? labels;

  @override
  State<BeuiBeforeAfterSlider> createState() => _BeuiBeforeAfterSliderState();
}

/// Clamps a position to 0 to 100.
double _clampPercent(double value) => value.clamp(0.0, 100.0);

/// Two decimals keep a drag smooth on wide images without a noisy value.
double _roundPercent(double value) => (value * 100).roundToDouble() / 100;

/// The curve the before layer is cut along: straight when [bend] is 0, and
/// bowed like a rope held at the handle when it is not.
Path _cutPath(double percent, double bend, Size size) {
  final middle = percent / 100 * size.width;
  final trail = bend * _bendMax * size.height;
  final path = Path()
    ..moveTo(0, 0)
    ..lineTo(middle - trail, 0)
    ..quadraticBezierTo(
      middle + trail,
      size.height / 2,
      middle - trail,
      size.height,
    )
    ..lineTo(0, size.height)
    ..close();
  return path;
}

class _BeforeClipper extends CustomClipper<Path> {
  _BeforeClipper(this.position, this.bend)
    : super(reclip: Listenable.merge([position, bend]));

  final Animation<double> position;
  final Animation<double> bend;

  @override
  Path getClip(Size size) => _cutPath(position.value, bend.value, size);

  @override
  bool shouldReclip(covariant _BeforeClipper oldClipper) =>
      oldClipper.position != position || oldClipper.bend != bend;
}

/// The divider line, drawn as a dark outline with a white core along the cut.
class _DividerPainter extends CustomPainter {
  _DividerPainter(this.position, this.bend, this.stroke)
    : super(repaint: Listenable.merge([position, bend, stroke]));

  final Animation<double> position;
  final Animation<double> bend;
  final Animation<double> stroke;

  @override
  void paint(Canvas canvas, Size size) {
    final middle = position.value / 100 * size.width;
    final trail = bend.value * _bendMax * size.height;
    final path = Path()
      ..moveTo(middle - trail, 0)
      ..quadraticBezierTo(
        middle + trail,
        size.height / 2,
        middle - trail,
        size.height,
      );
    final lift = stroke.value;
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.square
        ..strokeWidth = 4 + 1.5 * lift
        ..color = const Color.fromRGBO(0, 0, 0, 0.14),
    );
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.square
        ..strokeWidth = 2 + 1.5 * lift
        ..color = const Color(0xFFFFFFFF),
    );
  }

  @override
  bool shouldRepaint(covariant _DividerPainter oldDelegate) => false;
}

/// The two chevrons inside the handle. They part as the handle is hovered
/// and dragged. Each is a 14px Lucide glyph, stroked at 2.5 in its 24 units.
class _ChevronPainter extends CustomPainter {
  _ChevronPainter(this.split) : super(repaint: split);

  final Animation<double> split;

  static final Paint _paint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 2.5
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round
    ..color = const Color(0xFF171717);

  @override
  void paint(Canvas canvas, Size size) {
    const scale = 14 / 24;
    final spread = split.value;
    // Left icon box at x 10, right at x 16: their 4px overlap centres the pair.
    canvas.save();
    canvas.translate(10 - spread, 13);
    canvas.scale(scale);
    canvas.drawPath(beuiSvgPath(_chevronLeftD), _paint);
    canvas.restore();
    canvas.save();
    canvas.translate(16 + spread, 13);
    canvas.scale(scale);
    canvas.drawPath(beuiSvgPath(_chevronRightD), _paint);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _ChevronPainter oldDelegate) => false;
}

class _BeuiBeforeAfterSliderState extends State<BeuiBeforeAfterSlider>
    with TickerProviderStateMixin {
  // The divider position, as a percent. Springs to a glide target.
  late final SingleMotionController _glide;
  // How much the cut bows, from -1 to 1: a spring that follows the speed.
  late final SingleMotionController _bend;
  late final SingleMotionController _scale;
  late final SingleMotionController _split;
  late final SingleMotionController _stroke;
  late final Ticker _ticker;
  final Stopwatch _clock = Stopwatch()..start();
  final FocusNode _focus = FocusNode(debugLabel: 'BeuiBeforeAfterSlider');

  double _internal = 50;
  bool _reduce = false;
  bool _dragging = false;
  bool _hovered = false;
  bool _focusVisible = false;
  // The next position change glides (a click or a key) instead of following
  // the pointer exactly.
  bool _glideNext = false;
  // Speed of the divider, in percent per second, from successive positions.
  double _velocity = 0;
  double _lastPosition = 0;
  int _lastMicros = 0;

  _HintState _hint = _HintState.pending;
  Duration? _hintStarted;
  double _hintFrom = 0;

  _Gesture? _gesture;
  ScrollPosition? _scrollPosition;
  final GlobalKey _frameKey = GlobalKey();

  bool get _controlled => widget.value != null;

  double get _current => _clampPercent(_controlled ? widget.value! : _internal);

  @override
  void initState() {
    super.initState();
    _internal = _clampPercent(widget.defaultValue);
    _glide = SingleMotionController(
      motion: beuiSpringGlide,
      vsync: this,
      initialValue: _current,
    );
    _bend = SingleMotionController(motion: beuiSpringMouse, vsync: this);
    _scale = SingleMotionController(
      motion: beuiSpringPress,
      vsync: this,
      initialValue: 1,
    );
    _split = SingleMotionController(motion: beuiSpringPress, vsync: this);
    _stroke = SingleMotionController(motion: beuiSpringPress, vsync: this);
    _lastPosition = _glide.value;
    _lastMicros = _clock.elapsedMicroseconds;
    _glide.addListener(_onPositionChanged);
    _glide.addStatusListener(_onGlideStatus);
    _ticker = createTicker(_onTick);
    _focus.addListener(_onFocusChanged);
    FocusManager.instance.addHighlightModeListener(_highlightListener);
    WidgetsBinding.instance.addPostFrameCallback((_) => _checkInView());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduce = MediaQuery.disableAnimationsOf(context);
    final position = Scrollable.maybeOf(context)?.position;
    if (position != _scrollPosition) {
      _scrollPosition?.removeListener(_checkInView);
      _scrollPosition = position;
      _scrollPosition?.addListener(_checkInView);
    }
  }

  @override
  void didUpdateWidget(covariant BeuiBeforeAfterSlider oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.disabled && _gesture != null) _endGesture(null);
    if (_controlled && widget.value != oldWidget.value) {
      _applyTarget(_current, smooth: _glideNext);
      _glideNext = false;
    }
    if (widget.disabled != oldWidget.disabled) _syncEmphasis();
  }

  @override
  void dispose() {
    _ticker.dispose();
    _scrollPosition?.removeListener(_checkInView);
    FocusManager.instance.removeHighlightModeListener(_highlightListener);
    _focus.removeListener(_onFocusChanged);
    _focus.dispose();
    _glide.removeListener(_onPositionChanged);
    _glide.removeStatusListener(_onGlideStatus);
    _glide.dispose();
    _bend.dispose();
    _scale.dispose();
    _split.dispose();
    _stroke.dispose();
    super.dispose();
  }

  void _onFocusChanged() => _setFocusVisible();

  void _highlightListener(FocusHighlightMode _) => _setFocusVisible();

  void _setFocusVisible() {
    final visible =
        _focus.hasFocus &&
        FocusManager.instance.highlightMode == FocusHighlightMode.traditional;
    if (visible == _focusVisible || !mounted) return;
    setState(() => _focusVisible = visible);
  }

  /// Records each change of the divider: its speed, and the bow it asks for.
  void _onPositionChanged() {
    final now = _clock.elapsedMicroseconds;
    final elapsed = now - _lastMicros;
    final moved = _glide.value - _lastPosition;
    _velocity = elapsed > 0 && elapsed < _stillMicros
        ? moved / (elapsed / 1e6)
        : 0;
    _lastPosition = _glide.value;
    _lastMicros = now;
    final pull = (_velocity / _bendSpeed).clamp(-1.0, 1.0);
    _bend.animateTo(_reduce ? 0 : pull);
  }

  void _onGlideStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed && !_dragging) {
      _bend.animateTo(0);
    }
  }

  /// Glides the divider to [target], or moves it there at once. A jump also
  /// stops any glide in progress.
  void _applyTarget(double target, {required bool smooth}) {
    if (_reduce || !smooth) {
      _glide.value = target;
    } else {
      _glide.animateTo(target);
    }
  }

  /// Retargets the handle's scale, the chevron spread and the divider's
  /// outline for hover and drag.
  void _syncEmphasis() {
    final dragging = _dragging && !widget.disabled;
    final hovered = _hovered && !widget.disabled;
    _scale.animateTo(
      _reduce
          ? 1
          : dragging
          ? _scaleDrag
          : hovered
          ? _scaleHover
          : 1,
    );
    _split.animateTo(
      _reduce
          ? 0
          : dragging
          ? _splitDrag
          : hovered
          ? _splitHover
          : 0,
    );
    _stroke.animateTo(dragging && !_reduce ? 1 : 0);
  }

  void _setDragging(bool value) {
    if (_dragging == value) return;
    setState(() => _dragging = value);
    _syncEmphasis();
  }

  void _commit(double next, {required bool smooth}) {
    final clean = _roundPercent(_clampPercent(next));
    if (clean == _current) return;
    if (_controlled) {
      _glideNext = smooth;
    } else {
      _applyTarget(clean, smooth: smooth);
      setState(() => _internal = clean);
    }
    widget.onChanged?.call(clean);
  }

  /// Ends the hint where the value says the divider is.
  void _stopHint() {
    if (_hint == _HintState.done) return;
    final wasRunning = _hint == _HintState.running;
    _hint = _HintState.done;
    if (wasRunning) {
      _ticker.stop();
      _glide.value = _current;
    }
  }

  void _checkInView() {
    if (_hint != _HintState.pending || !mounted) return;
    if (!widget.hint || widget.disabled || _reduce) return;
    if (_visibleFraction() < 0.6) return;
    _hint = _HintState.running;
    _hintFrom = _glide.value;
    _hintStarted = null;
    if (!_ticker.isActive) _ticker.start();
  }

  /// The share of the frame inside the screen. A scroll view above the
  /// slider reports its scrolls to [_checkInView] too.
  double _visibleFraction() {
    final box = _frameKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.attached || !box.hasSize) return 0;
    final rect = box.localToGlobal(Offset.zero) & box.size;
    final screen = Offset.zero & MediaQuery.sizeOf(context);
    final visible = rect.intersect(screen);
    if (visible.isEmpty) return 0;
    final area = rect.width * rect.height;
    return area <= 0 ? 0 : visible.width * visible.height / area;
  }

  void _onTick(Duration elapsed) {
    if (_hint != _HintState.running) {
      _ticker.stop();
      return;
    }
    _hintStarted ??= elapsed;
    final ms = (elapsed - _hintStarted!).inMicroseconds / 1000;
    final t =
        (ms - _hintDelay.inMicroseconds / 1000) /
        (_hintLength.inMicroseconds / 1000);
    if (t >= 1) {
      _hint = _HintState.done;
      _glide.value = _hintFrom;
      _ticker.stop();
      return;
    }
    final from = _hintFrom;
    final right = (from + _hintReach).clamp(0.0, 100.0);
    final left = (from - _hintReach).clamp(0.0, 100.0);
    _glide.value = t <= 0
        ? from
        : microKeyframe(
            t,
            [from, right, left, from],
            times: const [0, 0.3, 0.7, 1],
            curves: [beuiEaseInOut],
          );
  }

  double _fromPointer(_Gesture gesture, double x) =>
      (x - gesture.offset) / gesture.width * 100;

  void _onPointerDown(PointerDownEvent event) {
    if (widget.disabled) return;
    if (event.kind == PointerDeviceKind.mouse &&
        (event.buttons & kPrimaryButton) == 0) {
      return;
    }
    _stopHint();
    final box = _frameKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize || box.size.width <= 0) return;
    final width = box.size.width;
    final x = event.localPosition.dx;
    final dividerPx = _glide.value / 100 * width;
    final onHandle = (x - dividerPx).abs() <= _handleRadius;
    final gesture = _Gesture(
      pointer: event.pointer,
      width: width,
      startX: event.position.dx,
      startY: event.position.dy,
      offset: onHandle ? x - dividerPx : 0,
      touch: event.kind == PointerDeviceKind.touch,
    );
    _gesture = gesture;
    // A touch waits to see which way it moves. A mouse or pen drags at once.
    if (gesture.touch) return;
    _startDrag(gesture);
    if (!onHandle) _commit(_fromPointer(gesture, x), smooth: true);
  }

  void _startDrag(_Gesture gesture) {
    gesture.active = true;
    _setDragging(true);
    _focus.requestFocus();
  }

  void _onPointerMove(PointerMoveEvent event) {
    final gesture = _gesture;
    if (gesture == null || gesture.pointer != event.pointer) return;
    if (widget.disabled) return;
    if (!gesture.active) {
      final dx = (event.position.dx - gesture.startX).abs();
      final dy = (event.position.dy - gesture.startY).abs();
      if (dx < _touchSlop && dy < _touchSlop) return;
      // A mostly vertical swipe belongs to the page.
      if (dy >= dx) {
        _gesture = null;
        return;
      }
      _startDrag(gesture);
    }
    _commit(_fromPointer(gesture, event.localPosition.dx), smooth: false);
  }

  void _onPointerUp(PointerEvent event) {
    final gesture = _gesture;
    if (gesture == null || gesture.pointer != event.pointer) return;
    _endGesture(event);
  }

  void _endGesture(PointerEvent? event) {
    final gesture = _gesture;
    if (gesture == null) return;
    // Clear first, so a cancel that lands here again does nothing.
    _gesture = null;
    // A tap that never became a drag glides the divider to the tap.
    if (event is PointerUpEvent && !gesture.active && !widget.disabled) {
      final box = _frameKey.currentContext?.findRenderObject() as RenderBox?;
      if (box != null && box.hasSize) {
        _commit(_fromPointer(gesture, event.localPosition.dx), smooth: true);
      }
    }
    _setDragging(false);
    _bend.animateTo(0);
  }

  void _step(double amount) {
    _stopHint();
    _commit(_current + amount, smooth: true);
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (widget.disabled) return KeyEventResult.ignored;
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    final step = HardwareKeyboard.instance.isShiftPressed ? 10.0 : 1.0;
    final key = event.logicalKey;
    final double? next;
    if (key == LogicalKeyboardKey.arrowRight ||
        key == LogicalKeyboardKey.arrowUp) {
      next = _current + step;
    } else if (key == LogicalKeyboardKey.arrowLeft ||
        key == LogicalKeyboardKey.arrowDown) {
      next = _current - step;
    } else if (key == LogicalKeyboardKey.pageUp) {
      next = _current + 10;
    } else if (key == LogicalKeyboardKey.pageDown) {
      next = _current - 10;
    } else if (key == LogicalKeyboardKey.home) {
      next = 0;
    } else if (key == LogicalKeyboardKey.end) {
      next = 100;
    } else {
      next = null;
    }
    if (next == null) return KeyEventResult.ignored;
    _stopHint();
    _commit(next, smooth: true);
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final colors = BeuiColors.resolve(context);
    final t = BeuiTranslator.of(
      context,
      'beforeAfterSlider',
      beuiBeforeAfterSliderMessages,
      widget.labels,
    );
    final current = _current;
    final shownPercent = current.round();
    final disabled = widget.disabled;

    final handle = _handle(
      colors,
      label: t('label'),
      value: t('valueText', {'value': shownPercent}),
      valueText: (percent) =>
          t('valueText', {'value': _clampPercent(percent).round()}),
      enabled: !disabled,
    );
    final labels = widget.showLabels
        ? ExcludeSemantics(
            child: Stack(
              children: [
                _label(t('before'), left: true),
                _label(t('after'), left: false),
              ],
            ),
          )
        : null;

    return AspectRatio(
      aspectRatio: 3 / 2,
      child: Opacity(
        opacity: disabled ? 0.6 : 1,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: Listener(
            key: _frameKey,
            behavior: HitTestBehavior.opaque,
            onPointerDown: _onPointerDown,
            onPointerMove: _onPointerMove,
            onPointerUp: _onPointerUp,
            onPointerCancel: _onPointerUp,
            // Claims a sideways touch, so a page or a pager around the slider
            // stays put for the rest of the drag. The listener above does the
            // moving. A vertical swipe is left to the page.
            child: GestureDetector(
              excludeFromSemantics: true,
              supportedDevices: const {
                PointerDeviceKind.touch,
                PointerDeviceKind.stylus,
              },
              onHorizontalDragStart: disabled ? null : (_) {},
              child: MouseRegion(
                cursor: disabled
                    ? SystemMouseCursors.basic
                    : _dragging
                    ? SystemMouseCursors.grabbing
                    : SystemMouseCursors.resizeLeftRight,
                child: ColoredBox(
                  color: colors.muted,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      // Images inside are the consumer's; keep the browser's
                      // drag-out out of the way by not offering one.
                      widget.after,
                      ClipPath(
                        clipper: _BeforeClipper(_glide, _bend),
                        child: widget.before,
                      ),
                      ?labels,
                      IgnorePointer(
                        child: ExcludeSemantics(
                          child: CustomPaint(
                            painter: _DividerPainter(_glide, _bend, _stroke),
                          ),
                        ),
                      ),
                      ListenableBuilder(
                        listenable: _glide,
                        child: handle,
                        builder: (context, child) => FractionalTranslation(
                          translation: Offset(_glide.value / 100, 0),
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: Transform.translate(
                              offset: const Offset(-24, 0),
                              child: child,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _label(String text, {required bool left}) {
    final chip = ClipRRect(
      borderRadius: BorderRadius.circular(999),
      child: BackdropFilter(
        filter: ui.ImageFilter.blur(sigmaX: _chipSigma, sigmaY: _chipSigma),
        child: ColoredBox(
          color: const Color.fromRGBO(0, 0, 0, 0.45),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            child: Text(
              text,
              style: const TextStyle(
                color: Color(0xFFFFFFFF),
                fontSize: 12,
                fontWeight: FontWeight.w500,
                height: 16 / 12,
              ),
            ),
          ),
        ),
      ),
    );
    return Positioned(
      top: 12,
      left: left ? 12 : null,
      right: left ? null : 12,
      child: ListenableBuilder(
        listenable: _glide,
        child: chip,
        builder: (context, child) {
          final p = _glide.value;
          final opacity = left ? _ramp(p, 8, 22, 0, 1) : _ramp(p, 78, 92, 1, 0);
          return Opacity(opacity: opacity, child: child);
        },
      ),
    );
  }

  /// The handle: a white disc with two chevrons, in a box that leaves room
  /// for the focus ring. The ring is drawn outside the disc, so the handle
  /// never moves when it gains focus.
  Widget _handle(
    BeuiColors colors, {
    required String label,
    required String value,
    required String Function(double) valueText,
    required bool enabled,
  }) {
    final disc = SizedBox.square(
      dimension: 40,
      child: DecoratedBox(
        decoration: const BoxDecoration(
          color: Color(0xFFFFFFFF),
          shape: BoxShape.circle,
          boxShadow: [BoxShadow(color: Color(0x1F000000), spreadRadius: 1)],
        ),
        child: CustomPaint(painter: _ChevronPainter(_split)),
      ),
    );
    final ring = _focusVisible
        ? [
            _ringDisc(48, colors.ring),
            _ringDisc(44, const Color.fromRGBO(0, 0, 0, 0.2)),
          ]
        : const <Widget>[];
    return Semantics(
      slider: true,
      enabled: enabled,
      label: label,
      value: value,
      increasedValue: valueText(_current + 1),
      decreasedValue: valueText(_current - 1),
      onIncrease: enabled ? () => _step(1) : null,
      onDecrease: enabled ? () => _step(-1) : null,
      child: Focus(
        focusNode: _focus,
        canRequestFocus: !widget.disabled,
        onKeyEvent: _onKey,
        child: MouseRegion(
          onEnter: (event) {
            if (event.kind == PointerDeviceKind.mouse && !_hovered) {
              _hovered = true;
              _syncEmphasis();
            }
          },
          onExit: (_) {
            if (_hovered) {
              _hovered = false;
              _syncEmphasis();
            }
          },
          child: SizedBox.square(
            dimension: 48,
            child: Stack(
              alignment: Alignment.center,
              children: [
                ...ring,
                ScaleTransition(scale: _scale, child: disc),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _ringDisc(double size, Color color) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(color: color, shape: BoxShape.circle),
  );
}

enum _HintState { pending, running, done }

class _Gesture {
  _Gesture({
    required this.pointer,
    required this.width,
    required this.startX,
    required this.startY,
    required this.offset,
    required this.touch,
  });

  final int pointer;
  final double width;
  final double startX;
  final double startY;
  // Pointer distance from the divider when the handle was grabbed.
  final double offset;
  final bool touch;
  // False while a touch has not yet proved to be a horizontal drag.
  bool active = false;
}

/// [value] mapped from [from0] to [to0] onto [to1] at [from1], clamped.
double _ramp(double value, double from0, double from1, double to0, double to1) {
  final x = ((value - from0) / (from1 - from0)).clamp(0.0, 1.0);
  return to0 + (to1 - to0) * x;
}
