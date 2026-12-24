/// `FocusableActionDetector` with a browser's idea of hover and focus.
///
/// Package-internal. Not exported from `lib/beui.dart`.
library;

import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import '_input_modality.dart';

/// A drop-in for Flutter's [FocusableActionDetector] that differs in two calls:
///
/// * [onShowHoverHighlight] follows the pointer. Flutter's own goes quiet after
///   any touch until a key is pressed, so hover styles died on a laptop with a
///   touch screen, or a tablet with a trackpad.
/// * [onShowFocusHighlight] is `:focus-visible`: focus the keyboard brought.
///   Flutter's own counts a mouse press too, which left a ring on whatever was
///   clicked.
class BeuiFocusableDetector extends StatefulWidget {
  /// Creates a detector around [child].
  const BeuiFocusableDetector({
    required this.child,
    this.enabled = true,
    this.focusNode,
    this.autofocus = false,
    this.descendantsAreFocusable = true,
    this.descendantsAreTraversable = true,
    this.shortcuts,
    this.actions,
    this.onShowFocusHighlight,
    this.onShowHoverHighlight,
    this.onFocusChange,
    this.mouseCursor = MouseCursor.defer,
    this.includeFocusSemantics = true,
    super.key,
  });

  /// See [FocusableActionDetector.enabled].
  final bool enabled;

  /// See [FocusableActionDetector.focusNode].
  final FocusNode? focusNode;

  /// See [FocusableActionDetector.autofocus].
  final bool autofocus;

  /// See [FocusableActionDetector.descendantsAreFocusable].
  final bool descendantsAreFocusable;

  /// See [FocusableActionDetector.descendantsAreTraversable].
  final bool descendantsAreTraversable;

  /// See [FocusableActionDetector.shortcuts].
  final Map<ShortcutActivator, Intent>? shortcuts;

  /// See [FocusableActionDetector.actions].
  final Map<Type, Action<Intent>>? actions;

  /// Called when keyboard focus arrives or leaves.
  final ValueChanged<bool>? onShowFocusHighlight;

  /// Called when a pointer arrives or leaves, while [enabled].
  final ValueChanged<bool>? onShowHoverHighlight;

  /// See [FocusableActionDetector.onFocusChange].
  final ValueChanged<bool>? onFocusChange;

  /// See [FocusableActionDetector.mouseCursor].
  final MouseCursor mouseCursor;

  /// See [FocusableActionDetector.includeFocusSemantics].
  final bool includeFocusSemantics;

  /// The control.
  final Widget child;

  @override
  State<BeuiFocusableDetector> createState() => _BeuiFocusableDetectorState();
}

class _BeuiFocusableDetectorState extends State<BeuiFocusableDetector> {
  bool _focusHighlight = false;
  bool _hovering = false;
  bool _shownFocus = false;
  bool _shownHover = false;

  @override
  void initState() {
    super.initState();
    BeuiInputModality.attach();
    BeuiInputModality.keyboard.addListener(_sync);
  }

  @override
  void didUpdateWidget(BeuiFocusableDetector old) {
    super.didUpdateWidget(old);
    if (widget.enabled == old.enabled) return;
    // The callbacks usually rebuild the parent, which is building now.
    SchedulerBinding.instance.addPostFrameCallback((_) {
      if (mounted) _sync();
    });
  }

  @override
  void dispose() {
    BeuiInputModality.keyboard.removeListener(_sync);
    BeuiInputModality.detach();
    super.dispose();
  }

  void _sync() {
    final focus = _focusHighlight && BeuiInputModality.keyboard.value;
    if (focus != _shownFocus) {
      _shownFocus = focus;
      widget.onShowFocusHighlight?.call(focus);
    }
    final hover = _hovering && widget.enabled;
    if (hover != _shownHover) {
      _shownHover = hover;
      widget.onShowHoverHighlight?.call(hover);
    }
  }

  @override
  Widget build(BuildContext context) => FocusableActionDetector(
    enabled: widget.enabled,
    focusNode: widget.focusNode,
    autofocus: widget.autofocus,
    descendantsAreFocusable: widget.descendantsAreFocusable,
    descendantsAreTraversable: widget.descendantsAreTraversable,
    shortcuts: widget.shortcuts,
    actions: widget.actions,
    mouseCursor: widget.mouseCursor,
    includeFocusSemantics: widget.includeFocusSemantics,
    onFocusChange: widget.onFocusChange,
    onShowFocusHighlight: (value) {
      if (!mounted) return;
      _focusHighlight = value;
      _sync();
    },
    child: MouseRegion(
      opaque: false,
      onEnter: (_) {
        _hovering = true;
        _sync();
      },
      onExit: (_) {
        if (!mounted) return;
        _hovering = false;
        _sync();
      },
      child: widget.child,
    ),
  );
}
