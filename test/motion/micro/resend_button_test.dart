import 'dart:ui';

import 'package:beui/src/motion/micro/resend_button.dart';
import 'package:clock/clock.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support.dart';

Widget _app({
  int seconds = 30,
  bool startOnMount = true,
  Future<void> Function()? onResend,
  VoidCallback? onAvailable,
}) => beuiTestApp(
  BeuiResendButton(
    seconds: seconds,
    startOnMount: startOnMount,
    onResend: onResend,
    onAvailable: onAvailable,
  ),
);

void main() {
  testWidgets('the countdown reads the clock, so a background gap ends it', (
    tester,
  ) async {
    var now = DateTime(2026, 1, 1, 12);
    var available = 0;
    await withClock(Clock(() => now), () async {
      await tester.pumpWidget(_app(onAvailable: () => available++));
      await tester.pump(const Duration(seconds: 1));
      expect(available, 0);
      // The app sat in the background: the wall clock moved on by a minute,
      // and the next tick reads it.
      now = now.add(const Duration(minutes: 1));
      await tester.pump(const Duration(milliseconds: 200));
      expect(available, 1);
      expect(find.bySemanticsLabel('Resend code'), findsOneWidget);
    });
  });

  testWidgets('a press during the cooldown does nothing', (tester) async {
    var sends = 0;
    await tester.pumpWidget(
      _app(
        seconds: 30,
        onResend: () async {
          sends++;
        },
      ),
    );
    await tester.tap(find.byType(BeuiResendButton));
    await tester.pumpAndSettle();
    expect(sends, 0);
  });

  testWidgets(
    'a press when ready sends, announces Code sent, then cools again',
    (tester) async {
      final handle = tester.ensureSemantics();
      var sends = 0;
      await tester.pumpWidget(
        _app(
          startOnMount: false,
          onResend: () async {
            sends++;
          },
        ),
      );
      await tester.tap(find.byType(BeuiResendButton));
      await tester.pump();
      expect(sends, 1);
      // The send's future settles, then the phase reads Code sent for a beat.
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.bySemanticsLabel('Code sent'), findsOneWidget);
      // Once the beat is over the next cooldown has begun, so a press does
      // nothing.
      await tester.pump(const Duration(milliseconds: 1300));
      await tester.tap(find.byType(BeuiResendButton));
      await tester.pumpAndSettle();
      expect(sends, 1);
      await tester.pumpWidget(const SizedBox());
      handle.dispose();
    },
  );

  testWidgets('a failing send returns to Resend code', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      _app(
        startOnMount: false,
        onResend: () async => throw StateError('offline'),
      ),
    );
    await tester.tap(find.byType(BeuiResendButton));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Resend code'), findsOneWidget);
    handle.dispose();
  });

  testWidgets('disposing mid cooldown cancels the clock', (tester) async {
    await tester.pumpWidget(_app());
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 40));
    expect(tester.takeException(), isNull);
  });

  testWidgets('says it is unavailable while cooling, then announces', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    var now = DateTime(2026, 1, 1, 12);
    await withClock(Clock(() => now), () async {
      await tester.pumpWidget(_app());
      final button = find.semantics.byPredicate(
        (node) => node.flagsCollection.isButton,
      );
      Tristate enabled() => button.evaluate().single.flagsCollection.isEnabled;
      expect(enabled(), Tristate.isFalse);
      now = now.add(const Duration(minutes: 1));
      await tester.pump(const Duration(milliseconds: 200));
      await tester.pumpAndSettle();
      expect(enabled(), Tristate.isTrue);
      expect(
        find.semantics.byPredicate(
          (node) => node.flagsCollection.isLiveRegion && node.label.isNotEmpty,
        ),
        findsOne,
      );
    });
    handle.dispose();
  });
}
