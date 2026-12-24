/// Slides a list row to its new place when the list around it changes.
///
/// Package-internal. Not exported from `lib/beui.dart`.
library;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import '../tokens/motion.dart';
import '_engine.dart';

/// The source's `layout="position"` on a row of a [Column]: the row takes its
/// new slot at once in layout, and is painted gliding there on
/// [beuiSpringLayout]. Give it a key that follows the row. A new row just
/// appears. Reduced motion moves it at once.
///
/// It must be a direct child of the column. It works in the column's own
/// coordinates, so scrolling the page never moves it.
class BeuiLayoutGlide extends StatefulWidget {
  /// Creates a gliding slot for [child].
  const BeuiLayoutGlide({required this.child, super.key});

  /// The row.
  final Widget child;

  @override
  State<BeuiLayoutGlide> createState() => _BeuiLayoutGlideState();
}

class _BeuiLayoutGlideState extends State<BeuiLayoutGlide>
    with SingleTickerProviderStateMixin {
  late final SingleMotionController _shift;

  @override
  void initState() {
    super.initState();
    _shift = SingleMotionController(
      motion: beuiSpringLayout,
      vsync: this,
      initialValue: 0,
    );
  }

  @override
  void dispose() {
    _shift.dispose();
    super.dispose();
  }

  void _glideFrom(double shift) {
    if (!mounted) return;
    _shift
      ..value = shift
      ..animateTo(0);
  }

  @override
  Widget build(BuildContext context) => _GlideBox(
    shift: _shift,
    still: MediaQuery.disableAnimationsOf(context),
    onMoved: _glideFrom,
    child: widget.child,
  );
}

class _GlideBox extends SingleChildRenderObjectWidget {
  const _GlideBox({
    required this.shift,
    required this.still,
    required this.onMoved,
    required super.child,
  });

  final Animation<double> shift;
  final bool still;
  final ValueChanged<double> onMoved;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderGlideBox(shift, still, onMoved);

  @override
  void updateRenderObject(BuildContext context, _RenderGlideBox renderObject) {
    renderObject
      ..still = still
      ..onMoved = onMoved;
  }
}

class _RenderGlideBox extends RenderProxyBox {
  _RenderGlideBox(this.shift, this.still, this.onMoved);

  final Animation<double> shift;
  bool still;
  ValueChanged<double> onMoved;

  double? _slot;
  // How far off its slot to paint until the glide has started.
  double? _held;

  double get _offset => still ? 0 : _held ?? shift.value;

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    shift.addListener(markNeedsPaint);
  }

  @override
  void detach() {
    shift.removeListener(markNeedsPaint);
    super.detach();
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    // The column has placed this box by now, and not before.
    final data = parentData;
    final slot = data is BoxParentData ? data.offset.dy : 0.0;
    final last = _slot;
    _slot = slot;
    if (last != null && last != slot && !still) {
      final from = last + _offset - slot;
      _held = from;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _held = null;
        onMoved(from);
      });
    }
    super.paint(context, offset + Offset(0, _offset));
  }

  @override
  void applyPaintTransform(RenderBox child, Matrix4 transform) {
    transform.translateByDouble(0, _offset, 0, 1);
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      result.addWithPaintOffset(
        offset: Offset(0, _offset),
        position: position,
        hitTest: (result, position) =>
            super.hitTestChildren(result, position: position),
      );
}
