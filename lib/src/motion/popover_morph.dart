import 'package:flutter/material.dart';

import '../overlay/beui_overlay.dart';
import '../theme/beui_colors.dart';
import '../tokens/motion.dart' show beuiEaseOut, motionFor;
import '_engine.dart' show CurvedMotion, SingleMotionBuilder, SpringMotion;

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
/// visualDuration gives ω = 2π / 0.26 and ζ = 1, so stiffness ω² and damping 2ω.
const _morphEnter = SpringMotion(
  SpringDescription(mass: 1, stiffness: 584.0, damping: 48.33),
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

class _BeuiMorphPopoverState extends State<BeuiMorphPopover> {
  final GlobalKey _triggerKey = GlobalKey();
  final GlobalKey _measureKey = GlobalKey();

  bool _internalOpen = false;
  Size _triggerSize = Size.zero;
  Size _panelSize = Size.zero;

  /// Holds focus while the panel is open, so the keyboard is inside it.
  final FocusNode _focus = FocusNode(debugLabel: 'BeuiMorphPopover');

  /// Bounds of the open panel. A press inside them is not outside: a `TapRegion`
  /// only counts presses inside its own trigger-sized box.
  final GlobalKey _panelKey = GlobalKey();
  bool? _focusSyncedOpen;

  /// Whether a pointer press lands on the open panel.
  ///
  bool _insidePanel(Offset global) {
    final box = _panelKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.attached || !box.hasSize) return false;
    return (box.localToGlobal(Offset.zero) & box.size).contains(global);
  }

  void _outsideTap(PointerDownEvent event) {
    if (_insidePanel(event.position)) return;
    _dismissedByOutside = true;
    _setOpen(false);
    _dismissedByOutside = false;
  }

  /// The focus that was inside the trigger when the panel opened (the trigger's
  /// own button, typically). Focus goes back there when the panel closes.
  FocusNode? _returnFocus;

  /// Set while a press outside closes the panel: focus belongs to what was pressed.
  bool _dismissedByOutside = false;

  /// Set while Escape closes the panel.
  bool _dismissedByEscape = false;

  /// The focused node inside the trigger, or null when focus is elsewhere.
  FocusNode? _focusInsideTrigger() {
    final primary = FocusManager.instance.primaryFocus;
    final trigger = _triggerKey.currentContext;
    if (primary == null || trigger == null || primary.context == null) {
      return null;
    }
    var inside = false;
    primary.context!.visitAncestorElements((ancestor) {
      if (ancestor == trigger) {
        inside = true;
        return false;
      }
      return true;
    });
    return inside ? primary : null;
  }

  /// Hands focus back to the trigger after the panel closes. It returns on
  /// Escape, and on a close made from inside the panel. It does not return when
  /// the user pressed outside on another control, or when focus has gone
  /// elsewhere.
  void _restoreFocus({required bool escape}) {
    final target = _returnFocus;
    _returnFocus = null;
    if (target == null || !target.canRequestFocus) return;
    if (escape) {
      debugPrint("TRACE before req=${FocusManager.instance.primaryFocus}");
      target.requestFocus();
      debugPrint("TRACE after req=${FocusManager.instance.primaryFocus}");
      return;
    }
    if (_dismissedByOutside || !_focus.hasFocus) return;
    target.requestFocus();
  }

  /// Focus-visible: the ring shows only when the keyboard is in use, as the
  /// source's `focus-visible:ring-2` does.
  bool get _focusVisible =>
      _focus.hasFocus &&
      FocusManager.instance.highlightMode == FocusHighlightMode.traditional;

  bool get _open => widget.open ?? _internalOpen;

  void _onFocusChanged() {
    if (mounted) setState(() {});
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
      _restoreFocus(escape: false);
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
    if (_focusSyncedOpen == _open) return;
    _focusSyncedOpen = _open;
    if (_open) {
      _returnFocus = _focusInsideTrigger();
      _focus.requestFocus();
    } else if (_focus.hasFocus) {
      _focus.unfocus();
    }
  }

  void _setOpen(bool next) {
    final was = _open;
    if (was && !next) _restoreFocus(escape: _dismissedByEscape);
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
    );

    final trigger = GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => _setOpen(!_open),
      child: KeyedSubtree(key: _triggerKey, child: widget.child),
    );

    final stack = Stack(
      clipBehavior: Clip.none,
      children: [
        // Off-stage measurement of the panel content at its natural size.
        Positioned(
          left: 0,
          top: 0,
          child: Offstage(
            child: ConstrainedBox(
              key: _measureKey,
              constraints: BoxConstraints(
                maxWidth: MediaQuery.sizeOf(context).width * 0.92,
              ),
              child: widget.content,
            ),
          ),
        ),
        // Trigger.
        trigger,
        // The morphing panel.
        if (geo != null)
          Positioned(
            left: geo.left,
            top: geo.top,
            width: geo.width,
            height: geo.height,
            child: KeyedSubtree(
              key: _panelKey,
              child: SingleMotionBuilder(
                value: _open ? 1.0 : 0.0,
                // Open and close each have their own source curve; both trace the same clip.
                motion: motionFor(
                  context,
                  _open ? _morphEnter : _morphExit,
                  isMovement: true,
                  reducedFallback: _reduceFade,
                ),
                builder: (context, p, _) {
                  if (p <= 0.001 && !_open) {
                    return const SizedBox.shrink();
                  }
                  return _MorphPanel(
                    width: geo.width,
                    height: geo.height,
                    radius: widget.radius,
                    side: widget.side,
                    align: widget.align,
                    progress: p.clamp(0.0, 1.0),
                    reduce: reduce,
                    interactive: _open,
                    focusVisible: _focusVisible,
                    colors: colors,
                    content: widget.content,
                  );
                },
              ),
            ),
          ),
      ],
    );

    // Always mounted, so the morph's state survives a toggle. Escape goes
    // through BeuiOverlay's shared stack, so it closes only the innermost layer.
    return BeuiOverlay(
      open: _open,
      barrier: false,
      trapFocus: false,
      onDismiss: () {
        _dismissedByEscape = true;
        _setOpen(false);
        _dismissedByEscape = false;
      },
      overlayBuilder: (context, animation, link) => const SizedBox.shrink(),
      child: Focus(
        focusNode: _focus,
        canRequestFocus: _open,
        child: TapRegion(
          onTapOutside: _open ? _outsideTap : null,
          child: stack,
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
  });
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
) {
  if (t == Size.zero || c == Size.zero) return null;
  final tW = t.width, tH = t.height, cW = c.width, cH = c.height;
  final top = side == BeuiMorphPopoverSide.bottom ? tH + gap : -(gap + cH);
  final left = align == BeuiMorphPopoverAlign.end ? tW - cW : 0.0;
  return _Geo(left: left, top: top, width: cW, height: cH);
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
        Positioned.fromRect(
          rect: clip,
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(radius),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x24000000),
                  blurRadius: 18,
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
