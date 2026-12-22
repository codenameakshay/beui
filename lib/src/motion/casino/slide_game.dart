// BeuiSlideGame: set a bet and a target, then a reel of multiplier cards races
// past two tabs at the centre of the stage, turning in 3D as they pass, slows
// through the last few and clicks the result into place. At or above the
// target wins. The result comes from getResult, so a server can decide it and
// the reel only plays it back. Ported from components/motion/slide-game.tsx.

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import '../../locale/beui_locale.dart';
import '../../sound/sound_provider.dart';
import '../../sound/sounds.dart';
import '../../theme/beui_colors.dart';
import '../../tokens/icons.dart';
import '../../tokens/motion.dart';
import '../_announcer.dart';
import '../_svg_path.dart';
import '../button/base.dart';
import '../select.dart';
import '_crash_parts.dart';
import '_game_parts.dart';
import '_game_sounds.dart';
import 'slide_controller.dart';

/// English defaults for the slide game. Override per instance with `labels`.
const BeuiMessages beuiSlideMessages = {
  'label': 'Slide',
  'betAmount': 'Bet amount',
  'halveBet': 'Halve bet',
  'doubleBet': 'Double bet',
  'target': 'Target',
  'winChance': 'Win chance',
  'profitOnWin': 'Profit on win',
  'slide': 'Slide',
  'starting': 'Starting…',
  'sliding': 'Sliding…',
  'enterBet': 'Enter a bet',
  'slideAgain': 'Slide again',
  'recentSlides': 'Recent slides',
  'recentEmpty': 'Recent rounds show here',
  'sound': 'Sound',
  'stateStarting': 'Starting',
  'stateSliding': 'Sliding · needs {target}',
  'stateWon': 'Won · beat {target}',
  'stateMissed': 'Missed · needed {target}',
  'stateIdle': '{chance} chance of {target} · marked cards win',
  'announceSliding': 'Sliding. Target {target}.',
  'announceFailed': "Couldn't start the round. Try again.",
  'announceWin': 'Landed on {result}. Win, target {target}.',
  'announceLoss': 'Landed on {result}. Loss, target {target}.',
};

/// The targets offered by default.
const List<double> beuiSlideDefaultTargets = [1.5, 2, 3, 5, 10, 25, 100];

/// Stage height: the centre card's 12% swell, plus the two edge tabs.
const double _stageHeight = 175;

/// From this width the stage sits beside the controls; below it, over them.
const double _wideBreakpoint = 576;

/// A slide game. Set a bet and a target, then the reel slides to a result.
///
/// Controlled or uncontrolled: pass [target], [bet] or [sound] to control them;
/// otherwise [defaultTarget], [defaultBet] and [defaultSound] set the start.
/// A round wins when its result is at or above the target.
class BeuiSlideGame extends StatefulWidget {
  /// Creates a slide game.
  const BeuiSlideGame({
    this.target,
    this.defaultTarget = 2,
    this.onTargetChange,
    this.targets = beuiSlideDefaultTargets,
    this.bet,
    this.defaultBet = 1,
    this.onBetChange,
    this.currency = r'$',
    this.formatAmount,
    this.getResult,
    this.onResult,
    this.duration = beuiSlideDefaultDuration,
    this.sound,
    this.defaultSound = false,
    this.onSoundChange,
    this.semanticLabel,
    this.labels,
    this.random,
    super.key,
  });

  /// The target multiplier (controlled). A result at or above it wins. Applies
  /// from the next round. Values below 1.01× play as 1.01×.
  final double? target;

  /// The initial target when uncontrolled. Default 2.
  final double defaultTarget;

  /// Called when the Target menu changes between rounds.
  final ValueChanged<double>? onTargetChange;

  /// The targets offered in the menu. Values below 1.01× are left out.
  final List<double> targets;

  /// The bet (controlled), used for the profit readout and passed to
  /// [onResult].
  final double? bet;

  /// The initial bet when uncontrolled. Default 1.
  final double defaultBet;

  /// Called when the bet changes.
  final ValueChanged<double>? onBetChange;

  /// The currency symbol shown before the bet and the profit. Default "$".
  final String currency;

  /// Formats the profit. Default: the currency and two decimals.
  final String Function(double amount)? formatAmount;

  /// Decides each round's result, called once when the round starts. Return a
  /// number, or a future for one. A rejection cancels the round. Values below 1
  /// or not finite play as 1. Default: a fair draw from [random].
  final FutureOr<double> Function()? getResult;

  /// Called when the reel stops, with the result, the round's target and its
  /// bet. Not called for a round still sliding when the game is disposed.
  final void Function(double result, double target, double bet)? onResult;

  /// The slide's length in seconds. Default 4.
  final double duration;

  /// Whether sounds play (controlled). Null uses the internal state.
  final bool? sound;

  /// The initial sound state when uncontrolled. Default false.
  final bool defaultSound;

  /// Called when the sound button is pressed.
  final ValueChanged<bool>? onSoundChange;

  /// The game's accessible name. Default "Slide".
  final String? semanticLabel;

  /// Per-instance strings.
  final BeuiMessages? labels;

  /// Random source for the default fair draw; pass a seeded one in tests.
  final math.Random? random;

  @override
  State<BeuiSlideGame> createState() => _BeuiSlideGameState();
}

/// What the eyebrow and the edge tabs say about the round.
enum _Tone { idle, live, won, lost }

class _BeuiSlideGameState extends State<BeuiSlideGame>
    with SingleTickerProviderStateMixin {
  late final BeuiSlideController _controller;
  late final Ticker _ticker;
  late final TextEditingController _betText;
  late final FocusNode _playFocus;
  late final math.Random _random;
  final Map<String, TextPainter> _labelCache = {};

  late bool _internalSound;
  late double _internalTarget;
  String _announcement = '';
  Duration? _lastElapsed;

  // The edge tabs fade from the previous tone over 150ms.
  _Tone _tone = _Tone.idle;
  _Tone _toneFrom = _Tone.idle;
  double _toneAt = double.negativeInfinity;

  @override
  void initState() {
    super.initState();
    _internalSound = widget.defaultSound;
    _internalTarget = widget.defaultTarget;
    _random = widget.random ?? math.Random();
    _betText = TextEditingController(
      text: _numText(widget.bet ?? widget.defaultBet),
    );
    _playFocus = FocusNode(onKeyEvent: _onPlayKey);
    _ticker = createTicker(_onTick);
    _controller = BeuiSlideController(getResult: _drawResult, onEvent: _onEvent)
      ..duration = widget.duration;
    _controller.addListener(_onControllerChanged);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _controller.reduceMotion = MediaQuery.disableAnimationsOf(context);
  }

  @override
  void didUpdateWidget(covariant BeuiSlideGame oldWidget) {
    super.didUpdateWidget(oldWidget);
    _controller.duration = widget.duration;
    final controlled = widget.bet;
    if (controlled != null &&
        controlled != beuiSlideParseBet(_betText.text) &&
        _numText(controlled) != _betText.text) {
      _betText.text = _numText(controlled);
    }
  }

  @override
  void dispose() {
    _controller.cancelPending();
    _controller.removeListener(_onControllerChanged);
    _ticker.dispose();
    _controller.dispose();
    _betText.dispose();
    _playFocus.dispose();
    for (final painter in _labelCache.values) {
      painter.dispose();
    }
    _labelCache.clear();
    super.dispose();
  }

  BeuiTranslator _translator(BuildContext context) =>
      BeuiTranslator.of(context, 'slideGame', beuiSlideMessages, widget.labels);

  /// The draw for one round: the consumer's source, or a fair draw.
  FutureOr<double> _drawResult() {
    final custom = widget.getResult;
    if (custom != null) return custom();
    return beuiSlideResult(_random);
  }

  bool get _soundOn => widget.sound ?? _internalSound;

  double get _target => beuiSlideTarget(widget.target ?? _internalTarget);

  double get _bet => widget.bet ?? beuiSlideParseBet(_betText.text);

  /// Runs a consumer callback. A throw is reported and the game carries on.
  void _report(void Function() callback) {
    try {
      callback();
    } catch (error, stack) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stack,
          library: 'beui',
          context: ErrorDescription('while calling a Slide callback'),
        ),
      );
    }
  }

  void _onEvent(BeuiSlideEvent event) {
    if (!mounted) return;
    final t = _translator(context);
    switch (event) {
      case BeuiSlideSliding(:final round):
        setState(() {
          _announcement = t('announceSliding', {
            'target': beuiCasinoFormatShort(round.target),
          });
        });
      case BeuiSlideCross():
        beuiPlaySound(context, BeuiSounds.tick, enabled: _soundOn);
      case BeuiSlideSettled(:final round):
        setState(() {
          _announcement = t(round.won ? 'announceWin' : 'announceLoss', {
            'result': beuiCasinoFormatMultiplier(round.result),
            'target': beuiCasinoFormatShort(round.target),
          });
        });
        if (round.won) {
          beuiPlaySound(context, casinoCashOutSound, enabled: _soundOn);
        }
        final onResult = widget.onResult;
        if (onResult != null) {
          _report(() => onResult(round.result, round.target, round.bet));
        }
      case BeuiSlideFailed():
        // The round is cancelled and the error is not the game's to show.
        setState(() => _announcement = t('announceFailed'));
    }
  }

  void _onControllerChanged() {
    if (!mounted) return;
    final next = _toneFor(_controller);
    if (next != _tone) {
      _toneFrom = _tone;
      _tone = next;
      _toneAt = _controller.frameTime;
    }
    if (_controller.animating || _toneMoving) _ensureTicking();
    setState(() {});
  }

  bool get _toneMoving =>
      _controller.frameTime - _toneAt < beuiSlideToneSeconds;

  _Tone _toneFor(BeuiSlideController controller) {
    if (controller.busy) return _Tone.live;
    if (controller.settled) {
      return controller.round!.won ? _Tone.won : _Tone.lost;
    }
    return _Tone.idle;
  }

  void _ensureTicking() {
    if (!_ticker.isActive) _ticker.start();
  }

  /// The one frame loop: advances the reel and stops when nothing moves. The
  /// painter repaints from the controller's frame signal, not from here.
  void _onTick(Duration elapsed) {
    final last = _lastElapsed;
    _lastElapsed = elapsed;
    final dt = last == null ? 0.0 : (elapsed - last).inMicroseconds / 1e6;
    final moving = _controller.advance(dt);
    if (!moving && !_toneMoving) {
      _ticker.stop();
      _lastElapsed = null;
    }
  }

  KeyEventResult _onPlayKey(FocusNode node, KeyEvent event) {
    // A held Enter or Space repeats presses; those must not start rounds on
    // their own.
    final key = event.logicalKey;
    final activates =
        key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.space ||
        key == LogicalKeyboardKey.numpadEnter;
    if (event is KeyRepeatEvent && activates) return KeyEventResult.handled;
    return KeyEventResult.ignored;
  }

  void _play() {
    if (_controller.play(bet: _bet, target: _target)) _ensureTicking();
  }

  void _changeBet(String text) {
    setState(() {});
    widget.onBetChange?.call(beuiSlideParseBet(text));
  }

  void _scaleBet(double factor) {
    final scaled = beuiSlideJsRound(_bet * factor * 100) / 100;
    final next = math.min(beuiSlideMaxBet, math.max(0.01, scaled));
    final text = next.toStringAsFixed(2);
    _betText.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
    setState(() {});
    widget.onBetChange?.call(next);
  }

  void _changeTarget(String value) {
    final next = double.tryParse(value) ?? _internalTarget;
    if (widget.target == null) setState(() => _internalTarget = next);
    widget.onTargetChange?.call(next);
  }

  void _toggleSound() {
    final next = !_soundOn;
    if (widget.sound == null) setState(() => _internalSound = next);
    widget.onSoundChange?.call(next);
  }

  @override
  Widget build(BuildContext context) {
    final colors = BeuiColors.resolve(context);
    final brightness = Theme.of(context).brightness;
    final t = _translator(context);
    final phase = _controller.phase;
    final busy = _controller.busy;
    final round = _controller.round;
    final bet = _bet;
    final noBet = bet <= 0;
    final blocked = busy || noBet;
    final target = _target;
    final roundTarget = beuiCasinoFormatShort(round?.target ?? target);
    // Matches the source's default 1% edge.
    final odds = 99 / target;
    final chance = odds < 0.01 ? '<0.01%' : '${odds.toStringAsFixed(2)}%';
    final profit = bet * (target - 1);
    final eyebrow = switch (phase) {
      BeuiSlidePhase.starting => t('stateStarting'),
      BeuiSlidePhase.sliding => t('stateSliding', {'target': roundTarget}),
      BeuiSlidePhase.settled =>
        round!.won
            ? t('stateWon', {'target': roundTarget})
            : t('stateMissed', {'target': roundTarget}),
      BeuiSlidePhase.idle => t('stateIdle', {
        'chance': chance,
        'target': beuiCasinoFormatShort(target),
      }),
    };
    final buttonLabel = switch (phase) {
      BeuiSlidePhase.starting => t('starting'),
      BeuiSlidePhase.sliding => t('sliding'),
      _ when noBet => t('enterBet'),
      BeuiSlidePhase.settled => t('slideAgain'),
      BeuiSlidePhase.idle => t('slide'),
    };

    final controls = _Controls(
      colors: colors,
      busy: busy,
      target: target,
      targets: widget.targets,
      bet: bet,
      noBet: noBet,
      blocked: blocked,
      buttonLabel: buttonLabel,
      betLabel: t('betAmount'),
      halveLabel: t('halveBet'),
      doubleLabel: t('doubleBet'),
      targetLabel: t('target'),
      winChanceLabel: t('winChance'),
      profitLabel: t('profitOnWin'),
      chance: chance,
      profit:
          widget.formatAmount?.call(profit) ??
          beuiSlideFormatAmount(profit, widget.currency),
      currency: widget.currency,
      betText: _betText,
      focusNode: _playFocus,
      onBetChanged: _changeBet,
      onHalve: busy ? null : () => _scaleBet(0.5),
      onDouble: busy ? null : () => _scaleBet(2),
      onTargetChanged: _changeTarget,
      onPlay: _play,
    );

    return Semantics(
      container: true,
      label: widget.semanticLabel ?? t('label'),
      child: Align(
        alignment: Alignment.topLeft,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 768),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final wide = constraints.maxWidth >= _wideBreakpoint;
              final stage = _Stage(
                controller: _controller,
                colors: colors,
                brightness: brightness,
                tone: _tone,
                toneFrom: _toneFrom,
                toneAt: _toneAt,
                reduce: _controller.reduceMotion,
                goal: phase == BeuiSlidePhase.sliding && round != null
                    ? round.target
                    : target,
                fontFamily: Theme.of(context).textTheme.bodyMedium?.fontFamily,
                eyebrow: eyebrow,
                history: _controller.history,
                historyLabel: t('recentSlides'),
                emptyLabel: t('recentEmpty'),
                soundOn: _soundOn,
                soundLabel: t('sound'),
                onToggleSound: _toggleSound,
                labelCache: _labelCache,
                announcement: _announcement,
              );
              final panel = wide
                  ? IntrinsicHeight(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          SizedBox(
                            width: 224,
                            child: controls.build(stacked: true),
                          ),
                          const SizedBox(width: 12),
                          Expanded(child: stage),
                        ],
                      ),
                    )
                  : Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        stage,
                        const SizedBox(height: 12),
                        controls.build(stacked: false),
                      ],
                    );
              return DecoratedBox(
                decoration: BoxDecoration(
                  border: Border.all(color: colors.border),
                  borderRadius: BorderRadius.circular(24),
                ),
                child: Padding(padding: const EdgeInsets.all(12), child: panel),
              );
            },
          ),
        ),
      ),
    );
  }
}

/// A number as the source prints it in a field or an option value: 2, not 2.0.
String _numText(double value) {
  if (value == value.truncateToDouble() && value.abs() < 1e21) {
    return value.toInt().toString();
  }
  return value.toString();
}

/// An amount grouped and to two decimals: $1,234,567.50.
String beuiSlideFormatAmount(double amount, String currency) {
  final parts = amount.toStringAsFixed(2).split('.');
  final whole = parts[0];
  final grouped = StringBuffer();
  for (var i = 0; i < whole.length; i++) {
    if (i > 0 && (whole.length - i) % 3 == 0) grouped.write(',');
    grouped.write(whole[i]);
  }
  return '$currency$grouped.${parts[1]}';
}

/// The controls column: the bet, the target, the stats and Start.
class _Controls {
  const _Controls({
    required this.colors,
    required this.busy,
    required this.target,
    required this.targets,
    required this.bet,
    required this.noBet,
    required this.blocked,
    required this.buttonLabel,
    required this.betLabel,
    required this.halveLabel,
    required this.doubleLabel,
    required this.targetLabel,
    required this.winChanceLabel,
    required this.profitLabel,
    required this.chance,
    required this.profit,
    required this.currency,
    required this.betText,
    required this.focusNode,
    required this.onBetChanged,
    required this.onHalve,
    required this.onDouble,
    required this.onTargetChanged,
    required this.onPlay,
  });

  final BeuiColors colors;
  final bool busy;
  final double target;
  final List<double> targets;
  final double bet;
  final bool noBet;
  final bool blocked;
  final String buttonLabel;
  final String betLabel;
  final String halveLabel;
  final String doubleLabel;
  final String targetLabel;
  final String winChanceLabel;
  final String profitLabel;
  final String chance;
  final String profit;
  final String currency;
  final TextEditingController betText;
  final FocusNode focusNode;
  final ValueChanged<String> onBetChanged;
  final VoidCallback? onHalve;
  final VoidCallback? onDouble;
  final ValueChanged<String> onTargetChanged;
  final VoidCallback onPlay;

  /// [stacked] puts bet and target one above the other (beside the stage);
  /// otherwise they share a row above it.
  Widget build({required bool stacked}) {
    final options = [
      for (final step in targets)
        if (step >= beuiSlideMinTarget) step,
    ];
    if (!options.contains(target)) options.add(target);
    options.sort();
    final betField = _BetField(
      controller: betText,
      enabled: !busy,
      invalid: noBet,
      colors: colors,
      label: betLabel,
      currency: currency,
      onChanged: onBetChanged,
      halveLabel: halveLabel,
      doubleLabel: doubleLabel,
      onHalve: onHalve,
      onDouble: onDouble,
    );
    final targetField = _TargetField(
      label: targetLabel,
      colors: colors,
      value: _numText(target),
      enabled: !busy,
      options: [
        for (final step in options)
          BeuiSelectOption(
            value: _numText(step),
            label: beuiCasinoFormatShort(step),
          ),
      ],
      onChanged: onTargetChanged,
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (stacked) ...[
          betField,
          const SizedBox(height: 12),
          targetField,
        ] else
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: betField),
              const SizedBox(width: 12),
              Expanded(child: targetField),
            ],
          ),
        const SizedBox(height: 12),
        _Stats(
          colors: colors,
          rows: [(winChanceLabel, chance), (profitLabel, profit)],
        ),
        const SizedBox(height: 12),
        _StartButton(
          focusNode: focusNode,
          blocked: blocked,
          label: buttonLabel,
          onPressed: onPlay,
        ),
      ],
    );
  }
}

/// The bet field: a pill with the currency, the amount and the ½ and 2× keys.
class _BetField extends StatelessWidget {
  const _BetField({
    required this.controller,
    required this.enabled,
    required this.invalid,
    required this.colors,
    required this.label,
    required this.currency,
    required this.onChanged,
    required this.halveLabel,
    required this.doubleLabel,
    required this.onHalve,
    required this.onDouble,
  });

  final TextEditingController controller;
  final bool enabled;
  final bool invalid;
  final BeuiColors colors;
  final String label;
  final String currency;
  final ValueChanged<String> onChanged;
  final String halveLabel;
  final String doubleLabel;
  final VoidCallback? onHalve;
  final VoidCallback? onDouble;

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        ExcludeSemantics(
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: colors.mutedForeground,
            ),
          ),
        ),
        const SizedBox(height: 6),
        Container(
          height: 40,
          padding: const EdgeInsets.only(left: 12, right: 4),
          decoration: BoxDecoration(
            color: colors.background,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: invalid
                  ? beuiCasinoJackpotText(brightness)
                  : colors.border,
            ),
          ),
          child: Row(
            children: [
              ExcludeSemantics(
                child: Text(
                  currency,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                    color: colors.mutedForeground,
                  ),
                ),
              ),
              const SizedBox(width: 2),
              Expanded(
                child: Semantics(
                  label: label,
                  textField: true,
                  child: TextField(
                    controller: controller,
                    enabled: enabled,
                    onChanged: onChanged,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    autocorrect: false,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                      color: colors.foreground,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                    decoration: null,
                  ),
                ),
              ),
              Semantics(
                label: halveLabel,
                button: true,
                excludeSemantics: true,
                child: BeuiButton(
                  key: const ValueKey('slideHalve'),
                  variant: BeuiButtonVariant.ghost,
                  size: BeuiButtonSize.sm,
                  pressScale: 0.96,
                  onPressed: onHalve,
                  child: const Text('½'),
                ),
              ),
              Semantics(
                label: doubleLabel,
                button: true,
                excludeSemantics: true,
                child: BeuiButton(
                  key: const ValueKey('slideDouble'),
                  variant: BeuiButtonVariant.ghost,
                  size: BeuiButtonSize.sm,
                  pressScale: 0.96,
                  onPressed: onDouble,
                  child: const Text('2×'),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// The target menu: a select over the offered targets, labelled above.
class _TargetField extends StatelessWidget {
  const _TargetField({
    required this.label,
    required this.colors,
    required this.value,
    required this.enabled,
    required this.options,
    required this.onChanged,
  });

  final String label;
  final BeuiColors colors;
  final String value;
  final bool enabled;
  final List<BeuiSelectOption> options;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        ExcludeSemantics(
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: colors.mutedForeground,
            ),
          ),
        ),
        const SizedBox(height: 6),
        BeuiSelect(
          options: options,
          value: value,
          onChanged: onChanged,
          enabled: enabled,
        ),
      ],
    );
  }
}

/// The win chance and the profit on a win.
class _Stats extends StatelessWidget {
  const _Stats({required this.colors, required this.rows});

  final BeuiColors colors;
  final List<(String, String)> rows;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.muted.withValues(alpha: 0.4),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final (label, value) in rows)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Row(
                  children: [
                    Expanded(
                      child: ExcludeSemantics(
                        child: Text(
                          label,
                          style: TextStyle(
                            fontSize: 12,
                            color: colors.mutedForeground,
                          ),
                        ),
                      ),
                    ),
                    Text(
                      value,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: colors.foreground,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// The Start button, full width. It stays focusable while it can't act, so
/// keyboard focus survives a round; a press it refuses does nothing.
class _StartButton extends StatelessWidget {
  const _StartButton({
    required this.focusNode,
    required this.blocked,
    required this.label,
    required this.onPressed,
  });

  final FocusNode focusNode;
  final bool blocked;
  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      enabled: !blocked,
      child: Opacity(
        opacity: blocked ? 0.6 : 1,
        child: SizedBox(
          width: double.infinity,
          child: BeuiButton(
            key: const ValueKey('slideStart'),
            size: BeuiButtonSize.lg,
            borderRadius: BorderRadius.circular(999),
            focusNode: focusNode,
            pressScale: blocked ? 1 : 0.96,
            enableHoverScale: !blocked,
            onPressed: onPressed,
            child: Text(label),
          ),
        ),
      ),
    );
  }
}

/// The stage: the history and sound toggle, the reel, and the eyebrow.
class _Stage extends StatelessWidget {
  const _Stage({
    required this.controller,
    required this.colors,
    required this.brightness,
    required this.tone,
    required this.toneFrom,
    required this.toneAt,
    required this.reduce,
    required this.goal,
    required this.fontFamily,
    required this.eyebrow,
    required this.history,
    required this.historyLabel,
    required this.emptyLabel,
    required this.soundOn,
    required this.soundLabel,
    required this.onToggleSound,
    required this.labelCache,
    required this.announcement,
  });

  final BeuiSlideController controller;
  final BeuiColors colors;
  final Brightness brightness;
  final _Tone tone;
  final _Tone toneFrom;
  final double toneAt;
  final bool reduce;
  final double goal;
  final String? fontFamily;
  final String eyebrow;
  final List<({int id, double value})> history;
  final String historyLabel;
  final String emptyLabel;
  final bool soundOn;
  final String soundLabel;
  final VoidCallback onToggleSound;
  final Map<String, TextPainter> labelCache;
  final String announcement;

  @override
  Widget build(BuildContext context) {
    final live = tone == _Tone.live;
    final icon = switch (tone) {
      _Tone.live => null,
      _Tone.won => Icon(LucideIcons.check, size: 14, color: colors.primary),
      _Tone.lost => Icon(
        LucideIcons.x,
        size: 14,
        color: beuiCasinoJackpotText(brightness),
      ),
      _Tone.idle => null,
    };
    final labelColor = switch (tone) {
      _Tone.won => colors.primary,
      _Tone.lost => beuiCasinoJackpotText(brightness),
      _ => colors.mutedForeground,
    };

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: 32,
          child: Row(
            children: [
              ExcludeSemantics(
                child: SizedBox.square(
                  dimension: 14,
                  child: CustomPaint(
                    painter: _HistoryGlyphPainter(colors.mutedForeground),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _SlideHistory(
                  history: history,
                  brightness: brightness,
                  colors: colors,
                  label: historyLabel,
                  emptyLabel: emptyLabel,
                ),
              ),
              BeuiCrashSoundToggle(
                on: soundOn,
                label: soundLabel,
                onToggle: onToggleSound,
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        // The reel is decoration: the eyebrow below says the state in words.
        ExcludeSemantics(
          child: SizedBox(
            width: double.infinity,
            height: _stageHeight,
            child: RepaintBoundary(
              child: CustomPaint(
                painter: _SlideReelPainter(
                  controller: controller,
                  colors: colors,
                  brightness: brightness,
                  reduce: reduce,
                  goal: goal,
                  fontFamily: fontFamily,
                  toneFrom: toneFrom,
                  toneTo: tone,
                  toneAt: toneAt,
                  labelCache: labelCache,
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: 32,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (icon != null) ...[
                ExcludeSemantics(
                  child: SizedBox.square(
                    dimension: 14,
                    child: Center(child: icon),
                  ),
                ),
                const SizedBox(width: 6),
              ] else if (live) ...[
                ExcludeSemantics(
                  child: Container(
                    width: 6,
                    height: 6,
                    decoration: BoxDecoration(
                      color: colors.primary,
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
                const SizedBox(width: 6),
              ],
              Flexible(
                child: Text(
                  eyebrow,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: labelColor,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ],
          ),
        ),
        BeuiAnnouncer(announcement),
      ],
    );
  }
}

/// Lucide's history glyph, drawn from its path data so it matches the source.
class _HistoryGlyphPainter extends CustomPainter {
  const _HistoryGlyphPainter(this.color);

  final Color color;

  static final List<Path> _paths = [
    beuiSvgPath('M3 12a9 9 0 1 0 9-9 9.75 9.75 0 0 0-6.74 2.74L3 8'),
    beuiSvgPath('M3 3v5h5'),
    beuiSvgPath('M12 7v5l4 2'),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..save()
      ..scale(size.width / 24, size.height / 24);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.75
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = color;
    for (final path in _paths) {
      canvas.drawPath(path, paint);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _HistoryGlyphPainter oldDelegate) =>
      oldDelegate.color != color;
}

/// The recent results, newest first, coloured by heat.
class _SlideHistory extends StatelessWidget {
  const _SlideHistory({
    required this.history,
    required this.brightness,
    required this.colors,
    required this.label,
    required this.emptyLabel,
  });

  final List<({int id, double value})> history;
  final Brightness brightness;
  final BeuiColors colors;
  final String label;
  final String emptyLabel;

  @override
  Widget build(BuildContext context) {
    final value = history.isEmpty
        ? emptyLabel
        : history.map((e) => beuiCasinoFormatMultiplier(e.value)).join(', ');
    return Semantics(
      label: label,
      value: value,
      container: true,
      child: ExcludeSemantics(
        child: ShaderMask(
          shaderCallback: (rect) => const LinearGradient(
            colors: [Colors.black, Colors.black, Colors.transparent],
            stops: [0, 0.85, 1],
          ).createShader(rect),
          blendMode: BlendMode.dstIn,
          child: ClipRect(
            child: history.isEmpty
                ? Text(
                    emptyLabel,
                    maxLines: 1,
                    style: TextStyle(
                      fontSize: 12,
                      color: colors.mutedForeground,
                    ),
                  )
                : SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    physics: const NeverScrollableScrollPhysics(),
                    child: Row(
                      children: [
                        for (final entry in history)
                          Padding(
                            key: ValueKey(entry.id),
                            padding: const EdgeInsets.only(right: 6),
                            child: _SlidePill(
                              value: entry.value,
                              colors: colors,
                              brightness: brightness,
                            ),
                          ),
                      ],
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}

/// One result in the history: neutral, green, amber, or rose from 100×.
class _SlidePill extends StatelessWidget {
  const _SlidePill({
    required this.value,
    required this.colors,
    required this.brightness,
  });

  final double value;
  final BeuiColors colors;
  final Brightness brightness;

  @override
  Widget build(BuildContext context) {
    final jackpot = value >= 100;
    final heat = beuiCasinoHeat(value);
    final fill = jackpot ? casinoJackpotFill : beuiCasinoHeatPillFill(heat);
    final text = jackpot
        ? beuiCasinoJackpotText(brightness)
        : beuiCasinoHeatPillText(heat, brightness, colors.mutedForeground);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: fill,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        child: Text(
          beuiCasinoFormatMultiplier(value),
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w500,
            color: text,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ),
    );
  }
}

// Card faces by value: slate under 2×, green to 10×, amber to 100×, then rose.
// Cards are physical objects, so they keep these colours in both themes.
const Color _slate700 = Color(0xFF3F3F46);
const Color _emerald600 = Color(0xFF059669);
const Color _amber400 = Color(0xFFFBBF24);
const Color _amber950 = Color(0xFF451A03);
const Color _rose600 = Color(0xFFE11D48);
const Color _rose500 = Color(0xFFF43F5E);

// Cover-flow geometry, by distance from the centre in cards: the centre card
// is 12% larger, neighbours turn up to 50° toward it and fade.
const double _centerScale = 1.12;
const double _scaleStep = 0.1;
const double _minScale = 0.8;
const double _turnStep = 30;
const double _maxTurn = 50;
const double _fadeStep = 0.16;
const double _minFade = 0.3;
const double _perspective = 900;
const double _tabHeight = 15;
const double _tabWidth = 36;
const double _lockSeconds = 0.4;
const double _dimOpacity = 0.55;
const double _cardRadius = 12;

/// The edge tab's notch: a 36 × 15 shape with a rounded point.
final Path _tabPath = beuiSvgPath(
  'M0 0h36v2a2 2 0 0 1-2 2h-9.5l-5.2 9.4a1.5 1.5 0 0 1-2.6 0L11.5 4H2a2 2 0 0 1-2-2Z',
);

/// Paints the strip of cards under the edge tabs, from the controller's state.
/// It repaints on the controller's frame signal and never rebuilds the tree.
class _SlideReelPainter extends CustomPainter {
  _SlideReelPainter({
    required this.controller,
    required this.colors,
    required this.brightness,
    required this.reduce,
    required this.goal,
    required this.fontFamily,
    required this.toneFrom,
    required this.toneTo,
    required this.toneAt,
    required this.labelCache,
  }) : super(repaint: controller.frames);

  final BeuiSlideController controller;
  final BeuiColors colors;
  final Brightness brightness;
  final bool reduce;
  final double goal;
  final String? fontFamily;
  final _Tone toneFrom;
  final _Tone toneTo;
  final double toneAt;
  final Map<String, TextPainter> labelCache;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final rect = Offset.zero & size;
    final stage = RRect.fromRectAndRadius(rect, const Radius.circular(12));
    canvas.drawRRect(
      stage,
      Paint()..color = colors.muted.withValues(alpha: 0.4),
    );

    final tiles = controller.reel.tiles;
    final landed = controller.reel.landed;
    final settled = controller.settled;
    final x = controller.x;
    final cx = size.width / 2;
    final cy = size.height / 2;
    final perspective = Matrix4.identity()..setEntry(3, 2, -1 / _perspective);

    // The strip fades out at both sides; the stage and its tabs do not.
    canvas.saveLayer(rect, Paint());
    canvas.clipRRect(stage);
    final centre = beuiSlideJsRound(
      (-x - beuiSlideCardWidth / 2) / beuiSlideCardPitch,
    );
    final first = math.max(0, centre - 14);
    final last = math.min(tiles.length - 1, centre + 14);
    for (var i = first; i <= last; i++) {
      // Distance from the centre, in cards.
      final d =
          (x + i * beuiSlideCardPitch + beuiSlideCardWidth / 2) /
          beuiSlideCardPitch;
      var scale = math.max(_minScale, _centerScale - _scaleStep * d.abs());
      final turn =
          math.max(-_maxTurn, math.min(_maxTurn, d * _turnStep)) *
          math.pi /
          180;
      var fade = math.max(_minFade, 1 - _fadeStep * d.abs());
      final isLanded = i == landed;
      if (isLanded && settled && !reduce) scale *= _swell(controller.pulseAge);
      if (settled && !isLanded) {
        fade *= 1 - (1 - _dimOpacity) * controller.dimMix;
      }
      _paintCard(
        canvas,
        tile: tiles[i],
        transform: _Placement(
          cx: cx,
          cy: cy,
          offset: d * beuiSlideCardPitch,
          turn: turn,
          scale: scale,
          perspective: perspective,
        ),
        fade: fade.clamp(0.0, 1.0),
        wins: tiles[i].multiplier >= goal,
      );
    }
    final mask = Paint()
      ..blendMode = BlendMode.dstIn
      ..shader = const LinearGradient(
        colors: [
          Colors.transparent,
          Colors.black,
          Colors.black,
          Colors.transparent,
        ],
        stops: [0, 0.15, 0.85, 1],
      ).createShader(rect);
    canvas.drawRect(rect, mask);
    canvas.restore();

    canvas.drawRRect(
      stage.deflate(0.5),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = colors.border.withValues(alpha: 0.5),
    );

    final tone = Color.lerp(
      _toneColor(toneFrom),
      _toneColor(toneTo),
      _fadeMix(),
    )!;
    _paintTab(canvas, size, top: true, cx: cx, color: tone);
    _paintTab(canvas, size, top: false, cx: cx, color: tone);
  }

  /// The landed card's swell: 1 → 1.08 → 1, each half on the source's ease-out.
  double _swell(double? age) {
    if (age == null) return 1;
    final p = (age / _lockSeconds).clamp(0.0, 1.0);
    if (p < 0.5) return 1 + 0.08 * beuiEaseOut.transform(p * 2);
    return 1 + 0.08 * (1 - beuiEaseOut.transform((p - 0.5) * 2));
  }

  /// How far the tabs' colour has faded to the new tone, 0 to 1.
  double _fadeMix() {
    final elapsed = controller.frameTime - toneAt;
    if (!elapsed.isFinite || elapsed >= beuiSlideToneSeconds) return 1;
    return beuiEaseOut.transform(
      (elapsed / beuiSlideToneSeconds).clamp(0.0, 1.0),
    );
  }

  Color _toneColor(_Tone tone) => switch (tone) {
    _Tone.live || _Tone.won => colors.primary,
    _Tone.lost => _rose500,
    _Tone.idle => colors.foreground.withValues(alpha: 0.5),
  };

  void _paintTab(
    Canvas canvas,
    Size size, {
    required bool top,
    required double cx,
    required Color color,
  }) {
    final paint = Paint()..color = color;
    canvas.save();
    if (top) {
      canvas.translate(cx - _tabWidth / 2, 0);
    } else {
      // The bottom tab is the top one turned half a circle about its centre.
      canvas.translate(cx, size.height - _tabHeight / 2);
      canvas.rotate(math.pi);
      canvas.translate(-_tabWidth / 2, -_tabHeight / 2);
    }
    canvas.drawPath(_tabPath, paint);
    canvas.restore();
  }

  void _paintCard(
    Canvas canvas, {
    required BeuiSlideTile tile,
    required _Placement transform,
    required double fade,
    required bool wins,
  }) {
    final face = _faceColors(tile.multiplier);
    final rect = Rect.fromCenter(
      center: Offset.zero,
      width: beuiSlideCardWidth,
      height: beuiSlideCardHeight,
    );
    final rr = RRect.fromRectAndRadius(
      rect,
      const Radius.circular(_cardRadius),
    );

    canvas.save();
    transform.apply(canvas);
    canvas.saveLayer(
      rect.inflate(40),
      Paint()..color = Colors.white.withValues(alpha: fade),
    );
    // A soft drop under the card, then the face.
    canvas.drawRRect(
      rr.shift(const Offset(0, 12)),
      Paint()
        ..color = const Color(0x99000000)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 12),
    );
    canvas.drawRRect(rr, Paint()..color = face.background);
    // A hairline and one lit top edge give the flat face its depth.
    canvas.drawRRect(
      rr.deflate(0.5),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = Colors.white.withValues(alpha: 0.12),
    );
    canvas.save();
    canvas.clipRRect(rr);
    canvas.drawRect(
      Rect.fromLTWH(rect.left, rect.top, rect.width, 1),
      Paint()..color = Colors.white.withValues(alpha: 0.3),
    );
    canvas.restore();

    final label = _cardLabel(tile, face.text);
    label.paint(canvas, Offset(-label.width / 2, -label.height / 2));

    if (wins) {
      // A pip on the lower edge marks the cards that would win.
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: const Offset(0, beuiSlideCardHeight / 2 - 12),
            width: 20,
            height: 4,
          ),
          const Radius.circular(2),
        ),
        Paint()..color = face.text.withValues(alpha: 0.6),
      );
    }
    canvas.restore();
    canvas.restore();
  }

  /// A card's face and its text colour, by value: slate under 2×, green to
  /// 10×, amber to 100×, rose from 100×.
  ({Color background, Color text}) _faceColors(double multiplier) {
    if (multiplier >= 100) return (background: _rose600, text: Colors.white);
    if (multiplier >= 10) return (background: _amber400, text: _amber950);
    if (multiplier >= 2) return (background: _emerald600, text: Colors.white);
    return (background: _slate700, text: Colors.white);
  }

  /// The multiplier on a card: the whole part large, the decimals and the sign
  /// smaller. Four or more whole digits drop a size to stay inside the card.
  TextPainter _cardLabel(BeuiSlideTile tile, Color color) {
    final shown = beuiCasinoFormatMultiplier(
      tile.multiplier,
    ).replaceAll('×', '');
    final parts = shown.split('.');
    final whole = parts[0];
    final decimals = parts.length > 1 ? parts[1] : null;
    final big = whole.length >= 4 ? 16.0 : 20.0;
    final key = '$shown|${color.toARGB32()}|$big|$fontFamily';
    final cached = labelCache[key];
    if (cached != null) return cached;
    if (labelCache.length > 240) {
      for (final painter in labelCache.values) {
        painter.dispose();
      }
      labelCache.clear();
    }
    final painter = TextPainter(
      textDirection: TextDirection.ltr,
      text: TextSpan(
        style: TextStyle(
          fontFamily: fontFamily,
          fontSize: big,
          fontWeight: FontWeight.w600,
          height: 1,
          color: color,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
        children: [
          TextSpan(text: whole),
          if (decimals != null)
            TextSpan(
              text: '.$decimals',
              style: TextStyle(fontSize: big * 0.7),
            ),
          TextSpan(
            text: '×',
            style: TextStyle(
              fontSize: big * 0.7,
              color: color.withValues(alpha: 0.7),
            ),
          ),
        ],
      ),
    )..layout();
    labelCache[key] = painter;
    return painter;
  }

  @override
  bool shouldRepaint(covariant _SlideReelPainter oldDelegate) => true;
}

/// Where one card sits: its offset from the centre, its turn and its scale,
/// viewed through the stage's perspective.
class _Placement {
  const _Placement({
    required this.cx,
    required this.cy,
    required this.offset,
    required this.turn,
    required this.scale,
    required this.perspective,
  });

  final double cx;
  final double cy;
  final double offset;
  final double turn;
  final double scale;
  final Matrix4 perspective;

  /// Applies the placement to [canvas]. The stage centre is the perspective
  /// origin, as in the source; the card is drawn centred on its own origin.
  void apply(Canvas canvas) {
    canvas.translate(cx, cy);
    canvas.transform(perspective.storage);
    canvas.translate(offset, 0);
    canvas.transform(_rotationY(turn).storage);
    canvas.scale(scale);
  }
}

/// A rotation about the Y axis in CSS's convention, so the neighbours turn
/// toward the centre as they do in the source.
Matrix4 _rotationY(double angle) {
  final c = math.cos(angle);
  final s = math.sin(angle);
  return Matrix4.identity()
    ..setEntry(0, 0, c)
    ..setEntry(0, 2, s)
    ..setEntry(2, 0, -s)
    ..setEntry(2, 2, c);
}
