import 'package:flutter/widgets.dart';

import '../../locale/beui_locale.dart';
import '../../sound/sound_provider.dart';
import '../../sound/sounds.dart';
import '../../theme/beui_colors.dart';
import '../../tokens/motion.dart';
import '../_engine.dart';
import '../_svg_path.dart';
import '_feedback_button.dart';

/// English strings for [BeuiMuteToggle]. Override per instance with `labels`, or
/// app-wide with `BeuiLocaleProvider` under the `MuteToggle` namespace.
const beuiMuteToggleMessages = <String, String>{'mute': 'Mute'};

// One wave waits for the next, so sound reads as draining into the speaker
// (outer first) or spreading out of it (inner first).
const _staggerMs = 70;
// The slash cuts once the waves have gone, and lifts before they return.
const _cutDelayMs = 120;
const _foldMs = 160;
const _cutMs = 220;
const _pumpMs = 340;
const _pumpBackMs = 300;
const _pumpPeakScale = 1.14;
const _pumpBackX = -1.5;
const _changeMs = 460;
const _rippleMs = 600;
const _rippleDelayMs = 200;

// The waves' rest, in the source's units: spread out, or folded into the
// speaker. Their scale origin is the left edge of each wave.
const _waveOpen = 1.0;
const _waveFolded = 0.3;
const _innerOrigin = Offset(15.5, 12);
const _outerOrigin = Offset(18.5, 12);
// The speaker pumps from its right edge.
const _speakerOrigin = Offset(11, 12);

const _speaker = 'M11 5L6 9H3v6h3l5 4V5z';
const _inner = 'M15.5 8.5a5 5 0 0 1 0 7';
const _outer = 'M18.5 5.5a9.5 9.5 0 0 1 0 13';
const _slash = 'M3 3l18 18';

/// A mute toggle. Muting recoils the speaker, folds the waves back into it from
/// the outside in, then cuts a slash through it, leaving a clean gap. Unmuting
/// lifts the slash, the speaker pumps, the waves spring back out from the
/// inside, and a pulse ripples past them.
///
/// Give [muted] to control it, and [onMutedChange] to hear each press. Leave it
/// null and the widget keeps its own state, from [defaultMuted].
///
/// Reduced motion keeps the slash and the waves at their end states, with no
/// movement, pump or pulse.
class BeuiMuteToggle extends StatefulWidget {
  /// Creates a mute toggle.
  const BeuiMuteToggle({
    this.muted,
    this.defaultMuted = false,
    this.onMutedChange,
    this.labels,
    this.sound = false,
    this.enabled = true,
    super.key,
  });

  /// Whether sound is muted, for controlled use. Null when uncontrolled.
  final bool? muted;

  /// Whether it starts muted when uncontrolled. Default: false.
  final bool defaultMuted;

  /// Called with the new muted state when the button is pressed.
  final ValueChanged<bool>? onMutedChange;

  /// Overrides for any built-in string, for example translations. Key: `mute`.
  final Map<String, String>? labels;

  /// Plays a falling snap on mute and a rising one on unmute. Off by default. A
  /// `BeuiSoundProvider` can mute it app-wide.
  final bool sound;

  /// Whether the toggle takes input.
  final bool enabled;

  @override
  State<BeuiMuteToggle> createState() => _BeuiMuteToggleState();
}

class _BeuiMuteToggleState extends State<BeuiMuteToggle>
    with TickerProviderStateMixin {
  // Built here, at mount, so disposing before any press is safe.
  late final AnimationController _change;
  late final AnimationController _ripple;
  late bool _internal;
  late bool _seen;

  @override
  void initState() {
    super.initState();
    // The speaker pump and the slash run over one change. It starts done, so
    // the first state shows without moving.
    _change = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: _changeMs),
      value: 1,
    );
    // The pulse that ripples past the outer wave on unmute.
    _ripple = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: _rippleDelayMs + _rippleMs),
    );
    _internal = widget.defaultMuted;
    _seen = _muted;
  }

  bool get _muted => widget.muted ?? _internal;

  @override
  void didUpdateWidget(BeuiMuteToggle oldWidget) {
    super.didUpdateWidget(oldWidget);
    _react();
  }

  @override
  void dispose() {
    _change.dispose();
    _ripple.dispose();
    super.dispose();
  }

  /// Plays each change once, whoever made it.
  void _react() {
    if (_muted == _seen) return;
    _seen = _muted;
    final reduce = MediaQuery.disableAnimationsOf(context);
    if (reduce) {
      _change.value = 1;
      return;
    }
    _change.forward(from: 0);
    if (!_muted) _ripple.forward(from: 0);
  }

  void _onPressed() {
    if (!widget.enabled) return;
    final next = !_muted;
    beuiPlaySound(
      context,
      next ? BeuiSounds.toggleOff : BeuiSounds.toggleOn,
      enabled: widget.sound,
    );
    if (widget.muted == null) setState(() => _internal = next);
    widget.onMutedChange?.call(next);
    _react();
  }

  @override
  Widget build(BuildContext context) {
    final t = BeuiTranslator.of(
      context,
      'MuteToggle',
      beuiMuteToggleMessages,
      widget.labels,
    );
    final colors = BeuiColors.resolve(context);
    final reduce = MediaQuery.disableAnimationsOf(context);
    final muted = _muted;

    return FeedbackButtonShell(
      label: t('mute'),
      enabled: widget.enabled,
      toggled: muted,
      onActivate: _onPressed,
      pressScale: 0.92,
      focusRadius: BorderRadius.circular(999),
      builder: (context, state) {
        return Container(
          width: 40,
          height: 40,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: state.hovered
                ? colors.muted.withValues(alpha: 0.60)
                : const Color(0x00000000),
            border: Border.all(color: colors.border),
            borderRadius: BorderRadius.circular(999),
          ),
          child: _MuteGlyph(
            color: muted ? colors.mutedForeground : colors.foreground,
            muted: muted,
            reduce: reduce,
            change: _change,
            ripple: _ripple,
          ),
        );
      },
    );
  }
}

/// The glyph: the speaker, its two waves, and the slash that cuts the gap.
///
/// The waves each run their own motion, as the source does: a spring out on
/// unmute, an ease-in fold on mute, each after its own delay. The speaker pump,
/// the slash and the ripple are tweens over the shared timelines.
class _MuteGlyph extends StatelessWidget {
  const _MuteGlyph({
    required this.color,
    required this.muted,
    required this.reduce,
    required this.change,
    required this.ripple,
  });

  final Color color;
  final bool muted;
  final bool reduce;
  final AnimationController change;
  final AnimationController ripple;

  @override
  Widget build(BuildContext context) {
    // The inner wave goes first on unmute, the outer first on mute.
    final innerDelay = reduce
        ? Duration.zero
        : Duration(milliseconds: muted ? _staggerMs : _cutDelayMs);
    final outerDelay = reduce
        ? Duration.zero
        : Duration(milliseconds: muted ? 0 : _cutDelayMs + _staggerMs);

    return SizedBox(
      width: 20,
      height: 20,
      child: AnimatedBuilder(
        animation: Listenable.merge([change, ripple]),
        builder: (context, _) {
          final seconds = feedbackSeconds(change);
          final pump = _pump(seconds);
          final slash = _slashLength(seconds);
          final rippleAt = reduce ? 0.0 : feedbackSeconds(ripple);
          return _Wave(
            muted: muted,
            reduce: reduce,
            delay: innerDelay,
            builder: (innerScale, innerOpacity) => _Wave(
              muted: muted,
              reduce: reduce,
              delay: outerDelay,
              builder: (outerScale, outerOpacity) => CustomPaint(
                painter: _MutePainter(
                  color: color,
                  pumpScale: pump.scale,
                  pumpX: pump.x,
                  innerScale: innerScale,
                  innerOpacity: innerOpacity,
                  outerScale: outerScale,
                  outerOpacity: outerOpacity,
                  slashLength: slash,
                  ripple: reduce || muted ? null : _rippleAt(rippleAt),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  /// The speaker: a recoil on mute, a pump on unmute.
  ({double scale, double x}) _pump(double seconds) {
    if (reduce) return (scale: 1, x: 0);
    if (muted) {
      final x = feedbackKeyframe(
        feedbackWindow(seconds, 0, _pumpBackMs / 1000, beuiEaseOut),
        const [0, _pumpBackX, 0],
        curves: const <Curve>[beuiEaseOut],
      );
      return (scale: 1, x: x);
    }
    final scale = feedbackKeyframe(
      feedbackWindow(
        seconds,
        _cutDelayMs / 1000,
        _pumpMs / 1000 + _cutDelayMs / 1000,
        beuiEaseOut,
      ),
      const [1, _pumpPeakScale, 1],
      curves: const <Curve>[beuiEaseOut],
    );
    return (scale: scale, x: 0);
  }

  /// The slash's length, 0 to 1: it cuts in on mute, lifts on unmute.
  double _slashLength(double seconds) {
    if (reduce) return muted ? 1 : 0;
    if (muted) {
      return feedbackWindow(
        seconds,
        _cutDelayMs / 1000,
        (_cutDelayMs + _cutMs) / 1000,
        beuiEaseOut,
      );
    }
    return 1 - feedbackWindow(seconds, 0, _foldMs / 1000, beuiEaseIn);
  }

  /// The pulse past the outer wave: it moves 4 units right, grows to 1.18, and
  /// fades in and out.
  ({double x, double scale, double opacity}) _rippleAt(double seconds) {
    final begin = _rippleDelayMs / 1000;
    final end = (_rippleDelayMs + _rippleMs) / 1000;
    final p = feedbackWindow(seconds, begin, end, beuiEaseOut);
    final opacity = feedbackKeyframe(
      feedbackWindow(seconds, begin, end),
      const [0, 0.5, 0],
      curves: const <Curve>[beuiEaseOut],
    );
    return (x: 4 * p, scale: 1 + 0.18 * p, opacity: opacity);
  }
}

/// One wave's eased scale and opacity, handed to [builder]. Open is the rest;
/// folded is the speaker's side. Muting folds it on an ease-in tween; unmuting
/// springs it out and fades it in, each after [delay].
class _Wave extends StatelessWidget {
  const _Wave({
    required this.muted,
    required this.reduce,
    required this.delay,
    required this.builder,
  });

  final bool muted;
  final bool reduce;
  final Duration delay;
  final Widget Function(double scale, double opacity) builder;

  @override
  Widget build(BuildContext context) {
    final target = muted ? _waveFolded : _waveOpen;
    return FeedbackDelayedValue<double>(
      value: target,
      delay: delay,
      builder: (context, shown) => SingleMotionBuilder(
        value: shown,
        motion: motionFor(
          context,
          muted
              ? const CurvedMotion(Duration(milliseconds: _foldMs), beuiEaseIn)
              : beuiSpringPress,
          isMovement: true,
        ),
        builder: (context, scale, _) => FeedbackAnimatedValue(
          value: muted ? 0 : 1,
          duration: reduce
              ? Duration.zero
              : const Duration(milliseconds: _foldMs),
          curve: muted ? beuiEaseIn : beuiEaseOut,
          delay: delay,
          builder: (context, opacity) =>
              builder(scale.clamp(0.0, 1.0 + 0.5), opacity.clamp(0.0, 1.0)),
        ),
      ),
    );
  }
}

class _MutePainter extends CustomPainter {
  _MutePainter({
    required this.color,
    required this.pumpScale,
    required this.pumpX,
    required this.innerScale,
    required this.innerOpacity,
    required this.outerScale,
    required this.outerOpacity,
    required this.slashLength,
    required this.ripple,
  });

  final Color color;
  final double pumpScale;
  final double pumpX;
  final double innerScale;
  final double innerOpacity;
  final double outerScale;
  final double outerOpacity;
  final double slashLength;
  final ({double x, double scale, double opacity})? ripple;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 24);
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..isAntiAlias = true;

    // The speaker, waves and slash draw into a layer, so the slash can cut.
    canvas.saveLayer(const Rect.fromLTWH(-4, -4, 32, 32), Paint());

    canvas.save();
    canvas.translate(pumpX, 0);
    canvas.translate(_speakerOrigin.dx, _speakerOrigin.dy);
    canvas.scale(pumpScale);
    canvas.translate(-_speakerOrigin.dx, -_speakerOrigin.dy);
    canvas.drawPath(beuiSvgPath(_speaker), stroke);
    canvas.restore();

    _drawWave(canvas, stroke, _inner, _innerOrigin, innerScale, innerOpacity);
    _drawWave(canvas, stroke, _outer, _outerOrigin, outerScale, outerOpacity);

    final r = ripple;
    if (r != null && r.opacity > 0) {
      canvas.save();
      canvas.translate(_outerOrigin.dx + r.x, _outerOrigin.dy);
      canvas.scale(r.scale);
      canvas.translate(-_outerOrigin.dx, -_outerOrigin.dy);
      canvas.drawPath(
        beuiSvgPath(_outer),
        Paint.from(stroke)
          ..color = color.withValues(alpha: color.a * r.opacity),
      );
      canvas.restore();
    }

    // The slash cuts a gap through what is under it, as the mask does.
    final path = feedbackPathRange(beuiSvgPath(_slash), 0, slashLength);
    if (slashLength > 0) {
      canvas.drawPath(
        path,
        Paint()
          ..blendMode = BlendMode.clear
          ..style = PaintingStyle.stroke
          ..strokeWidth = 5.5
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round,
      );
    }
    canvas.restore();

    canvas.drawPath(path, stroke);
  }

  void _drawWave(
    Canvas canvas,
    Paint stroke,
    String d,
    Offset origin,
    double scale,
    double opacity,
  ) {
    if (opacity <= 0) return;
    canvas.save();
    canvas.translate(origin.dx, origin.dy);
    canvas.scale(scale);
    canvas.translate(-origin.dx, -origin.dy);
    canvas.drawPath(
      beuiSvgPath(d),
      Paint.from(stroke)..color = color.withValues(alpha: color.a * opacity),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_MutePainter old) => true;
}
