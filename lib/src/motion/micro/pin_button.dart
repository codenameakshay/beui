import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../../locale/beui_locale.dart';
import '../../sound/sound_provider.dart';
import '../../sound/sounds.dart';
import '../../theme/beui_colors.dart';
import '../../tokens/motion.dart';
import '../_engine.dart';
import '../_svg_path.dart';
import '../text_morph.dart';
import '../tooltip.dart';
import '_micro_button.dart';

/// English strings for [BeuiPinButton]. Override per instance with `labels`, or
/// app-wide with `BeuiLocaleProvider` under the `PinButton` namespace.
const beuiPinButtonMessages = <String, String>{
  'pin': 'Pin',
  'pinned': 'Pinned',
  'pinName': 'Pin {name}',
};

// How high the pin lifts (px) and how far it leans (deg) before it drops, and
// how high and far it pops when pulled out.
const _lift = -7.0;
const _lean = -22.0;
const _pop = -6.0;
const _popLean = 18.0;

// The wind-up before the drop: quick, so the press still feels instant.
const _windUp = CurvedMotion(Duration(milliseconds: 120), beuiEaseOut);
// The drop lands on an underdamped spring so the pin bounces as it seats.
const _land = SpringMotion(
  SpringDescription(mass: 0.6, stiffness: 640, damping: 12),
);
const _shadowUp = CurvedMotion(Duration(milliseconds: 120), beuiEaseOut);
const _shadowLand = CurvedMotion(Duration(milliseconds: 140), beuiEaseOut);
const _shadowOut = CurvedMotion(Duration(milliseconds: 300), beuiEaseOut);
// The shadow shrinks away as the pin yanks up, over the pop's 240ms.
const _shadowFadeOut = CurvedMotion(Duration(milliseconds: 240), beuiEaseOut);
const _ring = CurvedMotion(Duration(milliseconds: 400), beuiEaseOut);
const _fillIn = CurvedMotion(Duration(milliseconds: 200), beuiEaseOut);
const _drain = CurvedMotion(Duration(milliseconds: 120), beuiEaseOut);
// Pulling out is one quicker pop and back, with no bounce, in two segments.
const _unpinOut = CurvedMotion(Duration(milliseconds: 96), beuiEaseOut);
const _unpinBack = CurvedMotion(Duration(milliseconds: 144), beuiEaseOut);

/// Lucide `pin`, exact: the stem and the body.
final _stemPath = beuiSvgPath('M12 17v5');
final _bodyPath = beuiSvgPath(
  'M9 10.76a2 2 0 0 1-1.11 1.79l-1.78.9A2 2 0 0 0 5 15.24V16a1 1 0 0 0 1 1h12a1 1 0 0 0 1-1v-.76a2 2 0 0 0-1.11-1.79l-1.78-.9A2 2 0 0 1 15 10.76V7a1 1 0 0 1 1-1 2 2 0 0 0 0-4H8a2 2 0 0 0 0 4 1 1 0 0 1 1 1z',
);

/// The pin icon's tip, in the 16 px box: `transform-origin: 50% 92%`.
const _tip = Offset(8, 14.72);

/// Paints the pin, its shadow and its ring from the animation values.
class _PinPainter extends CustomPainter {
  _PinPainter({
    required this.headY,
    required this.headRot,
    required this.ringT,
    required this.ringOn,
    required this.shadowScale,
    required this.shadowOpacity,
    required this.fill,
    required this.ink,
    required this.primary,
    required Listenable listenable,
  }) : super(repaint: listenable);

  final double headY;
  final double headRot;
  final double ringT;
  final bool ringOn;
  final double shadowScale;
  final double shadowOpacity;
  final double fill;
  final Color ink;
  final Color primary;

  @override
  void paint(Canvas canvas, Size size) {
    // Shadow: small and faint while up, full as the pin lands, then gone.
    if (shadowOpacity > 0) {
      canvas.save();
      canvas.translate(8, 15.04);
      canvas.scale(shadowScale);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset.zero, width: 10, height: 4),
          const Radius.circular(2),
        ),
        Paint()
          ..color = ink.withValues(alpha: ink.a * shadowOpacity.clamp(0.0, 1.0))
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, beuiBlurSigma(1)),
      );
      canvas.restore();
    }

    // Ring: pulses out once from the tip as the pin lands.
    if (ringOn) {
      final scale = 0.4 + 2.2 * ringT;
      canvas.save();
      canvas.translate(_tip.dx, _tip.dy);
      canvas.scale(scale);
      canvas.drawCircle(
        Offset.zero,
        2.5,
        Paint()
          ..color = primary.withValues(
            alpha: (0.9 * (1 - ringT)).clamp(0.0, 1.0),
          )
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1,
      );
      canvas.restore();
    }

    // The head: the whole pin, leaning about its tip.
    canvas.save();
    canvas.translate(_tip.dx, _tip.dy + headY);
    canvas.rotate(headRot * math.pi / 180);
    canvas.translate(-_tip.dx, -_tip.dy);
    canvas.scale(16 / 24);
    final stroke = Paint()
      ..color = ink
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(_stemPath, stroke);
    canvas.drawPath(_bodyPath, stroke);
    // The filled head fades in over the outline.
    if (fill > 0) {
      final filled = Paint()
        ..color = ink.withValues(alpha: ink.a * fill.clamp(0.0, 1.0))
        ..style = PaintingStyle.fill;
      canvas.drawPath(_bodyPath, filled);
      canvas.drawPath(
        _stemPath,
        Paint()
          ..color = ink.withValues(alpha: ink.a * fill.clamp(0.0, 1.0))
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..strokeCap = StrokeCap.round,
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _PinPainter oldDelegate) =>
      oldDelegate.ink != ink ||
      oldDelegate.primary != primary ||
      oldDelegate.headY != headY ||
      oldDelegate.headRot != headRot ||
      oldDelegate.ringT != ringT ||
      oldDelegate.ringOn != ringOn ||
      oldDelegate.shadowScale != shadowScale ||
      oldDelegate.shadowOpacity != shadowOpacity ||
      oldDelegate.fill != fill;
}

/// A pin toggle. Pinning lifts the pin and leans it back, then drops it
/// straight into place with a small bounce while a ring pulses at its tip and
/// the head fills. Unpinning pops it up and back to the outline, faster, while
/// the label morphs between Pin and Pinned.
///
/// Controlled with [pinned] and [onPinnedChange], or uncontrolled with
/// [defaultPinned]. With [showLabel] false it is icon only, with a tooltip.
class BeuiPinButton extends StatefulWidget {
  /// Creates a pin toggle.
  const BeuiPinButton({
    this.pinned,
    this.defaultPinned = false,
    this.onPinnedChange,
    this.showLabel = true,
    this.name,
    this.labels,
    this.sound = false,
    this.disabled = false,
    super.key,
  });

  /// Whether the item is pinned, for controlled use. Null when uncontrolled.
  final bool? pinned;

  /// Whether it starts pinned when uncontrolled. Default: false.
  final bool defaultPinned;

  /// Called with the next state when the pin is toggled.
  final ValueChanged<bool>? onPinnedChange;

  /// Shows Pin or Pinned next to the icon. Icon only, with a tooltip, when
  /// false. Default: true.
  final bool showLabel;

  /// What is being pinned, for the accessible name ("Pin {name}").
  final String? name;

  /// Overrides for built-in strings, keyed as in `PinButton`.
  final Map<String, String>? labels;

  /// Plays a snap on pin and a soft lift on unpin. Off by default.
  final bool sound;

  /// Blocks input and dims the button. Default: false.
  final bool disabled;

  @override
  State<BeuiPinButton> createState() => _BeuiPinButtonState();
}

class _BeuiPinButtonState extends State<BeuiPinButton>
    with TickerProviderStateMixin {
  late bool _internal = widget.defaultPinned;
  bool _hovered = false;
  bool _reduce = false;
  // Bumped on every change, so a move that is overtaken stops driving the pin.
  int _token = 0;
  final List<Timer> _timers = [];

  // Created in initState: a controller first read in dispose would build a
  // ticker on an unmounted element.
  late final SingleMotionController _headY;
  late final SingleMotionController _headRot;
  late final SingleMotionController _ringT;
  late final SingleMotionController _shadowScale;
  late final SingleMotionController _shadowOpacity;
  late final SingleMotionController _fill;
  bool _ringOn = false;

  bool get _pinned => widget.pinned ?? _internal;

  @override
  void initState() {
    super.initState();
    _headY = SingleMotionController(
      motion: _windUp,
      vsync: this,
      initialValue: 0,
    );
    _headRot = SingleMotionController(
      motion: _windUp,
      vsync: this,
      initialValue: 0,
    );
    _ringT = SingleMotionController(
      motion: _ring,
      vsync: this,
      initialValue: 0,
    );
    _shadowScale = SingleMotionController(
      motion: _shadowUp,
      vsync: this,
      initialValue: 1,
    );
    _shadowOpacity = SingleMotionController(
      motion: _shadowUp,
      vsync: this,
      initialValue: 0,
    );
    _fill = SingleMotionController(
      motion: _fillIn,
      vsync: this,
      initialValue: _pinned ? 1 : 0,
    );
  }

  @override
  void didUpdateWidget(BeuiPinButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    final pinned = widget.pinned;
    if (pinned != null && pinned != oldWidget.pinned) {
      _react(pinned);
    }
  }

  @override
  void dispose() {
    _token++;
    for (final timer in _timers) {
      timer.cancel();
    }
    _headY.dispose();
    _headRot.dispose();
    _ringT.dispose();
    _shadowScale.dispose();
    _shadowOpacity.dispose();
    _fill.dispose();
    super.dispose();
  }

  /// Completes after [delay]; cancelled with the widget.
  Future<void> _sleep(Duration delay) {
    final done = Completer<void>();
    _timers.add(
      Timer(delay, () {
        if (!done.isCompleted) done.complete();
      }),
    );
    return done.future;
  }

  bool _alive(int token) => mounted && token == _token;

  /// Plays the pin or unpin move for [pinned]. Reduced motion jumps to rest.
  void _react(bool pinned) {
    final token = ++_token;
    if (_reduce) {
      _headY.value = 0;
      _headRot.value = 0;
      _ringOn = false;
      _shadowScale.value = 1;
      _shadowOpacity.value = 0;
      _fill.value = pinned ? 1 : 0;
      return;
    }
    if (pinned) {
      unawaited(
        _sleep(const Duration(milliseconds: 120)).then((_) {
          if (!_alive(token)) return;
          _fill.motion = _fillIn;
          unawaited(_fill.animateTo(1));
        }),
      );
      unawaited(_pinMove(token));
    } else {
      _fill.motion = _drain;
      unawaited(_fill.animateTo(0));
      unawaited(_unpinMove(token));
    }
  }

  Future<void> _pinMove(int token) async {
    // Shadow up, and the head winds up with it.
    _shadowScale.motion = _shadowUp;
    _shadowOpacity.motion = _shadowUp;
    unawaited(_shadowScale.animateTo(0.5));
    unawaited(_shadowOpacity.animateTo(0.25));
    _headY.motion = _windUp;
    _headRot.motion = _windUp;
    await Future.wait([_headY.animateTo(_lift), _headRot.animateTo(_lean)]);
    if (!_alive(token)) return;

    // The ring pulses from the tip after a short beat.
    unawaited(() async {
      await _sleep(const Duration(milliseconds: 60));
      if (!_alive(token)) return;
      _ringOn = true;
      _ringT.value = 0;
      _ringT.motion = _ring;
      await _ringT.animateTo(1);
      if (_alive(token)) {
        _ringOn = false;
        setState(() {});
      }
    }());

    // The shadow settles under the tip, then fades.
    unawaited(() async {
      _shadowScale.motion = _shadowLand;
      _shadowOpacity.motion = _shadowLand;
      await Future.wait([
        _shadowScale.animateTo(1),
        _shadowOpacity.animateTo(0.6),
      ]);
      if (!_alive(token)) return;
      _shadowOpacity.motion = _shadowOut;
      await _sleep(const Duration(milliseconds: 120));
      if (_alive(token)) unawaited(_shadowOpacity.animateTo(0));
    }());

    // The drop: a spring back to rest, bouncing as it seats.
    _headY.motion = _land;
    _headRot.motion = _land;
    await Future.wait([_headY.animateTo(0), _headRot.animateTo(0)]);
  }

  Future<void> _unpinMove(int token) async {
    _ringOn = false;
    // Shadow shrinks away as the pin yanks up.
    _shadowScale.value = 1;
    _shadowOpacity.value = 0.5;
    _shadowScale.motion = _shadowFadeOut;
    _shadowOpacity.motion = _shadowFadeOut;
    unawaited(_shadowScale.animateTo(0.4));
    unawaited(_shadowOpacity.animateTo(0));
    // Pop up, then back to rest.
    _headY.value = 0;
    _headRot.value = 0;
    _headY.motion = _unpinOut;
    _headRot.motion = _unpinOut;
    await Future.wait([_headY.animateTo(_pop), _headRot.animateTo(_popLean)]);
    if (!_alive(token)) return;
    _headY.motion = _unpinBack;
    _headRot.motion = _unpinBack;
    await Future.wait([_headY.animateTo(0), _headRot.animateTo(0)]);
  }

  void _toggle() {
    if (widget.disabled) return;
    final next = !_pinned;
    beuiPlaySound(
      context,
      next ? BeuiSounds.snap : BeuiSounds.lift,
      enabled: widget.sound,
    );
    if (widget.pinned == null) {
      setState(() => _internal = next);
      _react(next);
    }
    widget.onPinnedChange?.call(next);
  }

  @override
  Widget build(BuildContext context) {
    final t = BeuiTranslator.of(
      context,
      'PinButton',
      beuiPinButtonMessages,
      widget.labels,
    );
    _reduce = MediaQuery.disableAnimationsOf(context);
    final colors = BeuiColors.resolve(context);
    final pinned = _pinned;
    final name = widget.name;
    final label = name != null ? t('pinName', {'name': name}) : t('pin');
    final ink = pinned
        ? colors.primary
        : (_hovered ? colors.foreground : colors.mutedForeground);
    final showLabel = widget.showLabel;

    final icon = SizedBox.square(
      dimension: 16,
      child: AnimatedBuilder(
        animation: Listenable.merge([
          _headY,
          _headRot,
          _ringT,
          _shadowScale,
          _shadowOpacity,
          _fill,
        ]),
        builder: (context, _) => CustomPaint(
          painter: _PinPainter(
            headY: _headY.value,
            headRot: _headRot.value,
            ringT: _ringT.value,
            ringOn: _ringOn,
            shadowScale: _shadowScale.value,
            shadowOpacity: _shadowOpacity.value,
            fill: _fill.value,
            ink: ink,
            primary: colors.primary,
            listenable: _fill,
          ),
        ),
      ),
    );

    final button = MicroPressable(
      label: label,
      toggled: pinned,
      enabled: !widget.disabled,
      pressScale: 0.95,
      borderRadius: BorderRadius.circular(999),
      onHoverChanged: (value) => setState(() => _hovered = value),
      onActivate: _toggle,
      child: Container(
        height: 32,
        width: showLabel ? null : 32,
        padding: showLabel
            ? const EdgeInsets.only(left: 10, right: 8)
            : EdgeInsets.zero,
        decoration: BoxDecoration(
          color: pinned
              ? colors.primary.withValues(alpha: 0.1)
              : (_hovered ? colors.muted.withValues(alpha: 0.6) : null),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: pinned
                ? colors.primary.withValues(alpha: 0.3)
                : colors.border,
          ),
        ),
        child: DefaultTextStyle.merge(
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w500,
            color: ink,
          ),
          child: Row(
            // No alignment on the pill, which would stretch it to its parent.
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              icon,
              if (showLabel)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: BeuiTextMorph(pinned ? t('pinned') : t('pin')),
                ),
            ],
          ),
        ),
      ),
    );

    if (showLabel) return button;
    return BeuiTooltip(
      content: Text(label),
      side: BeuiTooltipSide.top,
      child: button,
    );
  }
}
