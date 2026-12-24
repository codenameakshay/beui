// ignore_for_file: implementation_imports

import 'package:beui/src/motion/feedback/_feedback_button.dart';
import 'package:beui/src/motion/feedback/status_icon.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support.dart';

Finder _label(String text) =>
    find.bySemanticsLabel(RegExp('^${RegExp.escape(text)}\$'));

void main() {
  testWidgets('names each state for assistive technology', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      beuiTestApp(const BeuiStatusIcon(status: BeuiStatusIconStatus.syncing)),
    );
    expect(_label('Syncing'), findsOneWidget);
    await tester.pumpWidget(
      beuiTestApp(const BeuiStatusIcon(status: BeuiStatusIconStatus.warning)),
    );
    await tester.pump(const Duration(seconds: 1));
    expect(_label('Needs attention'), findsOneWidget);
    handle.dispose();
  });

  testWidgets('decorative icons are hidden from assistive technology', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      beuiTestApp(
        const BeuiStatusIcon(
          status: BeuiStatusIconStatus.syncing,
          decorative: true,
        ),
      ),
    );
    expect(_label('Syncing'), findsNothing);
    handle.dispose();
  });

  testWidgets('the spin stops once the work settles', (tester) async {
    await tester.pumpWidget(
      beuiTestApp(const BeuiStatusIcon(status: BeuiStatusIconStatus.syncing)),
    );
    await tester.pump(const Duration(seconds: 1));
    expect(tester.hasRunningAnimations, isTrue);

    await tester.pumpWidget(
      beuiTestApp(const BeuiStatusIcon(status: BeuiStatusIconStatus.success)),
    );
    // The coast and the close are a second at most; step through real frames.
    await pumpFrames(tester, 100);
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('reduced motion keeps a static arc while syncing', (
    tester,
  ) async {
    await tester.pumpWidget(
      beuiTestApp(
        const BeuiStatusIcon(status: BeuiStatusIconStatus.syncing),
        reduce: true,
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('colour eases over 200ms when the state changes', (tester) async {
    await tester.pumpWidget(
      beuiTestApp(const BeuiStatusIcon(status: BeuiStatusIconStatus.success)),
    );
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpWidget(
      beuiTestApp(const BeuiStatusIcon(status: BeuiStatusIconStatus.idle)),
    );
    // The idle ring is the first stroke; compare its colour as it eases.
    Color ring() => tester
        .widget<FeedbackStrokes>(find.byType(FeedbackStrokes).first)
        .color;
    await tester.pump(const Duration(milliseconds: 40));
    final early = ring();
    await pumpFrames(tester, 30);
    final settled = ring();
    expect((
      early.r,
      early.g,
      early.b,
    ), isNot((settled.r, settled.g, settled.b)));
  });

  testWidgets('disposing mid spin releases the ticker', (tester) async {
    await tester.pumpWidget(
      beuiTestApp(const BeuiStatusIcon(status: BeuiStatusIconStatus.syncing)),
    );
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
    expect(tester.takeException(), isNull);
  });
}
