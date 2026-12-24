import 'dart:async';
import 'dart:math' as math;

import 'package:beui/src/motion/casino/crash_controller.dart';
import 'package:flutter_test/flutter_test.dart';

/// A clock the test moves by hand, in milliseconds.
class _Clock {
  double now = 1000;
  double call() => now;
  void advance(double ms) => now += ms;
}

/// Ticks [controller] in 16ms steps until it stops or [limit] frames pass.
int runToEnd(BeuiCrashController controller, {int limit = 100000}) {
  var frames = 0;
  while (frames < limit && controller.tick(0.016)) {
    frames++;
  }
  return frames;
}

/// Ticks [controller] for [seconds] of flight in 16ms steps.
void runFor(BeuiCrashController controller, double seconds) {
  var remaining = seconds;
  while (remaining > 0 && controller.isFlying) {
    final step = math.min(0.016, remaining);
    controller.tick(step);
    remaining -= step;
  }
}

void main() {
  group('crash point', () {
    test('a zero draw is a 1× round, floored and never below 1', () {
      expect(beuiCrashPointFromDraw(0), 1);
    });

    test('the chance of reaching m is 1 / m, floored to two decimals', () {
      // draw 0.5 under a 1% edge: 99 / 0.5 = 198, so 1.98×.
      expect(beuiCrashPointFromDraw(0.5, houseEdge: 0.01), 1.98);
    });

    test('caps at 1,000,000×', () {
      expect(beuiCrashPointFromDraw(0.9999999999999), 1000000);
    });

    test('a seeded generator gives the same round every time', () {
      final a = [
        for (var i = 0; i < 20; i++) beuiCrashPoint(random: math.Random(7)),
      ];
      final b = [
        for (var i = 0; i < 20; i++) beuiCrashPoint(random: math.Random(7)),
      ];
      expect(a, b);
    });
  });

  group('settle', () {
    test('a value that is not finite plays as 1×', () {
      expect(beuiCrashSettle(double.nan), 1);
      expect(beuiCrashSettle(double.infinity), 1);
    });

    test('floors to two decimals, never rounds up', () {
      expect(beuiCrashSettle(2.999), 2.99);
      expect(beuiCrashSettle(0.5), 1);
    });

    test('a huge value settles at the 1e100 ceiling', () {
      expect(beuiCrashSettle(1e200), closeTo(1e100, 1e90));
    });
  });

  group('milestones', () {
    test('2× to 5×, then 10×, 20×, 50× and on', () {
      expect(
        [for (var i = 0; i < 10; i++) beuiCrashMilestone(i)],
        [2, 3, 4, 5, 10, 20, 50, 100, 200, 500],
      );
    });

    test('keep growing, finite and positive, past the 1e100 ceiling', () {
      var previous = 0.0;
      for (var i = 0; i < 320; i++) {
        final value = beuiCrashMilestone(i);
        expect(value.isFinite, isTrue, reason: 'index $i');
        expect(value, greaterThan(previous), reason: 'index $i');
        previous = value;
      }
      expect(beuiCrashMilestone(319), greaterThan(1e100));
    });
  });

  group('rounds', () {
    test('start calls onStart with a round number and takes off', () {
      final rounds = <int>[];
      final controller = BeuiCrashController(
        getCrashPoint: () => 2,
        onStart: rounds.add,
        clock: _Clock().call,
      );
      controller.start();
      expect(rounds, hasLength(1));
      expect(controller.round, rounds.single);
      expect(controller.isFlying, isTrue);
    });

    test('a round crashes at its crash point and reports it once', () {
      final crashes = <(double, double?)>[];
      final controller = BeuiCrashController(
        getCrashPoint: () => 2,
        onCrash: (crash, cashed) => crashes.add((crash, cashed)),
        clock: _Clock().call,
      );
      controller.start();
      runToEnd(controller);
      expect(controller.isCrashed, isTrue);
      expect(controller.multiplier, 2);
      expect(crashes, [(2.0, null)]);
    });

    test(
      'a lost round is announced as lost, and the crash point is the multiplier',
      () {
        final controller = BeuiCrashController(
          getCrashPoint: () => 1.5,
          clock: _Clock().call,
        );
        controller.start();
        runToEnd(controller);
        expect(
          controller.announcements.last.kind,
          BeuiCrashAnnouncementKind.lost,
        );
        expect(controller.announcements.last.value, 1.5);
        expect(controller.history.first.value, 1.5);
      },
    );

    test('history keeps the newest twelve rounds, newest first', () {
      final controller = BeuiCrashController(
        getCrashPoint: () => 1.01,
        clock: _Clock().call,
      );
      for (var i = 0; i < 14; i++) {
        controller.start();
        runToEnd(controller);
      }
      expect(controller.history, hasLength(12));
      expect(controller.history.first.id, controller.round);
    });
  });

  group('cash out', () {
    test('cashing out early pays the floored multiplier at that moment', () {
      final cashes = <double>[];
      final clock = _Clock();
      final controller = BeuiCrashController(
        getCrashPoint: () => 3,
        onCashOut: cashes.add,
        clock: clock.call,
      );
      controller.start();
      runFor(controller, 1);
      clock.advance(1000);
      controller.act();
      expect(controller.cashed, isNotNull);
      expect(cashes, [controller.cashed]);
      expect(controller.cashedT, closeTo(1, 0.05));
    });

    test('a cash out that stands is reported with the crash', () {
      final crashes = <(double, double?)>[];
      final clock = _Clock();
      final controller = BeuiCrashController(
        getCrashPoint: () => 3,
        onCrash: (crash, cashed) => crashes.add((crash, cashed)),
        clock: clock.call,
      );
      controller.start();
      runFor(controller, 1);
      clock.advance(1000);
      controller.act();
      final paid = controller.cashed!;
      runToEnd(controller);
      expect(crashes, [(3.0, paid)]);
    });

    test('a press inside the guard after a start is ignored', () {
      final clock = _Clock();
      final controller = BeuiCrashController(
        getCrashPoint: () => 3,
        clock: clock.call,
      );
      controller.start();
      clock.advance(100);
      controller.act();
      expect(controller.cashed, isNull);
    });

    test('a press after the guard cashes out, and a second press skips', () {
      final clock = _Clock();
      final controller = BeuiCrashController(
        getCrashPoint: () => 9,
        clock: clock.call,
      );
      controller.start();
      runFor(controller, 1);
      clock.advance(1000);
      controller.act();
      expect(controller.cashed, isNotNull);
      clock.advance(1000);
      controller.act();
      expect(controller.skipping, isTrue);
    });

    test(
      'a cash out landing on the crash frame is announced with the crash',
      () {
        // Auto target equal to the crash point pays on the frame it crashes.
        final controller = BeuiCrashController(
          getCrashPoint: () => 2,
          clock: _Clock().call,
          autoCashOut: 2,
        );
        controller.start();
        runToEnd(controller);
        expect(controller.cashed, 2);
        expect(controller.announcements, [
          const BeuiCrashAnnouncement(BeuiCrashAnnouncementKind.cashedOut, 2),
          const BeuiCrashAnnouncement(BeuiCrashAnnouncementKind.crashed, 2),
        ]);
      },
    );

    test('an auto target below the crash point pays at the target', () {
      final cashes = <double>[];
      final controller = BeuiCrashController(
        getCrashPoint: () => 3,
        clock: _Clock().call,
        autoCashOut: 1.5,
        onCashOut: cashes.add,
      );
      controller.start();
      runToEnd(controller);
      expect(controller.cashed, 1.5);
      expect(cashes, [1.5]);
    });

    test('an auto target above the crash point never pays', () {
      final controller = BeuiCrashController(
        getCrashPoint: () => 2,
        clock: _Clock().call,
        autoCashOut: 5,
      );
      controller.start();
      runToEnd(controller);
      expect(controller.cashed, isNull);
      expect(
        controller.announcements.last.kind,
        BeuiCrashAnnouncementKind.lost,
      );
    });

    test('the auto target is locked when the round starts', () {
      final controller = BeuiCrashController(
        getCrashPoint: () => 3,
        clock: _Clock().call,
      );
      controller.setAutoCashOut(1.5);
      controller.start();
      controller.setAutoCashOut(2);
      expect(controller.roundAuto, 1.5);
    });

    test('an auto target is clamped to at least 1.01 and floored', () {
      final controller = BeuiCrashController(clock: _Clock().call);
      controller.setAutoCashOut(1.001);
      expect(controller.autoCashOut, 1.01);
      controller.setAutoCashOut(2.999);
      expect(controller.autoCashOut, 2.99);
      controller.setAutoCashOut(null);
      expect(controller.autoCashOut, isNull);
    });

    test('skipping runs the rest of the flight in at most 0.8s', () {
      final clock = _Clock();
      final controller = BeuiCrashController(
        getCrashPoint: () => 1000,
        clock: clock.call,
      );
      controller.start();
      runFor(controller, 0.5);
      clock.advance(1000);
      controller.act();
      clock.advance(1000);
      controller.act();
      final before = controller.t;
      var frames = 0;
      while (controller.tick(0.016)) {
        frames++;
      }
      // The flight was ~ 57s from crash; skipping at 0.8s budget ends fast.
      expect(frames * 0.016, lessThan(1));
      expect(controller.isCrashed, isTrue);
      expect(before, lessThan(controller.t));
    });

    test('reduced motion ends the flight on the next frame when skipped', () {
      final clock = _Clock();
      final controller = BeuiCrashController(
        getCrashPoint: () => 50,
        reduce: true,
        clock: clock.call,
      );
      controller.start();
      runFor(controller, 0.5);
      clock.advance(1000);
      controller.act();
      clock.advance(1000);
      controller.act();
      expect(controller.tick(0.016), isFalse);
      expect(controller.isCrashed, isTrue);
    });
  });

  group('async crash points', () {
    test('the round waits in starting until the crash point settles', () async {
      final completer = Completer<double>();
      final controller = BeuiCrashController(
        getCrashPoint: () => completer.future,
        clock: _Clock().call,
      );
      controller.start();
      expect(controller.phase, BeuiCrashPhase.starting);
      expect(controller.actionBusy, isTrue);
      completer.complete(2);
      await completer.future;
      await Future<void>.delayed(Duration.zero);
      expect(controller.isFlying, isTrue);
    });

    test(
      'a rejected crash point returns to idle and announces the failure',
      () async {
        final completer = Completer<double>();
        final controller = BeuiCrashController(
          getCrashPoint: () => completer.future,
          clock: _Clock().call,
        );
        controller.start();
        completer.completeError(StateError('offline'));
        await Future<void>.delayed(Duration.zero);
        expect(controller.phase, BeuiCrashPhase.idle);
        expect(
          controller.announcements.single.kind,
          BeuiCrashAnnouncementKind.startFailed,
        );
      },
    );

    test('a failed start can be tried again', () async {
      var calls = 0;
      final controller = BeuiCrashController(
        getCrashPoint: () {
          calls++;
          return calls == 1
              ? Future<double>.error(StateError('offline'))
              : Future<double>.value(2);
        },
        clock: _Clock().call,
      );
      controller.start();
      await Future<void>.delayed(Duration.zero);
      expect(controller.phase, BeuiCrashPhase.idle);
      controller.start();
      await Future<void>.delayed(Duration.zero);
      expect(controller.isFlying, isTrue);
    });

    test(
      'a crash point that settles after dispose never starts a round',
      () async {
        final completer = Completer<double>();
        final controller = BeuiCrashController(
          getCrashPoint: () => completer.future,
          clock: _Clock().call,
        );
        controller.start();
        controller.dispose();
        completer.complete(2);
        await Future<void>.delayed(Duration.zero);
        expect(controller.isFlying, isFalse);
      },
    );

    test('a getCrashPoint that throws synchronously fails the start', () {
      final controller = BeuiCrashController(
        getCrashPoint: () => throw StateError('no'),
        clock: _Clock().call,
      );
      controller.start();
      expect(controller.phase, BeuiCrashPhase.idle);
    });
  });

  group('onStart', () {
    test('a throw from onStart rethrows and begins no round', () {
      final controller = BeuiCrashController(
        getCrashPoint: () => 2,
        onStart: (_) => throw StateError('stake refused'),
        clock: _Clock().call,
      );
      expect(controller.start, throwsStateError);
      expect(controller.phase, BeuiCrashPhase.idle);
      // The guard is not left stuck: a later start is allowed.
    });
  });

  group('live rounds', () {
    test(
      'a live round flies open-ended until the server reveals its crash point',
      () {
        final clock = _Clock();
        final controller = BeuiCrashController(live: true, clock: clock.call);
        controller.start();
        runFor(controller, 10);
        expect(controller.isFlying, isTrue);
        expect(controller.crashKnown, isFalse);
      },
    );

    test(
      'a reveal at or below the current multiplier crashes at once, at that value',
      () {
        final clock = _Clock();
        final crashes = <double>[];
        final controller = BeuiCrashController(
          live: true,
          clock: clock.call,
          onCrash: (crash, _) => crashes.add(crash),
        );
        controller.start();
        runFor(controller, 10);
        controller.reveal = BeuiCrashReveal(round: controller.round, value: 2);
        runToEnd(controller);
        expect(controller.multiplier, 2);
        expect(crashes, [2.0]);
      },
    );

    test('a live cash out waits for the reveal before onCashOut fires', () {
      final clock = _Clock();
      final cashes = <double>[];
      final controller = BeuiCrashController(
        live: true,
        clock: clock.call,
        onCashOut: cashes.add,
      );
      controller.start();
      runFor(controller, 1);
      clock.advance(1000);
      controller.act();
      expect(controller.cashed, isNotNull);
      expect(cashes, isEmpty);
      controller.reveal = BeuiCrashReveal(round: controller.round, value: 3);
      controller.tick(0.016);
      expect(cashes, [controller.cashed]);
    });

    test('a cash out above the revealed crash point never happened', () {
      final clock = _Clock();
      final cashes = <double>[];
      final controller = BeuiCrashController(
        live: true,
        clock: clock.call,
        onCashOut: cashes.add,
      );
      controller.start();
      runFor(controller, 1);
      clock.advance(1000);
      controller.act();
      expect(controller.cashed, isNotNull);
      controller.reveal = BeuiCrashReveal(round: controller.round, value: 1.05);
      runToEnd(controller);
      expect(controller.cashed, isNull);
      expect(cashes, isEmpty);
    });

    test('a reveal for another round is ignored', () {
      final clock = _Clock();
      final controller = BeuiCrashController(live: true, clock: clock.call);
      controller.start();
      runFor(controller, 1);
      controller.reveal = BeuiCrashReveal(
        round: controller.round - 1,
        value: 1.1,
      );
      controller.tick(0.016);
      expect(controller.isFlying, isTrue);
    });
  });

  group('callbacks', () {
    test('a throwing onCrash is reported and the round still ends cleanly', () {
      final errors = <Object>[];
      final controller = BeuiCrashController(
        getCrashPoint: () => 2,
        onCrash: (_, _) => throw StateError('boom'),
        onError: (error, _) => errors.add(error),
        clock: _Clock().call,
      );
      controller.start();
      runToEnd(controller);
      expect(controller.isCrashed, isTrue);
      expect(errors.single, isA<StateError>());
      // The next round starts normally.
      controller.start();
      expect(controller.isFlying, isTrue);
    });

    test('a throwing onMilestone does not stop the flight', () {
      final errors = <Object>[];
      final controller = BeuiCrashController(
        getCrashPoint: () => 20,
        onMilestone: (_) => throw StateError('sound'),
        onError: (error, _) => errors.add(error),
        clock: _Clock().call,
      );
      controller.start();
      final frames = runToEnd(controller);
      expect(frames, greaterThan(100));
      expect(controller.isCrashed, isTrue);
      expect(errors, isNotEmpty);
    });

    test('milestones are counted from 1 for the chime streak', () {
      final counts = <int>[];
      final controller = BeuiCrashController(
        getCrashPoint: () => 6,
        onMilestone: counts.add,
        clock: _Clock().call,
      );
      controller.start();
      runToEnd(controller);
      // 2×, 3×, 4×, 5× are passed on the way to 6×.
      expect(counts, [1, 2, 3, 4]);
    });

    test('a callback that unmounts the widget leaves no pending round', () {
      late BeuiCrashController controller;
      controller = BeuiCrashController(
        getCrashPoint: () => 2,
        onCrash: (_, _) => controller.dispose(),
        clock: _Clock().call,
      );
      controller.start();
      runToEnd(controller);
      expect(controller.isCrashed, isTrue);
    });
  });

  group('huge multipliers', () {
    test(
      'a 1e100 crash point settles, and a long live flight stops at the ceiling',
      () {
        final clock = _Clock();
        final controller = BeuiCrashController(live: true, clock: clock.call);
        controller.start();
        // An open live flight for an hour of frames never overflows.
        for (var i = 0; i < 300000; i++) {
          if (!controller.tick(0.02)) break;
        }
        expect(controller.multiplier.isFinite, isTrue);
        // The ceiling is 1e100 up to float error, as in the source's exp/log round trip.
        expect(controller.multiplier, closeTo(1e100, 1e90));
      },
    );
  });
}
