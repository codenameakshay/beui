/// Port of `components/agents/clip-resize-frame.tsx`.
///
/// Package-internal. Not exported from `lib/beui.dart`.
///
/// A bordered card whose moving edge glides when its content grows or shrinks,
/// without animating its layout height each frame. The layout changes at once
/// on growth; on shrink it holds the old size until the edge has glided in, and
/// releases it at the end. A clip hides the difference in between.
library;

import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import '../theme/beui_colors.dart';
import '../tokens/motion.dart';
import '_engine.dart';

/// The bottom edge glides to a taller size on this curve (source `GROW`).
const _grow = CurvedMotion(Duration(milliseconds: 300), beuiEaseOut);

/// The edge glides in on this curve when shrinking, a little quicker because
/// the content inside has already gone (source `SHRINK`).
const _shrink = CurvedMotion(Duration(milliseconds: 240), beuiEaseOut);

/// The 1px frame around the surface: the border colour shows through it.
const double _pad = 1;

/// A bordered card whose moving edge glides as its content changes size.
///
/// [horizontal] moves both ends in or out from the centre, on the morph spring,
/// for pills and chips. Otherwise [fromTop] picks which vertical edge moves:
/// a panel anchored at its bottom, such as a list opening above an input, sets
/// it, and its content stays against the bottom.
class BeuiClipResizeFrame extends StatefulWidget {
  /// Creates a clip-resize frame around [child].
  const BeuiClipResizeFrame({
    required this.child,
    this.horizontal = false,
    this.fromTop = false,
    this.radius = 16,
    super.key,
  });

  /// The content. Its size is what the frame follows.
  final Widget child;

  /// Whether the width follows the content (source `axis="x"`).
  final bool horizontal;

  /// With a vertical frame, whether the top edge is the one that moves
  /// (source `edge="top"`).
  final bool fromTop;

  /// Outer corner radius in logical pixels. The surface uses one less.
  final double radius;

  @override
  State<BeuiClipResizeFrame> createState() => _BeuiClipResizeFrameState();
}

class _BeuiClipResizeFrameState extends State<BeuiClipResizeFrame>
    with TickerProviderStateMixin {
  /// How much of the surface (px) is hidden right now, at the moving edge or
  /// split evenly between the two ends. The render object paints from it.
  late final ValueNotifier<double> _gap;
  late final SingleMotionController _glide;

  @override
  void initState() {
    super.initState();
    _gap = ValueNotifier<double>(0);
    _glide = SingleMotionController(vsync: this, motion: _grow, initialValue: 0)
      ..addListener(() => _gap.value = _glide.value);
  }

  @override
  void dispose() {
    _glide.dispose();
    _gap.dispose();
    super.dispose();
  }

  /// Animates the hidden amount from [from] to [to]; [onDone] runs when it
  /// lands. Called from layout, so it only starts the motion.
  void _startGlide({
    required double from,
    required double to,
    required bool horizontal,
    required bool shrinking,
    required void Function() onDone,
  }) {
    _glide
      ..motion = horizontal ? beuiSpringMorph : (shrinking ? _shrink : _grow)
      ..value = from;
    _glide.animateTo(to).then<void>((_) => onDone(), onError: (_) {});
  }

  void _stopGlide() {
    if (_glide.isAnimating) _glide.stop();
  }

  @override
  Widget build(BuildContext context) {
    final colors = BeuiColors.resolve(context);
    final reduce = MediaQuery.disableAnimationsOf(context);
    return _ClipResizeFrameObject(
      horizontal: widget.horizontal,
      fromTop: widget.fromTop,
      radius: widget.radius,
      frameColor: colors.border,
      surfaceColor: colors.background,
      reduce: reduce,
      gap: _gap,
      startGlide: _startGlide,
      stopGlide: _stopGlide,
      child: widget.child,
    );
  }
}

typedef _StartGlide =
    void Function({
      required double from,
      required double to,
      required bool horizontal,
      required bool shrinking,
      required void Function() onDone,
    });

class _ClipResizeFrameObject extends SingleChildRenderObjectWidget {
  const _ClipResizeFrameObject({
    required this.horizontal,
    required this.fromTop,
    required this.radius,
    required this.frameColor,
    required this.surfaceColor,
    required this.reduce,
    required this.gap,
    required this.startGlide,
    required this.stopGlide,
    required super.child,
  });

  final bool horizontal;
  final bool fromTop;
  final double radius;
  final Color frameColor;
  final Color surfaceColor;
  final bool reduce;
  final ValueNotifier<double> gap;
  final _StartGlide startGlide;
  final void Function() stopGlide;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderClipResizeFrame(
        horizontal: horizontal,
        fromTop: fromTop,
        radius: radius,
        frameColor: frameColor,
        surfaceColor: surfaceColor,
        reduce: reduce,
        gap: gap,
        startGlide: startGlide,
        stopGlide: stopGlide,
      );

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderClipResizeFrame renderObject,
  ) {
    renderObject
      ..horizontal = horizontal
      ..fromTop = fromTop
      ..radius = radius
      ..frameColor = frameColor
      ..surfaceColor = surfaceColor
      ..reduce = reduce
      ..gap = gap
      ..startGlide = startGlide
      ..stopGlide = stopGlide;
  }
}

/// Lays out the surface and decides, in the same pass as the content change,
/// whether its size is held for a glide. That is the point of doing it here:
/// the held size lands before paint, so the edge never jumps.
class _RenderClipResizeFrame extends RenderBox
    with RenderObjectWithChildMixin<RenderBox> {
  _RenderClipResizeFrame({
    required this._horizontal,
    required this._fromTop,
    required this._radius,
    required this._frameColor,
    required this._surfaceColor,
    required this._reduce,
    required this._gap,
    required this._startGlide,
    required this._stopGlide,
  });

  bool _horizontal;
  set horizontal(bool value) {
    if (_horizontal == value) return;
    _horizontal = value;
    _cancel();
    markNeedsLayout();
  }

  bool _fromTop;
  set fromTop(bool value) {
    if (_fromTop == value) return;
    _fromTop = value;
    markNeedsLayout();
  }

  double _radius;
  set radius(double value) {
    if (_radius == value) return;
    _radius = value;
    markNeedsPaint();
  }

  Color _frameColor;
  set frameColor(Color value) {
    if (_frameColor == value) return;
    _frameColor = value;
    markNeedsPaint();
  }

  Color _surfaceColor;
  set surfaceColor(Color value) {
    if (_surfaceColor == value) return;
    _surfaceColor = value;
    markNeedsPaint();
  }

  bool _reduce;
  set reduce(bool value) {
    if (_reduce == value) return;
    _reduce = value;
    if (value) {
      _cancel();
      markNeedsLayout();
    }
  }

  ValueNotifier<double> _gap;
  set gap(ValueNotifier<double> value) {
    if (identical(_gap, value)) return;
    _gap.removeListener(_gapChanged);
    _gap = value;
    if (attached) _gap.addListener(_gapChanged);
    markNeedsPaint();
  }

  _StartGlide _startGlide;
  set startGlide(_StartGlide value) => _startGlide = value;

  void Function() _stopGlide;
  set stopGlide(void Function() value) => _stopGlide = value;

  /// The size the surface's main axis was last measured at, or null before the
  /// first layout.
  double? _last;

  /// The main-axis size held while the edge glides, or null when the surface
  /// sizes to its content.
  double? _held;

  /// Bumped on every change, so a glide that has been superseded does not
  /// release a size it no longer owns.
  int _token = 0;

  double _childX = 0;
  double _childY = 0;

  void _gapChanged() => markNeedsPaint();

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _gap.addListener(_gapChanged);
  }

  @override
  void detach() {
    _gap.removeListener(_gapChanged);
    super.detach();
  }

  /// Stops any glide and gives its held size back, without a glide.
  void _cancel() {
    _token++;
    _stopGlide();
    _held = null;
    _gap.value = 0;
  }

  /// The glide reached its end: release the held size, so layout takes the
  /// content's new size.
  void _release(int token) {
    if (token != _token || _held == null) return;
    _held = null;
    _gap.value = 0;
    markNeedsLayout();
  }

  double _mainOf(Size size) => _horizontal ? size.width : size.height;

  @override
  void performLayout() {
    final child = this.child!;
    final inset = 2 * _pad;
    final BoxConstraints childConstraints;
    if (_horizontal) {
      childConstraints = BoxConstraints(
        maxWidth: double.infinity,
        maxHeight: double.infinity,
      );
    } else {
      final innerWidth = constraints.hasBoundedWidth
          ? math.max(0.0, constraints.maxWidth - inset)
          : null;
      childConstraints = BoxConstraints(
        minWidth: innerWidth ?? 0,
        maxWidth: innerWidth ?? double.infinity,
        maxHeight: double.infinity,
      );
    }
    child.layout(childConstraints, parentUsesSize: true);

    final next = _mainOf(child.size);
    final last = _last;
    if (last == null) {
      _last = next;
    } else if (next != last) {
      final layoutMain = _held ?? last;
      final visible = layoutMain - _gap.value;
      _last = next;
      if (_reduce) {
        _cancel();
      } else {
        // While shrinking the surface keeps its old size, so the edge has
        // somewhere to glide from. Growing, layout takes the new size at once.
        final from = math.max(next, visible);
        _held = from > next ? from : null;
        _gap.value = from - visible;
        final token = ++_token;
        _startGlide(
          from: from - visible,
          to: from - next,
          horizontal: _horizontal,
          shrinking: next < visible,
          onDone: () => _release(token),
        );
      }
    }

    final main = _held ?? next;
    final cross = _horizontal ? child.size.height : child.size.width;
    final Size surface;
    if (_horizontal) {
      surface = Size(main, cross);
      _childX = (main - next) / 2;
      _childY = 0;
    } else {
      final width = constraints.hasBoundedWidth
          ? constraints.maxWidth
          : child.size.width + inset;
      surface = Size(width - inset, main);
      _childX = 0;
      // Held taller than its content, a top-edge frame keeps the content
      // against its anchored bottom.
      _childY = _fromTop ? main - next : 0;
    }
    size = constraints.constrain(
      Size(surface.width + inset, surface.height + inset),
    );
  }

  @override
  double computeMinIntrinsicWidth(double height) =>
      (child?.getMinIntrinsicWidth(height) ?? 0) + 2 * _pad;

  @override
  double computeMaxIntrinsicWidth(double height) =>
      (child?.getMaxIntrinsicWidth(height) ?? 0) + 2 * _pad;

  @override
  double computeMinIntrinsicHeight(double width) =>
      (child?.getMinIntrinsicHeight(width) ?? 0) + 2 * _pad;

  @override
  double computeMaxIntrinsicHeight(double width) =>
      (child?.getMaxIntrinsicHeight(width) ?? 0) + 2 * _pad;

  /// Global positions and semantics rectangles follow the child's offset, the
  /// same as the paint and hit test above. Without this the content reads as
  /// sitting at the frame's corner.
  @override
  void applyPaintTransform(RenderBox child, Matrix4 transform) {
    transform.translateByDouble(_pad + _childX, _pad + _childY, 0, 1);
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    final child = this.child;
    if (child == null) return false;
    return result.addWithPaintOffset(
      offset: Offset(_pad + _childX, _pad + _childY),
      position: position,
      hitTest: (result, transformed) =>
          child.hitTest(result, position: transformed),
    );
  }

  /// The inset of the clip for [gap] hidden pixels, in [bounds]' coordinates.
  Rect _clipRect(Rect bounds, double gap) {
    if (_horizontal) {
      return Rect.fromLTRB(
        bounds.left + gap / 2,
        bounds.top,
        bounds.right - gap / 2,
        bounds.bottom,
      );
    }
    if (_fromTop) {
      return Rect.fromLTRB(
        bounds.left,
        bounds.top + gap,
        bounds.right,
        bounds.bottom,
      );
    }
    return Rect.fromLTRB(
      bounds.left,
      bounds.top,
      bounds.right,
      bounds.bottom - gap,
    );
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final gap = _gap.value;
    final bounds = Offset.zero & size;
    final frameRadius = Radius.circular(_radius);
    final surfaceRadius = Radius.circular(math.max(0, _radius - 1));
    final surfaceBounds = bounds.deflate(_pad);

    void paintContents(PaintingContext context, Offset offset) {
      final canvas = context.canvas;
      canvas.drawRRect(
        RRect.fromRectAndRadius(bounds.shift(offset), frameRadius),
        Paint()..color = _frameColor,
      );
      final surfaceClip = _clipRect(surfaceBounds, gap.abs() > 0.5 ? gap : 0);
      void paintSurface(PaintingContext context, Offset offset) {
        context.canvas.drawRRect(
          RRect.fromRectAndRadius(surfaceBounds.shift(offset), surfaceRadius),
          Paint()..color = _surfaceColor,
        );
        final child = this.child;
        if (child != null) {
          context.paintChild(
            child,
            offset + Offset(_pad + _childX, _pad + _childY),
          );
        }
      }

      if (gap.abs() > 0.5) {
        context.pushClipRRect(
          true,
          offset,
          surfaceBounds,
          RRect.fromRectAndRadius(surfaceClip, surfaceRadius),
          paintSurface,
        );
      } else {
        paintSurface(context, offset);
      }
    }

    if (gap.abs() > 0.5) {
      context.pushClipRRect(
        true,
        offset,
        bounds,
        RRect.fromRectAndRadius(_clipRect(bounds, gap), frameRadius),
        paintContents,
      );
    } else {
      paintContents(context, offset);
    }
  }
}
