import 'package:beui/beui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'casino_test_support.dart';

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

/// The live multiplier text: a number with a × and nothing else, so the main
/// button's label, which says "Cash out 1.50×", is not picked up.
final _numberFinder = find.descendant(
  of: find.byKey(const ValueKey('crash-readout')),
  matching: find.byWidgetPredicate(
    (w) => w is Text && RegExp(r'^\d+\.\d{2}×$').hasMatch(w.data ?? ''),
  ),
);

/// The number's own wrappers, nearest first: the motion it is drawn with.
Iterable<Transform> _numberTransforms(WidgetTester tester) =>
    tester.widgetList<Transform>(
      find.ancestor(of: _numberFinder, matching: find.byType(Transform)),
    );

/// The effective scale the number is drawn at: the wrappers made by
/// `Transform.scale` carry an alignment, and `Transform.translate` does not.
double _numberScale(WidgetTester tester) => _numberTransforms(
  tester,
).where((t) => t.alignment != null).first.transform.entry(0, 0);

/// The horizontal shake of the number: the nearest translate wrapper's x.
double _numberX(WidgetTester tester) => _numberTransforms(
  tester,
).where((t) => t.alignment == null).first.transform.getTranslation().x;

/// The opacity the number is drawn at.
double _numberOpacity(WidgetTester tester) => tester
    .widget<Opacity>(
      find.ancestor(of: _numberFinder, matching: find.byType(Opacity)).first,
    )
    .opacity;

bool _numberBlurred(WidgetTester tester) => tester
    .widgetList<ImageFiltered>(
      find.ancestor(of: _numberFinder, matching: find.byType(ImageFiltered)),
    )
    .isNotEmpty;

double _two() => 2;

double _nine() => 9;

/// Whether the primary focus sits in the crash main action. The sound toggle is
/// a button too, so a type check alone would match it.
bool _focusIsMainAction() {
  final context = FocusManager.instance.primaryFocus?.context;
  final button = context?.findAncestorWidgetOfExactType<BeuiButton>();
  return button?.key == const ValueKey('crash-main');
}

void main() {
  group('crash multiplier motion', () {
    testWidgets('a loss shakes the number once: 0, -6, 6, -3, 3, 0 over 300ms', (
      tester,
    ) async {
      var crashed = false;
      await tester.pumpWidget(
        _host(
          BeuiCrash(
            getCrashPoint: _two,
            onCrash: (crash, cashed) => crashed = true,
          ),
        ),
      );
      await tester.tap(find.byKey(const ValueKey('crash-main')));
      await casinoRunFrames(tester, 16);
      // Run the round until it crashes, without cashing out.
      for (var i = 0; i < 400 && !crashed; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(crashed, isTrue);
      // Sample every 4ms from the crash: the shake is 300ms.
      final xs = <double>[];
      for (var t = 0; t < 480; t += 4) {
        await tester.pump(const Duration(milliseconds: 4));
        xs.add(_numberX(tester));
      }
      expect(xs.last, closeTo(0, 0.01));
      final lowest = xs.reduce((a, b) => a < b ? a : b);
      final highest = xs.reduce((a, b) => a > b ? a : b);
      expect(lowest, closeTo(-6, 0.6));
      expect(highest, closeTo(6, 0.6));
      // The first extreme is to the left, and the swing crosses zero four times.
      final firstBig = xs.firstWhere((x) => x.abs() > 5);
      expect(firstBig, lessThan(0));
      var crossings = 0;
      for (var i = 1; i < xs.length; i++) {
        if ((xs[i - 1] < 0) != (xs[i] < 0)) crossings++;
      }
      // 0, -6, 6, -3, 3, 0: the zero at each end is not a crossing.
      expect(crossings, 3);
    });

    testWidgets('reduced motion does not shake the number on a loss', (
      tester,
    ) async {
      var crashed = false;
      await tester.pumpWidget(
        _host(
          BeuiCrash(
            getCrashPoint: _two,
            onCrash: (crash, cashed) => crashed = true,
          ),
          disableAnimations: true,
        ),
      );
      await tester.tap(find.byKey(const ValueKey('crash-main')));
      await casinoRunFrames(tester, 16);
      for (var i = 0; i < 400 && !crashed; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(crashed, isTrue);
      for (var t = 0; t < 360; t += 16) {
        await tester.pump(const Duration(milliseconds: 16));
        expect(_numberX(tester), 0);
      }
    });

    testWidgets('a milestone swells the number from 1.08 back to 1', (
      tester,
    ) async {
      // Milestones start at 2×, so a round that crashes at 2× has none before
      // the crash. This one runs on to 9×.
      await tester.pumpWidget(_host(const BeuiCrash(getCrashPoint: _nine)));
      await tester.tap(find.byKey(const ValueKey('crash-main')));
      var peak = 1.0;
      for (var i = 0; i < 600; i++) {
        await tester.pump(const Duration(milliseconds: 16));
        final scale = _numberScale(tester);
        if (scale > peak) peak = scale;
      }
      expect(peak, greaterThan(1.03));
      expect(peak, lessThanOrEqualTo(1.09));
    });

    testWidgets('cashing out, then the crash blurs the cash-out number in', (
      tester,
    ) async {
      var crashed = false;
      await tester.pumpWidget(
        _host(
          BeuiCrash(
            getCrashPoint: _two,
            onCrash: (crash, cashed) => crashed = true,
          ),
        ),
      );
      await tester.tap(find.byKey(const ValueKey('crash-main')));
      await casinoRunFrames(tester, 300);
      await casinoPassGuard(tester);
      await tester.tap(find.byKey(const ValueKey('crash-main')));
      await casinoRunFrames(tester, 16);
      for (var i = 0; i < 400 && !crashed; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(crashed, isTrue);
      // The first frame of the final number: faded, smaller and blurred.
      await tester.pump(const Duration(milliseconds: 16));
      expect(_numberOpacity(tester), lessThan(1));
      expect(_numberScale(tester), lessThan(1));
      expect(_numberScale(tester), greaterThanOrEqualTo(0.95));
      expect(_numberBlurred(tester), isTrue);
      await casinoRunFrames(tester, 800);
      expect(_numberOpacity(tester), closeTo(1, 0.01));
      expect(_numberScale(tester), closeTo(1, 0.01));
      expect(_numberBlurred(tester), isFalse);
    });

    testWidgets('reduced motion: the final number only fades', (tester) async {
      var crashed = false;
      await tester.pumpWidget(
        _host(
          BeuiCrash(
            getCrashPoint: _two,
            onCrash: (crash, cashed) => crashed = true,
          ),
          disableAnimations: true,
        ),
      );
      await tester.tap(find.byKey(const ValueKey('crash-main')));
      await casinoRunFrames(tester, 300);
      await casinoPassGuard(tester);
      await tester.tap(find.byKey(const ValueKey('crash-main')));
      for (var i = 0; i < 400 && !crashed; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(crashed, isTrue);
      await tester.pump(const Duration(milliseconds: 16));
      expect(_numberOpacity(tester), lessThan(1));
      expect(_numberScale(tester), closeTo(1, 0.001));
      expect(_numberBlurred(tester), isFalse);
      await casinoRunFrames(tester, 800);
      expect(_numberOpacity(tester), closeTo(1, 0.01));
    });
  });

  group('crash status line', () {
    testWidgets('a cash-out badge enters and the old line leaves in place', (
      tester,
    ) async {
      await tester.pumpWidget(_host(const BeuiCrash(getCrashPoint: _two)));
      await tester.tap(find.byKey(const ValueKey('crash-main')));
      await casinoRunFrames(tester, 300);
      final statusFinder = find.descendant(
        of: find.byKey(const ValueKey('crash-status')),
        matching: find.byType(Text),
      );
      expect(statusFinder, findsOneWidget);
      final before = tester.widget<Text>(statusFinder).data;
      await casinoPassGuard(tester);
      await tester.tap(find.byKey(const ValueKey('crash-main')));
      // The swap shows on the frame the controller takes the cash out, so
      // allow a frame or two for it.
      for (var f = 0; f < 4 && statusFinder.evaluate().length < 2; f++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      // Both lines are there for the exit: the old one leaving, the badge
      // entering.
      expect(statusFinder, findsNWidgets(2));
      final leaving = tester.widgetList<Opacity>(
        find.ancestor(of: find.text(before!), matching: find.byType(Opacity)),
      );
      expect(
        leaving.map((o) => o.opacity).reduce((a, b) => a * b),
        closeTo(1, 0.05),
      );
      await casinoRunFrames(tester, 40);
      final mid = tester.widgetList<Opacity>(
        find.ancestor(of: find.text(before), matching: find.byType(Opacity)),
      );
      expect(mid.map((o) => o.opacity).reduce((a, b) => a * b), lessThan(1));
      await casinoRunFrames(tester, 300);
      expect(statusFinder, findsOneWidget);
      expect(find.text(before), findsNothing);
    });
  });

  group('crash main button', () {
    testWidgets('it presses to 0.96 and stays at 1 while the action is busy', (
      tester,
    ) async {
      await tester.pumpWidget(_host(const BeuiCrash(getCrashPoint: _two)));
      final main = find.byKey(const ValueKey('crash-main'));
      expect(tester.widget<BeuiButton>(main).pressScale, 0.96);
      final gesture = await tester.startGesture(tester.getCenter(main));
      await casinoRunFrames(tester, 160);
      final scale = tester
          .widgetList<Transform>(
            find.descendant(of: main, matching: find.byType(Transform)),
          )
          .map((t) => t.transform.entry(0, 0))
          .reduce((a, b) => a < b ? a : b);
      expect(scale, closeTo(0.96, 0.01));
      await gesture.up();
      await casinoRunFrames(tester, 200);
    });

    testWidgets('a held Enter does not repeat the action', (tester) async {
      final cashes = <double>[];
      await tester.pumpWidget(
        _host(BeuiCrash(getCrashPoint: _two, onCashOut: cashes.add)),
      );
      await casinoTabUntil(tester, _focusIsMainAction);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.enter);
      await casinoRunFrames(tester, 500);
      expect(find.text('IN FLIGHT'), findsOneWidget);
      // The key is held: repeats arrive, and must not cash out.
      for (var i = 0; i < 4; i++) {
        await tester.sendKeyRepeatEvent(LogicalKeyboardKey.enter);
        await casinoRunFrames(tester, 16);
      }
      expect(cashes, isEmpty);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.enter);
      await casinoRunFrames(tester, 16);
      // A fresh press still acts, once the press guard's wall clock has run.
      await casinoPassGuard(tester);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await casinoRunFrames(tester, 16);
      expect(cashes, hasLength(1));
    });

    testWidgets('focus stays on the main action through a round', (
      tester,
    ) async {
      await tester.pumpWidget(_host(const BeuiCrash(getCrashPoint: _two)));
      await casinoTabUntil(tester, _focusIsMainAction);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await casinoRunFrames(tester, 300);
      expect(_focusIsMainAction(), isTrue);
      await casinoRunFrames(tester, 1500);
      expect(_focusIsMainAction(), isTrue);
    });
  });
}
