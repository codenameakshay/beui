// The crash round engine: the clock, the crash point, cashing out, skipping,
// auto cash out, live reveals and milestones. Pure Dart with no widget
// dependency, so every round rule is testable without a UI. Ported from
// components/motion/crash/use-crash-game.ts.
//
// A widget owns one [BeuiCrashController], drives [tick] once per frame from a
// Ticker, and paints the state it exposes. Consumer callbacks are wrapped: one
// that throws is reported through [onError] and the round carries on.

import 'dart:async';
import 'dart:math' as math;
import '../_random.dart';
import 'package:clock/clock.dart';

/// Where a round is in its life.
enum BeuiCrashPhase {
  /// No round is in progress; Start is available.
  idle,

  /// A round has begun and its crash point is still on its way (a server or a
  /// provably fair hash). Start shows Starting….
  starting,

  /// The plane is flying.
  running,

  /// The round has crashed.
  crashed,
}

/// The multiplier grows exponentially: 2× after 5.8s, 10× after 19s.
const double crashGrowth = 0.12;

/// Multiplier after [seconds] of flight.
double beuiCrashGrowthAt(double seconds) => math.exp(crashGrowth * seconds);

/// Seconds of flight to reach [multiplier].
double beuiCrashTimeAt(double multiplier) => math.log(multiplier) / crashGrowth;

const double _maxCrash = 1000000;

/// The highest multiplier a round can show: a passed crash point settles no
/// higher, and an open live round stops climbing here (about 32 minutes in)
/// rather than overflowing to infinity.
const double crashCeiling = 1e100;

/// Skipping after a cash out runs the rest of the flight in at most this long.
const double _skipTime = 0.8;

/// Presses this soon after a round starts or ends are the same press repeated.
const Duration _pressGuard = Duration(milliseconds: 400);

const int _historyLength = 12;

/// Round numbers, unique across the process, so a live reveal kept by the
/// caller across a rebuild can't match a fresh round.
int _roundCounter = 0;

/// Floors to two decimals, the precision every game settles at. The 1e-9
/// keeps 2.3 from flooring to 2.29.
double beuiCrashFloor2(double value) =>
    (value * 100 + 1e-9).floorToDouble() / 100;

/// A crash point from one uniform draw in [0, 1): the round reaches `m` with
/// probability `(1 − houseEdge) / m`, floored to two decimals and capped at
/// 1,000,000×. The default edge of 0 is a fair game.
///
/// Pass [random] for a seeded or provably fair round.
double beuiCrashPoint({math.Random? random, double houseEdge = 0}) {
  final rng = random ?? beuiRandom();
  return beuiCrashPointFromDraw(rng.nextDouble(), houseEdge: houseEdge);
}

/// [crashPoint] from a draw the caller already has, for a provably fair round
/// that derives its draw from a hash.
double beuiCrashPointFromDraw(double draw, {double houseEdge = 0}) {
  final edge = math.min(math.max(houseEdge, 0), 1).toDouble();
  final raw = (100 * (1 - edge) / (1 - draw)).floorToDouble() / 100;
  return math.min(_maxCrash, math.max(1, raw));
}

/// A passed crash point as the game plays it: at least 1 and floored to two
/// decimals. The round ends on exactly the caller's value up to the 1e100
/// ceiling. Anything not finite plays as 1.
double beuiCrashSettle(double point) {
  if (!point.isFinite) return 1;
  return math.max(1, beuiCrashFloor2(math.min(point, crashCeiling)));
}

/// Multipliers announced (and chimed) while the player is in: 2× to 5×, then
/// 10×, 20×, 50×, 100× and on. [index] counts from 0.
double beuiCrashMilestone(int index) {
  if (index < 4) return (index + 2).toDouble();
  const steps = <double>[10, 20, 50];
  final cycle = (index - 4) % 3;
  final decades = (index - 4) ~/ 3;
  // A double base: with int arguments, pow overflows 64-bit ints past 10^18,
  // and the milestone table would turn negative and never end the flight loop.
  return steps[cycle] * math.pow(10.0, decades).toDouble();
}

/// A live round's crash point, tagged with the round it belongs to.
class BeuiCrashReveal {
  /// Creates a reveal for round [round] that crashes at [value].
  const BeuiCrashReveal({required this.round, required this.value});

  /// The round number the controller gave to `onStart`.
  final int round;

  /// The multiplier the round crashes at.
  final double value;
}

/// Something a round says that a widget should announce to assistive tech.
/// Values are multipliers; the widget formats and localises them.
enum BeuiCrashAnnouncementKind {
  /// A round began with no auto target.
  started,

  /// A round began with an auto target; [BeuiCrashAnnouncement.value] is it.
  startedAuto,

  /// The crash point is being fetched.
  starting,

  /// The crash point could not be fetched; the round did not begin.
  startFailed,

  /// The player cashed out at [BeuiCrashAnnouncement.value].
  cashedOut,

  /// A milestone was passed at [BeuiCrashAnnouncement.value].
  milestone,

  /// The round crashed at [BeuiCrashAnnouncement.value] after the player had
  /// cashed out; the value is the crash point.
  crashed,

  /// The round crashed at [BeuiCrashAnnouncement.value] with the player still
  /// in, so the cash out never happened.
  lost,
}

/// One announcement a round produced.
class BeuiCrashAnnouncement {
  /// Creates an announcement.
  const BeuiCrashAnnouncement(this.kind, [this.value]);

  /// What happened.
  final BeuiCrashAnnouncementKind kind;

  /// The multiplier it concerns, where there is one.
  final double? value;

  @override
  String toString() => value == null ? kind.name : '${kind.name} ${value!}';

  @override
  bool operator ==(Object other) =>
      other is BeuiCrashAnnouncement &&
      other.kind == kind &&
      other.value == value;

  @override
  int get hashCode => Object.hash(kind, value);
}

class _Flight {
  int round = 0;
  bool live = false;
  double t = 0;
  double rate = 1;
  double crash = 1;
  double? auto;
  int milestone = 0;
  double pressTime = double.negativeInfinity;
  bool held = false;
}

/// One crash game's state and rules.
///
/// Drive it: call [start] or [act] from input, and call [tick] with the elapsed
/// seconds from a Ticker while [isFlying] is true. [tick] returns false once the
/// round is over, which is the signal to stop the Ticker.
class BeuiCrashController {
  /// Creates a controller.
  ///
  /// [autoCashOut] is the initial auto target (null for manual play). [live]
  /// makes rounds server-decided: their crash point arrives through [reveal].
  /// [getCrashPoint] decides each round's crash point; it may return a number
  /// or a future for one. Defaults to a fair [crashPoint] drawn from [random].
  /// [clock] returns milliseconds and exists for tests.
  BeuiCrashController({
    double? autoCashOut,
    this.live = false,
    this.reduce = false,
    this.getCrashPoint,
    this.onStart,
    this.onCashOut,
    this.onCrash,
    this.onMilestone,
    this.onAutoCashOutChange,
    this.onError,
    math.Random? random,
    this.houseEdge = 0,
    double Function()? clock,
  }) : _random = random ?? beuiRandom(),
       _clock = clock ?? _stopwatchClock(),
       _auto = _normaliseAuto(autoCashOut);

  /// Live rounds: the crash point is revealed through [reveal] while flying.
  /// Fixed for a round when it starts; clearing it mid-round ends that round.
  bool live;

  /// Reduced motion: the flight jumps to its end when skipped. A widget sets
  /// it from the platform's setting, which can change while a game is open.
  bool reduce;

  /// Decides each round's crash point, once per round. Null uses [crashPoint].
  FutureOr<double> Function()? getCrashPoint;

  /// Called when the player starts a round, with the round's number. If it
  /// throws, the round never begins and the error propagates to the caller.
  final void Function(int round)? onStart;

  /// Called when a cash out stands. In a live round, it waits for the reveal.
  final void Function(double multiplier)? onCashOut;

  /// Called when the round crashes, with the crash point and the cash-out
  /// multiplier or null if the player was still in.
  final void Function(double crashPoint, double? cashedOut)? onCrash;

  /// Called at each milestone with the count of milestones passed so far this
  /// round, counted from 1. Drives the gem chime's streak.
  final void Function(int milestones)? onMilestone;

  /// Called when the auto target changes through [setAutoCashOut].
  final void Function(double? autoCashOut)? onAutoCashOutChange;

  /// Receives an error a consumer callback threw. The round carries on.
  final void Function(Object error, StackTrace stack)? onError;

  /// House edge for the built-in fair crash point, 0 to 1.
  double houseEdge;

  final math.Random _random;
  final double Function() _clock;

  BeuiCrashPhase _phase = BeuiCrashPhase.idle;
  int _round = 0;
  double _elapsed = 0;
  double? _cashed;
  double? _cashedT;
  double? _crashedAt;
  final List<({int id, double value})> _history = [];
  final List<BeuiCrashAnnouncement> _announcements = [];
  int _announced = 0;
  int _pulse = 0;
  double? _roundAuto;
  double? _auto;
  final _Flight _flight = _Flight();
  BeuiCrashReveal? _reveal;
  double? _cashedRef;
  bool _busy = false;
  bool _alive = true;
  final List<void Function()> _listeners = [];

  /// The auto cash-out target for the next round, or null for manual play.
  double? get autoCashOut => _auto;

  /// Where the round is.
  BeuiCrashPhase get phase => _phase;

  /// True while a round is starting, before its crash point is known.
  bool get isStarting => _phase == BeuiCrashPhase.starting;

  /// True while the plane is flying.
  bool get isFlying => _phase == BeuiCrashPhase.running;

  /// True once the round has crashed.
  bool get isCrashed => _phase == BeuiCrashPhase.crashed;

  /// The number of the current or last round; 0 before the first.
  int get round => _round;

  /// Seconds into the flight, frozen at the crash.
  double get t =>
      isCrashed && _crashedAt != null ? beuiCrashTimeAt(_crashedAt!) : _elapsed;

  /// The current multiplier, or the crash point once the round has ended.
  double get multiplier {
    if (isCrashed && _crashedAt != null) return _crashedAt!;
    return beuiCrashFloor2(beuiCrashGrowthAt(t));
  }

  /// The multiplier the player cashed out at, or null.
  double? get cashed => _cashed;

  /// Seconds into the flight at the cash out, or null.
  double? get cashedT => _cashedT;

  /// Milestones passed this round, to pulse the readout on each one.
  int get pulse => _pulse;

  /// The round's crash point, or null while it is unknown.
  double? get crashPointKnown =>
      _flight.live && !_flight.crash.isFinite ? null : _flight.crash;

  /// Recent rounds, newest first, up to 12.
  List<({int id, double value})> get history => List.unmodifiable(_history);

  /// The auto target on the stage: the locked one in flight, the menu's while
  /// idle, and none once cashed out or crashed.
  double? get target => _cashed != null || isCrashed
      ? null
      : isFlying
      ? _roundAuto
      : _auto;

  /// Last round's crash point, a quiet trace to climb past, or null. The
  /// current round's while it is over.
  double? get ghost {
    if (_history.isEmpty) return null;
    if (isCrashed) return _history.length > 1 ? _history[1].value : null;
    return _history.first.value;
  }

  /// The auto target the current or last round played with.
  double? get roundAuto => _roundAuto;

  /// Whether the built-in fair crash point decided the round, so "1 in m"
  /// odds hold.
  bool get fair => !live && getCrashPoint == null;

  /// A skip is running the rest of the flight out.
  bool get skipping => isFlying && _flight.rate > 1;

  /// Whether the round is a live one the server ends.
  bool get roundLive => _flight.live;

  /// Whether the crash point of the current round is known: always, except
  /// in a live round the server has not ended yet.
  bool get crashKnown => !roundLive || _reveal?.round == _round;

  /// A live round the server has ended while the display catches up.
  bool get overtaken => isFlying && roundLive && crashKnown;

  /// Whether the main action can't act right now: a crash point is still
  /// coming, or a live round is already over.
  bool get actionBusy =>
      isStarting ||
      (isFlying && _cashed != null && !crashKnown) ||
      (overtaken && _cashed == null);

  /// The announcements of the current stretch of the round, in order. A widget
  /// speaks the last few, as many as [announced] grew by since it last looked.
  List<BeuiCrashAnnouncement> get announcements =>
      List.unmodifiable(_announcements);

  /// How many announcements have ever been made. The list alone can't tell a
  /// new event from an old one: a start and a loss both leave it one long.
  int get announced => _announced;

  void _announce(BeuiCrashAnnouncement announcement) {
    _announcements.add(announcement);
    _announced++;
  }

  /// Subscribes to state changes. Returns a function that unsubscribes.
  void Function() addListener(void Function() listener) {
    _listeners.add(listener);
    return () => _listeners.remove(listener);
  }

  void _notify() {
    for (final listener in List.of(_listeners)) {
      listener();
    }
  }

  /// Sets the auto cash-out target for the next round. Null is off. Values
  /// below 1.01 become 1.01 and are floored to two decimals.
  void setAutoCashOut(double? value) {
    _auto = _normaliseAuto(value);
    onAutoCashOutChange?.call(_auto);
    _notify();
  }

  /// Sets the target for the next round without calling back or notifying.
  /// For a parent that has just rebuilt with a new controlled value: the
  /// parent already knows, and notifying during its build would be an error.
  void syncAutoCashOut(double? value) {
    _auto = _normaliseAuto(value);
  }

  /// Delivers a live round's crash point. A value for any other round is
  /// ignored. Pass null to withdraw the reveal.
  set reveal(BeuiCrashReveal? value) {
    _reveal = value;
    _notify();
  }

  /// Starts a round: asks for its crash point, then takes off.
  ///
  /// Does nothing while a round is in progress. [act] adds the press guard.
  void start() {
    if (_busy) return;
    _busy = true;
    _roundCounter += 1;
    final id = _roundCounter;
    try {
      onStart?.call(id);
    } catch (_) {
      // Before any state changes: the round never began, and the last one's
      // result stays as it was.
      _busy = false;
      rethrow;
    }
    _flight.pressTime = _clock();
    _cashedRef = null;
    _cashed = null;
    _cashedT = null;
    _crashedAt = null;
    _elapsed = 0;
    _pulse = 0;
    _roundAuto = _auto;
    _round = id;
    _announcements.clear();
    if (live) {
      _fly(id, double.infinity);
      return;
    }
    FutureOr<double> point;
    try {
      point = getCrashPoint != null
          ? getCrashPoint!()
          : beuiCrashPoint(random: _random, houseEdge: houseEdge);
    } catch (error, stack) {
      _reportError(error, stack);
      _failStart();
      return;
    }
    if (point is Future<double>) {
      _phase = BeuiCrashPhase.starting;
      _announcements.clear();
      _announce(
        const BeuiCrashAnnouncement(BeuiCrashAnnouncementKind.starting),
      );
      _notify();
      point.then(
        (value) {
          if (_alive) _fly(id, beuiCrashSettle(value));
        },
        onError: (Object error, StackTrace stack) {
          _reportError(error, stack);
          if (_alive) _failStart();
        },
      );
      return;
    }
    _fly(id, beuiCrashSettle(point));
  }

  void _failStart() {
    _busy = false;
    _phase = BeuiCrashPhase.idle;
    _announcements.clear();
    _announce(
      const BeuiCrashAnnouncement(BeuiCrashAnnouncementKind.startFailed),
    );
    _notify();
  }

  void _fly(int id, double crash) {
    _flight
      ..round = id
      ..live = live
      ..t = 0
      ..rate = 1
      ..crash = crash
      ..auto = _roundAuto
      ..milestone = 0
      ..held = false;
    // The guard's clock is kept from start(): an async crash point can take a
    // while, and the first tap after it lands is a real cash out.
    _phase = BeuiCrashPhase.running;
    _announcements.clear();
    _announce(
      _roundAuto == null
          ? const BeuiCrashAnnouncement(BeuiCrashAnnouncementKind.started)
          : BeuiCrashAnnouncement(
              BeuiCrashAnnouncementKind.startedAuto,
              _roundAuto,
            ),
    );
    _notify();
  }

  /// The main action: start, cash out, or skip, whichever the round is ready
  /// for. Repeated presses inside the guard are ignored.
  void act() {
    final now = _clock();
    if (isStarting || now - _flight.pressTime < _pressGuard.inMilliseconds) {
      return;
    }
    if (!isFlying) {
      start();
    } else if (_cashedRef == null) {
      // The server already ended this live round; the display is catching up.
      if (overtaken || (_flight.live && _flight.crash.isFinite)) return;
      _flight.pressTime = now;
      _cashOut(beuiCrashFloor2(beuiCrashGrowthAt(_flight.t)), _flight.t);
    } else {
      skip();
    }
  }

  void _cashOut(double value, double time) {
    if (!_busy || _cashedRef != null) return;
    _cashedRef = value;
    _cashed = value;
    _cashedT = time;
    _announce(
      BeuiCrashAnnouncement(BeuiCrashAnnouncementKind.cashedOut, value),
    );
    _notify();
    // A live cash out stands only if the crash point turns out above it.
    if (_flight.crash.isFinite) {
      _call(() => onCashOut?.call(value));
    } else {
      _flight.held = true;
    }
  }

  /// Runs the rest of the flight out quickly. Reduced motion jumps to the
  /// crash. A live round still waiting on its crash point can't be run out.
  void skip() {
    final f = _flight;
    if (!f.crash.isFinite) return;
    f.rate = reduce
        ? 1e9
        : math.max(1, (beuiCrashTimeAt(f.crash) - f.t) / _skipTime);
    _notify();
  }

  /// Advances the round by [dt] seconds. Returns true while the plane still
  /// flies, false once the round is over, which is the signal to stop the
  /// Ticker.
  bool tick(double dt) {
    // The round already ended, or the next is still waiting on its crash point:
    // a frame arriving after the crash.
    if (!_busy || !isFlying) return false;
    final f = _flight;
    final wasIn = _cashedRef == null;
    // A live round's crash point lands whenever the server reveals it; one
    // already behind the plane crashes at once, at that value. One ahead is a
    // display running late, so the flight runs out to it like a skip.
    if (f.live && !f.crash.isFinite && _reveal?.round == f.round) {
      f.crash = beuiCrashSettle(_reveal!.value);
      f.rate = reduce
          ? 1e9
          : math.max(1, (beuiCrashTimeAt(f.crash) - f.t) / _skipTime);
      // The server's crash came before the player's cash out: it never
      // happened, so the round is lost after all.
      if (_cashedRef != null && _cashedRef! > f.crash) {
        _cashedRef = null;
        _cashed = null;
        _cashedT = null;
        f.held = false;
      }
    }
    // The live round lost its crash point source mid-flight: nothing can end
    // it any more, so it ends here. A held cash out was never confirmed by the
    // server, so it doesn't stand.
    if (f.live && !live && !f.crash.isFinite) {
      f.crash = beuiCrashSettle(beuiCrashGrowthAt(f.t));
      if (f.held) {
        f.held = false;
        _cashedRef = null;
        _cashed = null;
        _cashedT = null;
      }
    }
    // A held live cash out stands now the crash point is known.
    if (f.held && f.crash.isFinite && _cashedRef != null) {
      f.held = false;
      final value = _cashedRef!;
      _call(() => onCashOut?.call(value));
    }
    final end = beuiCrashTimeAt(f.crash);
    f.t = math.min(
      math.min(end, f.t + dt * f.rate),
      beuiCrashTimeAt(crashCeiling),
    );
    final value = beuiCrashGrowthAt(f.t);
    if (_cashedRef == null) {
      // A target at or below the crash point always pays, at the target. The
      // crash check covers a target equal to the crash point.
      final auto = f.auto;
      if (auto != null && auto <= f.crash && (value >= auto || f.t >= end)) {
        _cashOut(auto, beuiCrashTimeAt(auto));
      } else if (f.rate == 1 &&
          f.t < end &&
          value.isFinite &&
          value >= beuiCrashMilestone(f.milestone)) {
        // A long frame can cross several; only the last is told.
        while (value >= beuiCrashMilestone(f.milestone + 1)) {
          f.milestone++;
        }
        f.milestone++;
        _pulse++;
        _announce(
          BeuiCrashAnnouncement(
            BeuiCrashAnnouncementKind.milestone,
            beuiCrashMilestone(f.milestone - 1),
          ),
        );
        _notify();
        final count = f.milestone;
        _call(() => onMilestone?.call(count));
      }
    }
    // Per-frame progress is read by the painter through the widget's repaint
    // notifier, so it does not notify state listeners.
    if (f.t < end) {
      _elapsed = f.t;
      return true;
    }
    _crash(wasIn);
    return false;
  }

  void _crash(bool wasIn) {
    final f = _flight;
    _busy = false;
    // A press aimed at the cash out that lands just after the crash must not
    // start the next round.
    f.pressTime = _clock();
    _crashedAt = f.crash;
    _phase = BeuiCrashPhase.crashed;
    _history.insert(0, (id: f.round, value: f.crash));
    if (_history.length > _historyLength) {
      _history.removeRange(_historyLength, _history.length);
    }
    final cashedNow = _cashedRef;
    _announcements.clear();
    if (cashedNow == null) {
      _announce(BeuiCrashAnnouncement(BeuiCrashAnnouncementKind.lost, f.crash));
    } else {
      // A cash out on this same frame (a target at the crash point, a long
      // frame) would otherwise never be heard.
      if (wasIn) {
        _announce(
          BeuiCrashAnnouncement(BeuiCrashAnnouncementKind.cashedOut, cashedNow),
        );
      }
      _announce(
        BeuiCrashAnnouncement(BeuiCrashAnnouncementKind.crashed, f.crash),
      );
    }
    _notify();
    final crash = f.crash;
    _call(() => onCrash?.call(crash, cashedNow));
  }

  /// Stops the round from reporting anything after the widget is gone. A
  /// crash point that settles later is dropped.
  void dispose() {
    _alive = false;
    _busy = false;
    _listeners.clear();
  }

  void _call(void Function() callback) {
    try {
      callback();
    } catch (error, stack) {
      _reportError(error, stack);
    }
  }

  void _reportError(Object error, StackTrace stack) {
    final handler = onError;
    if (handler != null) {
      handler(error, stack);
    }
  }

  static double? _normaliseAuto(double? value) {
    if (value == null || !value.isFinite) return null;
    return math.max(1.01, beuiCrashFloor2(value));
  }

  static double Function() _stopwatchClock() {
    final watch = clock.stopwatch()..start();
    return () => watch.elapsedMicroseconds / 1000;
  }
}
