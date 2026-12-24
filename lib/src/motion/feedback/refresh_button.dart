import 'dart:async';
import 'dart:math' as math;

import 'package:clock/clock.dart';
import 'package:flutter/widgets.dart';

import '../../locale/beui_locale.dart';
import '../../sound/sound_provider.dart';
import '../../sound/sounds.dart';
import '../../theme/beui_colors.dart';
import '../../tokens/motion.dart';
import '../_svg_path.dart';
import '../text_morph.dart';
import '../_engine.dart';
import '_feedback_button.dart';

/// English strings for [BeuiRefreshButton]. Override per instance with `labels`, or
/// app-wide with `BeuiLocaleProvider` under the `RefreshButton` namespace.
const beuiRefreshButtonMessages = <String, String>{
  'refresh': 'Refresh',
  'refreshing': 'Refreshing',
  'updated': 'Updated',
};

// Spins at least this long, so a quick refresh still reads as one.
const _refreshingMs = 1100;
const _updatedMs = 1600;

// A short pull back before it goes, like winding a cord.
const _windDeg = -40.0;
const _windMs = 180;
// The first turn speeds up from rest, then the spin turns evenly.
const _spinUpMs = 500;
const _turnMs = 600;
// The spin coasts to a stop and lands upright.
const _settleMs = 650;
// While it works the arc breathes, long and short, like a spinner.
const _breatheMs = 1100;
// The arc's breath starts after the wind, and the arc closes over 0.3s.
const _arcCloseMs = 300;
// The check draws 280ms after a 60ms delay.
const _checkDelayMs = 60;
const _checkMs = 340;

const _arcPathViewBox = 24.0;

// The arrowhead tucks away as it spins, and clicks back in at the end.
const _tuckMs = 140;
const _clickMs = 160;
const _clickDelayMs = 300;

enum _RefreshPhase { idle, refreshing, settling, updated }

/// A refresh that finishes cleanly. Pressing winds the arrows back, then they
/// spin up from rest. While it works the arrowhead tucks away and the arc
/// breathes like a spinner. On finish the spin coasts to land upright, the arc
/// closes and the arrowhead clicks back in, then a check takes over as Refresh
/// morphs to Refreshing and Updated.
///
/// [onRefresh] runs the refresh. Return a future to keep spinning until it
/// completes. If it throws, the button goes back to Refresh.
///
/// Reduced motion keeps the colour and label changes, and shows the check
/// without spinning. The spin's ticker only runs while the button works.
class BeuiRefreshButton extends StatefulWidget {
  /// Creates a refresh button.
  const BeuiRefreshButton({
    this.onRefresh,
    this.labels,
    this.sound = false,
    this.enabled = true,
    super.key,
  });

  /// Runs the refresh. Return a future to keep spinning until it completes.
  final Future<void> Function()? onRefresh;

  /// Overrides for any built-in string, for example translations. Keys are
  /// `refresh`, `refreshing` and `updated`.
  final Map<String, String>? labels;

  /// Plays a tap on refresh and a crisp select once updated. Off by default. A
  /// `BeuiSoundProvider` can mute it app-wide.
  final bool sound;

  /// Whether the button takes input.
  final bool enabled;

  @override
  State<BeuiRefreshButton> createState() => _BeuiRefreshButtonState();
}

class _BeuiRefreshButtonState extends State<BeuiRefreshButton>
    with TickerProviderStateMixin {
  // Wind, then spin up: 0 to 0.18s winds, 0.18s to 0.68s spins up.
  late final AnimationController _wind;
  // The even turns, from 360 to 720 degrees, repeated while it works.
  late final AnimationController _loop;
  // The arc's breath, repeated while it works.
  late final AnimationController _breathe;
  late final AnimationController _settle;
  late final AnimationController _check;
  // The arc closes from where it was to a full ring, on its own 0.3s tween.
  late final AnimationController _arcClose;

  _RefreshPhase _phase = _RefreshPhase.idle;
  double _settleFrom = 0;
  double _settleTo = 0;
  double _arcFrom = 1;
  Timer? _waitTimer;
  Timer? _breatheTimer;
  Timer? _updatedTimer;

  @override
  void initState() {
    super.initState();
    // Built at mount, so disposing before the first refresh is safe.
    _wind = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: _windMs + _spinUpMs),
    );
    _loop = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: _turnMs),
    );
    _breathe = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: _breatheMs),
    );
    _settle = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: _settleMs),
    )..addStatusListener(_onSettled);
    _check = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: _checkMs),
    );
    _arcClose = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: _arcCloseMs),
    );
  }

  @override
  void dispose() {
    _waitTimer?.cancel();
    _breatheTimer?.cancel();
    _updatedTimer?.cancel();
    _settle.removeStatusListener(_onSettled);
    _wind.dispose();
    _loop.dispose();
    _breathe.dispose();
    _settle.dispose();
    _check.dispose();
    _arcClose.dispose();
    super.dispose();
  }

  /// The arc's length, 0 to 1: it breathes while working, once the wind has
  /// settled into the spin; it closes on its own tween once the work settles.
  double _arcLength() {
    switch (_phase) {
      case _RefreshPhase.idle:
      case _RefreshPhase.updated:
      case _RefreshPhase.settling:
        final closing = beuiEaseOut.transform(_arcClose.value);
        return _arcFrom + (1 - _arcFrom) * closing;
      case _RefreshPhase.refreshing:
        if (!_breathe.isAnimating) return 1;
        return feedbackKeyframe(
          _breathe.value,
          const [0.9, 0.3, 0.9],
          curves: const <Curve>[beuiEaseInOut],
        );
    }
  }

  void _onSettled(AnimationStatus status) {
    if (status == AnimationStatus.completed &&
        _phase == _RefreshPhase.settling &&
        mounted) {
      _enterUpdated();
    }
  }

  void _onWound(AnimationStatus status) {
    if (status == AnimationStatus.completed &&
        _phase == _RefreshPhase.refreshing &&
        mounted) {
      // From the top: the last refresh left it part way round.
      _loop
        ..value = 0
        ..repeat();
    }
  }

  void _stopSpin() {
    _breatheTimer?.cancel();
    _wind.stop();
    _loop.stop();
    _breathe.stop();
  }

  void _onPressed() {
    if (!widget.enabled || _phase != _RefreshPhase.idle) return;
    beuiPlaySound(context, BeuiSounds.tap, enabled: widget.sound);
    unawaited(_refresh());
  }

  Future<void> _refresh() async {
    final reduce = MediaQuery.disableAnimationsOf(context);
    final started = clock.now();
    setState(() => _phase = _RefreshPhase.refreshing);
    if (!reduce) {
      _wind.addStatusListener(_onWound);
      _wind.forward(from: 0);
      // The breath waits out the wind, as the source's delay does.
      _breatheTimer = Timer(const Duration(milliseconds: _windMs), () {
        if (mounted && _phase == _RefreshPhase.refreshing) {
          _breathe
            ..value = 0
            ..repeat();
        }
      });
    }
    try {
      await widget.onRefresh?.call();
    } catch (_) {
      if (!mounted) return;
      _wind.removeStatusListener(_onWound);
      _stopSpin();
      setState(() => _phase = _RefreshPhase.idle);
      return;
    }
    if (!mounted) return;
    final elapsed = clock.now().difference(started).inMilliseconds;
    _waitTimer = Timer(
      Duration(milliseconds: math.max(0, _refreshingMs - elapsed)),
      _beginSettle,
    );
  }

  void _beginSettle() {
    if (!mounted) return;
    _wind.removeStatusListener(_onWound);
    if (MediaQuery.disableAnimationsOf(context)) {
      _enterUpdated();
      return;
    }
    final from = _angle();
    // At least half a turn more, so the stop always reads as coasting.
    final to = (((from + 180) / 360).ceil()) * 360.0;
    _settleFrom = from;
    _settleTo = to;
    // The arc closes from wherever its breath has left it.
    _arcFrom = _arcLength();
    _stopSpin();
    setState(() => _phase = _RefreshPhase.settling);
    _arcClose.forward(from: 0);
    _settle.forward(from: 0);
  }

  void _enterUpdated() {
    _stopSpin();
    beuiPlaySound(context, BeuiSounds.select, enabled: widget.sound);
    setState(() => _phase = _RefreshPhase.updated);
    if (MediaQuery.disableAnimationsOf(context)) {
      _check.value = 1;
    } else {
      _check.forward(from: 0);
    }
    _updatedTimer = Timer(const Duration(milliseconds: _updatedMs), () {
      if (mounted) setState(() => _phase = _RefreshPhase.idle);
    });
  }

  /// The arrows' angle in degrees, from the phase and its timelines.
  double _angle() {
    switch (_phase) {
      case _RefreshPhase.idle:
        return 0;
      case _RefreshPhase.updated:
        return _settleTo;
      case _RefreshPhase.settling:
        final eased = beuiEaseOut.transform(_settle.value);
        return _settleFrom + (_settleTo - _settleFrom) * eased;
      case _RefreshPhase.refreshing:
        if (_wind.status == AnimationStatus.completed || _loop.isAnimating) {
          return 360 + 360 * _loop.value;
        }
        final s = feedbackSeconds(_wind);
        const windEnd = _windMs / 1000;
        if (s < windEnd) {
          return _windDeg * beuiEaseOut.transform(s / windEnd);
        }
        final spin = feedbackWindow(
          s,
          windEnd,
          (_windMs + _spinUpMs) / 1000,
          beuiEaseIn,
        );
        return _windDeg + (360 - _windDeg) * spin;
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = BeuiTranslator.of(
      context,
      'RefreshButton',
      beuiRefreshButtonMessages,
      widget.labels,
    );
    final colors = BeuiColors.resolve(context);
    final reduce = MediaQuery.disableAnimationsOf(context);
    final key = switch (_phase) {
      _RefreshPhase.idle => 'refresh',
      _RefreshPhase.updated => 'updated',
      _ => 'refreshing',
    };
    final idle = _phase == _RefreshPhase.idle;
    final updated = _phase == _RefreshPhase.updated;
    final busy =
        _phase == _RefreshPhase.refreshing || _phase == _RefreshPhase.settling;

    return FeedbackButtonShell(
      label: t(key),
      enabled: widget.enabled,
      onActivate: _onPressed,
      pressScale: idle ? 0.95 : null,
      focusRadius: BorderRadius.circular(999),
      builder: (context, state) {
        final Color border;
        final Color fill;
        final Color text;
        if (updated) {
          border = colors.primary.withValues(alpha: 0.30);
          fill = colors.primary.withValues(alpha: 0.10);
          text = colors.primary;
        } else if (busy) {
          border = colors.border;
          fill = const Color(0x00000000);
          text = colors.mutedForeground;
        } else {
          border = colors.border;
          fill = state.hovered
              ? colors.muted.withValues(alpha: 0.60)
              : const Color(0x00000000);
          text = colors.foreground;
        }
        return AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          curve: beuiEaseOut,
          height: 36,
          // No alignment: a container with one expands to fill a loose parent.
          padding: const EdgeInsets.only(left: 12, right: 10),
          decoration: BoxDecoration(
            color: fill,
            border: Border.all(color: border),
            borderRadius: BorderRadius.circular(999),
          ),
          child: DefaultTextStyle.merge(
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w500,
              color: text,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  width: 16,
                  height: 16,
                  child: AnimatedBuilder(
                    animation: Listenable.merge([
                      _wind,
                      _loop,
                      _breathe,
                      _settle,
                      _check,
                      _arcClose,
                    ]),
                    builder: (context, _) => _RefreshIcon(
                      angle: _angle(),
                      working: _phase == _RefreshPhase.refreshing && !reduce,
                      arcLength: _arcLength(),
                      updated: updated,
                      checkProgress: reduce
                          ? 1
                          : feedbackWindow(
                              feedbackSeconds(_check),
                              _checkDelayMs / 1000,
                              _checkMs / 1000,
                              beuiEaseOut,
                            ),
                      color: text,
                      reduce: reduce,
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: BeuiTextMorph(t(key)),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// One face of the icon slot: it springs up from 0.6 as it takes over, and
/// shrinks back to 0.6 over 140ms as it leaves.
class _Swap extends StatelessWidget {
  const _Swap({required this.shown, required this.reduce, required this.child});

  final bool shown;
  final bool reduce;
  final Widget child;

  @override
  Widget build(BuildContext context) => FeedbackAnimatedValue(
    value: shown ? 1 : 0,
    duration: Duration(milliseconds: shown ? 160 : 140),
    builder: (context, fade) => FeedbackSpring(
      value: shown || reduce ? 1 : 0,
      motion: shown
          ? beuiSpringPress
          : const CurvedMotion(Duration(milliseconds: 140), beuiEaseOut),
      builder: (context, pop) => Opacity(
        opacity: fade.clamp(0.0, 1.0),
        child: Transform.scale(scale: 0.6 + 0.4 * pop, child: child),
      ),
    ),
  );
}

/// The arrows, the check, and their motion, in the shared 16px icon slot.
class _RefreshIcon extends StatelessWidget {
  const _RefreshIcon({
    required this.angle,
    required this.working,
    required this.arcLength,
    required this.updated,
    required this.checkProgress,
    required this.color,
    required this.reduce,
  });

  /// Whether the swap only fades.

  final bool reduce;

  /// Degrees the arrows are turned by, about their centre.
  final double angle;

  /// Whether the arc is spinning. Its arrowhead tucks away while it is.
  final bool working;

  /// The arc's length, 0 to 1: breathing while it spins, closing once it settles.
  final double arcLength;

  /// Whether the check is showing in place of the arrows.
  final bool updated;

  /// How far the check's tick has drawn, 0 to 1.
  final double checkProgress;

  final Color color;

  @override
  Widget build(BuildContext context) {
    final arcLength = this.arcLength;
    final arc = beuiSvgPath('M21 12a9 9 0 1 1-2.64-6.36L21 8');
    final head = beuiSvgPath('M21 3v5h-5');
    final checkPath = feedbackPathRange(
      beuiSvgPath('M4.5 12.5l5 5L19.5 7'),
      0,
      checkProgress,
    );

    return Stack(
      clipBehavior: Clip.none,
      children: [
        _Swap(
          shown: !updated,
          reduce: reduce,
          child: Transform.rotate(
            angle: angle * math.pi / 180,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                FeedbackStrokes(
                  size: 16,
                  color: color,
                  strokeWidth: 2,
                  viewBox: _arcPathViewBox,
                  paths: [feedbackPathRange(arc, 0, arcLength)],
                ),
                // The arrowhead tucks away while it spins, scaling about its
                // outer corner, and clicks back in once the arc has landed.
                FeedbackAnimatedValue(
                  value: working ? 1 : 0,
                  duration: Duration(
                    milliseconds: working ? _tuckMs : _clickMs,
                  ),
                  curve: working ? beuiEaseIn : beuiEaseOut,
                  delay: Duration(
                    milliseconds: working ? _windMs : _clickDelayMs,
                  ),
                  builder: (context, tuck) => Opacity(
                    opacity: (1 - tuck).clamp(0.0, 1.0),
                    child: Transform.scale(
                      scale: 1 - 0.6 * tuck.clamp(0.0, 1.0),
                      alignment: const Alignment(0.75, -1 / 3),
                      child: FeedbackStrokes(
                        size: 16,
                        color: color,
                        strokeWidth: 2,
                        viewBox: _arcPathViewBox,
                        paths: [head],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        _Swap(
          shown: updated,
          reduce: reduce,
          child: FeedbackStrokes(
            size: 16,
            color: color,
            strokeWidth: 2.5,
            viewBox: _arcPathViewBox,
            paths: [checkPath],
          ),
        ),
      ],
    );
  }
}
