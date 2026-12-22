import 'package:beui/beui.dart';
import 'package:beui/src/motion/_focus_ring.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support.dart';

Future<void> _run(WidgetTester tester, int ms) async {
  for (var t = 0; t < ms; t += 16) {
    await tester.pump(const Duration(milliseconds: 16));
  }
}

bool _spoken(Pattern text) =>
    find.semantics.byLabel(text).evaluate().isNotEmpty;

Widget _meter({
  int messages = 84000,
  VoidCallback? onCompact,
  bool compacting = false,
  BeuiContextMeterSide side = BeuiContextMeterSide.top,
  BeuiContextMeterAlign align = BeuiContextMeterAlign.start,
}) => BeuiContextMeter(
  limit: 200000,
  onCompact: onCompact,
  compacting: compacting,
  side: side,
  align: align,
  segments: [
    const BeuiContextSegment(id: 'system', label: 'System', tokens: 6000),
    BeuiContextSegment(id: 'messages', label: 'Messages', tokens: messages),
  ],
);

const _hide = 'Hide context breakdown';

void main() {
  testWidgets('the pill says how full the window is', (tester) async {
    await tester.pumpWidget(beuiTestApp(_meter()));
    expect(find.text('45%'), findsOneWidget);
    expect(_spoken('Context window: 45% used, 90k of 200k tokens'), isTrue);
    expect(find.text('Messages'), findsNothing);
    expect(tester.getSize(find.byType(BeuiContextMeter)).height, 32);
  });

  testWidgets('a tap grows the pill into the panel, from its corner', (
    tester,
  ) async {
    await tester.pumpWidget(beuiTestApp(_meter()));
    final pill = tester.getRect(find.byType(BeuiContextMeter));
    await tester.tap(find.byType(BeuiContextMeter));
    await _run(tester, 1200);
    final panel = tester.getRect(
      find.descendant(
        of: find.byType(CompositedTransformFollower),
        matching: find.byType(TapRegion),
      ),
    );
    expect(panel.width, 288);
    expect(panel.left, moreOrLessEquals(pill.left, epsilon: 0.1));
    expect(panel.bottom, moreOrLessEquals(pill.bottom, epsilon: 0.1));
    expect(find.text('90k'), findsOneWidget);
    expect(find.text('110k'), findsOneWidget);
    expect(find.text('55%'), findsOneWidget);
    // The page around it did not move.
    expect(tester.getRect(find.byType(BeuiContextMeter)), pill);
  });

  testWidgets('it can grow down from its right edge', (tester) async {
    await tester.pumpWidget(
      beuiTestApp(
        _meter(
          side: BeuiContextMeterSide.bottom,
          align: BeuiContextMeterAlign.end,
        ),
      ),
    );
    final pill = tester.getRect(find.byType(BeuiContextMeter));
    await tester.tap(find.byType(BeuiContextMeter));
    await _run(tester, 1200);
    final panel = tester.getRect(
      find.descendant(
        of: find.byType(CompositedTransformFollower),
        matching: find.byType(TapRegion),
      ),
    );
    expect(panel.right, moreOrLessEquals(pill.right, epsilon: 0.1));
    expect(panel.top, moreOrLessEquals(pill.top, epsilon: 0.1));
  });

  testWidgets('pressing outside folds it back and brings the pill back', (
    tester,
  ) async {
    await tester.pumpWidget(beuiTestApp(_meter()));
    await tester.tap(find.byType(BeuiContextMeter));
    await _run(tester, 1000);
    expect(_spoken(_hide), isTrue);
    await tester.tapAt(const Offset(5, 5));
    await _run(tester, 100);
    // Still folding: the panel is drawn, but only the pill answers.
    expect(find.text('Messages'), findsOneWidget);
    expect(_spoken(_hide), isFalse);
    expect(_spoken(RegExp('^Context window')), isTrue);
    await _run(tester, 1500);
    expect(find.text('Messages'), findsNothing);
    expect(find.text('45%'), findsOneWidget);
  });

  testWidgets('the keyboard opens it at once, moves focus in and out', (
    tester,
  ) async {
    await tester.pumpWidget(beuiTestApp(_meter(onCompact: () {})));
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await _run(tester, 64);
    expect(find.text('90k'), findsOneWidget);
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'context meter header',
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await _run(tester, 48);
    expect(find.text('Messages'), findsNothing);
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'context meter pill',
    );
    expect(
      tester.widget<BeuiFocusRing>(find.byType(BeuiFocusRing).first).focused,
      isTrue,
    );
  });

  testWidgets('Tab reaches Compact, and busy blocks it', (tester) async {
    var compacted = 0;
    Widget app({bool busy = false}) =>
        beuiTestApp(_meter(onCompact: () => compacted++, compacting: busy));
    await tester.pumpWidget(app());
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await _run(tester, 64);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(compacted, 1);
    await tester.pumpWidget(app(busy: true));
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(compacted, 1);
    expect(_spoken('Compacting'), isTrue);
  });

  testWidgets('it warns near the limit and says so once', (tester) async {
    await tester.pumpWidget(beuiTestApp(_meter()));
    await tester.tap(find.byType(BeuiContextMeter));
    await _run(tester, 1000);
    await tester.pumpWidget(beuiTestApp(_meter(messages: 166000)));
    await _run(tester, 1000);
    expect(
      find.text('Nearing the limit. Compact to free up space.'),
      findsOneWidget,
    );
    expect(_spoken('Context window 86% full'), isTrue);
    await tester.pumpWidget(beuiTestApp(_meter(messages: 190000)));
    await _run(tester, 1000);
    expect(
      find.text('Almost full. Older messages may be dropped.'),
      findsOneWidget,
    );
    expect(_spoken('Context window 98% full'), isTrue);
    await tester.pumpWidget(beuiTestApp(_meter(messages: 9000)));
    await _run(tester, 1000);
    expect(_spoken(RegExp(r'^Context window \d+% full')), isFalse);
  });

  testWidgets('reduced motion shows the whole panel at once', (tester) async {
    await tester.pumpWidget(beuiTestApp(_meter(), reduce: true));
    await tester.tap(find.byType(BeuiContextMeter));
    await _run(tester, 48);
    expect(find.text('90k'), findsOneWidget);
    expect(maxBlurSigma(tester), 0);
    await tester.tapAt(const Offset(5, 5));
    await _run(tester, 32);
    expect(find.text('Messages'), findsNothing);
  });

  testWidgets('it can go away mid-morph', (tester) async {
    await tester.pumpWidget(beuiTestApp(_meter()));
    await tester.tap(find.byType(BeuiContextMeter));
    await _run(tester, 80);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('a zero limit reads as empty', (tester) async {
    await tester.pumpWidget(
      beuiTestApp(
        const BeuiContextMeter(
          limit: 0,
          segments: [BeuiContextSegment(id: 'a', label: 'A', tokens: 5)],
        ),
      ),
    );
    expect(find.text('0%'), findsOneWidget);
  });
}
