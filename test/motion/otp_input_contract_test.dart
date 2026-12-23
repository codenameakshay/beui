import 'package:beui/beui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support.dart';

/// Steps 16ms frames, as the rules ask: one long pump would skip the motion.
Future<void> _run(WidgetTester tester, int ms) async {
  for (var t = 0; t < ms; t += 16) {
    await tester.pump(const Duration(milliseconds: 16));
  }
}

/// Live regions that really reach the semantics tree, with their labels.
List<String> _spoken() => find.semantics
    .byPredicate((node) => node.flagsCollection.isLiveRegion)
    .evaluate()
    .map((node) => node.label)
    .toList();

Future<void> _pumpOtp(
  WidgetTester tester, {
  BeuiOtpStatus status = BeuiOtpStatus.idle,
  bool mask = false,
  bool disabled = false,
  bool reduce = false,
  String? value,
  ValueChanged<String>? onChanged,
  ValueChanged<String>? onComplete,
  Map<String, String>? labels,
  String? semanticLabel,
  String? successMessage,
  String? errorMessage,
}) async {
  await tester.pumpWidget(
    beuiTestApp(
      BeuiOtpInput(
        value: value,
        status: status,
        mask: mask,
        disabled: disabled,
        onChanged: onChanged,
        onComplete: onComplete,
        labels: labels,
        semanticLabel: semanticLabel,
        successMessage: successMessage,
        errorMessage: errorMessage,
        hint: 'Helper',
      ),
      reduce: reduce,
    ),
  );
  await tester.pump();
}

void main() {
  testWidgets('the accessible name comes from the label string and can be '
      'overridden per instance', (tester) async {
    await _pumpOtp(tester);
    expect(find.semantics.byLabel('One-time passcode'), findsOneWidget);

    await _pumpOtp(tester, labels: {'label': 'Enter the code'});
    expect(find.semantics.byLabel('Enter the code'), findsOneWidget);

    await _pumpOtp(tester, semanticLabel: 'Login code');
    expect(find.semantics.byLabel('Login code'), findsOneWidget);
  });

  testWidgets('the verified tooltip uses the verified string', (tester) async {
    await _pumpOtp(tester, status: BeuiOtpStatus.success);
    await _run(tester, 400);
    expect(find.byTooltip('Verified'), findsOneWidget);

    await _pumpOtp(
      tester,
      status: BeuiOtpStatus.success,
      labels: {'verified': 'Code accepted'},
    );
    await _run(tester, 400);
    expect(find.byTooltip('Code accepted'), findsOneWidget);
  });

  testWidgets('typing speaks each digit with the running total', (
    tester,
  ) async {
    final changes = <String>[];
    await _pumpOtp(tester, onChanged: changes.add);
    await tester.tap(find.byType(BeuiOtpInput));
    await tester.pump();

    await tester.sendKeyEvent(LogicalKeyboardKey.digit1);
    await tester.pump();
    expect(changes, ['1']);
    expect(_spoken(), contains('1. 1 of 6 digits entered.'));

    await tester.sendKeyEvent(LogicalKeyboardKey.digit2);
    await tester.pump();
    expect(_spoken(), contains('2. 2 of 6 digits entered.'));
  });

  testWidgets('backspace steps back and speaks the deletion', (tester) async {
    await _pumpOtp(tester);
    await tester.tap(find.byType(BeuiOtpInput));
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.digit1);
    await tester.sendKeyEvent(LogicalKeyboardKey.digit2);
    await tester.pump();

    // Slot 3 is empty, so backspace steps back and clears slot 2.
    await tester.sendKeyEvent(LogicalKeyboardKey.backspace);
    await tester.pump();
    expect(_spoken(), contains('Deleted. 1 of 6 digits entered.'));
  });

  testWidgets('arrow and home keys move the caret and speak the slot', (
    tester,
  ) async {
    await _pumpOtp(tester);
    await tester.tap(find.byType(BeuiOtpInput));
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.digit1);
    await tester.sendKeyEvent(LogicalKeyboardKey.digit2);
    await tester.pump();

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pump();
    expect(_spoken(), contains('2, digit 2 of 6.'));

    await tester.sendKeyEvent(LogicalKeyboardKey.home);
    await tester.pump();
    expect(_spoken(), contains('1, digit 1 of 6.'));

    // An empty slot is spoken as Empty.
    await tester.sendKeyEvent(LogicalKeyboardKey.end);
    await tester.pump();
    expect(_spoken(), contains('Empty, digit 6 of 6.'));
  });

  testWidgets('masked digits speak as Digit and Filled', (tester) async {
    await _pumpOtp(tester, mask: true);
    await tester.tap(find.byType(BeuiOtpInput));
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.digit7);
    await tester.pump();
    expect(_spoken(), contains('Digit. 1 of 6 digits entered.'));

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pump();
    expect(_spoken(), contains('Filled, digit 1 of 6.'));
  });

  testWidgets('a pasted code spreads across the slots and completes once', (
    tester,
  ) async {
    final completed = <String>[];
    await _pumpOtp(tester, onComplete: completed.add);
    await tester.tap(find.byType(BeuiOtpInput));
    await tester.pump();

    await tester.enterText(find.byType(EditableText), '1234');
    await tester.pump();
    expect(_spoken(), contains('4 of 6 digits entered.'));
    expect(completed, isEmpty);

    await tester.enterText(find.byType(EditableText), '123456');
    await tester.pump();
    expect(_spoken(), contains('6 of 6 digits entered.'));
    expect(completed, ['123456']);
  });

  testWidgets('a correction overwrites the active slot', (tester) async {
    final changes = <String>[];
    await _pumpOtp(tester, onChanged: changes.add);
    await tester.tap(find.byType(BeuiOtpInput));
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.digit1);
    await tester.sendKeyEvent(LogicalKeyboardKey.digit2);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.digit9);
    await tester.pump();
    expect(changes.last, '19');
  });

  testWidgets('the wrong code shows the error and the right one the success', (
    tester,
  ) async {
    await _pumpOtp(
      tester,
      status: BeuiOtpStatus.error,
      errorMessage: 'That code is wrong.',
    );
    await _run(tester, 500);
    expect(find.text('That code is wrong.'), findsOneWidget);
    expect(find.byTooltip('Verified'), findsNothing);

    await _pumpOtp(
      tester,
      status: BeuiOtpStatus.success,
      successMessage: 'Verified.',
    );
    await _run(tester, 400);
    expect(find.text('Verified.'), findsOneWidget);
    expect(find.byTooltip('Verified'), findsOneWidget);
  });

  testWidgets('leaving success plays the badge out before removing it', (
    tester,
  ) async {
    await _pumpOtp(tester, status: BeuiOtpStatus.success);
    await _run(tester, 200);
    expect(find.byTooltip('Verified'), findsOneWidget);

    await _pumpOtp(tester);
    await _run(tester, 16);
    expect(find.byTooltip('Verified'), findsOneWidget);

    await _run(tester, 1200);
    expect(find.byTooltip('Verified'), findsNothing);
  });

  testWidgets('a controlled value going back to null restarts the digits', (
    tester,
  ) async {
    await _pumpOtp(tester, value: '12');
    await _run(tester, 300);
    expect(find.text('1'), findsOneWidget);

    await _pumpOtp(tester);
    // The old digit rolls out over 220ms before it leaves the tree.
    await _run(tester, 400);
    expect(find.text('1'), findsNothing);
    expect(find.text('2'), findsNothing);
  });

  testWidgets('disabled ignores typing', (tester) async {
    final changes = <String>[];
    await _pumpOtp(tester, disabled: true, onChanged: changes.add);
    await tester.tap(find.byType(BeuiOtpInput), warnIfMissed: false);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.digit5);
    await tester.pump();
    expect(changes, isEmpty);
  });

  testWidgets('reduced motion shows the badge without an entrance', (
    tester,
  ) async {
    await _pumpOtp(tester, status: BeuiOtpStatus.success, reduce: true);
    await tester.pump();
    expect(find.byTooltip('Verified'), findsOneWidget);
  });

  testWidgets('disposing mid exit does not throw', (tester) async {
    await _pumpOtp(tester, status: BeuiOtpStatus.success);
    await _run(tester, 100);
    await _pumpOtp(tester);
    await _run(tester, 48);
    await tester.pumpWidget(const SizedBox());
    await _run(tester, 400);
    expect(tester.takeException(), isNull);
  });

  testWidgets('text scale 2 fits a 360px phone without overflow', (
    tester,
  ) async {
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(
          size: Size(360, 640),
          textScaler: TextScaler.linear(2),
        ),
        child: beuiTestApp(
          const BeuiOtpInput(label: 'Code', status: BeuiOtpStatus.error),
          width: 360,
        ),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  testWidgets('the code lays out right to left', (tester) async {
    await tester.pumpWidget(
      beuiTestApp(
        Directionality(
          textDirection: TextDirection.rtl,
          child: const BeuiOtpInput(
            value: '123',
            status: BeuiOtpStatus.success,
          ),
        ),
      ),
    );
    await _run(tester, 300);
    expect(tester.takeException(), isNull);
  });
}
