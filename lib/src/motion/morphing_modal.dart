import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../locale/beui_locale.dart';
import '../overlay/beui_overlay.dart';
import '../theme/beui_colors.dart';
import '../tokens/motion.dart';
import '_screen_insets.dart';
import '_engine.dart' show SingleMotionBuilder;

/// English defaults for the modal's strings (source `morphingModalMessages`).
const BeuiMessages beuiMorphingModalMessages = {'close': 'Close modal'};

/// Where the modal sits in the viewport.
enum BeuiModalPlacement {
  /// Anchored to the bottom (mobile-like, default).
  bottom,

  /// Vertically centered.
  center,
}

/// A modal whose panel **morphs height** between inner views, with a per-view
/// blur cross-fade — the Flutter port of beUI's `morphing-modal`, built on
/// [BeuiOverlay].
///
/// Driven by [viewId]: a non-null id opens the modal showing [child]; changing
/// [viewId] (while open) cross-fades the view (blur + rise, 240ms in / 160ms
/// out `EASE_OUT`) and springs the panel's height to the new content on
/// `SPRING_PANEL`. `null` closes it. The panel enters with opacity + rise +
/// scale (rise/scale on `SPRING_PANEL`) over a frosted, saturated backdrop; the
/// backdrop fades in over 200ms and out over 150ms. The exit eases *forward* to
/// its own targets (opacity 0, y back out, scale 0.98) over 180ms `EASE_OUT`.
///
/// When a view changes while focus is inside the panel, focus moves to the
/// first control of the new view, so it is not lost with the old one. A tall
/// view is capped at the space above the keyboard and scrolls. Reduced motion
/// fades opacity only and snaps the height.
///
/// Escape and a backdrop tap call [onClose]. The owner sets [viewId] to `null`
/// to close, and the modal keeps open if it does not.
class BeuiMorphingModal extends StatelessWidget {
  /// Creates a morphing modal showing [child] for the current [viewId].
  const BeuiMorphingModal({
    required this.viewId,
    required this.onClose,
    required this.child,
    this.placement = BeuiModalPlacement.bottom,
    this.labels,
    this.label,
    super.key,
  });

  /// The current view's id; `null` closes the modal.
  final String? viewId;

  /// Called when the backdrop is tapped or Esc is pressed.
  final VoidCallback onClose;

  /// The current view's content.
  final Widget child;

  /// Bottom-anchored or centered.
  final BeuiModalPlacement placement;

  /// Accessible name for the dialog. Without it, a screen reader starts from the
  /// current view's own heading.
  final String? label;

  /// Overrides for the modal's built-in strings, keyed like the English
  /// defaults (`close`). Missing keys fall back to the nearest locale provider,
  /// then to English.
  final BeuiMessages? labels;

  @override
  Widget build(BuildContext context) {
    final colors = BeuiColors.resolve(context);
    final t = BeuiTranslator.of(
      context,
      'morphingModal',
      beuiMorphingModalMessages,
      labels,
    );

    return BeuiOverlay(
      open: viewId != null,
      barrier: true,
      barrierColor: colors.background.withValues(
        alpha: 0.05,
      ), // bg-background/5
      barrierBlur: beuiBlurSigma(10), // backdrop-blur(10px)
      barrierSaturation: 1.4, // saturate(140%), composed with the blur
      // The backdrop fades in over 200ms and out over 150ms, both EASE_OUT.
      barrierEnterDuration: const Duration(milliseconds: 200),
      barrierExitDuration: const Duration(milliseconds: 150),
      barrierCurve: beuiEaseOut,
      barrierLabel: t('close'),
      // Always given, so Escape closes this modal and never one beneath it.
      onDismiss: onClose,
      enterDuration: const Duration(milliseconds: 300),
      exitDuration: const Duration(milliseconds: 180),
      overlayBuilder: (context, animation, link) => _MorphingPanel(
        animation: animation,
        viewId: viewId,
        placement: placement,
        label: label,
        colors: colors,
        child: child,
      ),
      child: const SizedBox.shrink(),
    );
  }
}

class _MorphingPanel extends StatefulWidget {
  const _MorphingPanel({
    required this.animation,
    required this.viewId,
    required this.placement,
    required this.label,
    required this.colors,
    required this.child,
  });

  final Animation<double> animation;
  final String? viewId;
  final BeuiModalPlacement placement;
  final String? label;
  final BeuiColors colors;
  final Widget child;

  @override
  State<_MorphingPanel> createState() => _MorphingPanelState();
}

class _MorphingPanelState extends State<_MorphingPanel> {
  final GlobalKey _sizerKey = GlobalKey();
  double? _contentHeight;

  /// One focus scope per showing of a view, so focus can be handed to the new
  /// one. Counted, not keyed by view: going back to a view that is still fading
  /// out puts two of it on screen.
  final List<FocusScopeNode> _scopes = [
    FocusScopeNode(debugLabel: 'beui morphing view 0'),
  ];

  /// The view on screen. Closing keeps the last one for the exit, whatever the
  /// owner now passes.
  late Widget _shown = widget.child;

  @override
  void didUpdateWidget(_MorphingPanel old) {
    super.didUpdateWidget(old);
    if (widget.viewId != null) _shown = widget.child;
    if (widget.viewId == old.viewId) return;
    // The focused control leaves with the old view, so hand focus to the first
    // control of the new one once it is mounted.
    final hadFocus = _scopes.last.hasFocus;
    // Closing keeps the last view, and its scope, for the exit.
    if (widget.viewId == null) return;
    final scope = FocusScopeNode(
      debugLabel: 'beui morphing view ${_scopes.length}',
    );
    _scopes.add(scope);
    if (!hadFocus) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _scopes.last != scope) return;
      // The scope itself does not take focus into its children, so focus its
      // first focusable control, as the source's `focusablesIn(view)[0]` does.
      final first = scope.traversalDescendants.firstWhere(
        (node) => node.canRequestFocus && !node.skipTraversal,
        orElse: () => scope,
      );
      first.requestFocus();
    });
  }

  @override
  void dispose() {
    for (final scope in _scopes) {
      scope.dispose();
    }
    super.dispose();
  }

  /// The source's height morph measures the active view (the ResizeObserver
  /// pattern): track the natural height of the live content so the panel can
  /// spring to it.
  void _scheduleMeasure() {
    SchedulerBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final box = _sizerKey.currentContext?.findRenderObject() as RenderBox?;
      if (box == null || !box.hasSize) return;
      if (box.size.height != _contentHeight) {
        setState(() => _contentHeight = box.size.height);
      }
    });
  }

  @override
  Widget build(BuildContext context) => BeuiScreenInsets(
    builder: (context, keyboard, _) => _build(context, keyboard),
  );

  Widget _build(BuildContext context, double keyboard) {
    final colors = widget.colors;
    final reduce = MediaQuery.disableAnimationsOf(context);
    final size = MediaQuery.sizeOf(context);
    final isBottom = widget.placement == BeuiModalPlacement.bottom;
    final width = math.min(384.0, size.width - 32); // w-full max-w-sm
    final enterY = isBottom ? 40.0 : 20.0;
    final scaleOrigin = isBottom ? Alignment.bottomCenter : Alignment.center;
    // inset-4 on every side, plus the bottom placement's pb-4, and the keyboard
    // above it. The panel never grows past what is left.
    final bottomInset = (isBottom ? 32.0 : 16.0) + keyboard;
    final maxHeight = math.max(0.0, size.height - 16 - bottomInset);
    _scheduleMeasure();

    // The sizer holds only the incoming view in layout (exiting views are
    // lifted out of flow, the popLayout contract), so it reports the natural
    // height the panel should spring toward.
    final sizer = KeyedSubtree(
      key: _sizerKey,
      child: Padding(
        padding: const EdgeInsets.all(20), // p-5
        child: AnimatedSwitcher(
          // Views cross-fade 240ms in / 160ms out (180/140 under reduced
          // motion); the easing lives inside the transition builder.
          duration: Duration(milliseconds: reduce ? 180 : 240),
          reverseDuration: Duration(milliseconds: reduce ? 140 : 160),
          switchInCurve: Curves.linear,
          switchOutCurve: Curves.linear,
          // popLayout: the entering view (behind) sizes the panel so it
          // morphs to the new height; the exiting view is pinned ON TOP and
          // lifts away to reveal the new one — a true cross-fade.
          layoutBuilder: (currentChild, previousChildren) => Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.topCenter,
            children: [
              // Both in a Positioned under the same key, so a view that turns
              // from the current one into a leaving one keeps its state. Without
              // an edge it sizes the stack like any other child.
              if (currentChild != null)
                Positioned(key: currentChild.key, child: currentChild),
              for (final c in previousChildren)
                Positioned(key: c.key, left: 0, right: 0, top: 0, child: c),
            ],
          ),
          transitionBuilder: (child, a) => _viewTransition(child, a, reduce),
          child: KeyedSubtree(
            key: ValueKey(_scopes.length),
            child: FocusScope(node: _scopes.last, child: _shown),
          ),
        ),
      ),
    );

    // A view taller than the space above the keyboard scrolls inside the panel,
    // and the panel clips it (overflow-hidden).
    final scroll = SingleChildScrollView(child: sizer);

    // Height morph on SPRING_PANEL (the source springs the measured height;
    // AnimatedSize can't take a spring). The first frame renders unmeasured
    // within the cap, then the post-frame measurement takes over. The GlobalKey
    // keeps the switcher's state alive across the re-wrap.
    final measured = _contentHeight;
    final Widget body;
    if (measured == null) {
      body = ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxHeight),
        child: scroll,
      );
    } else {
      final target = math.min(measured, maxHeight);
      body = SingleMotionBuilder(
        value: target,
        motion: motionFor(context, beuiSpringPanel, isMovement: true),
        child: scroll,
        // NoMotion freezes rather than snaps — place at target directly.
        builder: (context, h, child) =>
            SizedBox(height: reduce ? target : h, child: child),
      );
    }

    // RepaintBoundary isolates the panel's per-frame repaints (morph, view
    // blur, enter transform) from the full-screen backdrop layer, so the
    // expensive BackdropFilter isn't re-rasterised while the panel animates.
    final surface = Semantics(
      scopesRoute: true,
      namesRoute: true,
      explicitChildNodes: true,
      label: widget.label,
      child: RepaintBoundary(
        child: Container(
          key: const ValueKey('beui_modal_panel'),
          decoration: BoxDecoration(
            color: colors.background, // source: bg-background
            border: Border.all(color: colors.border),
            borderRadius: BorderRadius.circular(16), // rounded-2xl
            boxShadow: const [
              // Tailwind shadow-2xl: 0 25px 50px -12px, black at 25%. A blur of 50px
              // is a standard deviation of 25, so blurRadius = (25 − 0.5) / 0.57735.
              BoxShadow(
                color: Color(0x40000000),
                offset: Offset(0, 25),
                blurRadius: 42.44,
                spreadRadius: -12,
              ),
            ],
          ),
          clipBehavior: Clip.antiAlias, // overflow-hidden
          // The theme's own text colour, not Material's tinted default.
          child: DefaultTextStyle.merge(
            style: TextStyle(color: colors.foreground),
            child: body,
          ),
        ),
      ),
    );

    return Align(
      alignment: isBottom ? Alignment.bottomCenter : Alignment.center,
      child: Padding(
        padding: EdgeInsets.fromLTRB(16, 16, 16, bottomInset),
        child: SizedBox(
          width: width,
          child: AnimatedBuilder(
            animation: widget.animation,
            child: surface,
            builder: (context, child) {
              final t = widget.animation.value.clamp(0.0, 1.0);
              if (reduce) {
                return Opacity(
                  opacity: Curves.easeOut.transform(t),
                  child: child,
                );
              }
              final exiting =
                  widget.animation.status == AnimationStatus.reverse ||
                  widget.animation.status == AnimationStatus.dismissed;
              if (exiting) {
                // Forward exit with its OWN targets (not a reversed enter):
                // 180ms EASE_OUT to opacity 0, y back to the enter offset,
                // scale 0.98.
                final p = beuiEaseOut.transform(1 - t); // exit progress 0 → 1
                return Opacity(
                  opacity: 1 - p,
                  child: Transform.translate(
                    offset: Offset(0, enterY * p),
                    child: Transform.scale(
                      scale: 1 - 0.02 * p,
                      alignment: scaleOrigin,
                      child: child,
                    ),
                  ),
                );
              }
              // Enter: y/scale ride SPRING_PANEL; opacity rides the overlay
              // clock.
              final opacity = Curves.easeOut.transform(t);
              return SingleMotionBuilder(
                value: 1.0,
                from: 0.0,
                motion: beuiSpringPanel,
                child: child,
                builder: (context, s, inner) => Opacity(
                  opacity: opacity,
                  child: Transform.translate(
                    offset: Offset(0, (1 - s) * enterY),
                    child: Transform.scale(
                      scale: 0.97 + 0.03 * s,
                      alignment: scaleOrigin,
                      child: inner,
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _viewTransition(
    Widget child,
    Animation<double> animation,
    bool reduce,
  ) {
    return AnimatedBuilder(
      animation: animation,
      child: child,
      builder: (context, inner) {
        final t = animation.value.clamp(0.0, 1.0);
        // Entering views rise from below (y: 8 → 0); exiting views rise up
        // and out (y: 0 → -8) — one continuous upward roll, the source's
        // popLayout cross-fade. Both directions ease EASE_OUT *forward*;
        // source blur(4px).
        final exiting =
            animation.status == AnimationStatus.reverse ||
            animation.status == AnimationStatus.dismissed;
        // The outgoing view is drawn over the incoming one but is inert: taps,
        // Tab and a screen reader all go to the new view.
        Widget body = IgnorePointer(
          ignoring: exiting,
          child: ExcludeFocus(
            excluding: exiting,
            child: ExcludeSemantics(excluding: exiting, child: inner!),
          ),
        );
        final double opacity;
        final double dy;
        final double blur;
        if (reduce) {
          opacity = exiting
              ? 1 - beuiEaseOut.transform(1 - t)
              : beuiEaseOut.transform(t);
          dy = 0;
          blur = 0;
        } else if (exiting) {
          final p = beuiEaseOut.transform(1 - t); // exit progress 0 → 1
          opacity = 1 - p;
          dy = -8.0 * p;
          blur = beuiBlurSigma(4) * p;
        } else {
          final e = beuiEaseOut.transform(t);
          opacity = e;
          dy = 8.0 * (1 - e);
          blur = beuiBlurSigma(4) * (1 - e);
        }
        // Always here, only switched off: taking the filter away would start the
        // view over.
        body = ImageFiltered(
          enabled: blur > 0.05,
          imageFilter: ImageFilter.blur(
            sigmaX: blur,
            sigmaY: blur,
            tileMode: TileMode.decal,
          ),
          child: body,
        );
        return Opacity(
          opacity: opacity.clamp(0.0, 1.0),
          child: Transform.translate(offset: Offset(0, dy), child: body),
        );
      },
    );
  }
}
