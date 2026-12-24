// The Slide round with no widget dependency: the result, the reel's strip and
// its timeline, the history and the press guard. The game feeds it time with
// advance(), paints the reel it describes, and turns its events into sounds,
// announcements and callbacks. Ported from components/motion/slide-game.tsx.

import 'dart:async';
import 'dart:math' as math;

import 'package:clock/clock.dart';
import 'package:flutter/animation.dart' show Cubic;
import 'package:flutter/foundation.dart' show ChangeNotifier;
import 'package:flutter/physics.dart';

import '_game_parts.dart';

/// Card width in logical pixels (w-20).
const double beuiSlideCardWidth = 80;

/// Card height in logical pixels.
const double beuiSlideCardHeight = 108;

/// Gap between cards.
const double beuiSlideGap = 10;

/// Distance from one card's center to the next.
const double beuiSlideCardPitch = beuiSlideCardWidth + beuiSlideGap;

/// The lowest target offered. Results never land below 1×, so a lower target
/// would always win.
const double beuiSlideMinTarget = 1.01;

/// The bet ceiling the ½ and 2× buttons stop at.
const double beuiSlideMaxBet = 1000000000;

/// The largest result a round can settle at.
const double beuiSlideMaxResult = 1000000;

/// How many rounds the history keeps.
const int beuiSlideHistoryLength = 12;

/// Cards kept on each side of the center when a round starts.
const int beuiSlideContext = 6;

/// Filler cards that race past before the result.
const int beuiSlideSpinTiles = 48;

/// Filler cards after the result.
const int beuiSlideTail = 6;

/// The slide runs out anywhere inside the result card, so the stop reads as a
/// physical creep rather than a dead-centre snap.
const double beuiSlideLandingSpread = 0.7;

/// Seconds the reel takes to slide to its stop point by default.
const double beuiSlideDefaultDuration = 4;

/// The slide's easing: a reveal, not chrome. It starts at full speed and spends
/// most of its time creeping through the last few cards.
const Cubic beuiSlideEase = Cubic(0.12, 0.7, 0.16, 1);

/// The detent the landed card clicks into: a 0.35s spring at bounce 0.2.
final SpringDescription beuiSlideDetentSpring = beuiCasinoSpringFor(0.35, 0.2);

/// Seconds the landed card's swell takes, and the losing cards' dim.
const double beuiSlideLockSeconds = 0.4;
const double beuiSlideDimSeconds = 0.2;

/// Seconds a colour change on the edge tabs takes to fade.
const double beuiSlideToneSeconds = 0.15;

/// Clicks are throttled to one per this many seconds.
const double beuiSlideTickSeconds = 0.04;

/// A target as the reel uses it: at least 1.01×, and 1.01× for anything that
/// is not a finite number.
double beuiSlideTarget(double raw) =>
    raw.isFinite ? math.max(beuiSlideMinTarget, raw) : beuiSlideMinTarget;

/// A round's result settled to two decimals, at least 1×, and 1× for anything
/// that is not a finite number.
double beuiSlideSettle(double value) =>
    value.isFinite ? math.max(1, beuiCasinoFloor2(value)) : 1;

/// The result for one uniform draw [u] in [0, 1): the reel reaches `m` or more
/// with probability (1 − houseEdge) / m, floored to two decimals (never
/// rounded up) and capped at 1,000,000×. Mirrors slideResult in the source.
double beuiSlideMultiplierFor(double u, {double houseEdge = 0.01}) {
  final edge = math.min(math.max(houseEdge, 0), 1);
  final raw = (100 * (1 - edge)) / (1 - u);
  return math.min(beuiSlideMaxResult, math.max(1, raw.floorToDouble() / 100));
}

/// A fair result drawn from [random]. Pass a seeded [math.Random] in tests.
double beuiSlideResult(math.Random random, {double houseEdge = 0.01}) =>
    beuiSlideMultiplierFor(random.nextDouble(), houseEdge: houseEdge);

/// The bet a text field holds, read the way parseFloat reads it: the leading
/// number, ignoring trailing text. Zero when there is no positive number.
double beuiSlideParseBet(String text) {
  final match = RegExp(
    r'^\s*[+-]?(\d+\.?\d*|\.\d+)([eE][+-]?\d+)?',
  ).firstMatch(text);
  if (match == null) return 0;
  // A bare point ("1." or "1.e3") is fine there, not in Dart.
  final digits = match
      .group(0)!
      .trim()
      .replaceFirst(RegExp(r'\.(?=[eE]|$)'), '');
  final value = double.tryParse(digits) ?? 0;
  return value.isFinite && value > 0 ? value : 0;
}

/// JavaScript's Math.round: halves go up, so −2.5 rounds to −2.
int beuiSlideJsRound(double value) => (value + 0.5).floorToDouble().toInt();

/// A number as JavaScript prints it, so seeds match the source: 2, not 2.0.
String _jsNumber(double value) {
  if (value == value.truncateToDouble() && value.abs() < 1e21) {
    return value.toInt().toString();
  }
  return value.toString();
}

/// 32-bit multiply, as Math.imul.
int _imul(int a, int b) {
  final x = a & 0xFFFFFFFF;
  final y = b & 0xFFFFFFFF;
  final xh = (x >> 16) & 0xFFFF;
  final xl = x & 0xFFFF;
  final yh = (y >> 16) & 0xFFFF;
  final yl = y & 0xFFFF;
  return (xl * yl + (((xh * yl + xl * yh) << 16) & 0xFFFFFFFF)) & 0xFFFFFFFF;
}

/// The seeded generator the strip's filler cards come from, so a round always
/// lays out the same cards. Mirrors `seeded` in the source (FNV-1a and mulberry32).
class BeuiSlideSeed {
  /// Seeds the generator from [seed].
  BeuiSlideSeed(String seed) {
    var hash = 2166136261;
    for (final unit in seed.codeUnits) {
      hash = _imul(hash ^ unit, 16777619) & 0xFFFFFFFF;
    }
    _state = hash;
  }

  int _state = 0;

  /// The next value in [0, 1).
  double next() {
    _state = (_state + 0x6d2b79f5) & 0xFFFFFFFF;
    var t = _imul(_state ^ (_state >> 15), 1 | _state) & 0xFFFFFFFF;
    t = (((t + _imul(t ^ (t >> 7), 61 | t)) & 0xFFFFFFFF) ^ t) & 0xFFFFFFFF;
    return ((t ^ (t >> 14)) & 0xFFFFFFFF) / 4294967296;
  }
}

/// One card on the strip.
class BeuiSlideTile {
  /// Creates a card.
  const BeuiSlideTile(this.id, this.multiplier);

  /// Unique on the strip.
  final String id;

  /// The card's multiplier.
  final double multiplier;
}

/// The strip and the card it stops on. Each round replaces it.
class BeuiSlideReelState {
  /// Creates a strip.
  const BeuiSlideReelState({
    required this.tiles,
    required this.landed,
    required this.rest,
  });

  /// The cards, left to right.
  final List<BeuiSlideTile> tiles;

  /// The index of the result card.
  final int landed;

  /// The offset that centers the result card.
  final double rest;
}

/// One round, once its result is known.
class BeuiSlideRound {
  /// Creates a round.
  const BeuiSlideRound({
    required this.id,
    required this.result,
    required this.target,
    required this.bet,
  });

  /// The round's number.
  final int id;

  /// The settled result.
  final double result;

  /// The target the round was played at.
  final double target;

  /// The bet the round was played with.
  final double bet;

  /// Whether the result reached the target.
  bool get won => result >= target;
}

/// The phase of the round.
enum BeuiSlidePhase {
  /// Nothing has been played yet.
  idle,

  /// The result is being drawn.
  starting,

  /// The reel is moving.
  sliding,

  /// The reel stopped on the result.
  settled,
}

/// What the reel is doing.
enum BeuiSlideReelPhase {
  /// At rest.
  still,

  /// Sliding to the stop point.
  sliding,

  /// Clicking into the result card on a spring.
  detent,
}

/// Something that happened in a round.
sealed class BeuiSlideEvent {
  const BeuiSlideEvent();
}

/// A result is known and the reel starts to slide.
final class BeuiSlideSliding extends BeuiSlideEvent {
  /// Creates the event.
  const BeuiSlideSliding(this.round);

  /// The round.
  final BeuiSlideRound round;
}

/// A card reached the center (throttled). The game plays a click.
final class BeuiSlideCross extends BeuiSlideEvent {
  /// Creates the event.
  const BeuiSlideCross();
}

/// The reel stopped on the result. Reported once per round.
final class BeuiSlideSettled extends BeuiSlideEvent {
  /// Creates the event.
  const BeuiSlideSettled(this.round);

  /// The round.
  final BeuiSlideRound round;
}

/// The result could not be drawn and the round was cancelled.
final class BeuiSlideFailed extends BeuiSlideEvent {
  /// Creates the event.
  const BeuiSlideFailed(this.error, this.stack);

  /// What the result source threw.
  final Object error;

  /// Where it threw.
  final StackTrace stack;
}

/// The round's state machine and reel timeline. Plain Dart: no widget types.
///
/// Drive it with [play] and feed it time with [advance]. Structural changes
/// notify its listeners; each frame of motion notifies [frames] only, so the
/// widget tree is not rebuilt per frame.
class BeuiSlideController extends ChangeNotifier {
  /// Creates a controller. [getResult] decides each round and may be async.
  /// [clock] reads seconds for the press guard; tests pass a fake one.
  BeuiSlideController({
    required this.getResult,
    double Function()? clock,
    this.onEvent,
    this.pressGuard = 0.4,
  }) : _clock = clock ?? _wallClock() {
    _reel = _initialReel();
    _x = _reel.rest;
    _from = _reel.rest;
    _to = _reel.rest;
    _under = _reel.landed;
  }

  static double Function() _wallClock() {
    final watch = clock.stopwatch()..start();
    return () => watch.elapsedMicroseconds / 1e6;
  }

  final FutureOr<double> Function() getResult;
  final double Function() _clock;

  /// Receives every event. The game sets this once.
  void Function(BeuiSlideEvent event)? onEvent;

  /// Seconds after a round ends before the next one may start: the shared
  /// casino press guard, 400ms.
  final double pressGuard;

  /// Seconds the reel takes to slide to its stop point.
  double duration = beuiSlideDefaultDuration;

  /// Whether motion is reduced: the reel lands at once.
  bool reduceMotion = false;

  /// Notified each frame of motion. The stage painter listens here.
  final BeuiSlideFrames frames = BeuiSlideFrames();

  BeuiSlidePhase _phase = BeuiSlidePhase.idle;
  BeuiSlideRound? _round;
  final List<({int id, double value})> _history = [];
  int _rounds = 0;
  int _pending = 0;
  double _endedAt = double.negativeInfinity;

  late BeuiSlideReelState _reel;
  BeuiSlideReelPhase _reelPhase = BeuiSlideReelPhase.still;
  double _x = 0;
  double _from = 0;
  double _to = 0;
  double _elapsed = 0;
  SpringSimulation? _spring;
  int _under = 0;
  double _lastTick = double.negativeInfinity;

  double _frameTime = 0;
  double _pulseStart = double.negativeInfinity;
  double _dimMix = 0;
  double _dimTarget = 0;

  /// The phase of the round.
  BeuiSlidePhase get phase => _phase;

  /// The round in progress, or the last one played. Null before the first.
  BeuiSlideRound? get round => _round;

  /// Recent results, newest first.
  List<({int id, double value})> get history => List.unmodifiable(_history);

  /// The strip and the card it stops on.
  BeuiSlideReelState get reel => _reel;

  /// The reel's offset in pixels. The card at the center is the one where this
  /// brings the strip's center to zero.
  double get x => _x;

  /// What the reel is doing right now.
  BeuiSlideReelPhase get reelPhase => _reelPhase;

  /// Seconds of motion so far, advanced by [advance].
  double get frameTime => _frameTime;

  /// How far the losing cards have dimmed: 0 in play, 1 once settled.
  double get dimMix => _dimMix;

  /// Seconds since the landed card started its swell, or null.
  double? get pulseAge =>
      _pulseStart.isFinite ? _frameTime - _pulseStart : null;

  /// Whether a round is starting or sliding.
  bool get busy =>
      _phase == BeuiSlidePhase.starting || _phase == BeuiSlidePhase.sliding;

  /// Whether the round is over and its result is on the reel.
  bool get settled => _phase == BeuiSlidePhase.settled && _round != null;

  /// Whether a round would be accepted now: none is busy, the bet is positive
  /// and the press guard has passed.
  bool canPlay(double bet) {
    if (busy || !(bet > 0)) return false;
    return _clock() - _endedAt >= pressGuard;
  }

  /// Whether anything still moves, so the frame loop should keep running.
  bool get animating =>
      _reelPhase != BeuiSlideReelPhase.still ||
      _dimMix != _dimTarget ||
      (!reduceMotion && pulseAge != null && pulseAge! < beuiSlideLockSeconds);

  /// Starts a round at [bet] for [target]. Returns false when refused.
  bool play({required double bet, required double target}) {
    if (!canPlay(bet)) return false;
    final id = ++_rounds;
    final before = _phase;
    final roundTarget = beuiSlideTarget(target);
    _pending = id;
    _phase = BeuiSlidePhase.starting;
    notifyListeners();
    unawaited(
      Future<void>.value()
          .then<double>((_) => getResult())
          .then(
            (value) {
              if (_pending != id) return;
              _startSliding(
                BeuiSlideRound(
                  id: id,
                  result: beuiSlideSettle(value),
                  target: roundTarget,
                  bet: bet,
                ),
              );
            },
            onError: (Object error, StackTrace stack) {
              if (_pending != id) return;
              _phase = before;
              notifyListeners();
              _emit(BeuiSlideFailed(error, stack));
            },
          ),
    );
    return true;
  }

  /// Drops a round still drawing its result, so its late answer is ignored.
  void cancelPending() => _pending = 0;

  @override
  void dispose() {
    _pending = 0;
    frames.dispose();
    super.dispose();
  }

  void _startSliding(BeuiSlideRound round) {
    _round = round;
    _phase = BeuiSlidePhase.sliding;
    _dimTarget = 0;
    _rebuildStrip(round);
    _emit(BeuiSlideSliding(round));
    if (reduceMotion) {
      _x = _reel.rest;
      _finish(round);
    }
    notifyListeners();
  }

  void _rebuildStrip(BeuiSlideRound round) {
    final current = beuiSlideJsRound(
      (-_x - beuiSlideCardWidth / 2) / beuiSlideCardPitch,
    );
    final start = math.max(0, current - beuiSlideContext);
    final end = math.min(_reel.tiles.length, current + beuiSlideContext + 1);
    final kept = _reel.tiles.sublist(start, end);
    final rand = BeuiSlideSeed('${round.id}:${_jsNumber(round.result)}');
    final landed = kept.length + beuiSlideSpinTiles;
    final tiles = <BeuiSlideTile>[
      ...kept,
      ..._filler(rand, beuiSlideSpinTiles, '${round.id}-a'),
      BeuiSlideTile('${round.id}-result', round.result),
      ..._filler(rand, beuiSlideTail, '${round.id}-b'),
    ];
    _from = _x + start * beuiSlideCardPitch;
    _to = _positionOf(
      landed,
      (rand.next() - 0.5) * beuiSlideCardWidth * beuiSlideLandingSpread,
    );
    _reel = BeuiSlideReelState(
      tiles: tiles,
      landed: landed,
      rest: _positionOf(landed),
    );
    _x = _from;
    _elapsed = 0;
    _spring = null;
    _under = beuiSlideJsRound(
      (-_from - beuiSlideCardWidth / 2) / beuiSlideCardPitch,
    );
    _reelPhase = BeuiSlideReelPhase.sliding;
  }

  List<BeuiSlideTile> _filler(BeuiSlideSeed rand, int count, String prefix) {
    return [
      for (var i = 0; i < count; i++)
        BeuiSlideTile(
          '$prefix-$i',
          math.min(1000, beuiSlideMultiplierFor(rand.next())),
        ),
    ];
  }

  /// Advances the reel and the animations by [dt] seconds. Returns true while
  /// anything still moves.
  bool advance(double dt) {
    if (dt <= 0) return animating;
    _frameTime += dt;
    if (_reelPhase == BeuiSlideReelPhase.sliding) {
      _elapsed += dt;
      final p = math.min(1.0, _elapsed / duration);
      _x = _from + (_to - _from) * beuiSlideEase.transform(p);
      if (p >= 1) {
        _reelPhase = BeuiSlideReelPhase.detent;
        _elapsed = 0;
        _spring = SpringSimulation(beuiSlideDetentSpring, _to, _reel.rest, 0);
      }
    } else if (_reelPhase == BeuiSlideReelPhase.detent) {
      _elapsed += dt;
      final spring = _spring!;
      if (spring.isDone(_elapsed)) {
        _x = _reel.rest;
        _reelPhase = BeuiSlideReelPhase.still;
        _spring = null;
        final round = _round;
        if (round != null) _finish(round);
      } else {
        _x = spring.x(_elapsed);
      }
    }
    _checkCrossing();
    if (_dimMix != _dimTarget) {
      final step = dt / beuiSlideDimSeconds;
      _dimMix = _dimTarget > _dimMix
          ? math.min(_dimTarget, _dimMix + step)
          : math.max(_dimTarget, _dimMix - step);
    }
    frames.tick();
    return animating;
  }

  void _checkCrossing() {
    final count = _reel.tiles.length;
    final index = math.min(
      count - 1,
      math.max(
        0,
        beuiSlideJsRound((-_x - beuiSlideCardWidth / 2) / beuiSlideCardPitch),
      ),
    );
    if (index == _under) return;
    _under = index;
    if (_frameTime - _lastTick < beuiSlideTickSeconds) return;
    _lastTick = _frameTime;
    _emit(const BeuiSlideCross());
  }

  void _finish(BeuiSlideRound round) {
    _phase = BeuiSlidePhase.settled;
    _history.insert(0, (id: round.id, value: round.result));
    if (_history.length > beuiSlideHistoryLength) {
      _history.removeRange(beuiSlideHistoryLength, _history.length);
    }
    _endedAt = _clock();
    _pulseStart = _frameTime;
    _dimTarget = 1;
    _reelPhase = BeuiSlideReelPhase.still;
    notifyListeners();
    _emit(BeuiSlideSettled(round));
  }

  void _emit(BeuiSlideEvent event) => onEvent?.call(event);

  /// The reel offset that puts card [index] at the center, plus [offset].
  static double _positionOf(int index, [double offset = 0]) =>
      -(index * beuiSlideCardPitch + beuiSlideCardWidth / 2 + offset);

  static BeuiSlideReelState _initialReel() {
    final rand = BeuiSlideSeed('slide');
    final tiles = <BeuiSlideTile>[
      for (var i = 0; i < beuiSlideContext; i++)
        BeuiSlideTile(
          'a-$i',
          math.min(1000, beuiSlideMultiplierFor(rand.next())),
        ),
      // The center starts on 1.00×, so the stage reads as a fresh game.
      const BeuiSlideTile('start', 1),
      for (var i = 0; i < beuiSlideContext; i++)
        BeuiSlideTile(
          'b-$i',
          math.min(1000, beuiSlideMultiplierFor(rand.next())),
        ),
    ];
    return BeuiSlideReelState(
      tiles: tiles,
      landed: beuiSlideContext,
      rest: _positionOf(beuiSlideContext),
    );
  }
}

/// The per-frame repaint signal. The controller ticks it on every frame of
/// motion; the stage painter listens here, so the tree is not rebuilt per frame.
class BeuiSlideFrames extends ChangeNotifier {
  /// Tells listeners the frame changed.
  void tick() => notifyListeners();
}
