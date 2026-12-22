// The frame every Crash design sits in, shared by the plane, balloon and tower:
// one card with the recent rounds and sound, the 10:7 stage with the readout
// pinned top left, the result ticket and the controls. Each design only paints
// its stage. Ported from components/motion/crash.tsx and crash/crash-parts.tsx.
//
// One Ticker drives the round. It repaints the stage through a repaint
// listenable and rebuilds only the readout's multiplier text; discrete events
// (start, cash out, crash) rebuild the shell itself, once each.

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import 'package:flutter/services.dart';
import '../../locale/beui_locale.dart';
import '../../sound/sound_engine.dart';
import '../../sound/sound_provider.dart';
import '../../theme/beui_colors.dart';
import '../../tokens/icons.dart';
import '../_announcer.dart';
import '../_svg_path.dart';
import '_game_parts.dart';
import '_game_sounds.dart';
import 'crash_controller.dart';

/// English strings for the Crash games, from components/motion/crash/messages.ts.
const BeuiMessages crashMessages = {
  'region': 'Crash',
  'recentCrashes': 'Recent crashes',
  'recentEmpty': 'Recent rounds show here',
  'sound': 'Sound',
  'auto': 'Auto',
  'autoOff': 'Off',
  'start': 'Start',
  'starting': 'Starting…',
  'cashOut': 'Cash out {multiplier}',
  'crashing': 'Crashing…',
  'skip': 'Skip to crash',
  'waiting': 'Waiting for crash',
  'playAgain': 'Play again',
  'stateReady': 'Ready',
  'stateStarting': 'Starting',
  'stateFlying': 'In flight',
  'stateCashedOut': 'Cashed out',
  'stateCrashed': 'Crashed',
  'statusIdle': 'Start a round',
  'statusFlying': 'Cash out before it crashes',
  'statusAuto': 'Auto cash out at {multiplier}',
  'statusCloseCall': 'Crashed at {multiplier}, a close call',
  'statusFlewOn': 'It flew on to {multiplier}',
  'statusShort': 'Short of your {target} target',
  'statusStillIn': 'You were still in',
  'cashedBadge': 'Cashed out {multiplier}',
  'announceStarting': 'Starting round.',
  'announceStarted': 'Round started.',
  'announceStartedAuto': 'Round started. Auto cash out at {multiplier}.',
  'announceStartFailed': "The round couldn't start. Try again.",
  'announceCashedOut': 'Cashed out at {multiplier}.',
  'announceCrashed': 'Crashed at {multiplier}.',
  'announceLost': 'Crashed at {multiplier}. The round is lost.',
  'result': 'Round result',
  'hideResult': 'Hide result and show the flight',
  'crashedAt': 'Crashed at',
  'flight': 'Flight',
  'seconds': '{seconds}s',
  'oddsBeaten': 'Odds beaten',
  'odds': '1 in {odds}',
  'leftAt': 'You left at',
  'autoTarget': 'Auto target',
  'autoMark': 'Auto {multiplier}',
  'targetMark': 'target',
  'targetMarkValue': 'target {multiplier}',
  'lastMark': 'Last {multiplier}',
  'targetMarkTower': 'Target {multiplier}',
};

/// Auto cash-out targets offered in the menu, after Off.
const List<double> crashAutoSteps = [1.5, 2, 3, 5, 10, 25, 100];

/// Width of the viewBox the stages draw in, and the height of the plane's
/// graph in the same units. A stage is 10:7 in every design.
const double crashStageWidth = 400;

/// The clock a design's painter reads each frame: seconds since the crash, the
/// cash out and the round start. Written by the shell's Ticker, read by
/// painters, never listened to.
class BeuiCrashClock {
  /// Seconds since the round crashed, or null while it has not.
  double? sinceCrash;

  /// Seconds since the player cashed out, or null.
  double? sinceCashOut;

  /// Seconds since the round started, or null before it starts.
  double? sinceStart;

  /// Seconds since the readout last pulsed (a milestone), or null.
  double? sincePulse;

  /// The scenery's opacity: 1 in flight, easing to 0 while a skip runs the
  /// flight out (a 200ms transition, as the source's scenery fades).
  double sceneOpacity = 1;
}

/// A design's look at the round for one frame: the controller, the colours, the
/// clock and whether motion is reduced.
class BeuiCrashStageLook {
  /// Creates a look.
  const BeuiCrashStageLook({
    required this.controller,
    required this.clock,
    required this.colors,
    required this.brightness,
    required this.reduce,
    required this.text,
    this.fontFamily,
  });

  /// The theme's body font family, so stage labels match the app's text.
  final String? fontFamily;

  /// The round.
  final BeuiCrashController controller;

  /// Per-frame times.
  final BeuiCrashClock clock;

  /// The palette.
  final BeuiColors colors;

  /// Light or dark, for the heat colours.
  final Brightness brightness;

  /// Whether decoration should stop.
  final bool reduce;

  /// Translates a message key.
  final BeuiTranslator text;
}

/// The painter a design builds for one stage. Designs extend this and read the
/// round through [BeuiCrashStageLook].
typedef BeuiCrashPaintBuilder =
    CustomPainter Function(BeuiCrashStageLook look, Listenable repaint);

/// The shell's inputs, passed through by each design.
class BeuiCrashShellConfig {
  /// Creates a shell config.
  const BeuiCrashShellConfig({required this.paint, this.miniature});

  /// Paints the stage.
  final BeuiCrashPaintBuilder paint;

  /// The design's replay of the round on the result ticket, or null.
  final Widget Function(BeuiCrashMiniature miniature)? miniature;
}

/// What a design's ticket miniature replays.
class BeuiCrashMiniature {
  /// Creates the miniature's data.
  const BeuiCrashMiniature({
    required this.crash,
    required this.cashed,
    required this.cashedT,
    required this.target,
    required this.reduce,
  });

  /// The crash point.
  final double crash;

  /// The cash-out multiplier, or null if lost.
  final double? cashed;

  /// Seconds into the flight at the cash out.
  final double? cashedT;

  /// The auto target, when the round crashed short of it.
  final double? target;

  /// Whether motion is reduced.
  final bool reduce;
}

/// Announces one round event to assistive tech.
String _announcementText(BeuiTranslator text, BeuiCrashAnnouncement a) {
  final m = a.value == null ? '' : beuiCasinoFormatMultiplier(a.value!);
  switch (a.kind) {
    case BeuiCrashAnnouncementKind.started:
      return text('announceStarted');
    case BeuiCrashAnnouncementKind.startedAuto:
      return text('announceStartedAuto', {'multiplier': m});
    case BeuiCrashAnnouncementKind.starting:
      return text('announceStarting');
    case BeuiCrashAnnouncementKind.startFailed:
      return text('announceStartFailed');
    case BeuiCrashAnnouncementKind.cashedOut:
      return text('announceCashedOut', {'multiplier': m});
    case BeuiCrashAnnouncementKind.milestone:
      return beuiCasinoFormatShort(a.value!);
    case BeuiCrashAnnouncementKind.crashed:
      return text('announceCrashed', {'multiplier': m});
    case BeuiCrashAnnouncementKind.lost:
      return text('announceLost', {'multiplier': m});
  }
}

/// The frame of one Crash game: card, history, stage, ticket, controls. It owns
/// the round: the controller is built here from the game's props, and its
/// events drive the sounds, the ticket and the announcements.
class BeuiCrashShell extends StatefulWidget {
  /// Creates a shell.
  const BeuiCrashShell({
    required this.config,
    required this.sound,
    required this.onSoundChanged,
    required this.semanticLabel,
    required this.labels,
    required this.live,
    required this.autoCashOut,
    required this.onAutoChanged,
    required this.onStart,
    required this.onCashOut,
    required this.onCrash,
    required this.getCrashPoint,
    required this.reveal,
    required this.random,
    required this.houseEdge,
    super.key,
  });

  /// The design.
  final BeuiCrashShellConfig config;

  /// Whether sounds play.
  final bool sound;

  /// Called when the sound button is pressed.
  final ValueChanged<bool> onSoundChanged;

  /// The game's accessible name.
  final String semanticLabel;

  /// Per-instance strings.
  final BeuiMessages? labels;

  /// Whether rounds are server-decided ([reveal] delivers their crash point).
  final bool live;

  /// The controlled auto target, or null for off.
  final double? autoCashOut;

  /// Called when the Auto menu changes.
  final ValueChanged<double?> onAutoChanged;

  /// Passed to the controller's onStart.
  final void Function(int round)? onStart;

  /// Passed to the controller's onCashOut.
  final void Function(double multiplier)? onCashOut;

  /// Passed to the controller's onCrash.
  final void Function(double crashPoint, double? cashedOut)? onCrash;

  /// Passed to the controller as its crash point source.
  final FutureOr<double> Function()? getCrashPoint;

  /// The live reveal, or null.
  final BeuiCrashReveal? reveal;

  /// Random source for the fair crash point.
  final math.Random? random;

  /// House edge for the fair crash point.
  final double houseEdge;

  @override
  State<BeuiCrashShell> createState() => BeuiCrashShellState();
}

/// The shell's state. Public so a design's tests can find it.
class BeuiCrashShellState extends State<BeuiCrashShell>
    with TickerProviderStateMixin {
  final ValueNotifier<int> _frame = ValueNotifier<int>(0);
  final BeuiCrashClock _clock = BeuiCrashClock();
  late final Ticker _ticker;
  late BeuiCrashController controller;
  late final AnimationController _ticketIn;
  final FocusNode _mainFocus = FocusNode(debugLabel: 'Crash main action');
  Duration _last = Duration.zero;
  double _elapsed = 0;
  double? _crashElapsed;
  double? _cashElapsed;
  double? _startElapsed;
  Timer? _ticketTimer;
  int? _openRound;
  int _announced = 0;
  String _announcement = '';
  int _lastPulse = 0;
  double? _pulseElapsed;
  bool _tickerRunning = false;
  BeuiCrashPhase _lastPhase = BeuiCrashPhase.idle;
  double? _lastCashed;
  BeuiCrashStageLook? _lookCache;
  late void Function() _unsubscribe;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_onTick);
    _ticketIn = AnimationController.unbounded(vsync: this);
    controller = _buildController();
    _unsubscribe = controller.addListener(_onRoundChanged);
  }

  BeuiCrashController _buildController() {
    return BeuiCrashController(
      autoCashOut: widget.autoCashOut,
      live: widget.live,
      random: widget.random,
      houseEdge: widget.houseEdge,
      getCrashPoint: widget.getCrashPoint,
      onStart: (round) => widget.onStart?.call(round),
      onCashOut: (multiplier) => widget.onCashOut?.call(multiplier),
      onCrash: (crash, cashed) => widget.onCrash?.call(crash, cashed),
      onMilestone: (count) {
        if (mounted) _play(beuiCasinoGemSound(count));
      },
      onError: (error, stack) => FlutterError.reportError(
        FlutterErrorDetails(exception: error, stack: stack),
      ),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    controller.reduce = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
  }

  @override
  void didUpdateWidget(covariant BeuiCrashShell oldWidget) {
    super.didUpdateWidget(oldWidget);
    // The target follows the parent's value; it applies from the next round.
    controller.syncAutoCashOut(widget.autoCashOut);
    if (widget.reveal != oldWidget.reveal) {
      controller.reveal = widget.reveal;
    }
  }

  @override
  void dispose() {
    _stopTicker();
    _ticker.dispose();
    _ticketTimer?.cancel();
    _ticketIn.dispose();
    _frame.dispose();
    _mainFocus.dispose();
    _unsubscribe();
    controller.dispose();
    super.dispose();
  }

  void _onTick(Duration now) {
    final dt = (now - _last).inMicroseconds / 1e6;
    _last = now;
    _elapsed = now.inMicroseconds / 1e6;
    bool alive;
    try {
      alive = controller.tick(dt.clamp(0, 0.1));
    } catch (error, stack) {
      FlutterError.reportError(
        FlutterErrorDetails(exception: error, stack: stack),
      );
      alive = false;
    }
    if (controller.isCrashed) {
      _crashElapsed ??= _elapsed;
    }
    _clock.sinceCrash = _crashElapsed == null
        ? null
        : _elapsed - _crashElapsed!;
    _clock.sinceCashOut = _cashElapsed == null
        ? null
        : _elapsed - _cashElapsed!;
    _clock.sinceStart = _startElapsed == null
        ? null
        : _elapsed - _startElapsed!;
    if (controller.pulse != _lastPulse) {
      _lastPulse = controller.pulse;
      _pulseElapsed = _elapsed;
    }
    _clock.sincePulse = _pulseElapsed == null
        ? null
        : _elapsed - _pulseElapsed!;
    final sceneTarget = controller.skipping ? 0.0 : 1.0;
    final step = dt / 0.2;
    final gap = sceneTarget - _clock.sceneOpacity;
    _clock.sceneOpacity += gap.clamp(-step, step);
    _frame.value++;
    if (!alive) _stopTicker();
  }

  void _stopTicker() {
    if (_tickerRunning) {
      _ticker.stop();
      _tickerRunning = false;
    }
  }

  void _startTicker() {
    if (!_tickerRunning && TickerMode.valuesOf(context).enabled) {
      _last = Duration.zero;
      _tickerRunning = true;
      _ticker.start();
    }
  }

  /// Runs on every round change: starts or stops the frame loop, opens the
  /// ticket, plays a cue for a change and announces new events.
  void _onRoundChanged() {
    if (!mounted) return;
    final phase = controller.phase;
    final cashed = controller.cashed;
    if (phase == BeuiCrashPhase.running &&
        _lastPhase != BeuiCrashPhase.running) {
      _crashElapsed = null;
      _cashElapsed = null;
      _startElapsed = null;
      _startTicker();
    }
    // A cash out plays at once, as the press does, not when the crash lands.
    if (cashed != null && _lastCashed == null) {
      _cashElapsed = _elapsed;
      _play(casinoCashOutSound);
    }
    if (phase == BeuiCrashPhase.crashed &&
        _lastPhase != BeuiCrashPhase.crashed) {
      _play(casinoMineSound);
      _ticketTimer?.cancel();
      final round = controller.round;
      final delay = MediaQuery.disableAnimationsOf(context) ? 0.15 : 0.7;
      _ticketTimer = Timer(Duration(milliseconds: (delay * 1000).round()), () {
        if (mounted) setState(() => _openRound = round);
      });
    }
    _lastPhase = phase;
    _lastCashed = cashed;
    final all = controller.announcements;
    if (_announced > all.length) _announced = 0;
    final fresh = all.sublist(_announced);
    _announced = all.length;
    setState(() {});
    if (fresh.isNotEmpty) {
      final text = _text;
      _announcement = fresh.map((a) => _announcementText(text, a)).join(' ');
    }
  }

  BeuiTranslator get _text =>
      BeuiTranslator.of(context, 'Crash', crashMessages, widget.labels);

  void _handleAct() {
    if (!mounted) return;
    controller.act();
  }

  void _play(BeuiSound sound, {double volume = 1}) {
    if (!mounted) return;
    beuiPlaySound(context, sound, enabled: widget.sound, volume: volume);
  }

  @override
  Widget build(BuildContext context) {
    final text = _text;
    final colors = BeuiColors.resolve(context);
    final brightness = Theme.of(context).brightness;
    final reduce = MediaQuery.disableAnimationsOf(context);
    final design = widget.config;
    final look = BeuiCrashStageLook(
      controller: controller,
      clock: _clock,
      colors: colors,
      brightness: brightness,
      reduce: reduce,
      text: text,
      fontFamily: Theme.of(context).textTheme.bodyMedium?.fontFamily,
    );
    _lookCache = look;
    final round = controller.round;
    final crashed = controller.isCrashed;
    final cashed = controller.cashed;
    final lost = crashed && cashed == null;
    final resultShown = crashed && _openRound == round;
    final eyebrow = text(
      lost
          ? 'stateCrashed'
          : crashed
          ? 'stateCashedOut'
          : controller.isFlying
          ? 'stateFlying'
          : controller.isStarting
          ? 'stateStarting'
          : 'stateReady',
    );
    final live = controller.isFlying && cashed == null;

    return Semantics(
      container: true,
      label: widget.semanticLabel,
      child: Focus(
        onKeyEvent: (node, event) {
          if (event is KeyDownEvent &&
              event.logicalKey == LogicalKeyboardKey.escape &&
              resultShown) {
            setState(() => _openRound = null);
            _mainFocus.requestFocus();
            return KeyEventResult.handled;
          }
          return KeyEventResult.ignored;
        },
        child: Container(
          width: double.infinity,
          constraints: const BoxConstraints(maxWidth: 448),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: colors.border),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                height: 32,
                child: Row(
                  children: [
                    const SizedBox(width: 4),
                    CustomPaint(
                      size: const Size.square(14),
                      painter: _HistoryGlyphPainter(colors.mutedForeground),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: BeuiCrashHistoryStrip(
                        history: controller.history,
                        reduce: reduce,
                        label: text('recentCrashes'),
                        emptyLabel: text('recentEmpty'),
                        colors: colors,
                        brightness: brightness,
                      ),
                    ),
                    BeuiCrashSoundToggle(
                      on: widget.sound,
                      label: text('sound'),
                      onToggle: () => widget.onSoundChanged(!widget.sound),
                    ),
                  ],
                ),
              ),
              AspectRatio(
                aspectRatio: 10 / 7,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: ColoredBox(
                    color: colors.muted.withValues(alpha: 0.4),
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        final scale = constraints.maxWidth / crashStageWidth;
                        return Stack(
                          fit: StackFit.expand,
                          children: [
                            RepaintBoundary(
                              child: CustomPaint(
                                painter: design.paint(look, _frame),
                                isComplex: true,
                                willChange: true,
                              ),
                            ),
                            Positioned(
                              left: 16,
                              top: 16,
                              child: IgnorePointer(
                                child: _Readout(
                                  eyebrow: eyebrow,
                                  state: crashed
                                      ? (lost ? _Eyebrow.lost : _Eyebrow.won)
                                      : (live ? _Eyebrow.live : _Eyebrow.idle),
                                  controller: controller,
                                  frame: _frame,
                                  colors: colors,
                                  text: text,
                                  brightness: brightness,
                                  reduce: reduce,
                                  scale: scale,
                                  status: _statusText(text),
                                ),
                              ),
                            ),
                            // Speaks each round event once, through the shared
                            // live region (empty until the first event).
                            BeuiAnnouncer(_announcement),
                            if (resultShown)
                              Positioned.fill(
                                child: BeuiCrashTicket(
                                  controller: controller,
                                  text: text,
                                  colors: colors,
                                  brightness: brightness,
                                  reduce: reduce,
                                  miniature: design.miniature,
                                  onDismiss: () =>
                                      setState(() => _openRound = null),
                                ),
                              ),
                          ],
                        );
                      },
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              BeuiCrashControls(
                controller: controller,
                text: text,
                colors: colors,
                frame: _frame,
                focusNode: _mainFocus,
                onAct: _handleAct,
                onAutoChanged: widget.onAutoChanged,
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _statusText(BeuiTranslator text) {
    final crashed = controller.isCrashed;
    final cashed = controller.cashed;
    final multiplier = controller.multiplier;
    if (crashed) {
      if (cashed != null) {
        return multiplier / cashed < 1.1
            ? text('statusCloseCall', {
                'multiplier': beuiCasinoFormatMultiplier(multiplier),
              })
            : text('statusFlewOn', {
                'multiplier': beuiCasinoFormatMultiplier(multiplier),
              });
      }
      final target = controller.roundAuto;
      return target != null
          ? text('statusShort', {'target': beuiCasinoFormatShort(target)})
          : text('statusStillIn');
    }
    final shown = controller.isFlying
        ? controller.roundAuto
        : controller.autoCashOut;
    if (shown != null) {
      return text('statusAuto', {
        'multiplier': beuiCasinoFormatMultiplier(shown),
      });
    }
    return controller.isFlying ? text('statusFlying') : text('statusIdle');
  }

  /// Plays the cue for a milestone; designs call this through the controller's
  /// onMilestone so a round's sound follows its state, not the frame.
  void playMilestone(int streak) => _play(beuiCasinoGemSound(streak));

  /// Plays the cash-out arpeggio.
  void playCashOut() => _play(casinoCashOutSound);

  /// Plays the crash blast.
  void playCrash() => _play(casinoMineSound);

  /// The look the last frame was built from; for tests.
  BeuiCrashStageLook? get lastLook => _lookCache;
}

enum _Eyebrow { idle, live, won, lost }

/// The small label, multiplier and status pinned top left on the stage.
class _Readout extends StatelessWidget {
  const _Readout({
    required this.eyebrow,
    required this.state,
    required this.controller,
    required this.frame,
    required this.colors,
    required this.text,
    required this.brightness,
    required this.reduce,
    required this.scale,
    required this.status,
  });

  final String eyebrow;
  final _Eyebrow state;
  final BeuiCrashController controller;
  final ValueListenable<int> frame;
  final BeuiColors colors;
  final BeuiTranslator text;
  final Brightness brightness;
  final bool reduce;
  final double scale;
  final String status;

  @override
  Widget build(BuildContext context) {
    final lostColor = beuiCasinoJackpotText(brightness);
    final labelColor = state == _Eyebrow.lost
        ? lostColor
        : state == _Eyebrow.won
        ? colors.primary
        : colors.mutedForeground;
    final crashed = controller.isCrashed;
    final cashed = controller.cashed;
    final final_ = crashed && cashed != null;
    final scaleFactor = scale.clamp(0.8, 1.2);
    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: 240 * scaleFactor),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            height: 16,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (state != _Eyebrow.idle) ...[
                  _EyebrowIcon(state: state, color: labelColor),
                  const SizedBox(width: 6),
                ],
                Flexible(
                  child: Text(
                    eyebrow.toUpperCase(),
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w500,
                      letterSpacing: 0.88,
                      color: labelColor,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 4),
          ValueListenableBuilder<int>(
            valueListenable: frame,
            builder: (context, _, _) {
              final settled = controller.cashed;
              final value = settled != null && crashed
                  ? settled
                  : controller.multiplier;
              final heat = beuiCasinoHeat(controller.multiplier);
              final color = crashed && cashed == null
                  ? lostColor
                  : final_
                  ? colors.primary
                  : beuiCasinoHeatText(heat, brightness, colors.foreground);
              return Text(
                beuiCasinoFormatMultiplier(value),
                style: TextStyle(
                  fontSize: 30 * scaleFactor,
                  fontWeight: FontWeight.w600,
                  letterSpacing: -0.5,
                  fontFeatures: const [FontFeature.tabularFigures()],
                  color: color,
                  height: 1.1,
                ),
              );
            },
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: 24,
            child: _StatusPill(
              controller: controller,
              status: status,
              colors: colors,
              text: text,
            ),
          ),
        ],
      ),
    );
  }
}

class _EyebrowIcon extends StatelessWidget {
  const _EyebrowIcon({required this.state, required this.color});

  final _Eyebrow state;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final Widget child;
    switch (state) {
      case _Eyebrow.live:
        child = Container(
          width: 6,
          height: 6,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        );
      case _Eyebrow.won:
        child = Icon(LucideIcons.check, size: 14, color: color);
      case _Eyebrow.lost:
        child = Icon(LucideIcons.x, size: 14, color: color);
      case _Eyebrow.idle:
        child = const SizedBox.shrink();
    }
    return SizedBox.square(dimension: 14, child: Center(child: child));
  }
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({
    required this.controller,
    required this.status,
    required this.colors,
    required this.text,
  });

  final BeuiCrashController controller;
  final String status;
  final BeuiColors colors;
  final BeuiTranslator text;

  @override
  Widget build(BuildContext context) {
    final cashed = controller.cashed;
    if (cashed != null && !controller.isCrashed) {
      return Align(
        alignment: Alignment.centerLeft,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: colors.primary,
            borderRadius: BorderRadius.circular(999),
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(8, 0, 10, 0),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  LucideIcons.check,
                  size: 14,
                  color: colors.primaryForeground,
                ),
                const SizedBox(width: 4),
                // Shortens on a narrow stage instead of overflowing the readout.
                Flexible(
                  child: Text(
                    text('cashedBadge', {
                      'multiplier': beuiCasinoFormatMultiplier(cashed),
                    }),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      color: colors.primaryForeground,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }
    return Text(
      status,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        fontSize: 12,
        color: colors.mutedForeground,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
    );
  }
}

/// The recent rounds, newest first, sliding in from the left and coloured by
/// heat.
class BeuiCrashHistoryStrip extends StatelessWidget {
  /// Creates the strip.
  const BeuiCrashHistoryStrip({
    required this.history,
    required this.reduce,
    required this.label,
    required this.emptyLabel,
    required this.colors,
    required this.brightness,
    super.key,
  });

  /// Newest first.
  final List<({int id, double value})> history;

  /// Whether motion is reduced.
  final bool reduce;

  /// Accessible name.
  final String label;

  /// Shown before the first round.
  final String emptyLabel;

  /// The palette.
  final BeuiColors colors;

  /// Light or dark.
  final Brightness brightness;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: label,
      container: true,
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
                  style: TextStyle(fontSize: 12, color: colors.mutedForeground),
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
                          child: _HistoryPill(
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
    );
  }
}

class _HistoryPill extends StatelessWidget {
  const _HistoryPill({
    required this.value,
    required this.colors,
    required this.brightness,
  });

  final double value;
  final BeuiColors colors;
  final Brightness brightness;

  @override
  Widget build(BuildContext context) {
    final heat = beuiCasinoHeat(value);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: beuiCasinoHeatPillFill(heat),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        child: Text(
          beuiCasinoFormatMultiplier(value),
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w500,
            color: beuiCasinoHeatPillText(
              heat,
              brightness,
              colors.mutedForeground,
            ),
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ),
    );
  }
}

/// The sound toggle: a quiet 32px icon button in the card's header.
class BeuiCrashSoundToggle extends StatelessWidget {
  /// Creates the toggle.
  const BeuiCrashSoundToggle({
    required this.on,
    required this.label,
    required this.onToggle,
    super.key,
  });

  /// Whether sound is on.
  final bool on;

  /// The name and tooltip.
  final String label;

  /// Called on press.
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final colors = BeuiColors.resolve(context);
    return Tooltip(
      message: label,
      child: Semantics(
        button: true,
        toggled: on,
        label: label,
        excludeSemantics: true,
        child: SizedBox.square(
          dimension: 32,
          child: IconButton(
            padding: EdgeInsets.zero,
            onPressed: onToggle,
            icon: Icon(
              on ? LucideIcons.volume_2 : LucideIcons.volume_x,
              size: 16,
              color: on ? colors.foreground : colors.mutedForeground,
            ),
          ),
        ),
      ),
    );
  }
}

/// The end-of-round receipt over a dimmed stage. It has no buttons; tapping the
/// stage or pressing Escape puts it away.
class BeuiCrashTicket extends StatelessWidget {
  /// Creates the ticket overlay.
  const BeuiCrashTicket({
    required this.controller,
    required this.text,
    required this.colors,
    required this.brightness,
    required this.reduce,
    required this.miniature,
    required this.onDismiss,
    super.key,
  });

  /// The round.
  final BeuiCrashController controller;

  /// Translations.
  final BeuiTranslator text;

  /// The palette.
  final BeuiColors colors;

  /// Light or dark.
  final Brightness brightness;

  /// Whether motion is reduced.
  final bool reduce;

  /// The design's replay, or null.
  final Widget Function(BeuiCrashMiniature miniature)? miniature;

  /// Called when the scrim is tapped.
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final cashed = controller.cashed;
    final won = cashed != null;
    final crash = controller.multiplier;
    final roundAuto = controller.roundAuto;
    return Stack(
      children: [
        Positioned.fill(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onDismiss,
            child: ColoredBox(
              color: colors.background.withValues(alpha: 0.55),
              child: const SizedBox.expand(),
            ),
          ),
        ),
        Center(
          child: Padding(
            padding: const EdgeInsets.all(16),
            // A short or narrow stage scales the receipt down rather than
            // clipping it, as the source's container queries do.
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: SizedBox(
                width: 272,
                child: Semantics(
                  label: text('result'),
                  container: true,
                  child: Container(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(16),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.3),
                          blurRadius: 16,
                          offset: const Offset(0, 12),
                        ),
                      ],
                    ),
                    child: _TicketBody(
                      won: won,
                      cashed: cashed,
                      crash: crash,
                      flight: controller.t,
                      roundAuto: roundAuto,
                      fair: controller.fair,
                      text: text,
                      colors: colors,
                      brightness: brightness,
                      reduce: reduce,
                      miniature: miniature == null
                          ? null
                          : miniature!(
                              BeuiCrashMiniature(
                                crash: crash,
                                cashed: cashed,
                                cashedT: controller.cashedT,
                                target: won ? null : roundAuto,
                                reduce: reduce,
                              ),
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

/// The receipt's body: the outcome above a tear line, the round's figures and
/// the design's miniature below. The notch mask is a clip path.
class _TicketBody extends StatelessWidget {
  const _TicketBody({
    required this.won,
    required this.cashed,
    required this.crash,
    required this.flight,
    required this.roundAuto,
    required this.fair,
    required this.text,
    required this.colors,
    required this.brightness,
    required this.reduce,
    required this.miniature,
  });

  final bool won;
  final double? cashed;
  final double crash;
  final double flight;
  final double? roundAuto;
  final bool fair;
  final BeuiTranslator text;
  final BeuiColors colors;
  final Brightness brightness;
  final bool reduce;
  final Widget? miniature;

  @override
  Widget build(BuildContext context) {
    final rows = <Widget>[
      _Row(label: text('crashedAt'), value: beuiCasinoFormatMultiplier(crash)),
      _Row(
        label: text('flight'),
        value: text('seconds', {'seconds': flight.toStringAsFixed(1)}),
      ),
      if (won && fair)
        _Row(
          label: text('oddsBeaten'),
          value: text('odds', {'odds': beuiCasinoFormatOdds(cashed!)}),
        )
      else if (won)
        _Row(label: text('leftAt'), value: beuiCasinoFormatMultiplier(cashed!))
      else
        _Row(
          label: text('autoTarget'),
          value: roundAuto == null
              ? text('autoOff')
              : beuiCasinoFormatShort(roundAuto!),
        ),
    ];
    return ClipPath(
      clipper: const _TicketClipper(),
      child: ColoredBox(
        color: colors.card,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              height: 104,
              padding: const EdgeInsets.symmetric(horizontal: 20),
              color: won
                  ? colors.primary.withValues(alpha: 0.1)
                  : const Color(0x1AF43F5E),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    (won ? text('stateCashedOut') : text('stateCrashed'))
                        .toUpperCase(),
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      letterSpacing: 0.6,
                      color: won
                          ? colors.primary
                          : beuiCasinoJackpotText(brightness),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    won
                        ? beuiCasinoFormatMultiplier(cashed!)
                        : beuiCasinoFormatMultiplier(crash),
                    style: TextStyle(
                      fontSize: 30,
                      fontWeight: FontWeight.w600,
                      color: won ? colors.foreground : colors.mutedForeground,
                      decoration: won ? null : TextDecoration.lineThrough,
                      decorationThickness: 2,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
            ),
            Container(
              margin: const EdgeInsets.symmetric(horizontal: 16),
              height: 2,
              child: CustomPaint(painter: _DashedRulePainter(colors.border)),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        for (final row in rows)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 6),
                            child: row,
                          ),
                      ],
                    ),
                  ),
                  if (miniature != null) ...[
                    const SizedBox(width: 16),
                    miniature!,
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final colors = BeuiColors.resolve(context);
    return Row(
      children: [
        Expanded(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 12, color: colors.mutedForeground),
          ),
        ),
        const SizedBox(width: 8),
        Text(
          value,
          maxLines: 1,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w500,
            color: colors.foreground,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }
}

/// Clips the receipt to a rounded card with half-circle notches cut out at
/// the tear line, the source's radial-gradient mask.
class _TicketClipper extends CustomClipper<Path> {
  const _TicketClipper();

  @override
  Path getClip(Size size) {
    const radius = 16.0;
    const notch = 9.0;
    const tear = 104.0;
    final path = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          Offset.zero & size,
          const Radius.circular(radius),
        ),
      );
    final notches = Path()
      ..addOval(Rect.fromCircle(center: const Offset(0, tear), radius: notch))
      ..addOval(
        Rect.fromCircle(center: Offset(size.width, tear), radius: notch),
      );
    return Path.combine(PathOperation.difference, path, notches);
  }

  @override
  bool shouldReclip(covariant CustomClipper<Path> oldClipper) => false;
}

class _DashedRulePainter extends CustomPainter {
  _DashedRulePainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 2;
    const dash = 6.0;
    const gap = 4.0;
    final y = size.height / 2;
    var x = 0.0;
    while (x < size.width) {
      canvas.drawLine(Offset(x, y), Offset(x + dash, y), paint);
      x += dash + gap;
    }
  }

  @override
  bool shouldRepaint(covariant _DashedRulePainter oldDelegate) =>
      oldDelegate.color != color;
}

/// The Auto menu and the main action, in one 40px row.
class BeuiCrashControls extends StatelessWidget {
  /// Creates the controls.
  const BeuiCrashControls({
    required this.controller,
    required this.text,
    required this.colors,
    required this.frame,
    required this.focusNode,
    required this.onAct,
    required this.onAutoChanged,
    super.key,
  });

  /// The round.
  final BeuiCrashController controller;

  /// Translations.
  final BeuiTranslator text;

  /// The palette.
  final BeuiColors colors;

  /// Frame clock for the progress bar.
  final ValueListenable<int> frame;

  /// Focus for the main action.
  final FocusNode focusNode;

  /// Start, cash out or skip.
  final VoidCallback onAct;

  /// Auto menu change.
  final ValueChanged<double?> onAutoChanged;

  @override
  Widget build(BuildContext context) {
    final busy = controller.actionBusy;
    final cashed = controller.cashed;
    final running = controller.isFlying;
    final starting = controller.isStarting;
    final crashKnown = controller.crashKnown;
    final overtaken = controller.overtaken;
    final String label;
    if (starting) {
      label = text('starting');
    } else if (running) {
      if (cashed == null) {
        label = overtaken
            ? text('crashing')
            : text('cashOut', {
                'multiplier': beuiCasinoFormatMultiplier(controller.multiplier),
              });
      } else {
        label = crashKnown ? text('skip') : text('waiting');
      }
    } else if (controller.isCrashed) {
      label = text('playAgain');
    } else {
      label = text('start');
    }
    final liveCashOut = running && cashed == null && !overtaken;
    final spoken = liveCashOut
        ? text('cashOut', {'multiplier': ''}).trim()
        : label;
    final auto = controller.autoCashOut;
    final target = running ? controller.roundAuto : null;
    return SizedBox(
      height: 40,
      child: Row(
        children: [
          SizedBox(
            width: 128,
            child: _AutoMenu(
              auto: auto,
              enabled: !running && !starting,
              text: text,
              colors: colors,
              onChanged: onAutoChanged,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Semantics(
              button: true,
              enabled: !busy,
              child: FilledButton(
                focusNode: focusNode,
                onPressed: busy ? null : onAct,
                style: FilledButton.styleFrom(
                  backgroundColor: colors.primary,
                  foregroundColor: colors.primaryForeground,
                  disabledBackgroundColor: colors.primary.withValues(
                    alpha: 0.6,
                  ),
                  disabledForegroundColor: colors.primaryForeground.withValues(
                    alpha: 0.6,
                  ),
                  minimumSize: const Size.fromHeight(40),
                  maximumSize: const Size.fromHeight(40),
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  shape: const StadiumBorder(),
                  textStyle: TextStyle(
                    fontFamily: Theme.of(
                      context,
                    ).textTheme.labelLarge?.fontFamily,
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    // The cash-out label climbs with the readout, so it is
                    // rebuilt per frame from the same notifier, and the spoken
                    // name stays "Cash out" rather than changing every frame.
                    Semantics(
                      label: spoken,
                      excludeSemantics: true,
                      child: ValueListenableBuilder<int>(
                        valueListenable: frame,
                        builder: (context, _, _) {
                          final shown = liveCashOut
                              ? text('cashOut', {
                                  'multiplier': beuiCasinoFormatMultiplier(
                                    controller.multiplier,
                                  ),
                                })
                              : label;
                          return Text(
                            shown,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          );
                        },
                      ),
                    ),
                    if (target != null)
                      Positioned(
                        left: 0,
                        right: 0,
                        bottom: -8,
                        child: ValueListenableBuilder<int>(
                          valueListenable: frame,
                          builder: (context, _, _) {
                            final fraction = (target > 1
                                ? (beuiCrashLog(controller.multiplier) /
                                          beuiCrashLog(target))
                                      .clamp(0.0, 1.0)
                                : 0.0);
                            return FractionallySizedBox(
                              alignment: Alignment.centerLeft,
                              widthFactor: fraction,
                              child: Container(
                                height: 3,
                                color: colors.primaryForeground.withValues(
                                  alpha: 0.45,
                                ),
                              ),
                            );
                          },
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
  }
}

/// The natural log of a multiplier. The auto-target progress bar fills on this
/// scale, the one the multiplier grows on, so it moves at a steady pace.
double beuiCrashLog(double multiplier) =>
    multiplier <= 0 ? 0 : math.log(multiplier);

/// Lucide's `history` glyph, which this flutter_lucide version does not ship.
/// Drawn from its path data: 24 units, 2 wide, round caps and joins.
class _HistoryGlyphPainter extends CustomPainter {
  _HistoryGlyphPainter(this.color);

  final Color color;

  static final List<Path> _paths = [
    beuiSvgPath('M3 12a9 9 0 1 0 9-9 9.75 9.75 0 0 0-6.74 2.74L3 8'),
    beuiSvgPath('M3 3v5h5'),
    beuiSvgPath('M12 7v5l4 2'),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas
      ..save()
      ..scale(size.width / 24, size.height / 24);
    for (final path in _paths) {
      canvas.drawPath(path, paint);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _HistoryGlyphPainter oldDelegate) =>
      oldDelegate.color != color;
}

/// The Auto cash-out menu.
class _AutoMenu extends StatelessWidget {
  const _AutoMenu({
    required this.auto,
    required this.enabled,
    required this.text,
    required this.colors,
    required this.onChanged,
  });

  final double? auto;
  final bool enabled;
  final BeuiTranslator text;
  final BeuiColors colors;
  final ValueChanged<double?> onChanged;

  @override
  Widget build(BuildContext context) {
    final steps = <double?>[null, ...crashAutoSteps];
    if (auto != null && !crashAutoSteps.contains(auto)) {
      steps
        ..add(auto)
        ..sort((a, b) => (a ?? 0).compareTo(b ?? 0));
    }
    return Semantics(
      label: text('auto'),
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: colors.border),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: DropdownButtonHideUnderline(
            child: DropdownButton<double?>(
              isExpanded: true,
              // The Lucide chevron, as the source's Select trigger draws it.
              icon: Icon(
                LucideIcons.chevron_down,
                size: 16,
                color: colors.mutedForeground,
              ),
              value: auto,
              onChanged: enabled ? onChanged : null,
              style: TextStyle(
                fontFamily: Theme.of(context).textTheme.bodyMedium?.fontFamily,
                fontSize: 14,
                color: colors.foreground,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
              selectedItemBuilder: (context) => [
                for (final step in steps)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      '${text('auto')}  ${step == null ? text('autoOff') : beuiCasinoFormatShort(step)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
              ],
              items: [
                for (final step in steps)
                  DropdownMenuItem<double?>(
                    value: step,
                    child: Text(
                      step == null
                          ? text('autoOff')
                          : beuiCasinoFormatShort(step),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A tick step of 1, 2 or 5 times a power of ten, at least [min]. Float noise
/// is dropped, so steps add up cleanly.
double beuiCrashNiceAtLeast(double min) {
  final power = math.pow(10, (math.log(min) / math.ln10).floor()).toDouble();
  for (final unit in const [1, 2, 5, 10]) {
    if (unit * power >= min) {
      return double.parse((unit * power).toStringAsPrecision(12));
    }
  }
  return double.parse((10 * power).toStringAsPrecision(12));
}
