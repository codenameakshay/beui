import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../../locale/beui_locale.dart';
import '../../sound/sound_provider.dart';
import '../../sound/sounds.dart';
import '../../theme/beui_colors.dart';
import '../../tokens/motion.dart';
import '../_engine.dart';
import '../_svg_path.dart';
import '../digit_swap.dart';
import '_feedback_button.dart';

/// English strings for [BeuiNotificationBell]. Override per instance with `labels`, or
/// app-wide with `BeuiLocaleProvider` under the `NotificationBell` namespace.
const beuiNotificationBellMessages = <String, String>{
  'notifications': 'Notifications',
  'unread': 'Notifications, {count} unread',
};

// A bell's swing: wide at first, each pass a little smaller, settling at rest.
const _swingKeys = <double>[0, 18, -14, 10, -6, 3, 0];
// The clapper lags the bell, so it swings the other way.
const _clapperKeys = <double>[0, -2.5, 2.2, -1.4, 0.8, 0];
const _ringMs = 800;
// Reading them: a small nod, as if the bell were acknowledged.
const _nodKeys = <double>[0, -7, 3, 0];
const _nodMs = 400;
// A later notification bumps the badge that is already there.
const _bumpMs = 320;
const _bumpKeys = <double>[1, 1.25, 1];
// Ring waves pulse out on both sides as it swings.
const _waveMs = 600;
const _waveDrawMs = 300;
const _waveTimes = <double>[0, 0.35, 1];
const _waveOpacityKeys = <double>[0, 0.8, 0];
const _waveShift = 1.5;
const _badgeOut = CurvedMotion(Duration(milliseconds: 180), beuiEaseIn);

const _bellViewBox = 24.0;

/// A bell for unread notifications. Each new one swings the bell from its top
/// while the clapper lags behind and ring waves pulse out on both sides. The
/// badge pops in from the bell's shoulder, or bumps and rolls its count if it is
/// already showing. Pressing the bell clears the count: the badge shrinks back
/// into the bell and the bell gives a small nod.
///
/// Give [count] to control the count, and [onCountChange] to hear every change.
/// Leave it null and the widget counts for itself, from [defaultCount].
///
/// Reduced motion drops the swing, the waves, the bump and the nod. The count
/// still changes, and a new notification still plays its sound.
class BeuiNotificationBell extends StatefulWidget {
  /// Creates a notification bell.
  const BeuiNotificationBell({
    this.count,
    this.defaultCount = 0,
    this.onCountChange,
    this.max = 9,
    this.labels,
    this.sound = false,
    this.enabled = true,
    super.key,
  });

  /// The unread count, for controlled use. Null when uncontrolled.
  final int? count;

  /// The starting unread count when uncontrolled. Default: 0.
  final int defaultCount;

  /// Called with 0 when the bell is pressed, and with any count you set.
  final ValueChanged<int>? onCountChange;

  /// Counts above this show as `9+` (or `max+`).
  final int max;

  /// Overrides for any built-in string, for example translations. Keys are
  /// `notifications` and `unread`.
  final Map<String, String>? labels;

  /// Plays a small bell when the count goes up and a tap when it is cleared.
  /// Off by default. A `BeuiSoundProvider` can mute it app-wide.
  final bool sound;

  /// Whether the bell takes input.
  final bool enabled;

  @override
  State<BeuiNotificationBell> createState() => _BeuiNotificationBellState();
}

class _BeuiNotificationBellState extends State<BeuiNotificationBell>
    with TickerProviderStateMixin {
  late int _internal;
  // The count the widget last reacted to, so each change is seen once. Both are
  // set in initState, so the baseline is the widget as first built.
  late int _seen;
  // What the badge says. It keeps its last count while it shrinks away.
  String _badge = '';

  late final AnimationController _swing;
  late final AnimationController _nodCtl;
  late final AnimationController _wave;
  late final AnimationController _bumpCtl;

  int get _count => widget.count ?? _internal;

  @override
  void initState() {
    super.initState();
    _swing = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: _ringMs),
    );
    _nodCtl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: _nodMs),
    );
    _wave = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: _waveMs),
    );
    _bumpCtl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: _bumpMs),
    );
    _internal = widget.defaultCount;
    _seen = _count;
  }

  @override
  void didUpdateWidget(BeuiNotificationBell oldWidget) {
    super.didUpdateWidget(oldWidget);
    _react();
  }

  @override
  void dispose() {
    _swing.dispose();
    _nodCtl.dispose();
    _wave.dispose();
    _bumpCtl.dispose();
    super.dispose();
  }

  /// Reacts to any change of count, whoever made it.
  void _react() {
    final count = _count;
    if (count == _seen) return;
    final reduce = MediaQuery.disableAnimationsOf(context);
    if (count > _seen) {
      beuiPlaySound(context, BeuiSounds.notify, enabled: widget.sound);
      if (!reduce) {
        _swing.forward(from: 0);
        _wave.forward(from: 0);
        if (_seen > 0) _bumpCtl.forward(from: 0);
      }
    } else if (count == 0 && !reduce) {
      _nodCtl.forward(from: 0);
    }
    _seen = count;
  }

  void _onPressed() {
    if (!widget.enabled || _count == 0) return;
    beuiPlaySound(context, BeuiSounds.tap, enabled: widget.sound);
    if (widget.count == null) {
      setState(() => _internal = 0);
    }
    widget.onCountChange?.call(0);
    _react();
  }

  @override
  Widget build(BuildContext context) {
    final t = BeuiTranslator.of(
      context,
      'NotificationBell',
      beuiNotificationBellMessages,
      widget.labels,
    );
    final colors = BeuiColors.resolve(context);
    final count = _count;
    if (count > 0) {
      _badge = count > widget.max ? '${widget.max}+' : '$count';
    }
    final label = count > 0
        ? t('unread', {'count': count})
        : t('notifications');
    final reduce = MediaQuery.disableAnimationsOf(context);

    return FeedbackButtonShell(
      label: label,
      enabled: widget.enabled,
      onActivate: _onPressed,
      pressScale: 0.92,
      focusRadius: BorderRadius.circular(999),
      builder: (context, state) {
        return SizedBox(
          width: 40,
          height: 40,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: state.hovered
                  ? colors.muted.withValues(alpha: 0.60)
                  : const Color(0x00000000),
              border: Border.all(color: colors.border),
              borderRadius: BorderRadius.circular(999),
            ),
            child: Stack(
              clipBehavior: Clip.none,
              alignment: Alignment.center,
              children: [
                AnimatedBuilder(
                  animation: Listenable.merge([_swing, _nodCtl, _wave]),
                  builder: (context, _) => SizedBox(
                    width: 20,
                    height: 20,
                    child: CustomPaint(
                      painter: _BellPainter(
                        color: colors.foreground,
                        rotation: _bellAngle(reduce),
                        clapperX: _clapperX(reduce),
                        waves: reduce ? null : _waves(),
                      ),
                    ),
                  ),
                ),
                // The badge sits on the bell's shoulder, top right.
                Positioned(
                  // -2px from the inside of the 1px border.
                  top: -1,
                  right: -1,
                  child: SingleMotionBuilder(
                    value: count > 0 ? 1 : 0,
                    // Pops out on the spring, and shrinks back in quickly.
                    motion: count > 0 ? beuiSpringPress : _badgeOut,
                    builder: (context, pose, _) {
                      final p = reduce ? (count > 0 ? 1.0 : 0.0) : pose;
                      return Transform.translate(
                        offset: reduce
                            ? Offset.zero
                            : Offset(-6 * (1 - p), 6 * (1 - p)),
                        child: Opacity(
                          opacity: p.clamp(0.0, 1.0),
                          child: Transform.scale(
                            scale: math.max(0.0, p),
                            alignment: Alignment.bottomLeft,
                            child: AnimatedBuilder(
                              animation: _bumpCtl,
                              builder: (context, child) => Transform.scale(
                                scale: reduce
                                    ? 1
                                    : feedbackKeyframe(
                                        _bumpCtl.value,
                                        _bumpKeys,
                                        curves: const <Curve>[beuiEaseOut],
                                      ),
                                child: child,
                              ),
                              child: _Badge(
                                label: _badge,
                                background: colors.background,
                                destructive: colors.destructive,
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  double _bellAngle(bool reduce) {
    if (reduce) return 0;
    final swing = feedbackKeyframe(
      _swing.value,
      _swingKeys,
      curves: const <Curve>[beuiEaseOut],
    );
    final nod = feedbackKeyframe(
      _nodCtl.value,
      _nodKeys,
      curves: const <Curve>[beuiEaseOut],
    );
    return swing + nod;
  }

  double _clapperX(bool reduce) {
    if (reduce) return 0;
    return feedbackKeyframe(
      _swing.value,
      _clapperKeys,
      curves: const <Curve>[beuiEaseOut],
    );
  }

  /// The two waves, as (pathLength, opacity, shift) for the left and right.
  List<_Wave> _waves() {
    final seconds = feedbackSeconds(_wave);
    final opacity = feedbackKeyframe(
      _wave.value,
      _waveOpacityKeys,
      times: _waveTimes,
      curves: const <Curve>[beuiEaseOut, beuiEaseOut],
    );
    final draw = beuiEaseOut.transform(
      math.min(seconds / (_waveDrawMs / 1000), 1),
    );
    final shift =
        _waveShift *
        beuiEaseOut.transform(seconds / (_waveMs / 1000)).clamp(0.0, 1.0);
    return [
      _Wave(length: draw, opacity: opacity, shift: -shift),
      _Wave(length: draw, opacity: opacity, shift: shift),
    ];
  }
}

class _Wave {
  const _Wave({
    required this.length,
    required this.opacity,
    required this.shift,
  });

  final double length;
  final double opacity;
  final double shift;
}

/// The badge: the count in a destructive pill, ringed in the page colour.
class _Badge extends StatelessWidget {
  const _Badge({
    required this.label,
    required this.background,
    required this.destructive,
  });

  final String label;
  final Color background;
  final Color destructive;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 18,
      constraints: const BoxConstraints(minWidth: 18),
      padding: const EdgeInsets.symmetric(horizontal: 4),
      decoration: BoxDecoration(
        color: destructive,
        borderRadius: BorderRadius.circular(999),
        boxShadow: [BoxShadow(color: background, spreadRadius: 2)],
      ),
      // Centred in the pill, at the pill's width and height. glyphStyle, not
      // style: a full style would drop the theme's font.
      child: Center(
        widthFactor: 1,
        child: BeuiDigitSwap(
          value: label,
          direction: BeuiDigitSwapDirection.up,
          glyphStyle: const TextStyle(
            fontSize: 11,
            height: 1,
            fontWeight: FontWeight.w500,
            color: Color(0xFFFFFFFF),
            fontFeatures: [FontFeature.tabularFigures()],
          ),
        ),
      ),
    );
  }
}

/// Paints the bell from its SVG paths in a 24-unit box: the bell body and
/// clapper turn about the top of the bell, and the ring waves pulse out.
class _BellPainter extends CustomPainter {
  _BellPainter({
    required this.color,
    required this.rotation,
    required this.clapperX,
    required this.waves,
  });

  final Color color;
  final double rotation;
  final double clapperX;
  final List<_Wave>? waves;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / _bellViewBox);
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..isAntiAlias = true;

    // The waves sit behind the bell.
    final list = waves;
    if (list != null) {
      final arcLeft = beuiSvgPath('M3.5 3.5A9 9 0 0 0 1.5 9');
      final arcRight = beuiSvgPath('M20.5 3.5A9 9 0 0 1 22.5 9');
      for (final (index, path) in [arcLeft, arcRight].indexed) {
        final wave = list[index];
        if (wave.opacity <= 0 || wave.length <= 0) continue;
        canvas.save();
        canvas.translate(wave.shift, 0);
        canvas.drawPath(
          feedbackPathRange(path, 0, wave.length),
          Paint.from(stroke)
            ..color = color.withValues(
              alpha: color.a * wave.opacity.clamp(0.0, 1.0),
            ),
        );
        canvas.restore();
      }
    }

    // The bell hangs from the middle of its top edge.
    canvas.save();
    canvas.translate(12, 2);
    canvas.rotate(rotation * math.pi / 180);
    canvas.translate(-12, -2);
    canvas.drawPath(
      beuiSvgPath('M6 8a6 6 0 0 1 12 0c0 7 3 9 3 9H3s3-2 3-9'),
      stroke,
    );
    canvas.save();
    canvas.translate(clapperX, 0);
    canvas.drawPath(beuiSvgPath('M10.3 21a1.94 1.94 0 0 0 3.4 0'), stroke);
    canvas.restore();
    canvas.restore();
  }

  // The waves are a fresh list each frame, so repaint whenever asked.
  @override
  bool shouldRepaint(_BellPainter old) => true;
}
