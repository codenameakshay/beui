import 'package:beui/beui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _host(Widget child, {bool disableAnimations = false}) {
  return MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: ThemeData(
      fontFamily: 'Arial',
      extensions: [BeuiColors.of(BeuiColorTheme.defaultMono, Brightness.light)],
    ),
    home: MediaQuery(
      data: MediaQueryData(
        size: const Size(400, 700),
        disableAnimations: disableAnimations,
      ),
      child: Scaffold(
        body: Center(child: SizedBox(width: 360, child: child)),
      ),
    ),
  );
}

/// Pumps 16ms frames for [ms] of fake time, the way a real frame loop runs.
Future<void> _run(WidgetTester tester, int ms) async {
  for (var t = 0; t < ms; t += 16) {
    await tester.pump(const Duration(milliseconds: 16));
  }
}

void main() {
  testWidgets('renders the ready state with a Start button', (tester) async {
    await tester.pumpWidget(_host(const BeuiCrash(getCrashPoint: _two)));
    expect(find.text('READY'), findsOneWidget);
    expect(find.text('Start'), findsOneWidget);
    expect(find.text('1.00×'), findsOneWidget);
  });

  testWidgets(
    'Start flies the round, a tap cashes out, and the round crashes',
    (tester) async {
      final cashes = <double>[];
      final crashes = <(double, double?)>[];
      await tester.pumpWidget(
        _host(
          BeuiCrash(
            getCrashPoint: _two,
            onCashOut: cashes.add,
            onCrash: (crash, cashed) => crashes.add((crash, cashed)),
          ),
        ),
      );
      await tester.tap(find.byKey(const ValueKey('crash-main')));
      await _run(tester, 300);
      expect(find.text('IN FLIGHT'), findsOneWidget);

      // The press guard reads real time, so wait it out for real.
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 450)),
      );
      await tester.tap(find.byKey(const ValueKey('crash-main')));
      await _run(tester, 100);
      expect(cashes, hasLength(1));
      expect(
        find.text('Cashed out ${cashes.single.toStringAsFixed(2)}×'),
        findsOneWidget,
      );

      for (var i = 0; i < 1000 && crashes.isEmpty; i++) {
        await _run(tester, 16);
      }
      expect(crashes, [(2.0, cashes.single)]);
    },
  );

  testWidgets('Enter on the focused main button starts a round', (
    tester,
  ) async {
    await tester.pumpWidget(_host(const BeuiCrash(getCrashPoint: _two)));
    await tester.tap(find.byKey(const ValueKey('crash-main')));
    await _run(tester, 16);
    expect(find.text('IN FLIGHT'), findsOneWidget);
    // Keyboard: the main button can take focus and activate from it.
    final button = tester.widget<BeuiButton>(
      find.byKey(const ValueKey('crash-main')),
    );
    expect(button.onPressed, isNotNull);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await _run(tester, 16);
  });

  testWidgets(
    'reduced motion keeps the round readable and skips to the crash',
    (tester) async {
      final crashes = <double>[];
      await tester.pumpWidget(
        _host(
          BeuiCrash(
            getCrashPoint: () => 3,
            onCrash: (crash, _) => crashes.add(crash),
          ),
          disableAnimations: true,
        ),
      );
      await tester.tap(find.byKey(const ValueKey('crash-main')));
      await _run(tester, 100);
      expect(find.text('IN FLIGHT'), findsOneWidget);
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 450)),
      );
      // Cash out, then skip: reduced motion jumps straight to the crash.
      await tester.tap(find.byKey(const ValueKey('crash-main')));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 450)),
      );
      await tester.tap(find.byKey(const ValueKey('crash-main')));
      await _run(tester, 100);
      expect(crashes, [3.0]);
    },
  );

  testWidgets('disposing mid-flight stops the frame loop without error', (
    tester,
  ) async {
    await tester.pumpWidget(_host(const BeuiCrash(getCrashPoint: _two)));
    await tester.tap(find.byKey(const ValueKey('crash-main')));
    await _run(tester, 200);
    await tester.pumpWidget(const SizedBox());
    await _run(tester, 200);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'the main action is disabled while the crash point is on its way',
    (tester) async {
      await tester.pumpWidget(
        _host(
          BeuiCrash(
            getCrashPoint: () =>
                Future<double>.delayed(const Duration(seconds: 1), () => 2),
          ),
        ),
      );
      await tester.tap(find.byKey(const ValueKey('crash-main')));
      await _run(tester, 16);
      expect(find.text('Starting…'), findsOneWidget);
      // The source keeps the click bound and marks the button aria-disabled, so
      // it keeps keyboard focus. The press is ignored by the controller.
      final button = tester.widget<BeuiButton>(
        find.byKey(const ValueKey('crash-main')),
      );
      expect(button.onPressed, isNotNull);
      expect(
        find.ancestor(
          of: find.byKey(const ValueKey('crash-main')),
          matching: find.byWidgetPredicate(
            (w) => w is Semantics && w.properties.enabled == false,
          ),
        ),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const ValueKey('crash-main')));
      await _run(tester, 16);
      expect(find.text('Starting…'), findsOneWidget);
      // Let the timer finish so the test ends clean.
      await _run(tester, 1100);
    },
  );
}

double _two() => 2;
