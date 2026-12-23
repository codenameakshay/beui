import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../locale/beui_locale.dart';
import '../theme/beui_colors.dart';
import '../tokens/motion.dart';
import '_announcer.dart';
import '_engine.dart';
import '_focus_ring.dart';
import '_input_modality.dart';

// Dotted-chevron trail opacities (source `ARROW_OPACITY`).
const _arrowOpacity = <double>[1, 0.78, 0.54, 0.32, 0.16];

// ---------------------------------------------------------------------------
// Expanding arrow button
// ---------------------------------------------------------------------------

/// An accent tile that expands into a dotted-arrow trail on hover or focus —
/// the Flutter port of beUI's `ExpandingArrowButton`.
///
/// Idle: a 52px round tile with a single dotted chevron sits on the left of a
/// pill; the label sits to its right. On hover (mouse) or focus the tile
/// springs to nearly full width (`SPRING_LAYOUT`),
/// the single chevron fades out, and a trail of five chevrons fade/slide in
/// staggered left-to-right. Press scales to 0.97 (`SPRING_PRESS`). Reduced
/// motion snaps the layout and drops movement (opacity still transitions).
class BeuiExpandingArrowButton extends StatefulWidget {
  /// Creates an expanding-arrow CTA.
  const BeuiExpandingArrowButton({
    required this.child,
    this.onPressed,
    this.accentColor,
    this.backgroundColor,
    this.labelStyle,
    this.focusNode,
    super.key,
  });

  /// Label content (usually a [Text]).
  final Widget child;

  /// Tap callback. Null disables the button.
  final VoidCallback? onPressed;

  /// Accent tile colour. Defaults to theme [BeuiColors.primaryForeground].
  final Color? accentColor;

  /// Pill background. Defaults to theme [BeuiColors.primary]. The chevrons take
  /// this colour too.
  final Color? backgroundColor;

  /// Style merged onto the label. Defaults to 18px medium in
  /// [BeuiColors.primaryForeground].
  final TextStyle? labelStyle;

  /// Optional external focus node.
  final FocusNode? focusNode;

  @override
  State<BeuiExpandingArrowButton> createState() =>
      _BeuiExpandingArrowButtonState();
}

class _BeuiExpandingArrowButtonState extends State<BeuiExpandingArrowButton> {
  bool _hovered = false;
  bool _focused = false;
  bool _pressed = false;

  bool get _enabled => widget.onPressed != null;
  bool get _active => _enabled && (_hovered || _focused);

  @override
  void initState() {
    super.initState();
    BeuiInputModality.attach();
    BeuiInputModality.keyboard.addListener(_onModality);
  }

  @override
  void dispose() {
    BeuiInputModality.keyboard.removeListener(_onModality);
    BeuiInputModality.detach();
    super.dispose();
  }

  void _onModality() {
    if (_focused && mounted) setState(() {});
  }

  void _setPressed(bool value) {
    if (mounted && _pressed != value) setState(() => _pressed = value);
  }

  @override
  Widget build(BuildContext context) {
    final colors = BeuiColors.resolve(context);
    final reduce = MediaQuery.disableAnimationsOf(context);
    final accent = widget.accentColor ?? colors.primaryForeground;
    final bg = widget.backgroundColor ?? colors.primary;
    final pill = BorderRadius.circular(32);

    final label = Padding(
      padding: const EdgeInsets.only(left: 76, right: 20),
      child: _LabelFade(
        active: _active,
        reduce: reduce,
        style: DefaultTextStyle.of(context).style
            .merge(
              TextStyle(
                fontSize: 18,
                height: 28 / 18,
                fontWeight: FontWeight.w500,
                letterSpacing: -0.36,
                color: colors.primaryForeground,
              ),
            )
            .merge(widget.labelStyle),
        child: widget.child,
      ),
    );

    // The label sizes the button; the tile lies over it, from 52px to all of
    // the space inside the padding.
    final face = ConstrainedBox(
      constraints: const BoxConstraints(minWidth: 288, minHeight: 64),
      child: DecoratedBox(
        decoration: BoxDecoration(color: bg, borderRadius: pill),
        child: Padding(
          padding: const EdgeInsets.all(6), // p-1.5
          child: Stack(
            alignment: Alignment.centerLeft,
            children: [
              label,
              Positioned.fill(
                child: LayoutBuilder(
                  builder: (context, box) => Align(
                    alignment: Alignment.centerLeft,
                    child: SingleMotionBuilder(
                      value: _active ? 1 : 0,
                      motion: beuiSpringLayout,
                      active: !reduce,
                      builder: (context, value, _) {
                        final p = reduce ? (_active ? 1.0 : 0.0) : value;
                        final rest = math.min(52.0, box.maxWidth);
                        return _AccentTile(
                          width: (rest + (box.maxWidth - rest) * p).clamp(
                            0.0,
                            box.maxWidth,
                          ),
                          active: _active,
                          reduce: reduce,
                          accent: accent,
                          chevron: bg,
                        );
                      },
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );

    return Semantics(
      container: true,
      button: true,
      enabled: _enabled,
      onTap: widget.onPressed,
      child: FocusableActionDetector(
        focusNode: widget.focusNode,
        enabled: _enabled,
        mouseCursor: _enabled
            ? SystemMouseCursors.click
            : SystemMouseCursors.basic,
        onFocusChange: (v) => setState(() => _focused = v),
        shortcuts: const <ShortcutActivator, Intent>{
          SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
          SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
        },
        actions: <Type, Action<Intent>>{
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              widget.onPressed?.call();
              return null;
            },
          ),
        },
        child: MouseRegion(
          onEnter: (_) => setState(() => _hovered = true),
          onExit: (_) => setState(() => _hovered = false),
          child: Listener(
            onPointerDown: (_) => _setPressed(true),
            onPointerUp: (_) => _setPressed(false),
            onPointerCancel: (_) => _setPressed(false),
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              excludeFromSemantics: true,
              onTap: widget.onPressed,
              child: SingleMotionBuilder(
                motion: beuiSpringPress,
                value: _pressed && _enabled && !reduce ? 0.97 : 1,
                builder: (context, scale, child) =>
                    Transform.scale(scale: scale, child: child),
                child: AnimatedOpacity(
                  duration: const Duration(milliseconds: 150),
                  opacity: _enabled ? 1 : 0.5,
                  child: BeuiFocusRing(
                    focused: _focused && BeuiInputModality.keyboard.value,
                    borderRadius: pill,
                    offset: 2,
                    color: colors.primary,
                    child: face,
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

class _AccentTile extends StatelessWidget {
  const _AccentTile({
    required this.width,
    required this.active,
    required this.reduce,
    required this.accent,
    required this.chevron,
  });

  final double width;
  final bool active;
  final bool reduce;
  final Color accent;
  final Color chevron;

  // Five 20px chevrons and the side padding. The trail needs this much width.
  static const double _trailWidth = 124;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: width,
    height: double.infinity,
    child: ClipRRect(
      borderRadius: BorderRadius.circular(26),
      child: ColoredBox(
        color: accent,
        child: Stack(
          children: [
            // The one chevron at rest.
            Positioned.fill(
              child: AnimatedOpacity(
                duration: Duration(milliseconds: reduce ? 0 : 100),
                curve: beuiEaseOut,
                opacity: active ? 0 : 1,
                child: Center(
                  child: _DottedChevron(
                    color: chevron,
                    size: const Size(20, 28),
                  ),
                ),
              ),
            ),
            // The trail. While the tile is still narrow it keeps the width it
            // needs, and the tile's edge cuts it.
            Positioned(
              left: 0,
              top: 0,
              bottom: 0,
              width: math.max(width, _trailWidth),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12), // px-3
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: [
                    for (var i = 0; i < _arrowOpacity.length; i++)
                      _TrailChevron(
                        index: i,
                        active: active,
                        reduce: reduce,
                        color: chevron.withValues(
                          alpha: chevron.a * _arrowOpacity[i],
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _TrailChevron extends StatelessWidget {
  const _TrailChevron({
    required this.index,
    required this.active,
    required this.reduce,
    required this.color,
  });

  final int index;
  final bool active;
  final bool reduce;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final delay = active && !reduce
        ? Duration(milliseconds: 40 + index * 25)
        : Duration.zero;

    return _DelayedReveal(
      delay: delay,
      active: active,
      reduce: reduce,
      child: _DottedChevron(color: color, size: const Size(20, 28)),
    );
  }
}

/// Fades/slides [child] in after [delay] when [active] becomes true.
class _DelayedReveal extends StatefulWidget {
  const _DelayedReveal({
    required this.delay,
    required this.active,
    required this.reduce,
    required this.child,
  });

  final Duration delay;
  final bool active;
  final bool reduce;
  final Widget child;

  @override
  State<_DelayedReveal> createState() => _DelayedRevealState();
}

class _DelayedRevealState extends State<_DelayedReveal>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 180),
  );
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _sync();
  }

  @override
  void didUpdateWidget(_DelayedReveal old) {
    super.didUpdateWidget(old);
    if (old.active != widget.active || old.reduce != widget.reduce) {
      _sync();
    }
  }

  void _sync() {
    _timer?.cancel();
    if (widget.reduce) {
      _c.value = widget.active ? 1 : 0;
      return;
    }
    if (widget.active) {
      if (widget.delay == Duration.zero) {
        _c.forward(from: 0);
      } else {
        _c.value = 0;
        _timer = Timer(widget.delay, () {
          if (mounted && widget.active) _c.forward(from: 0);
        });
      }
    } else {
      _c.reverse();
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      builder: (context, child) {
        final t = beuiEaseOut.transform(_c.value);
        return Opacity(
          opacity: t,
          child: Transform.translate(
            offset: Offset((1 - t) * -6, 0),
            child: child,
          ),
        );
      },
      child: widget.child,
    );
  }
}

class _LabelFade extends StatelessWidget {
  const _LabelFade({
    required this.active,
    required this.reduce,
    required this.style,
    required this.child,
  });

  final bool active;
  final bool reduce;
  final TextStyle style;
  final Widget child;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(end: active ? 1 : 0),
    duration: Duration(milliseconds: reduce ? 0 : 120),
    curve: beuiEaseOut,
    builder: (context, p, child) => Opacity(
      opacity: 1 - p,
      // The label is the button's name, seen or not.
      alwaysIncludeSemantics: true,
      child: Transform.translate(
        offset: Offset(reduce ? 0 : 6 * p, 0),
        child: child,
      ),
    ),
    child: DefaultTextStyle(
      style: style,
      softWrap: false,
      overflow: TextOverflow.visible,
      child: child,
    ),
  );
}

/// Source `DottedChevron` — five dots forming a chevron in a 20×28 viewBox.
class _DottedChevron extends StatelessWidget {
  const _DottedChevron({required this.color, required this.size});

  final Color color;
  final Size size;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(size: size, painter: _DottedChevronPainter(color));
  }
}

class _DottedChevronPainter extends CustomPainter {
  _DottedChevronPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = color;
    // viewBox 0 0 20 28 — scale to [size].
    final sx = size.width / 20;
    final sy = size.height / 28;
    const dots = <Offset>[
      Offset(4, 4),
      Offset(10, 9),
      Offset(16, 14),
      Offset(10, 19),
      Offset(4, 24),
    ];
    for (final d in dots) {
      canvas.drawCircle(Offset(d.dx * sx, d.dy * sy), 2 * sx, paint);
    }
  }

  @override
  bool shouldRepaint(_DottedChevronPainter old) => old.color != color;
}

// ---------------------------------------------------------------------------
// Hold action button
// ---------------------------------------------------------------------------

/// English strings for [BeuiHoldActionButton]. Override per instance with
/// `labels`, or app-wide with `BeuiLocaleProvider`.
///
/// Namespace `holdActionButton`, the same keys as the source's
/// `holdActionButtonMessages`.
const Map<String, String> beuiHoldActionButtonMessages = {
  'holding': 'Keep holding',
  'complete': 'Done',
};

/// Fill direction for [BeuiHoldActionButton].
enum BeuiHoldActionDirection {
  /// Liquid fill rises from the bottom (source `vertical`).
  vertical,

  /// Liquid fill sweeps from the left (source `horizontal`).
  horizontal,
}

/// Hold-to-confirm CTA with a liquid fill — port of `HoldActionButton`.
///
/// Press and hold for [holdDuration]; the fill animates linearly and fires
/// [onHoldComplete] when it finishes. Releasing early, moving off the button,
/// or losing focus cancels. Space and Enter hold it from the keyboard. Reduced
/// motion fades the fill instead of translating it.
class BeuiHoldActionButton extends StatefulWidget {
  /// Creates a hold-action button.
  const BeuiHoldActionButton({
    required this.child,
    this.direction = BeuiHoldActionDirection.vertical,
    this.holdingLabel,
    this.completeLabel,
    this.holdDuration = const Duration(milliseconds: 1600),
    this.onHoldComplete,
    this.fillColor,
    this.backgroundColor,
    this.foregroundColor,
    this.enabled = true,
    this.labels,
    super.key,
  });

  /// Idle label. Its text is also the accessible name.
  final Widget child;

  /// Fill direction.
  final BeuiHoldActionDirection direction;

  /// Label while holding. Null uses the `holding` string.
  final Widget? holdingLabel;

  /// Label after a successful hold. Null uses the `complete` string.
  final Widget? completeLabel;

  /// Time the user must hold to complete.
  final Duration holdDuration;

  /// Called once when the hold reaches completion while still held.
  final VoidCallback? onHoldComplete;

  /// Liquid fill colour. Defaults to sky-400.
  final Color? fillColor;

  /// Button background. Defaults to theme [BeuiColors.primary].
  final Color? backgroundColor;

  /// Label colour. Defaults to theme [BeuiColors.primaryForeground].
  final Color? foregroundColor;

  /// Whether the button accepts input. False dims it to 50%.
  final bool enabled;

  /// Overrides for the built-in strings, keyed as [beuiHoldActionButtonMessages].
  /// These win over the nearest `BeuiLocaleProvider`.
  final BeuiMessages? labels;

  @override
  State<BeuiHoldActionButton> createState() => _BeuiHoldActionButtonState();
}

class _BeuiHoldActionButtonState extends State<BeuiHoldActionButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _fill;
  final FocusNode _focusNode = FocusNode(debugLabel: 'BeuiHoldActionButton');

  bool _holding = false;
  bool _completed = false;
  bool _completedFired = false;

  /// A hold asked for by a screen reader, which has no finger to lift.
  bool _assisted = false;
  bool _focused = false;

  @override
  void initState() {
    super.initState();
    _fill = AnimationController(vsync: this, duration: widget.holdDuration)
      ..addStatusListener(_onStatus);
    BeuiInputModality.attach();
    BeuiInputModality.keyboard.addListener(_onModality);
  }

  @override
  void didUpdateWidget(BeuiHoldActionButton old) {
    super.didUpdateWidget(old);
    if (old.holdDuration != widget.holdDuration) {
      _fill.duration = widget.holdDuration;
    }
  }

  @override
  void dispose() {
    BeuiInputModality.keyboard.removeListener(_onModality);
    BeuiInputModality.detach();
    _focusNode.dispose();
    _fill.dispose();
    super.dispose();
  }

  void _onModality() {
    if (_focused && mounted) setState(() {});
  }

  void _onStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed && _holding && !_completedFired) {
      _completedFired = true;
      setState(() => _completed = true);
      widget.onHoldComplete?.call();
      if (_assisted) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _cancelHold();
        });
      }
    }
  }

  void _onFocusChange(bool focused) {
    if (!mounted) return;
    setState(() => _focused = focused);
    // A key held while focus leaves never delivers its key-up here.
    if (!focused) _cancelHold();
  }

  void _startHold() {
    if (!widget.enabled || _holding) return;
    _completedFired = false;
    setState(() {
      _holding = true;
      _completed = false;
    });
    _fill.forward(from: 0);
  }

  /// A reader's long press holds the button for the whole time. Losing focus
  /// still stops it.
  void _holdForReader() {
    _startHold();
    _assisted = _holding;
  }

  void _cancelHold() {
    _assisted = false;
    if (!_holding && _fill.value == 0) return;
    setState(() {
      _holding = false;
      _completed = false;
    });
    // Source cancels with a 0.24s EASE_OUT reverse; reduced motion uses 0.15s.
    final reduce = MediaQuery.disableAnimationsOf(context);
    _fill.animateBack(
      0,
      duration: Duration(milliseconds: reduce ? 150 : 240),
      curve: beuiEaseOut,
    );
  }

  KeyEventResult _onKeyEvent(FocusNode node, KeyEvent event) {
    final key = event.logicalKey;
    if (key != LogicalKeyboardKey.space && key != LogicalKeyboardKey.enter) {
      return KeyEventResult.ignored;
    }
    // Repeats are their own event type, so a held key starts one hold only.
    if (event is KeyDownEvent) {
      _startHold();
    } else if (event is KeyUpEvent) {
      _cancelHold();
    }
    return KeyEventResult.handled;
  }

  void _onPointerDown(PointerDownEvent event) {
    if (!widget.enabled || (event.buttons & kPrimaryButton) == 0) return;
    _focusNode.requestFocus();
    _startHold();
  }

  void _onPointerMove(PointerMoveEvent event) {
    if (!_holding) return;
    // Leaving the button abandons the hold, wherever the pointer then goes.
    final box = context.findRenderObject();
    if (box is! RenderBox) return;
    final local = box.globalToLocal(event.position);
    if (!(Offset.zero & box.size).contains(local)) _cancelHold();
  }

  @override
  Widget build(BuildContext context) {
    final colors = BeuiColors.resolve(context);
    final reduce = MediaQuery.disableAnimationsOf(context);
    final t = BeuiTranslator.of(
      context,
      'holdActionButton',
      beuiHoldActionButtonMessages,
      widget.labels,
    );
    final bg = widget.backgroundColor ?? colors.primary;
    final fg = widget.foregroundColor ?? colors.primaryForeground;
    final fill = widget.fillColor ?? const Color(0xFF38BDF8); // sky-400
    final active = _holding || _completed;
    final focusVisible = _focused && BeuiInputModality.keyboard.value;
    final pressMotion = motionFor(context, beuiSpringPress, isMovement: true);
    final scaleTarget = !widget.enabled || reduce
        ? 1.0
        : _holding
        ? 0.98
        : 1.0;
    final child = widget.child;
    final name = child is Text ? child.data : null;

    Widget shell = Semantics(
      button: true,
      enabled: widget.enabled,
      label: name,
      excludeSemantics: name != null,
      onLongPress: widget.enabled ? _holdForReader : null,
      child: Focus(
        focusNode: _focusNode,
        canRequestFocus: widget.enabled,
        onFocusChange: _onFocusChange,
        onKeyEvent: _onKeyEvent,
        child: MouseRegion(
          onExit: (_) => _cancelHold(),
          child: Listener(
            onPointerDown: _onPointerDown,
            onPointerMove: _onPointerMove,
            onPointerUp: (_) => _cancelHold(),
            onPointerCancel: (_) => _cancelHold(),
            child: AnimatedOpacity(
              duration: const Duration(milliseconds: 150),
              opacity: widget.enabled ? 1 : 0.5,
              child: BeuiFocusRing(
                focused: focusVisible,
                borderRadius: BorderRadius.circular(32),
                offset: 2,
                color: colors.primary,
                // `h-16`, taller where large text needs it.
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    minWidth: 288,
                    minHeight: 64,
                  ),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: bg,
                      // rounded-[9999px] on a 64px box: a full pill.
                      borderRadius: BorderRadius.circular(32),
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(32),
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          // Liquid fill. `Positioned.fill` keeps this layer
                          // out of the Stack's sizing, so the button hugs its
                          // label (source `min-w-72`) instead of stretching.
                          Positioned.fill(
                            child: AnimatedBuilder(
                              animation: _fill,
                              builder: (context, _) {
                                if (reduce) {
                                  // Source fades the fill in over the hold.
                                  return Opacity(
                                    opacity: _fill.value,
                                    child: ColoredBox(color: fill),
                                  );
                                }
                                final isH =
                                    widget.direction ==
                                    BeuiHoldActionDirection.horizontal;
                                final t = _fill.value;
                                return FractionalTranslation(
                                  translation: isH
                                      ? Offset(t - 1, 0)
                                      : Offset(0, 1.15 * (1 - t)),
                                  child: LayoutBuilder(
                                    builder: (context, box) => Stack(
                                      // The wave deliberately overhangs the
                                      // fill (source `-top-5` / `-right-5`);
                                      // the button's ClipRRect trims it.
                                      clipBehavior: Clip.none,
                                      fit: StackFit.expand,
                                      children: [
                                        ColoredBox(color: fill),
                                        if (isH)
                                          // `absolute -right-5 top-0 h-[200%] w-6`
                                          Positioned(
                                            top: 0,
                                            right: -20,
                                            width: 24,
                                            height: box.maxHeight * 2,
                                            child: _HoldWave(
                                              horizontal: true,
                                              color: fill,
                                              active: active,
                                            ),
                                          )
                                        else
                                          // `absolute -top-5 left-0 h-6 w-[200%]`
                                          Positioned(
                                            top: -20,
                                            left: 0,
                                            width: box.maxWidth * 2,
                                            height: 24,
                                            child: _HoldWave(
                                              horizontal: false,
                                              color: fill,
                                              active: active,
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                          // Labels: `px-8` gutter, `text-base font-medium`.
                          Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 32,
                              vertical: 8,
                            ),
                            child: DefaultTextStyle.merge(
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w500,
                                letterSpacing: -0.16,
                                color: fg,
                              ),
                              child: Stack(
                                alignment: Alignment.center,
                                children: [
                                  _CrossFadeLabel(
                                    visible: !active,
                                    reduce: reduce,
                                    child: child,
                                  ),
                                  _CrossFadeLabel(
                                    visible: _holding && !_completed,
                                    reduce: reduce,
                                    child:
                                        widget.holdingLabel ??
                                        Text(t('holding')),
                                  ),
                                  _CrossFadeLabel(
                                    visible: _completed,
                                    reduce: reduce,
                                    child:
                                        widget.completeLabel ??
                                        Text(t('complete')),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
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

    if (reduce) return shell;
    return SingleMotionBuilder(
      motion: pressMotion,
      value: scaleTarget,
      builder: (context, scale, child) =>
          Transform.scale(scale: scale, child: child),
      child: shell,
    );
  }
}

class _CrossFadeLabel extends StatelessWidget {
  const _CrossFadeLabel({
    required this.visible,
    required this.reduce,
    required this.child,
  });

  final bool visible;
  final bool reduce;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    // A label that is faded out is also out of the semantics tree, as the
    // source's `aria-hidden` on it.
    return ExcludeSemantics(
      excluding: !visible,
      child: AnimatedOpacity(
        duration: Duration(milliseconds: reduce ? 0 : 120),
        curve: beuiEaseOut,
        opacity: visible ? 1 : 0,
        child: child,
      ),
    );
  }
}

/// Scrolling wave edge for the hold fill (decorative).
///
/// Sized by the [Positioned] that hosts it (200% of the fill along the scroll
/// axis, 24px across), and painted `preserveAspectRatio="none"` — the source
/// SVG's viewBox is stretched to fill, exactly as the browser does.
///
/// While [active] it loops `translate(-50%)` every 1.1s, linear, as the source
/// does with `repeat: Infinity`. The path's period is half its length, so each
/// loop lands on the same pixels and the seam does not show.
class _HoldWave extends StatefulWidget {
  const _HoldWave({
    required this.horizontal,
    required this.color,
    required this.active,
  });
  final bool horizontal;
  final Color color;
  final bool active;

  @override
  State<_HoldWave> createState() => _HoldWaveState();
}

class _HoldWaveState extends State<_HoldWave>
    with SingleTickerProviderStateMixin {
  static const Duration _period = Duration(milliseconds: 1100);
  late final AnimationController _c;

  @override
  void initState() {
    super.initState();
    _c = AnimationController(vsync: this, duration: _period);
    if (widget.active) _c.repeat();
  }

  @override
  void didUpdateWidget(_HoldWave old) {
    super.didUpdateWidget(old);
    if (widget.active == old.active) return;
    if (widget.active) {
      _c.repeat();
    } else {
      // Source eases back to rest (`translateY(0%)`) at the same pace, once.
      _c.stop();
      if (_c.value > 0) {
        _c.animateTo(0, duration: _period * _c.value, curve: Curves.linear);
      }
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      builder: (context, child) => FractionalTranslation(
        // Source: translateX(-50%) / translateY(-50%) over 1.1s linear.
        translation: widget.horizontal
            ? Offset(0, -0.5 * _c.value)
            : Offset(-0.5 * _c.value, 0),
        child: child,
      ),
      child: CustomPaint(
        size: Size.infinite,
        painter: _WavePainter(
          horizontal: widget.horizontal,
          color: widget.color,
        ),
      ),
    );
  }
}

class _WavePainter extends CustomPainter {
  _WavePainter({required this.horizontal, required this.color});
  final bool horizontal;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = color;
    final path = Path();
    if (horizontal) {
      // Source viewBox "0 0 24 240":
      // M0 0h12C2 20 2 40 12 60s10 40 0 60-10 40 0 60 10 40 0 60H0Z
      final sx = size.width / 24;
      final sy = size.height / 240;
      Offset p(double x, double y) => Offset(x * sx, y * sy);
      void cube(Offset c1, Offset c2, Offset e) =>
          path.cubicTo(c1.dx, c1.dy, c2.dx, c2.dy, e.dx, e.dy);
      path.moveTo(0, 0);
      path.lineTo(p(12, 0).dx, 0);
      cube(p(2, 20), p(2, 40), p(12, 60));
      cube(p(22, 80), p(22, 100), p(12, 120));
      cube(p(2, 140), p(2, 160), p(12, 180));
      cube(p(22, 200), p(22, 220), p(12, 240));
      path.lineTo(0, p(0, 240).dy);
      path.close();
    } else {
      // Source viewBox "0 0 240 24":
      // M0 12C20 2 40 2 60 12s40 10 60 0 40-10 60 0 40 10 60 0v12H0Z
      final sx = size.width / 240;
      final sy = size.height / 24;
      Offset p(double x, double y) => Offset(x * sx, y * sy);
      void cube(Offset c1, Offset c2, Offset e) =>
          path.cubicTo(c1.dx, c1.dy, c2.dx, c2.dy, e.dx, e.dy);
      path.moveTo(0, p(0, 12).dy);
      cube(p(20, 2), p(40, 2), p(60, 12));
      cube(p(80, 22), p(100, 22), p(120, 12));
      cube(p(140, 2), p(160, 2), p(180, 12));
      cube(p(200, 22), p(220, 22), p(240, 12));
      path.lineTo(p(240, 24).dx, p(240, 24).dy);
      path.lineTo(0, p(0, 24).dy);
      path.close();
    }
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(_WavePainter old) =>
      old.horizontal != horizontal || old.color != color;
}

// ---------------------------------------------------------------------------
// Slide action button
// ---------------------------------------------------------------------------

/// English strings for [BeuiSlideActionButton]. Override per instance with
/// `labels`, or app-wide with `BeuiLocaleProvider`.
///
/// Namespace `slideActionButton`, the same keys as the source's
/// `slideActionButtonMessages`.
const Map<String, String> beuiSlideActionButtonMessages = {
  'complete': 'Complete',
  'thumbLabel': 'Slide action',
};

/// Drag-the-thumb-to-confirm control — port of `SlideActionButton`.
///
/// The thumb springs with [beuiSpringLayout] on release; crossing [threshold]
/// of track width completes, fires [onComplete], then resets after [resetDelay].
class BeuiSlideActionButton extends StatefulWidget {
  /// Creates a slide-to-confirm control.
  const BeuiSlideActionButton({
    required this.child,
    this.completeLabel,
    this.threshold = 0.82,
    this.resetDelay = const Duration(milliseconds: 1200),
    this.onComplete,
    this.thumbColor,
    this.fillColor,
    this.trackColor,
    this.labels,
    super.key,
  });

  /// Idle track label.
  final Widget child;

  /// Label shown after completion. Null uses the `complete` string.
  final Widget? completeLabel;

  /// Fraction of max drag distance required to complete (0–1).
  final double threshold;

  /// How long the completed state stays before auto-reset.
  final Duration resetDelay;

  /// Called once when the user slides past the threshold.
  final VoidCallback? onComplete;

  /// Thumb colour. Defaults to theme primary.
  final Color? thumbColor;

  /// Fill colour behind the thumb. Defaults to theme primary.
  final Color? fillColor;

  /// Track background. Defaults to theme [BeuiColors.muted].
  final Color? trackColor;

  /// Overrides for the built-in strings, keyed as [beuiSlideActionButtonMessages].
  /// These win over the nearest `BeuiLocaleProvider`.
  final BeuiMessages? labels;

  @override
  State<BeuiSlideActionButton> createState() => _BeuiSlideActionButtonState();
}

class _BeuiSlideActionButtonState extends State<BeuiSlideActionButton> {
  double _x = 0;

  /// Where the thumb is drawn, which trails [_x] while it springs back.
  double _drawnX = 0;
  double _maxDistance = 0;
  bool _dragging = false;
  bool _completed = false;
  bool _completedFired = false;
  bool _pressed = false;
  bool _focused = false;
  Timer? _resetTimer;

  @override
  void initState() {
    super.initState();
    BeuiInputModality.attach();
    BeuiInputModality.keyboard.addListener(_onModality);
  }

  @override
  void dispose() {
    BeuiInputModality.keyboard.removeListener(_onModality);
    BeuiInputModality.detach();
    _resetTimer?.cancel();
    super.dispose();
  }

  void _onModality() {
    if (_focused && mounted) setState(() {});
  }

  void _complete() {
    if (_completedFired || _maxDistance == 0) return;
    _completedFired = true;
    setState(() {
      _completed = true;
      _x = _maxDistance;
      _dragging = false;
    });
    widget.onComplete?.call();
    if (!mounted) return;
    _resetTimer?.cancel();
    _resetTimer = Timer(widget.resetDelay, _reset);
  }

  void _reset() {
    setState(() {
      _completed = false;
      _completedFired = false;
      _x = 0;
    });
  }

  void _onDragEnd() {
    if (_completed) return;
    if (_x >= _maxDistance * widget.threshold) {
      _complete();
    } else {
      setState(() {
        _dragging = false;
        _x = 0;
      });
    }
  }

  void _setPressed(bool value) {
    if (mounted && _pressed != value) setState(() => _pressed = value);
  }

  @override
  Widget build(BuildContext context) {
    final colors = BeuiColors.resolve(context);
    final reduce = MediaQuery.disableAnimationsOf(context);
    final t = BeuiTranslator.of(
      context,
      'slideActionButton',
      beuiSlideActionButtonMessages,
      widget.labels,
    );
    final child = widget.child;
    final done = widget.completeLabel;
    final doneText = done is Text ? done.data ?? '' : t('complete');
    TextStyle text(Color color) => TextStyle(
      fontSize: 14,
      height: 20 / 14,
      fontWeight: FontWeight.w500,
      color: color,
    );

    return SizedBox(
      width: 288, // w-72
      height: 64, // h-16
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: widget.trackColor ?? colors.muted,
          borderRadius: BorderRadius.circular(22),
          // `ring-1 ring-primary/10`: a 1px ring just outside the track.
          boxShadow: [
            BoxShadow(
              color: colors.primary.withValues(alpha: 0.1),
              spreadRadius: 1,
            ),
          ],
        ),
        child: LayoutBuilder(
          builder: (context, box) {
            _maxDistance = math.max(0, box.maxWidth - 56 - 8);
            // One position drives the thumb, the fill, the label and the icon,
            // so all four travel back together when the thumb is let go.
            return SingleMotionBuilder(
              motion: beuiSpringLayout,
              value: _x,
              active: !_dragging && !reduce,
              builder: (context, moving, _) {
                final x = _drawnX = _dragging || reduce ? _x : moving;
                final progress = _maxDistance == 0 ? 0.0 : x / _maxDistance;
                return Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Positioned.fill(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(22),
                        child: Transform.scale(
                          alignment: Alignment.centerLeft,
                          scaleX: progress.clamp(0.0, 1.0),
                          child: ColoredBox(
                            color: widget.fillColor ?? colors.primary,
                          ),
                        ),
                      ),
                    ),
                    Positioned.fill(
                      // `aria-hidden` in the source: the thumb has the name.
                      child: ExcludeSemantics(
                        child: Opacity(
                          opacity: _labelOpacity(progress),
                          child: Padding(
                            padding: const EdgeInsets.only(left: 40),
                            child: Center(
                              child: DefaultTextStyle.merge(
                                style: text(colors.foreground),
                                child: child,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    Positioned.fill(
                      child: ExcludeSemantics(
                        child: IgnorePointer(
                          child: AnimatedOpacity(
                            duration: Duration(milliseconds: reduce ? 0 : 150),
                            curve: beuiEaseOut,
                            opacity: _completed ? 1 : 0,
                            child: Center(
                              child: _completed
                                  ? DefaultTextStyle.merge(
                                      style: text(colors.primaryForeground),
                                      child: done ?? Text(doneText),
                                    )
                                  : null,
                            ),
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      left: 0,
                      top: 0,
                      child: BeuiAnnouncer(_completed ? doneText : ''),
                    ),
                    Positioned(
                      left: 4 + x,
                      top: 4,
                      child: _thumb(
                        colors,
                        reduce,
                        progress.clamp(0.0, 1.0),
                        child is Text && child.data != null
                            ? child.data!
                            : t('thumbLabel'),
                      ),
                    ),
                  ],
                );
              },
            );
          },
        ),
      ),
    );
  }

  /// `useTransform(x, [0, 35%, 65%], [1, 0.75, 0])`.
  static double _labelOpacity(double progress) => progress <= 0
      ? 1
      : progress < 0.35
      ? 1 - 0.25 * progress / 0.35
      : progress < 0.65
      ? 0.75 * (0.65 - progress) / 0.3
      : 0;

  Widget _thumb(
    BeuiColors colors,
    bool reduce,
    double progress,
    String label,
  ) => Semantics(
    container: true,
    button: true,
    enabled: !_completed,
    label: label,
    onTap: _completed ? null : _complete,
    excludeSemantics: true,
    child: FocusableActionDetector(
      mouseCursor: _completed
          ? SystemMouseCursors.basic
          : _dragging
          ? SystemMouseCursors.grabbing
          : SystemMouseCursors.grab,
      onFocusChange: (value) => setState(() => _focused = value),
      shortcuts: const <ShortcutActivator, Intent>{
        SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
        SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
      },
      actions: <Type, Action<Intent>>{
        ActivateIntent: CallbackAction<ActivateIntent>(
          onInvoke: (_) {
            _complete();
            return null;
          },
        ),
      },
      child: Listener(
        onPointerDown: (_) => _setPressed(true),
        onPointerUp: (_) => _setPressed(false),
        onPointerCancel: (_) => _setPressed(false),
        child: GestureDetector(
          key: const ValueKey('beui-slide-action-thumb'),
          behavior: HitTestBehavior.opaque,
          onHorizontalDragStart: _completed
              ? null
              // Caught on its way back, it is held where it is.
              : (_) => setState(() {
                  _dragging = true;
                  _x = _drawnX.clamp(0.0, _maxDistance);
                }),
          onHorizontalDragUpdate: _completed
              ? null
              : (drag) => setState(
                  () => _x = (_x + drag.delta.dx).clamp(0.0, _maxDistance),
                ),
          onHorizontalDragEnd: _completed ? null : (_) => _onDragEnd(),
          onHorizontalDragCancel: _completed
              ? null
              : () => setState(() {
                  _dragging = false;
                  _x = 0;
                }),
          child: SingleMotionBuilder(
            motion: beuiSpringPress,
            value: _pressed && !_completed && !reduce ? 0.94 : 1,
            builder: (context, scale, child) =>
                Transform.scale(scale: scale, child: child),
            child: BeuiFocusRing(
              focused: _focused && BeuiInputModality.keyboard.value,
              borderRadius: BorderRadius.circular(18),
              // Over the fill the ring needs the other color to be seen.
              color: progress > 0.5 ? colors.primaryForeground : colors.primary,
              offset: 1,
              child: Container(
                width: 56, // size-14
                height: 56,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color:
                      widget.thumbColor ??
                      (_completed ? colors.background : colors.primary),
                  borderRadius: BorderRadius.circular(18),
                  boxShadow: const [
                    // shadow-sm
                    BoxShadow(
                      color: Color(0x0D000000),
                      blurRadius: 0.866,
                      offset: Offset(0, 1),
                    ),
                  ],
                ),
                child: CustomPaint(
                  size: const Size(20, 20),
                  painter: _SlideIconPainter(
                    progress: progress,
                    color: _completed
                        ? colors.foreground
                        : colors.primaryForeground,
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

/// Morphs arrow → checkmark as [progress] goes 0→1.
class _SlideIconPainter extends CustomPainter {
  _SlideIconPainter({required this.progress, required this.color});
  final double progress;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    // Key shapes in a 24×24 viewBox, scaled to [size].
    final s = size.width / 24;
    Offset p(double x, double y) => Offset(x * s, y * s);

    // Arrow: M 8 5 L 15 12 L 8 19
    // Mid:   M 7 8 L 12 14 L 17 10
    // Check: M 5 12 L 10 17 L 19 7
    final t = progress.clamp(0.0, 1.0);
    late Offset a, b, c;
    if (t < 0.5) {
      final u = t / 0.5;
      a = Offset.lerp(p(8, 5), p(7, 8), u)!;
      b = Offset.lerp(p(15, 12), p(12, 14), u)!;
      c = Offset.lerp(p(8, 19), p(17, 10), u)!;
    } else {
      final u = (t - 0.5) / 0.5;
      a = Offset.lerp(p(7, 8), p(5, 12), u)!;
      b = Offset.lerp(p(12, 14), p(10, 17), u)!;
      c = Offset.lerp(p(17, 10), p(19, 7), u)!;
    }
    final path = Path()
      ..moveTo(a.dx, a.dy)
      ..lineTo(b.dx, b.dy)
      ..lineTo(c.dx, c.dy);
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(_SlideIconPainter old) =>
      old.progress != progress || old.color != color;
}
