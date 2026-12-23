import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show OverflowBoxFit;
import 'package:flutter/services.dart';

import '../locale/beui_locale.dart';
import '../theme/beui_colors.dart';
import '../tokens/motion.dart';
import '_engine.dart'
    show NoMotion, SingleMotionBuilder, SingleMotionController, SpringMotion;
import '_input_modality.dart';

/// English defaults for [BeuiArcPicker]. Every key is used.
///
/// `instructionsHorizontal` and `instructionsVertical` are the screen-reader
/// hint for the side the picker bows toward. Override one string per picker
/// with `labels`, or app-wide with `BeuiLocaleProvider` under the `arcPicker`
/// namespace.
const Map<String, String> beuiArcPickerMessages = {
  'label': 'Choose an option',
  'instructionsHorizontal':
      'Drag horizontally or scroll to choose. Use arrow keys to move, Home and End to jump.',
  'instructionsVertical':
      'Drag vertically or scroll to choose. Use arrow keys to move, Home and End to jump.',
  'empty': 'No options',
};

// The source's SPRING_GLIDE (700 / 50 / 0.5) follows wheel and pointer input
// without lag; SPRING_LAYOUT settles the final detent and bracket frame.
const _glideSpring = SpringMotion(
  SpringDescription(mass: 0.5, stiffness: 700, damping: 50),
);
const _coastSeconds = 0.18;
const _wheelSettleDelay = Duration(milliseconds: 120);
const _bracketGap = 4.0;
const _bracketSpace = 24.0;

/// The label's `px-3 py-1`.
const _labelPadding = EdgeInsets.symmetric(horizontal: 12, vertical: 4);

/// One choice in a [BeuiArcPicker].
@immutable
class BeuiArcPickerOption {
  /// Creates an option with a stable [value], display [label], and optional
  /// disabled state.
  const BeuiArcPickerOption({
    required this.value,
    required this.label,
    this.disabled = false,
  });

  /// Stable identity returned by [BeuiArcPicker.onChanged].
  final String value;

  /// Text shown on the arc.
  final String label;

  /// Whether this option can be selected.
  final bool disabled;
}

/// The direction in which a [BeuiArcPicker]'s curve bows.
enum BeuiArcPickerSide { top, bottom, left, right }

/// A radial single-choice picker with drag momentum and keyboard controls.
///
/// Pass [value] and [onChanged] for controlled use, or omit [value] and seed
/// [defaultValue] to let the picker manage selection. Top and bottom arcs are
/// scrolled horizontally; left and right arcs are scrolled vertically.
class BeuiArcPicker extends StatefulWidget {
  /// Creates an arc picker over [options].
  const BeuiArcPicker({
    required this.options,
    this.value,
    this.defaultValue,
    this.onChanged,
    this.side = BeuiArcPickerSide.right,
    this.radius = 280,
    this.visibleCount = 7,
    this.itemHeight = 48,
    this.disabled = false,
    this.semanticLabel,
    this.labels,
    super.key,
  });

  /// The choices displayed around the arc.
  final List<BeuiArcPickerOption> options;

  /// Controlled selected value. When null, [defaultValue] seeds internal state.
  final String? value;

  /// Initial value for uncontrolled use.
  final String? defaultValue;

  /// Called each time an enabled choice is selected or crossed.
  final ValueChanged<String>? onChanged;

  /// Direction the curve bows toward.
  final BeuiArcPickerSide side;

  /// Curve radius in logical pixels. Larger values make a gentler arc.
  final double radius;

  /// Number of choices visible along the arc.
  final int visibleCount;

  /// Minimum spacing between choices in logical pixels.
  final double itemHeight;

  /// Whether the entire picker is disabled.
  final bool disabled;

  /// Accessible label for the radio group. Null uses [labels], then the English
  /// default `Choose an option`.
  final String? semanticLabel;

  /// Overrides any built-in string (see [beuiArcPickerMessages]).
  final Map<String, String>? labels;

  @override
  State<BeuiArcPicker> createState() => _BeuiArcPickerState();
}

class _BeuiArcPickerState extends State<BeuiArcPicker>
    with TickerProviderStateMixin {
  late final SingleMotionController _position;
  late final SingleMotionController _expansion;
  late final FocusNode _focusNode = FocusNode(debugLabel: 'BeuiArcPicker');
  Timer? _wheelTimer;
  int? _internalIndex;
  int _selectedIndex = 0;
  int _lastPublished = -1;
  int _interaction = 0;
  double? _wheelTarget;
  double _dragStartCoordinate = 0;
  double _dragStartPosition = 0;
  double _lastCoordinate = 0;
  Duration _lastTime = Duration.zero;
  double _velocity = 0;
  bool _dragging = false;
  bool _tracking = false;
  bool _reduce = false;
  bool _focused = false;

  /// Focus ring only for keyboard focus, read through [BeuiInputModality].
  bool get _focusVisible => _focused && BeuiInputModality.keyboard.value;

  void _onModality() {
    if (_focused && mounted) setState(() {});
  }

  bool get _horizontal =>
      widget.side == BeuiArcPickerSide.top ||
      widget.side == BeuiArcPickerSide.bottom;

  double get _spacing => math.max(
    math.max(32, widget.itemHeight.isFinite ? widget.itemHeight : 48),
    _horizontal ? _widestLabel + 2 * _bracketSpace : 0,
  );

  /// The longest label with its `px-3`, as measured by the last build.
  double _widestLabel = 0;

  int get _firstEnabled => widget.options.indexWhere((o) => !o.disabled);
  int get _lastEnabled => widget.options.lastIndexWhere((o) => !o.disabled);

  int _indexFor(String? value) {
    final index = widget.options.indexWhere(
      (option) => option.value == value && !option.disabled,
    );
    return index >= 0 ? index : math.max(0, _firstEnabled);
  }

  int get _activeIndex => widget.value == null
      ? (_internalIndex ?? _indexFor(widget.defaultValue))
      : _indexFor(widget.value);

  double get _radius =>
      math.max(120, widget.radius.isFinite ? widget.radius : 280);

  int get _count => math.max(3, widget.visibleCount);

  @override
  void initState() {
    super.initState();
    BeuiInputModality.attach();
    BeuiInputModality.keyboard.addListener(_onModality);
    _selectedIndex = _indexFor(widget.value ?? widget.defaultValue);
    _internalIndex = widget.value == null ? _selectedIndex : null;
    _lastPublished = _selectedIndex;
    _position = SingleMotionController(
      motion: _glideSpring,
      vsync: this,
      initialValue: _selectedIndex.toDouble(),
    )..addListener(_onPositionChanged);
    _expansion = SingleMotionController(
      motion: _glideSpring,
      vsync: this,
      initialValue: 0,
    )..addListener(_onExpansionChanged);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduce = motionFor(context, _glideSpring, isMovement: true) is NoMotion;
  }

  @override
  void didUpdateWidget(covariant BeuiArcPicker oldWidget) {
    super.didUpdateWidget(oldWidget);
    final target = _activeIndex;
    if (widget.value != null && widget.value != oldWidget.value) {
      _interaction++;
      _tracking = false;
      _selectedIndex = target;
      _lastPublished = target;
      if (_reduce) {
        _position.value = target.toDouble();
      } else {
        _position.animateTo(target.toDouble());
      }
      return;
    }
    if (oldWidget.options == widget.options) return;
    // Options may move or go: the choice follows its value, or takes the
    // nearest place that is left.
    final held =
        widget.value ??
        oldWidget.options.elementAtOrNull(_selectedIndex)?.value;
    final index = widget.options.indexWhere((option) => option.value == held);
    final next = index >= 0
        ? index
        : math.max(0, math.min(_selectedIndex, widget.options.length - 1));
    if (next == _selectedIndex) return;
    _interaction++;
    _tracking = false;
    _selectedIndex = next;
    _lastPublished = next;
    if (widget.value == null) _internalIndex = next;
    _position.value = next.toDouble();
  }

  @override
  void dispose() {
    _wheelTimer?.cancel();
    _position
      ..removeListener(_onPositionChanged)
      ..dispose();
    _expansion
      ..removeListener(_onExpansionChanged)
      ..dispose();
    BeuiInputModality.keyboard.removeListener(_onModality);
    BeuiInputModality.detach();
    _focusNode.dispose();
    super.dispose();
  }

  void _onExpansionChanged() {
    if (mounted) setState(() {});
  }

  void _activity(bool active) {
    if (_reduce) {
      _expansion.value = 0;
    } else {
      _expansion.animateTo(active ? 1 : 0);
    }
  }

  void _onPositionChanged() {
    if (!_tracking) return;
    final at = _position.value.round().clamp(0, widget.options.length - 1);
    if (at == _lastPublished || widget.options.isEmpty) return;
    final direction = at > _lastPublished ? 1 : -1;
    for (
      var index = _lastPublished + direction;
      direction > 0 ? index <= at : index >= at;
      index += direction
    ) {
      if (!widget.options[index].disabled) _publish(index);
    }
  }

  void _publish(int index) {
    if (index < 0 ||
        index >= widget.options.length ||
        widget.options[index].disabled ||
        widget.disabled) {
      return;
    }
    _lastPublished = index;
    _selectedIndex = index;
    if (widget.value == null) setState(() => _internalIndex = index);
    widget.onChanged?.call(widget.options[index].value);
  }

  int _nearestEnabled(double position) {
    var best = _firstEnabled;
    if (best < 0) return 0;
    var distance = double.infinity;
    for (var i = 0; i < widget.options.length; i++) {
      if (widget.options[i].disabled) continue;
      final candidate = (i - position).abs();
      if (candidate < distance) {
        best = i;
        distance = candidate;
      }
    }
    return best;
  }

  void _settle(double target, {double velocity = 0}) {
    _activity(false);
    final interaction = ++_interaction;
    _wheelTimer?.cancel();
    _wheelTimer = null;
    _wheelTarget = null;
    _dragging = false;
    _tracking = !_reduce;
    final settledIndex = _nearestEnabled(
      target.clamp(0.0, math.max(0, widget.options.length - 1).toDouble()),
    );
    _publish(settledIndex);
    if (_reduce) {
      _position.value = settledIndex.toDouble();
      _tracking = false;
    } else {
      _position
          .animateTo(settledIndex.toDouble(), withVelocity: velocity)
          .whenCompleteOrCancel(() {
            if (mounted && interaction == _interaction) _tracking = false;
          });
    }
  }

  void _moveTo(int target) {
    if (widget.disabled || widget.options.isEmpty) return;
    _activity(false);
    _interaction++;
    _position.stop(canceled: true);
    _wheelTimer?.cancel();
    _wheelTarget = null;
    _dragging = false;
    _tracking = false;
    target = _nearestEnabled(target.toDouble());
    _publish(target);
    _lastPublished = target;
    if (_reduce) {
      _position.value = target.toDouble();
    } else {
      _position.animateTo(target.toDouble());
    }
  }

  void _onKey(KeyEvent event) {
    if (event is KeyUpEvent || widget.disabled || widget.options.isEmpty) {
      return;
    }
    final enabled = <int>[
      for (var i = 0; i < widget.options.length; i++)
        if (!widget.options[i].disabled) i,
    ];
    if (enabled.isEmpty) return;
    final current = enabled
        .indexOf(_selectedIndex)
        .clamp(0, enabled.length - 1);
    var next = current;
    final step = HardwareKeyboard.instance.isShiftPressed ? 5 : 1;
    switch (event.logicalKey) {
      case LogicalKeyboardKey.arrowDown:
      case LogicalKeyboardKey.arrowRight:
        next = current + step;
        break;
      case LogicalKeyboardKey.arrowUp:
      case LogicalKeyboardKey.arrowLeft:
        next = current - step;
        break;
      case LogicalKeyboardKey.pageDown:
        next = current + 5;
        break;
      case LogicalKeyboardKey.pageUp:
        next = current - 5;
        break;
      case LogicalKeyboardKey.home:
        next = 0;
        break;
      case LogicalKeyboardKey.end:
        next = enabled.length - 1;
        break;
      default:
        return;
    }
    next = next.clamp(0, enabled.length - 1);
    _moveTo(enabled[next]);
  }

  void _onPointerSignal(PointerSignalEvent event) {
    if (event is! PointerScrollEvent ||
        widget.disabled ||
        widget.options.isEmpty ||
        event.scrollDelta == Offset.zero) {
      return;
    }
    final delta = _horizontal
        ? (event.scrollDelta.dx.abs() > event.scrollDelta.dy.abs()
              ? event.scrollDelta.dx
              : event.scrollDelta.dy)
        : event.scrollDelta.dy;
    final current = _wheelTarget ?? _position.value;
    if ((current <= _firstEnabled && delta < 0) ||
        (current >= _lastEnabled && delta > 0)) {
      return;
    }
    GestureBinding.instance.pointerSignalResolver.register(event, (signal) {
      if (signal is! PointerScrollEvent) return;
      _wheelTimer?.cancel();
      if (_reduce) {
        _moveTo(_nearestEnabled(_selectedIndex + (delta.sign)));
        return;
      }
      _position.stop(canceled: true);
      _dragging = true;
      _activity(true);
      final target = (current + delta / _spacing).clamp(
        _firstEnabled.toDouble(),
        _lastEnabled.toDouble(),
      );
      _wheelTarget = target;
      _position.value = target;
      _tracking = true;
      _wheelTimer = Timer(_wheelSettleDelay, () => _settle(target));
    });
  }

  void _onPointerDown(PointerDownEvent event) {
    if (widget.disabled || widget.options.isEmpty || event.buttons != 1) return;
    _interaction++;
    _position.stop(canceled: true);
    _wheelTimer?.cancel();
    _wheelTarget = null;
    _dragging = true;
    _tracking = true;
    _activity(true);
    _dragStartCoordinate = _horizontal ? event.position.dx : event.position.dy;
    _lastCoordinate = _dragStartCoordinate;
    _dragStartPosition = _position.value;
    _lastTime = event.timeStamp;
    _velocity = 0;
    _focusNode.requestFocus();
  }

  void _onPointerMove(PointerMoveEvent event) {
    if (!_dragging) return;
    final coordinate = _horizontal ? event.position.dx : event.position.dy;
    final delta = coordinate - _dragStartCoordinate;
    final elapsed = (event.timeStamp - _lastTime).inMicroseconds / 1e6;
    if (elapsed > 0) {
      final instant = -((coordinate - _lastCoordinate) / _spacing) / elapsed;
      _velocity = _velocity * 0.35 + instant * 0.65;
    }
    _lastCoordinate = coordinate;
    _lastTime = event.timeStamp;
    final target = (_dragStartPosition - delta / _spacing).clamp(
      _firstEnabled.toDouble(),
      _lastEnabled.toDouble(),
    );
    _position.value = _reduce ? target.roundToDouble() : target;
  }

  void _onPointerUp(PointerEvent event) {
    if (!_dragging) return;
    final velocity = (event.timeStamp - _lastTime).inMilliseconds > 100
        ? 0.0
        : _velocity;
    _settle(
      _position.value + (_reduce ? 0 : velocity * _coastSeconds),
      velocity: velocity,
    );
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) =>
        _build(context, box.hasBoundedWidth ? box.maxWidth : 288),
  );

  double _textWidth(BuildContext context, String text, TextStyle style) {
    final painter = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    )..layout();
    final width = painter.width;
    painter.dispose();
    return width;
  }

  Widget _build(BuildContext context, double available) {
    final colors = BeuiColors.resolve(context);
    final reduce =
        motionFor(context, _glideSpring, isMovement: true) is NoMotion;
    if (reduce != _reduce) {
      _reduce = reduce;
      if (reduce) _position.value = _selectedIndex.toDouble();
    }
    final rowHeight = math.max(
      32,
      widget.itemHeight.isFinite ? widget.itemHeight : 48,
    );
    final textStyle = DefaultTextStyle.of(context).style.merge(
      TextStyle(
        fontSize: 24,
        height: 32 / 24, // text-2xl
        fontWeight: FontWeight.w300,
        color: colors.mutedForeground,
      ),
    );
    _widestLabel = widget.options.fold(
      0,
      (widest, option) => math.max(
        widest,
        _textWidth(context, option.label, textStyle) + _labelPadding.horizontal,
      ),
    );
    final lineHeight = MediaQuery.textScalerOf(context).scale(24) * 32 / 24;
    final labelHeight = lineHeight + _labelPadding.vertical;
    // Sideways, no more choices than the width has room for.
    final shown = _horizontal
        ? math.min(_count.toDouble(), math.max(1.0, available / _spacing))
        : _count.toDouble();
    final height =
        (_horizontal
                ? math
                      .max(
                        rowHeight * 2,
                        _radius *
                                (1 -
                                    math.cos(
                                      math.min(
                                        1.35,
                                        shown * _spacing / (2 * _radius),
                                      ),
                                    )) +
                            rowHeight +
                            24,
                      )
                      .ceilToDouble()
                : _count * rowHeight)
            .toDouble();
    final width = _horizontal ? null : available;
    // Where the labels begin: 42% in, or less where the longest one and its
    // bracket need the room (source `verticalInset`).
    final inset = math.max(
      _bracketSpace,
      math.min(available * 0.42, available - _widestLabel - _bracketSpace),
    );
    final anchorX = _horizontal
        ? 0.0
        : widget.side == BeuiArcPickerSide.left
        ? available - inset
        : inset;
    final t = BeuiTranslator.of(
      context,
      'arcPicker',
      beuiArcPickerMessages,
      widget.labels,
    );
    final picker = Semantics(
      container: true,
      explicitChildNodes: true,
      label: widget.semanticLabel ?? t('label'),
      hint: t(_horizontal ? 'instructionsHorizontal' : 'instructionsVertical'),
      enabled: !widget.disabled,
      focusable: !widget.disabled,
      focused: widget.disabled ? null : _focused,
      child: Focus(
        focusNode: _focusNode,
        canRequestFocus: !widget.disabled,
        // The picker around it is the named stop.
        includeSemantics: false,
        onKeyEvent: (node, event) {
          final old = _selectedIndex;
          _onKey(event);
          return old != _selectedIndex
              ? KeyEventResult.handled
              : KeyEventResult.ignored;
        },
        onFocusChange: (value) => setState(() => _focused = value),
        child: Listener(
          onPointerSignal: _onPointerSignal,
          onPointerDown: _onPointerDown,
          onPointerMove: _onPointerMove,
          onPointerUp: _onPointerUp,
          onPointerCancel: _onPointerUp,
          child: SizedBox(
            width: width,
            height: height,
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(4),
                boxShadow: _focusVisible
                    ? [BoxShadow(color: colors.focusRing, spreadRadius: 2)]
                    : null,
              ),
              child: ShaderMask(
                // Source: the labels fade out over the first and last 12%. The focus ring
                // stays outside the mask, whole.
                blendMode: BlendMode.dstIn,
                shaderCallback: LinearGradient(
                  begin: _horizontal
                      ? Alignment.centerLeft
                      : Alignment.topCenter,
                  end: _horizontal
                      ? Alignment.centerRight
                      : Alignment.bottomCenter,
                  colors: const [
                    Color(0x00000000),
                    Color(0xFF000000),
                    Color(0xFF000000),
                    Color(0x00000000),
                  ],
                  stops: const [0, 0.12, 0.88, 1],
                ).createShader,
                child: ClipRect(
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      for (
                        var index = 0;
                        index < widget.options.length;
                        index++
                      )
                        AnimatedBuilder(
                          animation: _position,
                          builder: (context, _) {
                            final at = _position.value;
                            final distance = index - at;
                            final angle = (distance * _spacing / _radius).clamp(
                              -1.5,
                              1.5,
                            );
                            final bend = _radius * (1 - math.cos(angle));
                            final along = _radius * math.sin(angle);
                            final dx = _horizontal
                                ? along
                                : widget.side == BeuiArcPickerSide.left
                                ? bend
                                : -bend;
                            final dy = _horizontal
                                ? (widget.side == BeuiArcPickerSide.top
                                      ? bend
                                      : -bend)
                                : along;
                            final centerY = _horizontal
                                ? widget.side == BeuiArcPickerSide.top
                                      ? 36.0
                                      : height - 36
                                : height / 2;
                            final centerX = anchorX;
                            final selected = index == _activeIndex;
                            final option = widget.options[index];
                            final visibleOpacity =
                                (((shown / 2 + 0.5 - distance.abs()) / 1.5)
                                        .clamp(0, 1))
                                    .toDouble();
                            final rotation =
                                widget.side == BeuiArcPickerSide.left ||
                                    widget.side == BeuiArcPickerSide.bottom
                                ? -angle
                                : angle;
                            final maxWidth = math.max(
                              0.0,
                              available - (_horizontal ? 64 : 48),
                            );
                            return Positioned(
                              left: _horizontal ? 0 : centerX + dx,
                              right: _horizontal ? 0 : null,
                              top: centerY + dy - labelHeight / 2,
                              height: labelHeight,
                              width: _horizontal ? null : maxWidth,
                              child: Transform.translate(
                                offset: _horizontal
                                    ? Offset(dx, 0)
                                    : Offset(
                                        widget.side == BeuiArcPickerSide.left
                                            ? -maxWidth
                                            : 0,
                                        0,
                                      ),
                                child: Transform.rotate(
                                  angle: rotation,
                                  // It pivots on the end by the bracket.
                                  alignment: _horizontal
                                      ? Alignment.center
                                      : widget.side == BeuiArcPickerSide.left
                                      ? Alignment.centerRight
                                      : Alignment.centerLeft,
                                  child: Opacity(
                                    opacity: widget.disabled
                                        ? visibleOpacity * 0.5
                                        : visibleOpacity *
                                              (option.disabled ? 0.35 : 1),
                                    child: Align(
                                      alignment: _horizontal
                                          ? Alignment.center
                                          : widget.side ==
                                                BeuiArcPickerSide.left
                                          ? Alignment.centerRight
                                          : Alignment.centerLeft,
                                      child: ConstrainedBox(
                                        constraints: BoxConstraints(
                                          maxWidth: maxWidth,
                                        ),
                                        child: Semantics(
                                          inMutuallyExclusiveGroup: true,
                                          checked: selected,
                                          enabled:
                                              !widget.disabled &&
                                              !option.disabled,
                                          child: GestureDetector(
                                            behavior: HitTestBehavior.opaque,
                                            onTap:
                                                widget.disabled ||
                                                    option.disabled
                                                ? null
                                                : () => _moveTo(index),
                                            child: Padding(
                                              padding: _labelPadding,
                                              child: Text(
                                                option.label,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                textAlign: _horizontal
                                                    ? TextAlign.center
                                                    : widget.side ==
                                                          BeuiArcPickerSide.left
                                                    ? TextAlign.right
                                                    : TextAlign.left,
                                                style: textStyle.copyWith(
                                                  color: selected
                                                      ? colors.primary
                                                      : colors.mutedForeground,
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                      AnimatedBuilder(
                        animation: _position,
                        builder: (context, _) {
                          final text = widget.options.isEmpty
                              ? null
                              : widget.options[_activeIndex].label;
                          // The frame spans the label with its padding.
                          final textWidth = text == null
                              ? 0.0
                              : math.min(
                                  _textWidth(context, text, textStyle) +
                                      _labelPadding.horizontal,
                                  math.max(0.0, available - 48),
                                );
                          final bracketWidth = _textWidth(
                            context,
                            '[',
                            textStyle,
                          );
                          final verticalCenter =
                              (_horizontal
                                      ? (widget.side == BeuiArcPickerSide.top
                                            ? 36.0
                                            : height - 36)
                                      : height / 2)
                                  .toDouble();
                          final bracketMotion = motionFor(
                            context,
                            beuiSpringLayout,
                            isMovement: true,
                          );
                          Widget buildBracket(double animatedTextWidth) {
                            final expansion = reduce
                                ? 0.0
                                : _expansion.value.clamp(0.0, 1.0);
                            final gap = _bracketGap + 6 * expansion;
                            Widget bracket(String text) => Transform.scale(
                              scaleY: 1 - .08 * expansion,
                              child: Text(
                                text,
                                style: textStyle.copyWith(
                                  color: colors.primary,
                                ),
                              ),
                            );
                            final x = _horizontal
                                ? 0.0
                                : widget.side == BeuiArcPickerSide.right
                                ? anchorX - bracketWidth - gap
                                : anchorX -
                                      animatedTextWidth -
                                      bracketWidth -
                                      gap;
                            return Positioned(
                              left: _horizontal ? 0 : x,
                              right: _horizontal ? 0 : null,
                              top: verticalCenter - lineHeight / 2,
                              child: ExcludeSemantics(
                                child: IgnorePointer(
                                  child: Opacity(
                                    opacity: text == null ? 0 : 0.85,
                                    // A label as wide as the picker pushes the brackets
                                    // past its edge, where they are clipped.
                                    child: OverflowBox(
                                      fit: OverflowBoxFit.deferToChild,
                                      maxWidth: double.infinity,
                                      alignment: _horizontal
                                          ? Alignment.center
                                          : Alignment.centerLeft,
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          bracket('['),
                                          SizedBox(width: gap),
                                          SizedBox(width: animatedTextWidth),
                                          SizedBox(width: gap),
                                          bracket(']'),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            );
                          }

                          if (bracketMotion is NoMotion) {
                            return buildBracket(textWidth);
                          }
                          return SingleMotionBuilder(
                            value: textWidth,
                            motion: bracketMotion,
                            builder: (context, animatedTextWidth, _) =>
                                buildBracket(animatedTextWidth),
                          );
                        },
                      ),
                      if (widget.options.isEmpty)
                        Center(
                          child: Text(
                            t('empty'),
                            style: TextStyle(color: colors.mutedForeground),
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
    return _horizontal ? picker : Align(widthFactor: 1, child: picker);
  }
}
