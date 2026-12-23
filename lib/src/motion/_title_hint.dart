/// The hint a browser shows for an SVG `<title>`.
///
/// Package-internal. Not exported from `lib/beui.dart`.
library;

import 'package:flutter/material.dart';

import '../theme/beui_colors.dart';

/// Names [child] when the pointer rests on it for a while. It never answers a
/// touch, so it cannot take a long press from the control around it, and screen
/// readers skip it. Without an [Overlay] to show in, it is only [child].
class BeuiTitleHint extends StatelessWidget {
  /// Creates the hint.
  const BeuiTitleHint({required this.title, required this.child, super.key});

  /// What the hint says.
  final String title;

  /// What it names.
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (Overlay.maybeOf(context) == null) return child;
    final colors = BeuiColors.resolve(context);
    return Tooltip(
      message: title,
      excludeFromSemantics: true,
      triggerMode: TooltipTriggerMode.manual,
      waitDuration: const Duration(seconds: 1),
      decoration: BoxDecoration(
        color: colors.background,
        border: Border.all(color: colors.border),
        borderRadius: BorderRadius.circular(8),
      ),
      textStyle: TextStyle(fontSize: 12, color: colors.foreground),
      child: child,
    );
  }
}
