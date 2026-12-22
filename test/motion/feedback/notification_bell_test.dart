// ignore_for_file: implementation_imports

import 'package:beui/src/motion/digit_swap.dart';
import 'package:beui/src/motion/feedback/notification_bell.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support.dart';

Finder _label(String text) =>
    find.bySemanticsLabel(RegExp('^${RegExp.escape(text)}\$'));

void main() {
  testWidgets('a controlled bell reports 0 when pressed', (tester) async {
    final changes = <int>[];
    await tester.pumpWidget(
      beuiTestApp(BeuiNotificationBell(count: 3, onCountChange: changes.add)),
    );
    await tester.tap(find.byType(BeuiNotificationBell));
    await tester.pump();
    expect(changes, [0]);
  });

  testWidgets('an uncontrolled bell clears its own count', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      beuiTestApp(const BeuiNotificationBell(defaultCount: 2)),
    );
    expect(_label('Notifications, 2 unread'), findsOneWidget);
    await tester.tap(find.byType(BeuiNotificationBell));
    await tester.pump(const Duration(milliseconds: 500));
    expect(_label('Notifications'), findsOneWidget);
    handle.dispose();
  });

  testWidgets('counts above max show as max+ on the badge', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(beuiTestApp(const BeuiNotificationBell(count: 12)));
    await tester.pump(const Duration(milliseconds: 400));
    // The badge is visual only; the button's name carries the full count.
    expect(_label('Notifications, 12 unread'), findsOneWidget);
    expect(find.bySemanticsLabel('9+'), findsNothing);
    handle.dispose();
  });

  group('the badge digit', () {
    // The badge is the nearest Container above the digits.
    void expectCentred(WidgetTester tester) {
      final digits = find.byType(BeuiDigitSwap);
      final badge = find
          .ancestor(of: digits, matching: find.byType(Container))
          .first;
      final badgeCentre = tester.getCenter(badge);
      final digitCentre = tester.getCenter(digits);
      expect(digitCentre.dx, closeTo(badgeCentre.dx, 0.5));
      expect(digitCentre.dy, closeTo(badgeCentre.dy, 0.5));
    }

    testWidgets('is centred for one digit', (tester) async {
      await tester.pumpWidget(
        beuiTestApp(const BeuiNotificationBell(count: 1)),
      );
      await pumpFrames(tester, 30);
      expectCentred(tester);
    });

    testWidgets('is centred for "9+"', (tester) async {
      await tester.pumpWidget(
        beuiTestApp(const BeuiNotificationBell(count: 12)),
      );
      await pumpFrames(tester, 30);
      expectCentred(tester);
    });

    testWidgets('stays centred while the count rolls', (tester) async {
      await tester.pumpWidget(
        beuiTestApp(const BeuiNotificationBell(count: 1)),
      );
      await pumpFrames(tester, 30);
      await tester.pumpWidget(
        beuiTestApp(const BeuiNotificationBell(count: 2)),
      );
      await pumpFrames(tester, 3);
      expectCentred(tester);
    });
  });

  testWidgets('a disabled bell ignores presses', (tester) async {
    final changes = <int>[];
    await tester.pumpWidget(
      beuiTestApp(
        BeuiNotificationBell(
          count: 3,
          enabled: false,
          onCountChange: changes.add,
        ),
      ),
    );
    await tester.tap(find.byType(BeuiNotificationBell), warnIfMissed: false);
    await tester.pump();
    expect(changes, isEmpty);
  });

  testWidgets('Enter clears the count from the keyboard', (tester) async {
    final changes = <int>[];
    await tester.pumpWidget(
      beuiTestApp(BeuiNotificationBell(count: 1, onCountChange: changes.add)),
    );
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(changes, [0]);
  });

  testWidgets('reduced motion still shows each new count', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      beuiTestApp(const BeuiNotificationBell(count: 1), reduce: true),
    );
    await tester.pumpWidget(
      beuiTestApp(const BeuiNotificationBell(count: 2), reduce: true),
    );
    // The badge's pose settles on its spring before nothing is running.
    await tester.pump(const Duration(seconds: 1));
    expect(_label('Notifications, 2 unread'), findsOneWidget);
    expect(tester.hasRunningAnimations, isFalse);
    handle.dispose();
  });

  testWidgets('disposing mid swing is safe', (tester) async {
    await tester.pumpWidget(beuiTestApp(const BeuiNotificationBell()));
    await tester.pumpWidget(beuiTestApp(const BeuiNotificationBell(count: 2)));
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 2));
    expect(tester.takeException(), isNull);
  });
}
