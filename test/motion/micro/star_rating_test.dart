import 'package:beui/src/motion/micro/star_rating.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support.dart';

Widget _app({
  int? value,
  int max = 5,
  bool readOnly = false,
  bool disabled = false,
  bool reduce = false,
  ValueChanged<int>? onChanged,
}) => beuiTestApp(
  BeuiStarRating(
    value: value,
    max: max,
    readOnly: readOnly,
    disabled: disabled,
    onValueChange: onChanged,
  ),
  reduce: reduce,
);

void main() {
  testWidgets('tapping a star reports the rating', (tester) async {
    int? reported;
    await tester.pumpWidget(_app(onChanged: (value) => reported = value));
    await tester.tap(find.bySemanticsLabel('3 of 5 stars'));
    await tester.pumpAndSettle();
    expect(reported, 3);
  });

  testWidgets('stars form a radio group with one checked', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(_app(value: 2));
    expect(
      tester.getSemantics(find.bySemanticsLabel('2 of 5 stars')),
      isSemantics(
        isInMutuallyExclusiveGroup: true,
        hasCheckedState: true,
        isChecked: true,
      ),
    );
    expect(
      tester.getSemantics(find.bySemanticsLabel('4 of 5 stars')),
      isSemantics(
        isInMutuallyExclusiveGroup: true,
        hasCheckedState: true,
        isChecked: false,
      ),
    );
    handle.dispose();
  });

  testWidgets('arrow keys move focus and set the rating', (tester) async {
    final calls = <int>[];
    await tester.pumpWidget(_app(onChanged: calls.add));
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    expect(calls, [2]);
  });

  testWidgets('Home and End jump to the ends', (tester) async {
    final calls = <int>[];
    await tester.pumpWidget(_app(value: 3, onChanged: calls.add));
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.end);
    await tester.pumpAndSettle();
    expect(calls.last, 5);
  });

  testWidgets('read-only and disabled stars ignore taps', (tester) async {
    var calls = 0;
    await tester.pumpWidget(_app(readOnly: true, onChanged: (_) => calls++));
    await tester.tap(
      find.bySemanticsLabel('3 of 5 stars'),
      warnIfMissed: false,
    );
    await tester.pumpAndSettle();
    await tester.pumpWidget(_app(disabled: true, onChanged: (_) => calls++));
    await tester.tap(
      find.bySemanticsLabel('3 of 5 stars'),
      warnIfMissed: false,
    );
    await tester.pumpAndSettle();
    expect(calls, 0);
  });

  testWidgets('reduced motion sets the rating in one frame', (tester) async {
    int? reported;
    await tester.pumpWidget(
      _app(reduce: true, onChanged: (value) => reported = value),
    );
    await tester.tap(find.bySemanticsLabel('4 of 5 stars'));
    await tester.pump();
    expect(reported, 4);
  });

  testWidgets('disposing mid wave does not throw', (tester) async {
    await tester.pumpWidget(_app(value: 1));
    await tester.tap(find.bySemanticsLabel('5 of 5 stars'));
    await tester.pump(const Duration(milliseconds: 90));
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
