import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../locale/beui_locale.dart';
import '../../theme/beui_colors.dart';
import '../../tokens/motion.dart';
import '../_svg_path.dart';
import '../text_morph.dart';
import '../_engine.dart';
import '_feedback_button.dart';

/// English strings for [BeuiMessageStatus]. Override per instance with `labels`, or
/// app-wide with `BeuiLocaleProvider` under the `MessageStatus` namespace.
const beuiMessageStatusMessages = <String, String>{
  'sending': 'Sending',
  'sent': 'Sent',
  'delivered': 'Delivered',
  'read': 'Read',
};

// While it sends the ring creeps toward 85% and never quite gets there.
const _progressTarget = 0.85;
const _progressMs = 2400;
// On send the ring closes, then the badge fills and the check draws.
const _closeMs = 180;
const _fillDelayMs = 140;
const _fillMs = 160;
const _drawDelayMs = 240;
const _drawMs = 240;
const _tintMs = 300;
// For Read the colour lands on the back badge first, then the front.
const _readStaggerMs = 100;
const _popMs = 340;
const _fadeMs = 160;
const _quickOut = CurvedMotion(Duration(milliseconds: 120), beuiEaseIn);

// Badge geometry, in px: two 20px badges overlap by half when delivered.
const _badge = 20.0;
const _width = 30.0;
const _center = (_width - _badge) / 2;
const _front = _width - _badge;

/// The delivery state of a sent message.
enum BeuiMessageStatusValue {
  /// Still on its way: a ring fills while it sends.
  sending,

  /// Sent: the ring closes into a filled badge with a check.
  sent,

  /// Delivered: a second badge slides out from behind the first.
  delivered,

  /// Read: both badges take the primary colour, one after the other.
  read,
}

/// The delivery state of a sent message, as round badges. A progress ring fills
/// while it sends, then closes into a filled badge with a check for Sent. A
/// second badge slides out from behind it for Delivered, and both fill with the
/// accent colour, one after the other, when it is read.
///
/// With [showLabel] the words name the state, shown with the badges. Without it
/// the whole thing is one image named for its state.
///
/// Reduced motion keeps the colour changes and drops the movement and the pop.
class BeuiMessageStatus extends StatefulWidget {
  /// Creates a message status.
  const BeuiMessageStatus({
    required this.status,
    this.showLabel = false,
    this.labels,
    super.key,
  });

  /// The delivery stage. Moving forward animates the badges to the next state.
  final BeuiMessageStatusValue status;

  /// Shows the status as a word next to the badges.
  final bool showLabel;

  /// Overrides for any built-in string, for example translations. Keys are
  /// `sending`, `sent`, `delivered` and `read`.
  final Map<String, String>? labels;

  @override
  State<BeuiMessageStatus> createState() => _BeuiMessageStatusState();
}

class _BeuiMessageStatusState extends State<BeuiMessageStatus>
    with TickerProviderStateMixin {
  // The ring fills over 2.4s while sending, from empty.
  late final AnimationController _ring;
  // The ring closes from where it was to full when the send ends.
  late final AnimationController _close;
  double _closeFrom = 1;

  @override
  void initState() {
    super.initState();
    // Built at mount, so disposing before the first change is safe.
    _ring = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: _progressMs),
    );
    _close = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: _closeMs),
      value: 1,
    );
    if (widget.status == BeuiMessageStatusValue.sending) {
      _ring.forward(from: 0);
    }
  }

  @override
  void didUpdateWidget(BeuiMessageStatus oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.status == widget.status) return;
    if (widget.status == BeuiMessageStatusValue.sending) {
      _ring.forward(from: 0);
      return;
    }
    _closeFrom = oldWidget.status == BeuiMessageStatusValue.sending
        ? _progressTarget * beuiEaseOut.transform(_ring.value)
        : 1;
    _close.forward(from: 0);
  }

  @override
  void dispose() {
    _ring.dispose();
    _close.dispose();
    super.dispose();
  }

  /// The ring's length, 0 to 1, for the current state.
  double _ringLength(bool reduce) {
    if (reduce) {
      return widget.status == BeuiMessageStatusValue.sending
          ? _progressTarget
          : 1;
    }
    if (widget.status == BeuiMessageStatusValue.sending) {
      return _progressTarget * beuiEaseOut.transform(_ring.value);
    }
    return _closeFrom + (1 - _closeFrom) * beuiEaseOut.transform(_close.value);
  }

  @override
  Widget build(BuildContext context) {
    final t = BeuiTranslator.of(
      context,
      'MessageStatus',
      beuiMessageStatusMessages,
      widget.labels,
    );
    final colors = BeuiColors.resolve(context);
    final reduce = MediaQuery.disableAnimationsOf(context);
    final status = widget.status;
    final sending = status == BeuiMessageStatusValue.sending;
    final read = status == BeuiMessageStatusValue.read;
    final doubled = status == BeuiMessageStatusValue.delivered || read;
    final key = switch (status) {
      BeuiMessageStatusValue.sending => 'sending',
      BeuiMessageStatusValue.sent => 'sent',
      BeuiMessageStatusValue.delivered => 'delivered',
      BeuiMessageStatusValue.read => 'read',
    };
    final textColor = read ? colors.primary : colors.mutedForeground;

    final icon = AnimatedBuilder(
      animation: Listenable.merge([_ring, _close]),
      builder: (context, _) {
        final ringLength = _ringLength(reduce);
        return SizedBox(
          width: _width,
          height: _badge,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              // The back badge: tucked behind the front one until delivered.
              _DoubleBadge(
                shown: doubled,
                reduce: reduce,
                read: read,
                restColor: textColor,
                background: colors.background,
                primary: colors.primary,
                front: false,
                ringLength: 1,
                filled: true,
                delay: Duration.zero,
              ),
              // The front badge: centred alone, moves aside for the second.
              _DoubleBadge(
                shown: doubled,
                reduce: reduce,
                read: read,
                restColor: textColor,
                background: colors.background,
                primary: colors.primary,
                front: true,
                ringLength: ringLength,
                filled: !sending,
                delay: read
                    ? const Duration(milliseconds: _readStaggerMs)
                    : Duration.zero,
              ),
            ],
          ),
        );
      },
    );

    if (!widget.showLabel) {
      return Semantics(
        label: t(key),
        image: true,
        child: ExcludeSemantics(child: icon),
      );
    }
    return DefaultTextStyle.merge(
      style: TextStyle(fontSize: 14, color: textColor),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          ExcludeSemantics(child: icon),
          const SizedBox(width: 6),
          BeuiTextMorph(t(key)),
        ],
      ),
    );
  }
}

/// One of the two badges, placed by its slide. The back badge fades and
/// scales in from behind the front one; the front badge has the ring.
class _DoubleBadge extends StatelessWidget {
  const _DoubleBadge({
    required this.shown,
    required this.reduce,
    required this.read,
    required this.restColor,
    required this.background,
    required this.primary,
    required this.front,
    required this.ringLength,
    required this.filled,
    required this.delay,
  });

  /// Whether the second badge is out (Delivered or Read).
  final bool shown;

  /// Reduced motion: no slide, scale or pop.
  final bool reduce;

  /// Whether the message has been read.
  final bool read;

  /// The resting colour of the badge.
  final Color restColor;

  /// The page colour, for the halo that makes a stack read.
  final Color background;

  /// The accent the badge takes when read.
  final Color primary;

  /// Whether this is the front badge, the one with the ring.
  final bool front;

  /// How much of the progress ring to draw, 0 to 1.
  final double ringLength;

  /// Whether the disc and check are showing.
  final bool filled;

  /// How long the read colour waits before it lands.
  final Duration delay;

  @override
  Widget build(BuildContext context) {
    // The badges slide apart on the swap spring; the back one leaves quickly.
    return FeedbackSpring(
      value: shown ? 1 : 0,
      motion: shown || front ? beuiSpringSwap : _quickOut,
      builder: (context, slide) {
        final double x;
        final double scale;
        if (front) {
          x = _center + (_front - _center) * slide;
          scale = 1;
        } else {
          x = reduce ? 0 : _center * (1 - slide);
          scale = reduce ? 1 : 0.6 + 0.4 * slide;
        }
        final badge = _Badge(
          ring: front,
          ringLength: ringLength,
          filled: front ? filled : true,
          read: read,
          reduce: reduce,
          restColor: restColor,
          background: background,
          primary: primary,
          delay: delay,
        );
        return Transform.translate(
          offset: Offset(x, 0),
          child: front
              ? badge
              : FeedbackAnimatedValue(
                  value: shown ? 1 : 0,
                  duration: Duration(milliseconds: shown ? _fadeMs : 120),
                  curve: shown ? beuiEaseOut : beuiEaseIn,
                  builder: (context, fade) => Opacity(
                    opacity: fade.clamp(0.0, 1.0),
                    child: Transform.scale(scale: scale, child: badge),
                  ),
                ),
        );
      },
    );
  }
}

/// One round badge: an optional progress ring, then a filled disc with a check.
class _Badge extends StatefulWidget {
  const _Badge({
    required this.ring,
    required this.ringLength,
    required this.filled,
    required this.read,
    required this.reduce,
    required this.restColor,
    required this.background,
    required this.primary,
    required this.delay,
  });

  final bool ring;
  final double ringLength;
  final bool filled;
  final bool read;
  final bool reduce;
  final Color restColor;
  final Color background;
  final Color primary;
  final Duration delay;

  @override
  State<_Badge> createState() => _BadgeState();
}

class _BadgeState extends State<_Badge> with SingleTickerProviderStateMixin {
  // A pop of 1 to 1.16 to 1, as the colour lands.
  late final AnimationController _pop;
  Timer? _popTimer;

  @override
  void initState() {
    super.initState();
    _pop = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: _popMs),
    );
  }

  @override
  void didUpdateWidget(_Badge oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.read == widget.read) return;
    _popTimer?.cancel();
    if (!widget.read || widget.reduce) return;
    _popTimer = Timer(widget.delay, () {
      if (mounted) unawaited(_pop.forward(from: 0));
    });
  }

  @override
  void dispose() {
    _popTimer?.cancel();
    _pop.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduce = widget.reduce;
    final filled = widget.filled;
    // The ring closes first; the disc fills in, and the tick draws after it.
    return FeedbackAnimatedValue(
      value: widget.read ? 1 : 0,
      duration: const Duration(milliseconds: _tintMs),
      delay: widget.delay,
      builder: (context, tint) => FeedbackAnimatedValue(
        value: filled ? 1 : 0,
        duration: const Duration(milliseconds: _fillMs),
        delay: filled
            ? const Duration(milliseconds: _fillDelayMs)
            : Duration.zero,
        builder: (context, disc) => FeedbackDelayedValue<double>(
          value: filled ? 1 : 0,
          delay: filled && !reduce
              ? const Duration(milliseconds: _fillDelayMs)
              : Duration.zero,
          builder: (context, grown) => FeedbackSpring(
            value: grown,
            motion: filled ? beuiSpringPress : _quickOut,
            builder: (context, swell) => FeedbackAnimatedValue(
              value: filled ? 1 : 0,
              duration: Duration(milliseconds: filled ? _drawMs : 120),
              delay: filled
                  ? const Duration(milliseconds: _drawDelayMs)
                  : Duration.zero,
              builder: (context, check) => FeedbackAnimatedValue(
                // The track fades in and out over 160ms, as its FADE does.
                value: widget.ring && !filled ? 0.25 : 0,
                duration: const Duration(milliseconds: _fillMs),
                builder: (context, track) => AnimatedBuilder(
                  animation: _pop,
                  builder: (context, _) {
                    final popScale = widget.read && !reduce
                        ? feedbackKeyframe(
                            _pop.value,
                            const [1, 1.16, 1],
                            curves: const <Curve>[beuiEaseOut],
                          )
                        : 1.0;
                    final tinted = Color.lerp(
                      widget.restColor,
                      widget.primary,
                      tint.clamp(0.0, 1.0),
                    )!;
                    return Transform.scale(
                      scale: popScale,
                      child: CustomPaint(
                        size: const Size.square(_badge),
                        painter: _BadgePainter(
                          color: tinted,
                          background: widget.background,
                          ring: widget.ring,
                          ringLength: widget.ringLength,
                          trackOpacity: track.clamp(0.0, 1.0),
                          discScale: reduce ? 1 : swell,
                          discOpacity: reduce
                              ? (filled ? 1 : 0)
                              : disc.clamp(0.0, 1.0),
                          checkLength: reduce
                              ? (filled ? 1 : 0)
                              : check.clamp(0.0, 1.0),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Paints one badge in its 20px box: the ring track and progress, then the disc,
/// its halo and the check.
class _BadgePainter extends CustomPainter {
  _BadgePainter({
    required this.color,
    required this.background,
    required this.ring,
    required this.ringLength,
    required this.trackOpacity,
    required this.discScale,
    required this.discOpacity,
    required this.checkLength,
  });

  final Color color;
  final Color background;
  final bool ring;
  final double ringLength;
  final double trackOpacity;
  final double discScale;
  final double discOpacity;
  final double checkLength;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / _badge);
    const centre = Offset(10, 10);

    if (ring && trackOpacity > 0) {
      canvas.drawCircle(
        centre,
        8,
        Paint()
          ..color = color.withValues(alpha: color.a * trackOpacity)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..isAntiAlias = true,
      );
    }
    if (ring) {
      // The ring starts at the top and runs clockwise.
      final arc = Path()
        ..addArc(
          Rect.fromCircle(center: centre, radius: 8),
          -1.5707963267948966,
          6.283185307179586,
        );
      canvas.drawPath(
        feedbackPathRange(arc, 0, ringLength),
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..strokeCap = StrokeCap.round
          ..isAntiAlias = true,
      );
    }

    if (discOpacity <= 0 || discScale <= 0) return;
    // The disc and its check swell from the centre.
    canvas
      ..translate(centre.dx, centre.dy)
      ..scale(discScale)
      ..translate(-centre.dx, -centre.dy);
    canvas.drawCircle(
      centre,
      11.5,
      Paint()..color = background.withValues(alpha: background.a * discOpacity),
    );
    canvas.drawCircle(
      centre,
      9.5,
      Paint()..color = color.withValues(alpha: color.a * discOpacity),
    );
    final tick = feedbackPathRange(
      beuiSvgPath('M6.4 10.3l2.4 2.4 4.8-5'),
      0,
      checkLength,
    );
    canvas.drawPath(
      tick,
      Paint()
        ..color = background.withValues(alpha: background.a * discOpacity)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..isAntiAlias = true,
    );
  }

  @override
  bool shouldRepaint(_BadgePainter old) =>
      old.color != color ||
      old.background != background ||
      old.ring != ring ||
      old.ringLength != ringLength ||
      old.trackOpacity != trackOpacity ||
      old.discScale != discScale ||
      old.discOpacity != discOpacity ||
      old.checkLength != checkLength;
}
