import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';

import '../locale/beui_locale.dart';
import '../overlay/beui_overlay.dart';
import '../theme/beui_colors.dart';
import '../tokens/motion.dart';
import '../tokens/shadows.dart';

/// English defaults for the drawer's strings (source `drawerMessages`).
const BeuiMessages _drawerMessages = {'close': 'Close'};

/// Panel width (source `w-80`), capped at 85% of the screen.
const double _panelWidth = 320;

/// Slide-in and slide-out clocks (source `SLIDE_IN` 0.45s, `SLIDE_OUT` 0.3s),
/// both on [beuiEaseDrawer].
const Duration _slideIn = Duration(milliseconds: 450);
const Duration _slideOut = Duration(milliseconds: 300);

/// Reduced-motion fades (source 0.2s in, 0.15s out, both `EASE_OUT`).
const Duration _fadeIn = Duration(milliseconds: 200);
const Duration _fadeOut = Duration(milliseconds: 150);

/// The scrim fades in over 250ms and out over 200ms, both `EASE_OUT`.
const Duration _scrimIn = Duration(milliseconds: 250);
const Duration _scrimOut = Duration(milliseconds: 200);

/// A flick faster than this (px/s) toward the edge closes the drawer, however
/// short (source `FLING`).
const double _flingPxPerSecond = 500;

/// Or a drag past this share of the panel's width (source `DISMISS_SHARE`).
const double _dismissShare = 0.35;

/// How much of a drag toward the page is followed (source `dragElastic` 0.04).
/// Toward the edge the finger is followed fully.
const double _pageResistance = 0.04;

/// The spring a released, undismissed drag returns with. These are Framer's
/// defaults for a drag that snaps back to its constraint (`bounceStiffness` 500,
/// `bounceDamping` 10); the source does not set them.
const SpringDescription _snapBack = SpringDescription(
  mass: 1,
  stiffness: 500,
  damping: 10,
);

/// Which edge the drawer slides from.
enum BeuiDrawerSide {
  /// Slides in from the left.
  left,

  /// Slides in from the right (default).
  right,
}

/// An edge drawer — the Flutter port of beUI's `drawer`, built on [BeuiOverlay].
///
/// A modal panel (320px, capped at 85% of the screen) that slides in from the
/// [side] over a fading, blurred backdrop. It closes on backdrop tap (when
/// [dismissible]), on Esc, or on a finger swipe toward its edge, and focus is
/// trapped while open.
///
/// The slide follows the source's `EASE_DRAWER` curve: 450ms in and 300ms out,
/// so the panel leaves faster than it arrives. A close or reopen mid-slide
/// starts from where the panel is. A swipe follows the finger toward the edge
/// and meets resistance toward the page; it dismisses past 35% of the panel's
/// width or at 500px/s, and otherwise snaps back. A pointer that is not a finger
/// or pen (a mouse) never swipes, so dragging selects text as usual. Reduced
/// motion fades the panel (200ms in, 150ms out) and does not move it.
///
/// **Controlled** ([open] + [onOpenChange]), the source's API. A close request
/// that the owner does not honour leaves the drawer open, and a swipe that the
/// owner refuses springs back.
class BeuiDrawer extends StatelessWidget {
  /// Creates a drawer whose [child] is the panel content.
  const BeuiDrawer({
    required this.open,
    required this.onOpenChange,
    required this.child,
    this.side = BeuiDrawerSide.right,
    this.dismissible = true,
    this.label,
    this.labels,
    super.key,
  });

  /// Whether the drawer is open (controlled).
  final bool open;

  /// Called with `false` when the drawer asks to close: a backdrop tap, Esc or
  /// a swipe toward the edge. The owner decides whether it does close.
  final ValueChanged<bool> onOpenChange;

  /// The panel content.
  final Widget child;

  /// Which edge to slide from.
  final BeuiDrawerSide side;

  /// Whether a backdrop tap, Esc or a swipe may close the drawer.
  final bool dismissible;

  /// Accessibility label for the dialog.
  final String? label;

  /// Overrides for the drawer's built-in strings, keyed like the English
  /// defaults (`close`). Missing keys fall back to the nearest locale provider,
  /// then to English.
  final BeuiMessages? labels;

  @override
  Widget build(BuildContext context) {
    final t = BeuiTranslator.of(context, 'drawer', _drawerMessages, labels);
    final reduce = MediaQuery.disableAnimationsOf(context);
    return BeuiOverlay(
      open: open,
      barrier: true,
      barrierColor: const Color(0x66000000), // bg-black/40
      // backdrop-blur-sm, through the library's blur helper.
      barrierBlur: beuiBlurSigma(4),
      barrierDismissible: dismissible,
      barrierEnterDuration: reduce ? _fadeIn : _scrimIn,
      barrierExitDuration: _scrimOut,
      barrierCurve: beuiEaseOut,
      onDismiss: () => onOpenChange(false),
      // The envelope keeps the overlay mounted for the whole slide; the slide
      // itself runs on its own controller inside the panel.
      enterDuration: reduce ? _fadeIn : _slideIn,
      exitDuration: reduce ? _fadeOut : _slideOut,
      overlayBuilder: (context, animation, link) => _DrawerPanel(
        animation: animation,
        side: side,
        reduce: reduce,
        label: label,
        dismissible: dismissible,
        closeLabel: t('close'),
        onDismiss: () => onOpenChange(false),
        child: child,
      ),
      child: const SizedBox.shrink(),
    );
  }
}

/// The panel itself: slide, swipe and the fade under reduced motion.
class _DrawerPanel extends StatefulWidget {
  const _DrawerPanel({
    required this.animation,
    required this.side,
    required this.reduce,
    required this.label,
    required this.dismissible,
    required this.closeLabel,
    required this.onDismiss,
    required this.child,
  });

  final Animation<double> animation;
  final BeuiDrawerSide side;
  final bool reduce;
  final String? label;
  final bool dismissible;
  final String closeLabel;
  final VoidCallback onDismiss;
  final Widget child;

  @override
  State<_DrawerPanel> createState() => _DrawerPanelState();
}

class _DrawerPanelState extends State<_DrawerPanel>
    with TickerProviderStateMixin {
  /// 0 with the panel in place, 1 with it off the edge. Retargets from wherever
  /// it is, so a mid-slide close or reopen does not jump.
  late final AnimationController _slide;

  /// Drives the spring back of an undismissed swipe.
  late final AnimationController _snap;

  /// The finger's offset toward the edge, in px. Negative is toward the page.
  double _raw = 0;

  /// The offset the panel draws, toward the edge, in px.
  double _visible = 0;

  /// Release velocity of the swipe, toward the edge, px/s.
  double _releaseVelocity = 0;

  /// The panel itself takes focus on open (upstream focuses the dialog with
  /// tabIndex -1), so the overlay's autofocus cannot be lost to a focus that
  /// was already elsewhere.
  final FocusNode _panelFocus = FocusNode(debugLabel: 'beui_drawer_panel');

  /// What had focus when the drawer opened; focus returns there on close.
  FocusNode? _opener;

  /// Set when a swipe asked to close, until the owner answers.
  bool _dismissRequested = false;

  double _width = _panelWidth;

  bool get _isRight => widget.side == BeuiDrawerSide.right;

  /// +1 when the edge the panel leaves by is on the right, −1 otherwise.
  double get _toward => _isRight ? 1 : -1;

  @override
  void initState() {
    super.initState();
    // Starts hidden and slides in, unless it is already fully open (a drawer
    // mounted open) or motion is reduced.
    final status = widget.animation.status;
    _slide = AnimationController(
      vsync: this,
      value: widget.reduce || status == AnimationStatus.completed ? 0 : 1,
    );
    // Unbounded: it carries a pixel offset, and a bounded controller would
    // clamp the start of the spring to its 0..1 range.
    _snap = AnimationController.unbounded(vsync: this)..addListener(_onSnap);
    widget.animation.addStatusListener(_onStatus);
    _onStatus(status);
    _opener = FocusManager.instance.primaryFocus;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _panelFocus.requestFocus();
    });
  }

  @override
  void dispose() {
    widget.animation.removeStatusListener(_onStatus);
    final opener = _opener;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (opener != null && opener.context != null) opener.requestFocus();
    });
    _panelFocus.dispose();
    _snap.dispose();
    _slide.dispose();
    super.dispose();
  }

  void _onStatus(AnimationStatus status) {
    if (widget.reduce) return;
    switch (status) {
      case AnimationStatus.forward:
        _dismissRequested = false;
        // Reopened mid swipe-dismiss: the leftover swipe offset springs home
        // while the panel slides in.
        _springBack();
        _slide.animateTo(0, duration: _slideIn, curve: beuiEaseDrawer);
      case AnimationStatus.reverse:
        _dismissRequested = false;
        _slide.animateTo(1, duration: _slideOut, curve: beuiEaseDrawer);
      case AnimationStatus.completed:
      case AnimationStatus.dismissed:
        break;
    }
  }

  void _onSnap() {
    if (!mounted) return;
    setState(() => _visible = _snap.value);
  }

  /// The drawn offset of a raw finger offset: followed toward the edge,
  /// resisted toward the page.
  double _follow(double raw) => raw >= 0 ? raw : raw * _pageResistance;

  void _dragStart(DragStartDetails _) {
    _snap.stop();
    _dismissRequested = false;
    // Continue from wherever the panel is, so a grab mid-snap does not jump.
    _raw = _visible >= 0 ? _visible : _visible / _pageResistance;
  }

  void _dragUpdate(DragUpdateDetails details) {
    _raw += (details.primaryDelta ?? 0) * _toward;
    if (widget.reduce) return; // the swipe still closes, but never moves
    setState(() => _visible = _follow(_raw));
  }

  void _dragEnd(DragEndDetails details) {
    final velocity = (details.primaryVelocity ?? 0) * _toward;
    _releaseVelocity = velocity;
    final dismiss =
        velocity > _flingPxPerSecond || _raw > _width * _dismissShare;
    if (!dismiss) {
      _springBack();
      return;
    }
    // The slide takes over from the swipe's offset. If the owner refuses to
    // close, the panel springs back once the frame has settled.
    _dismissRequested = true;
    widget.onDismiss();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_dismissRequested) return;
      final status = widget.animation.status;
      if (status == AnimationStatus.forward ||
          status == AnimationStatus.completed) {
        _dismissRequested = false;
        _springBack();
      }
    });
    // Nothing else may draw a frame when the owner refuses, so ask for one.
    WidgetsBinding.instance.scheduleFrame();
  }

  void _springBack() {
    if (_visible == 0) return;
    _snap.value = _visible;
    _snap.animateWith(
      SpringSimulation(_snapBack, _visible, 0, _releaseVelocity),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = BeuiColors.resolve(context);
    _width = math.min(_panelWidth, MediaQuery.sizeOf(context).width * 0.85);
    // Above the on-screen keyboard, so a field inside stays visible.
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;

    final surface = Focus(
      focusNode: _panelFocus,
      child: Semantics(
        scopesRoute: true,
        namesRoute: true,
        label: widget.label,
        explicitChildNodes: true,
        child: GestureDetector(
          // Only a finger or pen swipes; a mouse drag selects text.
          supportedDevices: const {
            PointerDeviceKind.touch,
            PointerDeviceKind.stylus,
          },
          excludeFromSemantics: true,
          onHorizontalDragStart: widget.dismissible ? _dragStart : null,
          onHorizontalDragUpdate: widget.dismissible ? _dragUpdate : null,
          onHorizontalDragEnd: widget.dismissible ? _dragEnd : null,
          child: Material(
            key: const ValueKey('beui_drawer_panel'),
            type: MaterialType.transparency,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: colors.background,
                // Only the corners facing the page are rounded (rounded-l-2xl).
                borderRadius: BorderRadius.horizontal(
                  left: _isRight ? const Radius.circular(16) : Radius.zero,
                  right: _isRight ? Radius.zero : const Radius.circular(16),
                ),
                border: Border(
                  left: _isRight
                      ? BorderSide(color: colors.border)
                      : BorderSide.none,
                  right: _isRight
                      ? BorderSide.none
                      : BorderSide(color: colors.border),
                ),
                boxShadow: beuiPanelShadow,
              ),
              child: SizedBox.expand(child: widget.child),
            ),
          ),
        ),
      ),
    );

    final positioned = Positioned(
      top: 0,
      bottom: keyboard,
      left: _isRight ? null : 0,
      right: _isRight ? 0 : null,
      width: _width,
      child: widget.reduce
          ? AnimatedBuilder(
              animation: widget.animation,
              builder: (context, child) =>
                  Opacity(opacity: _fade(), child: child),
              child: surface,
            )
          : AnimatedBuilder(
              animation: _slide,
              builder: (context, child) {
                // Visible offset: the swipe's pull while the panel is in place,
                // blending to the full width as it slides off.
                final p = _slide.value;
                final edgeward = _visible * (1 - p) + _width * p;
                return Transform.translate(
                  offset: Offset(edgeward * _toward, 0),
                  child: child,
                );
              },
              child: surface,
            ),
    );
    return positioned;
  }

  /// The reduced-motion fade, eased by direction: 200ms `EASE_OUT` in, 150ms
  /// `EASE_OUT` out.
  double _fade() {
    final v = widget.animation.value.clamp(0.0, 1.0);
    final closing =
        widget.animation.status == AnimationStatus.reverse ||
        widget.animation.status == AnimationStatus.dismissed;
    return closing
        ? 1 - beuiEaseOut.transform(1 - v)
        : beuiEaseOut.transform(v);
  }
}
