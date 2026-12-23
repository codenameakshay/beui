import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';

import '../theme/beui_colors.dart';
import '../tokens/motion.dart';
import '_engine.dart';
import '_input_modality.dart';

/// Test handle on the gliding pill.
@visibleForTesting
const beuiSharedPillKey = ValueKey<String>('beui_shared_pill');

/// A vertical list whose hover highlight is a single pill that **glides**
/// between rows — the Flutter port of beUI's `shared-layout-bg`.
///
/// Hovering a row springs a soft pill (rounded, a faint primary tint) behind it
/// with [beuiSpringLayout] (the source's `layoutId` shared layout); moving to
/// another row glides the same pill. The pill fades in/out with blur as the
/// pointer enters/leaves the list. Keyboard focus inside a row brings the pill
/// there too, and it stays on a focused row when the pointer leaves. It never
/// appears on touch; reduced motion snaps position and fades opacity only.
class BeuiSharedLayoutBg extends StatefulWidget {
  /// Creates a hover-pill list around [children] (the rows, top to bottom).
  const BeuiSharedLayoutBg({
    required this.children,
    this.inset = 20,
    this.pillColor,
    this.pillRadius = 16,
    this.pillHeight,
    this.gap = 0,
    super.key,
  });

  /// The rows.
  final List<Widget> children;

  /// Horizontal inset (px) the pill extends past each row on both sides.
  final double inset;

  /// Pill colour. Defaults to `BeuiColors.primary` at 6% alpha.
  final Color? pillColor;

  /// Pill corner radius in logical pixels.
  final double pillRadius;

  /// Pill height from the top of the row. Null covers the whole row.
  final double? pillHeight;

  /// Space between rows in logical pixels.
  final double gap;

  @override
  State<BeuiSharedLayoutBg> createState() => _BeuiSharedLayoutBgState();
}

class _BeuiSharedLayoutBgState extends State<BeuiSharedLayoutBg>
    with SingleTickerProviderStateMixin {
  final GlobalKey _stackKey = GlobalKey();
  late List<GlobalKey> _itemKeys;
  late final AnimationController _fade;
  Rect? _rect;
  bool _hovering = false;
  int? _focused;

  @override
  void initState() {
    super.initState();
    BeuiInputModality.attach();
    _itemKeys = List.generate(widget.children.length, (_) => GlobalKey());
    // Create the ticker while mounted. A `late` field initializer would
    // first run from dispose when hover never touched the list, and
    // AnimationController looks up TickerMode on a deactivated context.
    _fade =
        AnimationController(
          vsync: this,
          duration: const Duration(milliseconds: 220),
          reverseDuration: const Duration(milliseconds: 160),
        )..addStatusListener((status) {
          if (status == AnimationStatus.dismissed && _rect != null && mounted) {
            setState(() => _rect = null);
          }
        });
  }

  @override
  void didUpdateWidget(BeuiSharedLayoutBg old) {
    super.didUpdateWidget(old);
    if (widget.children.length != _itemKeys.length) {
      _itemKeys = List.generate(widget.children.length, (_) => GlobalKey());
    }
  }

  @override
  void dispose() {
    BeuiInputModality.detach();
    _fade.dispose();
    super.dispose();
  }

  void _focus(int i, bool has) {
    if (has) {
      // Focus a press leaves behind is not the keyboard's.
      if (!BeuiInputModality.keyboard.value) return;
      _focused = i;
      _show(i);
    } else if (_focused == i) {
      _focused = null;
      if (!_hovering) _fade.reverse();
    }
  }

  void _hover(int i) {
    _hovering = true;
    _show(i);
  }

  void _show(int i) {
    final stackBox = _stackKey.currentContext?.findRenderObject() as RenderBox?;
    final itemBox =
        _itemKeys[i].currentContext?.findRenderObject() as RenderBox?;
    if (stackBox == null || itemBox == null || !itemBox.hasSize) return;
    final topLeft = stackBox.globalToLocal(itemBox.localToGlobal(Offset.zero));
    setState(() {
      _rect = Rect.fromLTWH(
        topLeft.dx - widget.inset,
        topLeft.dy,
        itemBox.size.width + 2 * widget.inset,
        widget.pillHeight ?? itemBox.size.height,
      );
    });
    _fade.forward();
  }

  void _leave() {
    _hovering = false;
    final focused = _focused;
    if (focused == null) {
      _fade.reverse();
    } else {
      _show(focused);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = BeuiColors.resolve(context);
    final reduce = MediaQuery.disableAnimationsOf(context);
    final color = widget.pillColor ?? colors.primary.withValues(alpha: 0.06);

    return MouseRegion(
      onExit: (_) => _leave(),
      child: Stack(
        key: _stackKey,
        children: [
          if (_rect != null)
            Positioned.fill(
              child: IgnorePointer(
                child: _Pill(
                  rect: _rect!,
                  fade: _fade,
                  color: color,
                  radius: widget.pillRadius,
                  reduce: reduce,
                ),
              ),
            ),
          // A non-positioned Stack child is laid out with *loose* constraints,
          // so without this the row column shrinks to its widest row's
          // intrinsic width and the pill stops short of the trailing icon.
          // The source's rows are block-level and fill the list, so do that.
          SizedBox(
            width: double.infinity,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                for (var i = 0; i < widget.children.length; i++) ...[
                  if (i > 0 && widget.gap > 0) SizedBox(height: widget.gap),
                  MouseRegion(
                    onEnter: (_) => _hover(i),
                    child: Focus(
                      canRequestFocus: false,
                      skipTraversal: true,
                      // No node of its own: it would come between a list and
                      // its items for a screen reader.
                      includeSemantics: false,
                      onFocusChange: (has) => _focus(i, has),
                      child: KeyedSubtree(
                        key: _itemKeys[i],
                        child: widget.children[i],
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({
    required this.rect,
    required this.fade,
    required this.color,
    required this.radius,
    required this.reduce,
  });

  final Rect rect;
  final Animation<double> fade;
  final Color color;
  final double radius;
  final bool reduce;

  Widget _at(Rect r) {
    return AnimatedBuilder(
      animation: fade,
      builder: (context, _) {
        final f = fade.value.clamp(0.0, 1.0);
        Widget box = Container(
          key: beuiSharedPillKey,
          width: r.width,
          height: r.height,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(radius),
          ),
        );
        // Only wrap in a blur layer while actually blurring — an ImageFiltered
        // at sigma 0 still rasterises through a saveLayer (soft, "low quality"
        // edges). Source blur(6px) → sigma 3.0 (σ = px / 2).
        final blur = reduce ? 0.0 : (1 - f) * 3.0;
        if (blur > 0.1) {
          box = ImageFiltered(
            imageFilter: ImageFilter.blur(
              sigmaX: blur,
              sigmaY: blur,
              tileMode: TileMode.decal,
            ),
            child: box,
          );
        }
        return Opacity(
          opacity: f,
          child: Transform.translate(
            offset: r.topLeft,
            child: Align(
              alignment: Alignment.topLeft,
              // `Positioned.fill` hands the Align tight stack-sized
              // constraints, which it passes down as a `maxWidth` — so without
              // this the pill was silently clamped to the list width and the
              // `inset` only ever moved it left instead of widening it. The
              // source's pill is `absolute` with `left:-inset; right:-inset`,
              // i.e. deliberately wider than the row on both sides.
              child: OverflowBox(
                alignment: Alignment.topLeft,
                minWidth: 0,
                maxWidth: double.infinity,
                minHeight: 0,
                maxHeight: double.infinity,
                child: box,
              ),
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    if (reduce) return _at(rect); // snap position, fade opacity only
    return MotionBuilder<Rect>(
      value: rect,
      motion: beuiSpringLayout,
      converter: const RectMotionConverter(),
      builder: (context, r, _) => _at(r),
    );
  }
}
