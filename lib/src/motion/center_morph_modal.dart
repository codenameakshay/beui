import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';

import '../locale/beui_locale.dart';
import '../overlay/beui_overlay.dart';
import '../theme/beui_colors.dart';
import '../tokens/icons.dart';
import '../tokens/motion.dart';
import '_screen_insets.dart';
import 'micro/_micro_button.dart';
import 'tooltip.dart';

/// English defaults for the modal's strings (source `centerMorphModalMessages`).
const BeuiMessages beuiCenterMorphModalMessages = {
  'close': 'Close modal',
  'dismiss': 'Dismiss modal',
};

/// Source unfold easing `cubic-bezier(0.2, 0, 0.2, 1)` — deliberately not a
/// spring: complex inset clip-paths can snap when a spring settles its last
/// distance, so the source keeps a fixed-radius cubic.
const _centerUnfoldEase = Cubic(0.2, 0, 0.2, 1);

/// The unfold runs 430ms (source `CENTER_UNFOLD_TRANSITION`). The fold back
/// runs 300ms on the same curve, since the user is done with it (source
/// `CENTER_FOLD_TRANSITION`).
const Duration _unfoldDuration = Duration(milliseconds: 430);
const Duration _foldDuration = Duration(milliseconds: 300);

/// Reduced motion fades opacity over 140ms (source `duration: 0.14`).
const Duration _reducedDuration = Duration(milliseconds: 140);

/// Folded clip: `inset(48% 48% 48% 48% round 16px)` — a 4% sliver at center.
const _foldedInset = 0.48;

/// Panel corner radius (source `rounded-2xl` / clip-path `round 16px`).
const _panelRadius = 16.0;

/// Max panel width (source `max-w-[26rem]`).
const _maxPanelWidth = 26 * 16.0; // 416

/// A modal whose full-size surface **unfolds outward from its exact center**
/// toward every edge, then folds back the same way with an inset close control
/// — the Flutter port of beUI's `center-morph-modal`, built on [BeuiOverlay].
///
/// Driven by controlled [open] + [onOpenChange]. The panel rides a 430ms
/// `cubic-bezier(0.2, 0, 0.2, 1)` inset clip-path morph (not a spring — see
/// [_centerUnfoldEase]), and folds back in 300ms on the same curve. The
/// frosted backdrop fades in over 280ms and out over 200ms on [beuiEaseOut].
/// Reduced motion drops the clip morph and fades opacity only (140ms panel,
/// 100ms backdrop).
///
/// Close on backdrop tap / Esc when [dismissible]; the inset close button
/// always calls [onOpenChange] with `false`. The backdrop is announced as
/// "Dismiss modal", and the close button as "Close modal", both overridable
/// through [labels].
class BeuiCenterMorphModal extends StatelessWidget {
  /// Creates a center-morph modal whose [child] is the panel content.
  const BeuiCenterMorphModal({
    required this.open,
    required this.onOpenChange,
    required this.child,
    this.label,
    this.dismissible = true,
    this.showCloseButton = true,
    this.closeButtonLabel,
    this.closeIcon,
    this.labels,
    super.key,
  });

  /// Whether the modal is open (controlled by the consumer).
  final bool open;

  /// Called when the modal requests open-state change (backdrop / Esc / close).
  final ValueChanged<bool> onOpenChange;

  /// The panel body content (padding is the caller's responsibility).
  final Widget child;

  /// Accessibility name for the dialog (`aria-label` in the source).
  final String? label;

  /// Close on Escape or backdrop press. Default `true`.
  final bool dismissible;

  /// Render the inset close control in the panel's top-right. Default `true`.
  final bool showCloseButton;

  /// Accessible name and tooltip for the close control. Defaults to the
  /// translated `close` string, "Close modal".
  final String? closeButtonLabel;

  /// Glyph for the close control. Defaults to [LucideIcons.x].
  final IconData? closeIcon;

  /// Overrides for the modal's built-in strings, keyed like the English
  /// defaults (`close`, `dismiss`). Missing keys fall back to the nearest locale
  /// provider, then to English.
  final BeuiMessages? labels;

  @override
  Widget build(BuildContext context) {
    final reduce = MediaQuery.disableAnimationsOf(context);
    final colors = BeuiColors.resolve(context);
    final t = BeuiTranslator.of(
      context,
      'centerMorphModal',
      beuiCenterMorphModalMessages,
      labels,
    );

    return BeuiOverlay(
      open: open,
      barrier: true,
      // source: bg-background/10 + backdrop-blur-sm
      barrierColor: colors.background.withValues(alpha: 0.10),
      barrierBlur: beuiBlurSigma(4), // blur-sm (4px) → σ2
      barrierDismissible: dismissible,
      barrierLabel: t('dismiss'),
      barrierEnterDuration: Duration(milliseconds: reduce ? 100 : 280),
      barrierExitDuration: Duration(milliseconds: reduce ? 100 : 200),
      barrierCurve: beuiEaseOut,
      // Always given, so Escape stops here when the modal may not close.
      onDismiss: () {
        if (dismissible) onOpenChange(false);
      },
      // The envelope keeps the overlay mounted for the whole morph: 430ms to
      // open, 300ms to fold. Reduced: a 140ms fade both ways.
      enterDuration: reduce ? _reducedDuration : _unfoldDuration,
      exitDuration: reduce ? _reducedDuration : _foldDuration,
      overlayBuilder: (context, animation, link) => _CenterMorphPanel(
        animation: animation,
        colors: colors,
        label: label,
        showCloseButton: showCloseButton,
        closeButtonLabel: closeButtonLabel ?? t('close'),
        closeIcon: closeIcon ?? LucideIcons.x,
        onClose: () => onOpenChange(false),
        onTapOutside: dismissible ? () => onOpenChange(false) : null,
        child: child,
      ),
      child: const SizedBox.shrink(),
    );
  }
}

class _CenterMorphPanel extends StatelessWidget {
  const _CenterMorphPanel({
    required this.animation,
    required this.colors,
    required this.label,
    required this.showCloseButton,
    required this.closeButtonLabel,
    required this.closeIcon,
    required this.onClose,
    required this.onTapOutside,
    required this.child,
  });

  final Animation<double> animation;
  final BeuiColors colors;
  final String? label;
  final bool showCloseButton;
  final String closeButtonLabel;
  final IconData closeIcon;
  final VoidCallback onClose;

  /// A press beside the panel. The scroll layer lies over the barrier there.
  final VoidCallback? onTapOutside;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final reduce = MediaQuery.disableAnimationsOf(context);
    final size = MediaQuery.sizeOf(context);
    final width = math.min(_maxPanelWidth, size.width - 32); // p-4 gutters

    return AnimatedBuilder(
      animation: animation,
      builder: (context, _) {
        final raw = animation.value.clamp(0.0, 1.0);
        final exiting =
            animation.status == AnimationStatus.reverse ||
            animation.status == AnimationStatus.dismissed;
        // Enter: the curve runs forward over the open. Exit: the fold runs
        // forward too, from wherever the panel is, so it is the mirror of the
        // open and not the open played backwards.
        final double progress;
        if (exiting) {
          final elapsed = 1 - raw; // 0 → 1 over the fold
          progress = reduce
              ? 1 - beuiEaseOut.transform(elapsed)
              : 1 - _centerUnfoldEase.transform(elapsed);
        } else {
          progress = reduce
              ? beuiEaseOut.transform(raw)
              : _centerUnfoldEase.transform(raw);
        }

        final interactive =
            animation.status == AnimationStatus.forward ||
            animation.status == AnimationStatus.completed;

        // The close button enters after 160ms and takes 200ms (source delay 0.16,
        // duration 0.2 of the 430ms envelope). It leaves in 100ms.
        final double closeOpacity;
        final double closeScale;
        if (reduce) {
          final e = beuiEaseOut.transform(exiting ? 1 - raw : raw);
          closeOpacity = exiting ? 1 - e : e;
          closeScale = 1.0;
        } else if (exiting) {
          final elapsedMs = (1 - raw) * _foldDuration.inMilliseconds;
          final e = beuiEaseOut.transform(math.min(1.0, elapsedMs / 100));
          closeOpacity = 1 - e;
          closeScale = 1 - 0.12 * e; // → 0.88
        } else {
          const start = 160 / 430;
          const end = (160 + 200) / 430;
          final local = ((raw - start) / (end - start)).clamp(0.0, 1.0);
          final e = beuiEaseOut.transform(local);
          closeOpacity = e;
          closeScale = 0.8 + 0.2 * e;
        }

        final panel = Material(
          key: const ValueKey('beui_center_morph_modal_panel'),
          type: MaterialType.transparency,
          child: Semantics(
            scopesRoute: true,
            namesRoute: true,
            label: label,
            explicitChildNodes: true,
            child: Container(
              // w-full: fill the panel's width, not the content's.
              width: double.infinity,
              clipBehavior: Clip.antiAlias, // overflow-hidden
              decoration: BoxDecoration(
                color: colors.background, // bg-background
                border: Border.all(color: colors.border), // border-border
                borderRadius: BorderRadius.circular(_panelRadius),
              ),
              child: DefaultTextStyle.merge(
                style: TextStyle(color: colors.foreground),
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    child,
                    if (showCloseButton)
                      Positioned(
                        top: 16, // top-4
                        right: 16, // right-4
                        child: Opacity(
                          opacity: closeOpacity.clamp(0.0, 1.0),
                          child: Transform.scale(
                            scale: closeScale,
                            child: _CloseButton(
                              label: closeButtonLabel,
                              icon: closeIcon,
                              colors: colors,
                              onPressed: onClose,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        );

        if (reduce) {
          return Align(
            alignment: Alignment.center,
            child: _frame(
              width: width,
              interactive: interactive,
              child: Opacity(opacity: progress.clamp(0.0, 1.0), child: panel),
            ),
          );
        }

        // The clip-path unfold, then a drop-shadow that follows the clipped
        // silhouette (CSS `drop-shadow-2xl`: 0 25px 25px, black at 15%).
        final clipper = _CenterInsetClipper(
          progress: progress,
          radius: _panelRadius,
        );
        final shadow = Positioned.fill(
          child: Transform.translate(
            offset: const Offset(0, 25),
            child: ImageFiltered(
              // A CSS drop-shadow blur is a standard deviation: sigma 25.
              imageFilter: ImageFilter.blur(sigmaX: 25, sigmaY: 25),
              child: ClipPath(
                clipper: clipper,
                child: const ColoredBox(color: Color(0x26000000)),
              ),
            ),
          ),
        );
        final surface = Stack(
          clipBehavior: Clip.none,
          children: [
            shadow,
            ClipPath(clipper: clipper, child: panel),
          ],
        );

        return Align(
          alignment: Alignment.center,
          child: _frame(width: width, interactive: interactive, child: surface),
        );
      },
    );
  }

  /// Sizes the panel to its width, keeps 16px gutters on each side and 32px of
  /// air above and below, and scrolls when a tall panel is taller than the
  /// screen (source `inset-4` with `py-8`, `overflow-y-auto`).
  Widget _frame({
    required double width,
    required bool interactive,
    required Widget child,
  }) {
    return BeuiScreenInsets(
      builder: (context, keyboard, _) => Padding(
        // inset-4, above the on-screen keyboard.
        padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + keyboard),
        child: LayoutBuilder(
          builder: (context, constraints) => GestureDetector(
            behavior: HitTestBehavior.opaque,
            excludeFromSemantics: true,
            onTap: onTapOutside,
            child: SingleChildScrollView(
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: constraints.maxHeight),
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 32), // py-8
                    child: IgnorePointer(
                      ignoring: !interactive,
                      // w-full: the panel fills its capped width, whatever its
                      // content.
                      child: SizedBox(
                        width: width,
                        // A press on the panel is not a press beside it.
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          excludeFromSemantics: true,
                          onTap: () {},
                          child: child,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Inset close control — 32×32 circle, muted glyph, soft hover fill, scales to
/// 0.95 on press (source `whileTap`), and a 2px ring when focused.
class _CloseButton extends StatefulWidget {
  const _CloseButton({
    required this.label,
    required this.icon,
    required this.colors,
    required this.onPressed,
  });

  final String label;
  final IconData icon;
  final BeuiColors colors;
  final VoidCallback onPressed;

  @override
  State<_CloseButton> createState() => _CloseButtonState();
}

class _CloseButtonState extends State<_CloseButton> {
  final FocusNode _focus = FocusNode(debugLabel: 'beui close button');
  bool _hover = false;

  @override
  void initState() {
    super.initState();
    _focus.addListener(_onFocus);
  }

  @override
  void dispose() {
    _focus.removeListener(_onFocus);
    _focus.dispose();
    super.dispose();
  }

  void _onFocus() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final colors = widget.colors;
    return BeuiTooltip(
      content: Text(widget.label),
      side: BeuiTooltipSide.left,
      child: MicroPressable(
        label: widget.label,
        onActivate: widget.onPressed,
        pressScale: 0.95,
        borderRadius: BorderRadius.circular(999),
        focusNode: _focus,
        onHoverChanged: (hover) => setState(() => _hover = hover),
        child: SizedBox(
          width: 32, // h-8 w-8
          height: 32,
          child: DecoratedBox(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: colors.foreground.withValues(alpha: _hover ? 0.08 : 0.05),
              border: _focus.hasFocus
                  ? Border.all(color: colors.ring, width: 2) // ring-2 ring-ring
                  : null,
            ),
            child: Center(
              child: Icon(
                widget.icon,
                size: 16,
                color: _hover ? colors.foreground : colors.mutedForeground,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Center-outward `inset(48%…) → inset(0%… round radius)` clip-path morph.
/// Radius stays constant so the whole duration reads as surface unfolding
/// rather than finishing early on corner rounding (source comment).
class _CenterInsetClipper extends CustomClipper<Path> {
  const _CenterInsetClipper({required this.progress, required this.radius});

  /// 0 = fully folded (4% center sliver), 1 = fully open.
  final double progress;
  final double radius;

  @override
  Path getClip(Size size) {
    final inset = _foldedInset * (1.0 - progress.clamp(0.0, 1.0));
    final rect = Rect.fromLTRB(
      size.width * inset,
      size.height * inset,
      size.width * (1 - inset),
      size.height * (1 - inset),
    );
    return Path()
      ..addRRect(RRect.fromRectAndRadius(rect, Radius.circular(radius)));
  }

  @override
  bool shouldReclip(_CenterInsetClipper old) =>
      old.progress != progress || old.radius != radius;
}
