import 'dart:async';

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

/// English strings for [BeuiUpvoteButton]. Override per instance with `labels`, or
/// app-wide with `BeuiLocaleProvider` under the `UpvoteButton` namespace.
const beuiUpvoteButtonMessages = <String, String>{'upvote': 'Upvote'};

/// How the vote's pieces lay out inside the button.
enum BeuiUpvoteOrientation {
  /// Arrow stacked above the count. The default.
  vertical,

  /// Arrow and count side by side in a pill.
  horizontal,
}

const _riseMotion = CurvedMotion(Duration(milliseconds: 340), beuiEaseOut);
const _drainMotion = CurvedMotion(Duration(milliseconds: 240), beuiEaseOut);
// Linear, so the opacity keyframes run evenly; the rise applies its own ease.
const _floatMotion = CurvedMotion(Duration(milliseconds: 600), Curves.linear);

/// The arrow travels through its slot: a vote sends the old arrow out the top
/// as the new one rises in from below; taking the vote back runs the other way.
const _arrowTravel = 18 * 1.1;

/// A vote toggle where the vote rises through the button: the pill fills with
/// colour from the bottom, the arrow shoots out the top as a filled one rises
/// in behind it, a +1 floats away and the count rolls up. Taking the vote back
/// drains the fill and runs it all downward.
class BeuiUpvoteButton extends StatefulWidget {
  /// Creates a vote toggle showing [count] votes.
  const BeuiUpvoteButton({
    required this.count,
    this.voted,
    this.defaultVoted = false,
    this.onVotedChange,
    this.orientation = BeuiUpvoteOrientation.vertical,
    this.labels,
    this.sound = false,
    this.disabled = false,
    super.key,
  });

  /// Whether the viewer has voted. Null when uncontrolled.
  final bool? voted;

  /// Whether the viewer starts voted when uncontrolled. Default: false.
  final bool defaultVoted;

  /// Called with the next state when the viewer votes or takes it back.
  final ValueChanged<bool>? onVotedChange;

  /// Votes from everyone else. The viewer's own vote is added on top.
  final int count;

  /// Stack the arrow above the count, or place them side by side.
  final BeuiUpvoteOrientation orientation;

  /// Overrides for built-in strings, keyed as in `UpvoteButton`.
  final Map<String, String>? labels;

  /// Plays a rising snap on vote and a falling one on unvote. Off by default.
  final bool sound;

  /// Blocks input and dims the button. Default: false.
  final bool disabled;

  @override
  State<BeuiUpvoteButton> createState() => _BeuiUpvoteButtonState();
}

class _BeuiUpvoteButtonState extends State<BeuiUpvoteButton> {
  late bool _internal = widget.defaultVoted;
  bool _hovered = false;

  /// Counts every toggle, so each one swaps the arrow.
  int _toggles = 0;

  /// Counts votes, so each vote replays the +1.
  int _votes = 0;

  /// Whether a +1 is still floating. It clears once the float has played out.
  bool _floating = false;
  Timer? _floatTimer;

  bool get _voted => widget.voted ?? _internal;

  @override
  void dispose() {
    _floatTimer?.cancel();
    super.dispose();
  }

  void _toggle() {
    final next = !_voted;
    beuiPlaySound(
      context,
      next ? BeuiSounds.toggleOn : BeuiSounds.toggleOff,
      enabled: widget.sound,
    );
    setState(() {
      if (widget.voted == null) _internal = next;
      _toggles++;
      if (next) {
        _votes++;
        _floating = true;
        _floatTimer?.cancel();
        _floatTimer = Timer(const Duration(milliseconds: 600), () {
          if (mounted) setState(() => _floating = false);
        });
      }
    });
    widget.onVotedChange?.call(next);
  }

  Widget _arrow({
    required bool voted,
    required bool reduce,
    required Color ink,
  }) {
    final dir = voted ? 1.0 : -1.0;
    return MicroSwitch(
      id: _toggles,
      face: (progress) {
        // Each arrow keeps the side it entered from, so the leaving one exits
        // the way it came in and the entering one arrives from the same side.
        final travel = (1 - progress) * dir * _arrowTravel;
        return SizedBox.square(
          dimension: 18,
          child: ClipRect(
            child: Transform.translate(
              offset: reduce ? Offset.zero : Offset(0, travel),
              child: Opacity(
                opacity: reduce ? progress.clamp(0.0, 1.0) : 1,
                child: Stack(
                  children: [
                    if (voted)
                      MicroGlyph(
                        paths: [microArrowUp],
                        fillColor: ink,
                        strokeColor: ink,
                        size: 18,
                      ),
                    Icon(LucideIcons.arrow_big_up, size: 18, color: ink),
                  ],
                ),
              ),
            ),
          ),
        );
      },
      enter: reduce ? microFade : beuiSpringSwap,
      exit: microExit,
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = BeuiTranslator.of(
      context,
      'UpvoteButton',
      beuiUpvoteButtonMessages,
      widget.labels,
    );
    final reduce = MediaQuery.disableAnimationsOf(context);
    final colors = BeuiColors.resolve(context);
    final voted = _voted;
    final vertical = widget.orientation == BeuiUpvoteOrientation.vertical;
    final ink = voted ? colors.primaryForeground : colors.foreground;
    final inherited = DefaultTextStyle.of(context).style;
    final radius = BorderRadius.circular(vertical ? 16 : 999);
    final count = BeuiDigitSwap(
      value: widget.count + (voted ? 1 : 0),
      direction: voted
          ? BeuiDigitSwapDirection.up
          : BeuiDigitSwapDirection.down,
    );

    final face = ClipRRect(
      borderRadius: radius,
      child: Stack(
        children: [
          // The fill rises from the bottom on a vote and drains back down.
          Positioned.fill(
            child: MicroTween(
              target: voted ? 1 : 0,
              motion: voted ? _riseMotion : _drainMotion,
              reduce: reduce,
              // Clipped, not sized: an Align under a tight Positioned.fill
              // ignores its heightFactor and fills the pill at rest.
              builder: (context, level) => ClipRect(
                clipper: MicroRiseClipper(level),
                child: SizedBox.expand(
                  child: ColoredBox(color: colors.primary),
                ),
              ),
            ),
          ),
          Container(
            constraints: vertical ? const BoxConstraints(minWidth: 48) : null,
            height: vertical ? null : 36,
            padding: vertical
                ? const EdgeInsets.fromLTRB(10, 8, 10, 8)
                : const EdgeInsets.fromLTRB(10, 0, 14, 0),
            decoration: BoxDecoration(
              color: !voted && _hovered
                  ? colors.muted.withValues(alpha: 0.6)
                  : null,
              border: Border.all(color: voted ? colors.primary : colors.border),
              borderRadius: radius,
            ),
            child: AnimatedDefaultTextStyle(
              duration: const Duration(milliseconds: 200),
              curve: Curves.ease,
              style: inherited.copyWith(
                fontSize: 14,
                fontWeight: FontWeight.w500,
                color: ink,
              ),
              child: vertical
                  ? Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _arrow(voted: voted, reduce: reduce, ink: ink),
                        const SizedBox(height: 2),
                        count,
                      ],
                    )
                  : Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _arrow(voted: voted, reduce: reduce, ink: ink),
                        const SizedBox(width: 6),
                        count,
                      ],
                    ),
            ),
          ),
        ],
      ),
    );

    return Stack(
      clipBehavior: Clip.none,
      children: [
        MicroPressable(
          label: t('upvote'),
          toggled: voted,
          enabled: !widget.disabled,
          borderRadius: radius,
          onHoverChanged: (value) => setState(() => _hovered = value),
          onActivate: _toggle,
          child: face,
        ),
        // The +1 floats above the button, outside its clipping.
        if (voted && _floating && !reduce)
          Positioned(
            top: -4,
            left: 0,
            right: 0,
            child: IgnorePointer(
              child: Center(
                child: MicroTween(
                  key: ValueKey(_votes),
                  from: 0,
                  target: 1,
                  animateOnMount: true,
                  motion: _floatMotion,
                  // Opacity keyframes 0, 1, 0 over the float; the rise eases out.
                  builder: (context, progress) => Opacity(
                    opacity: microKeyframe(
                      progress,
                      const [0, 1, 0],
                      curves: const [beuiEaseOut],
                    ),
                    child: Transform.translate(
                      offset: Offset(
                        0,
                        4 - 22 * beuiEaseOut.transform(progress),
                      ),
                      child: Text(
                        '+1',
                        style: inherited.copyWith(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          color: colors.primary,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
