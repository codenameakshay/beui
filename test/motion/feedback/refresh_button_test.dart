// ignore_for_file: implementation_imports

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
