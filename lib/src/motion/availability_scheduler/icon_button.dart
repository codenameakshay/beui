import 'package:flutter/material.dart';

import '../../theme/beui_colors.dart';
import '../_press_target.dart';

/// A small round icon button — the Flutter port of the availability-scheduler's
/// `icon-button.tsx`.
///
/// 32×32 and fully round (`rounded-full`), muted-foreground that brightens to
/// foreground on hover with a muted fill. On press it squishes to `scale 0.86`
/// on `SPRING_PRESS` (source `whileTap={{ scale: 0.86 }}`). It is a
/// [BeuiPressTarget], so Enter and Space press it and the keyboard focus ring
/// shows. Reduced motion (and the disabled state) drop the press squish; the
/// colour transition is kept.
///
/// Internal to the scheduler — not part of the public surface.
class SchedulerIconButton extends StatelessWidget {
  /// Creates an icon button.
  const SchedulerIconButton({
    required this.icon,
    required this.label,
    required this.onPressed,
    this.expanded,
    this.enabled = true,
    this.focusNode,
    super.key,
  });

  /// Focus node, for a caller that returns focus here.
  final FocusNode? focusNode;

  /// The glyph content (typically an [Icon]).
  final Widget icon;

  /// Accessible label (source `aria-label`).
  final String label;

  /// Tap handler.
  final VoidCallback onPressed;

  /// Whether the surface it controls is open (source `aria-expanded`). Null for
  /// a button that opens nothing.
  final bool? expanded;

  /// Whether the button responds to input.
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final colors = BeuiColors.resolve(context);

    return BeuiPressTarget(
      label: label,
      enabled: enabled,
      expanded: expanded,
      focusNode: focusNode,
      pressScale: 0.86,
      ringRadius: 16,
      onActivate: (_) => onPressed(),
      builder: (context, state) {
        final active = state.hovered;
        return AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          curve:
              Curves.ease, // CSS transition-colors, kept under reduced motion
          width: 32,
          height: 32,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: active ? colors.muted : Colors.transparent,
            borderRadius: BorderRadius.circular(16),
          ),
          child: IconTheme.merge(
            data: IconThemeData(
              size: 16,
              color: active ? colors.foreground : colors.mutedForeground,
            ),
            child: icon,
          ),
        );
      },
    );
  }
}
