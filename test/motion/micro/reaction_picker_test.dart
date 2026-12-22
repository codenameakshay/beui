import 'package:beui/src/motion/micro/reaction_picker.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support.dart';

Widget _app({
  String? value,
  String? defaultValue,
  ValueChanged<String?>? onChanged,
}) => beuiTestApp(
  BeuiReactionPicker(
    value: value,
    defaultValue: defaultValue,
    onValueChange: onChanged,
    count: 3,
  ),
);

final _trigger = find.bySemanticsLabel('Add reaction');
final _tray = find.bySemanticsLabel('Reactions');

void main() {
  testWidgets('a tap opens the tray and a pick reports the reaction', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    String? reported = 'unset';
    await tester.pumpWidget(_app(onChanged: (value) => reported = value));
    await tester.tap(_trigger);
    await tester.pumpAndSettle();
    expect(_tray, findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Love'));
    await tester.pumpAndSettle();
    expect(reported, 'love');
    expect(_tray, findsNothing);
    handle.dispose();
  });

  testWidgets('picking the same reaction again takes it back', (tester) async {
    String? reported = 'unset';
    await tester.pumpWidget(
      _app(value: 'love', onChanged: (value) => reported = value),
    );
    await tester.tap(find.bySemanticsLabel('Reacted with Love'));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Love'));
    await tester.pumpAndSettle();
    expect(reported, isNull);
  });

  testWidgets('Escape closes the tray and a tap outside does too', (
    tester,
  ) async {
    await tester.pumpWidget(_app());
    await tester.tap(_trigger);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(_tray, findsNothing);

    await tester.tap(_trigger);
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(780, 580));
    await tester.pumpAndSettle();
    expect(_tray, findsNothing);
  });

  testWidgets('hovering the trigger opens the tray', (tester) async {
    await tester.pumpWidget(_app());
    final mouse = TestPointer(1, PointerDeviceKind.mouse);
    await tester.sendEventToBinding(mouse.hover(tester.getCenter(_trigger)));
    await tester.pumpAndSettle();
    expect(_tray, findsOneWidget);
    await tester.sendEventToBinding(mouse.hover(const Offset(800, 580)));
    await tester.pumpAndSettle();
  });

  testWidgets('a long press opens the tray', (tester) async {
    await tester.pumpWidget(_app());
    await tester.longPress(_trigger);
    await tester.pumpAndSettle();
    expect(_tray, findsOneWidget);
  });

  testWidgets('the tray stays inside the screen at the edge', (tester) async {
    await tester.pumpWidget(_app());
    await tester.tap(_trigger);
    await tester.pumpAndSettle();
    final rect = tester.getRect(_tray);
    expect(rect.left, greaterThanOrEqualTo(8));
    expect(rect.right, lessThanOrEqualTo(800 - 8));
    expect(rect.top, greaterThanOrEqualTo(0));
  });

  testWidgets('arrow keys move between reactions, and Enter or Space picks', (
    tester,
  ) async {
    for (final (key, arrows, expected) in [
      (LogicalKeyboardKey.enter, 1, 'love'),
      (LogicalKeyboardKey.space, 2, 'haha'),
    ]) {
      final picks = <String?>[];
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(_app(onChanged: picks.add));
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await tester.pumpAndSettle();
      for (var i = 0; i < arrows; i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
        await tester.pumpAndSettle();
      }
      expect(_tray, findsOneWidget, reason: 'still open while choosing');
      await tester.sendKeyEvent(key);
      await tester.pumpAndSettle();
      expect(picks, [expected]);
      expect(_tray, findsNothing);
    }
  });

  testWidgets('disposing mid flight does not throw', (tester) async {
    String? reported;
    await tester.pumpWidget(_app(onChanged: (value) => reported = value));
    await tester.tap(_trigger);
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Like'));
    await tester.pump(const Duration(milliseconds: 120));
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(reported, 'like');
  });

  testWidgets('a controlled picker can be empty, and stays where it is put', (
    tester,
  ) async {
    String? reported;
    await tester.pumpWidget(
      beuiTestApp(
        BeuiReactionPicker(
          controlled: true,
          count: 3,
          onValueChange: (value) => reported = value,
        ),
      ),
    );
    await tester.tap(_trigger);
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Love'));
    await tester.pumpAndSettle();
    expect(reported, 'love');
    expect(_trigger, findsOneWidget, reason: 'the parent kept it empty');
  });

  testWidgets('opening by keyboard moves into the built-in reactions', (
    tester,
  ) async {
    await tester.pumpWidget(_app());
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(_tray, findsOneWidget);
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      isNot('reaction trigger'),
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Reacted with Like'), findsOneWidget);
  });
}
