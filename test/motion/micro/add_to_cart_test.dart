import 'package:beui/src/motion/micro/add_to_cart.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support.dart';

Widget _app({
  int? quantity,
  int max = 99,
  bool disabled = false,
  bool reduce = false,
  ValueChanged<int>? onChanged,
}) => beuiTestApp(
  BeuiAddToCart(
    quantity: quantity,
    max: max,
    disabled: disabled,
    onQuantityChange: onChanged,
  ),
  reduce: reduce,
);

void main() {
  testWidgets('add opens the stepper and reports the quantity', (tester) async {
    int? reported;
    await tester.pumpWidget(_app(onChanged: (value) => reported = value));
    await tester.tap(find.bySemanticsLabel('Add to cart'));
    await tester.pumpAndSettle();
    expect(reported, 1);
    expect(find.bySemanticsLabel('Remove from cart'), findsOneWidget);
    expect(find.bySemanticsLabel('Add one'), findsOneWidget);
  });

  testWidgets('plus and minus step the quantity', (tester) async {
    final calls = <int>[];
    await tester.pumpWidget(_app(quantity: 2, onChanged: calls.add));
    await tester.tap(find.bySemanticsLabel('Add one'));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Remove one'));
    await tester.pumpAndSettle();
    expect(calls, [3, 1]);
  });

  testWidgets('plus stops at max', (tester) async {
    var calls = 0;
    await tester.pumpWidget(
      _app(quantity: 3, max: 3, onChanged: (_) => calls++),
    );
    await tester.tap(find.bySemanticsLabel('Add one'), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(calls, 0);
  });

  testWidgets('disabled ignores the add tap', (tester) async {
    var calls = 0;
    await tester.pumpWidget(_app(disabled: true, onChanged: (_) => calls++));
    await tester.tap(find.bySemanticsLabel('Add to cart'), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(calls, 0);
  });

  testWidgets('Enter adds when focused', (tester) async {
    var calls = 0;
    await tester.pumpWidget(_app(onChanged: (_) => calls++));
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(calls, 1);
  });

  testWidgets('reduced motion shows the stepper at once', (tester) async {
    await tester.pumpWidget(_app(reduce: true, quantity: 1));
    await tester.pump();
    expect(find.bySemanticsLabel('Remove from cart'), findsOneWidget);
  });

  testWidgets('disposing mid animation does not throw', (tester) async {
    await tester.pumpWidget(_app());
    await tester.tap(find.bySemanticsLabel('Add to cart'));
    await tester.pump(const Duration(milliseconds: 60));
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
