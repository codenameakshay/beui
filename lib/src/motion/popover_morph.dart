import 'dart:math' as math;
import 'package:flutter/material.dart';

import '../overlay/beui_overlay.dart';
import '../theme/beui_colors.dart';
import '../tokens/motion.dart' show beuiEaseOut, motionFor;
import '_engine.dart' show CurvedMotion, SingleMotionBuilder, SpringMotion;
import '_input_modality.dart';

/// Which side of the trigger the panel morphs out of.
enum BeuiMorphPopoverSide {
  /// Below the trigger (default) — the panel grows from its top corner.
  bottom,

  /// Above the trigger — the panel grows from its bottom corner.
  top,
}

/// Alignment of the panel along the trigger's edge — picks which corner the
/// morph originates from.
enum BeuiMorphPopoverAlign {
  /// Left-aligned (start edge). Morph origin is the left corner.
  start,

  /// Right-aligned (end edge, default). Morph origin is the right corner.
  end,
}

/// Fraction of the panel hidden along an axis in the collapsed (corner) clip —
/// the source's `92%` inset. Only an ~8% sliver at the origin corner shows.
const double _clipHidden = 0.92;

/// Upstream `MORPH_ENTER`: a bounce-free spring over 0.26s. Framer's
/// `findSpring` (motion 12.43.0) solves that pair to ω = 35.513 with ζ = 1.
const _morphEnter = SpringMotion(
  SpringDescription(mass: 1, stiffness: 1261.182, damping: 71.026),
);

/// Upstream `MORPH_EXIT`: 0.2s on the source's `EASE_OUT`. The close retraces
/// the open path on a curve, not a spring.
const _morphExit = CurvedMotion(Duration(milliseconds: 200), beuiEaseOut);

/// Upstream reduced motion: the clip is held full and the panel fades over
/// 0.12s in and out.
const _reduceFade = CurvedMotion(Duration(milliseconds: 120));

/// The surface's opacity reaches 1 over the first 15% of the morph (upstream
/// `useTransform(progress, [0, 0.15], [0, 1])`), so it is solid before it grows.
const double _surfaceFadeEnd = 0.15;

/// A popover whose panel **morphs open from the trigger corner** — the Flutter
/// port of beUI's `popover-morph` (the morph variant of popover).
///
/// The panel is laid out at full size next to the trigger, then clipped to the
/// corner nearest it and unclipped as one piece so it appears to grow out of
/// that corner. One progress value drives an `inset(...)` rounded-rect clip from
/// the corner sliver to the full panel, and the surface fades in over its first
/// 15%. Opening rides the source's `MORPH_ENTER` spring (0.26s, no bounce);
/// closing retraces the same clip on `MORPH_EXIT` (0.2s, ease-out). The panel
/// keeps its size throughout: nothing scales. A drop-shadow hugs the growing
/// clipped shape (a box-shadow would just be clipped away, exactly as the source
/// notes).
///
/// **Collapsed from the source's compound `MorphPopover`/`MorphPopoverTrigger`/
/// `MorphPopoverContent`** into a single widget with a [child] trigger and a
/// [content] panel — the same shape as `BeuiPopover`/`BeuiTooltip`, and the
/// Flutter-idiomatic form of the source's context-wired parts. Distinct from
/// `BeuiPopover` (the gooey/liquid variant); this is the corner-morph variant.
///
/// Controlled ([open] + [onOpenChange]) or uncontrolled ([defaultOpen]). Closes
/// on Escape and on tap-outside. Reduced motion drops the scale and the clip
/// morph and shows the panel with a brief 120ms opacity fade only (movement is
/// dropped, opacity is kept — the library-wide reduced-motion rule).
class BeuiMorphPopover extends StatefulWidget {
  /// Creates a morph popover around [child].
  const BeuiMorphPopover({
    required this.child,
    required this.content,
    this.open,
    this.defaultOpen = false,
    this.onOpenChange,
    this.side = BeuiMorphPopoverSide.bottom,
    this.align = BeuiMorphPopoverAlign.end,
    this.sideOffset = 8,
    this.radius = 16,
    super.key,
  });

  /// The trigger. Toggles the popover on tap.
  final Widget child;

  /// The panel body. Provides its own size and inner padding (like the source's
  /// `className`-styled content), so it is rendered without extra insets.
  final Widget content;

  /// Controlled open state. When null the popover manages its own.
  final bool? open;

  /// Uncontrolled initial open state.
  final bool defaultOpen;

  /// Notified when the open state should change (toggle / Esc / tap-outside).
  final ValueChanged<bool>? onOpenChange;

  /// Which side the panel morphs out of. Defaults to [BeuiMorphPopoverSide.bottom].
  final BeuiMorphPopoverSide side;

  /// Alignment along the trigger edge. Defaults to [BeuiMorphPopoverAlign.end].
  final BeuiMorphPopoverAlign align;

  /// Gap between trigger and panel, in px (source default 8).
  final double sideOffset;

  /// Panel corner radius, in px (source default 16).
  final double radius;

  @override
  State<BeuiMorphPopover> createState() => _BeuiMorphPopoverState();
}

class _BeuiMorphPopoverState extends State<BeuiMorphPopover>
    with BeuiInputModalityAware {
  final GlobalKey _triggerKey = GlobalKey();
  final GlobalKey _measureKey = GlobalKey();

  bool _internalOpen = false;
  Size _triggerSize = Size.zero;
  Size _panelSize = Size.zero;

  /// Holds focus while the panel is open, so the keyboard is inside it.
  final FocusNode _focus = FocusNode(debugLabel: 'BeuiMorphPopover');

  bool? _focusSyncedOpen;

  void _outsideTap(PointerDownEvent event) {
    // Focus belongs to whatever was pressed.
    _setOpen(false, returnFocus: false);
  }

  /// The focus that was inside the trigger when the panel opened (the trigger's
  /// own button, typically). Focus goes back there when the panel closes.
  FocusNode? _returnFocus;

  /// Whether the close in progress hands focus back to the trigger. Decided when
  /// the close is asked for, and applied by [_syncFocus] once it has happened.
  bool? _shouldReturnFocus;

  bool _isInsideTrigger(FocusNode node) {
    final trigger = _triggerKey.currentContext;
    final context = node.context;
    if (trigger == null || context == null || !context.mounted) return false;
    var inside = false;
    context.visitAncestorElements((ancestor) {
      inside = ancestor == trigger;
      return !inside;
    });
    return inside;
  }

  /// The focused node inside the trigger, or null when focus is elsewhere.
  FocusNode? _focusInsideTrigger() {
    final primary = FocusManager.instance.primaryFocus;
    return primary != null && _isInsideTrigger(primary) ? primary : null;
  }

  /// The trigger's first control, for a panel that was opened by pointer and so
  /// never took focus from the trigger.
  FocusNode? _firstFocusInTrigger() {
    for (final node in _focus.traversalDescendants) {
      if (_isInsideTrigger(node)) return node;
    }
    return null;
  }

  /// Focus-visible: the ring shows only when the keyboard is in use, as the
  /// source's `focus-visible:ring-2` does.
  bool get _focusVisible => _focus.hasFocus && focusFromKeyboard;

  bool get _open => widget.open ?? _internalOpen;

  void _onFocusChanged() {
    if (mounted) setState(() {});
  }

  /// The ring follows a switch between keyboard and touch while it is open.
  @override
  void onModalityChanged() {
    if (_focus.hasFocus) _onFocusChanged();
  }

  @override
  void initState() {
    super.initState();
    _internalOpen = widget.defaultOpen;
    _focus.addListener(_onFocusChanged);
  }

  @override
  void didUpdateWidget(covariant BeuiMorphPopover oldWidget) {
    super.didUpdateWidget(oldWidget);
    // A controlled close made by the content, such as choosing an item. The
    // panel still holds focus here, before it is rebuilt.
    if (oldWidget.open == true && widget.open == false) {
      _shouldReturnFocus ??= _focus.hasFocus;
    }
  }

  @override
  void dispose() {
    _focus.removeListener(_onFocusChanged);
    _focus.dispose();
    super.dispose();
  }

  /// Edge-triggered: focus moves in when the panel opens and is released when it
  /// closes, so a tab inside the open panel is not pulled back on every frame.
  void _syncFocus() {
    if (_focusSyncedOpen == _open) {
      // The owner kept the panel open: drop the close that was asked for.
      if (_open) _shouldReturnFocus = null;
      return;
    }
    _focusSyncedOpen = _open;
    if (_open) {
      _shouldReturnFocus = null;
      _returnFocus = _focusInsideTrigger();
      _focus.requestFocus();
      return;
    }
    // Closing turns off [_focus], which clears focus from everything below it,
    // the trigger included. So the trigger gets focus here, after that rebuild.
    final target = _returnFocus;
    final restore = _shouldReturnFocus ?? false;
    _returnFocus = null;
    _shouldReturnFocus = null;
    if (restore &&
        target != null &&
        target.context != null &&
        target.canRequestFocus) {
      target.requestFocus();
    } else if (_focus.hasFocus) {
      _focus.unfocus();
    }
  }

  /// [returnFocus] is null when it depends on where focus is: a close made from
  /// inside the panel returns it, and one made while focus is elsewhere does not.
  void _setOpen(bool next, {bool? returnFocus}) {
    final was = _open;
    if (was && !next) _shouldReturnFocus = returnFocus ?? _focus.hasFocus;
    if (widget.open == null) {
      setState(() => _internalOpen = next);
    }
    if (was != next) widget.onOpenChange?.call(next);
  }

  void _measure() {
    final t = _triggerKey.currentContext?.findRenderObject() as RenderBox?;
    final p = _measureKey.currentContext?.findRenderObject() as RenderBox?;
    if (t != null && t.hasSize && t.size != _triggerSize) {
      setState(() => _triggerSize = t.size);
    }
    if (p != null && p.hasSize && p.size != _panelSize) {
      setState(() => _panelSize = p.size);
    }
  }

  /// The screen in the trigger's own coordinates.
  Rect? _screenInTrigger(BuildContext context) {
    final box = _triggerKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.attached || !box.hasSize) return null;
    return beuiScreenIn(box, MediaQuery.sizeOf(context));
  }

  @override
  Widget build(BuildContext context) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _measure();
      _syncFocus();
    });
    final colors = BeuiColors.resolve(context);
    final reduce = MediaQuery.disableAnimationsOf(context);

    final geo = _buildGeo(
      _triggerSize,
      _panelSize,
      widget.side,
      widget.align,
      widget.sideOffset,
      _screenInTrigger(context),
    );

    final trigger = FocusTraversalOrder(
      order: const NumericFocusOrder(0),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => _setOpen(!_open),
        child: KeyedSubtree(key: _triggerKey, child: widget.child),
      ),
    );
    final tapGroups = [...BeuiTapGroups.of(context), this];

    // The panel lives in the root overlay, as the source's portal does: over
    // everything on the page, and able to take taps outside the trigger's box.
    // The overlay's shared stack also gives Escape to the innermost open layer.
    final popover = SingleMotionBuilder(
      value: _open ? 1.0 : 0.0,
      // Open and close each have their own source curve; both trace the same clip.
      motion: motionFor(
        context,
        _open ? _morphEnter : _morphExit,
        isMovement: true,
        reducedFallback: _reduceFade,
      ),
      builder: (context, p, _) => BeuiOverlay(
        open: _open,
        barrier: false,
        trapFocus: false,
        onDismiss: () {
          _returnFocus ??= _firstFocusInTrigger();
          _setOpen(false, returnFocus: true);
        },
        // Outlasts the close, which folds the panel away itself.
        exitDuration: const Duration(milliseconds: 500),
        overlayBuilder: (context, animation, link) =>
            geo == null || (p <= 0.001 && !_open)
            ? const SizedBox.shrink()
            : Positioned(
                left: 0,
                top: 0,
                width: geo.width,
                height: geo.height,
                child: CompositedTransformFollower(
                  link: link,
                  showWhenUnlinked: false,
                  offset: Offset(geo.left, geo.top),
                  child: _MorphPanel(
                    width: geo.width,
                    height: geo.height,
                    radius: widget.radius,
                    side: geo.side,
                    align: widget.align,
                    progress: p.clamp(0.0, 1.0),
                    reduce: reduce,
                    interactive: _open,
                    focusVisible: _focusVisible,
                    colors: colors,
                    content: BeuiTapGroups(
                      groups: tapGroups,
                      child: FocusTraversalOrder(
                        order: const NumericFocusOrder(1),
                        child: TapRegion(
                          groupId: this,
                          behavior: HitTestBehavior.opaque,
                          child: geo.height < _panelSize.height
                              ? SingleChildScrollView(
                                  physics: const ClampingScrollPhysics(),
                                  child: widget.content,
                                )
                              : widget.content,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
        child: trigger,
      ),
    );

    return Focus(
      focusNode: _focus,
      canRequestFocus: _open,
      // Tab goes from the trigger into the panel, not to the page beside it.
      child: FocusTraversalGroup(
        policy: OrderedTraversalPolicy(),
        child: TapRegion(
          groupId: this,
          onTapOutside: _open ? _outsideTap : null,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              // The panel's content, measured off stage at its natural size.
              Positioned(
                left: 0,
                top: 0,
                child: Offstage(
                  // This copy is never seen, so Tab must not reach it.
                  child: ExcludeFocus(
                    child: ConstrainedBox(
                      key: _measureKey,
                      constraints: BoxConstraints(
                        maxWidth: MediaQuery.sizeOf(context).width * 0.92,
                      ),
                      child: BeuiPanelText(child: widget.content),
                    ),
                  ),
                ),
              ),
              popover,
            ],
          ),
        ),
      ),
    );
  }
}

/// Panel rect relative to the trigger's top-left, plus its own size. A morph
/// port of the source's absolute `top-full`/`bottom-full` + `right-0`/`left-0`
/// positioning with a `sideOffset` margin.
class _Geo {
  const _Geo({
    required this.left,
    required this.top,
    required this.width,
    required this.height,
    required this.side,
  });

  /// The side it is really on, which may not be the one asked for.
  final BeuiMorphPopoverSide side;
  final double left;
  final double top;
  final double width;
  final double height;
}

_Geo? _buildGeo(
  Size t,
  Size c,
  BeuiMorphPopoverSide side,
  BeuiMorphPopoverAlign align,
  double gap,
  Rect? screen,
) {
  if (t == Size.zero || c == Size.zero) return null;
  var below = side == BeuiMorphPopoverSide.bottom;
  var left = align == BeuiMorphPopoverAlign.end ? t.width - c.width : 0.0;
  var height = c.height;
  if (screen != null) {
    // On the side asked for, or the roomier one when it does not fit there, and
    // always 12px clear of the screen's edges (source `MorphPopoverSurface`).
    const gutter = 12.0;
    double room(bool below) => math.max(
      0,
      below
          ? screen.bottom - t.height - gap - gutter
          : -screen.top - gap - gutter,
    );
    if (c.height > room(below) && room(!below) > room(below)) below = !below;
    height = math.min(height, room(below));
    left = math.max(
      screen.left + gutter,
      math.min(left, screen.right - c.width - gutter),
    );
  }
  return _Geo(
    left: left,
    top: below ? t.height + gap : -(gap + height),
    width: c.width,
    height: height,
    side: below ? BeuiMorphPopoverSide.bottom : BeuiMorphPopoverSide.top,
  );
}

/// The morphing panel: the clip grows from the corner; the surface fades in,
/// wrapping a drop-shadow and the content clipped by the morphing inset rect.
class _MorphPanel extends StatelessWidget {
  const _MorphPanel({
    required this.width,
    required this.height,
    required this.radius,
    required this.side,
    required this.align,
    required this.progress,
    required this.reduce,
    required this.interactive,
    required this.focusVisible,
    required this.colors,
    required this.content,
  });

  final double width;
  final double height;
  final double radius;
  final BeuiMorphPopoverSide side;
  final BeuiMorphPopoverAlign align;
  final double progress;
  final bool reduce;
  final bool interactive;
  final bool focusVisible;
  final BeuiColors colors;
  final Widget content;

  /// The current clip rect. Collapsed, only an ~8% sliver at the origin corner
  /// shows; at [progress] 1 the whole panel shows. Reduced motion always shows
  /// the full panel (movement dropped).
  Rect _clipRect() {
    if (reduce) return Rect.fromLTWH(0, 0, width, height);
    final hidden = 1.0 - progress; // 1 at corner, 0 when open
    final top =
        (side == BeuiMorphPopoverSide.bottom ? 0.0 : _clipHidden) * hidden;
    final bottom =
        (side == BeuiMorphPopoverSide.bottom ? _clipHidden : 0.0) * hidden;
    final right =
        (align == BeuiMorphPopoverAlign.end ? 0.0 : _clipHidden) * hidden;
    final left =
        (align == BeuiMorphPopoverAlign.end ? _clipHidden : 0.0) * hidden;
    return Rect.fromLTRB(
      left * width,
      top * height,
      width - right * width,
      height - bottom * height,
    );
  }

  @override
  Widget build(BuildContext context) {
    final clip = _clipRect();
    // Solid before it grows (upstream surfaceOpacity). Reduced motion keeps the
    // whole panel and fades it with the progress value instead.
    final surface = reduce
        ? progress
        : (progress / _surfaceFadeEnd).clamp(0.0, 1.0);

    final panel = DecoratedBox(
      decoration: BoxDecoration(
        color: colors.background,
        border: Border.all(color: colors.border),
        borderRadius: BorderRadius.circular(radius),
      ),
      child: Stack(
        children: [
          DefaultTextStyle.merge(
            style: TextStyle(color: colors.foreground),
            child: SizedBox(width: width, height: height, child: content),
          ),
          // Upstream `focus-visible:ring-2 focus-visible:ring-inset ring-ring`:
          // a 2px ring inset from the 1px border, so the clip does not cut it.
          if (focusVisible)
            Positioned.fill(
              child: IgnorePointer(
                child: Padding(
                  padding: const EdgeInsets.all(1),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      border: Border.all(color: colors.ring, width: 2),
                      borderRadius: BorderRadius.circular(radius - 1),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );

    final morphed = Stack(
      clipBehavior: Clip.none,
      children: [
        // Drop-shadow that hugs the growing clipped shape: source
        // `drop-shadow(0 10px 18px rgba(0,0,0,0.14))`.
        // A drop-shadow's blur is its standard deviation, and Flutter's is
        // `blurRadius * 0.57735 + 0.5`, so 18 takes 30.31.
        Positioned.fromRect(
          rect: clip,
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(radius),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x24000000),
                  blurRadius: 30.31,
                  offset: Offset(0, 10),
                ),
              ],
            ),
          ),
        ),
        // Content, clipped by the morphing rounded-rect.
        ClipRRect(clipper: _InsetClipper(clip, radius), child: panel),
      ],
    );

    return IgnorePointer(
      ignoring: !interactive,
      child: Opacity(opacity: surface, child: morphed),
    );
  }
}

/// Clips to the morphing inset rounded-rect — the port of the source's
/// `inset(top right bottom left round radius)` clip-path.
class _InsetClipper extends CustomClipper<RRect> {
  const _InsetClipper(this.rect, this.radius);
  final Rect rect;
  final double radius;

  @override
  RRect getClip(Size size) =>
      RRect.fromRectAndRadius(rect, Radius.circular(radius));

  @override
  bool shouldReclip(_InsetClipper old) =>
      old.rect != rect || old.radius != radius;
}
