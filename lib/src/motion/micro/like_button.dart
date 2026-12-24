import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../../locale/beui_locale.dart';
import '../../sound/sound_provider.dart';
import '../../sound/sounds.dart';
import '../../theme/beui_colors.dart';
import '../../tokens/icons.dart';
import '../../tokens/motion.dart';
import '../_engine.dart';
import '../digit_swap.dart';
import '_micro_button.dart';

/// English strings for [BeuiLikeButton]. Override per instance with `labels`, or
/// app-wide with `BeuiLocaleProvider` under the `LikeButton` namespace.
const beuiLikeButtonMessages = <String, String>{'like': 'Like'};

/// Tailwind v4 `rose-500` (oklch 64.5% 0.246 16.439) as sRGB.
const _rose500 = Color(0xFFF43F5E);

/// The burst ring: rose-500 at 70%, as the source's `border-rose-500/70`.
const _roseRing = Color(0xB3F43F5E);

const _bloomMotion = CurvedMotion(Duration(milliseconds: 320), beuiEaseOut);
const _drainMotion = CurvedMotion(Duration(milliseconds: 180), beuiEaseOut);

/// The burst runs as long as its last spark: a 0.07s stagger and 0.42s.
const _burstMotion = CurvedMotion(Duration(milliseconds: 490), Curves.linear);

/// A heart toggle. Liking dips the heart, blooms its fill out from the centre
/// and throws a ring of sparks while the count rolls up; unliking drains the
/// fill back to the centre.
///
/// Controlled with [liked] and [onLikedChange], or uncontrolled with
/// [defaultLiked].
class BeuiLikeButton extends StatefulWidget {
  /// Creates a like toggle.
  const BeuiLikeButton({
    this.liked,
    this.defaultLiked = false,
    this.onLikedChange,
    this.count,
    this.labels,
    this.sound = false,
    this.disabled = false,
    super.key,
  });

  /// Whether the viewer has liked it. Null when uncontrolled.
  final bool? liked;

  /// Whether it starts liked when uncontrolled. Default: false.
  final bool defaultLiked;

  /// Called with the new state when the button is pressed.
  final ValueChanged<bool>? onLikedChange;

  /// Likes from everyone else. The viewer's own like is added on top.
  final int? count;

  /// Overrides for built-in strings, keyed as in `LikeButton`.
  final Map<String, String>? labels;

  /// Plays a soft tap on like and unlike. Off by default.
  final bool sound;

  /// Blocks input and dims the button. Default: false.
  final bool disabled;

  @override
  State<BeuiLikeButton> createState() => _BeuiLikeButtonState();
}

class _Spark {
  const _Spark(this.x, this.y, this.size, this.delay);

  final double x;
  final double y;
  final double size;
  final double delay;
}

final List<_Spark> _sparks = [
  for (var i = 0; i < 8; i++)
    () {
      final angle = (i / 8) * math.pi * 2 - math.pi / 2;
      final far = i.isEven;
      final distance = far ? 15.0 : 11.0;
      return _Spark(
        math.cos(angle) * distance,
        math.sin(angle) * distance,
        far ? 4 : 3,
        far ? 0.04 : 0.07,
      );
    }(),
];

class _BeuiLikeButtonState extends State<BeuiLikeButton> {
  late bool _internal = widget.defaultLiked;
  bool _hovered = false;
  int _bursts = 0;
  int _dips = 0;

  bool get _liked => widget.liked ?? _internal;

  @override
  void didUpdateWidget(BeuiLikeButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    // A controlled change to liked dips the heart the same as a press does.
    if (widget.liked != null &&
        widget.liked != oldWidget.liked &&
        widget.liked == true) {
      _dips++;
    }
  }

  void _toggle() {
    final next = !_liked;
    beuiPlaySound(
      context,
      BeuiSounds.tap,
      enabled: widget.sound,
      pitch: next ? 1.2 : 0.85,
    );
    setState(() {
      if (widget.liked == null) _internal = next;
      if (next) {
        _bursts++;
        if (widget.liked == null) _dips++;
      }
    });
    widget.onLikedChange?.call(next);
  }

  Widget _burst(double progress) {
    final t = progress * 0.49;
    final ring = beuiEaseOut.transform((t / 0.4).clamp(0.0, 1.0));
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned.fill(
          child: Opacity(
            opacity: 1 - ring,
            child: Transform.scale(
              scale: 0.3 + 1.6 * ring,
              child: const DecoratedBox(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.fromBorderSide(
                    BorderSide(color: _roseRing, width: 2),
                  ),
                ),
              ),
            ),
          ),
        ),
        for (final spark in _sparks)
          () {
            final local = ((t - spark.delay) / 0.42).clamp(0.0, 1.0);
            final eased = beuiEaseOut.transform(local);
            return Positioned(
              left: 8 + spark.x * eased - spark.size / 2,
              top: 8 + spark.y * eased - spark.size / 2,
              child: Opacity(
                opacity: microKeyframe(
                  local,
                  const [0, 1, 0],
                  curves: const [beuiEaseOut],
                ),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: _rose500,
                    shape: BoxShape.circle,
                  ),
                  child: SizedBox.square(dimension: spark.size),
                ),
              ),
            );
          }(),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = BeuiTranslator.of(
      context,
      'LikeButton',
      beuiLikeButtonMessages,
      widget.labels,
    );
    final reduce = MediaQuery.disableAnimationsOf(context);
    final colors = BeuiColors.resolve(context);
    final liked = _liked;
    final ink = liked
        ? _rose500
        : (_hovered ? colors.foreground : colors.mutedForeground);
    final inherited = DefaultTextStyle.of(context).style;

    final heart = SizedBox.square(
      dimension: 16,
      child: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.center,
        children: [
          MicroTween(
            restartKey: _bursts,
            from: 0,
            target: 1,
            motion: _burstMotion,
            reduce: reduce,
            builder: (context, progress) => _burst(progress),
          ),
          MicroTween(
            restartKey: _dips,
            from: 0.7,
            target: 1,
            motion: beuiSpringPress,
            reduce: reduce,
            builder: (context, scale) => Transform.scale(
              scale: scale,
              child: SizedBox.square(
                dimension: 16,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    Icon(LucideIcons.heart, size: 16, color: ink),
                    MicroTween(
                      target: liked ? 1 : 0,
                      motion: liked ? _bloomMotion : _drainMotion,
                      reduce: reduce,
                      builder: (context, bloom) => ClipPath(
                        clipper: MicroCircleClipper(
                          radius: bloom * 0.75 * 16,
                          centre: const Offset(8, 8.8),
                        ),
                        // Lucide's fill: the heart's path, filled and stroked
                        // in one colour.
                        child: MicroGlyph(
                          paths: [microHeart],
                          fillColor: ink,
                          strokeColor: ink,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );

    return MicroPressable(
      label: t('like'),
      toggled: liked,
      enabled: !widget.disabled,
      borderRadius: BorderRadius.circular(999),
      onHoverChanged: (value) => setState(() => _hovered = value),
      onActivate: _toggle,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        curve: Curves.ease,
        height: 32,
        // No alignment: it would stretch to a loose parent's full width.
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(
          color: _hovered ? colors.muted.withValues(alpha: 0.6) : null,
          borderRadius: BorderRadius.circular(999),
        ),
        child: AnimatedDefaultTextStyle(
          duration: const Duration(milliseconds: 200),
          curve: Curves.ease,
          style: inherited.copyWith(fontSize: 14, color: ink),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              heart,
              if (widget.count != null) ...[
                const SizedBox(width: 6),
                BeuiDigitSwap(
                  value: widget.count! + (liked ? 1 : 0),
                  direction: liked
                      ? BeuiDigitSwapDirection.up
                      : BeuiDigitSwapDirection.down,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
