/// Keyboard, focus ring and semantics around a visual that already takes taps.
///
/// Package-internal. Not exported from `lib/beui.dart`.
library;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '_focus_ring.dart';
import '_focusable_detector.dart';

/// Makes [child] one button: Tab reaches it, Enter and Space press it, and a
/// screen reader gets one node. The [child] keeps its own pointer handling and
/// press look.
class BeuiKeyButton extends StatefulWidget {
  /// Creates the button around [child].
  const BeuiKeyButton({
    required this.onPressed,
    required this.child,
    this.label,
    this.enabled = true,
    this.toggled,
    this.borderRadius,
    this.ringOffset,
    super.key,
  });

  /// Runs on Enter, Space and a screen reader's tap.
  final VoidCallback onPressed;

  /// The visual.
  final Widget child;

  /// Accessible name. Null leaves the texts inside [child] to name it.
  final String? label;

  /// False takes it out of the focus order.
  final bool enabled;

  /// Whether a toggle is on, or null for a button that is not one.
  final bool? toggled;

  /// Corner radius of the focus ring.
  final BorderRadius? borderRadius;

  /// See [BeuiFocusRing.offset].
  final double? ringOffset;

  @override
  State<BeuiKeyButton> createState() => _BeuiKeyButtonState();
}

class _BeuiKeyButtonState extends State<BeuiKeyButton> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: Semantics(
      button: true,
      enabled: widget.enabled,
      toggled: widget.toggled,
      label: widget.label,
      onTap: widget.enabled ? widget.onPressed : null,
      child: BeuiFocusableDetector(
        enabled: widget.enabled,
        onShowFocusHighlight: (value) => setState(() => _focused = value),
        shortcuts: const {
          SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
          SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
        },
        actions: {
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              widget.onPressed();
              return null;
            },
          ),
        },
        child: BeuiFocusRing(
          focused: _focused,
          borderRadius: widget.borderRadius,
          offset: widget.ringOffset,
          child: ExcludeSemantics(
            excluding: widget.label != null,
            child: widget.child,
          ),
        ),
      ),
    ),
  );
}
