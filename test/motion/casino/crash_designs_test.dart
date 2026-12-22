// The same behaviour checks on every Crash design: keyboard alone, reduced
// motion, disposal mid-flight and the starting state.
import 'dart:async';

import 'package:beui/src/motion/casino/crash.dart';
import 'package:beui/src/motion/casino/crash_balloon.dart';
import 'package:beui/src/motion/casino/crash_tower.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'casino_test_support.dart';

typedef _Design =
    Widget Function({
      FutureOr<double> Function()? getCrashPoint,
      void Function(double, double?)? onCrash,
      void Function(double)? onCashOut,
      bool disableAnimations,
    });

final Map<String, _Design> _designs = {
  'plane': ({getCrashPoint, onCrash, onCashOut, disableAnimations = false}) =>
      casinoTestHost(
        BeuiCrash(
          getCrashPoint: getCrashPoint,
          onCrash: onCrash,
          onCashOut: onCashOut,
        ),
        disableAnimations: disableAnimations,
      ),
  'tower': ({getCrashPoint, onCrash, onCashOut, disableAnimations = false}) =>
      casinoTestHost(
        BeuiCrashTower(
          getCrashPoint: getCrashPoint,
          onCrash: onCrash,
          onCashOut: onCashOut,
        ),
        disableAnimations: disableAnimations,
      ),
  'balloon': ({getCrashPoint, onCrash, onCashOut, disableAnimations = false}) =>
      casinoTestHost(
        BeuiCrashBalloon(
          getCrashPoint: getCrashPoint,
          onCrash: onCrash,
          onCashOut: onCashOut,
        ),
        disableAnimations: disableAnimations,
      ),
};

void main() {
  for (final entry in _designs.entries) {
    group(entry.key, () {
      final host = entry.value;

      testWidgets('ready, then Tab to Start and Enter plays the round', (
        tester,
      ) async {
        await tester.pumpWidget(host(getCrashPoint: () => 3));
        expect(find.text('READY'), findsOneWidget);
        await casinoTabUntil(tester, () => casinoFocusIsIn<FilledButton>());
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await casinoRunFrames(tester, 200);
        expect(find.text('IN FLIGHT'), findsOneWidget);
      });

      testWidgets(
        'keyboard alone: Enter cashes out, then Enter skips to the crash',
        (tester) async {
          final cashes = <double>[];
          final crashes = <double>[];
          await tester.pumpWidget(
            host(
              getCrashPoint: () => 3,
              onCashOut: cashes.add,
              onCrash: (crash, _) => crashes.add(crash),
            ),
          );
          await casinoTabUntil(tester, () => casinoFocusIsIn<FilledButton>());
          await tester.sendKeyEvent(LogicalKeyboardKey.enter);
          await casinoRunFrames(tester, 300);
          // The press guard reads the wall clock.
          await casinoRealDelay(tester);
          await tester.sendKeyEvent(LogicalKeyboardKey.enter);
          await casinoRunFrames(tester, 100);
          expect(cashes, hasLength(1));
          expect(find.textContaining('Cashed out'), findsWidgets);

          // Enter now skips: the rest of the flight runs out in under a second.
          await casinoRealDelay(tester);
          await tester.sendKeyEvent(LogicalKeyboardKey.enter);
          await casinoRunFrames(tester, 1200);
          expect(crashes, [3.0]);
        },
      );

      testWidgets('reduced motion keeps the round readable and still ends', (
        tester,
      ) async {
        final crashes = <double>[];
        await tester.pumpWidget(
          host(
            getCrashPoint: () => 4,
            onCrash: (crash, _) => crashes.add(crash),
            disableAnimations: true,
          ),
        );
        await tester.tap(find.byType(FilledButton));
        await casinoRunFrames(tester, 200);
        expect(find.text('IN FLIGHT'), findsOneWidget);
        // Cash out, wait out the guard, then skip: reduced motion jumps to the
        // crash in a frame or two.
        await casinoRealDelay(tester);
        await tester.tap(find.byType(FilledButton));
        await casinoRealDelay(tester);
        await tester.tap(find.byType(FilledButton));
        await casinoRunFrames(tester, 100);
        expect(crashes, [4.0]);
        expect(tester.takeException(), isNull);
      });

      testWidgets('disposing mid-flight stops the frame loop without error', (
        tester,
      ) async {
        await tester.pumpWidget(host(getCrashPoint: () => 3));
        await tester.tap(find.byType(FilledButton));
        await casinoRunFrames(tester, 300);
        await tester.pumpWidget(const SizedBox());
        await casinoRunFrames(tester, 300);
        expect(tester.takeException(), isNull);
      });

      testWidgets(
        'the main action is disabled while the crash point is pending',
        (tester) async {
          await tester.pumpWidget(
            host(
              getCrashPoint: () =>
                  Future<double>.delayed(const Duration(seconds: 1), () => 2),
            ),
          );
          await tester.tap(find.byType(FilledButton));
          await casinoRunFrames(tester, 16);
          expect(find.text('Starting…'), findsOneWidget);
          expect(
            tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
            isNull,
          );
          await casinoRunFrames(tester, 1100);
        },
      );
    });
  }
}
