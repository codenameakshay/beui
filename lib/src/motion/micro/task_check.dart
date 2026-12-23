import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../locale/beui_locale.dart';
import '../../sound/sound_provider.dart';
import '../../sound/sounds.dart';
import '../../theme/beui_colors.dart';
import '../../tokens/motion.dart';
import '../_engine.dart';
import '../_focus_ring.dart';
import '../_focusable_detector.dart';
import '../_svg_path.dart';
import '_micro_button.dart';

/// English strings for [BeuiTaskCheck]. Override per instance with `labels`, or
/// app-wide with `BeuiLocaleProvider` under the `TaskCheck` namespace.
const beuiTaskCheckMessages = <String, String>{'task': 'Task'};

/// The text's colour fade between foreground and muted, 200ms on the source's
/// `transition-colors`.
const _dimIn = CurvedMotion(Duration(milliseconds: 200), beuiEaseOut);

/// The check mark drawn in the filled box, in 24 units.
final Path _checkPath = beuiSvgPath('M6 12.5l4 4L18 8');

// Checking runs as one beat: the fill pops in from the centre, the mark springs
// in as it draws, a ring ripples out, then the pen strikes across the text.
// Unchecking mirrors it, faster. Fill and mark use the springs the source
// tunes for this celebratory check.
const _fillSpring = SpringMotion(
  SpringDescription(mass: 0.6, stiffness: 520, damping: 14),
);
const _markSpring = SpringMotion(
  SpringDescription(mass: 0.5, stiffness: 600, damping: 13),
);
const _fillOut = CurvedMotion(Duration(milliseconds: 140), beuiEaseOut);
const _markOut = CurvedMotion(Duration(milliseconds: 120), beuiEaseOut);
const _markIn = CurvedMotion(Duration(milliseconds: 220), beuiEaseOut);
const _ripple = CurvedMotion(Duration(milliseconds: 450), beuiEaseOut);
const _strikeIn = CurvedMotion(Duration(milliseconds: 300), beuiEaseOut);
const _strikeOut = CurvedMotion(Duration(milliseconds: 160), beuiEaseOut);
const _strikeOpacityIn = CurvedMotion(Duration(milliseconds: 50), beuiEaseOut);
const _strikeOpacityOut = CurvedMotion(Duration(milliseconds: 40), beuiEaseOut);
const _straighten = SpringMotion(
  SpringDescription(mass: 0.6, stiffness: 260, damping: 11),
);
const _dimDelay = Duration(milliseconds: 160);
const _nudgeDelay = Duration(milliseconds: 200);

// The strike is a pen stroke: it draws in wavy, then morphs straight. Both
// shapes are the source's cubics, point for point, so they morph exactly.
// Wavy and flat share their end points; only the control points differ.
const _wavyControls = [
  // Each segment: control 1, control 2, end point.
  [8.0, 0.6, 17.0, 5.4, 25.0, 3.0],
  [33.0, 0.6, 42.0, 0.6, 50.0, 3.0],
  [58.0, 5.4, 67.0, 5.4, 75.0, 3.0],
  [83.0, 0.6, 92.0, 0.6, 100.0, 3.0],
];
const _flatControls = [
  [8.0, 3.0, 17.0, 3.0, 25.0, 3.0],
  [33.0, 3.0, 42.0, 3.0, 50.0, 3.0],
  [58.0, 3.0, 67.0, 3.0, 75.0, 3.0],
  [83.0, 3.0, 92.0, 3.0, 100.0, 3.0],
];

/// The strike: wavy at 0, flat at 1, morphed point for point, in a 100 by 6
/// box stretched over the text. The stroke keeps its pixel width.
class _StrikePainter extends CustomPainter {
  const _StrikePainter({
    required this.morph,
    required this.color,
    required this.wipe,
  });

  /// 0 is wavy, 1 is flat.
  final double morph;
  final Color color;

  /// How much of the strike is drawn from the left, 0 to 1.
  final double wipe;

  @override
  void paint(Canvas canvas, Size size) {
    if (wipe <= 0) return;
    final sx = size.width / 100;
    final path = Path()..moveTo(0, 3);
    for (var i = 0; i < _wavyControls.length; i++) {
      final wavy = _wavyControls[i];
      final flat = _flatControls[i];
      double at(int j) => ui.lerpDouble(wavy[j], flat[j], morph)!;
      path.cubicTo(at(0) * sx, at(1), at(2) * sx, at(3), at(4) * sx, at(5));
    }
    canvas.save();
    // The clip wipes left to right, so only the drawn part shows.
    canvas.clipRect(Rect.fromLTWH(0, 0, size.width * wipe, size.height));
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.25
        ..strokeCap = StrokeCap.round,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_StrikePainter oldDelegate) =>
      oldDelegate.morph != morph ||
      oldDelegate.color != color ||
      oldDelegate.wipe != wipe;
}

/// A to-do row. Checking fills the round box with the primary colour, draws the
/// check mark in, then strikes a pen line through the task text from left to
/// right as the text dims. Unchecking retracts the line, faster. Built on a
/// checkbox semantics node labelled by the text.
///
/// Controlled with [checked] and [onCheckedChange], or uncontrolled with
/// [defaultChecked].
class BeuiTaskCheck extends StatefulWidget {
  /// Creates a task row.
  const BeuiTaskCheck({
    this.checked,
    this.defaultChecked = false,
    this.onCheckedChange,
    this.child,
    this.labels,
    this.sound = false,
    this.disabled = false,
    super.key,
  });

  /// Whether the task is done, for controlled use. Null when uncontrolled.
  final bool? checked;

  /// Whether the task starts done when uncontrolled. Default: false.
  final bool defaultChecked;

  /// Called with the next state when the task is checked or unchecked.
  final ValueChanged<bool>? onCheckedChange;

  /// The task text. Truncated to one line. It is the row's accessible label.
  final Widget? child;

  /// Overrides for built-in strings, keyed as in `TaskCheck`.
  final Map<String, String>? labels;

  /// Plays a check on done and a light tap on undo. Off by default.
  final bool sound;

  /// Blocks input and dims the row. Default: false.
  final bool disabled;

  @override
  State<BeuiTaskCheck> createState() => _BeuiTaskCheckState();
}

class _BeuiTaskCheckState extends State<BeuiTaskCheck>
    with SingleTickerProviderStateMixin {
  late bool _internal = widget.defaultChecked;
  int _ripples = 0;
  bool _pressing = false;
  bool _focused = false;
  Timer? _nudgeTimer;
  // Created in initState, not lazily: a controller first read in dispose would
  // build a ticker on an unmounted element.
  late final AnimationController _nudge;

  bool get _checked => widget.checked ?? _internal;

  @override
  void initState() {
    super.initState();
    _nudge = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 360),
      value: 1,
    );
  }

  @override
  void didUpdateWidget(BeuiTaskCheck oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.checked != null && widget.checked != oldWidget.checked) {
      _onCheckedChanged(widget.checked!, reduce: _reduce());
    }
  }

  @override
  void dispose() {
    _nudgeTimer?.cancel();
    _nudge.dispose();
    super.dispose();
  }

  void _release() {
    if (_pressing) setState(() => _pressing = false);
  }

  bool _reduce() => MediaQuery.disableAnimationsOf(context);

  /// The text gives a small nudge as the strike passes through it, once the
  /// check has begun.
  void _onCheckedChanged(bool next, {required bool reduce}) {
    _nudgeTimer?.cancel();
    if (next && !reduce) {
      _nudgeTimer = Timer(_nudgeDelay, () {
        if (mounted) _nudge.forward(from: 0);
      });
    }
  }

  void _toggle() {
    if (widget.disabled) return;
    final next = !_checked;
    beuiPlaySound(
      context,
      next ? BeuiSounds.check : BeuiSounds.tap,
      enabled: widget.sound,
    );
    setState(() {
      if (next) _ripples++;
      if (widget.checked == null) _internal = next;
    });
    _onCheckedChanged(next, reduce: _reduce());
    widget.onCheckedChange?.call(next);
  }

  @override
  Widget build(BuildContext context) {
    final t = BeuiTranslator.of(
      context,
      'TaskCheck',
      beuiTaskCheckMessages,
      widget.labels,
    );
    final reduce = _reduce();
    final colors = BeuiColors.resolve(context);
    final checked = _checked;
    final enabled = !widget.disabled;
    final hasText = widget.child != null;
    final inherited = DefaultTextStyle.of(context).style;

    final mark = _buildBox(reduce: reduce, checked: checked, colors: colors);

    final text = AnimatedBuilder(
      animation: _nudge,
      builder: (context, child) {
        final nudge = microKeyframe(
          _nudge.value,
          [0, 2, 0],
          times: const [0, 0.4, 1],
          curves: const [beuiEaseOut],
        );
        return Transform.translate(
          offset: Offset(reduce || !checked ? 0 : nudge, 0),
          child: child,
        );
      },
      child: MicroTween(
        target: checked ? 1 : 0,
        motion: _dimIn,
        delay: checked ? _dimDelay : Duration.zero,
        reduce: reduce,
        builder: (context, dim) => DefaultTextStyle.merge(
          style: inherited.copyWith(
            fontSize: 14,
            height: 20 / 14,
            color: Color.lerp(colors.foreground, colors.mutedForeground, dim),
          ),
          child: _StrikeText(
            checked: checked,
            reduce: reduce,
            color: Color.lerp(colors.foreground, colors.mutedForeground, dim)!,
            child: widget.child,
          ),
        ),
      ),
    );

    final body = Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        mark,
        const SizedBox(width: 12),
        Flexible(
          child: DefaultTextStyle.merge(
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            child: text,
          ),
        ),
      ],
    );

    // The checked flag and the label share one node: the merge boundary wraps
    // the Semantics that carries them, so the text merges into the checkbox.
    return Opacity(
      opacity: enabled ? 1 : 0.6,
      child: MergeSemantics(
        child: Semantics(
          checked: checked,
          enabled: enabled,
          label: hasText ? null : t('task'),
          onTap: enabled ? _toggle : null,
          child: BeuiFocusableDetector(
            enabled: enabled,
            mouseCursor: enabled
                ? SystemMouseCursors.click
                : SystemMouseCursors.basic,
            shortcuts: const <ShortcutActivator, Intent>{
              SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
              SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
            },
            actions: <Type, Action<Intent>>{
              ActivateIntent: CallbackAction<ActivateIntent>(
                onInvoke: (_) {
                  _toggle();
                  return null;
                },
              ),
            },
            onShowFocusHighlight: (value) {
              if (mounted) setState(() => _focused = value);
            },
            // A real tap, not a raw pointer up: scrolling a list by one of its
            // rows must not check the task.
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              excludeFromSemantics: true,
              onTapDown: enabled && !reduce
                  ? (_) => setState(() => _pressing = true)
                  : null,
              onTapUp: (_) => _release(),
              onTapCancel: _release,
              onTap: enabled ? _toggle : null,
              child: body,
            ),
          ),
        ),
      ),
    );
  }

  /// The round box: press spring, the fill, the mark and the ripple, with a
  /// focus ring that never moves the box.
  Widget _buildBox({
    required bool reduce,
    required bool checked,
    required BeuiColors colors,
  }) {
    final box = SizedBox.square(
      dimension: 20,
      child: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.center,
        children: [
          // The ring behind the box rings out once per check.
          if (_ripples > 0 && !reduce)
            Positioned(
              left: -2,
              top: -2,
              right: -2,
              bottom: -2,
              child: IgnorePointer(
                child: MicroTween(
                  restartKey: _ripples,
                  from: 0,
                  target: 1,
                  motion: _ripple,
                  animateOnMount: true,
                  builder: (context, p) => Opacity(
                    opacity: (0.5 * (1 - p)).clamp(0.0, 1.0),
                    child: Transform.scale(
                      scale: 1 + p,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(color: colors.primary, width: 2),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          // The ring: border-2, muted when empty and primary when checked.
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: checked
                      ? colors.primary
                      : colors.mutedForeground.withValues(alpha: 0.5),
                  width: 2,
                ),
              ),
            ),
          ),
          // The fill pops in from the centre and shrinks away on undo.
          Positioned(
            left: -2,
            top: -2,
            right: -2,
            bottom: -2,
            child: MicroTween(
              target: checked ? 1 : 0,
              motion: checked ? _fillSpring : _fillOut,
              delay: checked ? Duration.zero : const Duration(milliseconds: 80),
              reduce: reduce,
              builder: (context, scale) => MicroTween(
                target: checked ? 1 : 0,
                motion: checked
                    ? const CurvedMotion(
                        Duration(milliseconds: 80),
                        beuiEaseOut,
                      )
                    : _fillOut,
                delay: checked
                    ? Duration.zero
                    : const Duration(milliseconds: 80),
                reduce: reduce,
                builder: (context, opacity) => Opacity(
                  opacity: reduce ? opacity : opacity.clamp(0.0, 1.0),
                  child: Transform.scale(
                    scale: reduce ? 1 : scale,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: colors.primary,
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          // The check mark: it scales up as it draws in.
          MicroTween(
            target: reduce || checked ? 1 : 0.4,
            motion: checked && !reduce ? _markSpring : _markOut,
            delay: checked && !reduce
                ? const Duration(milliseconds: 60)
                : const Duration(milliseconds: 40),
            reduce: reduce,
            builder: (context, scale) => Transform.scale(
              scale: scale,
              child: SizedBox.square(
                dimension: 14,
                child: MicroTween(
                  target: checked ? 1 : 0,
                  motion: checked ? _markIn : _markOut,
                  delay: checked
                      ? const Duration(milliseconds: 60)
                      : const Duration(milliseconds: 40),
                  reduce: reduce,
                  builder: (context, draw) => Opacity(
                    opacity: draw.clamp(0.0, 1.0),
                    child: MicroGlyph(
                      paths: [_checkPath],
                      strokeColor: colors.primaryForeground,
                      strokeWidth: 3,
                      progress: [draw],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );

    final focusable = BeuiFocusRing(
      focused: _focused,
      borderRadius: BorderRadius.circular(999),
      child: box,
    );

    return SingleMotionBuilder(
      value: _pressing && !reduce ? 0.9 : 1,
      motion: beuiSpringPress,
      builder: (context, scale, child) =>
          Transform.scale(scale: scale, child: child),
      child: focusable,
    );
  }
}

/// The text and its strike, laid over each other. The strike wipes in from the
/// left, then its path morphs from wavy to flat.
class _StrikeText extends StatelessWidget {
  const _StrikeText({
    required this.checked,
    required this.reduce,
    required this.color,
    required this.child,
  });

  final bool checked;
  final bool reduce;
  final Color color;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final text = child ?? const SizedBox.shrink();
    return Stack(
      clipBehavior: Clip.none,
      children: [
        text,
        // Half a pixel below the middle of the line, whatever the text size.
        Positioned.fill(
          top: 1,
          child: Center(
            child: SizedBox(
              height: 6,
              width: double.infinity,
              child: IgnorePointer(
                child: MicroTween(
                  target: checked ? 1 : 0,
                  motion: checked ? _strikeIn : _strikeOut,
                  delay: checked ? _dimDelay : Duration.zero,
                  reduce: reduce,
                  builder: (context, wipe) => MicroTween(
                    target: checked ? 1 : 0,
                    motion: checked ? _strikeOpacityIn : _strikeOpacityOut,
                    delay: checked
                        ? _dimDelay
                        : const Duration(milliseconds: 120),
                    reduce: reduce,
                    builder: (context, opacity) => Opacity(
                      opacity: opacity.clamp(0.0, 1.0),
                      child: MicroTween(
                        target: reduce || checked ? 1 : 0,
                        motion: checked && !reduce
                            ? _straighten
                            : const CurvedMotion(Duration.zero, beuiEaseOut),
                        delay: checked && !reduce
                            ? const Duration(milliseconds: 420)
                            : const Duration(milliseconds: 200),
                        reduce: reduce,
                        builder: (context, morph) => CustomPaint(
                          painter: _StrikePainter(
                            morph: morph,
                            color: color,
                            wipe: wipe.clamp(0.0, 1.0),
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
      ],
    );
  }
}
