import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';

import '../../locale/beui_locale.dart';
import '../../sound/sound_provider.dart';
import '../../sound/sounds.dart';
import '../../theme/beui_colors.dart';
import '../../tokens/motion.dart';
import '../_engine.dart';
import '../_svg_path.dart';
import '../digit_swap.dart';
import '_micro_button.dart';

/// English strings for [BeuiClapButton]. Override per instance with `labels`, or
/// app-wide with `BeuiLocaleProvider` under the `ClapButton` namespace.
const beuiClapButtonMessages = <String, String>{
  'label': 'Clap, {count} claps',
  'labelMax': 'Clap, {count} claps, limit reached',
  'streak': '+{count}',
  'max': '{max} max',
};

// The streak bubble stays up this long after the last clap, in ms.
const _streakIdleMs = 1000;
// Holding the button starts auto-clapping after this delay, then claps at a
// steady rate, in ms. Long enough that a slow tap never repeats.
const _holdDelayMs = 380;
const _holdRateMs = 120;

// Five short lines fanning upward from the top of the hands, in degrees from
// straight up.
const _rayAngles = [-64.0, -32.0, 0.0, 32.0, 64.0];

// The swing, the close and the shake, as the source's SMACK, SWING, CLOSE and
// SHAKE values.
const _swing = 14.0;
const _close = 1.8;
const _shakeX = [0.0, -2.5, 2.5, -1.5, 1.5, 0.0];

/// Lucide `hand`, four paths, exact.
final List<Path> _handPaths = [
  beuiSvgPath('M18 11V6a2 2 0 0 0-2-2a2 2 0 0 0-2 2'),
  beuiSvgPath('M14 10V4a2 2 0 0 0-2-2a2 2 0 0 0-2 2v2'),
  beuiSvgPath('M10 10.5V6a2 2 0 0 0-2-2a2 2 0 0 0-2 2v8'),
  beuiSvgPath(
    'M18 8a2 2 0 1 1 4 0v6a8 8 0 0 1-8 8h-2c-2.8 0-4.5-.86-5.99-2.34l-3.6-3.6a2 2 0 0 1 2.83-2.82L7 15',
  ),
];

const _bubbleSpring = SpringMotion(
  SpringDescription(mass: 0.6, stiffness: 520, damping: 15),
);
const _bubbleOut = CurvedMotion(Duration(milliseconds: 160), beuiEaseOut);
const _bubbleIn = CurvedMotion(Duration(milliseconds: 240), beuiEaseOut);
const _kickCurve = [beuiEaseOut];

/// A clap button with a count. Each tap pops the hands, fans out a small burst
/// of lines and floats a `+N` bubble showing this streak's claps, while the
/// total rolls up. Holding the button claps at a steady rate. At the cap the
/// hands shake instead and the bubble shows the cap.
///
/// Controlled with [count] and [claps], or uncontrolled with [defaultCount]
/// and [defaultClaps].
class BeuiClapButton extends StatefulWidget {
  /// Creates a clap button.
  const BeuiClapButton({
    this.count,
    this.defaultCount = 0,
    this.onCountChange,
    this.claps,
    this.defaultClaps = 0,
    this.onClapsChange,
    this.maxClaps = 50,
    this.labels,
    this.sound = false,
    this.disabled = false,
    super.key,
  });

  /// Total claps from everyone, including the viewer's, for controlled use.
  final int? count;

  /// Total claps it starts with when uncontrolled. Default: 0.
  final int defaultCount;

  /// Called with the new total after each clap.
  final ValueChanged<int>? onCountChange;

  /// Claps from this viewer, for controlled use.
  final int? claps;

  /// Claps from this viewer it starts with when uncontrolled. Default: 0.
  final int defaultClaps;

  /// Called with the viewer's new clap count after each clap.
  final ValueChanged<int>? onClapsChange;

  /// The most claps one viewer can give. At the cap a press shakes the hands
  /// instead. Default: 50.
  final int maxClaps;

  /// Overrides for built-in strings: `label`, `labelMax`, `streak` and `max`.
  final Map<String, String>? labels;

  /// Plays a pop per clap, rising with the streak, and a low tap at the cap.
  /// Off by default.
  final bool sound;

  /// Blocks input and dims the button. Default: false.
  final bool disabled;

  @override
  State<BeuiClapButton> createState() => _BeuiClapButtonState();
}

class _BeuiClapButtonState extends State<BeuiClapButton>
    with TickerProviderStateMixin {
  late int _count;
  late int _claps;
  int _streak = 0;
  bool _hovered = false;
  bool _reduce = false;
  bool _held = false;
  Timer? _idle;
  Timer? _holdTimer;
  Timer? _holdLoop;

  // Each clap restarts these; they start finished, so nothing shows at rest.
  late final AnimationController _pop;
  late final AnimationController _smack;
  late final AnimationController _shake;
  late final AnimationController _rays;
  late final AnimationController _kick;

  // The bubble: its rise, its scale, its fade. A bubble that has left is
  // gone once its fade has finished.
  late final SingleMotionController _bubbleY;
  late final SingleMotionController _bubbleScale;
  late final SingleMotionController _bubbleFade;
  bool _bubbleShown = false;
  bool _bubbleLeaving = false;
  _Bubble? _bubble;
  Offset? _downAt;

  @override
  void initState() {
    super.initState();
    _count = widget.count ?? widget.defaultCount;
    _claps = widget.claps ?? widget.defaultClaps;
    _pop = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 260),
      value: 1,
    );
    _smack = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 240),
      value: 1,
    );
    _shake = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 320),
      value: 1,
    );
    _rays = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 360),
      value: 1,
    );
    _kick = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 220),
      value: 1,
    );
    _bubbleY = SingleMotionController(
      motion: _bubbleSpring,
      vsync: this,
      initialValue: 0,
    );
    _bubbleScale = SingleMotionController(
      motion: _bubbleSpring,
      vsync: this,
      initialValue: 1,
    );
    _bubbleFade = SingleMotionController(
      motion: _bubbleIn,
      vsync: this,
      initialValue: 0,
    );
  }

  @override
  void didUpdateWidget(BeuiClapButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.count != null) _count = widget.count!;
    if (widget.claps != null) _claps = widget.claps!;
    if (widget.disabled && !oldWidget.disabled) _stopHold();
  }

  @override
  void dispose() {
    _idle?.cancel();
    _stopHold();
    _pop.dispose();
    _smack.dispose();
    _shake.dispose();
    _rays.dispose();
    _kick.dispose();
    _bubbleY.dispose();
    _bubbleScale.dispose();
    _bubbleFade.dispose();
    super.dispose();
  }

  void _stopHold() {
    _holdTimer?.cancel();
    _holdLoop?.cancel();
    _holdTimer = null;
    _holdLoop = null;
  }

  void _showBubble(_Bubble value) {
    if (!_bubbleShown) {
      _bubbleShown = true;
      // Reduced motion only fades it.
      _bubbleY.value = _reduce ? 0 : 8;
      _bubbleScale.value = _reduce ? 1 : 0.6;
      _bubbleFade.value = 0;
      _raiseBubble();
    } else if (_bubbleLeaving) {
      // Caught on its way out: it comes back from where it is.
      _raiseBubble();
    }
    _bubble = value;
  }

  void _raiseBubble() {
    _bubbleLeaving = false;
    _bubbleY.motion = _bubbleSpring;
    _bubbleScale.motion = _bubbleSpring;
    _bubbleFade.motion = _bubbleIn;
    _bubbleY.animateTo(0);
    _bubbleScale.animateTo(1);
    _bubbleFade.animateTo(1);
  }

  void _hideBubble() {
    if (!_bubbleShown) return;
    _bubbleLeaving = true;
    _bubbleY.motion = _bubbleOut;
    _bubbleFade.motion = _bubbleOut;
    unawaited(
      _bubbleFade.animateTo(0).then((_) {
        if (mounted && _bubbleLeaving) {
          setState(() => _bubbleShown = false);
        }
      }, onError: (_) {}),
    );
    if (!_reduce) _bubbleY.animateTo(-6);
  }

  void _clap() {
    _idle?.cancel();
    _idle = Timer(const Duration(milliseconds: _streakIdleMs), () {
      if (!mounted) return;
      _streak = 0;
      _hideBubble();
    });

    if (_claps >= widget.maxClaps) {
      _stopHold();
      _showBubble(const _Bubble.max());
      if (widget.sound) {
        beuiPlaySound(context, BeuiSounds.tap, enabled: true, pitch: 0.7);
      }
      if (!_reduce) _shake.forward(from: 0);
      setState(() {});
      return;
    }

    final nextClaps = _claps + 1;
    final nextCount = _count + 1;
    _streak += 1;
    final wasShown = _bubbleShown;
    _showBubble(_Bubble.streak(_streak));
    if (!_reduce) {
      _pop.forward(from: 0);
      _smack.forward(from: 0);
      _rays.forward(from: 0);
      // A kick on the bubble already up; a new bubble springs in on its own.
      if (_streak > 1 && wasShown) _kick.forward(from: 0);
    }
    if (widget.sound) {
      beuiPlaySound(
        context,
        BeuiSounds.pop,
        enabled: true,
        pitch: 1 + math.min(_streak, 12) * 0.025,
      );
    }
    _claps = nextClaps;
    _count = nextCount;
    setState(() {});
    widget.onClapsChange?.call(nextClaps);
    widget.onCountChange?.call(nextCount);
  }

  void _onPointerDown(PointerDownEvent event) {
    if (widget.disabled) return;
    // Only the primary button starts a hold; a mouse's other buttons are ignored.
    if (event.kind == PointerDeviceKind.mouse &&
        event.buttons != kPrimaryButton) {
      return;
    }
    _held = false;
    _downAt = event.position;
    _stopHold();
    _holdTimer = Timer(const Duration(milliseconds: _holdDelayMs), () {
      _held = true;
      _clap();
      if (!mounted) return;
      _holdLoop = Timer.periodic(
        const Duration(milliseconds: _holdRateMs),
        (_) => _clap(),
      );
    });
  }

  /// A finger that moves away is scrolling the page, not holding the button. A
  /// browser cancels the pointer then; here the moves keep coming.
  void _onPointerMove(PointerMoveEvent event) {
    final from = _downAt;
    if (from == null || event.kind == PointerDeviceKind.mouse) return;
    if ((event.position - from).distance > kTouchSlop) _stopHold();
  }

  void _onActivate() {
    if (_held) {
      _held = false;
      return;
    }
    _clap();
  }

  @override
  Widget build(BuildContext context) {
    final t = BeuiTranslator.of(
      context,
      'ClapButton',
      beuiClapButtonMessages,
      widget.labels,
    );
    _reduce = MediaQuery.disableAnimationsOf(context);
    // Every clap rebuilds, so an owner that refused it is heard here.
    _count = widget.count ?? _count;
    _claps = widget.claps ?? _claps;
    final colors = BeuiColors.resolve(context);
    final maxed = _claps >= widget.maxClaps;
    final formatted = t.formatNumber?.call(_count) ?? '$_count';
    final active = _claps > 0;
    final ink = active
        ? colors.primary
        : (_hovered ? colors.foreground : colors.mutedForeground);

    final button = MouseRegion(
      onExit: (_) => _stopHold(),
      child: Listener(
        onPointerDown: _onPointerDown,
        onPointerMove: _onPointerMove,
        onPointerUp: (_) => _stopHold(),
        onPointerCancel: (_) => _stopHold(),
        child: MicroPressable(
          label: maxed
              ? t('labelMax', {'count': formatted})
              : t('label', {'count': formatted}),
          enabled: !widget.disabled,
          borderRadius: BorderRadius.circular(999),
          pressScale: 0.95,
          onHoverChanged: (value) => setState(() => _hovered = value),
          onActivate: _onActivate,
          child: Container(
            height: 36,
            padding: const EdgeInsets.only(left: 12, right: 14),
            decoration: BoxDecoration(
              color: active
                  ? colors.primary.withValues(alpha: 0.1)
                  : (_hovered ? colors.muted.withValues(alpha: 0.6) : null),
              borderRadius: BorderRadius.circular(999),
              border: Border.all(
                color: active
                    ? colors.primary.withValues(alpha: 0.3)
                    : colors.border,
              ),
            ),
            child: DefaultTextStyle.merge(
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w500,
                color: ink,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox.square(
                    dimension: 16,
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        CustomPaint(
                          painter: _RaysPainter(_rays, colors.primary),
                        ),
                        CustomPaint(
                          painter: _HandsPainter(
                            pop: _pop,
                            smack: _smack,
                            shake: _shake,
                            ink: ink,
                            filled: active,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 6),
                  BeuiDigitSwap(value: formatted),
                ],
              ),
            ),
          ),
        ),
      ),
    );

    return Stack(
      clipBehavior: Clip.none,
      children: [
        button,
        Positioned(
          left: 0,
          right: 0,
          bottom: 44,
          height: 28,
          child: IgnorePointer(
            // As wide as its text, which can be more than the button.
            child: OverflowBox(
              minWidth: 0,
              maxWidth: double.infinity,
              child: AnimatedBuilder(
                animation: Listenable.merge([
                  _bubbleY,
                  _bubbleScale,
                  _bubbleFade,
                  _kick,
                ]),
                builder: (context, _) => _bubbleShown
                    ? _bubbleView(colors, t)
                    : const SizedBox.shrink(),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _bubbleView(BeuiColors colors, BeuiTranslator t) {
    final bubble = _bubble;
    final text = bubble == null
        ? ''
        : bubble.max
        ? t('max', {
            'max': t.formatNumber?.call(widget.maxClaps) ?? widget.maxClaps,
          })
        : t('streak', {
            'count': t.formatNumber?.call(bubble.value) ?? bubble.value,
          });
    final kick = _kick.value;
    final chip = Stack(
      clipBehavior: Clip.none,
      children: [
        Container(
          height: 28,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            color: colors.primary,
            borderRadius: BorderRadius.circular(999),
          ),
          // A width factor, not an alignment, which would stretch the chip.
          child: Center(
            widthFactor: 1,
            child: DefaultTextStyle.merge(
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                letterSpacing: -0.325,
                color: colors.primaryForeground,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
              child: ExcludeSemantics(child: BeuiDigitSwap(value: text)),
            ),
          ),
        ),
        // A small tail pointing at the button, so it reads as the button
        // speaking rather than a loose chip.
        Positioned(
          left: 0,
          right: 0,
          bottom: -3,
          child: Center(
            child: Transform.rotate(
              angle: math.pi / 4,
              child: SizedBox.square(
                dimension: 8,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: colors.primary,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
    return Transform.translate(
      offset: Offset(0, _bubbleY.value),
      child: Opacity(
        opacity: _bubbleFade.value.clamp(0.0, 1.0),
        child: Transform.scale(
          scale: _bubbleScale.value,
          alignment: Alignment.bottomCenter,
          child: Transform.translate(
            offset: Offset(
              0,
              microKeyframe(
                kick,
                [0, -4, 0],
                times: const [0, 0.35, 1],
                curves: _kickCurve,
              ),
            ),
            child: Transform.scale(
              scale: microKeyframe(
                kick,
                [1, 1.1, 1],
                times: const [0, 0.35, 1],
                curves: _kickCurve,
              ),
              alignment: Alignment.bottomCenter,
              child: chip,
            ),
          ),
        ),
      ),
    );
  }
}

/// The text in the streak bubble: a count, or the cap.
class _Bubble {
  const _Bubble.streak(this.value) : max = false;
  const _Bubble.max() : value = 0, max = true;

  final int value;
  final bool max;
}

/// The lines fanning out from the hands on each clap.
class _RaysPainter extends CustomPainter {
  _RaysPainter(this.progress, this.color) : super(repaint: progress);

  final Animation<double> progress;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final t = progress.value;
    if (t >= 1) return;
    final lift = beuiEaseOut.transform(t);
    final opacity = microKeyframe(t, [0, 1, 0], curves: const [beuiEaseOut]);
    final paint = Paint()..color = color.withValues(alpha: opacity);
    for (final angle in _rayAngles) {
      canvas.save();
      // The container is centred on the hands; each ray is a rotated line
      // that rises out along its own direction.
      canvas.translate(8, 8);
      canvas.rotate(angle * math.pi / 180);
      canvas.translate(0, -9 - 6 * lift);
      canvas.scale(1, 0.4 + 0.6 * lift);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset.zero, width: 1.5, height: 5),
          const Radius.circular(0.75),
        ),
        paint,
      );
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant _RaysPainter oldDelegate) =>
      oldDelegate.color != color;
}

/// The two clapping hands, each swinging about its wrist, and the whole pair
/// popping and shaking as one.
class _HandsPainter extends CustomPainter {
  _HandsPainter({
    required this.pop,
    required this.smack,
    required this.shake,
    required this.ink,
    required this.filled,
  }) : super(repaint: Listenable.merge([pop, smack, shake]));

  final Animation<double> pop;
  final Animation<double> smack;
  final Animation<double> shake;
  final Color ink;
  final bool filled;

  @override
  void paint(Canvas canvas, Size size) {
    final popT = pop.value;
    final scale = microKeyframe(popT, [1, 1.14, 1], curves: _kickCurve);
    final rotation = microKeyframe(popT, [0, -6, 0], curves: _kickCurve);
    final shakeX = microKeyframe(shake.value, _shakeX, curves: _kickCurve);

    canvas.translate(8 + shakeX, 8);
    canvas.rotate(rotation * math.pi / 180);
    canvas.scale(scale);
    canvas.translate(-8, -8);

    final smackT = smack.value;
    final swing = microKeyframe(
      smackT,
      [0, _swing, 0],
      times: const [0, 0.3, 1],
      curves: _kickCurve,
    );
    final close = microKeyframe(
      smackT,
      [0, _close, 0],
      times: const [0, 0.3, 1],
      curves: _kickCurve,
    );

    // Left hand: wrist at 30% 100% of the box, icon centre at (3, 9), tilted
    // -18 degrees.
    canvas.save();
    canvas.translate(4.8, 16);
    canvas.translate(close, 0);
    canvas.rotate(swing * math.pi / 180);
    canvas.translate(-4.8, -16);
    _drawHand(canvas, const Offset(3, 9), -18, mirrored: false);
    canvas.restore();

    // Right hand: wrist at 70% 100%, icon centre at (13, 9), tilted +18 and
    // mirrored, as `rotate-[18deg] -scale-x-100`.
    canvas.save();
    canvas.translate(11.2, 16);
    canvas.translate(-close, 0);
    canvas.rotate(-swing * math.pi / 180);
    canvas.translate(-11.2, -16);
    _drawHand(canvas, const Offset(13, 9), 18, mirrored: true);
    canvas.restore();
  }

  void _drawHand(
    Canvas canvas,
    Offset centre,
    double degrees, {
    required bool mirrored,
  }) {
    canvas.save();
    canvas.translate(centre.dx, centre.dy);
    canvas.rotate(degrees * math.pi / 180);
    if (mirrored) canvas.scale(-1, 1);
    // The 14px icon: the 24-unit glyph's centre lands on [centre].
    canvas.translate(-7, -7);
    canvas.scale(14 / 24);
    if (filled) {
      final fill = Paint()
        ..color = ink.withValues(alpha: 0.2)
        ..style = PaintingStyle.fill;
      for (final path in _handPaths) {
        canvas.drawPath(path, fill);
      }
    }
    final stroke = Paint()
      ..color = ink
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    for (final path in _handPaths) {
      canvas.drawPath(path, stroke);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _HandsPainter oldDelegate) =>
      oldDelegate.ink != ink || oldDelegate.filled != filled;
}
