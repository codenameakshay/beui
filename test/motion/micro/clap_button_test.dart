import 'package:beui/src/motion/micro/clap_button.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support.dart';

Widget _app({
  int defaultCount = 128,
  int maxClaps = 50,
  bool disabled = false,
  bool reduce = false,
  ValueChanged<int>? onCount,
}) => beuiTestApp(
  reduce: reduce,
  BeuiClapButton(
    defaultCount: defaultCount,
    maxClaps: maxClaps,
    disabled: disabled,
    onCountChange: onCount,
  ),
);

final _clap = find.bySemanticsLabel('Clap, 128 claps');

void main() {
  testWidgets('a tap claps and reports the new total', (tester) async {
    final handle = tester.ensureSemantics();
    int? reported;
    await tester.pumpWidget(_app(onCount: (value) => reported = value));
    await tester.tap(find.byType(BeuiClapButton));
    await tester.pumpAndSettle();
    expect(reported, 129);
    expect(find.bySemanticsLabel('Clap, 129 claps'), findsOneWidget);
    handle.dispose();
  });

  testWidgets('holding claps repeatedly and release stops it', (tester) async {
    final handle = tester.ensureSemantics();
    int? last;
    await tester.pumpWidget(_app(onCount: (value) => last = value));
    final gesture = await tester.startGesture(
      tester.getCenter(find.byType(BeuiClapButton)),
    );
    await tester.pump(const Duration(milliseconds: 800));
    final during = last!;
    expect(during, greaterThan(129));
    await gesture.up();
    await tester.pump(const Duration(milliseconds: 600));
    final after = last!;
    await tester.pump(const Duration(milliseconds: 600));
    expect(last, after);
    expect(after, lessThan(during + 6));
    handle.dispose();
  });

  testWidgets('at the cap the label says so and claps stop', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(_app(defaultCount: 0, maxClaps: 2));
    await tester.tap(find.byType(BeuiClapButton));
    await tester.pump();
    await tester.tap(find.byType(BeuiClapButton));
    await tester.pump();
    await tester.tap(find.byType(BeuiClapButton));
    await tester.pumpAndSettle();
    expect(
      find.bySemanticsLabel('Clap, 2 claps, limit reached'),
      findsOneWidget,
    );
    handle.dispose();
  });

  testWidgets('disabled ignores taps', (tester) async {
    var calls = 0;
    await tester.pumpWidget(_app(disabled: true, onCount: (_) => calls++));
    await tester.tap(find.byType(BeuiClapButton), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(calls, 0);
  });

  testWidgets('Enter claps when focused', (tester) async {
    var calls = 0;
    await tester.pumpWidget(_app(onCount: (_) => calls++));
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(calls, 1);
  });

  testWidgets('reduced motion shows the clap in one frame', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(_app(reduce: true));
    await tester.tap(find.byType(BeuiClapButton));
    await tester.pump();
    expect(find.bySemanticsLabel('Clap, 129 claps'), findsOneWidget);
    handle.dispose();
  });

  testWidgets('disposing mid hold stops every timer', (tester) async {
    await tester.pumpWidget(_app());
    await tester.startGesture(tester.getCenter(find.byType(BeuiClapButton)));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 2));
    expect(tester.takeException(), isNull);
    expect(_clap, findsNothing);
  });
}
