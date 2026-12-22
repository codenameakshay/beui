import 'package:beui/beui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support.dart';

void main() {
  Widget app(String text, {bool reduce = false}) => beuiTestApp(
    BeuiTextMorph(text, style: const TextStyle(fontSize: 14)),
    reduce: reduce,
  );
  double x(WidgetTester tester, String char) =>
      tester.getTopLeft(find.text(char)).dx -
      tester.getTopLeft(find.byType(BeuiTextMorph)).dx;

  testWidgets('settles on the new string and width', (tester) async {
    await tester.pumpWidget(app('Copy'));
    expect(tester.getSize(find.byType(BeuiTextMorph)).width, 56);
    await tester.pumpWidget(app('Copied'));
    expect(find.text('y'), findsOneWidget); // still leaving
    await tester.pumpAndSettle();
    expect(find.text('y'), findsNothing);
    expect(x(tester, 'd'), closeTo(70, 0.5));
    expect(tester.getSize(find.byType(BeuiTextMorph)).width, closeTo(84, 0.5));
  });

  testWidgets('shared letters keep their element and glide', (tester) async {
    await tester.pumpWidget(app('ab'));
    final before = tester.element(find.text('b'));
    await tester.pumpWidget(app('xxab'));
    expect(tester.element(find.text('b')), same(before));
    await tester.pump(const Duration(milliseconds: 40));
    expect(x(tester, 'b'), inExclusiveRange(14, 42));
    await tester.pumpAndSettle();
    expect(x(tester, 'b'), closeTo(42, 0.5));
  });

  testWidgets('rapid changes leave no stray letters', (tester) async {
    await tester.pumpWidget(app('Follow'));
    for (final text in ['Following', 'Unfollow', '', 'Follow', 'Following']) {
      await tester.pumpWidget(app(text));
      await tester.pump(const Duration(milliseconds: 30));
    }
    await tester.pumpAndSettle();
    final letters = tester
        .widgetList<Text>(
          find.descendant(
            of: find.byType(BeuiTextMorph),
            matching: find.byType(Text),
          ),
        )
        .map((t) => t.data)
        .where((t) => t != '\u200B');
    expect(letters.join(), 'Following');
  });

  testWidgets('reduced motion fades in place', (tester) async {
    await tester.pumpWidget(app('ab', reduce: true));
    await tester.pumpWidget(app('xab', reduce: true));
    expect(x(tester, 'b'), 28);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('is one label to a screen reader', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(app('Copy'));
    expect(find.bySemanticsLabel('Copy'), findsOneWidget);
    expect(find.bySemanticsLabel('C'), findsNothing);
    handle.dispose();
  });

  testWidgets('disposing mid-morph is clean', (tester) async {
    await tester.pumpWidget(app('Copy'));
    await tester.pumpWidget(app('Copied'));
    await tester.pump(const Duration(milliseconds: 20));
    await tester.pumpWidget(const SizedBox());
    expect(tester.takeException(), isNull);
  });
}
