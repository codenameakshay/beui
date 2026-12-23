import 'package:flutter/material.dart';

import '../../theme/beui_colors.dart';
import '../../tokens/motion.dart';
import '../_engine.dart';

/// Row radius shared by every menu row (source `rounded-lg`).
const double beuiMenuRowRadius = 8;

/// The highlight behind the active row of a menu panel (source
/// `menu-item-highlight.tsx`).
///
/// Place it inside the panel's [Stack], after the rows, with [rect] set to the
/// active row in the Stack's own coordinates (see [beuiMenuRowRect]). The
/// highlight glides between rows on [beuiSpringLayout] after a pointer move,
/// and jumps when [glide] is false (the keyboard moved it: a spring only trails
/// behind fast arrowing). Under reduced motion it jumps too, so the highlight
/// stays visible without movement.
class BeuiMenuHighlight extends StatelessWidget {
  /// Creates the highlight. Pass a null [rect] to draw nothing.
  const BeuiMenuHighlight({
    required this.rect,
    required this.glide,
    required this.reduce,
    this.destructive = false,
    this.color,
    super.key,
  });

  /// The active row in Stack coordinates, or null when no row is active.
  final Rect? rect;

  /// Whether the highlight glides to [rect] (pointer) or jumps (keyboard).
  final bool glide;

  /// Reduced motion: the highlight jumps.
  final bool reduce;

  /// Tints the highlight for a destructive row.
  final bool destructive;

  /// The fill, where it is not the menus' 7% foreground.
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final target = rect;
    if (target == null) return const SizedBox.shrink();
    final colors = BeuiColors.resolve(context);
    final decoration = BoxDecoration(
      // bg-destructive/10 and bg-foreground/[0.07] in upstream menu-item-highlight.tsx.
      color:
          color ??
          (destructive
              ? colors.destructive.withValues(alpha: 0.10)
              : colors.foreground.withValues(alpha: 0.07)),
      borderRadius: BorderRadius.circular(beuiMenuRowRadius),
    );
    if (reduce || !glide) {
      return Positioned.fromRect(
        rect: target,
        child: DecoratedBox(decoration: decoration),
      );
    }
    return MotionBuilder<Rect>(
      value: target,
      motion: motionFor(context, beuiSpringLayout, isMovement: true),
      converter: const RectMotionConverter(),
      builder: (context, rect, _) => Positioned.fromRect(
        rect: rect,
        child: DecoratedBox(decoration: decoration),
      ),
    );
  }
}

/// The rect of [rowKey]'s render box inside the Stack that [stackKey] marks,
/// or null when either is not laid out yet.
Rect? beuiMenuRowRect(GlobalKey rowKey, GlobalKey stackKey) {
  final row = rowKey.currentContext?.findRenderObject() as RenderBox?;
  final stack = stackKey.currentContext?.findRenderObject() as RenderBox?;
  if (row == null || stack == null || !row.attached || !row.hasSize) {
    return null;
  }
  return row.localToGlobal(Offset.zero, ancestor: stack) & row.size;
}

/// Scrolls the panel just far enough to show the row at [context]. Moving focus
/// does not do that by itself. Only the panel's own scroll view moves: the page
/// behind the menu stays where it is.
void beuiMenuReveal(BuildContext? context) {
  if (context == null || !context.mounted) return;
  final row = context.findRenderObject();
  final position = Scrollable.maybeOf(context)?.position;
  if (row == null || !row.attached || position == null) return;
  for (final policy in [
    ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
    ScrollPositionAlignmentPolicy.keepVisibleAtStart,
  ]) {
    position.ensureVisible(row, alignmentPolicy: policy);
  }
}
