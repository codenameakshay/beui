import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';

import '_focus_ring.dart';
import '../theme/beui_colors.dart';
import '../tokens/motion.dart';
import '_engine.dart';
import '_input_modality.dart';

/// Ring stroke width — the source's `border-2`.
const double _borderWidth = 2;

/// The source's `inset-1` on the dot. CSS resolves `inset` against the ring's
/// *padding* box, i.e. inside the 2px border, so the dot is inset by
/// `_borderWidth + _inset` from the ring's outer edge: a 20px ring yields an
/// 8px dot (20 − 2×(2+4)), not 12px.
const double _inset = 4;

/// Total inset from the ring's outer edge to the dot.
const double _dotInset = _borderWidth + _inset;

/// Test handle on the shared selection dot, so motion tests can read its position.
@visibleForTesting
const beuiRadioDotKey = ValueKey<String>('beui_radio_dot');

/// A radio group with a single selection dot that **glides** between items —
/// the Flutter port of beUI's `radio`.
///
/// The dot is a shared element: rather than each item owning a dot, the group
/// overlays one dot (measured against the selected item) and springs it to the
/// chosen item with [beuiSpringLayout], the analog of the source's `layoutId`
/// shared-layout transition. Items render only their ring + press feedback.
///
/// Controlled **or** uncontrolled (per the source and `AGENTS.md`): pass [value]
/// + [onChanged], or seed [defaultValue] and let the group hold state.
///
/// Reduced motion snaps the dot to the selected item (no glide) — `motor`'s
/// NoMotion freezes at the source, so the dot is rendered directly at its
/// target rather than piped through the builder (see `docs/PORTING_SPEC.md` §1).
class BeuiRadioGroup<T> extends StatefulWidget {
  /// Creates a radio group from a list of [items].
  const BeuiRadioGroup({
    required this.items,
    this.value,
    this.defaultValue,
    this.onChanged,
    this.orientation = Axis.vertical,
    this.spacing = 12,
    this.semanticLabel,
    this.required = false,
    this.invalid = false,
    this.error,
    super.key,
  });

  /// The selectable items, each carrying a distinct [BeuiRadioItem.value].
  final List<BeuiRadioItem<T>> items;

  /// The selected value (controlled). When null, the group holds its own state.
  final T? value;

  /// The initial selection when uncontrolled.
  final T? defaultValue;

  /// Called with the newly selected value.
  final ValueChanged<T>? onChanged;

  /// Lay items out in a column ([Axis.vertical]) or wrapped row.
  final Axis orientation;

  /// Gap between items.
  final double spacing;

  /// Accessible name for the group (`aria-label` / `aria-labelledby`).
  final String? semanticLabel;

  /// Marks the group as needing a choice before continuing (`aria-required`).
  final bool required;

  /// Marks the group's current or missing choice as invalid (`aria-invalid`).
  final bool invalid;

  /// Description or error text announced with the group (`aria-describedby`).
  ///
  /// Not drawn on the group itself; empty strings are omitted so a cleared
  /// error leaves no description attached.
  final String? error;

  @override
  State<BeuiRadioGroup<T>> createState() => _BeuiRadioGroupState<T>();
}

class _BeuiRadioGroupState<T> extends State<BeuiRadioGroup<T>> {
  final GlobalKey _stackKey = GlobalKey();
  late Map<T, GlobalKey> _circleKeys;
  T? _internal;
  Rect? _dotTarget;

  bool get _controlled => widget.value != null;
  T? get _current => _controlled ? widget.value : _internal;

  @override
  void initState() {
    super.initState();
    _internal = widget.defaultValue;
    _rebuildKeys();
  }

  @override
  void didUpdateWidget(BeuiRadioGroup<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Controlled back to null: the group restarts from defaultValue. While
    // controlled, taps never wrote _internal, so it holds a stale selection.
    if (oldWidget.value != null && widget.value == null) {
      _internal = widget.defaultValue;
    }
    final values = widget.items.map((i) => i.value).toSet();
    if (!values.containsAll(_circleKeys.keys) ||
        _circleKeys.length != values.length) {
      _rebuildKeys();
    }
  }

  void _rebuildKeys() {
    _circleKeys = {for (final item in widget.items) item.value: GlobalKey()};
  }

  void _select(T next) {
    if (!_controlled) setState(() => _internal = next);
    widget.onChanged?.call(next);
  }

  void _measure() {
    if (!mounted) return;
    final stackBox = _stackKey.currentContext?.findRenderObject() as RenderBox?;
    final circleBox = _current == null
        ? null
        : _circleKeys[_current]?.currentContext?.findRenderObject()
              as RenderBox?;
    Rect? next;
    if (stackBox != null && circleBox != null && circleBox.hasSize) {
      final topLeft = stackBox.globalToLocal(
        circleBox.localToGlobal(Offset.zero),
      );
      next = Rect.fromLTWH(
        topLeft.dx + _dotInset,
        topLeft.dy + _dotInset,
        circleBox.size.width - 2 * _dotInset,
        circleBox.size.height - 2 * _dotInset,
      );
    }
    if (next != _dotTarget) setState(() => _dotTarget = next);
  }

  @override
  Widget build(BuildContext context) {
    WidgetsBinding.instance.addPostFrameCallback((_) => _measure());

    final colors = BeuiColors.resolve(context);
    final reduce = MediaQuery.disableAnimationsOf(context);

    final list = widget.orientation == Axis.vertical
        ? Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: widget.spacing,
            children: widget.items,
          )
        : Wrap(
            spacing: widget.spacing,
            runSpacing: widget.spacing,
            children: widget.items,
          );

    final errorHint = (widget.error != null && widget.error!.isNotEmpty)
        ? widget.error
        : null;

    return _RadioScope<T>(
      selected: _current,
      onSelect: _select,
      circleKeys: _circleKeys,
      reduce: reduce,
      child: Semantics(
        container: true,
        explicitChildNodes: true,
        label: widget.semanticLabel,
        hint: errorHint,
        // Null, not false, which would announce every group as optional.
        isRequired: widget.required ? true : null,
        validationResult: widget.invalid
            ? SemanticsValidationResult.invalid
            : SemanticsValidationResult.none,
        child: Stack(
          key: _stackKey,
          children: [
            list,
            if (_dotTarget != null)
              Positioned.fill(
                child: IgnorePointer(
                  child: _GlidingDot(
                    target: _dotTarget!,
                    color: colors.primary,
                    reduce: reduce,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Inherited group state read by [BeuiRadioItem].
class _RadioScope<T> extends InheritedWidget {
  const _RadioScope({
    required this.selected,
    required this.onSelect,
    required this.circleKeys,
    required this.reduce,
    required super.child,
  });

  final T? selected;
  final ValueChanged<T> onSelect;
  final Map<T, GlobalKey> circleKeys;
  final bool reduce;

  static _RadioScope<T> of<T>(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<_RadioScope<T>>();
    assert(scope != null, 'BeuiRadioItem must be used inside a BeuiRadioGroup');
    return scope!;
  }

  @override
  bool updateShouldNotify(_RadioScope<T> old) =>
      selected != old.selected || reduce != old.reduce;
}

/// A single radio option. Renders its ring + press feedback; the selection dot
/// is supplied by the enclosing [BeuiRadioGroup].
class BeuiRadioItem<T> extends StatefulWidget {
  /// Creates a radio option with the given [value].
  const BeuiRadioItem({
    required this.value,
    this.label,
    this.enabled = true,
    this.size = 20,
    this.focusNode,
    super.key,
  });

  /// This option's value; selecting it reports this through the group.
  final T value;

  /// Optional label rendered after the ring; tapping it selects this option.
  final String? label;

  /// Whether this option responds to input.
  final bool enabled;

  /// Ring diameter. Defaults to 20.
  final double size;

  /// External focus node so callers can move focus to this option. When null,
  /// the item creates and disposes its own node.
  final FocusNode? focusNode;

  @override
  State<BeuiRadioItem<T>> createState() => _BeuiRadioItemState<T>();
}

class _BeuiRadioItemState<T> extends State<BeuiRadioItem<T>> {
  FocusNode? _ownedFocusNode;
  bool _pressed = false;
  bool _focused = false;
  bool _hovered = false;

  FocusNode get _focusNode =>
      widget.focusNode ?? (_ownedFocusNode ??= FocusNode());

  @override
  void initState() {
    super.initState();
    _focusNode.addListener(_onFocusChange);
    BeuiInputModality.attach();
    BeuiInputModality.keyboard.addListener(_onModality);
  }

  @override
  void didUpdateWidget(BeuiRadioItem<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.focusNode != oldWidget.focusNode) {
      oldWidget.focusNode?.removeListener(_onFocusChange);
      _ownedFocusNode?.removeListener(_onFocusChange);
      if (widget.focusNode != null) {
        _ownedFocusNode?.dispose();
        _ownedFocusNode = null;
      }
      _focusNode.addListener(_onFocusChange);
      _focused = _focusNode.hasFocus;
    }
  }

  @override
  void dispose() {
    BeuiInputModality.keyboard.removeListener(_onModality);
    BeuiInputModality.detach();
    widget.focusNode?.removeListener(_onFocusChange);
    _ownedFocusNode?.removeListener(_onFocusChange);
    _ownedFocusNode?.dispose();
    super.dispose();
  }

  void _onFocusChange() {
    if (mounted && _focused != _focusNode.hasFocus) {
      setState(() => _focused = _focusNode.hasFocus);
    }
  }

  // Focus-visible: the ring shows for keyboard focus only.
  void _onModality() {
    if (_focused && mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final scope = _RadioScope.of<T>(context);
    final colors = BeuiColors.resolve(context);

    final enabled = widget.enabled;
    final reduce = scope.reduce;
    final selected = scope.selected == widget.value;
    final size = widget.size;
    final focusVisible = _focused && BeuiInputModality.keyboard.value;

    final borderColor = selected
        ? colors.primary
        : (_hovered && enabled
              ? colors.mutedForeground
              : colors.mutedForeground.withValues(alpha: 0.5));

    // Press scale: SPRING_PRESS with a reduce-gated target (NoMotion would
    // freeze a press mid-squish — see docs/PORTING_SPEC.md §1).
    final pressTarget = (_pressed && enabled && !reduce) ? 0.92 : 1.0;

    final ring = AnimatedContainer(
      key: scope.circleKeys[widget.value],
      duration: const Duration(milliseconds: 200),
      curve: Curves.ease,
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: borderColor, width: _borderWidth),
      ),
    );

    final ringed = BeuiFocusRing(
      focused: focusVisible,
      // ring-offset-2, showing whatever the control sits on.
      offset: 2,
      borderRadius: BorderRadius.circular(999),
      child: ring,
    );

    // Hover is a MouseRegion, not onShowHoverHighlight: that one goes quiet
    // after any touch on a device with both a screen and a pointer.
    final control = MouseRegion(
      onEnter: (_) {
        if (mounted && !_hovered) setState(() => _hovered = true);
      },
      onExit: (_) {
        if (mounted && _hovered) setState(() => _hovered = false);
      },
      child: Listener(
        onPointerDown: (_) {
          if (enabled) setState(() => _pressed = true);
        },
        onPointerUp: (_) {
          if (_pressed) setState(() => _pressed = false);
        },
        onPointerCancel: (_) {
          if (_pressed) setState(() => _pressed = false);
        },
        child: FocusableActionDetector(
          enabled: enabled,
          focusNode: _focusNode,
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
                if (enabled) scope.onSelect(widget.value);
                return null;
              },
            ),
          },
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: enabled ? () => scope.onSelect(widget.value) : null,
            child: SingleMotionBuilder(
              value: pressTarget,
              motion: beuiSpringPress,
              builder: (context, scale, child) =>
                  Transform.scale(scale: scale, child: child),
              child: Opacity(opacity: enabled ? 1.0 : 0.6, child: ringed),
            ),
          ),
        ),
      ),
    );

    final Widget row = widget.label == null
        ? control
        : Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              control,
              const SizedBox(width: 12),
              // Flexible so a long label wraps instead of overflowing: the row
              // is `mainAxisSize.min`, so without this the Text takes its
              // intrinsic width and any narrower parent (the approval-card
              // question list, which insets its rows by the source's `px-1.5`)
              // overflows rather than reflowing.
              Flexible(
                child: GestureDetector(
                  onTap: enabled ? () => scope.onSelect(widget.value) : null,
                  child: ExcludeSemantics(
                    child: Opacity(
                      opacity: enabled ? 1.0 : 0.6,
                      child: Text(
                        widget.label!,
                        style: TextStyle(
                          fontSize: 14,
                          color: colors.foreground,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          );

    return MergeSemantics(
      child: Semantics(
        inMutuallyExclusiveGroup: true,
        checked: selected,
        enabled: enabled,
        label: widget.label,
        child: row,
      ),
    );
  }
}

/// The shared selection dot. Glides to [target] with [beuiSpringLayout]; under
/// [reduce] it is placed directly at the target (no glide), since motor's
/// NoMotion would otherwise freeze it at the source position.
class _GlidingDot extends StatelessWidget {
  const _GlidingDot({
    required this.target,
    required this.color,
    required this.reduce,
  });

  final Rect target;
  final Color color;
  final bool reduce;

  @override
  Widget build(BuildContext context) {
    final dot = Container(
      key: beuiRadioDotKey,
      width: target.width,
      height: target.height,
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
    );

    Widget at(Offset offset) => Transform.translate(
      offset: offset,
      child: Align(alignment: Alignment.topLeft, child: dot),
    );

    if (reduce) return at(target.topLeft);

    return MotionBuilder<Offset>(
      value: target.topLeft,
      motion: beuiSpringLayout,
      converter: const OffsetMotionConverter(),
      builder: (context, offset, _) => at(offset),
    );
  }
}
