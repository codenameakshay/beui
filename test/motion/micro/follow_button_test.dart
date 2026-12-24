import 'package:beui/src/motion/micro/_micro_button.dart';
import 'package:beui/src/motion/micro/follow_button.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support.dart';

Widget _app({
  bool? following,
  bool reduce = false,
  bool disabled = false,
  String? name,
  ValueChanged<bool>? onChanged,
}) => beuiTestApp(
  BeuiFollowButton(
    following: following,
    name: name,
    disabled: disabled,
    onFollowingChange: onChanged,
  ),
  reduce: reduce,
);

void main() {
  testWidgets('follow plays spinner, then check, then Following', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    bool? reported;
    await tester.pumpWidget(_app(onChanged: (value) => reported = value));
    await tester.tap(find.byType(BeuiFollowButton));
    await tester.pump();
    expect(reported, isTrue);
    expect(find.byType(MicroSpinner), findsOneWidget);
    // The spinner's exit starts when the confirm beat begins, so step frames.
    await tester.pump(const Duration(milliseconds: 700));
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump(const Duration(milliseconds: 16));
    expect(find.byType(MicroSpinner), findsNothing);
    await tester.pump(const Duration(milliseconds: 500));
    expect(
      tester.getSemantics(find.bySemanticsLabel('Follow')),
      isSemantics(isButton: true, hasToggledState: true, isToggled: true),
    );
    handle.dispose();
  });

  testWidgets('reads Follow {name} when named', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(_app(name: 'Ada'));
    expect(find.bySemanticsLabel('Follow Ada'), findsOneWidget);
    handle.dispose();
  });

  testWidgets('disabled ignores taps', (tester) async {
    var calls = 0;
    await tester.pumpWidget(_app(disabled: true, onChanged: (_) => calls++));
    await tester.tap(find.byType(BeuiFollowButton), warnIfMissed: false);
    await tester.pump();
    expect(calls, 0);
  });

  testWidgets('Enter follows when focused', (tester) async {
    var calls = 0;
    await tester.pumpWidget(_app(onChanged: (_) => calls++));
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(calls, 1);
  });

  testWidgets('reduced motion skips the beats', (tester) async {
    await tester.pumpWidget(_app(reduce: true));
    await tester.tap(find.byType(BeuiFollowButton));
    await tester.pump();
    expect(find.byType(MicroSpinner), findsNothing);
  });

  testWidgets('disposing mid beat cancels its timers', (tester) async {
    await tester.pumpWidget(_app());
    await tester.tap(find.byType(BeuiFollowButton));
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 2));
    expect(tester.takeException(), isNull);
  });
}
