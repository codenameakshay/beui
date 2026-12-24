import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/beui_colors.dart';
import '../tokens/motion.dart';
import '_engine.dart' show SingleMotionController;

/// Radius of a floating listbox panel: source `rounded-2xl` (16px). Its rows
/// are `rounded-lg` inside `p-2`, so the corners stay concentric.
const double beuiListboxRadius = 16;

/// Which side of the field a listbox panel opens on.
enum BeuiListboxSide {
  /// Below the field, flipping above when there is more room there.
  bottom,

  /// Above the field, flipping below when there is more room there.
  top,
}

/// Horizontal alignment of a listbox panel against its field. `start` is the
/// leading edge, so it mirrors in right-to-left layouts.
enum BeuiListboxAlign {
  /// Leading edges line up.
  start,

  /// Centred on the field.
  center,

  /// Trailing edges line up.
  end,
}

/// The reveal of a listbox panel: one [beuiSpringMorph] spring, 0 closed and 1
/// open (source `SPRING_MORPH`, shared by both directions).
///
/// Owned by the widget's state, not by the portal content, because the portal
/// is unmounted when its exit finishes. A reveal that lives there would restart
/// from 0 on every open and could never play its close.
class BeuiListboxReveal {
  /// Creates a reveal that starts settled at [open].
  BeuiListboxReveal({required TickerProvider vsync, required bool open})
    : _controller = SingleMotionController(
        vsync: vsync,
        motion: beuiSpringMorph,
        initialValue: open ? 1 : 0,
      );

  final SingleMotionController _controller;

  /// Listen here to rebuild the panel on every frame of the reveal.
  Listenable get listenable => _controller;

  /// The reveal, clamped to 0..1 (the spring overshoots slightly).
  double get progress => _controller.value.clamp(0.0, 1.0).toDouble();

  /// Runs the reveal to [open]. [instant] jumps to the end state, used for
  /// keyboard opens and reduced motion.
  void run({required bool open, required bool instant}) {
    final target = open ? 1.0 : 0.0;
    if (instant) {
      _controller.value = target;
    } else {
      _controller.animateTo(target);
    }
  }

  /// Releases the controller. Call from the owner's `dispose`.
  void dispose() => _controller.dispose();
}

/// Clips a panel to a band that grows from its field edge: the top edge when
/// the panel opens below the field, the bottom edge when it flips above. The
/// moving edge keeps the panel's 16px corners.
class _RevealClipper extends CustomClipper<Path> {
  const _RevealClipper({required this.progress, required this.fromBottom});

  final double progress;
  final bool fromBottom;

  @override
  Path getClip(Size size) {
    // The source's `inset(0 0 100% 0 round 16px)`, growing to the whole panel.
    final revealed = size.height * progress.clamp(0.0, 1.0);
    final rect = fromBottom
        ? Rect.fromLTRB(0, size.height - revealed, size.width, size.height)
        : Rect.fromLTRB(0, 0, size.width, revealed);
    return Path()..addRRect(
      RRect.fromRectAndRadius(rect, const Radius.circular(beuiListboxRadius)),
    );
  }

  @override
  bool shouldReclip(covariant _RevealClipper oldClipper) =>
      oldClipper.progress != progress || oldClipper.fromBottom != fromBottom;
}

/// The portalled panel of a combobox or multi-select: anchored to its field
/// with a [CompositedTransformFollower], flipped to the side with room, and
/// revealed from the field's edge on [reveal].
///
/// Use it as the `overlayBuilder` content of a [BeuiOverlay] whose `child` is
/// wrapped in a `CompositedTransformTarget` on [link]. The panel's footprint is
/// its own size, so the field keeps its layout.
class BeuiListboxPanel extends StatelessWidget {
  /// Creates the anchored panel around [child].
  const BeuiListboxPanel({
    required this.link,
    required this.reveal,
    required this.open,
    required this.reduce,
    required this.triggerKey,
    required this.contentKey,
    required this.child,
    this.side = BeuiListboxSide.bottom,
    this.align = BeuiListboxAlign.start,
    this.sideOffset = 6,
    this.avoidCollisions = true,
    this.measuredHeight = 0,
    this.width,
    super.key,
  });

  /// Links the panel to the field's [CompositedTransformTarget].
  final LayerLink link;

  /// The reveal that drives the clip and the 6px travel.
  final BeuiListboxReveal reveal;

  /// Whether the panel is open. A closed panel does not take pointers or
  /// semantics, even while its exit runs.
  final bool open;

  /// Reduced motion: no travel, and the clip jumps.
  final bool reduce;

  /// Marks the field, to find its box for placement.
  final GlobalKey triggerKey;

  /// Marks the panel's content, so the state can measure its height.
  final GlobalKey contentKey;

  /// The panel contents: the list and its related content.
  final Widget child;

  /// Preferred side of the field.
  final BeuiListboxSide side;

  /// Horizontal alignment against the field.
  final BeuiListboxAlign align;

  /// Gap between the field and the panel at rest, in logical pixels.
  final double sideOffset;

  /// Whether to flip to the side with room near a viewport edge.
  final bool avoidCollisions;

  /// The content height measured last frame, used to decide a flip. Zero
  /// until it has been measured.
  final double measuredHeight;

  /// Panel width. Defaults to the field's width.
  final double? width;

  @override
  Widget build(BuildContext context) {
    final colors = BeuiColors.resolve(context);
    final box = triggerKey.currentContext?.findRenderObject() as RenderBox?;
    final fieldWidth = box != null && box.hasSize ? box.size.width : 240.0;
    final screenWidth = MediaQuery.sizeOf(context).width;
    // `min-width` is the field's own width, so it wins over the screen's room.
    final panelWidth = math.max(
      fieldWidth,
      math.min(width ?? fieldWidth, screenWidth - 16),
    );
    final placeTop = _placeTop(context, box);
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final x = switch (align) {
      BeuiListboxAlign.center => 0.0,
      BeuiListboxAlign.start => rtl ? 1.0 : -1.0,
      BeuiListboxAlign.end => rtl ? -1.0 : 1.0,
    };

    // Kept 8px inside the screen, as the source clamps `left`.
    var shift = 0.0;
    if (box != null && box.hasSize && screenWidth > 0) {
      final left =
          box.localToGlobal(Offset.zero).dx +
          (fieldWidth - panelWidth) * (x + 1) / 2;
      final maxLeft = math.max(8.0, screenWidth - panelWidth - 8);
      shift = left.clamp(8.0, maxLeft) - left;
    }

    return CompositedTransformFollower(
      link: link,
      showWhenUnlinked: false,
      offset: Offset(shift, 0),
      targetAnchor: Alignment(x, placeTop ? -1 : 1),
      followerAnchor: Alignment(x, placeTop ? 1 : -1),
      child: Material(
        type: MaterialType.transparency,
        child: AnimatedBuilder(
          animation: reveal.listenable,
          builder: (context, _) {
            final progress = reveal.progress;
            // The panel travels from the field by sideOffset as it opens, and
            // returns to the field as it closes (source `y: ±sideOffset`).
            final travel = reduce
                ? 0.0
                : (placeTop ? -sideOffset : sideOffset) * progress;
            // A border and no shadow: the source clips the panel to its own
            // edges, so none could show.
            final panel = DecoratedBox(
              decoration: BoxDecoration(
                color: colors.background,
                border: Border.all(color: colors.border),
                borderRadius: BorderRadius.circular(beuiListboxRadius),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(beuiListboxRadius),
                clipBehavior: Clip.antiAlias,
                child: SizedBox(
                  width: panelWidth,
                  // The content fades on the same spring, inside the panel's own
                  // fade.
                  child: Opacity(
                    opacity: progress,
                    child: KeyedSubtree(key: contentKey, child: child),
                  ),
                ),
              ),
            );
            final revealed = progress >= 0.999
                ? panel
                : ClipPath(
                    clipper: _RevealClipper(
                      progress: progress,
                      fromBottom: placeTop,
                    ),
                    child: panel,
                  );
            return IgnorePointer(
              ignoring: !open,
              child: ExcludeSemantics(
                excluding: !open,
                child: Opacity(
                  opacity: progress,
                  child: Transform.translate(
                    offset: Offset(0, travel),
                    child: revealed,
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  /// Whether the panel opens above the field: the preferred side, unless the
  /// other side has room and this one does not.
  bool _placeTop(BuildContext context, RenderBox? box) {
    final preferTop = side == BeuiListboxSide.top;
    if (!avoidCollisions || box == null || !box.hasSize) return preferTop;
    final top = box.localToGlobal(Offset.zero).dy;
    final screenHeight = MediaQuery.sizeOf(context).height;
    final below = screenHeight - (top + box.size.height);
    final above = top;
    final needed = (measuredHeight > 0 ? measuredHeight : 256) + sideOffset;
    if (!preferTop && below < needed && above > below) return true;
    if (preferTop && above < needed && below > above) return false;
    return preferTop;
  }
}
