import 'dart:async';
import 'dart:math' as math;

import 'package:clock/clock.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import '../overlay/beui_overlay.dart';
import '../overlay/semantics_move_guard.dart';
import '../theme/beui_colors.dart';
import '../tokens/motion.dart';
import '../tokens/shadows.dart';
import '_input_modality.dart';

class _TooltipProviderScope extends InheritedWidget {
  const _TooltipProviderScope({required this.state, required super.child});
  final _TooltipProviderState state;

  static _TooltipProviderState? maybeOf(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<_TooltipProviderScope>()
      ?.state;

  @override
  bool updateShouldNotify(_TooltipProviderScope oldWidget) =>
      state != oldWidget.state;
}

/// Timing and warm-window scope shared by descendant tooltips.
class BeuiTooltipProvider extends StatefulWidget {
  const BeuiTooltipProvider({
    required this.child,
    this.delay,
    this.closeDelay,
    this.skipDelay,
    super.key,
  });

  final Duration? delay;
  final Duration? closeDelay;
  final Duration? skipDelay;
  final Widget child;

  @override
  State<BeuiTooltipProvider> createState() => _TooltipProviderState();
}

class _TooltipProviderState extends State<BeuiTooltipProvider> {
  _TooltipProviderState? _parent;
  Duration get delay =>
      widget.delay ?? _parent?.delay ?? const Duration(milliseconds: 120);
  Duration get closeDelay =>
      widget.closeDelay ?? _parent?.closeDelay ?? Duration.zero;
  Duration get skipDelay =>
      widget.skipDelay ??
      _parent?.skipDelay ??
      const Duration(milliseconds: 300);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _parent = _TooltipProviderScope.maybeOf(context);
  }

  @override
  Widget build(BuildContext context) =>
      _TooltipProviderScope(state: this, child: widget.child);
}

// Source timing providers configure delays. Ownership and the last close are
// shared across providers and tooltips without a provider.
final _tooltipSession = _TooltipSession();

class _TooltipSession {
  int clients = 0;
  final pending = <Object, VoidCallback>{};

  void detach(Object owner) {
    release(owner);
    if (--clients == 0) _closedAt = null;
  }

  Object? _active;
  bool _activeVisible = false;
  VoidCallback? _closeActive;
  DateTime? _closedAt;

  bool isWarm(Duration skipDelay) =>
      _closedAt != null && clock.now().difference(_closedAt!) < skipDelay;

  /// Another label holds the session, so the pointer is crossing between
  /// triggers and this one should open at once.
  bool hasOtherActive(Object owner) => _active != null && _active != owner;

  void claim(Object owner, VoidCallback close) {
    final cancelled = pending.entries
        .where((entry) => entry.key != owner)
        .map((entry) => entry.value)
        .toList();
    pending.clear();
    for (final cancel in cancelled) {
      cancel();
    }
    if (_active != owner) {
      _closeActive?.call();
      _activeVisible = false;
    }
    _active = owner;
    _closeActive = close;
  }

  void markVisible(Object owner) {
    if (_active == owner) _activeVisible = true;
  }

  void release(Object owner, {bool warm = true}) {
    pending.remove(owner);
    if (_active == owner) {
      _active = null;
      _closeActive = null;
      if (warm && _activeVisible) _closedAt = clock.now();
      _activeVisible = false;
    }
  }
}

/// The trigger slot of [BeuiTooltip.composed]. Child handlers remain intact.
class BeuiTooltipTrigger extends StatelessWidget {
  const BeuiTooltipTrigger({required this.child, super.key});
  final Widget child;
  @override
  Widget build(BuildContext context) => child;
}

/// Content and placement for [BeuiTooltip.composed].
class BeuiTooltipContent extends StatelessWidget {
  const BeuiTooltipContent({
    required this.child,
    this.side = BeuiTooltipSide.top,
    this.align = BeuiTooltipAlign.center,
    this.arrow = false,
    this.sideOffset = 8,
    super.key,
  });
  final Widget child;
  final BeuiTooltipSide side;
  final BeuiTooltipAlign align;
  final bool arrow;
  final double sideOffset;
  @override
  Widget build(BuildContext context) => child;
}

/// Which side of the trigger the tooltip appears on.
enum BeuiTooltipSide {
  /// Above the trigger (default).
  top,

  /// To the right.
  right,

  /// Below.
  bottom,

  /// To the left.
  left,
}

/// Alignment of the tooltip along the cross axis of [BeuiTooltipSide].
enum BeuiTooltipAlign {
  /// Start edge (left for top/bottom, top for left/right).
  start,

  /// Centered on the trigger (default).
  center,

  /// End edge (right for top/bottom, bottom for left/right).
  end,
}

/// A hover, keyboard-focus, and touch tooltip built on [BeuiOverlay].
///
/// Hover respects [delay]; keyboard focus and touch taps reveal immediately.
/// The source's `TooltipSurface` scales from 0.94 and fades over 180ms, then
/// exits over 120ms. Reduced motion keeps the fade without scaling. A pointer
/// corridor lets the user cross the gap onto the label without closing it.
class BeuiTooltip extends StatefulWidget {
  /// Creates a tooltip around [child].
  const BeuiTooltip({
    required this.content,
    required this.child,
    this.side = BeuiTooltipSide.top,
    this.align = BeuiTooltipAlign.center,
    this.arrow = false,
    this.disabled = false,
    this.delay,
    this.closeDelay,
    this.sideOffset = 8,
    this.open,
    this.defaultOpen = false,
    this.onOpenChange,
    this.followCursor = false,
    this.avoidCollisions = true,
    this.externalAnchor,
    this.anchorLink,
    this.asLabel = false,
    this.semanticLabel,
    super.key,
  }) : assert((externalAnchor == null) == (anchorLink == null));

  /// Composes typed trigger and content slots without painting content inline.
  BeuiTooltip.composed({
    required BeuiTooltipTrigger trigger,
    required BeuiTooltipContent tooltip,
    this.disabled = false,
    this.delay,
    this.closeDelay,
    this.open,
    this.defaultOpen = false,
    this.onOpenChange,
    this.followCursor = false,
    this.avoidCollisions = true,
    this.externalAnchor,
    this.anchorLink,
    this.asLabel = false,
    this.semanticLabel,
    super.key,
  }) : assert((externalAnchor == null) == (anchorLink == null)),
       child = trigger,
       content = tooltip.child,
       side = tooltip.side,
       align = tooltip.align,
       arrow = tooltip.arrow,
       sideOffset = tooltip.sideOffset;

  /// The tooltip body (usually a [Text]).
  final Widget content;

  /// The trigger.
  final Widget child;

  /// Which side to show on.
  final BeuiTooltipSide side;

  /// Cross-axis alignment against the trigger.
  final BeuiTooltipAlign align;

  /// Draw a pointer toward the trigger (source `arrow`).
  final bool arrow;

  /// Never show, e.g. while the label it carries is already visible.
  final bool disabled;

  /// Delay before opening on hover/focus (skipped within the warm window).
  final Duration? delay;

  /// Delay after leaving both trigger and tooltip.
  final Duration? closeDelay;

  /// Gap between trigger and floating surface in logical pixels.
  final double sideOffset;

  /// Controlled visibility. Omit to let pointer and focus manage visibility.
  final bool? open;

  /// Initial uncontrolled visibility.
  final bool defaultOpen;

  /// Visibility requests from hover, focus, touch, Escape, or outside presses.
  final ValueChanged<bool>? onOpenChange;

  /// Track the pointer while open; focus-triggered tooltips remain anchored.
  final bool followCursor;

  /// Flip sides and shift the surface to keep it inside the viewport.
  final bool avoidCollisions;

  /// Measurement key for an external [CompositedTransformTarget]. Supply with
  /// [anchorLink]. Both must identify the same mounted target. An absent target
  /// hides the surface without changing controlled [open] ownership.
  final GlobalKey? externalAnchor;

  /// Link of the external target identified by [externalAnchor]. The child
  /// remains the local interaction slot and does not become a second target.
  final LayerLink? anchorLink;

  /// Use the tooltip text as an icon-only trigger's accessible name.
  final bool asLabel;

  /// Accessible text for rich content. Plain [Text] content is inferred.
  /// Decorative shortcut text can be excluded from this label.
  final String? semanticLabel;

  @override
  State<BeuiTooltip> createState() => _BeuiTooltipState();
}

class _BeuiTooltipState extends State<BeuiTooltip> with WidgetsBindingObserver {
  static int _nextSemanticsId = 0;
  final String _semanticsIdentifier = 'beui-tooltip-${_nextSemanticsId++}';
  final Object _owner = Object();
  final SemanticsTag _activationTag = SemanticsTag('Tooltip activation');
  final GlobalKey _triggerKey = GlobalKey();
  final GlobalKey _surfaceKey = GlobalKey();
  final FocusNode _triggerFocus = FocusNode(
    debugLabel: 'Tooltip trigger scope',
  );
  late bool _internalOpen = widget.defaultOpen;
  // The anchor is inside something inert. Hides the label even when controlled
  // `open` is true, as upstream's `open && !anchorInert`.
  bool _anchorIsInert = false;
  // The label is requested open (controlled or uncontrolled) but may be held
  // back: by an inert anchor, or by a reference scrolled out of view.
  bool get _requested => !widget.disabled && (widget.open ?? _internalOpen);
  bool _referenceHidden = false;
  bool get _open => _requested && !_anchorIsInert && !_referenceHidden;
  bool _focused = false;
  bool _pointerFocus = false;
  PointerDeviceKind? _pointerKind;
  bool _suppressed = false;
  // Show and hide without the fade: keyboard focus, a warm neighbour, a label
  // replaced by another, Escape, or focus leaving by the keyboard.
  bool _instant = false;
  // Where the arrow's centre sits along the surface's edge, in overlay coordinates
  // relative to the surface. Null until the first measurement.
  double? _arrowAlong;
  Offset? _touchStart;
  bool _touchWasOpen = false;
  ({Path corridor, Rect source, Rect target})? _grace;
  Timer? _timer;
  Offset? _pointerGlobal;
  BeuiTooltipSide? _resolvedSide;
  _TooltipProviderState? _provider;
  bool _positionPending = false;
  bool _positioned = false;
  bool _anchorWatchPending = false;
  Rect? _lastAnchorBounds;
  Offset _surfacePosition = Offset.zero;
  final List<ScrollPosition> _anchorScrollPositions = <ScrollPosition>[];

  GlobalKey get _anchorKey => widget.externalAnchor ?? _triggerKey;

  @override
  void initState() {
    super.initState();
    installTooltipSemanticsMoveGuard();
    _tooltipSession.clients++;
    BeuiInputModality.attach();
    WidgetsBinding.instance.addObserver(this);
    GestureBinding.instance.pointerRouter.addGlobalRoute(_onGlobalPointer);
    HardwareKeyboard.instance.addHandler(_onKeyboardModality);
    SemanticsBinding.instance.addSemanticsActionListener(_onSemanticAction);
  }

  @override
  void dispose() {
    _timer?.cancel();
    GestureBinding.instance.pointerRouter.removeGlobalRoute(_onGlobalPointer);
    HardwareKeyboard.instance.removeHandler(_onKeyboardModality);
    SemanticsBinding.instance.removeSemanticsActionListener(_onSemanticAction);
    BeuiInputModality.detach();
    _triggerFocus.dispose();
    _tooltipSession.detach(_owner);
    for (final position in _anchorScrollPositions) {
      position.removeListener(_onAnchorScroll);
    }
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  void _onSemanticAction(SemanticsActionEvent event) {
    if (event.type != SemanticsAction.tap ||
        widget.disabled ||
        event.viewId != View.of(context).viewId) {
      return;
    }
    final owner = _triggerKey.currentContext?.findRenderObject()?.owner;
    SemanticsNode? findNode(SemanticsNode node) {
      if (node.id == event.nodeId) return node;
      SemanticsNode? match;
      node.visitChildren((child) {
        match = findNode(child);
        return match == null;
      });
      return match;
    }

    final root = owner?.semanticsOwner?.rootSemanticsNode;
    final node = root == null ? null : findNode(root);
    if (!(node?.getSemanticsData().tags?.contains(_activationTag) ?? false)) {
      return;
    }
    _pointerFocus = true;
    _focused = false;
    if (_open || _pointerKind == PointerDeviceKind.mouse) {
      _suppressed = true;
      _finishHide();
    } else {
      _show(immediate: true);
    }
  }

  bool _onKeyboardModality(KeyEvent event) {
    _pointerKind = null;
    _pointerFocus = false;
    return false;
  }

  @override
  void didUpdateWidget(covariant BeuiTooltip oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!oldWidget.disabled && widget.disabled) {
      _timer?.cancel();
      _timer = null;
      if (widget.open == null) _internalOpen = false;
      _tooltipSession.release(_owner, warm: false);
    }
    if (oldWidget.side != widget.side ||
        oldWidget.avoidCollisions != widget.avoidCollisions ||
        oldWidget.externalAnchor != widget.externalAnchor ||
        oldWidget.anchorLink != widget.anchorLink) {
      _resolvedSide = null;
      if (widget.avoidCollisions && _open) _measureCollision();
    }
    if (_open) _measureCollision();
    _refreshInert();
  }

  /// Re-checks the anchor's inert state after a rebuild. Post-frame, so the
  /// ancestors have settled. Un-inerting lets a controlled label show again.
  void _refreshInert() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (_anchorInert()) {
        _hideForInert();
      } else if (_anchorIsInert) {
        setState(() => _anchorIsInert = false);
      }
    });
  }

  /// Closes the label because its anchor went inert: at once, with no fade, and
  /// the pending hover or close timers dropped.
  void _hideForInert() {
    _timer?.cancel();
    _timer = null;
    _grace = null;
    _tooltipSession.release(_owner, warm: false);
    if (_anchorIsInert) return;
    final wasOpen = _open;
    setState(() {
      _anchorIsInert = true;
      _instant = true;
      if (widget.open == null) _internalOpen = false;
    });
    if (wasOpen) widget.onOpenChange?.call(false);
  }

  @override
  void didChangeMetrics() {
    if (_open) _measureCollision();
  }

  /// Whether the trigger sits inside something inert: a subtree that takes no
  /// pointer input (`IgnorePointer`, `AbsorbPointer`) or no focus
  /// (`ExcludeFocus`). The Flutter analogue of the `[inert]` attribute. An
  /// inert anchor keeps its label hidden and closes one already showing.
  bool _anchorInert() {
    final element = _anchorKey.currentContext;
    if (element == null) return false;
    // An external anchor is often a bare marker that ignores the pointer on
    // purpose, as in the charts. That does not make it inert.
    final marker = widget.externalAnchor != null;
    var inert = false;
    element.visitAncestorElements((ancestor) {
      final widget = ancestor.widget;
      if (!marker &&
              (widget is IgnorePointer && widget.ignoring ||
                  widget is AbsorbPointer && widget.absorbing) ||
          (widget is ExcludeFocus && widget.excluding)) {
        inert = true;
        return false;
      }
      return true;
    });
    return inert;
  }

  void _show({bool immediate = false, bool instant = false}) {
    if (widget.disabled || _anchorInert()) return;
    _timer?.cancel();
    _timer = null;
    if (_open) return;
    // Warm: another label holds the session (the pointer is crossing to this
    // one), or one closed a moment ago. Either way skip the delay and the fade.
    final warm =
        _tooltipSession.hasOtherActive(_owner) ||
        _tooltipSession.isWarm(
          _provider?.skipDelay ?? const Duration(milliseconds: 300),
        );
    final now = instant || warm;
    final delay = immediate || warm
        ? Duration.zero
        : widget.delay ?? _provider?.delay ?? const Duration(milliseconds: 120);
    _tooltipSession.pending[_owner] = _hideFromProvider;
    _timer = Timer(delay, () {
      _timer = null;
      if (mounted && !widget.disabled && !_anchorInert()) {
        _tooltipSession.claim(_owner, _hideFromProvider);
        _commit(true, instant: now);
        if (_open) _tooltipSession.markVisible(_owner);
        _measureCollision();
      }
    });
  }

  /// Called when another label claims the session, or as the pending cancel.
  /// A label replaced by its neighbour leaves at once, so two never show together.
  void _hideFromProvider() {
    _timer?.cancel();
    _timer = null;
    if (_open && mounted) {
      _tooltipSession.release(_owner);
      _commit(false, instant: true);
    }
  }

  void _commit(bool next, {bool instant = false}) {
    if (_open == next) return;
    if (widget.open == null || _instant != instant) {
      setState(() {
        if (widget.open == null) _internalOpen = next;
        _instant = instant;
      });
    }
    widget.onOpenChange?.call(next);
  }

  void _hide({bool instant = false}) {
    _timer?.cancel();
    _timer = null;
    _grace = null;
    final closeDelay =
        widget.closeDelay ?? _provider?.closeDelay ?? Duration.zero;
    if (!instant && closeDelay > Duration.zero && _open) {
      _timer = Timer(closeDelay, _finishHide);
      return;
    }
    _finishHide(instant: instant);
  }

  void _finishHide({bool warm = true, bool instant = false}) {
    _timer?.cancel();
    _timer = null;
    if (_open) {
      _commit(false, instant: instant);
    }
    _tooltipSession.release(_owner, warm: warm);
  }

  Rect? _bounds(GlobalKey key) {
    final box = key.currentContext?.findRenderObject() as RenderBox?;
    return box == null || !box.attached || !box.hasSize
        ? null
        : MatrixUtils.transformRect(
            box.getTransformTo(null),
            Offset.zero & box.size,
          );
  }

  void _startGrace(Offset exit, GlobalKey from, GlobalKey to) {
    _timer?.cancel();
    _timer = null;
    final source = _bounds(from);
    final target = _bounds(to);
    if (!_open || widget.followCursor || source == null || target == null) {
      _hide();
      return;
    }
    final boundary = Offset(
      exit.dx.clamp(source.left, source.right),
      exit.dy.clamp(source.top, source.bottom),
    );
    final corridor = _graceCorridor(boundary, target);
    if (!corridor.contains(exit) &&
        !target.contains(exit) &&
        !source.contains(exit)) {
      _hide();
      return;
    }
    _grace = (corridor: corridor, source: source, target: target);
  }

  void _onGlobalPointer(PointerEvent event) {
    if (!_open) return;
    final trigger = _bounds(_anchorKey);
    final surface = _bounds(_surfaceKey);
    if (event is PointerDownEvent &&
        !(trigger?.contains(event.position) ?? false) &&
        !(surface?.contains(event.position) ?? false)) {
      _finishHide();
    }
    final grace = _grace;
    if (grace != null &&
        (event is PointerHoverEvent || event is PointerMoveEvent)) {
      if (grace.source.contains(event.position) ||
          grace.target.contains(event.position)) {
        return;
      }
      if (!grace.corridor.contains(event.position)) _hide();
    }
  }

  void _onPointerHover(PointerEvent event) {
    if (!widget.followCursor || _focused) return;
    _pointerGlobal = event.position;
    _measureCollision();
    if (_open) setState(() {});
  }

  void _measureCollision() {
    if (_positionPending) return;
    if (SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.postFrameCallbacks) {
      _updatePosition();
      return;
    }
    _positionPending = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _positionPending = false;
      _updatePosition();
    });
  }

  void _updatePosition() {
    if (!mounted) return;
    if (!_requested) {
      _referenceHidden = false;
      return;
    }
    // An inert anchor takes its label with it, at once.
    if (_anchorInert()) {
      _hideForInert();
      return;
    }
    final anchorContext = _anchorKey.currentContext;
    if (anchorContext != null) _syncAnchorScrollListeners(anchorContext);
    // Runs while the label is held back too, so a scroll back shows it again.
    _checkReferenceHidden();
    if (!_open) return;
    final trigger = _anchorKey.currentContext?.findRenderObject() as RenderBox?;
    final surface =
        _surfaceKey.currentContext?.findRenderObject() as RenderBox?;
    if (trigger == null ||
        surface == null ||
        !trigger.hasSize ||
        !surface.hasSize) {
      return;
    }
    final overlay = Overlay.of(context, rootOverlay: true);
    final overlayBox = overlay.context.findRenderObject() as RenderBox?;
    if (overlayBox == null || !overlayBox.attached || !overlayBox.hasSize) {
      return;
    }
    final triggerRect = MatrixUtils.transformRect(
      trigger.getTransformTo(overlayBox),
      Offset.zero & trigger.size,
    );
    final anchorRect =
        widget.followCursor && !_focused && _pointerGlobal != null
        ? Rect.fromCenter(
            center: overlayBox.globalToLocal(_pointerGlobal!),
            width: 1,
            height: 1,
          )
        : triggerRect;
    final size = surface.size;
    final preferred = widget.side;
    var side = preferred;
    final room = <BeuiTooltipSide, double>{
      BeuiTooltipSide.top: anchorRect.top,
      BeuiTooltipSide.bottom: overlayBox.size.height - anchorRect.bottom,
      BeuiTooltipSide.left: anchorRect.left,
      BeuiTooltipSide.right: overlayBox.size.width - anchorRect.right,
    };
    final needed =
        (BeuiTooltipSide.top == preferred ||
            preferred == BeuiTooltipSide.bottom)
        ? size.height + widget.sideOffset
        : size.width + widget.sideOffset;
    if (widget.avoidCollisions && room[preferred]! < needed) {
      final opposite = switch (preferred) {
        BeuiTooltipSide.top => BeuiTooltipSide.bottom,
        BeuiTooltipSide.bottom => BeuiTooltipSide.top,
        BeuiTooltipSide.left => BeuiTooltipSide.right,
        BeuiTooltipSide.right => BeuiTooltipSide.left,
      };
      final oppositeNeeded =
          (opposite == BeuiTooltipSide.top ||
              opposite == BeuiTooltipSide.bottom)
          ? size.height + widget.sideOffset
          : size.width + widget.sideOffset;
      if (room[opposite]! > room[preferred]! &&
          room[opposite]! >= oppositeNeeded) {
        side = opposite;
      }
    }
    final anchorPoint = _anchorOrigin(anchorRect, side);
    final positioned = _surfaceOrigin(anchorPoint, size, side, widget.align);
    final shift = widget.avoidCollisions
        ? Offset(
            math.max(8 - positioned.dx, 0) -
                math.max(
                  positioned.dx + size.width - overlayBox.size.width + 8,
                  0,
                ),
            math.max(8 - positioned.dy, 0) -
                math.max(
                  positioned.dy + size.height - overlayBox.size.height + 8,
                  0,
                ),
          )
        : Offset.zero;
    final actualPosition = positioned + shift;
    // The arrow centres on the anchor, kept 16px in from the surface's corners
    // (floating-ui's arrow middleware with padding 10 and a 12px arrow).
    final vertical =
        side == BeuiTooltipSide.top || side == BeuiTooltipSide.bottom;
    final length = vertical ? size.width : size.height;
    final along = _clampAlong(
      vertical
          ? anchorRect.center.dx - actualPosition.dx
          : anchorRect.center.dy - actualPosition.dy,
      length,
    );
    if (!_positioned ||
        _resolvedSide != side ||
        _surfacePosition != actualPosition ||
        _arrowAlong != along) {
      setState(() {
        _positioned = true;
        _resolvedSide = side;
        _surfacePosition = actualPosition;
        _arrowAlong = along;
      });
    }
  }

  void _onAnchorScroll() => _measureCollision();

  /// Upstream `hide({ strategy: "referenceHidden" })`: a label whose anchor has
  /// scrolled out of a scroll view hides, and comes back once it is visible
  /// again. Only runs on the scroll and position updates that already happen,
  /// so it adds no per-frame work.
  void _checkReferenceHidden() {
    final anchor = _bounds(_anchorKey);
    // No anchor to measure (an external target is absent): nothing to decide.
    if (anchor == null) return;
    final hidden = _clippedOutByScrollView(anchor);
    if (hidden == _referenceHidden) return;
    setState(() => _referenceHidden = hidden);
  }

  /// Whether [anchor] lies wholly outside the viewport of any scroll view around
  /// it, nested or not.
  bool _clippedOutByScrollView(Rect anchor) {
    var node = _anchorKey.currentContext?.findRenderObject()?.parent;
    for (; node != null; node = node.parent) {
      if (node is! RenderAbstractViewport || node is! RenderBox) continue;
      final viewport = node as RenderBox;
      if (!viewport.hasSize) continue;
      final bounds = MatrixUtils.transformRect(
        viewport.getTransformTo(null),
        Offset.zero & viewport.size,
      );
      if (!bounds.overlaps(anchor)) return true;
    }
    return false;
  }

  void _watchAnchorFrames() {
    if (_anchorWatchPending) return;
    _anchorWatchPending = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _anchorWatchPending = false;
      if (!mounted || !_open) return;
      if (_anchorInert()) {
        _hideForInert();
        return;
      }
      final bounds = _bounds(_anchorKey);
      if (_lastAnchorBounds != bounds) {
        _lastAnchorBounds = bounds;
        if (bounds == null) {
          setState(() => _positioned = false);
        } else {
          _measureCollision();
        }
      }
      // Observe owner-requested frames; a stationary anchor requests no frame.
      _watchAnchorFrames();
    });
  }

  void _syncAnchorScrollListeners(BuildContext anchorContext) {
    final positions = <ScrollPosition>{};
    anchorContext.visitAncestorElements((element) {
      if (element.widget is Scrollable && element is StatefulElement) {
        positions.add((element.state as ScrollableState).position);
      }
      return true;
    });
    for (final position in _anchorScrollPositions.toList()) {
      if (!positions.contains(position)) {
        position.removeListener(_onAnchorScroll);
        _anchorScrollPositions.remove(position);
      }
    }
    for (final position in positions) {
      if (_anchorScrollPositions.contains(position)) continue;
      _anchorScrollPositions.add(position);
      position.addListener(_onAnchorScroll);
    }
  }

  @override
  Widget build(BuildContext context) {
    _provider = _TooltipProviderScope.maybeOf(context);
    final side = _resolvedSide ?? widget.side;
    return BeuiOverlay(
      open: _open,
      barrier: false,
      trapFocus: false,
      // Escape is a key press: the label goes at once, like upstream's `finish(true)`.
      onDismiss: () => _hide(instant: true),
      // An instant label skips both durations; the overlay still unmounts after its exit.
      enterDuration: _instant
          ? Duration.zero
          : const Duration(milliseconds: 180),
      exitDuration: _instant
          ? Duration.zero
          : const Duration(milliseconds: 120),
      overlayBuilder: (context, animation, link) =>
          _buildTooltip(context, animation, link, side),
      child: MouseRegion(
        onHover: _onPointerHover,
        onEnter: (event) {
          _pointerKind = event.kind;
          _grace = null;
          _pointerGlobal = event.position;
          if (!_suppressed) _show();
        },
        onExit: (event) {
          _pointerKind = null;
          _suppressed = false;
          if (!_focused) _startGrace(event.position, _triggerKey, _surfaceKey);
        },
        child: Focus(
          key: _triggerKey,
          focusNode: _triggerFocus,
          canRequestFocus: false,
          skipTraversal: true,
          onFocusChange: (focused) {
            if (focused) {
              // Focus a widget moved here after a press somewhere else is not
              // keyboard focus either (upstream `focusFromKeyboard`).
              _focused = !_pointerFocus && BeuiInputModality.keyboard.value;
              // Keyboard focus is the only way a keyboard user reads the label, so it shows at once.
              if (_focused) _show(immediate: true, instant: true);
              return;
            }
            // Focus leaving closes the label at once. Keyboard focus also leaves
            // without a fade; a pointer press that took focus fades out as usual.
            final fromKeyboard = _focused;
            _focused = false;
            _pointerFocus = false;
            _grace = null;
            _finishHide(instant: fromKeyboard);
          },
          child: Listener(
            onPointerDown: (event) {
              _pointerKind = event.kind;
              _pointerFocus = true;
              if (event.kind == PointerDeviceKind.mouse) {
                _suppressed = true;
                _finishHide();
              } else {
                _touchStart = event.position;
                _touchWasOpen = _open;
              }
            },
            onPointerCancel: (_) => _touchStart = null,
            onPointerUp: (event) {
              final start = _touchStart;
              _touchStart = null;
              if (start != null && (event.position - start).distance <= 18) {
                _touchWasOpen ? _finishHide() : _show(immediate: true);
              }
            },
            child: GestureDetector(
              supportedDevices: const {
                PointerDeviceKind.touch,
                PointerDeviceKind.stylus,
                PointerDeviceKind.invertedStylus,
              },
              // A reader already has the text from the node below. Here the long
              // press would be a target of its own, with nothing to say.
              excludeFromSemantics: true,
              onLongPressStart: (_) => _show(immediate: true),
              onLongPressEnd: (_) {
                _touchStart = null;
                _hide();
              },
              child: Semantics(
                tagForChildren: _activationTag,
                child: _MergeTooltipSemantics(
                  child: Semantics(
                    label: widget.asLabel ? _semanticText : null,
                    tooltip: widget.asLabel ? null : _semanticText,
                    child: widget.child,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  String? get _semanticText =>
      widget.semanticLabel ??
      (widget.content is Text ? (widget.content as Text).data : null);

  Widget _buildTooltip(
    BuildContext context,
    Animation<double> animation,
    LayerLink _,
    BeuiTooltipSide side,
  ) {
    _watchAnchorFrames();
    _measureCollision();
    if (widget.externalAnchor != null && _bounds(_anchorKey) == null) {
      return const SizedBox.shrink();
    }
    final colors = BeuiColors.resolve(context);
    final reduce = MediaQuery.disableAnimationsOf(context);
    final spec = _spec(side);
    // calc(100vw - 16px), capped at 20rem: the same as the source's surface.
    // A MediaQueryData built by hand, as apps do to turn animations off, has no
    // size. Fall back to the fixed limit instead of a negative one.
    final screen = MediaQuery.sizeOf(context).width;
    final maxWidth = screen > 16 ? math.min(320.0, screen - 16) : 320.0;

    return Positioned(
      left: _surfacePosition.dx,
      top: _surfacePosition.dy,
      child: KeyedSubtree(
        key: _surfaceKey,
        child: IgnorePointer(
          ignoring: widget.followCursor || !_open || !_positioned,
          child: MouseRegion(
            onEnter: (_) {
              _grace = null;
              _timer?.cancel();
              _timer = null;
            },
            onExit: (event) {
              if (!_focused) {
                _startGrace(event.position, _surfaceKey, _triggerKey);
              }
            },
            child: AnimatedBuilder(
              animation: animation,
              child: Semantics(
                container: true,
                identifier: _semanticsIdentifier,
                child: _surface(colors, side, maxWidth),
              ),
              builder: (context, surface) {
                final t = animation.value.clamp(0.0, 1.0);
                final exiting =
                    animation.status == AnimationStatus.reverse ||
                    animation.status == AnimationStatus.dismissed;
                final progress = exiting
                    ? 1 - beuiEaseOut.transform(1 - t)
                    : beuiEaseOut.transform(t);
                return Transform.scale(
                  // Upstream scales from 0.97 (EASE_OUT) and holds still under reduced motion.
                  scale: reduce ? 1 : 0.97 + 0.03 * progress,
                  alignment: spec.origin,
                  child: Opacity(
                    opacity: _positioned ? progress : 0,
                    child: surface,
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _surface(BeuiColors colors, BeuiTooltipSide side, double maxWidth) {
    // rounded-[13px]: half a one-line tooltip's height, so one line is a pill
    // and taller content gets rounded corners instead of round ends.
    const radius = 13.0;
    final bubble = ConstrainedBox(
      // max-w-[min(20rem,calc(100vw-16px))] whitespace-normal: long text wraps.
      constraints: BoxConstraints(maxWidth: maxWidth),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: colors.background, // bg-background (opaque)
          border: Border.all(color: colors.border), // border-border
          borderRadius: BorderRadius.circular(radius),
          // shadow-[0_8px_24px_-8px_rgb(0_0_0/0.16)]: the one panel shadow.
          boxShadow: beuiPanelShadow,
        ),
        child: Padding(
          // CSS px-3 py-1 plus the 1px border, which Flutter's border does not inset.
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 5),
          child: DefaultTextStyle.merge(
            style: TextStyle(
              fontSize: 12,
              height: 16 / 12,
              fontWeight: FontWeight.w500,
              color: colors.foreground, // text-foreground
            ),
            child: widget.content,
          ),
        ),
      ),
    );
    if (!widget.arrow) return bubble;
    // The arrow is drawn over the surface's own border box, so it can reach
    // past the edge without taking layout space. Pointer events pass through.
    return Stack(
      clipBehavior: Clip.none,
      children: [
        bubble,
        Positioned.fill(
          child: IgnorePointer(
            child: CustomPaint(
              painter: _TooltipArrowPainter(
                side: side,
                along: _arrowAlong,
                radius: radius,
                fill: colors.background,
                stroke: Color.alphaBlend(colors.border, colors.background),
              ),
            ),
          ),
        ),
      ],
    );
  }

  /// Keeps the arrow's centre 16px in from the surface's corners, as
  /// floating-ui's arrow middleware does with padding 10 and a 12px arrow.
  double _clampAlong(double center, double length) {
    const inset = 10 + _arrowSize / 2;
    if (length <= inset * 2) return length / 2;
    return center.clamp(inset, length - inset).toDouble();
  }

  _TooltipSpec _spec(BeuiTooltipSide side) {
    return switch (side) {
      BeuiTooltipSide.top => _TooltipSpec(origin: Alignment.bottomCenter),
      BeuiTooltipSide.bottom => _TooltipSpec(origin: Alignment.topCenter),
      BeuiTooltipSide.left => _TooltipSpec(origin: Alignment.centerRight),
      BeuiTooltipSide.right => _TooltipSpec(origin: Alignment.centerLeft),
    };
  }

  Offset _anchorOrigin(Rect trigger, BeuiTooltipSide side) {
    final horizontal = switch (widget.align) {
      BeuiTooltipAlign.start => trigger.left,
      BeuiTooltipAlign.center => trigger.center.dx,
      BeuiTooltipAlign.end => trigger.right,
    };
    final vertical = switch (widget.align) {
      BeuiTooltipAlign.start => trigger.top,
      BeuiTooltipAlign.center => trigger.center.dy,
      BeuiTooltipAlign.end => trigger.bottom,
    };
    return switch (side) {
      BeuiTooltipSide.top => Offset(horizontal, trigger.top),
      BeuiTooltipSide.bottom => Offset(horizontal, trigger.bottom),
      BeuiTooltipSide.left => Offset(trigger.left, vertical),
      BeuiTooltipSide.right => Offset(trigger.right, vertical),
    };
  }

  Offset _surfaceOrigin(
    Offset anchor,
    Size size,
    BeuiTooltipSide side,
    BeuiTooltipAlign align,
  ) {
    final cross = switch (align) {
      BeuiTooltipAlign.start => 0.0,
      BeuiTooltipAlign.center => 0.5,
      BeuiTooltipAlign.end => 1.0,
    };
    return switch (side) {
      BeuiTooltipSide.top => Offset(
        anchor.dx - size.width * cross,
        anchor.dy - size.height - widget.sideOffset,
      ),
      BeuiTooltipSide.bottom => Offset(
        anchor.dx - size.width * cross,
        anchor.dy + widget.sideOffset,
      ),
      BeuiTooltipSide.left => Offset(
        anchor.dx - size.width - widget.sideOffset,
        anchor.dy - size.height * cross,
      ),
      BeuiTooltipSide.right => Offset(
        anchor.dx + widget.sideOffset,
        anchor.dy - size.height * cross,
      ),
    };
  }
}

Path _graceCorridor(Offset exit, Rect target) {
  final start = Rect.fromCircle(center: exit, radius: 5);
  final points = [
    start.topLeft,
    start.topRight,
    start.bottomRight,
    start.bottomLeft,
    target.topLeft,
    target.topRight,
    target.bottomRight,
    target.bottomLeft,
  ]..sort((a, b) => a.dx == b.dx ? a.dy.compareTo(b.dy) : a.dx.compareTo(b.dx));
  double cross(Offset origin, Offset a, Offset b) =>
      (a.dx - origin.dx) * (b.dy - origin.dy) -
      (a.dy - origin.dy) * (b.dx - origin.dx);
  List<Offset> half(Iterable<Offset> points) {
    final hull = <Offset>[];
    for (final point in points) {
      while (hull.length >= 2 &&
          cross(hull[hull.length - 2], hull.last, point) <= 0) {
        hull.removeLast();
      }
      hull.add(point);
    }
    return hull..removeLast();
  }

  return Path()..addPolygon([...half(points), ...half(points.reversed)], true);
}

class _TooltipSpec {
  const _TooltipSpec({required this.origin});
  final Alignment origin;
}

/// The arrow's box, which the placement centres along the edge.
const double _arrowSize = 12;

/// How far the tip reaches past the border's inner edge.
const double _arrowReach = 6;

/// How far a rounded edge has curved in from its straight line at [position]
/// along an edge of [length], with corners of [radius]. Zero on the straight
/// stretch between the corners.
double _curveDepth(double position, double length, double radius) {
  final offset = position < radius
      ? radius - position
      : position > length - radius
      ? position - (length - radius)
      : 0.0;
  if (offset <= 0) return 0;
  return radius - math.sqrt(math.max(radius * radius - offset * offset, 0));
}

/// The arrow's fill and stroke in the surface's border-box coordinates. Each
/// 45° side runs from the tip until it meets the middle of the border, on a
/// straight stretch or partway round a pill's curved end. The stroke covers
/// only those two sides; the fill closes a little inside the surface, hiding
/// the stretch of border the arrow sits on.
({Path fill, Path stroke}) _arrowShape({
  required BeuiTooltipSide side,
  required double center,
  required double width,
  required double height,
  required double radius,
  required double border,
}) {
  final vertical =
      side == BeuiTooltipSide.top || side == BeuiTooltipSide.bottom;
  final length = vertical ? width : height;
  // Work on one edge: `depth` runs inward from the outer line, `along` runs down it.
  final tip = (depth: border - _arrowReach, along: center);
  // The border's centre line, where the stroke meets it.
  final line = border / 2;
  // Both sides follow one rule, so an arrow a pixel off-centre stays symmetric.
  final curved =
      _curveDepth(center - _arrowSize / 2, length, radius) > 0 ||
      _curveDepth(center + _arrowSize / 2, length, radius) > 0;
  ({double depth, double along}) meet(int direction) {
    // On a straight stretch the 45° side meets the border directly.
    if (!curved) {
      for (var t = 0.0; t <= _arrowSize; t += 0.05) {
        final along = center + direction * t;
        final depth = tip.depth + t;
        if (depth >= line) return (depth: depth, along: along);
      }
    }
    // On a pill's round end, run the side tangent to the curve so the border
    // flows into it without a corner.
    final curve = radius - line;
    final centre = (
      depth: radius,
      along: direction < 0 ? radius : length - radius,
    );
    final dx = tip.depth - centre.depth;
    final dy = tip.along - centre.along;
    final distance = math.sqrt(dx * dx + dy * dy);
    if (distance <= curve) {
      return (depth: line, along: center + direction * _arrowReach);
    }
    final base = math.atan2(dy, dx);
    final spread = math.acos(curve / distance);
    ({double depth, double along}) onCircle(double angle) => (
      depth: centre.depth + curve * math.cos(angle),
      along: centre.along + curve * math.sin(angle),
    );
    final a = onCircle(base + spread);
    final b = onCircle(base - spread);
    // The tangent on this side of the tip.
    if (direction < 0) return a.along < b.along ? a : b;
    return a.along > b.along ? a : b;
  }

  final start = meet(-1);
  final end = meet(1);
  final inside = math.max(start.depth, end.depth) + border + 1;
  Offset point(double depth, double along) {
    return switch (side) {
      BeuiTooltipSide.right => Offset(depth, along),
      BeuiTooltipSide.left => Offset(width - depth, along),
      BeuiTooltipSide.bottom => Offset(along, depth),
      BeuiTooltipSide.top => Offset(along, height - depth),
    };
  }

  final tipAt = point(tip.depth, tip.along);
  final startAt = point(start.depth, start.along);
  final endAt = point(end.depth, end.along);
  final fill = Path()
    ..moveTo(tipAt.dx, tipAt.dy)
    ..lineTo(startAt.dx, startAt.dy)
    ..lineTo(point(inside, start.along).dx, point(inside, start.along).dy)
    ..lineTo(point(inside, end.along).dx, point(inside, end.along).dy)
    ..lineTo(endAt.dx, endAt.dy)
    ..close();
  final stroke = Path()
    ..moveTo(startAt.dx, startAt.dy)
    ..lineTo(tipAt.dx, tipAt.dy)
    ..lineTo(endAt.dx, endAt.dy);
  return (fill: fill, stroke: stroke);
}

/// Paints the arrow over the surface, redrawn to fit its edge (see [_arrowShape]).
class _TooltipArrowPainter extends CustomPainter {
  const _TooltipArrowPainter({
    required this.side,
    required this.along,
    required this.radius,
    required this.fill,
    required this.stroke,
  });

  final BeuiTooltipSide side;

  /// Centre of the arrow along the edge, or null before the first placement.
  final double? along;
  final double radius;
  final Color fill;
  final Color stroke;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final vertical =
        side == BeuiTooltipSide.top || side == BeuiTooltipSide.bottom;
    final length = vertical ? size.width : size.height;
    final shape = _arrowShape(
      side: side,
      center: along ?? length / 2,
      width: size.width,
      height: size.height,
      radius: math.min(radius, math.min(size.width, size.height) / 2),
      border: 1,
    );
    canvas.drawPath(
      shape.fill,
      Paint()
        ..color = fill
        ..style = PaintingStyle.fill,
    );
    canvas.drawPath(
      shape.stroke,
      Paint()
        ..color = stroke
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1,
    );
  }

  @override
  bool shouldRepaint(covariant _TooltipArrowPainter oldDelegate) =>
      side != oldDelegate.side ||
      along != oldDelegate.along ||
      radius != oldDelegate.radius ||
      fill != oldDelegate.fill ||
      stroke != oldDelegate.stroke;
}

/// Merges the trigger and its tooltip into one node, and drops a tooltip that
/// only repeats the trigger's own name. A screen reader says both, so an icon
/// button would be read as "Copy, Copy".
class _MergeTooltipSemantics extends MergeSemantics {
  const _MergeTooltipSemantics({super.child});

  @override
  RenderMergeSemantics createRenderObject(BuildContext context) =>
      _RenderMergeTooltipSemantics();
}

class _RenderMergeTooltipSemantics extends RenderMergeSemantics {
  static bool _says(SemanticsNode node, String text) {
    if (node.label == text) return true;
    var found = false;
    node.visitChildren((child) {
      found = _says(child, text);
      return !found;
    });
    return found;
  }

  @override
  void assembleSemanticsNode(
    SemanticsNode node,
    SemanticsConfiguration config,
    Iterable<SemanticsNode> children,
  ) {
    final tooltip = config.tooltip;
    final repeats =
        tooltip.isNotEmpty &&
        (config.label == tooltip || children.any((n) => _says(n, tooltip)));
    super.assembleSemanticsNode(
      node,
      repeats ? (config.copy()..tooltip = '') : config,
      children,
    );
  }
}
