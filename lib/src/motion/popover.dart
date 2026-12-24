import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show ImageFilter, lerpDouble;

import 'package:flutter/material.dart';

import '../overlay/beui_overlay.dart';
import '../theme/beui_colors.dart';
import '../tokens/motion.dart';
import '_engine.dart' show SingleMotionBuilder, SpringMotion;
import '_focusable_detector.dart';

/// Which side of the trigger the panel oozes out of.
enum BeuiPopoverSide {
  /// Below the trigger (default).
  bottom,

  /// Above the trigger.
  top,
}

/// Alignment of the panel along the trigger's edge.
enum BeuiPopoverAlign {
  /// Left-aligned (start edge).
  start,

  /// Centered (default).
  center,

  /// Right-aligned (end edge).
  end,
}

/// How the popover is summoned.
enum BeuiPopoverTrigger {
  /// Toggle on tap (default).
  click,

  /// Open on hover / focus, close after a short delay.
  hover,
}

// The source runs two different goo springs — a slower one opening, a snappier
// one closing (`open ? GOO_OPEN_SPRING : GOO_CLOSE_SPRING`), keeping the exit
// faster than the entrance. Framer's `{visualDuration, bounce}` converts to a
// [SpringDescription] at mass 1 by `ω = 2π/(1.2 × visualDuration)`, `ζ = 1 - bounce`,
// `stiffness = ω²`, `damping = 2ζω`.

/// `GOO_OPEN_SPRING` — Framer `{visualDuration: 0.3, bounce: 0.15}`:
/// `ω = 2π/0.36 ≈ 17.45`, `ζ = 0.85`.
const _gooOpenSpring = SpringMotion(
  SpringDescription(mass: 1, stiffness: 304.617, damping: 29.671),
);

/// `GOO_CLOSE_SPRING` — Framer `{visualDuration: 0.21, bounce: 0.15}`:
/// `ω = 2π/0.252 ≈ 24.93`, `ζ = 0.85`.
const _gooCloseSpring = SpringMotion(
  SpringDescription(mass: 1, stiffness: 621.668, damping: 42.387),
);

// A pointer crossing the trigger on its way elsewhere should not burst the
// panel open; one that stops for a moment means it.
const int _hoverOpenDelayMs = 100;
const int _hoverCloseDelayMs = 120;

// Reduced motion trades the morph for a plain fade, out faster than in.
const Duration _fadeInDuration = Duration(milliseconds: 150);
const Duration _fadeOutDuration = Duration(milliseconds: 120);

/// A popover whose panel **oozes** out of the trigger like liquid — the Flutter
/// port of beUI's `popover` (gooey variant).
///
/// The trigger pill and a growing blob are painted into one layer and run
/// through a **goo filter** (Gaussian blur → alpha threshold), so the panel
/// appears to stretch out of the trigger through a molten neck as it opens on
/// the [_gooOpenSpring]. The same rounded-rect morph clips the content, so text
/// reveals with the blob. Geometry (trigger and panel rects in a shared box) is
/// measured at runtime and springs one frame late, matching the source.
///
/// **Collapsed from the source's compound `Popover`/`PopoverTrigger`/
/// `PopoverContent`** into a single widget with a [child] trigger and [content]
/// panel — the same shape as [BeuiTooltip], and the Flutter-idiomatic form of
/// the source's context-wired parts.
///
/// Controlled ([open] + [onOpenChange]) or uncontrolled ([defaultOpen]). Closes
/// on Escape, tap-outside (click mode), or blur (hover mode). A pointer opens a
/// hover popover after a 100ms intent delay; keyboard focus opens it at once.
/// Reduced motion drops the goo filter and the melt: the panel holds its full
/// size and fades in over 150ms, or out over 120ms.
class BeuiPopover extends StatefulWidget {
  /// Creates a popover around [child].
  const BeuiPopover({
    required this.child,
    required this.content,
    this.open,
    this.defaultOpen = false,
    this.onOpenChange,
    this.trigger = BeuiPopoverTrigger.click,
    this.side = BeuiPopoverSide.bottom,
    this.align = BeuiPopoverAlign.center,
    this.sideOffset = 14,
    this.panelRadius = 16,
    this.gooStrength = 8,
    super.key,
  });

  /// The trigger. A press anywhere on it toggles the popover, unless the child
  /// handles the press itself. To use a real button, which also takes the
  /// keyboard, give it an `onPressed` that flips [open].
  final Widget child;

  /// The panel body.
  final Widget content;

  /// Controlled open state. When null the popover manages its own.
  final bool? open;

  /// Uncontrolled initial open state.
  final bool defaultOpen;

  /// Notified when the open state should change (barrier/Esc/toggle).
  final ValueChanged<bool>? onOpenChange;

  /// How the popover opens. Defaults to [BeuiPopoverTrigger.click].
  final BeuiPopoverTrigger trigger;

  /// Which side the panel oozes out of. Defaults to [BeuiPopoverSide.bottom].
  final BeuiPopoverSide side;

  /// Alignment along the trigger edge. Defaults to [BeuiPopoverAlign.center].
  final BeuiPopoverAlign align;

  /// Gap between trigger and panel, in px — the length of the gooey neck.
  final double sideOffset;

  /// Corner radius of the open panel, in px.
  final double panelRadius;

  /// Blur radius feeding the goo filter — higher melts more.
  final double gooStrength;

  @override
  State<BeuiPopover> createState() => _BeuiPopoverState();
}

class _BeuiPopoverState extends State<BeuiPopover> {
  final GlobalKey _triggerKey = GlobalKey();
  final GlobalKey _measureKey = GlobalKey();

  bool _internalOpen = false;
  Size _triggerSize = Size.zero;
  Size _panelSize = Size.zero;

  /// Owned by the state so the `Focus` that hosts the Esc binding can stay
  /// mounted across the whole open/close cycle — see the note in [build].
  final FocusNode _focusNode = FocusNode(debugLabel: 'BeuiPopover');

  /// Around a hover trigger. It is a Tab stop of its own only when the trigger
  /// has none.
  final FocusNode _hoverFocus = FocusNode(debugLabel: 'BeuiPopover hover');

  /// Pending hover-intent open. Cancelled by a close, a focus open, or dispose.
  Timer? _openTimer;

  /// Reduced motion only: the fade has finished and the panel is folded away.
  bool _folded = false;

  /// Whether a press elsewhere is what closes the panel. Focus belongs to
  /// whatever was pressed.
  bool _outside = false;

  void _outsideTap(PointerDownEvent event) {
    _setOpen(false, outside: true);
  }

  bool get _open => widget.open ?? _internalOpen;

  @override
  void initState() {
    super.initState();
    _internalOpen = widget.defaultOpen;
  }

  /// Cancellable, so re-hovering inside the delay (or disposing mid-delay)
  /// doesn't leave a stale close still pending. See the note in
  /// `message_bubble.dart`'s `_ContentRevealState._delay`.
  Timer? _closeTimer;

  @override
  void dispose() {
    _closeTimer?.cancel();
    _openTimer?.cancel();
    _focusNode.dispose();
    _hoverFocus.dispose();
    super.dispose();
  }

  /// Moves focus into the panel when it opens (so the Esc binding is live) and
  /// releases it when it closes. Previously this fell out of the `Focus` widget
  /// being mounted/unmounted with `autofocus: true`; the wrapper is now
  /// permanent, so the focus move is explicit.
  ///
  /// Deliberately edge-triggered on [_open]. Re-asserting focus on every frame
  /// would yank it back from anything the user tabbed to while the panel was
  /// open — `autofocus` only ever fired once, and so does this.
  bool? _focusSyncedOpen;

  /// The control in the trigger that had focus when the panel opened. Focus goes
  /// back there when the panel closes from inside.
  FocusNode? _returnFocus;

  /// Whether the close in progress hands focus back. Read when the close is
  /// asked for: closing turns [_focusNode] off, which drops focus with it.
  bool _restoreFocus = false;

  bool _isInsideTrigger(FocusNode node) {
    var inside = false;
    node.context?.visitAncestorElements((ancestor) {
      inside = ancestor == _triggerKey.currentContext;
      return !inside;
    });
    return inside;
  }

  void _syncFocus() {
    if (widget.trigger != BeuiPopoverTrigger.click) return;
    if (_focusSyncedOpen == _open) return;
    _focusSyncedOpen = _open;
    if (_open) {
      final primary = FocusManager.instance.primaryFocus;
      _restoreFocus = false;
      _returnFocus = primary != null && _isInsideTrigger(primary)
          ? primary
          : _focusNode.traversalDescendants.where(_isInsideTrigger).firstOrNull;
      _focusNode.requestFocus();
      return;
    }
    final target = _returnFocus;
    _returnFocus = null;
    if (_restoreFocus && target?.context != null && target!.canRequestFocus) {
      target.requestFocus();
    } else if (_focusNode.hasFocus) {
      _focusNode.unfocus();
    }
  }

  @override
  void didUpdateWidget(BeuiPopover oldWidget) {
    super.didUpdateWidget(oldWidget);
    // A close made by the owner. The panel still holds focus here.
    if (oldWidget.open == true && widget.open == false && !_outside) {
      _restoreFocus = _restoreFocus || _focusNode.hasFocus;
    }
    // The owner kept it open: that press closed nothing.
    if (_open) _outside = false;
  }

  void _setOpen(bool next, {bool outside = false}) {
    // Re-hovering (or refocusing) inside the close delay cancels it — a
    // pointer that dips out and back in should never see the panel close.
    if (next) {
      _closeTimer?.cancel();
      _closeTimer = null;
    }
    _openTimer?.cancel();
    _openTimer = null;
    final was = _open;
    _outside = outside;
    if (was && !next) _restoreFocus = !_outside && _focusNode.hasFocus;
    if (widget.open == null) {
      setState(() => _internalOpen = next);
    }
    if (was != next) widget.onOpenChange?.call(next);
  }

  /// How far the panel must move sideways to stay 8px inside the screen. The
  /// trigger's screen position comes from the last layout, so this is read at
  /// build and follows the next rebuild.
  double _edgeShift(BuildContext context) {
    final box = _triggerKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null ||
        !box.attached ||
        !box.hasSize ||
        _panelSize == Size.zero) {
      return 0;
    }
    final tW = _triggerSize.width, cW = _panelSize.width;
    final base = switch (widget.align) {
      BeuiPopoverAlign.start => 0.0,
      BeuiPopoverAlign.end => tW - cW,
      BeuiPopoverAlign.center => (tW - cW) / 2,
    };
    return _edgeFit(base, cW, beuiScreenIn(box, MediaQuery.sizeOf(context)));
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
      _hoverFocus.skipTraversal = _hoverFocus.traversalDescendants.isNotEmpty;
    });
    final colors = BeuiColors.resolve(context);
    final reduce = MediaQuery.disableAnimationsOf(context);
    if (_open) _folded = false;
    // Reduced motion holds the panel at full size while it fades out, then folds it away.
    final shown = _open || (reduce && !_folded);

    final geo = _buildGeo(
      _triggerSize,
      _panelSize,
      widget.side,
      widget.align,
      widget.sideOffset,
      widget.panelRadius,
      shift: _edgeShift(context),
    );

    final trigger = KeyedSubtree(key: _triggerKey, child: widget.child);

    final isClick = widget.trigger == BeuiPopoverTrigger.click;
    final tapGroups = [...BeuiTapGroups.of(context), this];
    final Widget triggerWrapped = isClick
        // One node with the trigger's own name, that says whether it is open.
        ? MergeSemantics(
            child: Semantics(
              button: true,
              expanded: _open,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => _setOpen(!_open),
                child: trigger,
              ),
            ),
          )
        : BeuiFocusableDetector(
            focusNode: _hoverFocus,
            includeFocusSemantics: false,
            // A pointer waits a beat; keyboard focus is deliberate and opens at once.
            onShowHoverHighlight: (h) => h ? _scheduleOpen() : _scheduleClose(),
            onFocusChange: (f) => f ? _setOpen(true) : _scheduleClose(),
            child: trigger,
          );

    // The panel lives in the root overlay, as the source's portal does: over
    // everything on the page, and able to take taps outside the trigger's box.
    // The overlay's shared stack also gives Escape to the innermost open layer,
    // so a popover inside a modal closes first, then the modal.
    final popover = SingleMotionBuilder(
      // Under reduced motion the morph is a snap, so `shown` holds the panel
      // at full size for the whole fade-out (the fade is in [_fadeLayer]).
      value: shown ? 1.0 : 0.0,
      motion: motionFor(
        context,
        _open ? _gooOpenSpring : _gooCloseSpring,
        isMovement: true,
        reducedFallback: beuiSpringSnap,
      ),
      builder: (context, spring, _) {
        // Reduced motion has no morph: the panel is wholly there or wholly
        // gone at once, and the fade carries the change. The spring is
        // only a settle under normal motion.
        final p = reduce ? (shown ? 1.0 : 0.0) : spring;
        return BeuiOverlay(
          open: _open,
          barrier: false,
          trapFocus: false,
          onDismiss: () => _setOpen(false),
          // Outlasts the close spring, which folds the panel away itself.
          exitDuration: const Duration(milliseconds: 400),
          overlayBuilder: (context, animation, link) =>
              geo == null || (p <= 0.001 && !shown)
              ? const SizedBox.shrink()
              // Sized here, so a layer taller than the screen is not cut to it.
              : Positioned(
                  left: 0,
                  top: 0,
                  width: geo.layerW,
                  height: geo.layerH,
                  child: CompositedTransformFollower(
                    link: link,
                    showWhenUnlinked: false,
                    offset: Offset(geo.left, geo.top),
                    child: _fadeLayer(
                      reduce: reduce,
                      open: _open,
                      child: _panel(geo, p, colors, reduce, tapGroups),
                    ),
                  ),
                ),
          // It never fades: only the panel does.
          child: FocusTraversalOrder(
            order: const NumericFocusOrder(0),
            child: triggerWrapped,
          ),
        );
      },
    );

    return Focus(
      focusNode: _focusNode,
      canRequestFocus: _open && isClick,
      // It has no name, so a screen reader would stop here and say nothing.
      includeSemantics: false,
      // Tab goes from the trigger into the panel, not to the page beside it.
      child: FocusTraversalGroup(
        policy: OrderedTraversalPolicy(),
        child: TapRegion(
          groupId: this,
          onTapOutside: _open && isClick ? _outsideTap : null,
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
                      // The source's min(92vw, 20rem), and never wider than the
                      // screen less 16px, so a narrow screen keeps the panel
                      // inside its margins.
                      constraints: BoxConstraints(
                        maxWidth: math.min(
                          MediaQuery.sizeOf(context).width - 16,
                          math.min(
                            MediaQuery.sizeOf(context).width * 0.92,
                            320,
                          ),
                        ),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: BeuiPanelText(child: widget.content),
                      ),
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

  /// The goo and, over it, the content clipped by the same morph.
  Widget _panel(
    _Geo geo,
    double p,
    BeuiColors colors,
    bool reduce,
    List<Object> tapGroups,
  ) {
    Widget content = _GooContent(
      geo: geo,
      progress: p,
      interactive: _open,
      color: colors.popoverForeground,
      group: this,
      content: widget.content,
    );
    if (widget.trigger == BeuiPopoverTrigger.hover) {
      // The pointer may cross to the panel, and stay there.
      content = MouseRegion(
        hitTestBehavior: HitTestBehavior.deferToChild,
        onEnter: (_) => _setOpen(true),
        onExit: (_) => _scheduleClose(),
        child: content,
      );
    }
    content = BeuiTapGroups(
      groups: tapGroups,
      child: FocusTraversalOrder(
        order: const NumericFocusOrder(1),
        child: content,
      ),
    );
    return Stack(
      fit: StackFit.expand,
      clipBehavior: Clip.none,
      children: [
        IgnorePointer(
          child: ClipPath(
            clipper: _TriggerCutout(geo),
            child: _GooBody(
              geo: geo,
              progress: p,
              color: colors.popover,
              gooStrength: widget.gooStrength,
              reduce: reduce,
            ),
          ),
        ),
        content,
      ],
    );
  }

  /// Reduced motion: the panel fades instead of morphing. Only the fade runs
  /// here; under normal motion [child] is shown as it is.
  Widget _fadeLayer({
    required bool reduce,
    required bool open,
    required Widget child,
  }) {
    return !reduce
        ? child
        : TweenAnimationBuilder<double>(
            // Begins at 0 so a panel that mounts while opening fades in.
            tween: Tween<double>(begin: 0, end: open ? 1 : 0),
            duration: open ? _fadeInDuration : _fadeOutDuration,
            onEnd: () {
              if (mounted && !_open) setState(() => _folded = true);
            },
            builder: (context, value, child) =>
                Opacity(opacity: value, child: child),
            child: child,
          );
  }

  void _scheduleOpen() {
    _closeTimer?.cancel();
    _closeTimer = null;
    // Already open, or about to be: nothing to schedule.
    if (_open || _openTimer != null) return;
    _openTimer = Timer(const Duration(milliseconds: _hoverOpenDelayMs), () {
      _openTimer = null;
      if (mounted) _setOpen(true);
    });
  }

  void _scheduleClose() {
    _openTimer?.cancel();
    _openTimer = null;
    _closeTimer?.cancel();
    _closeTimer = Timer(const Duration(milliseconds: _hoverCloseDelayMs), () {
      if (mounted && widget.trigger == BeuiPopoverTrigger.hover) {
        _setOpen(false);
      }
    });
  }
}

/// Trigger and panel rects in one shared local coordinate box (origin at the
/// box top-left). A direct port of the source `buildGeo`.
class _Geo {
  const _Geo({
    required this.layerW,
    required this.layerH,
    required this.left,
    required this.top,
    required this.trigger,
    required this.panel,
  });
  final double layerW;
  final double layerH;
  final double left; // offset of the box from the trigger top-left
  final double top;
  final _RRect trigger;
  final _RRect panel;
}

class _RRect {
  const _RRect(this.x, this.y, this.w, this.h, this.r);
  final double x;
  final double y;
  final double w;
  final double h;
  final double r;
}

/// Keeps a panel [margin] inside the [screen]: the horizontal shift that brings
/// a panel spanning [left]..[left] + [width] back within the screen edges.
/// Zero when it already fits.
double _edgeFit(double left, double width, Rect screen) {
  const margin = 8.0;
  if (left < screen.left + margin) return screen.left + margin - left;
  if (left + width > screen.right - margin) {
    return screen.right - margin - (left + width);
  }
  return 0;
}

_Geo? _buildGeo(
  Size t,
  Size c,
  BeuiPopoverSide side,
  BeuiPopoverAlign align,
  double gap,
  double panelRadius, {
  double shift = 0,
}) {
  if (t == Size.zero || c == Size.zero) return null;
  final tW = t.width, tH = t.height, cW = c.width, cH = c.height;
  final py = side == BeuiPopoverSide.bottom ? tH + gap : -(gap + cH);
  // [shift] moves the panel, not the trigger: the neck still joins the trigger.
  final px =
      shift +
      switch (align) {
        BeuiPopoverAlign.start => 0.0,
        BeuiPopoverAlign.end => tW - cW,
        BeuiPopoverAlign.center => (tW - cW) / 2,
      };

  final left = px < 0 ? px : 0.0;
  final top = py < 0 ? py : 0.0;
  final layerW = (tW > px + cW ? tW : px + cW) - left;
  final layerH = (tH > py + cH ? tH : py + cH) - top;
  final triggerRadius = tH / 2 < panelRadius ? tH / 2 : panelRadius;

  return _Geo(
    layerW: layerW,
    layerH: layerH,
    left: left,
    top: top,
    trigger: _RRect(-left, -top, tW, tH, triggerRadius),
    panel: _RRect(px - left, py - top, cW, cH, panelRadius),
  );
}

/// Interpolates the morphing rect (trigger → panel) at [p].
_RRect _rectForProgress(_Geo geo, double p) {
  final a = geo.trigger, b = geo.panel;
  return _RRect(
    lerpDouble(a.x, b.x, p)!,
    lerpDouble(a.y, b.y, p)!,
    lerpDouble(a.w, b.w, p)!,
    lerpDouble(a.h, b.h, p)!,
    lerpDouble(a.r, b.r, p)!,
  );
}

/// The goo layer: a static trigger pill plus the morphing blob, painted in the
/// popover color and (unless [reduce]) run through the blur→threshold goo
/// filter so the two merge with a liquid neck.
class _GooBody extends StatelessWidget {
  const _GooBody({
    required this.geo,
    required this.progress,
    required this.color,
    required this.gooStrength,
    required this.reduce,
  });

  final _Geo geo;
  final double progress;
  final Color color;
  final double gooStrength;
  final bool reduce;

  @override
  Widget build(BuildContext context) {
    final blob = _rectForProgress(geo, progress);
    final shapes = Stack(
      children: [
        // Static trigger pill.
        Positioned(
          left: geo.trigger.x,
          top: geo.trigger.y,
          width: geo.trigger.w,
          height: geo.trigger.h,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(geo.trigger.r),
            ),
          ),
        ),
        // Morphing blob.
        Positioned(
          left: blob.x,
          top: blob.y,
          width: blob.w,
          height: blob.h,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(blob.r),
            ),
          ),
        ),
      ],
    );

    if (reduce) return shapes;

    // Goo filter: blur, then an alpha-threshold color matrix that re-sharpens
    // the blurred alpha back into a solid shape with a liquid neck — the port
    // of the source SVG `feGaussianBlur` + `feColorMatrix (…22 -10)`. Flutter's
    // matrix works in 0..255, so the SVG's `alpha*22 - 10` (0..1) becomes
    // `alpha*22 - 10*255`.
    //
    // The threshold is a layer of its own, not composed with the blur: Impeller
    // blurs at a low resolution, and a composed threshold would turn those
    // large pixels into a blocky edge.
    return ColorFiltered(
      colorFilter: const ColorFilter.matrix(<double>[
        1, 0, 0, 0, 0, //
        0, 1, 0, 0, 0, //
        0, 0, 1, 0, 0, //
        0, 0, 0, 22, -2550, //
      ]),
      child: ImageFiltered(
        // Without a tile mode the blur smears its edge pixels outward, and the
        // threshold turns the smear into hard corners.
        imageFilter: ImageFilter.blur(
          sigmaX: gooStrength,
          sigmaY: gooStrength,
          tileMode: TileMode.decal,
        ),
        child: shapes,
      ),
    );
  }
}

/// The panel content, clipped by the morphing rect so it reveals with the blob.
class _GooContent extends StatelessWidget {
  const _GooContent({
    required this.geo,
    required this.progress,
    required this.interactive,
    required this.color,
    required this.group,
    required this.content,
  });

  final _Geo geo;
  final double progress;
  final bool interactive;
  final Color color;

  /// The tap region the trigger is in: a press on the panel is not outside.
  final Object group;
  final Widget content;

  @override
  Widget build(BuildContext context) {
    final clip = _rectForProgress(geo, progress);
    return IgnorePointer(
      ignoring: !interactive,
      child: ClipRRect(
        clipper: _RRectClipper(clip),
        child: Stack(
          children: [
            Positioned(
              left: geo.panel.x,
              top: geo.panel.y,
              width: geo.panel.w,
              height: geo.panel.h,
              child: TapRegion(
                groupId: group,
                behavior: HitTestBehavior.opaque,
                child: DefaultTextStyle.merge(
                  style: TextStyle(color: color),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: content,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RRectClipper extends CustomClipper<RRect> {
  _RRectClipper(this.rect);
  final _RRect rect;

  @override
  RRect getClip(Size size) => RRect.fromRectAndRadius(
    Rect.fromLTWH(rect.x, rect.y, rect.w, rect.h),
    Radius.circular(rect.r),
  );

  @override
  bool shouldReclip(_RRectClipper old) =>
      old.rect.x != rect.x ||
      old.rect.y != rect.y ||
      old.rect.w != rect.w ||
      old.rect.h != rect.h ||
      old.rect.r != rect.r;
}

/// Everything but the trigger's own shape. The goo is drawn over the page, so
/// without this it would cover the trigger (source `triggerCutout`).
class _TriggerCutout extends CustomClipper<Path> {
  const _TriggerCutout(this.geo);
  final _Geo geo;

  @override
  Path getClip(Size size) {
    final t = geo.trigger;
    return Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(Offset.zero & size)
      ..addRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(t.x, t.y, t.w, t.h),
          Radius.circular(t.r),
        ),
      );
  }

  @override
  bool shouldReclip(_TriggerCutout old) => old.geo != geo;
}
