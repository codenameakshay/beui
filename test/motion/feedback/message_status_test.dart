// ignore_for_file: implementation_imports

import 'package:beui/src/motion/feedback/_feedback_button.dart';
import 'package:beui/src/motion/feedback/message_status.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support.dart';

Finder _label(String text) =>
    find.bySemanticsLabel(RegExp('^${RegExp.escape(text)}\$'));

void main() {
  testWidgets('names each state for assistive technology', (tester) async {
    final handle = tester.ensureSemantics();
    for (final entry in {
      BeuiMessageStatusValue.sending: 'Sending',
      BeuiMessageStatusValue.sent: 'Sent',
      BeuiMessageStatusValue.delivered: 'Delivered',
      BeuiMessageStatusValue.read: 'Read',
    }.entries) {
      await tester.pumpWidget(
        beuiTestApp(BeuiMessageStatus(status: entry.key)),
      );
      await tester.pump(const Duration(seconds: 3));
      expect(_label(entry.value), findsOneWidget);
    }
    handle.dispose();
  });

  testWidgets('shows the word beside the badges when asked', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      beuiTestApp(
        const BeuiMessageStatus(
          status: BeuiMessageStatusValue.delivered,
          showLabel: true,
        ),
      ),
    );
    await tester.pump(const Duration(seconds: 1));
    expect(_label('Delivered'), findsOneWidget);
    handle.dispose();
  });

  testWidgets('moving forward through the states animates without error', (
    tester,
  ) async {
    await tester.pumpWidget(
      beuiTestApp(
        const BeuiMessageStatus(status: BeuiMessageStatusValue.sending),
      ),
    );
    await tester.pump(const Duration(milliseconds: 500));
    for (final status in [
      BeuiMessageStatusValue.sent,
      BeuiMessageStatusValue.delivered,
      BeuiMessageStatusValue.read,
    ]) {
      await tester.pumpWidget(beuiTestApp(BeuiMessageStatus(status: status)));
      await tester.pump(const Duration(milliseconds: 150));
    }
    await tester.pump(const Duration(seconds: 1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('reduced motion sets the end state at once', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      beuiTestApp(
        const BeuiMessageStatus(status: BeuiMessageStatusValue.read),
        reduce: true,
      ),
    );
    expect(_label('Read'), findsOneWidget);
    expect(tester.hasRunningAnimations, isFalse);
    handle.dispose();
  });

  testWidgets('the ring track fades in while sending', (tester) async {
    await tester.pumpWidget(
      beuiTestApp(
        const BeuiMessageStatus(status: BeuiMessageStatusValue.sending),
      ),
    );
    // The track eases to 25% over 160ms, not all at once.
    expect(
      find.byWidgetPredicate(
        (w) => w is FeedbackAnimatedValue && w.value == 0.25,
      ),
      findsOneWidget,
    );
  });

  testWidgets('disposing mid animation is safe', (tester) async {
    await tester.pumpWidget(
      beuiTestApp(
        const BeuiMessageStatus(status: BeuiMessageStatusValue.sending),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpWidget(
      beuiTestApp(const BeuiMessageStatus(status: BeuiMessageStatusValue.read)),
    );
    await tester.pump(const Duration(milliseconds: 60));
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 2));
    expect(tester.takeException(), isNull);
  });
}
