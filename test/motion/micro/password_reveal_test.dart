import 'package:beui/src/motion/micro/password_reveal.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support.dart';

Widget _app({
  TextEditingController? controller,
  bool? visible,
  bool disabled = false,
  bool reduce = false,
  ValueChanged<bool>? onVisible,
}) => beuiTestApp(
  reduce: reduce,
  width: 240,
  BeuiPasswordReveal(
    controller: controller,
    visible: visible,
    disabled: disabled,
    onVisibleChange: onVisible,
  ),
);

bool _obscured(WidgetTester tester) =>
    tester.widget<EditableText>(find.byType(EditableText)).obscureText;

final _eye = find.bySemanticsLabel('Show password');

void main() {
  testWidgets('starts masked and the eye shows the text', (tester) async {
    final handle = tester.ensureSemantics();
    bool? reported;
    await tester.pumpWidget(_app(onVisible: (value) => reported = value));
    expect(_obscured(tester), isTrue);
    await tester.tap(_eye);
    await tester.pumpAndSettle();
    expect(reported, isTrue);
    expect(_obscured(tester), isFalse);
    handle.dispose();
  });

  testWidgets('typing goes into the real field, with its controller', (
    tester,
  ) async {
    final text = TextEditingController();
    addTearDown(text.dispose);
    await tester.pumpWidget(_app(controller: text));
    await tester.enterText(find.byType(EditableText), 'hunter2');
    await tester.pump();
    expect(text.text, 'hunter2');
    expect(
      tester.widget<EditableText>(find.byType(EditableText)).autofillHints,
      contains('password'),
    );
  });

  testWidgets('controlled visibility follows the parent', (tester) async {
    await tester.pumpWidget(_app(visible: false));
    expect(_obscured(tester), isTrue);
    await tester.pumpWidget(_app(visible: true));
    await tester.pump();
    expect(_obscured(tester), isFalse);
  });

  testWidgets('disabled ignores the eye', (tester) async {
    var calls = 0;
    await tester.pumpWidget(_app(disabled: true, onVisible: (_) => calls++));
    await tester.tap(_eye, warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(calls, 0);
  });

  testWidgets('reduced motion switches in one frame', (tester) async {
    await tester.pumpWidget(_app(reduce: true));
    await tester.tap(_eye);
    await tester.pump();
    expect(_obscured(tester), isFalse);
  });

  testWidgets('disposing mid reveal does not throw', (tester) async {
    final text = TextEditingController(text: 'hunter2');
    addTearDown(text.dispose);
    await tester.pumpWidget(_app(controller: text));
    await tester.tap(_eye);
    await tester.pump(const Duration(milliseconds: 60));
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
