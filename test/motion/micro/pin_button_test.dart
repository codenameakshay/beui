import 'package:beui/src/motion/micro/pin_button.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support.dart';

Widget _app({
  bool? pinned,
  String? name,
  bool showLabel = true,
  bool disabled = false,
  bool reduce = false,
  ValueChanged<bool>? onChanged,
}) => beuiTestApp(
  reduce: reduce,
  BeuiPinButton(
    pinned: pinned,
    showLabel: showLabel,
    name: name,
    disabled: disabled,
    onPinnedChange: onChanged,
  ),
);

final _pin = find.bySemanticsLabel('Pin');

void main() {
  testWidgets('a tap pins and reports the new state', (tester) async {
    final handle = tester.ensureSemantics();
    bool? reported;
    await tester.pumpWidget(_app(onChanged: (value) => reported = value));
    await tester.tap(_pin);
    await tester.pumpAndSettle();
    expect(reported, isTrue);
    expect(
      tester.getSemantics(_pin),
      isSemantics(isButton: true, hasToggledState: true, isToggled: true),
    );
    handle.dispose();
  });

  testWidgets('icon only names the item in its label', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(_app(name: 'Roadmap', showLabel: false));
    expect(find.bySemanticsLabel('Pin Roadmap'), findsOneWidget);
    handle.dispose();
  });

  testWidgets('controlled state is not changed by the tap alone', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    bool? reported;
    await tester.pumpWidget(
      _app(pinned: false, onChanged: (value) => reported = value),
    );
    await tester.tap(_pin);
    await tester.pumpAndSettle();
    expect(reported, isTrue);
    expect(
      tester.getSemantics(_pin),
      isSemantics(hasToggledState: true, isToggled: false),
    );
    handle.dispose();
  });

  testWidgets('disabled ignores taps', (tester) async {
    var calls = 0;
    await tester.pumpWidget(_app(disabled: true, onChanged: (_) => calls++));
    await tester.tap(_pin, warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(calls, 0);
  });

  testWidgets('Enter toggles when focused', (tester) async {
    bool? reported;
    await tester.pumpWidget(_app(onChanged: (value) => reported = value));
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(reported, isTrue);
  });

  testWidgets('reduced motion sets the state in one frame', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(_app(reduce: true));
    await tester.tap(_pin);
    await tester.pump();
    expect(
      tester.getSemantics(_pin),
      isSemantics(hasToggledState: true, isToggled: true),
    );
    handle.dispose();
  });

  testWidgets('disposing mid pin does not throw', (tester) async {
    await tester.pumpWidget(_app());
    await tester.tap(_pin);
    await tester.pump(const Duration(milliseconds: 90));
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 2));
    expect(tester.takeException(), isNull);
  });
}
