// The Slide round as plain Dart: rounding, the seeded strip, the round's
// lifecycle and its edge cases. No widgets, so these run without a UI.
import 'dart:async';
import 'dart:math' as math;

import 'package:beui/src/motion/casino/slide_controller.dart';
import 'package:flutter_test/flutter_test.dart';

/// Lets queued microtasks run, so a round's result arrives.
Future<void> _settle() => Future<void>.delayed(Duration.zero);

/// Advances the controller by 16ms frames until nothing moves, the way the
/// widget's ticker does. Returns the number of frames it took.
int _runToRest(BeuiSlideController controller, {int limit = 2000}) {
  var frames = 0;
  while (frames < limit && controller.advance(1 / 60)) {
    frames++;
  }
  return frames;
}

void main() {
  group('rounding', () {
    test('floors a settled result to two decimals, never up', () {
      expect(beuiSlideSettle(2.999), 2.99);
      expect(beuiSlideSettle(2.3), 2.3);
      expect(beuiSlideSettle(1.005), 1.0);
      expect(beuiSlideSettle(0.5), 1);
      expect(beuiSlideSettle(double.nan), 1);
      expect(beuiSlideSettle(double.infinity), 1);
    });

    test('a draw reaches m or more with probability 0.99 / m', () {
      // u = 0 gives 0.99, which plays as 1×.
      expect(beuiSlideMultiplierFor(0), 1);
      // u = 0.5 gives 99 / 0.5 = 198, floored, then divided by 100.
      expect(beuiSlideMultiplierFor(0.5), 1.98);
      // Capped at 1,000,000×.
      expect(beuiSlideMultiplierFor(1 - 1e-12), 1000000);
    });

    test('a target below 1.01 plays as 1.01, and non-finite as 1.01', () {
      expect(beuiSlideTarget(1), 1.01);
      expect(beuiSlideTarget(0.2), 1.01);
      expect(beuiSlideTarget(double.nan), 1.01);
      expect(beuiSlideTarget(2), 2);
    });

    test('reads a bet the way parseFloat does', () {
      expect(beuiSlideParseBet('1.'), 1);
      expect(beuiSlideParseBet('2.5x'), 2.5);
      expect(beuiSlideParseBet('  .5'), 0.5);
      expect(beuiSlideParseBet('-2'), 0);
      expect(beuiSlideParseBet('abc'), 0);
      expect(beuiSlideParseBet(''), 0);
    });

    test('JavaScript rounding sends halves up', () {
      expect(beuiSlideJsRound(2.5), 3);
      expect(beuiSlideJsRound(-2.5), -2);
      expect(beuiSlideJsRound(2.4), 2);
    });
  });

  group('seeded strip', () {
    // Reference values from the source's seeded() and slideResult(), run under
    // Node. See slide_seed_reference.mjs.
    test('the generator matches the source for the seed "slide"', () {
      const expected = [
        0.44876254186965525,
        0.5953248690348119,
        0.6179887093603611,
        0.8671439664904028,
        0.42796201328746974,
        0.25405743857845664,
      ];
      final rand = BeuiSlideSeed('slide');
      for (final value in expected) {
        expect(rand.next(), closeTo(value, 1e-15));
      }
    });

    test('the draws match the source for the seed "slide"', () {
      const expected = [
        1.79,
        2.44,
        2.59,
        7.45,
        1.73,
        1.32,
        3.94,
        1.54,
        1.48,
        2.89,
        1.37,
        2.21,
      ];
      final rand = BeuiSlideSeed('slide');
      final got = [
        for (var i = 0; i < expected.length; i++)
          math.min(1000, beuiSlideMultiplierFor(rand.next())),
      ];
      expect(got, expected);
    });

    test('the draws match the source for the seed "7:3.5"', () {
      const expected = [3.1, 1.48, 26.18, 14.27, 16.24, 3.49, 1.09, 1.58];
      final rand = BeuiSlideSeed('7:3.5');
      final got = [
        for (var i = 0; i < expected.length; i++)
          math.min(1000, beuiSlideMultiplierFor(rand.next())),
      ];
      expect(got, expected);
    });
  });

  group('round', () {
    late double clock;
    late List<BeuiSlideEvent> events;

    BeuiSlideController build(FutureOr<double> Function() result) {
      return BeuiSlideController(
        getResult: result,
        clock: () => clock,
        onEvent: events.add,
      );
    }

    setUp(() {
      clock = 100;
      events = [];
    });

    test('plays a round through starting, sliding and settled', () async {
      final controller = build(() => 3);
      expect(controller.play(bet: 1, target: 2), isTrue);
      expect(controller.phase, BeuiSlidePhase.starting);
      expect(controller.busy, isTrue);

      await _settle();
      expect(controller.phase, BeuiSlidePhase.sliding);
      expect(controller.round!.result, 3);
      expect(controller.round!.target, 2);
      expect(controller.round!.won, isTrue);

      _runToRest(controller);
      expect(controller.phase, BeuiSlidePhase.settled);
      expect(controller.settled, isTrue);
      expect(controller.reelPhase, BeuiSlideReelPhase.still);
      controller.dispose();
    });

    test('reports sliding first, then one settled, in order', () async {
      final controller = build(() => 3);
      controller.play(bet: 1, target: 2);
      await _settle();
      _runToRest(controller);

      expect(events.first, isA<BeuiSlideSliding>());
      expect(events.last, isA<BeuiSlideSettled>());
      expect(events.whereType<BeuiSlideSettled>(), hasLength(1));
      expect(events.whereType<BeuiSlideCross>(), isNotEmpty);
      controller.dispose();
    });

    test('lands the result card in the centre, not beside it', () async {
      final controller = build(() => 3.5);
      controller.play(bet: 1, target: 2);
      await _settle();
      _runToRest(controller);

      final reel = controller.reel;
      expect(reel.tiles[reel.landed].multiplier, 3.5);
      expect(controller.x, reel.rest);
      expect(reel.rest, -(reel.landed * beuiSlideCardPitch + 40));
      controller.dispose();
    });

    test('the detent runs after the slide: sliding, detent, still', () async {
      final controller = build(() => 2);
      controller.play(bet: 1, target: 2);
      await _settle();
      final phases = <BeuiSlideReelPhase>{};
      for (var i = 0; i < 2000 && controller.advance(1 / 60); i++) {
        phases.add(controller.reelPhase);
      }
      phases.add(controller.reelPhase);
      expect(
        phases,
        containsAll(<BeuiSlideReelPhase>[
          BeuiSlideReelPhase.sliding,
          BeuiSlideReelPhase.detent,
          BeuiSlideReelPhase.still,
        ]),
      );
      controller.dispose();
    });

    test('refuses a second play while a round is busy', () async {
      final controller = build(() => 3);
      expect(controller.play(bet: 1, target: 2), isTrue);
      expect(controller.play(bet: 1, target: 2), isFalse);
      await _settle();
      expect(controller.play(bet: 1, target: 2), isFalse);
      controller.dispose();
    });

    test('refuses an empty bet', () {
      final controller = build(() => 3);
      expect(controller.canPlay(0), isFalse);
      expect(controller.play(bet: 0, target: 2), isFalse);
      expect(controller.phase, BeuiSlidePhase.idle);
      controller.dispose();
    });

    test('the press guard holds for 0.4s after a round ends', () async {
      final controller = build(() => 3);
      controller.play(bet: 1, target: 2);
      await _settle();
      _runToRest(controller);

      clock += 0.39;
      expect(controller.canPlay(1), isFalse);
      clock += 0.02;
      expect(controller.canPlay(1), isTrue);
      expect(controller.play(bet: 1, target: 2), isTrue);
      controller.dispose();
    });

    test('a result that is not finite settles at 1×', () async {
      final controller = build(() => double.nan);
      controller.play(bet: 1, target: 2);
      await _settle();
      expect(controller.round!.result, 1);
      expect(controller.round!.won, isFalse);
      controller.dispose();
    });

    test('a result is floored to two decimals', () async {
      final controller = build(() => 2.999);
      controller.play(bet: 1, target: 2);
      await _settle();
      expect(controller.round!.result, 2.99);
      controller.dispose();
    });

    test('a target below 1.01× is played as 1.01×', () async {
      final controller = build(() => 1.5);
      controller.play(bet: 1, target: 1);
      await _settle();
      expect(controller.round!.target, 1.01);
      expect(controller.round!.won, isTrue);
      controller.dispose();
    });

    test(
      'a synchronous throw cancels the round and reverts the phase',
      () async {
        final controller = build(() => throw StateError('no draw'));
        controller.play(bet: 1, target: 2);
        await _settle();
        expect(controller.phase, BeuiSlidePhase.idle);
        expect(events.single, isA<BeuiSlideFailed>());
        expect(controller.round, isNull);
        controller.dispose();
      },
    );

    test('a rejected future cancels the round', () async {
      final controller = build(() => Future<double>.error(StateError('down')));
      controller.play(bet: 1, target: 2);
      await _settle();
      expect(controller.phase, BeuiSlidePhase.idle);
      expect(events.single, isA<BeuiSlideFailed>());
      controller.dispose();
    });

    test('a failed round keeps the phase it started from', () async {
      var calls = 0;
      final controller = build(() {
        calls++;
        if (calls == 1) return 3;
        throw StateError('second draw fails');
      });
      controller.play(bet: 1, target: 2);
      await _settle();
      _runToRest(controller);
      expect(controller.phase, BeuiSlidePhase.settled);

      clock += 1;
      controller.play(bet: 1, target: 2);
      await _settle();
      expect(controller.phase, BeuiSlidePhase.settled);
      expect(events.whereType<BeuiSlideFailed>(), hasLength(1));
      controller.dispose();
    });

    test('a late answer after cancelPending is ignored', () async {
      final late = Completer<double>();
      final controller = build(() => late.future);
      controller.play(bet: 1, target: 2);
      controller.cancelPending();
      late.complete(3);
      await _settle();
      expect(controller.phase, BeuiSlidePhase.starting);
      expect(events, isEmpty);
      controller.dispose();
    });

    test('the history keeps the newest twelve, newest first', () async {
      var n = 0;
      final controller = build(() => (++n).toDouble() + 0.5);
      for (var i = 0; i < 14; i++) {
        clock += 1;
        controller.play(bet: 1, target: 2);
        await _settle();
        _runToRest(controller);
      }
      expect(controller.history, hasLength(12));
      expect(controller.history.first.value, 14.5);
      expect(controller.history.last.value, 3.5);
      controller.dispose();
    });

    test('reduced motion lands on the result at once', () async {
      final controller = build(() => 3)..reduceMotion = true;
      controller.play(bet: 1, target: 2);
      await _settle();
      expect(controller.phase, BeuiSlidePhase.settled);
      expect(controller.x, controller.reel.rest);
      expect(controller.reelPhase, BeuiSlideReelPhase.still);
      // Only the losing cards' dim still fades, for 0.2s.
      expect(_runToRest(controller), lessThan(20));
      expect(controller.animating, isFalse);
      controller.dispose();
    });

    test('a new round keeps the cards on screen where they were', () async {
      var n = 0;
      final controller = build(() => n++ == 0 ? 3.5 : 1.5);
      controller.play(bet: 1, target: 2);
      await _settle();
      _runToRest(controller);
      final before = controller.reel;
      final landedBefore = before.tiles[before.landed].multiplier;

      clock += 1;
      controller.play(bet: 1, target: 2);
      await _settle();
      // The card that was centred is still on the strip, six cards in.
      final after = controller.reel;
      expect(after.tiles[6].multiplier, landedBefore);
      controller.dispose();
    });

    test('the strip carries the seeded filler of its round', () async {
      final controller = build(() => 3.5);
      controller.play(bet: 1, target: 2);
      await _settle();
      final tiles = controller.reel.tiles;
      // The opening strip keeps 13 cards (indices 0..12); the round's 48 filler
      // cards follow, drawn from the seed "1:3.5" (reference values from Node).
      expect(controller.reel.landed, 61);
      const expected = [5.96, 4.36, 5.58, 3.79, 59.6, 1, 3.72, 1.18];
      final got = [
        for (var i = 0; i < expected.length; i++) tiles[13 + i].multiplier,
      ];
      expect(got, expected);
      controller.dispose();
    });

    test('disposing mid round is safe and ignores the late answer', () async {
      final late = Completer<double>();
      final controller = build(() => late.future);
      controller.play(bet: 1, target: 2);
      controller.cancelPending();
      controller.dispose();
      late.complete(3);
      await _settle();
    });

    test('the frame signal ticks once per frame of motion', () async {
      final controller = build(() => 3);
      controller.play(bet: 1, target: 2);
      await _settle();
      var ticks = 0;
      controller.frames.addListener(() => ticks++);
      controller.advance(1 / 60);
      controller.advance(1 / 60);
      expect(ticks, 2);
      controller.dispose();
    });
  });
}
