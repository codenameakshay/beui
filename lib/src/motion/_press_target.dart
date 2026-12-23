/// A bare button: tap, Enter, Space, hover, a focus ring and one semantics
/// node. It knows whether the keyboard pressed it.
///
/// Package-internal. Not exported from `lib/beui.dart`.
library;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../tokens/motion.dart';
import '_engine.dart';
import '_focus_ring.dart';
import '_hit_target.dart';
import '_input_modality.dart';

/// What the visual of a [BeuiPressTarget] may react to.
typedef BeuiPressState = ({bool hovered, bool focusVisible});

/// Wraps a visual as one button named [label].
class BeuiPressTarget extends StatefulWidget {
  /// Creates the button.
  const BeuiPressTarget({
    required this.label,
    required this.onActivate,
    required this.builder,
    this.enabled = true,
    this.available = true,
    this.refuses = false,
    this.expanded,
    this.toggled,
    this.selected,
    this.focusNode,
    this.pressScale = 1,
    this.ringRadius,
    super.key,
  });

  /// Accessible name.
  final String label;

  /// Runs on a press. The argument is true when the keyboard or a screen reader
  /// made it, as `event.detail === 0` in the source.
  final ValueChanged<bool> onActivate;

  /// Builds the visual.
  final Widget Function(BuildContext context, BeuiPressState state) builder;

  /// False blocks it, dims it to 50% and takes it out of the focus order.
  final bool enabled;

  /// False blocks it for now, such as while busy. It keeps focus and its look.
  final bool available;

  /// Reads as unavailable and shows a forbidden cursor, but [onActivate] still
  /// runs, so the widget can answer the press: `aria-disabled` in the source.
  final bool refuses;

  /// Whether a toggle is on, or null for a button that is not one.
  final bool? toggled;

  /// Whether it is the chosen one of a set, or null.
  final bool? selected;

  /// Whether what it opens is open, or null for a plain button.
  final bool? expanded;

  /// Focus node, for callers that move focus.
  final FocusNode? focusNode;

  /// Scale while pressed. Reduced motion holds it at 1.
  final double pressScale;

  /// Corner radius of the focus ring. Null draws none: the visual shows focus.
  final double? ringRadius;

  @override
  State<BeuiPressTarget> createState() => _BeuiPressTargetState();
}

class _BeuiPressTargetState extends State<BeuiPressTarget> {
  bool _hovered = false;
  bool _pressed = false;
  bool _focused = false;
  bool _hasFocus = false;
  FocusNode? _ownNode;

  FocusNode get _node =>
      widget.focusNode ?? (_ownNode ??= FocusNode(debugLabel: 'BeuiPress'));

  bool get _live => widget.enabled && widget.available;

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
    _ownNode?.dispose();
    super.dispose();
  }

  void _onModality() {
    if (_focused && mounted) setState(() {});
  }

  void _activate(bool fromKeyboard) {
    if (_live) widget.onActivate(fromKeyboard);
  }

  void _setPressed(bool value) {
    if (mounted && _pressed != value) setState(() => _pressed = value);
  }

  @override
  Widget build(BuildContext context) {
    final reduce = MediaQuery.disableAnimationsOf(context);
    final focusVisible = _focused && BeuiInputModality.keyboard.value;
    Widget visual = widget.builder(context, (
      hovered: _hovered && _live,
      focusVisible: focusVisible,
    ));
    final radius = widget.ringRadius;
    if (radius != null) {
      visual = BeuiFocusRing(
        focused: focusVisible,
        borderRadius: BorderRadius.circular(radius),
        child: visual,
      );
    }
    if (widget.pressScale != 1) {
      visual = SingleMotionBuilder(
        value: _pressed && _live && !reduce ? widget.pressScale : 1,
        motion: beuiSpringPress,
        builder: (context, scale, child) =>
            Transform.scale(scale: scale, child: child),
        child: visual,
      );
    }
    return BeuiMinHitTarget(
      child: Opacity(
        opacity: widget.enabled ? 1 : 0.5,
        child: FocusableActionDetector(
          enabled: widget.enabled,
          focusNode: _node,
          // The button below says it. From here it would be a node of its own:
          // a nameless focus stop around the button.
          includeFocusSemantics: false,
          onFocusChange: (value) {
            if (mounted) setState(() => _hasFocus = value);
          },
          mouseCursor: widget.refuses
              ? SystemMouseCursors.forbidden
              : _live
              ? SystemMouseCursors.click
              : SystemMouseCursors.basic,
          shortcuts: const <ShortcutActivator, Intent>{
            SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
            SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
          },
          actions: <Type, Action<Intent>>{
            ActivateIntent: CallbackAction<ActivateIntent>(
              onInvoke: (_) {
                _activate(true);
                return null;
              },
            ),
          },
          onShowFocusHighlight: (value) {
            if (mounted) setState(() => _focused = value);
          },
          child: Semantics(
            container: true,
            button: true,
            enabled: _live && !widget.refuses,
            toggled: widget.toggled,
            selected: widget.selected,
            expanded: widget.expanded,
            label: widget.label,
            focusable: widget.enabled,
            focused: widget.enabled ? _hasFocus : null,
            // Not on iOS, as in Focus itself (flutter/flutter#150030).
            onFocus:
                widget.enabled && defaultTargetPlatform != TargetPlatform.iOS
                ? _node.requestFocus
                : null,
            onTap: _live ? () => _activate(true) : null,
            excludeSemantics: true,
            // Not onShowHoverHighlight: it goes quiet after a touch, on devices
            // that have both a screen to touch and a pointer.
            child: MouseRegion(
              onEnter: (_) => setState(() => _hovered = true),
              onExit: (_) => setState(() => _hovered = false),
              child: Listener(
                onPointerDown: (_) => _setPressed(true),
                onPointerUp: (_) => _setPressed(false),
                onPointerCancel: (_) => _setPressed(false),
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => _activate(false),
                  child: visual,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
