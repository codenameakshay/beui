import 'dart:async';
import 'dart:math' as math;

import 'package:clock/clock.dart';
import 'package:flutter/widgets.dart';

import '../../locale/beui_locale.dart';
import '../../sound/sound_provider.dart';
import '../../sound/sounds.dart';
import '../../theme/beui_colors.dart';
import '../../tokens/motion.dart';
import '../_announcer.dart';
import '../_engine.dart';
import '../digit_swap.dart';
import '../_svg_path.dart';
import '../text_morph.dart';
import '_micro_button.dart';

/// English strings for [BeuiResendButton]. Override per instance with `labels`, or
/// app-wide with `BeuiLocaleProvider` under the `ResendButton` namespace.
const beuiResendButtonMessages = <String, String>{
  'resend': 'Resend code',
  'cooldown': 'Resend in {time}',
  'sending': 'Sending',
  'sent': 'Code sent',
  'wait': 'Available in {time}',
  'available': 'You can resend the code now',
};

// Checks the clock a few times a second, so a late timer never skips a digit.
const _tickMs = 200;
// Sending shows at least this long, so a fast request still reads as one.
const _sendingMs = 500;
// How long Code sent holds before the next cooldown starts.
const _sentMs = 1200;

const _exit = CurvedMotion(Duration(milliseconds: 120), beuiEaseOut);
// The countdown growing in or out beside the label, as the pill resizes.
const _resizeDuration = Duration(milliseconds: 240);
const _spinTurn = Duration(milliseconds: 800);
// The arrow's full turn as the button wakes, and the check's pop on sent:
// softer than the shared springs so the overshoot and wobble read.
const _wakeSpring = SpringMotion(
  SpringDescription(mass: 0.8, stiffness: 300, damping: 12),
);
const _popSpring = SpringMotion(
  SpringDescription(mass: 0.6, stiffness: 520, damping: 14),
);

/// Lucide `rotate-cw` and `loader-circle` and `check`, exact.
final _rotateCwPaths = [
  beuiSvgPath('M21 12a9 9 0 1 1-9-9c2.52 0 4.93 1 6.74 2.74L21 8'),
  beuiSvgPath('M21 3v5h-5'),
];
final _loaderPaths = [beuiSvgPath('M21 12a9 9 0 1 1-6.219-8.56')];
final _checkPaths = [beuiSvgPath('M20 6 9 17l-5-5')];

enum _Phase { cooling, ready, sending, sent }

String _formatTime(int total) {
  final minutes = total ~/ 60;
  final rest = total % 60;
  return '$minutes:${rest.toString().padLeft(2, '0')}';
}

/// A resend-code button that is its own timer. During the cooldown a primary
/// tint charges across the pill from left to right while the seconds count
/// down. Fully charged, the button turns solid primary, the arrow turns a full
/// turn and the label reads Resend code. Pressing shows a spinner while the code
/// sends, pops a check with Code sent, then charges again.
///
/// The countdown reads the wall clock from `package:clock` on every tick, so it
/// stays right after the app has been in the background.
class BeuiResendButton extends StatefulWidget {
  /// Creates a resend button.
  const BeuiResendButton({
    this.seconds = 30,
    this.onResend,
    this.startOnMount = true,
    this.onAvailable,
    this.labels,
    this.sound = false,
    super.key,
  });

  /// Length of the cooldown, in seconds. Default: 30.
  final int seconds;

  /// Sends the code again. Return a future to show Sending until it settles;
  /// Code sent shows once it completes, then the cooldown restarts. A future
  /// that throws returns the button to Resend code.
  final FutureOr<void> Function()? onResend;

  /// Start in the cooldown, as right after the first code was sent. Default:
  /// true.
  final bool startOnMount;

  /// Called once the cooldown ends and the button can be pressed again.
  final VoidCallback? onAvailable;

  /// Overrides for built-in strings, keyed as in `ResendButton`.
  final Map<String, String>? labels;

  /// Plays a send on press and a ping once it can resend. Off by default.
  final bool sound;

  @override
  State<BeuiResendButton> createState() => _BeuiResendButtonState();
}

class _BeuiResendButtonState extends State<BeuiResendButton>
    with TickerProviderStateMixin {
  late _Phase _phase = widget.startOnMount ? _Phase.cooling : _Phase.ready;
  late int _total = widget.seconds;
  late int _remaining = widget.seconds;
  late DateTime _end;
  String _announcement = '';
  Timer? _tick;
  Timer? _settleTimer;
  bool _hovered = false;
  // Fills the charge across the cooldown; linear, so it never eases. Created
  // in initState, so dispose never builds it for the first time.
  late final AnimationController _charge;

  @override
  void initState() {
    super.initState();
    _charge = AnimationController(
      vsync: this,
      duration: Duration(seconds: widget.seconds),
      value: widget.startOnMount ? 0 : 1,
    );
    if (widget.startOnMount) _beginCooldown();
  }

  @override
  void dispose() {
    _tick?.cancel();
    _settleTimer?.cancel();
    _charge.dispose();
    super.dispose();
  }

  bool get _reduce => MediaQuery.disableAnimationsOf(context);

  /// Starts a cooldown from [widget.seconds]. The end time is read from the
  /// clock once, and each tick reads the clock again.
  void _beginCooldown() {
    _total = widget.seconds;
    _remaining = _total;
    _end = clock.now().add(Duration(seconds: _total));
    _phase = _Phase.cooling;
    _charge
      ..duration = Duration(seconds: _total)
      ..forward(from: 0);
    _tick?.cancel();
    _tick = Timer.periodic(const Duration(milliseconds: _tickMs), (_) {
      _check();
    });
  }

  void _check() {
    final left = math.max(
      0,
      (_end.difference(clock.now()).inMilliseconds / 1000).ceil(),
    );
    if (!mounted) return;
    if (left > 0) {
      if (left != _remaining) setState(() => _remaining = left);
      return;
    }
    _tick?.cancel();
    _tick = null;
    final available = BeuiTranslator.of(
      context,
      'ResendButton',
      beuiResendButtonMessages,
      widget.labels,
    )('available');
    setState(() {
      _remaining = 0;
      _phase = _Phase.ready;
      _announcement = available;
    });
    if (widget.sound) {
      beuiPlaySound(context, BeuiSounds.ping, enabled: true);
    }
    widget.onAvailable?.call();
  }

  void _confirmSent(BeuiTranslator t) {
    setState(() {
      _phase = _Phase.sent;
      _announcement = t('sent');
    });
    _settleTimer?.cancel();
    _settleTimer = Timer(const Duration(milliseconds: _sentMs), () {
      if (!mounted) return;
      setState(() => _beginCooldown());
    });
  }

  Future<void> _resend(BeuiTranslator t) async {
    if (_phase != _Phase.ready) return;
    setState(() => _announcement = '');
    if (widget.sound) {
      beuiPlaySound(context, BeuiSounds.send, enabled: true);
    }
    final result = widget.onResend?.call();
    if (result is! Future<void>) {
      _confirmSent(t);
      return;
    }
    setState(() => _phase = _Phase.sending);
    final started = clock.now();
    try {
      await result;
    } catch (_) {
      if (mounted) setState(() => _phase = _Phase.ready);
      return;
    }
    if (!mounted) return;
    final elapsed = clock.now().difference(started).inMilliseconds;
    final wait = math.max(0, _sendingMs - elapsed);
    _settleTimer?.cancel();
    _settleTimer = Timer(Duration(milliseconds: wait), () {
      if (mounted) _confirmSent(t);
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = BeuiTranslator.of(
      context,
      'ResendButton',
      beuiResendButtonMessages,
      widget.labels,
    );
    final reduce = _reduce;
    final colors = BeuiColors.resolve(context);
    final phase = _phase;
    final ready = phase == _Phase.ready;
    final filled = phase != _Phase.cooling;
    final cooling = phase == _Phase.cooling;
    final time = _formatTime(_remaining);
    final parts = t('cooldown').split('{time}');
    final before = parts.first;
    final after = parts.length > 1 ? parts[1] : '';
    final text = switch (phase) {
      _Phase.cooling => before,
      _Phase.sending => t('sending'),
      _Phase.sent => t('sent'),
      _Phase.ready => t('resend'),
    };

    final ink = filled ? colors.primaryForeground : colors.mutedForeground;

    final pill = AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      curve: Curves.ease,
      height: 40,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      decoration: BoxDecoration(
        color: filled
            ? colors.primary.withValues(
                alpha: colors.primary.a * (ready && _hovered ? 0.9 : 1),
              )
            : colors.foreground.withValues(alpha: 0.04),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(
          color: filled ? colors.primary : colors.borderStrong,
        ),
      ),
      child: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.centerLeft,
        children: [
          // The charge: a primary tint filling the pill from the left as the
          // cooldown runs. Reduced motion steps it once a second instead.
          // It covers the whole pill: past the 16px padding and the 1px border.
          Positioned.fill(
            left: -17,
            right: -17,
            top: -1,
            bottom: -1,
            child: AnimatedOpacity(
              opacity: cooling ? 1 : 0,
              duration: const Duration(milliseconds: 160),
              child: AnimatedBuilder(
                animation: _charge,
                builder: (context, _) {
                  final fill = reduce
                      ? (_total > 0 ? 1 - _remaining / _total : 1.0)
                      : _charge.value;
                  // Clipped from the right, so the pill's own rounding stays.
                  return ClipRect(
                    clipper: _ChargeClipper(fill.clamp(0.0, 1.0)),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: colors.primary.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: const SizedBox.expand(),
                    ),
                  );
                },
              ),
            ),
          ),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox.square(
                dimension: 16,
                child: MicroSwitch(
                  id: switch (phase) {
                    _Phase.cooling || _Phase.ready => 'arrow',
                    _Phase.sending => 'spinner',
                    _Phase.sent => 'check',
                  },
                  enter: phase == _Phase.sent ? _popSpring : beuiSpringSwap,
                  exit: _exit,
                  face: (p) => _slot(
                    phase: phase,
                    ink: ink,
                    ready: ready,
                    reduce: reduce,
                    progress: p,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              BeuiTextMorph(
                text,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                  color: ink,
                ),
              ),
              AnimatedSize(
                duration: _resizeDuration,
                curve: beuiEaseOut,
                alignment: Alignment.centerLeft,
                child: cooling
                    ? AnimatedOpacity(
                        opacity: 1,
                        duration: const Duration(milliseconds: 160),
                        child: DefaultTextStyle.merge(
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w500,
                            color: colors.foreground,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              BeuiDigitSwap(
                                value: time,
                                direction: BeuiDigitSwapDirection.down,
                              ),
                              if (after.isNotEmpty) Text(after),
                            ],
                          ),
                        ),
                      )
                    : const SizedBox.shrink(),
              ),
            ],
          ),
        ],
      ),
    );

    return Stack(
      clipBehavior: Clip.none,
      children: [
        MicroPressable(
          label: t('resend'),
          hint: cooling ? t('wait', {'time': time}) : null,
          borderRadius: BorderRadius.circular(999),
          // Only a ready button presses; the others hold still.
          pressScale: ready ? 0.95 : 1,
          available: ready,
          onHoverChanged: (value) => setState(() => _hovered = value),
          onActivate: () => _resend(t),
          child: pill,
        ),
        // Speaks when the button wakes and when a code is sent, never each
        // second.
        BeuiAnnouncer(_announcement),
      ],
    );
  }

  /// One face of the arrow, spinner or check slot. [progress] runs 0 to 1 as
  /// the face enters, and back down as it leaves.
  Widget _slot({
    required _Phase phase,
    required Color ink,
    required bool ready,
    required bool reduce,
    required double progress,
  }) {
    final shown = progress.clamp(0.0, 1.0);
    switch (phase) {
      case _Phase.cooling:
      case _Phase.ready:
        return Opacity(
          opacity: (ready ? 1.0 : 0.5) * shown,
          child: Transform.scale(
            scale: reduce ? 1 : 0.5 + 0.5 * progress,
            child: MicroTween(
              target: ready && !reduce ? 360 : 0,
              motion: ready
                  ? _wakeSpring
                  : const CurvedMotion(Duration.zero, beuiEaseOut),
              reduce: reduce,
              builder: (context, turn) => Transform.rotate(
                angle: turn * math.pi / 180,
                child: MicroGlyph(
                  paths: _rotateCwPaths,
                  strokeColor: ink,
                  strokeWidth: 2.25,
                  size: 16,
                ),
              ),
            ),
          ),
        );
      case _Phase.sending:
        return Opacity(
          opacity: shown,
          child: Transform.scale(
            scale: reduce ? 1 : 0.5 + 0.5 * progress,
            child: _Spinner(color: ink, reduce: reduce),
          ),
        );
      case _Phase.sent:
        return Opacity(
          opacity: shown,
          child: Transform.rotate(
            // Reduced motion fades it in place.
            angle: reduce ? 0 : -math.pi / 4 * (1 - progress),
            child: Transform.scale(
              scale: reduce ? 1 : 0.3 + 0.7 * progress,
              child: MicroGlyph(
                paths: _checkPaths,
                strokeColor: ink,
                strokeWidth: 2.75,
                size: 16,
              ),
            ),
          ),
        );
    }
  }
}

/// Reveals the left [level] of a box: `clip-path: inset(0 100-level% 0 0)`.
class _ChargeClipper extends CustomClipper<Rect> {
  const _ChargeClipper(this.level);

  final double level;

  @override
  Rect getClip(Size size) =>
      Rect.fromLTWH(0, 0, size.width * level, size.height);

  @override
  bool shouldReclip(_ChargeClipper oldClipper) => oldClipper.level != level;
}

/// The arrow turning into a loader: one turn every 0.8s, evenly, so a spinner
/// never eases. Still under reduced motion.
class _Spinner extends StatefulWidget {
  const _Spinner({required this.color, required this.reduce});

  final Color color;
  final bool reduce;

  @override
  State<_Spinner> createState() => _SpinnerState();
}

class _SpinnerState extends State<_Spinner>
    with SingleTickerProviderStateMixin {
  // Created in initState: with reduced motion, dispose would otherwise be the
  // first to touch it.
  late final AnimationController _turn;

  @override
  void initState() {
    super.initState();
    _turn = AnimationController(vsync: this, duration: _spinTurn);
    if (!widget.reduce) _turn.repeat();
  }

  @override
  void didUpdateWidget(_Spinner oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.reduce == oldWidget.reduce) return;
    if (widget.reduce) {
      _turn.stop();
      _turn.value = 0;
    } else {
      _turn.repeat();
    }
  }

  @override
  void dispose() {
    _turn.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RotationTransition(
      turns: _turn,
      child: MicroGlyph(
        paths: _loaderPaths,
        strokeColor: widget.color,
        strokeWidth: 2.25,
        size: 16,
      ),
    );
  }
}
