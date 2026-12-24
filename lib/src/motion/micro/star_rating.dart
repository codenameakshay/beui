import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../locale/beui_locale.dart';
import '../../sound/sound_provider.dart';
import '../../sound/sounds.dart';
import '../../theme/beui_colors.dart';
import '../../tokens/motion.dart';
import '../_engine.dart';
import '../_focus_ring.dart';
import '../_hit_target.dart';
import '_micro_button.dart';

/// English strings for [BeuiStarRating]. Override per instance with `labels`, or
/// app-wide with `BeuiLocaleProvider` under the `StarRating` namespace.
const beuiStarRatingMessages = <String, String>{
  'rating': 'Rating',
  'star': '{value} of {max} stars',
};

/// Tailwind v4 `amber-400` and `amber-300` (the preview hover) as sRGB.
const _amber400 = Color(0xFFFBBF24);
const _amber300 = Color(0xFFFCD34D);

/// One beat per star, so a new rating travels along the row as a wave.
const _stagger = Duration(milliseconds: 60);
const _fillMotion = CurvedMotion(Duration(milliseconds: 280), beuiEaseOut);
const _drainMotion = CurvedMotion(Duration(milliseconds: 180), beuiEaseOut);
const _previewMotion = CurvedMotion(Duration(milliseconds: 120), beuiEaseOut);
// Linear clocks: each keyframe segment of the hop and of the sparks' fade takes
// its own ease-out.
const _hopMotion = CurvedMotion(Duration(milliseconds: 420), Curves.linear);
const _sparkMotion = CurvedMotion(Duration(milliseconds: 450), Curves.linear);

/// Six sparks around the chosen star, alternating near and far.
final List<({double x, double y, bool far})> _sparks = [
  for (var i = 0; i < 6; i++)
    () {
      final angle = (i / 6) * math.pi * 2 - math.pi / 2;
      final far = i.isEven;
      final distance = far ? 1.0 : 0.72;
      return (
        x: math.cos(angle) * distance,
        y: math.sin(angle) * distance,
        far: far,
      );
    }(),
];

/// A star rating built as a radio group. A new rating sends a wave down the
/// row: each newly lit star hops and fills in turn, and the chosen star lands
/// last with a pop and a burst of sparks. Lowering it drains the stars right
/// to left. Hovering lifts the star under the pointer and previews the fill.
class BeuiStarRating extends StatefulWidget {
  /// Creates a star rating.
  const BeuiStarRating({
    this.value,
    this.defaultValue = 0,
    this.onValueChange,
    this.max = 5,
    this.readOnly = false,
    this.disabled = false,
    this.size = 20,
    this.labels,
    this.sound = false,
    super.key,
  });

  /// Selected stars, 0 for none. Null when uncontrolled.
  final int? value;

  /// The initial rating when uncontrolled. Default: 0.
  final int defaultValue;

  /// Called with the new rating when a star is picked.
  final ValueChanged<int>? onValueChange;

  /// Number of stars. Default: 5.
  final int max;

  /// Shows the value without taking input.
  final bool readOnly;

  /// Dims the stars and stops input. Default: false.
  final bool disabled;

  /// Star size in logical pixels.
  final double size;

  /// Overrides for built-in strings, keyed as in `StarRating`.
  final Map<String, String>? labels;

  /// Plays a select whose pitch rises with the rating. Off by default.
  final bool sound;

  @override
  State<BeuiStarRating> createState() => _BeuiStarRatingState();
}

class _BeuiStarRatingState extends State<BeuiStarRating> {
  late int _value = widget.value ?? widget.defaultValue;
  int? _hover;
  int? _focused;
  final List<FocusNode> _nodes = [];

  /// The last change, so fills wave left to right and drains right to left.
  /// A hover clears it, so previews change at once.
  int _sweepFrom = 0;
  int _sweepTo = 0;
  bool _sweeping = false;

  /// Each change plays out once. Its id replays the pop and the sparks even
  /// when the same star is chosen again.
  int _play = 0;
  int _playFrom = 0;
  int _playTo = 0;

  @override
  void initState() {
    super.initState();
    _ensureNodes();
  }

  @override
  void didUpdateWidget(BeuiStarRating oldWidget) {
    super.didUpdateWidget(oldWidget);
    _ensureNodes();
    final controlled = widget.value;
    if (controlled != null && controlled != _value) _changeTo(controlled);
  }

  @override
  void dispose() {
    for (final node in _nodes) {
      node.dispose();
    }
    super.dispose();
  }

  void _ensureNodes() {
    while (_nodes.length < widget.max) {
      _nodes.add(FocusNode());
    }
  }

  bool get _interactive => !widget.readOnly && !widget.disabled;

  void _changeTo(int next) {
    _sweepFrom = _value;
    _sweepTo = next;
    _sweeping = true;
    _playFrom = _value;
    _playTo = next;
    _play++;
    _value = next;
  }

  void _replay() {
    _playFrom = _value;
    _playTo = _value;
    _play++;
  }

  void _select(int star) {
    if (!_interactive) return;
    final clamped = math.max(1, math.min(widget.max, star));
    beuiPlaySound(
      context,
      BeuiSounds.select,
      enabled: widget.sound,
      // Rises about a semitone per star, so the rating can be heard.
      pitch: math.pow(2, (clamped - 1) / 12).toDouble(),
    );
    final changed = clamped != _value;
    setState(() {
      if (!changed) {
        _replay();
      } else if (widget.value == null) {
        _changeTo(clamped);
      }
    });
    if (changed) widget.onValueChange?.call(clamped);
  }

  /// Where a star sits in the current wave.
  Duration _waveDelay(int star, bool reduce) {
    if (reduce || !_sweeping) return Duration.zero;
    final from = _sweepFrom;
    final to = _sweepTo;
    if (to > from && star > from && star <= to) {
      return _stagger * (star - from - 1);
    }
    if (to < from && star > to && star <= from) {
      return _stagger * (from - star);
    }
    return Duration.zero;
  }

  @override
  Widget build(BuildContext context) {
    final t = BeuiTranslator.of(
      context,
      'StarRating',
      beuiStarRatingMessages,
      widget.labels,
    );
    final reduce = MediaQuery.disableAnimationsOf(context);
    final colors = BeuiColors.resolve(context);
    final interactive = _interactive;
    final previewing = interactive && _hover != null;
    final shown = previewing ? _hover! : _value;

    return Semantics(
      container: true,
      label: t('rating'),
      child: Opacity(
        opacity: widget.disabled ? 0.5 : 1,
        child: MouseRegion(
          onExit: (_) {
            if (_hover != null) setState(() => _hover = null);
          },
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var index = 0; index < widget.max; index++)
                BeuiMinHitTarget(
                  child: _buildStar(
                    star: index + 1,
                    t: t,
                    colors: colors,
                    reduce: reduce,
                    interactive: interactive,
                    previewing: previewing,
                    shown: shown,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildStar({
    required int star,
    required BeuiTranslator t,
    required BeuiColors colors,
    required bool reduce,
    required bool interactive,
    required bool previewing,
    required int shown,
  }) {
    final size = widget.size;
    final filled = star <= shown;
    final lifted = previewing && star == _hover && !reduce;
    final delay = previewing ? Duration.zero : _waveDelay(star, reduce);
    final fillMotion = previewing
        ? _previewMotion
        : (filled ? _fillMotion : _drainMotion);
    final chosen = star == _playTo && _playTo > 0 && !reduce;
    final hop =
        !reduce && _playTo > _playFrom && star > _playFrom && star < _playTo;
    final start = _playTo > _playFrom ? _playFrom + 1 : _playTo;
    final hopDelay = _stagger * math.max(0, star - _playFrom - 1);
    final popDelay = _stagger * math.max(0, _playTo - start);

    final visual = SizedBox.square(
      dimension: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          // Unlit: Lucide's star with `fill-muted` and a stroke at 30%.
          MicroGlyph(
            paths: [microStar],
            fillColor: colors.muted,
            strokeColor: colors.mutedForeground.withValues(alpha: 0.3),
            size: size,
          ),
          // The fill blooms from the star's centre and drains back to it.
          MicroTween(
            target: filled ? 1 : 0,
            motion: fillMotion,
            delay: delay,
            reduce: reduce,
            builder: (context, bloom) => ClipPath(
              clipper: MicroCircleClipper(
                radius: bloom * 0.75 * size,
                centre: Offset(size * 0.5, size * 0.55),
              ),
              // Lit: the same path filled and stroked in amber, so the stroke
              // covers the grey outline exactly.
              child: MicroGlyph(
                paths: [microStar],
                fillColor: previewing && shown != _value
                    ? _amber300
                    : _amber400,
                strokeColor: previewing && shown != _value
                    ? _amber300
                    : _amber400,
                size: size,
              ),
            ),
          ),
          if (chosen)
            MicroTween(
              restartKey: _play,
              from: 0,
              target: 1,
              animateOnMount: true,
              motion: _sparkMotion,
              delay:
                  _waveDelay(star, reduce) + const Duration(milliseconds: 50),
              reduce: reduce,
              builder: (context, clock) => Stack(
                clipBehavior: Clip.none,
                children: [
                  for (final spark in _sparks)
                    () {
                      final dot = spark.far ? 4.0 : 3.0;
                      final progress = beuiEaseOut.transform(
                        clock.clamp(0.0, 1.0),
                      );
                      return Positioned(
                        left: size / 2 + spark.x * size * progress - dot / 2,
                        top: size / 2 + spark.y * size * progress - dot / 2,
                        child: Opacity(
                          opacity: microKeyframe(
                            clock,
                            const [0, 1, 0],
                            curves: const [beuiEaseOut],
                          ),
                          child: DecoratedBox(
                            decoration: const BoxDecoration(
                              color: _amber400,
                              shape: BoxShape.circle,
                            ),
                            child: SizedBox.square(dimension: dot),
                          ),
                        ),
                      );
                    }(),
                ],
              ),
            ),
        ],
      ),
    );

    // Hop and pop belong to the star face; the hover lift is on its own layer
    // so it never fights them.
    final face = MicroTween(
      restartKey: _play,
      from: 0,
      target: hop ? 1 : 0,
      motion: _hopMotion,
      delay: hopDelay,
      reduce: reduce,
      builder: (context, hopProgress) {
        final tri = microKeyframe(
          hopProgress,
          const [0, 1, 0],
          curves: const [beuiEaseOut],
        );
        return Transform.translate(
          offset: Offset(0, -6 * tri),
          child: Transform.rotate(
            angle: -12 * tri * math.pi / 180,
            child: MicroTween(
              restartKey: _play,
              from: chosen ? 0 : 1,
              target: 1,
              motion: beuiSpringPress,
              delay: popDelay,
              reduce: reduce,
              builder: (context, pop) => Transform.scale(
                scale: 0.6 + 0.4 * pop,
                child: Transform.rotate(
                  angle: -20 * (1 - pop) * math.pi / 180,
                  child: visual,
                ),
              ),
            ),
          ),
        );
      },
    );

    final focusRadius = BorderRadius.circular(999);
    // A roving tab stop, as in the source: only the checked star (or the first
    // when none is rated) is in the Tab order. Arrow keys move between stars.
    final tabStop = math.max(1, math.min(_value, widget.max));
    return Focus(
      focusNode: _nodes[star - 1],
      canRequestFocus: interactive,
      skipTraversal: star != tabStop,
      onFocusChange: (hasFocus) {
        if (!mounted) return;
        setState(() {
          if (hasFocus) {
            _focused = star;
          } else if (_focused == star) {
            _focused = null;
          }
        });
      },
      onKeyEvent: (node, event) {
        if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
          return KeyEventResult.ignored;
        }
        final key = event.logicalKey;
        int? target;
        if (key == LogicalKeyboardKey.arrowRight ||
            key == LogicalKeyboardKey.arrowUp) {
          target = star + 1;
        } else if (key == LogicalKeyboardKey.arrowLeft ||
            key == LogicalKeyboardKey.arrowDown) {
          target = star - 1;
        } else if (key == LogicalKeyboardKey.home) {
          target = 1;
        } else if (key == LogicalKeyboardKey.end) {
          target = widget.max;
        }
        if (target != null) {
          final next = math.max(1, math.min(widget.max, target));
          _nodes[next - 1].requestFocus();
          _select(next);
          return KeyEventResult.handled;
        }
        if (key == LogicalKeyboardKey.enter ||
            key == LogicalKeyboardKey.space) {
          _select(star);
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
      child: Semantics(
        inMutuallyExclusiveGroup: true,
        checked: star == _value,
        enabled: interactive,
        label: t('star', {'value': star, 'max': widget.max}),
        onTap: interactive ? () => _select(star) : null,
        excludeSemantics: true,
        child: MouseRegion(
          onEnter: (_) {
            if (!interactive) return;
            setState(() {
              _hover = star;
              _sweeping = false;
            });
          },
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: interactive ? () => _select(star) : null,
            child: Padding(
              padding: const EdgeInsets.all(2),
              child: MicroTween(
                target: lifted ? 1 : 0,
                motion: beuiSpringPress,
                reduce: reduce,
                builder: (context, lift) => Transform.translate(
                  offset: Offset(0, -3 * lift),
                  child: BeuiFocusRing(
                    focused: _focused == star,
                    borderRadius: focusRadius,
                    child: face,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
