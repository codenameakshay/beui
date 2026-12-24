import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';

import '../locale/beui_locale.dart';
import '../overlay/beui_overlay.dart';
import '../theme/beui_colors.dart';
import '../tokens/motion.dart';
import '_screen_insets.dart';

/// English defaults for the sheet's strings (source `bottomSheetMessages`).
const BeuiMessages beuiBottomSheetMessages = {
  'label': 'Bottom sheet',
  'close': 'Close bottom sheet',
};

/// The source's `DRAWER` tween (0.5s, `EASE_DRAWER`) for the slide in and out,
/// the backdrop fade, and the reduced-motion fade's counterpart. Reduced motion
/// shortens the slide to 0.18s.
const Duration _slideDuration = Duration(milliseconds: 500);
const Duration _slideReduced = Duration(milliseconds: 180);

/// The spring a released, undismissed drag returns with, from rest. These are
/// framer-motion's values for a drag with `dragElastic` set and `dragMomentum`
/// off, so the sheet returns to its rest point on this spring, not a tween.
const SpringDescription _snapBack = SpringDescription(
  mass: 1,
  stiffness: 200,
  damping: 40,
);

/// Framer's `dragElastic`: downward travel is followed at 0.4, upward at 0.02,
/// because the sheet is constrained to its rest point.
const double _elasticDown = 0.4;
const double _elasticUp = 0.02;

/// Largest height of an `auto` sheet, as a share of the viewport (`max-h-[92vh]`).
const double _autoMaxShare = 0.92;

/// Panel width cap (source `max-w-2xl`).
const double _maxWidth = 672;

/// Tailwind's `shadow-xl`: `0 20px 25px -5px` and `0 8px 10px -6px`, both black
/// at 10%. A CSS box-shadow blur of B px is a standard deviation of B/2, which
/// Flutter's `blurRadius` maps to sigma = blurRadius × 0.57735 + 0.5. So
/// blurRadius = (B/2 − 0.5) / 0.57735: 25px → 20.78, 10px → 7.79.
const List<BoxShadow> _shadowXl = [
  BoxShadow(
    color: Color(0x1A000000),
    offset: Offset(0, 20),
    blurRadius: 20.78,
    spreadRadius: -5,
  ),
  BoxShadow(
    color: Color(0x1A000000),
    offset: Offset(0, 8),
    blurRadius: 7.79,
    spreadRadius: -6,
  ),
];

/// A draggable bottom sheet with snap points — the Flutter port of beUI's
/// `bottom-sheet`, built on [BeuiOverlay].
///
/// A modal panel (capped at 672px wide and centred) that slides up over a fading,
/// blurred backdrop and settles at one of [snapPoints]: fractions of the viewport
/// height, `[0.5, 0.92]` by default, with [defaultSnap] the opening index. Use
/// [BeuiBottomSheet.auto] as a snap point for a sheet that is as tall as its
/// content, up to 92% of the viewport.
///
/// Only the handle starts a drag, so the title and body stay selectable and a
/// scroll inside the body never drags the sheet. A drag follows the finger with
/// the source's elastic: downward at 0.4, upward at 0.02. A release past
/// [dismissThreshold] (or a fast fling down) dismisses. A short release snaps to
/// the nearest point, and a fling up moves to the next one. An undismissed drag
/// returns to rest on a spring. Backdrop tap and Esc also dismiss, and focus is
/// trapped.
///
/// **Controlled** ([open] + [onOpenChange]), the source's API. A close request
/// the owner does not honour leaves the sheet open, and a drag it refuses
/// springs back. Enter and exit both use the drawer curve (500ms), and a close
/// or reopen mid-slide starts from where the sheet is. The height changes
/// instantly per snap, as the source sets `style.height`; only the slide
/// animates. The sheet lifts above the on-screen keyboard instantly. Reduced
/// motion fades the sheet (180ms) and does not move it.
class BeuiBottomSheet extends StatelessWidget {
  /// Creates a bottom sheet whose [child] is the scrollable content.
  const BeuiBottomSheet({
    required this.open,
    required this.onOpenChange,
    this.snapPoints = const [0.5, 0.92],
    this.defaultSnap = 0,
    this.title,
    this.description,
    this.dismissThreshold = 120,
    this.child,
    this.labels,
    super.key,
  }) : assert(snapPoints.length > 0, 'Provide at least one snap point.');

  /// A [snapPoints] entry that sizes the sheet to its content, capped at 92% of
  /// the viewport (the source's `"auto"`).
  static const double auto = -1;

  /// Whether the sheet is open (controlled).
  final bool open;

  /// Called with `false` when the sheet asks to close: a drag or fling down, a
  /// backdrop tap or Esc. The owner decides whether it does close.
  final ValueChanged<bool> onOpenChange;

  /// Rest heights as fractions of the viewport height (0–1), or [auto]. The
  /// first entry (or [defaultSnap]) is where the sheet opens.
  final List<double> snapPoints;

  /// Index into [snapPoints] the sheet opens at.
  final int defaultSnap;

  /// Optional heading shown under the handle (also the dialog's a11y label).
  final String? title;

  /// Optional supporting line under [title] (also its accessible hint).
  final String? description;

  /// Raw downward drag distance (px) past which a release dismisses the sheet.
  final double dismissThreshold;

  /// The sheet's scrollable content.
  final Widget? child;

  /// Overrides for the sheet's built-in strings, keyed like the English
  /// defaults (`label`, `close`). Missing keys fall back to the nearest locale
  /// provider, then to English.
  final BeuiMessages? labels;

  @override
  Widget build(BuildContext context) {
    final colors = BeuiColors.resolve(context);
    final reduce = MediaQuery.disableAnimationsOf(context);
    final t = BeuiTranslator.of(
      context,
      'bottomSheet',
      beuiBottomSheetMessages,
      labels,
    );
    final duration = reduce ? _slideReduced : _slideDuration;

    return BeuiOverlay(
      open: open,
      barrier: true,
      barrierColor: colors.background.withValues(
        alpha: 0.4,
      ), // bg-background/40
      barrierBlur: beuiBlurSigma(8), // backdrop-blur-sm
      // The backdrop keeps the source's DRAWER tween in both directions, even
      // under reduced motion, since it is an opacity change.
      barrierEnterDuration: _slideDuration,
      barrierExitDuration: _slideDuration,
      barrierCurve: beuiEaseDrawer,
      barrierLabel: t('close'),
      // Always given, so Escape closes this sheet and never one beneath it.
      onDismiss: () => onOpenChange(false),
      enterDuration: duration,
      exitDuration: duration,
      overlayBuilder: (context, animation, link) => _BottomSheetPanel(
        animation: animation,
        open: open,
        onOpenChange: onOpenChange,
        snapPoints: snapPoints,
        defaultSnap: defaultSnap,
        title: title,
        description: description,
        dismissThreshold: dismissThreshold,
        dialogLabel: title == null ? t('label') : null,
        reduce: reduce,
        colors: colors,
        child: child,
      ),
      child: const SizedBox.shrink(),
    );
  }
}

class _BottomSheetPanel extends StatefulWidget {
  const _BottomSheetPanel({
    required this.animation,
    required this.open,
    required this.onOpenChange,
    required this.snapPoints,
    required this.defaultSnap,
    required this.title,
    required this.description,
    required this.dismissThreshold,
    required this.dialogLabel,
    required this.reduce,
    required this.colors,
    required this.child,
  });

  final Animation<double> animation;
  final bool open;
  final ValueChanged<bool> onOpenChange;
  final List<double> snapPoints;
  final int defaultSnap;
  final String? title;
  final String? description;
  final double dismissThreshold;

  /// The dialog's accessible name when there is no [title].
  final String? dialogLabel;
  final bool reduce;
  final BeuiColors colors;
  final Widget? child;

  @override
  State<_BottomSheetPanel> createState() => _BottomSheetPanelState();
}

class _BottomSheetPanelState extends State<_BottomSheetPanel>
    with TickerProviderStateMixin {
  /// 0 with the sheet in place, 1 with it off the bottom edge. It retargets
  /// from wherever the sheet is, so a mid-slide close or reopen does not jump.
  late final AnimationController _slide;

  /// Drives the spring back of an undismissed drag. Unbounded: it carries a
  /// pixel offset.
  late final AnimationController _snap;

  /// The drawn drag offset in px, positive downward. A notifier, not state, so
  /// a pointer move only re-runs the transform.
  final ValueNotifier<double> _drag = ValueNotifier<double>(0);

  /// The finger's travel in px, which the fling logic reads.
  double _raw = 0;

  /// The snap point the sheet rests at, as an index into [_BottomSheetPanel.snapPoints].
  late int _snapIndex = _clampSnap(widget.defaultSnap);

  bool _grabbing = false;

  /// Set when a drag asked to close, until the owner answers.
  bool _dismissRequested = false;

  int _clampSnap(int i) => i.clamp(0, widget.snapPoints.length - 1);

  @override
  void initState() {
    super.initState();
    // Starts off the bottom and slides in, unless it is already open (mounted
    // open) — the same rule as the overlay's own status.
    final status = widget.animation.status;
    _slide = AnimationController(
      vsync: this,
      value: status == AnimationStatus.completed ? 0 : 1,
    );
    _snap = AnimationController.unbounded(vsync: this)..addListener(_onSpring);
    widget.animation.addStatusListener(_onStatus);
    _onStatus(status);
  }

  @override
  void didUpdateWidget(_BottomSheetPanel old) {
    super.didUpdateWidget(old);
    // Re-open resets to the default snap (source's `useOnOpen`).
    if (widget.open && !old.open) _snapIndex = _clampSnap(widget.defaultSnap);
    // The owner may take snap points away while the sheet is open.
    _snapIndex = _clampSnap(_snapIndex);
  }

  @override
  void dispose() {
    widget.animation.removeStatusListener(_onStatus);
    _snap.dispose();
    _slide.dispose();
    _drag.dispose();
    super.dispose();
  }

  Duration get _duration => widget.reduce ? _slideReduced : _slideDuration;

  void _onStatus(AnimationStatus status) {
    switch (status) {
      case AnimationStatus.forward:
        _dismissRequested = false;
        // Re-opened mid drag-dismiss: the leftover offset springs home while the
        // sheet slides in.
        _springBack();
        _slide.animateTo(0, duration: _duration, curve: beuiEaseDrawer);
      case AnimationStatus.reverse:
        _dismissRequested = false;
        // Leaves on the same curve, forward, from wherever it is.
        _slide.animateTo(1, duration: _duration, curve: beuiEaseDrawer);
      case AnimationStatus.completed:
      case AnimationStatus.dismissed:
        break;
    }
  }

  void _onSpring() {
    _drag.value = _snap.value;
  }

  /// Framer's elastic drag offset for a raw finger offset.
  double _elastic(double raw) =>
      raw >= 0 ? raw * _elasticDown : raw * _elasticUp;

  void _dragStart(DragStartDetails _) {
    _snap.stop();
    _dismissRequested = false;
    // Continue from where the sheet is, so a grab mid-spring does not jump.
    final v = _drag.value;
    _raw = v >= 0 ? v / _elasticDown : v / _elasticUp;
    setState(() => _grabbing = true);
  }

  void _dragUpdate(DragUpdateDetails details) {
    _raw += details.delta.dy;
    if (widget.reduce) return; // a reduced-motion drag never moves the sheet
    _drag.value = _elastic(_raw);
  }

  void _dragEnd(double velocity) {
    final offset = _raw;
    final last = widget.snapPoints.length - 1;
    final snap = _snapIndex;
    var target = snap;
    var dismiss = false;

    if (velocity > 600 || offset > widget.dismissThreshold) {
      // A strong downward fling or a long drag: step down a point, or dismiss
      // when there is no smaller point or the gesture is a hard one.
      if (snap > 0 &&
          velocity < 800 &&
          offset < widget.dismissThreshold * 1.6) {
        target = snap - 1;
      } else {
        dismiss = true;
      }
    } else if (velocity < -500) {
      target = math.min(last, snap + 1); // a strong upward fling → next point
    } else if (offset > 80 && snap > 0) {
      target = snap - 1;
    } else if (offset < -80 && snap < last) {
      target = snap + 1;
    }

    setState(() {
      _grabbing = false;
      _snapIndex = target;
    });

    if (dismiss) {
      // The slide takes over from the drag offset. If the owner refuses to
      // close, the sheet springs back once the frame has settled.
      _dismissRequested = true;
      widget.onOpenChange(false);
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
    } else {
      _springBack();
    }
  }

  void _springBack() {
    if (_drag.value == 0) return;
    _snap.value = _drag.value;
    _snap.animateWith(SpringSimulation(_snapBack, _drag.value, 0, 0));
  }

  @override
  Widget build(BuildContext context) => BeuiScreenInsets(builder: _build);

  Widget _build(BuildContext context, double keyboard, double bottomPadding) {
    final size = MediaQuery.sizeOf(context);
    // Above the on-screen keyboard, so the sheet's top stays on screen.
    final available = math.max(0.0, size.height - keyboard);
    final snap = widget.snapPoints[_snapIndex];
    final auto = snap == BeuiBottomSheet.auto;

    final surface = _surface(auto: auto, bottomPadding: bottomPadding);
    // An auto sheet is as tall as its content; a fixed one is set by its snap
    // point and has no animation on height.
    final sized = auto
        ? ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: math.min(_autoMaxShare * size.height, available),
            ),
            child: surface,
          )
        : SizedBox(
            height: math.min(snap * size.height, available),
            child: surface,
          );

    return Positioned.fill(
      bottom: keyboard,
      child: Align(
        alignment: Alignment.bottomCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: _maxWidth),
          child: AnimatedBuilder(
            animation: Listenable.merge([_slide, _drag]),
            child: sized,
            builder: (context, child) {
              final p = _slide.value.clamp(0.0, 1.0);
              final drag = widget.reduce ? 0.0 : _drag.value;
              // The drag offset blends into the slide: at p = 0 it is the drag,
              // at p = 1 the sheet is a full height below the edge.
              Widget moved = FractionalTranslation(
                translation: Offset(0, widget.reduce ? 0 : p),
                child: child,
              );
              moved = Transform.translate(
                offset: Offset(0, drag * (1 - p)),
                child: moved,
              );
              if (widget.reduce) {
                moved = Opacity(opacity: 1 - p, child: moved);
              }
              // Hands pointer events to the layer beneath once it starts to close.
              return IgnorePointer(ignoring: !widget.open, child: moved);
            },
          ),
        ),
      ),
    );
  }

  Widget _surface({required bool auto, required double bottomPadding}) {
    final colors = widget.colors;
    final title = widget.title;
    final description = widget.description;
    final body = SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(16, 0, 16, 24 + bottomPadding),
      child: widget.child ?? const SizedBox.shrink(),
    );
    final scroll = auto
        ? CustomScrollView(
            shrinkWrap: true,
            slivers: [
              SliverPadding(
                padding: EdgeInsets.fromLTRB(16, 0, 16, 24 + bottomPadding),
                sliver: SliverToBoxAdapter(
                  child: widget.child ?? const SizedBox.shrink(),
                ),
              ),
            ],
          )
        : body;

    return Semantics(
      scopesRoute: true,
      namesRoute: true,
      label: title ?? widget.dialogLabel,
      hint: description,
      explicitChildNodes: true,
      child: Material(
        key: const ValueKey<String>('beui_bottom_sheet_panel'),
        type: MaterialType.transparency,
        child: Container(
          clipBehavior: Clip.antiAlias, // overflow-hidden
          decoration: BoxDecoration(
            color: colors.background, // bg-background
            border: Border.all(color: colors.border), // border-border
            borderRadius: const BorderRadius.vertical(
              top: Radius.circular(16), // rounded-t-2xl
            ),
            boxShadow: _shadowXl,
          ),
          child: DefaultTextStyle.merge(
            style: TextStyle(color: colors.foreground),
            child: Column(
              mainAxisSize: auto ? MainAxisSize.min : MainAxisSize.max,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _dragArea(title: title, description: description),
                // `flex-1`: the body takes the rest of a fixed sheet and scrolls;
                // an auto sheet is only as tall as its content, up to its cap.
                if (auto) Flexible(child: scroll) else Expanded(child: scroll),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _dragArea({required String? title, required String? description}) {
    final colors = widget.colors;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8), // px-4 pt-3 pb-2
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Only the handle drags, so the title and description stay selectable.
          GestureDetector(
            key: const ValueKey<String>('beui_bottom_sheet_handle'),
            behavior: HitTestBehavior.opaque,
            excludeFromSemantics: true,
            onVerticalDragStart: _dragStart,
            onVerticalDragUpdate: _dragUpdate,
            onVerticalDragEnd: (d) => _dragEnd(d.velocity.pixelsPerSecond.dy),
            onVerticalDragCancel: () => _dragEnd(0),
            child: MouseRegion(
              cursor: _grabbing
                  ? SystemMouseCursors.grabbing
                  : SystemMouseCursors.grab,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4), // py-1
                child: Center(
                  child: Container(
                    width: 40, // w-10
                    height: 6, // h-1.5
                    decoration: BoxDecoration(
                      color: colors.mutedForeground.withValues(alpha: 0.4),
                      borderRadius: BorderRadius.circular(999),
                    ),
                  ),
                ),
              ),
            ),
          ),
          if (title != null || description != null)
            Padding(
              padding: const EdgeInsets.only(top: 8), // mt-2
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (title != null)
                    Semantics(
                      header: true,
                      child: Text(
                        title,
                        style: TextStyle(
                          fontSize: 16, // text-base
                          height: 24 / 16,
                          fontWeight: FontWeight.w500, // font-medium
                          color: colors.foreground,
                        ),
                      ),
                    ),
                  if (description != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 2), // mt-0.5
                      child: Text(
                        description,
                        style: TextStyle(
                          fontSize: 14, // text-sm
                          height: 20 / 14,
                          color: colors.mutedForeground,
                        ),
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
