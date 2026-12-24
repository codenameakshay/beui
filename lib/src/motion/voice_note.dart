/// A mic button that opens into a recording bar.
///
/// Port of `components/agents/voice-note.tsx`.
library;

import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../locale/beui_locale.dart';
import '../theme/beui_colors.dart';
import '../theme/beui_text_theme.dart';
import '../tokens/icons.dart';
import '../tokens/motion.dart';
import '_announcer.dart';
import '_engine.dart';
import '_icon_swap.dart';
import '_press_target.dart';
import 'micro/_micro_button.dart' show MicroTween, microKeyframe;
import 'tooltip.dart';
import '_random.dart';

/// English strings for [BeuiVoiceNote]. Override with `labels`.
const Map<String, String> beuiVoiceNoteMessages = {
  'record': 'Record voice note',
  'send': 'Send voice note',
  'discard': 'Discard recording',
  'recording': 'Recording',
  'sent': 'Voice note sent',
};

// Half the control's height: the mic's radius, and the bar's end caps.
const _radius = 20.0;
// Enough to fill a wide bar; the oldest fade out at the left.
const _bars = 56;
const _sample = Duration(milliseconds: 90);
const _barWidth = 3.0;
// One bar's width plus the gap after it.
const _barStep = 5.0;
// How far each sample moves toward the new level; lower is smoother.
const _smoothing = 0.6;
const _minScale = 0.12;
const _barIn = Duration(milliseconds: 140);
const _sentFor = Duration(milliseconds: 1200);
const _contentIn = CurvedMotion(Duration(milliseconds: 200), beuiEaseOut);
const _contentInDelay = Duration(milliseconds: 80);
const _contentOut = CurvedMotion(Duration(milliseconds: 100), beuiEaseOut);
const _iconIn = CurvedMotion(Duration(milliseconds: 160), beuiEaseOut);
const _iconInDelay = Duration(milliseconds: 60);
const _reducedFade = CurvedMotion(Duration(milliseconds: 150), beuiEaseOut);
// { duration: 0.55, bounce: 0.34 }, through motion's findSpring.
const _openBounce = SpringMotion(
  SpringDescription(mass: 1, stiffness: 348.674, damping: 24.648),
);
// { duration: 0.5, bounce: 0.25 }: the open bounce would pinch the circle.
const _closeBounce = SpringMotion(
  SpringDescription(mass: 1, stiffness: 351.779, damping: 28.134),
);
// Room on each side for the open bounce to swing into.
const _overshoot = 16.0;
const _emerald500 = Color(0xFF10B981);
const _rose500 = Color(0xFFF43F5E);
// Tailwind's default colour transition.
const _colorEase = Cubic(0.4, 0, 0.2, 1);
const _colorTime = Duration(milliseconds: 150);

/// A mic button that opens into a recording bar: discard, a timer, a live
/// waveform and send.
///
/// The bar springs out of the mic's circle to both sides at once, and folds
/// back into the centre on send or discard, where the mic briefly shows a
/// check. It fills the width it is given.
///
/// Recording itself is the app's: start it in [onRecordStart], and pass the
/// input level in as [level] or [levelListenable], so the waveform moves with
/// the voice. The widget never opens the microphone.
///
/// ```dart
/// BeuiVoiceNote(
///   levelListenable: recorder.level,
///   onRecordStart: recorder.start,
///   onDiscard: recorder.cancel,
///   onSend: (duration) => upload(recorder.stop(), duration),
/// )
/// ```
class BeuiVoiceNote extends StatefulWidget {
  /// Creates a voice note recorder control.
  const BeuiVoiceNote({
    this.level,
    this.levelListenable,
    this.onRecordStart,
    this.onDiscard,
    this.onSend,
    this.maxDuration,
    this.disabled = false,
    this.labels,
    super.key,
  }) : assert(
         level == null || levelListenable == null,
         'Pass level or levelListenable, not both.',
       );

  /// Live input level from 0 to 1 while recording. Without it or
  /// [levelListenable] the waveform idles softly.
  final double? level;

  /// Live input level from 0 to 1, read as the waveform samples it. It does not
  /// rebuild the widget.
  final ValueListenable<double>? levelListenable;

  /// Called when recording starts. Start your recorder here.
  final VoidCallback? onRecordStart;

  /// Called when the recording is thrown away, from the discard button or
  /// Escape.
  final VoidCallback? onDiscard;

  /// Called with the recording's length when it is sent.
  final ValueChanged<Duration>? onSend;

  /// Stops recording and sends once it reaches this length. Default: no limit.
  final Duration? maxDuration;

  /// Blocks starting a recording.
  final bool disabled;

  /// Overrides for any string in [beuiVoiceNoteMessages].
  final Map<String, String>? labels;

  @override
  State<BeuiVoiceNote> createState() => _BeuiVoiceNoteState();
}

class _BeuiVoiceNoteState extends State<BeuiVoiceNote>
    with TickerProviderStateMixin {
  bool _recording = false;
  // The bar stays built while it folds away, after recording has stopped.
  bool _barShown = false;
  bool _sent = false;
  int _elapsedSeconds = 0;
  Timer? _sampler;
  Timer? _sentTimer;
  Stopwatch? _watch;
  bool _returnFocus = false;
  final math.Random _random = beuiRandom();
  final _Wave _wave = _Wave();

  // 0 is the mic's circle, 1 the full bar.
  late final SingleMotionController _morph;
  // Repaints the waveform and the dot on every frame while the bar shows.
  late final AnimationController _frames;

  final FocusNode _micFocus = FocusNode(debugLabel: 'voice note mic');
  final FocusNode _sendFocus = FocusNode(debugLabel: 'voice note send');
  final FocusNode _barFocus = FocusNode(
    debugLabel: 'voice note bar',
    canRequestFocus: false,
    skipTraversal: true,
  );

  @override
  void initState() {
    super.initState();
    _morph = SingleMotionController(motion: _openBounce, vsync: this);
    _frames = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 1),
    );
  }

  @override
  void dispose() {
    _sampler?.cancel();
    _sentTimer?.cancel();
    _morph.dispose();
    _frames.dispose();
    _wave.dispose();
    _micFocus.dispose();
    _sendFocus.dispose();
    _barFocus.dispose();
    super.dispose();
  }

  bool get _reduce => MediaQuery.disableAnimationsOf(context);

  void _start() {
    if (widget.disabled || _recording || _barShown) return;
    final reduce = _reduce;
    _sentTimer?.cancel();
    _wave.reset();
    _watch = clock.stopwatch()..start();
    setState(() {
      _elapsedSeconds = 0;
      _sent = false;
      _recording = true;
      _barShown = true;
    });
    _sampler?.cancel();
    _sampler = Timer.periodic(_sample, (_) => _tick());
    if (reduce) {
      _morph.value = 1;
    } else {
      _frames.repeat();
      _morph
        ..motion = _openBounce
        ..animateTo(1);
    }
    // Focus follows the control that took the mic's place.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _recording) _sendFocus.requestFocus();
    });
    widget.onRecordStart?.call();
  }

  void _tick() {
    if (!mounted || !_recording) return;
    final raw =
        widget.levelListenable?.value ??
        widget.level ??
        0.12 + _random.nextDouble() * 0.14;
    final now = _watch!.elapsed;
    _wave.add(raw.clamp(0.0, 1.0), now);
    if (now.inSeconds != _elapsedSeconds) {
      setState(() => _elapsedSeconds = now.inSeconds);
    }
    // Reaching the limit sends, exactly as the send button would.
    final limit = widget.maxDuration;
    if (limit != null && now >= limit) _stop(send: true);
  }

  void _stop({required bool send}) {
    if (!_recording) return;
    final duration = _watch!.elapsed;
    _sampler?.cancel();
    // Focus goes back once the bar has landed, unless the user was elsewhere.
    _returnFocus = _barFocus.hasFocus;
    setState(() {
      _recording = false;
      _sent = send;
    });
    if (send) {
      _sentTimer = Timer(_sentFor, () {
        if (mounted) setState(() => _sent = false);
      });
    }
    if (_reduce) {
      _morph.value = 0;
      _landed();
    } else {
      _morph.motion = _closeBounce;
      _morph.animateTo(0).whenCompleteOrCancel(() {
        // Settled on the mic's circle with the mic's icon in it: swap in the
        // real button, which looks the same.
        if (mounted && !_recording && _barShown) _landed();
      });
    }
    if (send) {
      widget.onSend?.call(duration);
    } else {
      widget.onDiscard?.call();
    }
  }

  void _landed() {
    _frames.stop();
    _watch?.stop();
    setState(() => _barShown = false);
    if (!_returnFocus) return;
    _returnFocus = false;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final primary = FocusManager.instance.primaryFocus;
      if (mounted && (primary == null || primary is FocusScopeNode)) {
        _micFocus.requestFocus();
      }
    });
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent ||
        event.logicalKey != LogicalKeyboardKey.escape ||
        !_recording) {
      return KeyEventResult.ignored;
    }
    _stop(send: false);
    return KeyEventResult.handled;
  }

  Widget _statusIcon(Color color) =>
      Icon(_sent ? LucideIcons.check : LucideIcons.mic, size: 16, color: color);

  Widget _mic(BeuiColors colors, BeuiTranslator t) => ExcludeFocus(
    excluding: _barShown,
    child: ExcludeSemantics(
      excluding: _barShown,
      child: IgnorePointer(
        ignoring: _barShown,
        child: Opacity(
          opacity: _barShown ? 0 : 1,
          child: BeuiTooltip(
            content: Text(t('record')),
            disabled: _barShown,
            child: BeuiPressTarget(
              label: t('record'),
              enabled: !widget.disabled,
              focusNode: _micFocus,
              pressScale: 0.95,
              ringRadius: _radius,
              onActivate: (_) => _start(),
              builder: (context, state) {
                final color = _sent
                    ? _emerald500
                    : state.hovered
                    ? colors.foreground
                    : colors.mutedForeground;
                return Container(
                  width: _radius * 2,
                  height: _radius * 2,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: colors.background,
                  ),
                  foregroundDecoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: colors.border),
                  ),
                  child: BeuiIconSwap(
                    id: _sent ? 'sent' : 'mic',
                    child: TweenAnimationBuilder<Color?>(
                      key: ValueKey(_sent),
                      tween: ColorTween(end: color),
                      duration: _colorTime,
                      curve: _colorEase,
                      builder: (context, color, _) => _statusIcon(color!),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ),
    ),
  );

  Widget _round({
    required String label,
    required bool send,
    required BeuiColors colors,
  }) => BeuiTooltip(
    content: Text(label),
    child: BeuiPressTarget(
      label: label,
      focusNode: send ? _sendFocus : null,
      pressScale: 0.95,
      ringRadius: 16,
      onActivate: (_) => _stop(send: send),
      builder: (context, state) {
        final Color fill;
        final Color ink;
        if (send) {
          fill = state.hovered
              ? colors.primary.withValues(alpha: colors.primary.a * 0.9)
              : colors.primary;
          ink = colors.primaryForeground;
        } else {
          fill = colors.foreground.withValues(alpha: state.hovered ? 0.06 : 0);
          ink = state.hovered ? _rose500 : colors.mutedForeground;
        }
        return AnimatedContainer(
          duration: _colorTime,
          curve: _colorEase,
          width: 32,
          height: 32,
          alignment: Alignment.center,
          decoration: BoxDecoration(shape: BoxShape.circle, color: fill),
          child: TweenAnimationBuilder<Color?>(
            tween: ColorTween(end: ink),
            duration: _colorTime,
            curve: _colorEase,
            builder: (context, color, _) => Icon(
              send ? LucideIcons.arrow_up : LucideIcons.trash,
              size: 16,
              color: color,
            ),
          ),
        );
      },
    ),
  );

  Widget _bar(BeuiColors colors, BeuiTranslator t, bool reduce) {
    const text = BeuiTextTheme();
    final minutes = _elapsedSeconds ~/ 60;
    final seconds = '${_elapsedSeconds % 60}'.padLeft(2, '0');

    final controls = Padding(
      // The visible bar starts [_overshoot] in from the surface's edge.
      padding: const EdgeInsets.symmetric(horizontal: 19),
      child: Row(
        children: [
          _round(label: t('discard'), send: false, colors: colors),
          const SizedBox(width: 8),
          ExcludeSemantics(
            child: Row(
              children: [
                AnimatedBuilder(
                  animation: _frames,
                  builder: (context, child) => Opacity(
                    opacity: reduce ? 1 : _pulse(_watch!.elapsed),
                    child: child,
                  ),
                  child: const DecoratedBox(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: _rose500,
                    ),
                    child: SizedBox.square(dimension: 6),
                  ),
                ),
                const SizedBox(width: 6),
                Text(
                  '$minutes:$seconds',
                  style: TextStyle(
                    fontFamily: text.monoFamily,
                    fontFamilyFallback: text.monoFamilyFallback,
                    fontSize: 12,
                    height: 16 / 12,
                    color: colors.foreground,
                    fontFeatures: const [ui.FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: ShaderMask(
              // The oldest bars fade out at the left instead of being cut off.
              shaderCallback: (bounds) => ui.Gradient.linear(
                bounds.topLeft,
                bounds.topLeft + const Offset(28, 0),
                const [Color(0x00000000), Color(0xFF000000)],
              ),
              blendMode: BlendMode.dstIn,
              child: SizedBox(
                height: 24,
                child: ClipRect(
                  child: CustomPaint(
                    painter: _WavePainter(
                      wave: _wave,
                      now: () => _watch!.elapsed,
                      color: colors.foreground.withValues(
                        alpha: colors.foreground.a * 0.7,
                      ),
                      still: reduce,
                      repaint: Listenable.merge([_wave, _frames]),
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          _round(label: t('send'), send: true, colors: colors),
        ],
      ),
    );

    final layers = Stack(
      fit: StackFit.expand,
      children: [
        // Folding, the bar becomes the mic: its icon fades in at the centre.
        IgnorePointer(
          child: ExcludeSemantics(
            child: MicroTween(
              target: _recording ? 0 : 1,
              motion: _recording ? _contentOut : _iconIn,
              delay: _recording ? Duration.zero : _iconInDelay,
              builder: (context, p) => Opacity(
                opacity: p.clamp(0.0, 1.0),
                child: Center(
                  child: _statusIcon(
                    _sent ? _emerald500 : colors.mutedForeground,
                  ),
                ),
              ),
            ),
          ),
        ),
        MicroTween(
          from: 0,
          target: _recording ? 1 : 0,
          animateOnMount: true,
          motion: _recording ? _contentIn : _contentOut,
          delay: _recording ? _contentInDelay : Duration.zero,
          builder: (context, p) => Opacity(
            opacity: p.clamp(0.0, 1.0),
            alwaysIncludeSemantics: true,
            child: controls,
          ),
        ),
      ],
    );

    Widget bar = AnimatedBuilder(
      animation: _morph,
      builder: (context, child) => CustomPaint(
        painter: _BarPainter(
          _morph.value,
          fill: colors.background,
          border: colors.border,
        ),
        child: ClipRRect(clipper: _BarClipper(_morph.value), child: child),
      ),
      child: layers,
    );
    // With reduced motion the bar does not morph, so it fades instead.
    if (reduce) {
      final inner = bar;
      bar = MicroTween(
        from: 0,
        target: 1,
        animateOnMount: true,
        motion: _reducedFade,
        builder: (context, p) => Opacity(
          opacity: p.clamp(0.0, 1.0),
          alwaysIncludeSemantics: true,
          child: inner,
        ),
      );
    }
    return ExcludeFocus(
      excluding: !_recording,
      child: ExcludeSemantics(
        excluding: !_recording,
        child: IgnorePointer(
          ignoring: !_recording,
          child: Focus(
            focusNode: _barFocus,
            canRequestFocus: false,
            skipTraversal: true,
            onKeyEvent: _onKey,
            child: bar,
          ),
        ),
      ),
    );
  }

  static double _pulse(Duration elapsed) => microKeyframe(
    (elapsed.inMicroseconds % 1200000) / 1200000,
    const [1, 0.35, 1],
    curves: const [Curves.easeInOut],
  );

  @override
  Widget build(BuildContext context) {
    final colors = BeuiColors.resolve(context);
    final t = BeuiTranslator.of(
      context,
      'voiceNote',
      beuiVoiceNoteMessages,
      widget.labels,
    );
    return SizedBox(
      width: double.infinity,
      height: _radius * 2,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Center(child: _mic(colors, t)),
          if (_barShown)
            Positioned(
              left: -_overshoot,
              right: -_overshoot,
              top: 0,
              bottom: 0,
              child: _bar(colors, t, _reduce),
            ),
          Positioned(
            left: 0,
            top: 0,
            child: BeuiAnnouncer(
              _recording
                  ? t('recording')
                  : _sent
                  ? t('sent')
                  : '',
            ),
          ),
        ],
      ),
    );
  }
}

/// The rolling samples. Each keeps the time it arrived, so its bar keeps its
/// height and moves with the strip.
class _Wave extends ChangeNotifier {
  final List<({double value, Duration? at})> samples = [];
  double _smoothed = 0;

  _Wave() {
    reset();
  }

  void reset() {
    _smoothed = 0;
    samples
      ..clear()
      ..addAll(List.filled(_bars, (value: 0.0, at: null)));
    notifyListeners();
  }

  void add(double raw, Duration at) {
    // Neighbouring bars rise and fall together instead of spiking.
    _smoothed += (raw - _smoothed) * _smoothing;
    samples
      ..removeAt(0)
      ..add((value: _smoothed, at: at));
    notifyListeners();
  }
}

/// Newest sample on the right. The strip slides left as a whole by one bar for
/// each sample; only the newest bars grow in.
class _WavePainter extends CustomPainter {
  _WavePainter({
    required this.wave,
    required this.now,
    required this.color,
    required this.still,
    required Listenable repaint,
  }) : super(repaint: repaint);

  final _Wave wave;
  final Duration Function() now;
  final Color color;
  final bool still;

  @override
  void paint(Canvas canvas, Size size) {
    final time = now();
    final paint = Paint()..color = color;
    final newest = wave.samples.last.at;
    final slide = still || newest == null
        ? 0.0
        : _barStep *
              (1 -
                  ((time - newest).inMicroseconds / _sample.inMicroseconds)
                      .clamp(0.0, 1.0));
    var right = size.width + slide;
    for (final sample in wave.samples.reversed) {
      if (right <= 0) break;
      final to = math.max(_minScale, sample.value);
      final at = sample.at;
      final grown = still || at == null
          ? 1.0
          : beuiEaseOut.transform(
              ((time - at).inMicroseconds / _barIn.inMicroseconds).clamp(
                0.0,
                1.0,
              ),
            );
      final scale = _minScale + (to - _minScale) * grown;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: Offset(right - _barWidth / 2, size.height / 2),
            width: _barWidth,
            height: size.height * scale,
          ),
          // The bar is scaled, not resized, so its round ends flatten with it.
          Radius.elliptical(_barWidth / 2, _barWidth / 2 * scale),
        ),
        paint,
      );
      right -= _barStep;
    }
  }

  @override
  bool shouldRepaint(_WavePainter old) =>
      old.color != color || old.still != still || old.wave != wave;
}

/// The bar's outline: the mic's circle in the middle at 0, and the control's
/// full width at 1. [size] is [_overshoot] wider than the control on each side.
RRect _barOutline(Size size, double t) {
  final closed = math.max(0.0, size.width / 2 - _radius);
  final inset = (closed + (_overshoot - closed) * t).clamp(0.0, size.width / 2);
  return RRect.fromLTRBR(
    inset,
    0,
    size.width - inset,
    size.height,
    const Radius.circular(_radius),
  );
}

class _BarPainter extends CustomPainter {
  const _BarPainter(this.t, {required this.fill, required this.border});

  final double t;
  final Color fill;
  final Color border;

  @override
  void paint(Canvas canvas, Size size) {
    final outline = _barOutline(size, t);
    canvas.drawRRect(outline, Paint()..color = fill);
    canvas.drawDRRect(outline, outline.deflate(1), Paint()..color = border);
  }

  @override
  bool shouldRepaint(_BarPainter old) =>
      old.t != t || old.fill != fill || old.border != border;
}

class _BarClipper extends CustomClipper<RRect> {
  const _BarClipper(this.t);

  final double t;

  @override
  RRect getClip(Size size) => _barOutline(size, t).deflate(1);

  @override
  bool shouldReclip(_BarClipper old) => old.t != t;
}
