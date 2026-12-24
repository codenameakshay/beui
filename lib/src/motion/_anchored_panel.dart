/// Places a floating panel beside its trigger and keeps it on the screen.
///
/// Package-internal. Not exported from `lib/beui.dart`.
library;

import 'dart:math' as math;

import 'package:flutter/widgets.dart';

/// Where the last layout put the panel, for the edge it opens from.
class BeuiPanelSpot {
  /// Whether the panel sits above its trigger.
  bool above = false;
}

/// A panel on the side asked for, or on the roomier one when it does not fit
/// there, and always 12px clear of the screen's edges. Fill a `BeuiOverlay`
/// with it.
///
/// The panel is never taller than the room it gets, so give it a scroll view.
class BeuiAnchoredPanel extends StatefulWidget {
  /// Creates a panel beside the widget that holds [anchorKey].
  const BeuiAnchoredPanel({
    required this.anchorKey,
    required this.builder,
    this.below = true,
    this.right = false,
    this.gap = 8,
    super.key,
  });

  /// The trigger.
  final GlobalKey anchorKey;

  /// Builds the panel. The spot is filled in by the layout, so read it while
  /// the entrance runs, not while building.
  final Widget Function(BuildContext context, BeuiPanelSpot spot) builder;

  /// Whether the panel opens downward when both sides have room.
  final bool below;

  /// Whether the panel lines up with the trigger's right edge.
  final bool right;

  /// Space between the trigger and the panel.
  final double gap;

  @override
  State<BeuiAnchoredPanel> createState() => _BeuiAnchoredPanelState();
}

class _BeuiAnchoredPanelState extends State<BeuiAnchoredPanel> {
  final BeuiPanelSpot _spot = BeuiPanelSpot();

  Rect? _anchor() {
    final trigger =
        widget.anchorKey.currentContext?.findRenderObject() as RenderBox?;
    final overlay = Overlay.maybeOf(
      context,
      rootOverlay: true,
    )?.context.findRenderObject();
    if (trigger == null || !trigger.attached || !trigger.hasSize) return null;
    // The painted box, so a scaled trigger keeps its panel at its edge.
    return MatrixUtils.transformRect(
      trigger.getTransformTo(overlay),
      Offset.zero & trigger.size,
    );
  }

  @override
  Widget build(BuildContext context) {
    MediaQuery.sizeOf(context); // Placed again when the window resizes.
    final anchor = _anchor() ?? Rect.zero;
    // The trigger may still move in this frame, as when the window resizes.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && (_anchor() ?? anchor) != anchor) setState(() {});
    });
    return CustomSingleChildLayout(
      delegate: _AnchoredLayout(
        anchor: anchor,
        below: widget.below,
        right: widget.right,
        gap: widget.gap,
        spot: _spot,
      ),
      child: widget.builder(context, _spot),
    );
  }
}

class _AnchoredLayout extends SingleChildLayoutDelegate {
  _AnchoredLayout({
    required this.anchor,
    required this.below,
    required this.right,
    required this.gap,
    required this.spot,
  });
  static const double _gutter = 12;
  final Rect anchor;
  final bool below;
  final bool right;
  final double gap;
  final BeuiPanelSpot spot;

  double _roomBelow(double height) =>
      math.max(0, height - anchor.bottom - gap - _gutter);
  double get _roomAbove => math.max(0, anchor.top - gap - _gutter);

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) =>
      BoxConstraints(
        maxWidth: math.max(0, constraints.maxWidth - 2 * _gutter),
        maxHeight: math.max(_roomBelow(constraints.maxHeight), _roomAbove),
      );

  @override
  Offset getPositionForChild(Size size, Size childSize) {
    final asked = below ? _roomBelow(size.height) : _roomAbove;
    final other = below ? _roomAbove : _roomBelow(size.height);
    final flip = childSize.height > asked && other > asked;
    spot.above = below == flip;
    final left = right ? anchor.right - childSize.width : anchor.left;
    return Offset(
      math.max(_gutter, math.min(left, size.width - childSize.width - _gutter)),
      spot.above
          ? math.max(_gutter, anchor.top - gap - childSize.height)
          : anchor.bottom + gap,
    );
  }

  @override
  bool shouldRelayout(_AnchoredLayout old) =>
      old.anchor != anchor ||
      old.below != below ||
      old.right != right ||
      old.gap != gap;
}
