import 'package:beui/src/motion/micro/like_button.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support.dart';

Widget _app({
  bool? liked,
  bool reduce = false,
  bool disabled = false,
  ValueChanged<bool>? onChanged,
}) => beuiTestApp(
  BeuiLikeButton(
    liked: liked,
    count: 128,
    disabled: disabled,
    onLikedChange: onChanged,
  ),
  reduce: reduce,
);

final _like = find.bySemanticsLabel('Like');

void main() {
  testWidgets('tap likes and reports the new state', (tester) async {
    final handle = tester.ensureSemantics();
    bool? reported;
    await tester.pumpWidget(_app(onChanged: (value) => reported = value));
    await tester.tap(find.byType(BeuiLikeButton));
    await tester.pumpAndSettle();
    expect(reported, isTrue);
    expect(
      tester.getSemantics(_like),
      isSemantics(isButton: true, hasToggledState: true, isToggled: true),
    );
    handle.dispose();
  });

  testWidgets('controlled state is not changed by the press alone', (
    tester,
  ) async {
    bool? reported;
    await tester.pumpWidget(
      _app(liked: false, onChanged: (value) => reported = value),
    );
    await tester.tap(find.byType(BeuiLikeButton));
    await tester.pumpAndSettle();
    expect(reported, isTrue);
    final handle = tester.ensureSemantics();
    expect(
      tester.getSemantics(_like),
      isSemantics(hasToggledState: true, isToggled: false),
    );
    handle.dispose();
  });

  testWidgets('disabled ignores taps', (tester) async {
    var calls = 0;
    await tester.pumpWidget(_app(disabled: true, onChanged: (_) => calls++));
    await tester.tap(find.byType(BeuiLikeButton), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(calls, 0);
  });

  testWidgets('Enter activates when focused', (tester) async {
    var calls = 0;
    await tester.pumpWidget(_app(onChanged: (_) => calls++));
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(calls, 1);
  });

  testWidgets('reduced motion changes state in a single frame', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(_app(reduce: true));
    await tester.tap(find.byType(BeuiLikeButton));
    await tester.pump();
    expect(
      tester.getSemantics(_like),
      isSemantics(hasToggledState: true, isToggled: true),
    );
    handle.dispose();
  });

  testWidgets('disposing mid animation does not throw', (tester) async {
    await tester.pumpWidget(_app());
    await tester.tap(find.byType(BeuiLikeButton));
    await tester.pump(const Duration(milliseconds: 60));
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
