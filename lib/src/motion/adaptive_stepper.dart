import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../locale/beui_locale.dart';
import '../theme/beui_colors.dart';
import '../tokens/icons.dart';
import '../tokens/motion.dart';
import '_announcer.dart';
import '_engine.dart';
import '_input_modality.dart';

const _liquidMotion = CurvedMotion(
  Duration(milliseconds: 600),
  Cubic(0.22, 1.3, 0.71, 1),
);

/// English strings for [BeuiAdaptiveStepper]. Override per instance with
/// `labels`, or app-wide with `BeuiLocaleProvider`.
///
/// Namespace `adaptiveStepper`, the same keys as the source's
/// `adaptiveStepperMessages`. `{label}` is the group's name and `{value}` the
/// value as read out, so the group's summary is one spoken sentence.
const Map<String, String> beuiAdaptiveStepperMessages = {
  'label': 'Quantity',
  'summary': '{label}. Current value: {value}',
  'decrease': 'Decrease value',
  'increase': 'Increase value',
};

/// A bounded quantity control whose value surface expands into unavailable
/// actions while preserving a fixed footprint.
///
/// Compose [BeuiAdaptiveStepperDecrement], [BeuiAdaptiveStepperValue], and
/// [BeuiAdaptiveStepperIncrement] as [children]. Supply [value] and
/// [onChanged] for controlled state, or seed [defaultValue] for internal state.
/// Values are clamped to [min] and [max].
class BeuiAdaptiveStepper extends StatefulWidget {
  /// Creates a composable adaptive stepper.
  const BeuiAdaptiveStepper({
    required this.children,
    this.value,
    this.defaultValue = 0,
    this.onChanged,
    this.min = 0,
    this.max = 10,
    this.step = 1,
    this.disabled = false,
    this.formatValueText,
    this.semanticLabel,
    this.labels,
    super.key,
  });

  /// The three stepper parts, typically in decrement/value/increment order.
  final List<Widget> children;

  /// The controlled value. When null, the stepper holds its own state.
  final double? value;

  /// Initial value for the uncontrolled stepper.
  final double defaultValue;

  /// Called after an enabled action changes the value.
  final ValueChanged<double>? onChanged;

  /// Lower inclusive bound.
  final double min;

  /// Upper inclusive bound.
  final double max;

  /// Positive step size. Non-positive or non-finite values use 1.
  final double step;

  /// Disables both actions.
  final bool disabled;

  /// Formats the value announced by assistive technology.
  final String Function(double value)? formatValueText;

  /// Accessible name for the quantity control. Defaults to the `label` string
  /// (`Quantity`).
  final String? semanticLabel;

  /// Overrides any built-in string (see [beuiAdaptiveStepperMessages]). A
  /// [semanticLabel] passed directly wins over these.
  final BeuiMessages? labels;

  @override
  State<BeuiAdaptiveStepper> createState() => _BeuiAdaptiveStepperState();
}

class _BeuiAdaptiveStepperState extends State<BeuiAdaptiveStepper> {
  late double _internalValue;
  int _direction = 0;
  final FocusNode _decrementFocus = FocusNode(debugLabel: 'Decrease value');
  final FocusNode _incrementFocus = FocusNode(debugLabel: 'Increase value');

  double get _lower => widget.min.isFinite ? widget.min : 0;
  double get _upper {
    final supplied = widget.max.isFinite ? widget.max : _lower;
    return supplied < _lower ? _lower : supplied;
  }

  double get _stride =>
      widget.step.isFinite && widget.step > 0 ? widget.step : 1;
  double get _value => _clamp(widget.value ?? _internalValue, _lower, _upper);
  bool get _atMin => _value <= _lower;
  bool get _atMax => _value >= _upper;

  @override
  void initState() {
    super.initState();
    final initial = widget.defaultValue.isFinite ? widget.defaultValue : _lower;
    _internalValue = _clamp(initial, _lower, _upper);
  }

  @override
  void dispose() {
    _decrementFocus.dispose();
    _incrementFocus.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant BeuiAdaptiveStepper oldWidget) {
    super.didUpdateWidget(oldWidget);
    // A controlled value that goes back to null clears what was held for it:
    // the uncontrolled value restarts from the default.
    if (oldWidget.value != null && widget.value == null) {
      final initial = widget.defaultValue.isFinite
          ? widget.defaultValue
          : _lower;
      _internalValue = _clamp(initial, _lower, _upper);
    }
    if (oldWidget.value != null && widget.value != null) {
      if (widget.value! > oldWidget.value!) {
        _direction = 1;
      } else if (widget.value! < oldWidget.value!) {
        _direction = -1;
      }
    }
  }

  double _nextValue(bool increase) {
    final value = _value;
    final difference = value - _lower;
    final offset = difference.isFinite
        ? difference / _stride
        : value / _stride - _lower / _stride;
    final index = increase
        ? (offset + 1e-10).floorToDouble() + 1
        : (offset - 1e-10).ceilToDouble() - 1;
    var raw = _lower + index * _stride;
    if (!raw.isFinite) {
      raw = (_lower / _stride + index) * _stride;
    }
    return _clamp(double.parse(raw.toStringAsFixed(10)), _lower, _upper);
  }

  void _step(bool increase, {required bool restoreFocus}) {
    if (widget.disabled || (increase ? _atMax : _atMin)) return;
    final next = _nextValue(increase);
    if (next == _value) return;
    setState(() {
      _direction = increase ? 1 : -1;
      if (widget.value == null) _internalValue = next;
    });
    widget.onChanged?.call(next);

    if (!restoreFocus) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (increase && _value >= _upper) {
        _decrementFocus.requestFocus();
      } else if (!increase && _value <= _lower) {
        _incrementFocus.requestFocus();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = BeuiTranslator.of(
      context,
      'adaptiveStepper',
      beuiAdaptiveStepperMessages,
      widget.labels,
    );
    final displayValue = _value == _value.truncateToDouble()
        ? _value.toInt().toString()
        : _value.toString();
    // The value through the provider's number formatter, when there is one.
    final valueText =
        widget.formatValueText?.call(_value) ??
        t.formatNumber?.call(_value) ??
        displayValue;
    return _AdaptiveStepperScope(
      value: _value,
      displayValue: displayValue,
      valueText: valueText,
      direction: _direction,
      atMin: _atMin,
      atMax: _atMax,
      disabled: widget.disabled,
      decrementFocus: _decrementFocus,
      incrementFocus: _incrementFocus,
      decrement: (keyboard) => _step(false, restoreFocus: keyboard),
      increment: (keyboard) => _step(true, restoreFocus: keyboard),
      t: t,
      child: Semantics(
        container: true,
        explicitChildNodes: true,
        // The group reads its summary: its name, then the current value.
        label: t('summary', {
          'label': widget.semanticLabel ?? t('label'),
          'value': valueText,
        }),
        enabled: !widget.disabled,
        child: SizedBox(
          width: 216,
          height: 48,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              _StepperLiquid(atMin: _atMin, atMax: _atMax),
              ...widget.children,
            ],
          ),
        ),
      ),
    );
  }
}

class _AdaptiveStepperScope extends InheritedWidget {
  const _AdaptiveStepperScope({
    required this.value,
    required this.displayValue,
    required this.valueText,
    required this.direction,
    required this.atMin,
    required this.atMax,
    required this.disabled,
    required this.decrementFocus,
    required this.incrementFocus,
    required this.decrement,
    required this.increment,
    required this.t,
    required super.child,
  });

  final double value;
  final String displayValue;
  final String valueText;
  final int direction;
  final bool atMin;
  final bool atMax;
  final bool disabled;
  final FocusNode decrementFocus;
  final FocusNode incrementFocus;
  final ValueChanged<bool> decrement;
  final ValueChanged<bool> increment;
  final BeuiTranslator t;

  static _AdaptiveStepperScope of(BuildContext context) {
    final scope = context
        .dependOnInheritedWidgetOfExactType<_AdaptiveStepperScope>();
    assert(
      scope != null,
      'Adaptive stepper parts must be inside BeuiAdaptiveStepper',
    );
    return scope!;
  }

  @override
  bool updateShouldNotify(_AdaptiveStepperScope oldWidget) =>
      value != oldWidget.value ||
      displayValue != oldWidget.displayValue ||
      valueText != oldWidget.valueText ||
      direction != oldWidget.direction ||
      atMin != oldWidget.atMin ||
      atMax != oldWidget.atMax ||
      disabled != oldWidget.disabled ||
      t.labels != oldWidget.t.labels ||
      t.provided != oldWidget.t.provided ||
      t.formatNumber != oldWidget.t.formatNumber;
}

/// The decrement action, labelled “Decrease value”.
class BeuiAdaptiveStepperDecrement extends StatelessWidget {
  /// Creates the decrement action. An optional [child] replaces its icon.
  const BeuiAdaptiveStepperDecrement({this.child, super.key});

  /// Optional custom icon or action content.
  final Widget? child;

  @override
  Widget build(BuildContext context) => _AdaptiveStepperAction(
    increase: false,
    child: child ?? const Icon(LucideIcons.minus, size: 20),
  );
}

/// The live value surface, which expands to occupy space freed by a bound.
class BeuiAdaptiveStepperValue extends StatelessWidget {
  /// Creates the displayed value.
  ///
  /// When [builder] is provided, it receives the effective clamped value and
  /// returns decorative content. Keep the builder pure; it must not mutate
  /// state, invoke stepper actions, or request focus. Its returned widgets are
  /// excluded from normal semantics, focus traversal, and pointer handling,
  /// but those wrappers do not sandbox arbitrary side effects in the builder.
  const BeuiAdaptiveStepperValue({this.builder, super.key});

  /// Builds decorative value content from the effective clamped value.
  ///
  /// The result is displayed inside the existing value surface. The value
  /// surface owns the numeric transition identity, while the parent stepper
  /// remains responsible for spoken value text and all actions.
  final Widget Function(BuildContext context, double effectiveClampedValue)?
  builder;

  @override
  Widget build(BuildContext context) {
    final scope = _AdaptiveStepperScope.of(context);
    final valueBuilder = builder;
    final customValue = valueBuilder?.call(context, scope.value);
    final reduce = MediaQuery.disableAnimationsOf(context);
    final colors = BeuiColors.resolve(context);
    final rect = _valueRect(scope);
    final movement = motionFor(context, _liquidMotion, isMovement: true);

    Widget output(Rect target) => Positioned.fromRect(
      rect: target,
      child: Semantics(
        label: scope.valueText,
        value: scope.valueText,
        child: Stack(
          fit: StackFit.expand,
          children: [
            // A live region around a box with no text never speaks. The
            // announcer says each new value.
            Positioned(left: 0, top: 0, child: BeuiAnnouncer(scope.valueText)),
            ExcludeSemantics(
              child: valueBuilder == null
                  ? Center(
                      // The buttons fix the height, so very large text shrinks to
                      // it rather than losing its top and bottom.
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: AnimatedSwitcher(
                          duration: Duration(milliseconds: reduce ? 0 : 180),
                          reverseDuration: Duration(
                            milliseconds: reduce ? 0 : 120,
                          ),
                          switchInCurve: beuiEaseOut,
                          switchOutCurve: beuiEaseOut,
                          transitionBuilder: (child, animation) {
                            final distance = reduce
                                ? 0.0
                                : scope.direction * 0.32;
                            final exiting =
                                animation.status == AnimationStatus.reverse;
                            return FadeTransition(
                              opacity: animation,
                              child: SlideTransition(
                                position: Tween<Offset>(
                                  begin: exiting
                                      ? Offset.zero
                                      : Offset(0, distance),
                                  end: exiting
                                      ? Offset(0, -distance)
                                      : Offset.zero,
                                ).animate(animation),
                                child: child,
                              ),
                            );
                          },
                          child: Text(
                            scope.displayValue,
                            key: ValueKey<String>(scope.displayValue),
                            maxLines: 1,
                            overflow: TextOverflow.fade,
                            softWrap: false,
                            style: TextStyle(
                              color: colors.foreground,
                              fontSize: 18,
                              fontWeight: FontWeight.w500,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        ),
                      ),
                    )
                  : ExcludeFocus(
                      child: IgnorePointer(
                        child: Center(
                          child: _AdaptiveStepperCustomValueSwitcher(
                            value: scope.value,
                            reduce: reduce,
                            child: DefaultTextStyle.merge(
                              style: TextStyle(
                                color: colors.foreground,
                                fontSize: 18,
                                fontWeight: FontWeight.w500,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                              child: customValue!,
                            ),
                          ),
                        ),
                      ),
                    ),
            ),
          ],
        ),
      ),
    );

    if (reduce) return output(rect);
    return MotionBuilder<Rect>(
      value: rect,
      motion: movement,
      converter: const RectMotionConverter(),
      builder: (context, current, _) => output(current),
    );
  }
}

class _AdaptiveStepperCustomValueSwitcher extends StatefulWidget {
  const _AdaptiveStepperCustomValueSwitcher({
    required this.value,
    required this.reduce,
    required this.child,
  });

  final double value;
  final bool reduce;
  final Widget child;

  @override
  State<_AdaptiveStepperCustomValueSwitcher> createState() =>
      _AdaptiveStepperCustomValueSwitcherState();
}

class _AdaptiveStepperCustomValueSwitcherState
    extends State<_AdaptiveStepperCustomValueSwitcher> {
  int _nextId = 0;
  late List<_CustomValueEntry> _entries;

  @override
  void initState() {
    super.initState();
    _entries = [
      _CustomValueEntry(id: _nextId++, child: widget.child, animateIn: false),
    ];
  }

  @override
  void didUpdateWidget(_AdaptiveStepperCustomValueSwitcher oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.reduce != widget.reduce && widget.reduce) {
      _entries = [
        _CustomValueEntry(
          id: _entries.last.id,
          child: widget.child,
          animateIn: false,
        ),
      ];
    } else if (oldWidget.reduce != widget.reduce) {
      _entries = [
        for (final entry in _entries)
          entry.id == _entries.last.id
              ? entry.copyWith(child: widget.child, animateIn: false)
              : entry,
      ];
    } else if (oldWidget.value != widget.value) {
      if (widget.reduce) {
        _entries = [
          _CustomValueEntry(
            id: _nextId++,
            child: widget.child,
            animateIn: false,
          ),
        ];
      } else {
        _entries = [
          for (final entry in _entries) entry.copyWith(exiting: true),
          _CustomValueEntry(
            id: _nextId++,
            child: widget.child,
            animateIn: true,
          ),
        ];
      }
    } else {
      _entries = [
        for (final entry in _entries)
          if (entry.id == _entries.last.id)
            entry.copyWith(child: widget.child)
          else
            entry,
      ];
    }
  }

  @override
  Widget build(BuildContext context) => Stack(
    alignment: Alignment.center,
    children: [
      for (final entry in _entries)
        _AdaptiveStepperCustomValueEntry(
          key: ValueKey<int>(entry.id),
          entry: entry,
          reduce: widget.reduce,
          onExitComplete: () {
            if (!mounted) return;
            setState(() {
              _entries = _entries
                  .where((candidate) => candidate.id != entry.id)
                  .toList();
            });
          },
        ),
    ],
  );
}

class _CustomValueEntry {
  const _CustomValueEntry({
    required this.id,
    required this.child,
    required this.animateIn,
    this.exiting = false,
  });

  final int id;
  final Widget child;
  final bool animateIn;
  final bool exiting;

  _CustomValueEntry copyWith({Widget? child, bool? animateIn, bool? exiting}) =>
      _CustomValueEntry(
        id: id,
        child: child ?? this.child,
        animateIn: animateIn ?? this.animateIn,
        exiting: exiting ?? this.exiting,
      );
}

class _AdaptiveStepperCustomValueEntry extends StatefulWidget {
  const _AdaptiveStepperCustomValueEntry({
    required this.entry,
    required this.reduce,
    required this.onExitComplete,
    super.key,
  });

  final _CustomValueEntry entry;
  final bool reduce;
  final VoidCallback onExitComplete;

  @override
  State<_AdaptiveStepperCustomValueEntry> createState() =>
      _AdaptiveStepperCustomValueEntryState();
}

class _AdaptiveStepperCustomValueEntryState
    extends State<_AdaptiveStepperCustomValueEntry> {
  Timer? _exitTimer;

  @override
  void initState() {
    super.initState();
    if (widget.entry.exiting) _scheduleExit();
  }

  @override
  void didUpdateWidget(_AdaptiveStepperCustomValueEntry oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!oldWidget.entry.exiting && widget.entry.exiting) _scheduleExit();
  }

  void _scheduleExit() {
    _exitTimer?.cancel();
    _exitTimer = Timer(const Duration(milliseconds: 120), () {
      if (mounted) widget.onExitComplete();
    });
  }

  @override
  void dispose() {
    _exitTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final exiting = widget.entry.exiting;
    if (widget.reduce) {
      return exiting ? const SizedBox.shrink() : widget.entry.child;
    }
    return MotionBuilder<Offset>(
      from: widget.entry.animateIn && !exiting ? const Offset(0.35, 2) : null,
      value: exiting ? const Offset(0, 2) : const Offset(1, 0),
      motion: CurvedMotion(
        Duration(milliseconds: exiting ? 120 : 180),
        beuiEaseOut,
      ),
      converter: const OffsetMotionConverter(),
      builder: (context, channel, child) => Opacity(
        opacity: channel.dx,
        child: ImageFiltered(
          imageFilter: ui.ImageFilter.blur(
            sigmaX: channel.dy,
            sigmaY: channel.dy,
          ),
          child: child,
        ),
      ),
      child: widget.entry.child,
    );
  }
}

/// The increment action, labelled “Increase value”.
class BeuiAdaptiveStepperIncrement extends StatelessWidget {
  /// Creates the increment action. An optional [child] replaces its icon.
  const BeuiAdaptiveStepperIncrement({this.child, super.key});

  /// Optional custom icon or action content.
  final Widget? child;

  @override
  Widget build(BuildContext context) => _AdaptiveStepperAction(
    increase: true,
    child: child ?? const Icon(LucideIcons.plus, size: 20),
  );
}

class _AdaptiveStepperAction extends StatefulWidget {
  const _AdaptiveStepperAction({required this.increase, required this.child});

  final bool increase;
  final Widget child;

  @override
  State<_AdaptiveStepperAction> createState() => _AdaptiveStepperActionState();
}

class _AdaptiveStepperActionState extends State<_AdaptiveStepperAction> {
  bool _hovered = false;
  bool _inputFocused = false;
  bool _pressed = false;

  @override
  void initState() {
    super.initState();
    BeuiInputModality.attach();
    BeuiInputModality.keyboard.addListener(_onModality);
  }

  @override
  void dispose() {
    BeuiInputModality.keyboard.removeListener(_onModality);
    BeuiInputModality.detach();
    super.dispose();
  }

  void _onModality() {
    if (_inputFocused && mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final scope = _AdaptiveStepperScope.of(context);
    final reduce = MediaQuery.disableAnimationsOf(context);
    final colors = BeuiColors.resolve(context);
    final hidden = widget.increase ? scope.atMax : scope.atMin;
    final focusNode = widget.increase
        ? scope.incrementFocus
        : scope.decrementFocus;
    final x = widget.increase
        ? (hidden ? 136.0 : 168.0)
        : (hidden ? 32.0 : 0.0);
    final rect = Rect.fromLTWH(x, 0, 48, 48);
    final movement = motionFor(context, _liquidMotion, isMovement: true);
    final label = scope.t(widget.increase ? 'increase' : 'decrease');
    // Focus shows as a ring only when the keyboard moved it.
    final focusVisible = _inputFocused && BeuiInputModality.keyboard.value;

    Widget actionAt(Rect target) {
      final action = FocusableActionDetector(
        enabled: !scope.disabled && !hidden,
        focusNode: focusNode,
        mouseCursor: scope.disabled || hidden
            ? SystemMouseCursors.basic
            : SystemMouseCursors.click,
        shortcuts: const <ShortcutActivator, Intent>{
          SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
          SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
        },
        actions: <Type, Action<Intent>>{
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              if (!scope.disabled && !hidden) {
                (widget.increase ? scope.increment : scope.decrement)(true);
              }
              return null;
            },
          ),
        },
        onFocusChange: (value) => setState(() => _inputFocused = value),
        child: Listener(
          onPointerDown: (_) => setState(() => _pressed = true),
          onPointerUp: (_) => setState(() => _pressed = false),
          onPointerCancel: (_) => setState(() => _pressed = false),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: scope.disabled || hidden
                ? null
                : () => (widget.increase ? scope.increment : scope.decrement)(
                    false,
                  ),
            child: MouseRegion(
              onEnter: (_) => setState(() => _hovered = true),
              onExit: (_) => setState(() => _hovered = false),
              child: AnimatedOpacity(
                opacity: hidden ? 0 : 1,
                duration: Duration(milliseconds: reduce ? 0 : 150),
                curve: beuiEaseOut,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 120),
                  decoration: BoxDecoration(
                    color: !hidden && _hovered
                        ? colors.muted
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(
                      color: focusVisible
                          ? colors.focusRing
                          : Colors.transparent,
                      width: focusVisible ? 2 : 1,
                    ),
                  ),
                  child: Center(
                    child: SingleMotionBuilder(
                      value: _pressed && !reduce && !hidden ? 0.94 : 1.0,
                      motion: motionFor(
                        context,
                        beuiSpringPress,
                        isMovement: true,
                      ),
                      builder: (context, scale, _) => Transform.scale(
                        scale: scale,
                        child: IconTheme(
                          data: IconThemeData(
                            color: scope.disabled
                                ? colors.foreground.withValues(alpha: 0.5)
                                : colors.foreground,
                            size: 20,
                          ),
                          // The glyph blurs to 2px as it goes.
                          child: TweenAnimationBuilder<double>(
                            tween: Tween(end: hidden ? beuiBlurSigma(2) : 0),
                            duration: Duration(milliseconds: reduce ? 0 : 150),
                            curve: beuiEaseOut,
                            child: widget.child,
                            builder: (context, sigma, child) => ImageFiltered(
                              enabled: sigma > 0.05,
                              imageFilter: ui.ImageFilter.blur(
                                sigmaX: sigma,
                                sigmaY: sigma,
                                tileMode: TileMode.decal,
                              ),
                              child: child,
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
        ),
      );
      return Positioned.fromRect(
        rect: target,
        child: hidden
            ? ExcludeSemantics(child: action)
            : Semantics(
                container: true,
                button: true,
                label: label,
                enabled: !scope.disabled,
                focused: scope.disabled ? null : _inputFocused,
                onFocus: scope.disabled ? null : focusNode.requestFocus,
                onTap: scope.disabled
                    ? null
                    : () => (widget.increase
                          ? scope.increment
                          : scope.decrement)(false),
                child: ExcludeSemantics(child: action),
              ),
      );
    }

    if (reduce) return actionAt(rect);
    return MotionBuilder<Rect>(
      value: rect,
      motion: movement,
      converter: const RectMotionConverter(),
      builder: (context, current, _) => actionAt(current),
    );
  }
}

Rect _valueRect(_AdaptiveStepperScope scope) {
  if (scope.atMin && scope.atMax) return const Rect.fromLTWH(0, 0, 216, 48);
  if (scope.atMin) return const Rect.fromLTWH(0, 0, 152, 48);
  if (scope.atMax) return const Rect.fromLTWH(64, 0, 152, 48);
  return const Rect.fromLTWH(64, 0, 88, 48);
}

double _clamp(double value, double lower, double upper) {
  final finite = value.isFinite ? value : lower;
  return finite.clamp(lower, upper).toDouble();
}

class _StepperLiquid extends StatelessWidget {
  const _StepperLiquid({required this.atMin, required this.atMax});
  final bool atMin;
  final bool atMax;

  @override
  Widget build(BuildContext context) {
    final colors = BeuiColors.resolve(context);
    final motion = motionFor(context, _liquidMotion, isMovement: true);
    final value = atMin && atMax
        ? const Rect.fromLTWH(0, 0, 216, 48)
        : atMin
        ? const Rect.fromLTWH(0, 0, 152, 48)
        : atMax
        ? const Rect.fromLTWH(64, 0, 152, 48)
        : const Rect.fromLTWH(64, 0, 88, 48);
    return MotionBuilder<Rect>(
      value: value,
      motion: motion,
      converter: const RectMotionConverter(),
      builder: (context, center, _) => SingleMotionBuilder(
        value: atMin ? 32 : 0,
        motion: motion,
        builder: (context, left, _) => SingleMotionBuilder(
          value: atMax ? 136 : 168,
          motion: motion,
          builder: (context, right, _) => IgnorePointer(
            child: CustomPaint(
              size: const Size(216, 48),
              painter: _LiquidPainter(
                rects: [
                  Rect.fromLTWH(left, 0, 48, 48),
                  center,
                  Rect.fromLTWH(right, 0, 48, 48),
                ],
                fill: colors.background,
                edge: colors.foreground.withValues(alpha: .08),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _LiquidPainter extends CustomPainter {
  const _LiquidPainter({
    required this.rects,
    required this.fill,
    required this.edge,
  });
  final List<Rect> rects;
  final Color fill;
  final Color edge;

  ColorFilter _alpha(double slope, double intercept) => ColorFilter.matrix([
    1,
    0,
    0,
    0,
    0,
    0,
    1,
    0,
    0,
    0,
    0,
    0,
    1,
    0,
    0,
    0,
    0,
    0,
    slope,
    intercept * 255,
  ]);

  @override
  void paint(Canvas canvas, Size size) {
    final bounds = (Offset.zero & size).inflate(48);
    // With no tile mode the blur smears its edge pixels outward, and the
    // threshold turns the smear into hard corners.
    final blur = ui.ImageFilter.blur(
      sigmaX: 8,
      sigmaY: 8,
      tileMode: TileMode.decal,
    );
    // The threshold is a layer of its own, not composed with the blur: Impeller
    // blurs at a low resolution, and a composed threshold would turn those
    // large pixels into a blocky, broken edge.
    void shapes(ColorFilter threshold, BlendMode blend) {
      canvas.saveLayer(
        bounds,
        Paint()
          ..colorFilter = threshold
          ..blendMode = blend,
      );
      canvas.saveLayer(bounds, Paint()..imageFilter = blur);
      for (final rect in rects) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(rect, const Radius.circular(24)),
          Paint()..color = Colors.white,
        );
      }
      canvas.restore();
      canvas.restore();
    }

    final goo = _alpha(22, -8.67);
    canvas.saveLayer(bounds, Paint());
    shapes(goo, BlendMode.srcOver);
    canvas.drawRect(
      bounds,
      Paint()
        ..color = fill
        ..blendMode = BlendMode.srcIn,
    );
    canvas.restore();

    // The 1px edge: the shape, less the same shape cut 1px further in. The blur
    // rises by about 0.05 a pixel at the edge, so that is a threshold 22 * 0.05
    // higher. The source erodes the shape instead.
    canvas.saveLayer(bounds, Paint());
    shapes(goo, BlendMode.srcOver);
    shapes(_alpha(22, -9.77), BlendMode.dstOut);
    canvas.drawRect(
      bounds,
      Paint()
        ..color = edge
        ..blendMode = BlendMode.srcIn,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_LiquidPainter oldDelegate) =>
      fill != oldDelegate.fill ||
      edge != oldDelegate.edge ||
      List.generate(
        rects.length,
        (i) => rects[i] != oldDelegate.rects[i],
      ).any((changed) => changed);
}
