// ignore_for_file: implementation_imports

import 'package:beui/src/motion/feedback/send_button.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support.dart';

Finder _label(String text) =>
    find.bySemanticsLabel(RegExp('^${RegExp.escape(text)}\$'));

void main() {
  group('BeuiSendButton interaction', () {
    testWidgets('tap sends, reads Sending then Sent, then Send again', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      var sends = 0;
      await tester.pumpWidget(
        beuiTestApp(BeuiSendButton(onSend: () async => sends++)),
      );
      await tester.tap(find.byType(BeuiSendButton));
      await tester.pump();
      expect(sends, 1);
      expect(_label('Sending'), findsOneWidget);

      await tester.pump(const Duration(milliseconds: 1100));
      expect(_label('Sent'), findsOneWidget);

      await tester.pump(const Duration(milliseconds: 1900));
      expect(_label('Send'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('a failing send goes back to Send', (tester) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        beuiTestApp(
          BeuiSendButton(onSend: () async => throw StateError('offline')),
        ),
      );
      await tester.tap(find.byType(BeuiSendButton));
      await tester.pump();
      expect(_label('Send'), findsOneWidget);
      await tester.pump(const Duration(seconds: 3));
      handle.dispose();
    });

    testWidgets('a press while sending is ignored', (tester) async {
      var sends = 0;
      await tester.pumpWidget(
        beuiTestApp(BeuiSendButton(onSend: () async => sends++)),
      );
      await tester.tap(find.byType(BeuiSendButton));
      await tester.pump(const Duration(milliseconds: 200));
      await tester.tap(find.byType(BeuiSendButton), warnIfMissed: false);
      await tester.pump(const Duration(seconds: 3));
      expect(sends, 1);
    });
  });

  testWidgets('disabled ignores taps', (tester) async {
    var sends = 0;
    await tester.pumpWidget(
      beuiTestApp(BeuiSendButton(enabled: false, onSend: () async => sends++)),
    );
    await tester.tap(find.byType(BeuiSendButton), warnIfMissed: false);
    await tester.pump(const Duration(seconds: 3));
    expect(sends, 0);
  });

  testWidgets('Enter sends from the keyboard', (tester) async {
    var sends = 0;
    await tester.pumpWidget(
      beuiTestApp(BeuiSendButton(onSend: () async => sends++)),
    );
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump(const Duration(seconds: 3));
    expect(sends, 1);
  });

  testWidgets('reduced motion still reads through the states', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      beuiTestApp(BeuiSendButton(onSend: () async {}), reduce: true),
    );
    await tester.tap(find.byType(BeuiSendButton));
    await tester.pump();
    expect(_label('Sending'), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
    expect(_label('Send'), findsOneWidget);
    handle.dispose();
  });

  testWidgets('sizes to its label inside a loose parent, not the full width', (
    tester,
  ) async {
    // The test app centres the child with loose constraints, as a row would.
    await tester.pumpWidget(beuiTestApp(const BeuiSendButton()));
    expect(tester.getSize(find.byType(BeuiSendButton)).width, lessThan(200));
  });

  testWidgets('disposing mid flight is safe', (tester) async {
    await tester.pumpWidget(beuiTestApp(BeuiSendButton(onSend: () async {})));
    await tester.tap(find.byType(BeuiSendButton));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 3));
    expect(tester.takeException(), isNull);
  });
}
