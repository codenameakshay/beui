import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../../locale/beui_locale.dart';
import '../../sound/sound_provider.dart';
import '../../sound/sounds.dart';
import '../../theme/beui_colors.dart';
import '../../tokens/motion.dart';
import '../_svg_path.dart';
import '../text_morph.dart';
import '_feedback_button.dart';

/// English strings for [BeuiLockToggle]. Override per instance with `labels`, or
/// app-wide with `BeuiLocaleProvider` under the `LockToggle` namespace.
const beuiLockToggleMessages = <String, String>{
  'lock': 'Lock',
  'locked': 'Locked',
  'unlocked': 'Unlocked',
};

// How far the shackle lifts clear of the body, how far it swings open on its
// right leg, and how far it overshoots when it drops home.
const _lift = -3.5;
const _swingDeg = -34.0;
const _seat = 1.0;
// Locking: swing back over the body, drop in past home, settle (0.5s).
const _closeMs = 500;
const _closeTimes = <double>[0, 0.42, 0.7, 1];
// Unlocking: a short press down, pop up, then swing open (0.46s).
const _openMs = 460;
const _openTimes = <double>[0, 0.14, 0.42, 1];
// The body knocks down as the shackle seats.
const _knockTimes = <double>[0, 0.62, 0.78, 1];
// The body fills once the shackle has seated, and the key turns after.
const _fillDelayMs = 300;
const _fillMs = 200;
const _twistMs = 340;
const _twistDelayMs = 340;
// The timeline runs as long as the longest part.
const _totalMs = 700;

const _shackleOrigin = Offset(16, 11);
const _keyholeOrigin = Offset(12, 15.25);

/// A padlock toggle. Locking swings the shackle back over the body and drops it
/// in with a knock, then the body fills solid around a cut-out keyhole and the
/// key turns. Unlocking turns the key back, drains the fill, and pops the
/// shackle up and open, while the label morphs between Locked and Unlocked.
///
/// Give [locked] to control it, and [onLockedChange] to hear each press. Leave
/// it null and the widget keeps its own state, from [defaultLocked].
///
/// Reduced motion keeps the fill, the keyhole and the label, with no movement.
class BeuiLockToggle extends StatefulWidget {
  /// Creates a lock toggle.
  const BeuiLockToggle({
    this.locked,
    this.defaultLocked = true,
    this.onLockedChange,
    this.showLabel = true,
    this.labels,
    this.sound = false,
    this.enabled = true,
    super.key,
  });

  /// Whether the padlock is locked, for controlled use. Null when uncontrolled.
  final bool? locked;

  /// Whether it starts locked when uncontrolled. Default: true.
  final bool defaultLocked;

  /// Called with the next state when the padlock is toggled.
  final ValueChanged<bool>? onLockedChange;

  /// Shows Locked or Unlocked next to the padlock.
  final bool showLabel;

  /// Overrides for any built-in string, for example translations. Keys are
  /// `lock`, `locked` and `unlocked`.
  final Map<String, String>? labels;

  /// Plays a low press on lock and a light tap on unlock. Off by default. A
  /// `BeuiSoundProvider` can mute it app-wide.
  final bool sound;

  /// Whether the toggle takes input.
  final bool enabled;

  @override
  State<BeuiLockToggle> createState() => _BeuiLockToggleState();
}

class _BeuiLockToggleState extends State<BeuiLockToggle>
    with TickerProviderStateMixin {
  // Both set in initState, so the baseline is the widget as first built.
  late bool _internal;
  late bool _seen;

  // Every part of the change, over one timeline. It starts done, so the
  // first state shows without moving.
  late final AnimationController _change;

  bool get _locked => widget.locked ?? _internal;

  @override
  void initState() {
    super.initState();
    _change = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: _totalMs),
      value: 1,
    );
    _internal = widget.defaultLocked;
    _seen = _locked;
  }

  @override
  void didUpdateWidget(BeuiLockToggle oldWidget) {
    super.didUpdateWidget(oldWidget);
    _react();
  }

  @override
  void dispose() {
    _change.dispose();
    super.dispose();
  }

  /// Plays each change once, whoever made it.
  void _react() {
    if (_locked == _seen) return;
    _seen = _locked;
    if (MediaQuery.disableAnimationsOf(context)) {
      _change.value = 1;
    } else {
      _change.forward(from: 0);
    }
  }

  void _onPressed() {
    if (!widget.enabled) return;
    final next = !_locked;
    beuiPlaySound(
      context,
      next ? BeuiSounds.press : BeuiSounds.tap,
      enabled: widget.sound,
    );
    if (widget.locked == null) setState(() => _internal = next);
    widget.onLockedChange?.call(next);
    _react();
  }

  @override
  Widget build(BuildContext context) {
    final t = BeuiTranslator.of(
      context,
      'LockToggle',
      beuiLockToggleMessages,
      widget.labels,
    );
    final colors = BeuiColors.resolve(context);
    final reduce = MediaQuery.disableAnimationsOf(context);
    final locked = _locked;
    final showLabel = widget.showLabel;
    return FeedbackButtonShell(
      label: t('lock'),
      enabled: widget.enabled,
      toggled: locked,
      onActivate: _onPressed,
      pressScale: 0.95,
      focusRadius: BorderRadius.circular(999),
      builder: (context, state) {
        final Color fill;
        final Color edge;
        final Color text;
        if (locked) {
          fill = colors.primary.withValues(alpha: 0.10);
          edge = colors.primary.withValues(alpha: 0.30);
          text = colors.primary;
        } else {
          fill = state.hovered
              ? colors.muted.withValues(alpha: 0.60)
              : const Color(0x00000000);
          edge = colors.border;
          text = state.hovered ? colors.foreground : colors.mutedForeground;
        }
        return AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          curve: beuiEaseOut,
          height: 36,
          width: showLabel ? null : 36,
          padding: EdgeInsets.only(
            left: showLabel ? 10 : 0,
            right: showLabel ? 8 : 0,
          ),
          // Centre the icon only when the width is fixed; with a label the pill
          // sizes to its row, and a centre alignment would fill the parent.
          alignment: showLabel ? null : Alignment.center,
          decoration: BoxDecoration(
            color: fill,
            border: Border.all(color: edge),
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
                    animation: _change,
                    builder: (context, _) => CustomPaint(
                      painter: _LockPainter(
                        color: text,
                        locked: locked,
                        reduce: reduce,
                        seconds: feedbackSeconds(_change),
                      ),
                    ),
                  ),
                ),
                if (showLabel)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    child: BeuiTextMorph(t(locked ? 'locked' : 'unlocked')),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// The padlock, drawn from its SVG paths in a 24-unit box.
class _LockPainter extends CustomPainter {
  _LockPainter({
    required this.color,
    required this.locked,
    required this.reduce,
    required this.seconds,
  });

  final Color color;
  final bool locked;
  final bool reduce;
  final double seconds;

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

    // Lock and unlock move the shackle along different keyframes.
    final lockP = seconds / (_closeMs / 1000);
    final openP = seconds / (_openMs / 1000);
    double shackleY;
    double shackleRot;
    if (reduce) {
      shackleY = 0;
      shackleRot = locked ? 0 : _swingDeg;
    } else if (locked) {
      shackleY = feedbackKeyframe(
        lockP.clamp(0.0, 1.0),
        const [_lift, _lift, _seat, 0],
        times: _closeTimes,
        curves: const <Curve>[beuiEaseOut],
      );
      shackleRot = feedbackKeyframe(
        lockP.clamp(0.0, 1.0),
        const [_swingDeg, 0, 0, 0],
        times: _closeTimes,
        curves: const <Curve>[beuiEaseOut],
      );
    } else {
      shackleY = feedbackKeyframe(
        openP.clamp(0.0, 1.0),
        const [0, 0.75, _lift, _lift],
        times: _openTimes,
        curves: const <Curve>[beuiEaseOut],
      );
      shackleRot = feedbackKeyframe(
        openP.clamp(0.0, 1.0),
        const [0, 0, 0, _swingDeg],
        times: _openTimes,
        curves: const <Curve>[beuiEaseOut],
      );
    }

    // The body knocks down as the shackle seats, when it locks.
    final bodyY = (!reduce && locked)
        ? feedbackKeyframe(
            (seconds / (_closeMs / 1000)).clamp(0.0, 1.0),
            const [0, 0, 0.75, 0],
            times: _knockTimes,
            curves: const <Curve>[beuiEaseOut],
          )
        : 0.0;

    // The key turns a quarter and back: clockwise to lock, back to open.
    final twistStart = locked ? _twistDelayMs / 1000 : 0.0;
    final twistP = reduce
        ? 0.0
        : feedbackWindow(seconds, twistStart, twistStart + _twistMs / 1000);
    final twist = reduce
        ? 0.0
        : feedbackKeyframe(
            twistP,
            [0, locked ? 90 : -90, 0],
            curves: const <Curve>[beuiEaseInOut],
          );

    // The body fills once the shackle has seated when locked, and drains when
    // unlocked, with the keyhole cut out of it either way.
    final fillStart = locked ? _fillDelayMs / 1000 : 0.0;
    final fillT = reduce
        ? (locked ? 1.0 : 0.0)
        : feedbackWindow(
            seconds,
            fillStart,
            fillStart + _fillMs / 1000,
            beuiEaseOut,
          );
    final fill = locked ? fillT : 1 - fillT;

    // The shackle is hinged on its right leg, where it meets the body.
    canvas.save();
    canvas.translate(0, shackleY);
    canvas.translate(_shackleOrigin.dx, _shackleOrigin.dy);
    canvas.rotate(shackleRot * math.pi / 180);
    canvas.translate(-_shackleOrigin.dx, -_shackleOrigin.dy);
    canvas.drawPath(beuiSvgPath('M8 11V7a4 4 0 0 1 8 0v4'), stroke);
    canvas.restore();

    // The body: a fill with the keyhole cut out, the outline, and the keyhole
    // drawn in ink while the body is open.
    canvas.save();
    canvas.translate(0, bodyY);
    final body = RRect.fromRectAndRadius(
      const Rect.fromLTWH(4.5, 11, 15, 10),
      const Radius.circular(2),
    );
    canvas.saveLayer(const Rect.fromLTWH(0, 0, 24, 24), Paint());
    canvas.drawRRect(
      body,
      Paint()
        ..color = color.withValues(alpha: color.a * fill.clamp(0.0, 1.0))
        ..style = PaintingStyle.fill,
    );
    _keyhole(
      canvas,
      Paint()
        ..blendMode = BlendMode.clear
        ..style = PaintingStyle.fill,
      Paint()
        ..blendMode = BlendMode.clear
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6
        ..strokeCap = StrokeCap.round,
      twist,
    );
    canvas.restore();
    canvas.drawRRect(body, stroke);
    final ink = (1 - fill).clamp(0.0, 1.0);
    if (ink > 0) {
      _keyhole(
        canvas,
        Paint()
          ..color = color.withValues(alpha: color.a * ink)
          ..style = PaintingStyle.fill,
        Paint()
          ..color = color.withValues(alpha: color.a * ink)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6
          ..strokeCap = StrokeCap.round,
        twist,
      );
    }
    canvas.restore();
  }

  /// The keyhole: a round head and a short stem, turned about the head.
  void _keyhole(Canvas canvas, Paint head, Paint stem, double turn) {
    canvas.save();
    canvas.translate(_keyholeOrigin.dx, _keyholeOrigin.dy);
    canvas.rotate(turn * math.pi / 180);
    canvas.translate(-_keyholeOrigin.dx, -_keyholeOrigin.dy);
    canvas.drawCircle(_keyholeOrigin, 1.5, head);
    canvas.drawPath(beuiSvgPath('M12 15.25v2.5'), stem);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_LockPainter old) =>
      old.color != color ||
      old.locked != locked ||
      old.reduce != reduce ||
      old.seconds != seconds;
}
