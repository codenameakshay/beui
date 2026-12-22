import 'package:flutter/widgets.dart';

import '../../locale/beui_locale.dart';
import '../../sound/sound_provider.dart';
import '../../sound/sounds.dart';
import '../../theme/beui_colors.dart';
import '../../tokens/motion.dart';
import '_feedback_button.dart';

const _muteMessages = <String, String>{'mute': 'Mute'};

// One wave waits for the next, so sound reads as draining into the speaker
// (outer first) or spreading out of it (inner first).
const _staggerMs = 70;
// The slash cuts once the waves have gone, and lifts before they return.
const _cutDelayMs = 120;
const _foldMs = 160;
const _cutMs = 220;
const _changeMs = 460;
const _rippleMs = 600;
const _rippleDelayMs = 200;

const _speakerPath = [
  Offset(11, 5),
  Offset(6, 9),
  Offset(3, 9),
  Offset(3, 15),
  Offset(6, 15),
  Offset(11, 19),
];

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
  // Both set in initState, so the baseline is the widget as first built.
  late bool _internal;
  late bool _seen;

  // The speaker, waves and slash, over one change: 0 to 0.46s.
  late final AnimationController _change = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: _changeMs),
    value: 1,
  );
  // The pulse that ripples past the outer wave on unmute.
  late final AnimationController _ripple = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: _rippleDelayMs + _rippleMs),
  );

  bool get _muted => widget.muted ?? _internal;

  @override
  void initState() {
    super.initState();
    _internal = widget.defaultMuted;
    _seen = _muted;
  }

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
      _muteMessages,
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
          child: AnimatedBuilder(
            animation: Listenable.merge([_change, _ripple]),
            builder: (context, _) => SizedBox(
              width: 20,
              height: 20,
              child: CustomPaint(
                painter: _MutePainter(
                  color: muted ? colors.mutedForeground : colors.foreground,
                  muted: muted,
                  reduce: reduce,
                  seconds: feedbackSeconds(_change),
                  ripple: reduce ? 0 : feedbackSeconds(_ripple),
                  rippling: !reduce && !muted,
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _MutePainter extends CustomPainter {
  _MutePainter({
    required this.color,
    required this.muted,
    required this.reduce,
    required this.seconds,
    required this.ripple,
    required this.rippling,
  });

  final Color color;
  final bool muted;
  final bool reduce;
  final double seconds;
  final double ripple;
  final bool rippling;

  static final _speaker = Path()
    ..moveTo(_speakerPath[0].dx, _speakerPath[0].dy)
    ..lineTo(_speakerPath[1].dx, _speakerPath[1].dy)
    ..lineTo(_speakerPath[2].dx, _speakerPath[2].dy)
    ..lineTo(_speakerPath[3].dx, _speakerPath[3].dy)
    ..lineTo(_speakerPath[4].dx, _speakerPath[4].dy)
    ..lineTo(_speakerPath[5].dx, _speakerPath[5].dy)
    ..close();

  static Path _inner() => Path()
    ..moveTo(15.5, 8.5)
    ..arcToPoint(
      const Offset(15.5, 15.5),
      radius: const Radius.circular(5),
      clockwise: true,
    );

  static Path _outer() => Path()
    ..moveTo(18.5, 5.5)
    ..arcToPoint(
      const Offset(18.5, 18.5),
      radius: const Radius.circular(9.5),
      clockwise: true,
    );

  static Path _slash() => Path()
    ..moveTo(3, 3)
    ..lineTo(21, 21);

  /// How open one wave is, 0 (folded into the speaker) to 1 (spread out).
  /// Muting folds it in over [_foldMs]; unmuting springs it back out after the
  /// slash has lifted.
  double _waveProgress(int step) {
    if (reduce) return muted ? 0 : 1;
    if (muted) {
      final begin = step * _staggerMs / 1000;
      return 1 -
          feedbackWindow(seconds, begin, begin + _foldMs / 1000, beuiEaseIn);
    }
    final begin = (_cutDelayMs + step * _staggerMs) / 1000;
    return feedbackWindow(seconds, begin, begin + 0.3, beuiEaseOut);
  }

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

    // The speaker recoils on mute and pumps on unmute.
    canvas.save();
    if (!reduce) {
      if (muted) {
        final x = feedbackKeyframe(
          feedbackWindow(seconds, 0, 0.3, beuiEaseOut),
          const [0, -1.5, 0],
          curves: const <Curve>[beuiEaseOut],
        );
        canvas.translate(x, 0);
      } else {
        final scale = feedbackKeyframe(
          feedbackWindow(seconds, _cutDelayMs / 1000, 0.46, beuiEaseOut),
          const [1, 1.14, 1],
          curves: const <Curve>[beuiEaseOut],
        );
        canvas.translate(11, 12);
        canvas.scale(scale);
        canvas.translate(-11, -12);
      }
    }
    canvas.drawPath(_speaker, stroke);
    canvas.restore();

    // Inner first on unmute, outer first on mute; each shrinks back to the
    // speaker from its own left edge.
    _drawWave(
      canvas,
      stroke,
      _inner(),
      const Offset(15.5, 12),
      _waveProgress(muted ? 1 : 0),
    );
    _drawWave(
      canvas,
      stroke,
      _outer(),
      const Offset(18.5, 12),
      _waveProgress(muted ? 0 : 1),
    );

    if (rippling && ripple > 0) {
      final p = feedbackWindow(
        ripple,
        _rippleDelayMs / 1000,
        (_rippleDelayMs + _rippleMs) / 1000,
        beuiEaseOut,
      );
      final opacity = feedbackKeyframe(
        feedbackWindow(
          ripple,
          _rippleDelayMs / 1000,
          (_rippleDelayMs + _rippleMs) / 1000,
        ),
        const [0, 0.5, 0],
        curves: const <Curve>[beuiEaseOut],
      );
      if (opacity > 0) {
        canvas.save();
        canvas.translate(18.5 + 4 * p, 12);
        canvas.scale(1 + 0.18 * p);
        canvas.translate(-18.5, -12);
        canvas.drawPath(
          _outer(),
          Paint.from(stroke)
            ..color = color.withValues(alpha: color.a * opacity),
        );
        canvas.restore();
      }
    }

    // The slash cuts a gap through what is under it.
    final slashLength = muted
        ? (reduce
              ? 1.0
              : feedbackWindow(
                  seconds,
                  _cutDelayMs / 1000,
                  (_cutDelayMs + _cutMs) / 1000,
                  beuiEaseOut,
                ))
        : (reduce
              ? 0.0
              : 1 - feedbackWindow(seconds, 0, _foldMs / 1000, beuiEaseIn));
    if (slashLength > 0) {
      canvas.drawPath(
        feedbackPathRange(_slash(), 0, slashLength),
        Paint()
          ..blendMode = BlendMode.clear
          ..style = PaintingStyle.stroke
          ..strokeWidth = 5.5
          ..strokeCap = StrokeCap.round,
      );
    }
    canvas.restore();

    canvas.drawPath(feedbackPathRange(_slash(), 0, slashLength), stroke);
  }

  void _drawWave(
    Canvas canvas,
    Paint stroke,
    Path path,
    Offset origin,
    double progress,
  ) {
    // Scale from the origin: 1 when open, 0.3 when folded in.
    final scale = 0.3 + 0.7 * progress;
    canvas.save();
    canvas.translate(origin.dx, origin.dy);
    canvas.scale(scale);
    canvas.translate(-origin.dx, -origin.dy);
    canvas.drawPath(
      path,
      Paint.from(stroke)
        ..color = color.withValues(alpha: color.a * progress.clamp(0.0, 1.0)),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_MutePainter old) =>
      old.color != color ||
      old.muted != muted ||
      old.reduce != reduce ||
      old.seconds != seconds ||
      old.ripple != ripple ||
      old.rippling != rippling;
}
