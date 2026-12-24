// Regressions found in the review of the Crash games.
import 'dart:async';

import 'package:beui/beui.dart';
import 'package:beui/src/motion/casino/_crash_parts.dart';
import 'package:beui/src/motion/casino/crash_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'casino_test_support.dart';

final _main = find.byKey(const ValueKey('crash-main'));

BeuiCrashShellState _shell(WidgetTester tester) =>
    tester.state<BeuiCrashShellState>(find.byType(BeuiCrashShell));

/// What the game's live region says now.
String _spoken() {
  final region = find.semantics.byPredicate(
    (node) => node.getSemanticsData().flagsCollection.isLiveRegion,
  );
  return region.evaluate().map((node) => node.label).join('|');
}

void main() {
  group('controller', () {
    test('a press right after the crash does not start the next round', () {
      var now = 0.0;
      var starts = 0;
      final game = BeuiCrashController(
        getCrashPoint: () => 1.5,
        onStart: (_) => starts++,
        clock: () => now,
      );
      game.act();
      now += 5000;
      while (game.tick(0.05)) {}
      expect(game.isCrashed, isTrue);
      // The player meant to cash out; the plane crashed first.
      now += 100;
      game.act();
      expect(starts, 1);
      now += 400;
      game.act();
      expect(starts, 2);
    });

    test('a tick that lands while the next round is starting is harmless', () {
      final point = Completer<double>();
      var first = true;
      final crashes = <double>[];
      final game = BeuiCrashController(
        getCrashPoint: () {
          if (!first) return point.future;
          first = false;
          return 1.0;
        },
        onCrash: (crash, _) => crashes.add(crash),
      )..start();
      while (game.tick(0.05)) {}
      game.start();
      expect(game.isStarting, isTrue);
      game.tick(0.05);
      expect(game.isStarting, isTrue);
      expect(crashes, [1.0]);
    });

    test('a live round that loses its source ends at the current value', () {
      final crashes = <(double, double?)>[];
      final cashes = <double>[];
      var now = 0.0;
      final game = BeuiCrashController(
        live: true,
        onCashOut: cashes.add,
        onCrash: (crash, cashed) => crashes.add((crash, cashed)),
        clock: () => now,
      )..start();
      game.tick(3);
      now += 3000;
      game.act();
      game.live = false;
      expect(game.tick(0.01), isFalse);
      expect(crashes.single.$2, isNull);
      expect(cashes, isEmpty);
    });

    test('axis steps stay finite at the multiplier ceiling', () {
      for (final min in [1e15, 3e18, 2e19, 7e30, crashCeiling]) {
        final step = beuiCrashNiceAtLeast(min);
        expect(step, greaterThanOrEqualTo(min));
        expect(step, lessThanOrEqualTo(min * 10));
      }
    });
  });

  testWidgets('the crash plays on after the round ends, then the loop stops', (
    tester,
  ) async {
    await tester.pumpWidget(casinoTestHost(BeuiCrash(getCrashPoint: () => 1)));
    await tester.tap(_main);
    await casinoRunFrames(tester, 80);
    expect(find.text('CRASHED'), findsOneWidget);
    final clock = _shell(tester).lastLook!.clock;
    expect(clock.sinceStart, isNotNull);
    await casinoRunFrames(tester, 320);
    expect(clock.sinceCrash, closeTo(0.36, 0.08));
    await casinoRunFrames(tester, 800);
    expect(clock.sinceCrash, greaterThan(0.95));
    await casinoRunFrames(tester, 4000);
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('a loss before the first milestone is announced', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      casinoTestHost(BeuiCrash(getCrashPoint: () => 1.2)),
    );
    await tester.tap(_main);
    await casinoRunFrames(tester, 200);
    expect(_spoken(), 'Round started.');
    await casinoRunFrames(tester, 2000);
    expect(_spoken(), 'Crashed at 1.20×. The round is lost.');
    await casinoPassGuard(tester);
    await tester.tap(_main);
    await casinoRunFrames(tester, 200);
    expect(_spoken(), 'Round started.');
    handle.dispose();
  });

  testWidgets('a crash point that lands in a hidden tab still flies', (
    tester,
  ) async {
    final point = Completer<double>();
    final crashes = <double>[];
    Widget host(bool enabled) => casinoTestHost(
      TickerMode(
        enabled: enabled,
        child: BeuiCrash(
          getCrashPoint: () => point.future,
          onCrash: (crash, _) => crashes.add(crash),
        ),
      ),
    );
    await tester.pumpWidget(host(true));
    await tester.tap(_main);
    await tester.pumpWidget(host(false));
    point.complete(1.1);
    await casinoRunFrames(tester, 200);
    await tester.pumpWidget(host(true));
    await casinoRunFrames(tester, 2000);
    expect(crashes, [1.1]);
  });

  testWidgets('the latest getCrashPoint decides the round', (tester) async {
    final crashes = <double>[];
    Widget host(double point) => casinoTestHost(
      BeuiCrash(
        getCrashPoint: () => point,
        onCrash: (crash, _) => crashes.add(crash),
      ),
    );
    await tester.pumpWidget(host(5));
    await tester.pumpWidget(host(1.1));
    await tester.tap(_main);
    await casinoRunFrames(tester, 2000);
    expect(crashes, [1.1]);
  });

  testWidgets('a long pause does not slow the flight', (tester) async {
    await tester.pumpWidget(casinoTestHost(BeuiCrash(getCrashPoint: () => 50)));
    await tester.tap(_main);
    await casinoRunFrames(tester, 64);
    // The app was in the background for ten seconds.
    await tester.pump(const Duration(seconds: 10));
    expect(_shell(tester).controller.t, greaterThan(10));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('putting the ticket away by hand keeps focus on the game', (
    tester,
  ) async {
    await tester.pumpWidget(casinoTestHost(BeuiCrash(getCrashPoint: () => 1)));
    await tester.tap(_main);
    await casinoRunFrames(tester, 1200);
    final veil = find.bySemanticsLabel('Hide result and show the flight');
    expect(veil, findsOneWidget);
    await tester.tapAt(tester.getTopLeft(veil) + const Offset(4, 4));
    await casinoRunFrames(tester, 600);
    expect(veil, findsNothing);
    expect(casinoFocusIsIn<BeuiCrashControls>(), isTrue);
  });

  testWidgets('the ticket rises, its parts arrive in turn, and it fades out', (
    tester,
  ) async {
    await tester.pumpWidget(casinoTestHost(BeuiCrash(getCrashPoint: () => 1)));
    await tester.tap(_main);
    double opacityOf(Finder finder) => tester
        .widgetList<Opacity>(
          find.ancestor(of: finder, matching: find.byType(Opacity)),
        )
        .fold(1.0, (product, layer) => product * layer.opacity);
    final heading = find.descendant(
      of: find.byType(BeuiCrashTicket),
      matching: find.text('CRASHED'),
    );
    final row = find.text('Crashed at');
    for (var i = 0; i < 80 && row.evaluate().isEmpty; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    await casinoRunFrames(tester, 128);
    expect(opacityOf(heading), greaterThan(0.2));
    expect(opacityOf(row), 0);
    await casinoRunFrames(tester, 1000);
    expect(opacityOf(heading), 1);
    expect(opacityOf(row), 1);

    await casinoPassGuard(tester);
    await tester.tap(_main);
    await casinoRunFrames(tester, 48);
    // The next round has begun; the old ticket leaves as it was.
    expect(row, findsOneWidget);
    expect(opacityOf(row), inExclusiveRange(0, 1));
    await casinoRunFrames(tester, 200);
    expect(row, findsNothing);
    await tester.pumpWidget(const SizedBox());
  });
}
