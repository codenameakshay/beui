// ignore_for_file: implementation_imports

import 'package:beui/src/motion/_svg_path.dart';
import 'package:beui/src/motion/feedback/_feedback_button.dart';
import 'package:beui/src/motion/feedback/refresh_button.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support.dart';

Finder _label(String text) =>
    find.bySemanticsLabel(RegExp('^${RegExp.escape(text)}\$'));

void main() {
  testWidgets('tap refreshes, settles to Updated, then Refresh again', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    var refreshes = 0;
    await tester.pumpWidget(
      beuiTestApp(BeuiRefreshButton(onRefresh: () async => refreshes++)),
    );
    await tester.tap(find.byType(BeuiRefreshButton));
    await tester.pump();
    expect(refreshes, 1);
    expect(_label('Refreshing'), findsOneWidget);

    // The spin lasts at least 1.1s, then coasts to rest for 0.65s.
    await tester.pump(const Duration(milliseconds: 1200));
    expect(_label('Refreshing'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 700));
    expect(_label('Updated'), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 1700));
    expect(_label('Refresh'), findsOneWidget);
    handle.dispose();
  });

  testWidgets('a failing refresh goes back to Refresh', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      beuiTestApp(
        BeuiRefreshButton(onRefresh: () async => throw StateError('offline')),
      ),
    );
    await tester.tap(find.byType(BeuiRefreshButton));
    await tester.pump();
    expect(_label('Refresh'), findsOneWidget);
    await tester.pump(const Duration(seconds: 4));
    handle.dispose();
  });

  testWidgets('disabled ignores taps', (tester) async {
    var refreshes = 0;
    await tester.pumpWidget(
      beuiTestApp(
        BeuiRefreshButton(enabled: false, onRefresh: () async => refreshes++),
      ),
    );
    await tester.tap(find.byType(BeuiRefreshButton), warnIfMissed: false);
    await tester.pump(const Duration(seconds: 4));
    expect(refreshes, 0);
  });

  testWidgets('Space refreshes from the keyboard', (tester) async {
    var refreshes = 0;
    await tester.pumpWidget(
      beuiTestApp(BeuiRefreshButton(onRefresh: () async => refreshes++)),
    );
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pump(const Duration(seconds: 4));
    expect(refreshes, 1);
  });

  testWidgets('reduced motion skips the spin and still shows Updated', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      beuiTestApp(BeuiRefreshButton(onRefresh: () async {}), reduce: true),
    );
    await tester.tap(find.byType(BeuiRefreshButton));
    // 1.8s in 20ms frames: past the 1.1s minimum, inside the 1.6s Updated hold.
    await pumpFrames(tester, 90);
    expect(_label('Updated'), findsOneWidget);
    // Nothing is turning, so no ticker is running.
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pump(const Duration(seconds: 2));
    expect(_label('Refresh'), findsOneWidget);
    handle.dispose();
  });

  testWidgets('sizes to its label inside a loose parent, not the full width', (
    tester,
  ) async {
    await tester.pumpWidget(beuiTestApp(const BeuiRefreshButton()));
    expect(tester.getSize(find.byType(BeuiRefreshButton)).width, lessThan(200));
  });

  group('the arc', () {
    // The arc's share of its full length, read from the stroke it is drawn with.
    double arcFraction(WidgetTester tester) {
      double length(Path path) =>
          path.computeMetrics().fold(0, (sum, metric) => sum + metric.length);
      final full = length(beuiSvgPath('M21 12a9 9 0 1 1-2.64-6.36L21 8'));
      final drawn = tester
          .widget<FeedbackStrokes>(find.byType(FeedbackStrokes).first)
          .paths
          .first;
      return length(drawn) / full;
    }

    testWidgets('breathes only after the 180ms wind', (tester) async {
      await tester.pumpWidget(
        beuiTestApp(
          BeuiRefreshButton(
            onRefresh: () => Future<void>.delayed(const Duration(seconds: 10)),
          ),
        ),
      );
      await tester.tap(find.byType(BeuiRefreshButton));
      await pumpFrames(tester, 5);
      expect(arcFraction(tester), closeTo(1, 0.01));
      await pumpFrames(tester, 25);
      expect(arcFraction(tester), lessThan(0.95));
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 11));
    });

    testWidgets('closes on its own 0.3s tween once the work settles', (
      tester,
    ) async {
      await tester.pumpWidget(
        beuiTestApp(BeuiRefreshButton(onRefresh: () async {})),
      );
      await tester.tap(find.byType(BeuiRefreshButton));
      // The settle starts at 1.1s; the breath has not yet reached a full ring.
      await pumpFrames(tester, 56);
      expect(arcFraction(tester), lessThan(0.99));
      // 0.42s into the settle the 0.3s close is done.
      await pumpFrames(tester, 20);
      expect(arcFraction(tester), closeTo(1, 0.01));
      await pumpFrames(tester, 80);
    });
  });

  testWidgets('disposing mid spin releases the ticker', (tester) async {
    await tester.pumpWidget(
      beuiTestApp(
        BeuiRefreshButton(
          onRefresh: () => Future<void>.delayed(const Duration(seconds: 10)),
        ),
      ),
    );
    await tester.tap(find.byType(BeuiRefreshButton));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 11));
    expect(tester.takeException(), isNull);
  });
}
