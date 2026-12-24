import 'dart:async';
import 'dart:math' as math;

import 'package:clock/clock.dart';
import 'package:flutter/widgets.dart';

import '../../locale/beui_locale.dart';
import '../../sound/sound_provider.dart';
import '../../sound/sounds.dart';
import '../../theme/beui_colors.dart';
import '../../tokens/motion.dart';
import '../_engine.dart';
import '../_svg_path.dart';
import '../text_morph.dart';
import '_feedback_button.dart';

/// English strings for [BeuiSendButton]. Override per instance with `labels`, or
/// app-wide with `BeuiLocaleProvider` under the `SendButton` namespace.
const beuiSendButtonMessages = <String, String>{
  'send': 'Send',
  'sending': 'Sending',
  'sent': 'Sent',
};

// Sending shows at least this long, so the flight always reads.
const _sendingMs = 1000;
const _sentMs = 1800;
// A short wind-up back and down, then away, accelerating like a throw.
const _launchMs = 550;
// The contrail waits 140ms, then erases over 800ms.
const _trailDelayMs = 140;
const _trailMs = 940;
// The dots bounce in a wave: 600ms up and down, then a 100ms pause.
const _bounceCycleMs = 700;
const _bounceMs = 600;
const _dotDelayStepMs = 120;
const _dotFirstDelayMs = 320;
// The check draws 280ms after an 80ms delay.
const _drawDelayMs = 80;
const _drawMs = 360;

const _planeViewBox = 24.0;
const _contrailViewBox = 40.0;

// The plane's keyframes on launch: times and the curve of each segment.
const _launchTimes = <double>[0, 0.22, 1];
const _launchCurves = <Curve>[beuiEaseOut, beuiEaseIn];

enum _SendPhase { idle, sending, sent }

/// A send you can watch go. The paper plane winds up and takes off through the
/// top right of the pill, drawing a contrail that erases from its tail; three
/// dots bounce while it sends; a check pops in for Sent; then the plane flies
/// back in from the bottom left, as if it had looped around.
///
/// [onSend] runs the send. Return a future to keep Sending up until it
/// completes. If it throws, the button goes back to Send. A press while the
/// button is not idle is ignored.
///
/// Reduced motion drops the flight, the contrail and the bounce, keeping the
/// colour and fade changes. Set [sound] to play a swish as the plane leaves and
/// a chime once it is sent.
class BeuiSendButton extends StatefulWidget {
  /// Creates a send button.
  const BeuiSendButton({
    this.onSend,
    this.labels,
    this.sound = false,
    this.enabled = true,
    super.key,
  });

  /// Runs the send. Return a future to keep Sending up until it completes.
  final Future<void> Function()? onSend;

  /// Overrides for any built-in string, for example translations. Keys are
  /// `send`, `sending` and `sent`.
  final Map<String, String>? labels;

  /// Plays a swish as the plane leaves and a success chime once sent. Off by
  /// default. A `BeuiSoundProvider` can mute it app-wide.
  final bool sound;

  /// Whether the button takes input.
  final bool enabled;

  @override
  State<BeuiSendButton> createState() => _BeuiSendButtonState();
}

class _BeuiSendButtonState extends State<BeuiSendButton>
    with TickerProviderStateMixin {
  _SendPhase _phase = _SendPhase.idle;
  // Counts sends, so each one replays the contrail.
  int _flights = 0;

  late final AnimationController _launch;
  late final AnimationController _trail;
  // Runs only while the button is sending.
  late final AnimationController _bounce;
  late final AnimationController _draw;

  @override
  void initState() {
    super.initState();
    // Built at mount, so disposing before the first send is safe.
    _launch = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: _launchMs),
    );
    _trail = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: _trailMs),
    );
    _bounce = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: _bounceCycleMs),
    );
    _draw = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: _drawMs),
    );
  }

  Timer? _waitTimer;
  Timer? _settleTimer;

  @override
  void dispose() {
    _waitTimer?.cancel();
    _settleTimer?.cancel();
    _launch.dispose();
    _trail.dispose();
    _bounce.dispose();
    _draw.dispose();
    super.dispose();
  }

  void _onPressed() {
    if (!widget.enabled || _phase != _SendPhase.idle) return;
    beuiPlaySound(context, BeuiSounds.navigate, enabled: widget.sound);
    unawaited(_send());
  }

  Future<void> _send() async {
    final reduce = MediaQuery.disableAnimationsOf(context);
    final started = clock.now();
    setState(() {
      _phase = _SendPhase.sending;
      _flights++;
    });
    if (!reduce) {
      _launch.forward(from: 0);
      _trail.forward(from: 0);
      _bounce.repeat();
    }
    try {
      await widget.onSend?.call();
    } catch (_) {
      if (!mounted) return;
      _bounce.stop();
      setState(() => _phase = _SendPhase.idle);
      return;
    }
    if (!mounted) return;
    final elapsed = clock.now().difference(started).inMilliseconds;
    _waitTimer = Timer(
      Duration(milliseconds: math.max(0, _sendingMs - elapsed)),
      () {
        if (!mounted) return;
        beuiPlaySound(context, BeuiSounds.success, enabled: widget.sound);
        _bounce.stop();
        if (reduce) {
          _draw.value = 1;
        } else {
          _draw.forward(from: 0);
        }
        setState(() => _phase = _SendPhase.sent);
        _settleTimer = Timer(const Duration(milliseconds: _sentMs), () {
          if (mounted) setState(() => _phase = _SendPhase.idle);
        });
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = BeuiTranslator.of(
      context,
      'SendButton',
      beuiSendButtonMessages,
      widget.labels,
    );
    final colors = BeuiColors.resolve(context);
    final reduce = MediaQuery.disableAnimationsOf(context);
    final key = switch (_phase) {
      _SendPhase.idle => 'send',
      _SendPhase.sending => 'sending',
      _SendPhase.sent => 'sent',
    };
    final label = t(key);
    final sent = _phase == _SendPhase.sent;
    final idle = _phase == _SendPhase.idle;
    final fg = sent ? colors.primary : colors.primaryForeground;

    return FeedbackButtonShell(
      label: label,
      enabled: widget.enabled,
      onActivate: _onPressed,
      pressScale: idle ? 0.95 : null,
      focusRadius: BorderRadius.circular(999),
      builder: (context, state) {
        final Color fill;
        final Color edge;
        if (sent) {
          fill = colors.primary.withValues(alpha: 0.10);
          edge = colors.primary.withValues(alpha: 0.30);
        } else {
          fill = state.hovered
              ? colors.primary.withValues(alpha: 0.90)
              : colors.primary;
          edge = colors.primary;
        }
        return AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          curve: beuiEaseOut,
          height: 36,
          // No alignment: a container with one expands to fill a loose parent,
          // so the pill sizes to its row instead.
          padding: const EdgeInsets.only(left: 12, right: 10),
          // The pill clips the plane, so it leaves and returns through the edge.
          clipBehavior: Clip.hardEdge,
          decoration: BoxDecoration(
            color: fill,
            border: Border.all(color: edge),
            borderRadius: BorderRadius.circular(999),
          ),
          child: DefaultTextStyle.merge(
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w500,
              color: fg,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  width: 16,
                  height: 16,
                  child: AnimatedBuilder(
                    animation: Listenable.merge([
                      _launch,
                      _trail,
                      _bounce,
                      _draw,
                    ]),
                    builder: (context, _) => _Glyphs(
                      state: this,
                      reduce: reduce,
                      color: fg,
                      phase: _phase,
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: BeuiTextMorph(label),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// The plane, contrail, dots and check that share the 16px icon slot.
///
/// Rebuilt on every frame of the launch, trail and draw timelines. The dots
/// bounce with their own repeating controller.
class _Glyphs extends StatelessWidget {
  const _Glyphs({
    required this.state,
    required this.reduce,
    required this.color,
    required this.phase,
  });

  final _BeuiSendButtonState state;
  final bool reduce;
  final Color color;
  final _SendPhase phase;

  @override
  Widget build(BuildContext context) {
    final launching = state._launch.isAnimating;
    final launchS = feedbackSeconds(state._launch);
    final idle = phase == _SendPhase.idle;
    final sent = phase == _SendPhase.sent;
    final sending = phase == _SendPhase.sending;

    return Stack(
      clipBehavior: Clip.none,
      children: [
        // The contrail, from the plane's tail up and out of the pill.
        if (state._flights > 0 && !reduce)
          Positioned(
            left: -12,
            top: -12,
            width: 40,
            height: 40,
            child: _Contrail(
              seconds: feedbackSeconds(state._trail),
              color: color,
            ),
          ),
        // The plane. It springs back in from the bottom left when idle again.
        // The spring stays mounted so that re-entry starts from where it was.
        SingleMotionBuilder(
          value: idle ? 0 : 1,
          motion: beuiSpringSwap,
          builder: (context, pose, _) {
            if (launching) {
              final p = launchS / (_launchMs / 1000);
              return _Plane(
                color: color,
                offset: Offset(
                  feedbackKeyframe(
                    p,
                    const [0, -2, 30],
                    times: _launchTimes,
                    curves: _launchCurves,
                  ),
                  feedbackKeyframe(
                    p,
                    const [0, 2, -30],
                    times: _launchTimes,
                    curves: _launchCurves,
                  ),
                ),
                angle:
                    feedbackKeyframe(
                      p,
                      const [0, -12, 0],
                      times: _launchTimes,
                      curves: _launchCurves,
                    ) *
                    math.pi /
                    180,
                opacity: feedbackKeyframe(
                  p,
                  const [1, 1, 0],
                  times: _launchTimes,
                  curves: _launchCurves,
                ),
              );
            }
            if (!idle) return const SizedBox.shrink();
            final v = reduce ? 0.0 : pose.clamp(0.0, 1.0);
            return _Plane(
              color: color,
              offset: Offset(-18 * v, 18 * v),
              angle: 0,
              opacity: 1 - pose.clamp(0.0, 1.0),
            );
          },
        ),
        // Three dots bounce while it sends. They fade in once the plane clears.
        FeedbackFade(
          shown: sending,
          delay: const Duration(milliseconds: _dotFirstDelayMs),
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              for (var dot = 0; dot < 3; dot++)
                Positioned(
                  left: 1.5 + dot * 5,
                  top: 6.5,
                  child: Transform.translate(
                    offset: Offset(
                      0,
                      reduce
                          ? 0
                          : _dotLift(
                              feedbackSeconds(state._bounce),
                              (_dotFirstDelayMs + dot * _dotDelayStepMs) / 1000,
                            ),
                    ),
                    child: Container(
                      width: 3,
                      height: 3,
                      decoration: BoxDecoration(
                        color: color,
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        // The check pops in for Sent and draws its tick.
        SingleMotionBuilder(
          value: sent ? 1 : 0,
          motion: beuiSpringPress,
          builder: (context, pose, _) => Opacity(
            opacity: pose.clamp(0.0, 1.0),
            child: Transform.scale(
              scale: reduce ? 1 : 0.5 + 0.5 * pose,
              child: FeedbackStrokes(
                size: 16,
                color: color,
                strokeWidth: 2.5,
                viewBox: _planeViewBox,
                paths: [
                  feedbackPathRange(
                    beuiSvgPath('M4.5 12.5l5 5L19.5 7'),
                    0,
                    reduce
                        ? 1
                        : feedbackWindow(
                            feedbackSeconds(state._draw),
                            _drawDelayMs / 1000,
                            _drawMs / 1000,
                            beuiEaseOut,
                          ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  /// How far a dot has lifted [seconds] into the bounce cycle, once its
  /// [delay] has passed. Dots that have not started yet sit on the baseline.
  double _dotLift(double seconds, double delay) {
    final cycle = _bounceCycleMs / 1000;
    final phase = (seconds - delay) % cycle;
    final p = (phase / (_bounceMs / 1000)).clamp(0.0, 1.0);
    return feedbackKeyframe(
      p,
      const [0, -3, 0],
      curves: const <Curve>[beuiEaseInOut],
    );
  }
}

class _Plane extends StatelessWidget {
  const _Plane({
    required this.color,
    required this.offset,
    required this.angle,
    required this.opacity,
  });

  final Color color;
  final Offset offset;
  final double angle;
  final double opacity;

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: opacity.clamp(0.0, 1.0),
      child: Transform.translate(
        offset: offset,
        child: Transform.rotate(
          angle: angle,
          child: FeedbackStrokes(
            size: 16,
            color: color,
            strokeWidth: 2,
            viewBox: _planeViewBox,
            paths: [
              beuiSvgPath('M21 3L10.5 13.5'),
              beuiSvgPath('M21 3l-6.5 18-4-7.5L3 9.5 21 3z'),
            ],
          ),
        ),
      ),
    );
  }
}

class _Contrail extends StatelessWidget {
  const _Contrail({required this.seconds, required this.color});

  /// Seconds into the trail timeline, including its delay.
  final double seconds;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final p =
        ((seconds - _trailDelayMs / 1000) / ((_trailMs - _trailDelayMs) / 1000))
            .clamp(0.0, 1.0);
    const times = <double>[0, 0.5, 1];
    const curves = <Curve>[beuiEaseIn, beuiEaseOut];
    final length = feedbackKeyframe(
      p,
      const [0, 1, 1],
      times: times,
      curves: curves,
    );
    final offset = feedbackKeyframe(
      p,
      const [0, 0, 1],
      times: times,
      curves: curves,
    );
    final opacity = feedbackKeyframe(
      p,
      const [0.5, 0.5, 0],
      times: times,
      curves: curves,
    );
    final path = beuiSvgPath('M14 26 Q 22 22 40 4');
    return Opacity(
      opacity: opacity.clamp(0.0, 1.0),
      child: FeedbackStrokes(
        size: 40,
        color: color,
        strokeWidth: 1.5,
        viewBox: _contrailViewBox,
        paths: [feedbackPathRange(path, offset, offset + length)],
      ),
    );
  }
}
