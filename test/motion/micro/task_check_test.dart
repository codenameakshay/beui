import 'package:beui/src/motion/micro/task_check.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support.dart';

Widget _app({
  bool? checked,
  bool disabled = false,
  bool reduce = false,
  ValueChanged<bool>? onChanged,
}) => beuiTestApp(
  reduce: reduce,
  BeuiTaskCheck(
    checked: checked,
    disabled: disabled,
    onCheckedChange: onChanged,
    child: const Text('Ship the update'),
  ),
);

final _task = find.bySemanticsLabel('Ship the update');

void main() {
  testWidgets('a tap checks the task and reports it', (tester) async {
    final handle = tester.ensureSemantics();
    bool? reported;
    await tester.pumpWidget(_app(onChanged: (value) => reported = value));
    await tester.tap(find.text('Ship the update'));
    await tester.pumpAndSettle();
    expect(reported, isTrue);
    expect(
      tester.getSemantics(_task),
      isSemantics(hasCheckedState: true, isChecked: true),
    );
    handle.dispose();
  });

  testWidgets('controlled state is not changed by the tap alone', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    bool? reported;
    await tester.pumpWidget(
      _app(checked: false, onChanged: (value) => reported = value),
    );
    await tester.tap(find.text('Ship the update'));
    await tester.pumpAndSettle();
    expect(reported, isTrue);
    expect(
      tester.getSemantics(_task),
      isSemantics(hasCheckedState: true, isChecked: false),
    );
    handle.dispose();
  });

  testWidgets('disabled ignores taps', (tester) async {
    var calls = 0;
    await tester.pumpWidget(_app(disabled: true, onChanged: (_) => calls++));
    await tester.tap(find.text('Ship the update'), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(calls, 0);
  });

  testWidgets('Space toggles when focused', (tester) async {
    bool? reported;
    await tester.pumpWidget(_app(onChanged: (value) => reported = value));
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pumpAndSettle();
    expect(reported, isTrue);
  });

  testWidgets('reduced motion checks in a single frame', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(_app(reduce: true));
    await tester.tap(find.text('Ship the update'));
    await tester.pump();
    expect(
      tester.getSemantics(_task),
      isSemantics(hasCheckedState: true, isChecked: true),
    );
    handle.dispose();
  });

  testWidgets('disposing mid strike does not throw', (tester) async {
    await tester.pumpWidget(_app());
    await tester.tap(find.text('Ship the update'));
    await tester.pump(const Duration(milliseconds: 230));
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
