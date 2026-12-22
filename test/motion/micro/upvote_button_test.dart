import 'package:beui/src/motion/micro/upvote_button.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support.dart';

Widget _app({
  bool? voted,
  bool reduce = false,
  bool disabled = false,
  UpvoteButtonOrientation orientation = UpvoteButtonOrientation.vertical,
  ValueChanged<bool>? onChanged,
}) => beuiTestApp(
  BeuiUpvoteButton(
    voted: voted,
    count: 482,
    disabled: disabled,
    orientation: orientation,
    onVotedChange: onChanged,
  ),
  reduce: reduce,
);

final _upvote = find.bySemanticsLabel('Upvote');

void main() {
  testWidgets('tap votes and reports; the +1 replays per vote', (tester) async {
    final handle = tester.ensureSemantics();
    bool? reported;
    await tester.pumpWidget(_app(onChanged: (value) => reported = value));
    await tester.tap(find.byType(BeuiUpvoteButton));
    await tester.pump(const Duration(milliseconds: 100));
    expect(reported, isTrue);
    expect(find.text('+1'), findsOneWidget);
    expect(
      tester.getSemantics(_upvote),
      isSemantics(isButton: true, hasToggledState: true, isToggled: true),
    );
    await tester.pumpAndSettle();
    expect(find.text('+1'), findsNothing);
    handle.dispose();
  });

  testWidgets('taking the vote back does not float a +1', (tester) async {
    await tester.pumpWidget(_app(voted: true, onChanged: (_) {}));
    await tester.tap(find.byType(BeuiUpvoteButton));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('+1'), findsNothing);
    await tester.pumpAndSettle();
  });

  testWidgets('horizontal orientation lays the count beside the arrow', (
    tester,
  ) async {
    await tester.pumpWidget(
      _app(orientation: UpvoteButtonOrientation.horizontal),
    );
    await tester.pumpAndSettle();
    expect(find.byType(Row), findsWidgets);
  });

  testWidgets('disabled ignores taps', (tester) async {
    var calls = 0;
    await tester.pumpWidget(_app(disabled: true, onChanged: (_) => calls++));
    await tester.tap(find.byType(BeuiUpvoteButton), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(calls, 0);
  });

  testWidgets('Enter votes when focused', (tester) async {
    var calls = 0;
    await tester.pumpWidget(_app(onChanged: (_) => calls++));
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(calls, 1);
  });

  testWidgets('reduced motion shows no +1 and changes state at once', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(_app(reduce: true));
    await tester.tap(find.byType(BeuiUpvoteButton));
    await tester.pump();
    expect(find.text('+1'), findsNothing);
    expect(
      tester.getSemantics(_upvote),
      isSemantics(hasToggledState: true, isToggled: true),
    );
    handle.dispose();
  });

  testWidgets('disposing mid animation does not throw', (tester) async {
    await tester.pumpWidget(_app());
    await tester.tap(find.byType(BeuiUpvoteButton));
    await tester.pump(const Duration(milliseconds: 120));
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
