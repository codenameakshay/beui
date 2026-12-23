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
import 'dart:ui' show ImageFilter;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/scheduler.dart';

import 'package:flutter/services.dart';
import '../../locale/beui_locale.dart';
import '../../sound/sound_engine.dart';
import '../../sound/sound_provider.dart';
import '../../theme/beui_colors.dart';
import '../../tokens/icons.dart';
import '../_announcer.dart';
import '../_svg_path.dart';
import '../../tokens/motion.dart';
import '../_engine.dart';
import '../_focus_ring.dart';
import '../_focusable_detector.dart';
import '../button/base.dart';
import '../number_ticker.dart';
import '../select.dart';
import '_game_parts.dart';
import '_game_sounds.dart';
import '_game_widgets.dart';
import 'crash_controller.dart';

/// English strings for the Crash games, from components/motion/crash/messages.ts.
const BeuiMessages beuiCrashMessages = {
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
    with SingleTickerProviderStateMixin {
  final ValueNotifier<int> _frame = ValueNotifier<int>(0);
  final BeuiCrashClock _clock = BeuiCrashClock();
  late final Ticker _ticker;
  late BeuiCrashController controller;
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
    controller
      ..syncAutoCashOut(widget.autoCashOut)
      ..live = widget.live
      ..getCrashPoint = widget.getCrashPoint
      ..houseEdge = widget.houseEdge;
    if (widget.reveal != oldWidget.reveal) {
      controller.reveal = widget.reveal;
    }
  }

  @override
  void dispose() {
    _stopTicker();
    _ticker.dispose();
    _ticketTimer?.cancel();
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
      // The whole gap, however long: a plane keeps flying while the app is in
      // the background, and a live round must not fall behind its server.
      alive = controller.tick(math.max(0, dt));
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
    if (!alive && !_playingOut) _stopTicker();
  }

  /// Whether the crash or a parachute is still playing after the round ended.
  /// The longest crash is the tower's: 0.75s, its blocks letting go in turn.
  bool get _playingOut =>
      controller.isCrashed &&
      ((_clock.sinceCrash ?? 0) < 1.25 || (_clock.sinceCashOut ?? 2.2) < 2.2);

  void _stopTicker() {
    if (_tickerRunning) {
      _ticker.stop();
      _tickerRunning = false;
    }
  }

  void _startTicker() {
    // A hidden tab mutes the ticker rather than keeping it from starting: a
    // crash point can arrive there, and the round must fly once it is shown.
    if (!_tickerRunning) {
      _last = Duration.zero;
      _elapsed = 0;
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
      _pulseElapsed = null;
      _lastPulse = 0;
      _startTicker();
      _startElapsed = _elapsed;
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
    final count = math.min(all.length, controller.announced - _announced);
    final fresh = all.sublist(all.length - count);
    _announced = controller.announced;
    setState(() {});
    if (fresh.isNotEmpty) {
      final text = _text;
      _announcement = fresh.map((a) => _announcementText(text, a)).join(' ');
    }
  }

  BeuiTranslator get _text =>
      BeuiTranslator.of(context, 'crash', beuiCrashMessages, widget.labels);

  void _closeResult() {
    setState(() => _openRound = null);
    _mainFocus.requestFocus();
  }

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
        // Only listens: the card itself is no Tab stop.
        canRequestFocus: false,
        onKeyEvent: (node, event) {
          if (event is KeyDownEvent &&
              event.logicalKey == LogicalKeyboardKey.escape &&
              resultShown) {
            _closeResult();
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
                                  key: const ValueKey('crash-readout'),
                                  eyebrow: eyebrow,
                                  state: crashed
                                      ? (lost
                                            ? BeuiCasinoEyebrowState.lost
                                            : BeuiCasinoEyebrowState.won)
                                      : (live
                                            ? BeuiCasinoEyebrowState.live
                                            : BeuiCasinoEyebrowState.idle),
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
                            Positioned.fill(
                              child: _TicketPresence(
                                ticket: resultShown
                                    ? BeuiCrashTicket(
                                        key: ValueKey<int>(round),
                                        controller: controller,
                                        text: text,
                                        colors: colors,
                                        brightness: brightness,
                                        reduce: reduce,
                                        miniature: design.miniature,
                                        onDismiss: _closeResult,
                                      )
                                    : null,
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
    super.key,
  });

  final String eyebrow;
  final BeuiCasinoEyebrowState state;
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
    final width = scale * crashStageWidth;
    return ConstrainedBox(
      // The stage less its 16px insets.
      constraints: BoxConstraints(maxWidth: math.max(0, width - 32)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          BeuiCasinoEyebrow(
            label: eyebrow,
            state: state,
            reduce: reduce,
            colors: colors,
            brightness: brightness,
          ),
          const SizedBox(height: 4),
          // Keyed by round, so each round starts with a fresh readout, as the
          // source's `key={round}` does.
          _CrashMultiplier(
            key: ValueKey<int>(controller.round),
            controller: controller,
            frame: frame,
            colors: colors,
            lostColor: lostColor,
            brightness: brightness,
            reduce: reduce,
            // Smaller on narrow stages: text-3xl, and text-4xl from 320px.
            fontSize: width >= 320 ? 36 : 30,
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: 24,
            child: _StatusPill(
              key: const ValueKey('crash-status'),
              controller: controller,
              status: status,
              colors: colors,
              text: text,
              reduce: reduce,
            ),
          ),
        ],
      ),
    );
  }
}

/// The live multiplier. It shakes once on a loss, swells on each milestone and,
/// when the crash hands the readout your cash out, blurs in. Only the number's
/// own text rebuilds with the frame clock; the motion wraps it and is not
/// rebuilt with it.
class _CrashMultiplier extends StatefulWidget {
  const _CrashMultiplier({
    required this.controller,
    required this.frame,
    required this.colors,
    required this.lostColor,
    required this.brightness,
    required this.reduce,
    required this.fontSize,
    super.key,
  });

  final BeuiCrashController controller;
  final ValueListenable<int> frame;
  final BeuiColors colors;
  final Color lostColor;
  final Brightness brightness;
  final bool reduce;
  final double fontSize;

  @override
  State<_CrashMultiplier> createState() => _CrashMultiplierState();
}

class _CrashMultiplierState extends State<_CrashMultiplier>
    with TickerProviderStateMixin {
  // The source's SHAKE keyframes: x 0, -6, 6, -3, 3, 0, each segment on the
  // ease-out, over 300ms.
  late final AnimationController _shake;
  late final Animation<double> _shakeX;
  // Each milestone restarts a swell from 1.08 to 1 on the pulse spring.
  late final SingleMotionController _swell;
  // The cash out handed to the readout: 0 to 1 on the swap spring.
  late final SingleMotionController _settle;

  int _pulseSeen = 0;
  bool _lostSeen = false;
  bool _finalSeen = false;
  bool _syncQueued = false;

  bool get _lostNow =>
      widget.controller.isCrashed && widget.controller.cashed == null;
  bool get _finalNow =>
      widget.controller.isCrashed && widget.controller.cashed != null;

  @override
  void initState() {
    super.initState();
    _shake = AnimationController(vsync: this, duration: casinoShakeDuration);
    _shakeX = TweenSequence<double>([
      for (final (from, to) in const [
        (0.0, -6.0),
        (-6.0, 6.0),
        (6.0, -3.0),
        (-3.0, 3.0),
        (3.0, 0.0),
      ])
        TweenSequenceItem(
          tween: Tween<double>(
            begin: from,
            end: to,
          ).chain(CurveTween(curve: beuiEaseOut)),
          weight: 1,
        ),
    ]).animate(_shake);
    _swell = SingleMotionController(
      motion: SpringMotion(casinoPulseSpring),
      vsync: this,
      initialValue: 1,
    );
    _settle = SingleMotionController(
      motion: SpringMotion(casinoSwapSpring),
      vsync: this,
      initialValue: 1,
    );
    // The state a round starts in, read without animating.
    _pulseSeen = widget.controller.pulse;
    _lostSeen = _lostNow;
    _finalSeen = _finalNow;
    widget.frame.addListener(_sync);
  }

  @override
  void didUpdateWidget(covariant _CrashMultiplier oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.frame != widget.frame) {
      oldWidget.frame.removeListener(_sync);
      widget.frame.addListener(_sync);
    }
    _queueSync();
  }

  @override
  void dispose() {
    widget.frame.removeListener(_sync);
    _shake.dispose();
    _swell.dispose();
    _settle.dispose();
    super.dispose();
  }

  /// Runs [_sync] after the frame. Starting an animation while the parent is
  /// building would notify listeners mid-build.
  void _queueSync() {
    if (_syncQueued) return;
    _syncQueued = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _syncQueued = false;
      if (mounted) _sync();
    });
  }

  /// Plays whatever the round just changed: a loss shakes, a milestone swells,
  /// and the cash out settles in. Reduced motion moves nothing.
  void _sync() {
    if (!mounted) return;
    final lost = _lostNow;
    final finalNow = _finalNow;
    final pulse = widget.controller.pulse;
    if (!widget.reduce) {
      if (lost && !_lostSeen) {
        _shake.forward(from: 0);
      }
      if (pulse != _pulseSeen && !finalNow) {
        _swell.value = 1.08;
        _swell.animateTo(1).ignore();
      }
      if (finalNow && !_finalSeen) {
        _settle.value = 0;
        _settle.animateTo(1).ignore();
      }
    } else if (finalNow && !_finalSeen) {
      // Reduced motion only fades the final number in.
      _settle.value = 0;
      _settle.animateTo(1).ignore();
    }
    _lostSeen = lost;
    _finalSeen = finalNow;
    _pulseSeen = pulse;
  }

  @override
  Widget build(BuildContext context) {
    final number = ValueListenableBuilder<int>(
      valueListenable: widget.frame,
      builder: (context, _, _) {
        final controller = widget.controller;
        final crashed = controller.isCrashed;
        final cashed = controller.cashed;
        final settled = cashed != null && crashed ? cashed : null;
        final value = settled ?? controller.multiplier;
        final heat = beuiCasinoHeat(controller.multiplier);
        final color = crashed && cashed == null
            ? widget.lostColor
            : crashed && cashed != null
            ? widget.colors.primary
            : beuiCasinoHeatText(
                heat,
                widget.brightness,
                widget.colors.foreground,
              );
        // The colour fades over 150ms, as the source's transition-colors does.
        // Merged with the ambient style: a plain TextStyle here would drop the
        // app's typeface, since AnimatedDefaultTextStyle replaces it.
        return AnimatedDefaultTextStyle(
          duration: const Duration(milliseconds: 150),
          curve: beuiEaseOut,
          style: DefaultTextStyle.of(context).style.merge(
            TextStyle(
              fontSize: widget.fontSize,
              fontWeight: FontWeight.w600,
              letterSpacing: -0.5,
              fontFeatures: const [FontFeature.tabularFigures()],
              color: color,
              height: 1.1,
            ),
          ),
          child: Text(beuiCasinoFormatMultiplier(value)),
        );
      },
    );
    return AnimatedBuilder(
      animation: Listenable.merge([_shake, _swell, _settle]),
      child: number,
      builder: (context, child) {
        final finalNow = _finalNow;
        final reduce = widget.reduce;
        final shakeX = reduce ? 0.0 : _shakeX.value;
        final t = _settle.value;
        final swell = finalNow || reduce ? 1.0 : _swell.value;
        final finalScale = reduce ? 1.0 : 0.96 + 0.04 * t;
        final blur = finalNow && !reduce
            ? beuiBlurSigma(4) * (1 - t).clamp(0.0, 1.0)
            : 0.0;
        Widget out = Transform.scale(
          scale: finalNow ? finalScale : swell,
          child: child,
        );
        if (blur > 0.01) {
          out = ImageFiltered(
            imageFilter: ImageFilter.blur(sigmaX: blur, sigmaY: blur),
            child: out,
          );
        }
        if (finalNow) {
          out = Opacity(opacity: t.clamp(0.0, 1.0), child: out);
        }
        return Transform.translate(offset: Offset(shakeX, 0), child: out);
      },
    );
  }
}

/// The line under the multiplier: a solid badge from the cash out until the
/// crash, and the round's status otherwise. A change is the source's
/// AnimatePresence in popLayout: the outgoing line stays where it was and fades
/// out over 120ms, while the incoming one enters on the swap spring. The line
/// on the first build does not animate.
class _StatusPill extends StatefulWidget {
  const _StatusPill({
    required this.controller,
    required this.status,
    required this.colors,
    required this.text,
    required this.reduce,
    super.key,
  });

  final BeuiCrashController controller;
  final String status;
  final BeuiColors colors;
  final BeuiTranslator text;
  final bool reduce;

  @override
  State<_StatusPill> createState() => _StatusPillState();
}

/// What the status line shows: the cash-out badge, or a status string.
class _StatusLine {
  const _StatusLine({required this.badge, required this.text});

  final bool badge;
  final String text;

  @override
  bool operator ==(Object other) =>
      other is _StatusLine && other.badge == badge && other.text == text;

  @override
  int get hashCode => Object.hash(badge, text);
}

class _StatusPillState extends State<_StatusPill>
    with TickerProviderStateMixin {
  late _StatusLine _line = _lineFor(widget);
  _StatusLine? _leaving;
  // The entering line: 0 to 1 on the swap spring.
  late final SingleMotionController _enter;
  // The leaving line: 0 to 1 over the exit duration, shown as 1 minus it.
  late final AnimationController _exit;
  bool _enterQueued = false;
  // Counts swaps, so a leaving line's finish only clears its own swap.
  int _swapId = 0;
  bool _awaitingEnter = false;
  bool _awaitingExit = false;

  static _StatusLine _lineFor(_StatusPill widget) {
    final cashed = widget.controller.cashed;
    if (cashed != null && !widget.controller.isCrashed) {
      return _StatusLine(
        badge: true,
        text: widget.text('cashedBadge', {
          'multiplier': beuiCasinoFormatMultiplier(cashed),
        }),
      );
    }
    return _StatusLine(badge: false, text: widget.status);
  }

  @override
  void initState() {
    super.initState();
    _enter = SingleMotionController(
      motion: SpringMotion(casinoSwapSpring),
      vsync: this,
      initialValue: 1,
    );
    _exit = AnimationController(
      vsync: this,
      duration: casinoExitDuration,
      value: 1,
    );
  }

  @override
  void didUpdateWidget(covariant _StatusPill oldWidget) {
    super.didUpdateWidget(oldWidget);
    final next = _lineFor(widget);
    if (next == _line) return;
    _leaving = _line;
    _line = next;
    _awaitingEnter = true;
    _awaitingExit = true;
    _queueSwap();
  }

  @override
  void dispose() {
    _enter.dispose();
    _exit.dispose();
    super.dispose();
  }

  /// Starts the swap after the frame: the new line is drawn at rest on the
  /// frame it appears, and the controllers may not change during build.
  void _queueSwap() {
    if (_enterQueued) return;
    _enterQueued = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _enterQueued = false;
      if (!mounted) return;
      final id = ++_swapId;
      setState(() {
        _awaitingEnter = false;
        _awaitingExit = false;
      });
      _enter.value = 0;
      _enter.animateTo(1).ignore();
      if (_leaving != null) {
        _exit.value = 0;
        _exit.forward().whenComplete(() {
          if (mounted && id == _swapId) setState(() => _leaving = null);
        });
      }
    });
  }

  Widget _lineView(_StatusLine line, double t, {required bool entering}) {
    final colors = widget.colors;
    final reduce = widget.reduce;
    Widget content;
    if (line.badge) {
      content = SizedBox(
        height: 24,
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
                    line.text,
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
    } else {
      content = Text(
        line.text,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontSize: 12,
          color: colors.mutedForeground,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      );
    }
    if (!entering) return content;
    final p = t.clamp(0.0, 1.0);
    if (!reduce) {
      // A badge scales from .96 and a status line rises 4px; both blur 4px out.
      content = line.badge
          ? Transform.scale(scale: 0.96 + 0.04 * t, child: content)
          : Transform.translate(offset: Offset(0, 4 * (1 - t)), child: content);
      final sigma = beuiBlurSigma(4) * (1 - p);
      if (sigma > 0.01) {
        content = ImageFiltered(
          imageFilter: ImageFilter.blur(sigmaX: sigma, sigmaY: sigma),
          child: content,
        );
      }
    }
    return Opacity(opacity: p, child: content);
  }

  @override
  Widget build(BuildContext context) {
    final leaving = _leaving;
    return Stack(
      alignment: Alignment.centerLeft,
      clipBehavior: Clip.none,
      children: [
        if (leaving != null)
          Positioned(
            top: 0,
            bottom: 0,
            left: 0,
            child: IgnorePointer(
              child: ExcludeSemantics(
                child: AnimatedBuilder(
                  animation: _exit,
                  builder: (context, _) => Align(
                    alignment: Alignment.centerLeft,
                    child: Opacity(
                      opacity: _awaitingExit
                          ? 1
                          : (1 - beuiEaseOut.transform(_exit.value)).clamp(
                              0.0,
                              1.0,
                            ),
                      child: _lineView(leaving, 1, entering: false),
                    ),
                  ),
                ),
              ),
            ),
          ),
        AnimatedBuilder(
          animation: _enter,
          builder: (context, _) => Align(
            alignment: Alignment.centerLeft,
            child: _lineView(
              _line,
              _awaitingEnter ? 0 : _enter.value,
              entering: true,
            ),
          ),
        ),
      ],
    );
  }
}

/// The recent rounds: [BeuiCasinoHistory] without the 100× tier.
typedef BeuiCrashHistoryStrip = BeuiCasinoHistory;

/// The sound toggle in the card's header.
typedef BeuiCrashSoundToggle = BeuiCasinoSoundToggle;

// Rises with a little settle (a rare, end-of-round moment), leaves quickly: the
// source's `{ type: "spring", duration: 0.4, bounce: 0.15 }` and 150ms.
final SpringDescription _ticketSpring = beuiCasinoSpringFor(0.4, 0.15);
const double _ticketExitSeconds = 0.15;
// The spring and the last chunk (240ms in, 250ms long) have both ended by then.
const double _ticketEnterSeconds = 0.9;

/// Keeps a ticket on the stage while it leaves, as it was when it was put away.
/// The next round has begun by then, so the leaving one must not be rebuilt.
class _TicketPresence extends StatefulWidget {
  const _TicketPresence({required this.ticket});

  final BeuiCrashTicket? ticket;

  @override
  State<_TicketPresence> createState() => _TicketPresenceState();
}

class _TicketPresenceState extends State<_TicketPresence>
    with SingleTickerProviderStateMixin {
  late final AnimationController _exit;
  BeuiCrashTicket? _shown;

  @override
  void initState() {
    super.initState();
    _shown = widget.ticket;
    _exit =
        AnimationController(
          vsync: this,
          duration: Duration(milliseconds: (_ticketExitSeconds * 1000).round()),
        )..addStatusListener((status) {
          if (status == AnimationStatus.completed) {
            setState(() => _shown = null);
          }
        });
  }

  @override
  void didUpdateWidget(_TicketPresence oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.ticket != null) {
      _shown = widget.ticket;
      _exit.reset();
    } else if (oldWidget.ticket != null) {
      _exit.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _exit.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final shown = _shown;
    if (shown == null) return const SizedBox.shrink();
    final leaving = widget.ticket == null;
    return IgnorePointer(
      ignoring: leaving,
      child: ExcludeFocus(
        excluding: leaving,
        child: ExcludeSemantics(
          excluding: leaving,
          child: _TicketExit(progress: _exit, child: shown),
        ),
      ),
    );
  }
}

/// How far the ticket has left, 0 to 1, for the veil and the card to read.
class _TicketExit extends InheritedNotifier<Animation<double>> {
  const _TicketExit({required Animation<double> progress, required super.child})
    : super(notifier: progress);

  static double of(BuildContext context) => beuiEaseOut.transform(
    context.dependOnInheritedWidgetOfExactType<_TicketExit>()!.notifier!.value,
  );
}

/// The end-of-round receipt over a dimmed stage. It has no buttons; tapping the
/// stage or pressing Escape puts it away. It rises on a spring and its parts
/// arrive in reading order; reduced motion fades it in.
class BeuiCrashTicket extends StatefulWidget {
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
  State<BeuiCrashTicket> createState() => _BeuiCrashTicketState();
}

class _BeuiCrashTicketState extends State<BeuiCrashTicket>
    with SingleTickerProviderStateMixin {
  // Seconds since the ticket opened, as one clock for all of its parts.
  late final AnimationController _enter;
  // The round it reports, read once: the controller moves on to the next one.
  late final double? _cashed;
  late final double _crash;
  late final double _flight;
  late final double? _roundAuto;
  late final bool _fair;
  late final Widget? _miniature;

  @override
  void initState() {
    super.initState();
    final controller = widget.controller;
    _cashed = controller.cashed;
    _crash = controller.multiplier;
    _flight = controller.t;
    _roundAuto = controller.roundAuto;
    _fair = controller.fair;
    _miniature = widget.miniature?.call(
      BeuiCrashMiniature(
        crash: _crash,
        cashed: _cashed,
        cashedT: controller.cashedT,
        target: _cashed != null ? null : _roundAuto,
        reduce: widget.reduce,
      ),
    );
    _enter = AnimationController(
      vsync: this,
      upperBound: _ticketEnterSeconds,
      duration: Duration(milliseconds: (_ticketEnterSeconds * 1000).round()),
    )..forward();
  }

  @override
  void dispose() {
    _enter.dispose();
    super.dispose();
  }

  /// A part that rises 6px into place over 250ms, [delay] seconds in.
  Widget _chunk(double delay, Widget child) => AnimatedBuilder(
    animation: _enter,
    child: child,
    builder: (context, child) {
      final p = beuiEaseOut.transform(
        ((_enter.value - (widget.reduce ? 0 : delay)) / 0.25).clamp(0.0, 1.0),
      );
      return Opacity(
        opacity: p,
        child: Transform.translate(
          offset: Offset(0, widget.reduce ? 0 : 6 * (1 - p)),
          child: child,
        ),
      );
    },
  );

  @override
  Widget build(BuildContext context) {
    final exit = _TicketExit.of(context);
    final reduce = widget.reduce;
    final veil = _HideResult(
      label: widget.text('hideResult'),
      color: widget.colors.background.withValues(alpha: 0.55),
      onHide: widget.onDismiss,
    );
    final ticket = Semantics(
      label: widget.text('result'),
      container: true,
      child: CustomPaint(
        painter: BeuiCasinoTicketShadow(beuiCasinoTicketTear(context)),
        child: _TicketBody(
          won: _cashed != null,
          cashed: _cashed,
          crash: _crash,
          flight: _flight,
          roundAuto: _roundAuto,
          fair: _fair,
          text: widget.text,
          colors: widget.colors,
          brightness: widget.brightness,
          chunk: _chunk,
          miniature: _miniature,
        ),
      ),
    );
    return Stack(
      children: [
        Positioned.fill(
          child: AnimatedBuilder(
            animation: _enter,
            child: veil,
            builder: (context, child) => Opacity(
              opacity:
                  beuiEaseOut.transform((_enter.value / 0.2).clamp(0.0, 1.0)) *
                  (1 - exit),
              child: child,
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
                child: AnimatedBuilder(
                  animation: _enter,
                  child: ticket,
                  builder: (context, child) {
                    final now = _enter.value;
                    if (reduce) {
                      return Opacity(
                        opacity: (now / 0.2).clamp(0.0, 1.0) * (1 - exit),
                        child: child,
                      );
                    }
                    final p = _enter.isCompleted
                        ? 1.0
                        : beuiCrashSpringAt(_ticketSpring, 0, 1, now);
                    return Opacity(
                      opacity: p.clamp(0.0, 1.0) * (1 - exit),
                      child: Transform.translate(
                        offset: Offset(0, 16 * (1 - p) + 8 * exit),
                        child: Transform.scale(
                          scale: (0.96 + 0.04 * p) * (1 - 0.02 * exit),
                          child: child,
                        ),
                      ),
                    );
                  },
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
    required this.chunk,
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

  /// Wraps a part so it arrives after a delay in seconds.
  final Widget Function(double delay, Widget child) chunk;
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
      clipper: BeuiCasinoTicketClipper(beuiCasinoTicketTear(context)),
      child: ColoredBox(
        color: colors.card,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              height: beuiCasinoTicketTear(context),
              padding: const EdgeInsets.symmetric(horizontal: 20),
              color: won
                  ? colors.primary.withValues(alpha: 0.1)
                  : const Color(0x1AF43F5E),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  chunk(
                    0.05,
                    Text(
                      (won ? text('stateCashedOut') : text('stateCrashed'))
                          .toUpperCase(),
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        // tracking-wide
                        letterSpacing: 0.3,
                        color: won
                            ? beuiCasinoPrimaryText(colors, brightness)
                            : beuiCasinoJackpotText(brightness),
                      ),
                    ),
                  ),
                  const SizedBox(height: 4),
                  chunk(
                    0.1,
                    won
                        ? BeuiNumberTicker(
                            value: cashed!,
                            decimals: 2,
                            formatNumber: (value) =>
                                beuiCasinoFormatOdds(value.toDouble()),
                            suffix: '×',
                            startOnView: false,
                            duration: const Duration(milliseconds: 600),
                            stagger: const Duration(milliseconds: 50),
                            style: TextStyle(
                              fontSize: 30,
                              fontWeight: FontWeight.w600,
                              color: colors.foreground,
                            ),
                          )
                        : Text(
                            beuiCasinoFormatMultiplier(crash),
                            style: TextStyle(
                              fontSize: 30,
                              fontWeight: FontWeight.w600,
                              color: colors.mutedForeground,
                              decoration: TextDecoration.lineThrough,
                              decorationThickness: 2,
                              // CSS strikes through in the text's own colour.
                              decorationColor: colors.mutedForeground,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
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
                    child: chunk(
                      0.18,
                      Column(
                        mainAxisSize: MainAxisSize.min,
                        spacing: 6,
                        children: rows,
                      ),
                    ),
                  ),
                  if (miniature != null) ...[
                    const SizedBox(width: 16),
                    chunk(0.24, miniature!),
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
              onChanged: onAutoChanged,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Semantics(
              button: true,
              enabled: !busy,
              child: Stack(
                // Passes the row's tight width on, so the button fills the rest
                // of the row as the source's flex-1 does.
                fit: StackFit.passthrough,
                children: [
                  // aria-disabled, not disabled: the button stays bound and keeps
                  // keyboard focus while the crash point is on its way. The
                  // controller ignores the press, as the source does.
                  Opacity(
                    opacity: busy ? 0.6 : 1,
                    child: _CrashMainButton(
                      focusNode: focusNode,
                      busy: busy,
                      onAct: onAct,
                      child: Semantics(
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
                              style: const TextStyle(
                                fontFeatures: [FontFeature.tabularFigures()],
                              ),
                            );
                          },
                        ),
                      ),
                    ),
                  ),
                  // Progress toward the auto target: the bottom 3px of the pill,
                  // on the log scale the multiplier grows on.
                  if (target != null)
                    Positioned.fill(
                      child: IgnorePointer(
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(999),
                          child: Align(
                            alignment: Alignment.bottomCenter,
                            child: ValueListenableBuilder<int>(
                              valueListenable: frame,
                              builder: (context, _, _) {
                                final fraction = target > 1
                                    ? (beuiCrashLog(controller.multiplier) /
                                              beuiCrashLog(target))
                                          .clamp(0.0, 1.0)
                                    : 0.0;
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
  }
}

/// The main action: a [BeuiButton] with the source's press scale, 0.96 when it
/// can act and no press or hover response while it cannot.
///
/// A held Enter does not repeat the action: the source prevents repeated Enter
/// presses, so the press that starts or cashes out a round is the only one. The
/// guard sits on [focusNode], which sees a key before the button's own shortcut.
class _CrashMainButton extends StatefulWidget {
  const _CrashMainButton({
    required this.focusNode,
    required this.busy,
    required this.onAct,
    required this.child,
  });

  final FocusNode focusNode;
  final bool busy;
  final VoidCallback onAct;
  final Widget child;

  @override
  State<_CrashMainButton> createState() => _CrashMainButtonState();
}

class _CrashMainButtonState extends State<_CrashMainButton> {
  @override
  void initState() {
    super.initState();
    widget.focusNode.onKeyEvent = _onKeyEvent;
  }

  @override
  void didUpdateWidget(covariant _CrashMainButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.focusNode != widget.focusNode) {
      if (oldWidget.focusNode.onKeyEvent == _onKeyEvent) {
        oldWidget.focusNode.onKeyEvent = null;
      }
      widget.focusNode.onKeyEvent = _onKeyEvent;
    }
  }

  @override
  void dispose() {
    if (widget.focusNode.onKeyEvent == _onKeyEvent) {
      widget.focusNode.onKeyEvent = null;
    }
    super.dispose();
  }

  KeyEventResult _onKeyEvent(FocusNode node, KeyEvent event) {
    if (event is KeyRepeatEvent &&
        event.logicalKey == LogicalKeyboardKey.enter) {
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final busy = widget.busy;
    return BeuiButton(
      key: const ValueKey('crash-main'),
      focusNode: widget.focusNode,
      onPressed: widget.onAct,
      pressScale: busy ? 1 : 0.96,
      enableHoverScale: !busy,
      child: widget.child,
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
    required this.onChanged,
  });

  final double? auto;
  final bool enabled;
  final BeuiTranslator text;
  final ValueChanged<double?> onChanged;

  @override
  Widget build(BuildContext context) {
    final steps = <double?>[null, ...crashAutoSteps];
    if (auto != null && !crashAutoSteps.contains(auto)) {
      steps
        ..add(auto)
        ..sort((a, b) => (a ?? 0).compareTo(b ?? 0));
    }
    return BeuiSelect(
      leadingLabel: text('auto'),
      enabled: enabled,
      value: _id(auto),
      onChanged: (id) => onChanged(id == _off ? null : double.parse(id)),
      options: [
        for (final step in steps)
          BeuiSelectOption(
            value: _id(step),
            label: step == null ? text('autoOff') : beuiCasinoFormatShort(step),
          ),
      ],
    );
  }

  static const String _off = 'off';

  static String _id(double? step) => step == null ? _off : '$step';
}

/// A tick step of 1, 2 or 5 times a power of ten, at least [min]. Float noise
/// is dropped, so steps add up cleanly.
double beuiCrashNiceAtLeast(double min) {
  // A double base: with int arguments, pow overflows past 10^18 and the step
  // comes out as zero, which never ends a loop over the ticks.
  final power = math.pow(10.0, (math.log(min) / math.ln10).floor()).toDouble();
  for (final unit in const [1, 2, 5, 10]) {
    if (unit * power >= min) {
      return double.parse((unit * power).toStringAsPrecision(12));
    }
  }
  return double.parse((10 * power).toStringAsPrecision(12));
}

/// The veil behind the ticket: one big button that puts the flight back.
class _HideResult extends StatefulWidget {
  const _HideResult({
    required this.label,
    required this.color,
    required this.onHide,
  });

  final String label;
  final Color color;
  final VoidCallback onHide;

  @override
  State<_HideResult> createState() => _HideResultState();
}

class _HideResultState extends State<_HideResult> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) => BeuiFocusableDetector(
    onShowFocusHighlight: (value) => setState(() => _focused = value),
    shortcuts: const {
      SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
      SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
    },
    actions: {
      ActivateIntent: CallbackAction<ActivateIntent>(
        onInvoke: (_) {
          widget.onHide();
          return null;
        },
      ),
    },
    child: Semantics(
      button: true,
      label: widget.label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onHide,
        child: BeuiFocusRing(
          focused: _focused,
          child: BackdropFilter(
            filter: ImageFilter.blur(
              sigmaX: beuiBlurSigma(2),
              sigmaY: beuiBlurSigma(2),
            ),
            child: ColoredBox(
              color: widget.color,
              child: const SizedBox.expand(),
            ),
          ),
        ),
      ),
    ),
  );
}

/// A spring's position [since] seconds in, on its way [from] to [to]: at [to]
/// when there is no clock yet. Painters use it for the source's SWAP and PULSE.
double beuiCrashSpringAt(
  SpringDescription spring,
  double from,
  double to,
  double? since,
) {
  if (since == null) return to;
  return SpringSimulation(spring, from, to, 0).x(math.max(0, since));
}

/// Keyframes spread evenly over [0, 1], each segment on the ease-in-out.
double beuiCrashKeyframes(List<double> values, double p) {
  final segments = values.length - 1;
  final scaled = p.clamp(0.0, 1.0) * segments;
  final index = math.min(scaled.floor(), segments - 1);
  final local = beuiEaseInOut.transform((scaled - index).clamp(0.0, 1.0));
  return values[index] + (values[index + 1] - values[index]) * local;
}

/// The chute's opacity: 0, 1, 1, 0 at 0%, 8%, 70% and 100%.
double beuiCrashChuteOpacity(double p) {
  if (p < 0.08) return p / 0.08;
  if (p < 0.7) return 1;
  return math.max(0, (1 - p) / 0.3);
}

/// The parachute that opens at a cash out: a scalloped canopy, three lines and
/// the player.
void beuiCrashParachute(Canvas canvas, Color color) {
  canvas
    ..drawPath(
      beuiSvgPath(
        'M-9,0Q-9,-11 0,-11Q9,-11 9,0Q6,-3 3,0Q0,-3 -3,0Q-6,-3 -9,0Z',
      ),
      Paint()..color = color,
    )
    ..drawPath(
      beuiSvgPath('M-9,0L0,10M0,0L0,10M9,0L0,10'),
      Paint()
        ..color = color.withValues(alpha: color.a * 0.6)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.75,
    )
    ..drawCircle(const Offset(0, 11.5), 2, Paint()..color = color);
}
