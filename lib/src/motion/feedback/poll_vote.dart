import 'package:flutter/widgets.dart';

import '../../locale/beui_locale.dart';
import '../../sound/sound_provider.dart';
import '../../sound/sounds.dart';
import '../../theme/beui_colors.dart';
import '../../tokens/motion.dart';
import '../_announcer.dart';
import '../_engine.dart';
import '../_svg_path.dart';
import '_feedback_button.dart';

/// English strings for [BeuiPollVote]. Override per instance with `labels`, or
/// app-wide with `BeuiLocaleProvider` under the `PollVote` namespace.
const beuiPollVoteMessages = <String, String>{
  'poll': 'Poll',
  'percent': '{label}, {percent}%',
  'voted': 'You voted for {label}',
  'votes': '{count} votes',
};

// After a first vote your bar fills first and the rest follow a beat apart.
const _staggerMs = 60;
const _countMs = 700;
const _drawDelayMs = 80;
const _drawMs = 260;
const _fadeMs = 200;
// Clearing drains the bars quickly; exits are faster than entrances.
const _drainMs = 220;
const _markDrawMs = 100;

/// One choice in a [BeuiPollVote].
class BeuiPollOption {
  /// Creates a poll choice.
  const BeuiPollOption({
    required this.id,
    required this.label,
    required this.votes,
  });

  /// Unique key for the choice, passed to `onValueChange` on a vote.
  final String id;

  /// The text shown on the choice's row.
  final String label;

  /// Votes before the viewer's. Their vote adds one to the share.
  final int votes;
}

/// A poll you answer with one tap. Your pick's ring fills and draws a check,
/// your bar fills first and the rest follow in a wave, each percentage slides in
/// and counts up, and the vote total ticks over. Picking another option moves
/// every bar at once.
///
/// Set [controlled] and give [value] to own the vote. A null [value] then means
/// no vote. Otherwise the widget keeps its own vote, from [defaultValue].
///
/// Reduced motion moves nothing: bars, counts and the check change at once.
class BeuiPollVote extends StatefulWidget {
  /// Creates a poll.
  const BeuiPollVote({
    required this.options,
    this.controlled = false,
    this.value,
    this.defaultValue,
    this.onValueChange,
    this.labels,
    this.sound = false,
    super.key,
  });

  /// The choices, each with an id, label and vote count before the viewer's
  /// vote.
  final List<BeuiPollOption> options;

  /// Whether the parent owns the vote, through [value].
  final bool controlled;

  /// The viewer's choice when [controlled]. Null means no vote.
  final String? value;

  /// The starting choice when uncontrolled. Default: null.
  final String? defaultValue;

  /// Called with the option id when the viewer votes or changes their vote.
  final ValueChanged<String>? onValueChange;

  /// Overrides for any built-in string, for example translations. Keys are
  /// `poll`, `percent`, `voted` and `votes`.
  final Map<String, String>? labels;

  /// Plays a crisp select on a vote. Off by default. A `BeuiSoundProvider` can
  /// mute it app-wide.
  final bool sound;

  @override
  State<BeuiPollVote> createState() => _BeuiPollVoteState();
}

class _BeuiPollVoteState extends State<BeuiPollVote> {
  late String? _internal;
  // The last vote seen, and the one before it: a first vote fills in a wave, a
  // moved vote shifts every bar together. Set in initState, so the baseline is
  // the widget as first built.
  late String? _last;
  late String? _from;
  // A vote that was already there is not news to a screen reader.
  bool _changed = false;

  String? get _value => widget.controlled ? widget.value : _internal;

  @override
  void initState() {
    super.initState();
    _internal = widget.defaultValue;
    _last = _value;
    _from = _value;
  }

  @override
  void didUpdateWidget(BeuiPollVote oldWidget) {
    super.didUpdateWidget(oldWidget);
    _sync();
  }

  void _sync() {
    final value = _value;
    if (value == _last) return;
    _from = _last;
    _last = value;
    _changed = true;
  }

  void _vote(String id) {
    if (id == _value) return;
    beuiPlaySound(context, BeuiSounds.select, enabled: widget.sound);
    if (!widget.controlled) setState(() => _internal = id);
    widget.onValueChange?.call(id);
    _sync();
  }

  @override
  Widget build(BuildContext context) {
    final t = BeuiTranslator.of(
      context,
      'PollVote',
      beuiPollVoteMessages,
      widget.labels,
    );
    final colors = BeuiColors.resolve(context);
    final reduce = MediaQuery.disableAnimationsOf(context);
    final options = widget.options;
    final value = _value;
    final voted = value != null;
    final moved = _from != null && voted;

    final base = options.fold<int>(0, (sum, option) => sum + option.votes);
    final total = base + (voted ? 1 : 0);
    double share(BeuiPollOption option) => total == 0
        ? 0
        : ((option.votes + (option.id == value ? 1 : 0)) / total) * 100;
    final chosenIndex = options.indexWhere((option) => option.id == value);
    BeuiPollOption? chosen;
    for (final option in options) {
      if (option.id == value) chosen = option;
    }

    return Semantics(
      container: true,
      label: t('poll'),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 320),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var index = 0; index < options.length; index++)
              Padding(
                // Kept with its option: a poll that reorders must not hand one
                // row's bar to another.
                key: ValueKey(options[index].id),
                padding: EdgeInsets.only(top: index == 0 ? 0 : 8),
                child: _row(
                  index: index,
                  option: options[index],
                  mine: options[index].id == value,
                  voted: voted,
                  percent: voted ? share(options[index]) : 0,
                  // Your row leads; the others follow in order.
                  delay: _delayFor(
                    index,
                    options[index].id == value,
                    chosenIndex,
                    reduce: reduce,
                    moved: moved,
                    voted: voted,
                  ),
                  reduce: reduce,
                  colors: colors,
                  t: t,
                  shareOf: share,
                ),
              ),
            Padding(
              padding: const EdgeInsets.only(top: 8, left: 4),
              child: FeedbackAnimatedValue(
                value: total.toDouble(),
                duration: reduce
                    ? Duration.zero
                    : const Duration(milliseconds: _countMs),
                curve: beuiEaseOut,
                builder: (context, count) => Text(
                  t('votes', {'count': count.round()}),
                  style: TextStyle(
                    fontSize: 12,
                    color: colors.mutedForeground,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ),
            // Announces the vote to screen readers as it changes.
            BeuiAnnouncer(
              chosen == null || !_changed
                  ? ''
                  : t('voted', {'label': chosen.label}),
            ),
          ],
        ),
      ),
    );
  }

  Duration _delayFor(
    int index,
    bool mine,
    int chosenIndex, {
    required bool reduce,
    required bool moved,
    required bool voted,
  }) {
    if (reduce || moved || !voted) return Duration.zero;
    final order = mine ? 0 : (index < chosenIndex ? index + 1 : index);
    return Duration(milliseconds: order * _staggerMs);
  }

  Widget _row({
    required int index,
    required BeuiPollOption option,
    required bool mine,
    required bool voted,
    required double percent,
    required Duration delay,
    required bool reduce,
    required BeuiColors colors,
    required BeuiTranslator t,
    required double Function(BeuiPollOption) shareOf,
  }) {
    final label = option.label;
    final percentText = percent.round();

    return FeedbackButtonShell(
      label: voted
          ? t('percent', {'label': label, 'percent': percentText})
          : label,
      toggled: mine,
      enabled: true,
      pressScale: mine ? null : 0.98,
      focusRadius: BorderRadius.circular(999),
      onActivate: () => _vote(option.id),
      builder: (context, state) {
        final edge = mine
            ? colors.primary.withValues(alpha: 0.40)
            : colors.border;
        return Container(
          height: 40,
          // Clips the bar to the row's rounded shape.
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: !voted && state.hovered
                ? colors.muted.withValues(alpha: 0.60)
                : const Color(0x00000000),
            border: Border.all(color: edge),
            borderRadius: BorderRadius.circular(999),
          ),
          child: Stack(
            children: [
              // The bar: a full-width layer scaled from the left to its share.
              Positioned.fill(
                child: FeedbackDelayedValue<double>(
                  value: percent / 100,
                  delay: delay,
                  builder: (context, share) => FeedbackSpring(
                    value: share,
                    motion: voted
                        ? beuiSpringLayout
                        : const CurvedMotion(
                            Duration(milliseconds: _drainMs),
                            beuiEaseIn,
                          ),
                    // Scales the width only, from the left, at the row's full
                    // height. The row's clip gives it the rounded ends.
                    builder: (context, scale) => FractionallySizedBox(
                      widthFactor: scale.clamp(0.0, 1.0),
                      alignment: Alignment.centerLeft,
                      child: ColoredBox(
                        color: mine
                            ? colors.primary.withValues(alpha: 0.15)
                            : colors.muted,
                        child: const SizedBox.expand(),
                      ),
                    ),
                  ),
                ),
              ),
              // Fills the row, so the content is centred on its height.
              Positioned.fill(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Row(
                    children: [
                      Expanded(
                        child: Row(
                          children: [
                            _Mark(on: mine, reduce: reduce, colors: colors),
                            const SizedBox(width: 10),
                            Flexible(
                              child: Text(
                                label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: mine
                                      ? FontWeight.w500
                                      : FontWeight.w400,
                                  color: colors.foreground,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      // The share slides in from the right as it starts counting.
                      FeedbackDelayedValue<bool>(
                        value: voted,
                        delay: delay,
                        builder: (context, shown) => FeedbackAnimatedValue(
                          value: shown ? 1 : 0,
                          duration: Duration(
                            milliseconds: reduce ? 0 : (shown ? _fadeMs : 140),
                          ),
                          delay: Duration.zero,
                          builder: (context, v) => Opacity(
                            opacity: v.clamp(0.0, 1.0),
                            child: Transform.translate(
                              offset: Offset(reduce ? 0 : 6 * (1 - v), 0),
                              child: FeedbackAnimatedValue(
                                value: percent,
                                duration: reduce
                                    ? Duration.zero
                                    : const Duration(milliseconds: _countMs),
                                curve: beuiEaseOut,
                                delay: reduce ? Duration.zero : delay,
                                builder: (context, shownPercent) => Text(
                                  '${shownPercent.round()}%',
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                    color: mine
                                        ? colors.primary
                                        : colors.mutedForeground,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// The radio ring: fills with a pop and draws a check when it is your pick.
class _Mark extends StatelessWidget {
  const _Mark({required this.on, required this.reduce, required this.colors});

  final bool on;
  final bool reduce;
  final BeuiColors colors;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 16,
      height: 16,
      child: Stack(
        alignment: Alignment.center,
        clipBehavior: Clip.none,
        children: [
          Container(
            width: 16,
            height: 16,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(
                color: on
                    ? colors.primary
                    : colors.mutedForeground.withValues(alpha: 0.40),
              ),
            ),
          ),
          FeedbackAnimatedValue(
            value: on ? 1 : 0,
            duration: const Duration(milliseconds: 160),
            builder: (context, fill) => FeedbackSpring(
              value: on || reduce ? 1 : 0,
              motion: beuiSpringPress,
              builder: (context, scale) => Opacity(
                opacity: fill.clamp(0.0, 1.0),
                child: Transform.scale(
                  scale: scale.clamp(0.0, 1.0),
                  child: Container(
                    width: 16,
                    height: 16,
                    decoration: BoxDecoration(
                      color: colors.primary,
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
              ),
            ),
          ),
          FeedbackAnimatedValue(
            value: on ? 1 : 0,
            duration: Duration(milliseconds: on ? _drawMs : _markDrawMs),
            delay: on
                ? const Duration(milliseconds: _drawDelayMs)
                : Duration.zero,
            builder: (context, draw) => FeedbackStrokes(
              size: 10,
              color: colors.primaryForeground,
              strokeWidth: 3.5,
              viewBox: 24,
              paths: [
                feedbackPathRange(
                  beuiSvgPath('M5 12.5l4.5 4.5L19 7.5'),
                  0,
                  reduce ? (on ? 1 : 0) : draw,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
