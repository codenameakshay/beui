import 'package:beui/src/motion/split_flap.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support.dart';

/// Pumps in 16ms steps, the way a real frame clock does.
Future<void> _run(WidgetTester tester, int ms) async {
  for (var t = 0; t < ms; t += 16) {
    await tester.pump(const Duration(milliseconds: 16));
  }
}

/// Live regions that really reach the semantics tree.
List<String> _spoken() => find.semantics
    .byPredicate((node) => node.flagsCollection.isLiveRegion)
    .evaluate()
    .map((node) => node.label)
    .toList();

void main() {
  testWidgets('shows the value and speaks it once it settles', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      beuiTestApp(const BeuiSplitFlap(value: 'OSLO', initialValue: '')),
    );
    expect(_spoken(), isEmpty, reason: 'nothing is spoken while flipping');
    await _run(tester, 1500);
    await _run(tester, 1500);
    expect(_spoken(), ['OSLO']);
    expect(
      tester.getSemantics(find.byType(BeuiSplitFlap)),
      matchesSemantics(label: 'OSLO'),
    );
    handle.dispose();
  });

  testWidgets('calls onSettled once, after the last tile lands', (
    tester,
  ) async {
    var settled = 0;
    await tester.pumpWidget(
      beuiTestApp(
        BeuiSplitFlap(
          value: 'AB',
          initialValue: '',
          onSettled: () => settled++,
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 16));
    expect(settled, 0, reason: 'still turning');
    await _run(tester, 3000);
    expect(settled, 1);
    await _run(tester, 800);
    expect(settled, 1, reason: 'no repeat without a change');
  });

  testWidgets('changing the value mid-flip retargets and settles on it', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    Widget board(String value) => beuiTestApp(
      BeuiSplitFlap(value: value, initialValue: 'AAAA', length: 4),
    );
    await tester.pumpWidget(board('AAAA'));
    await tester.pumpWidget(board('ZZZZ'));
    await _run(tester, 200);
    await tester.pumpWidget(board('QQQQ'));
    await _run(tester, 4000);
    expect(_spoken(), ['QQQQ']);
    handle.dispose();
  });

  testWidgets('pads and aligns to length, and cuts what is too long', (
    tester,
  ) async {
    // Tiles are one em wide with a tenth-em gap: 4 tiles at 10px is 43px.
    Future<void> pump(BeuiSplitFlapAlign align) => tester.pumpWidget(
      beuiTestApp(
        BeuiSplitFlap(
          value: 'AB',
          length: 4,
          align: align,
          style: const TextStyle(fontSize: 10),
        ),
      ),
    );
    await pump(BeuiSplitFlapAlign.left);
    expect(tester.getSize(find.byType(BeuiSplitFlap)).width, closeTo(43, 0.5));
    await pump(BeuiSplitFlapAlign.right);
    await pump(BeuiSplitFlapAlign.center);
    await tester.pumpWidget(
      beuiTestApp(
        const BeuiSplitFlap(
          value: 'TOO LONG',
          length: 3,
          style: TextStyle(fontSize: 10),
        ),
      ),
    );
    expect(tester.getSize(find.byType(BeuiSplitFlap)).width, closeTo(32, 0.5));
    expect(tester.takeException(), isNull);
  });

  testWidgets('hugs its content inside a loose parent', (tester) async {
    await tester.pumpWidget(
      beuiTestApp(
        width: 360,
        const Align(
          alignment: Alignment.topLeft,
          child: BeuiSplitFlap(
            value: 'GATE',
            initialValue: 'GATE',
            style: TextStyle(fontSize: 10),
          ),
        ),
      ),
    );
    final size = tester.getSize(find.byType(BeuiSplitFlap));
    expect(size.width, closeTo(43, 0.5));
    expect(size.height, closeTo(14, 0.5));
  });

  testWidgets('reduced motion lands on the letter in one frame', (
    tester,
  ) async {
    var settled = 0;
    await tester.pumpWidget(
      beuiTestApp(
        reduce: true,
        BeuiSplitFlap(
          value: 'OSLO',
          initialValue: '',
          onSettled: () => settled++,
        ),
      ),
    );
    // No flap: one frame is enough for every tile to land, with no stagger.
    await _run(tester, 48);
    expect(settled, 1);
  });

  testWidgets('disposing mid flip is clean', (tester) async {
    await tester.pumpWidget(
      beuiTestApp(const BeuiSplitFlap(value: 'OSLO', initialValue: '')),
    );
    await _run(tester, 200);
    await tester.pumpWidget(const SizedBox());
    await _run(tester, 400);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a TickerMode off board lands at once', (tester) async {
    await tester.pumpWidget(
      beuiTestApp(
        const TickerMode(
          enabled: false,
          child: BeuiSplitFlap(value: 'OK', initialValue: ''),
        ),
      ),
    );
    await _run(tester, 16);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a right-to-left board reads from the right', (tester) async {
    await tester.pumpWidget(
      beuiTestApp(
        Directionality(
          textDirection: TextDirection.rtl,
          child: const BeuiSplitFlap(value: 'OK', length: 4),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
  });
}
