// Regressions found by using the menu and its submenus end to end.
import 'dart:ui' show Tristate;

import 'package:beui/beui.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _app(Widget child) => MaterialApp(
  theme: ThemeData(extensions: [BeuiColors.light()]),
  home: Scaffold(body: Center(child: child)),
);

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 25; i++) {
    await tester.pump(const Duration(milliseconds: 16));
  }
}

Future<void> _press(WidgetTester tester, LogicalKeyboardKey key) async {
  await tester.sendKeyEvent(key);
  await _settle(tester);
}

Future<void> _openByKeyboard(WidgetTester tester) async {
  await _press(tester, LogicalKeyboardKey.tab);
  await _press(tester, LogicalKeyboardKey.enter);
}

Widget _menu({List<String>? picked}) => BeuiDropdownMenu(
  trigger: const Text('Open'),
  items: [
    BeuiDropdownItem(
      label: 'Copy',
      shortcut: '⌘C',
      onSelect: () => picked?.add('Copy'),
    ),
    BeuiDropdownSubMenu(
      label: 'Share',
      items: [
        BeuiDropdownItem(label: 'Mail', onSelect: () => picked?.add('Mail')),
      ],
    ),
    const BeuiDropdownSubMenu(
      label: 'More',
      items: [BeuiDropdownItem(label: 'Other')],
    ),
    const BeuiDropdownItem(label: 'Last'),
  ],
);

void main() {
  testWidgets('a pick in a submenu closes the whole menu', (tester) async {
    final picked = <String>[];
    await tester.pumpWidget(_app(_menu(picked: picked)));
    await _openByKeyboard(tester);
    await _press(tester, LogicalKeyboardKey.arrowDown);
    await _press(tester, LogicalKeyboardKey.arrowRight);
    expect(find.text('Mail'), findsOneWidget);
    await _press(tester, LogicalKeyboardKey.enter);
    expect(picked, ['Mail']);
    expect(find.text('Mail'), findsNothing);
    expect(find.text('Copy'), findsNothing);
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'BeuiDropdownMenu trigger',
    );
  });

  testWidgets('hover opens only the submenu the pointer rests on', (
    tester,
  ) async {
    await tester.pumpWidget(_app(_menu()));
    await tester.tap(find.text('Open'));
    await _settle(tester);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    await mouse.moveTo(tester.getCenter(find.text('Share')));
    await tester.pump(const Duration(milliseconds: 30));
    await mouse.moveTo(tester.getCenter(find.text('More')));
    await _settle(tester);
    expect(find.text('Mail'), findsNothing);
    expect(find.text('Other'), findsOneWidget);
    // The keyboard moving on closes it.
    await _press(tester, LogicalKeyboardKey.arrowDown);
    expect(find.text('Other'), findsNothing);
    // Only passing over a row opens nothing.
    await mouse.moveTo(tester.getCenter(find.text('Share')));
    await tester.pump(const Duration(milliseconds: 30));
    await mouse.moveTo(const Offset(5, 5));
    await _settle(tester);
    expect(find.text('Mail'), findsNothing);
  });

  testWidgets('keys scroll the row they land on into view', (tester) async {
    await tester.pumpWidget(
      _app(
        BeuiDropdownMenu(
          trigger: const Text('Open'),
          items: [
            for (var i = 0; i < 60; i++) BeuiDropdownItem(label: 'Row $i'),
          ],
        ),
      ),
    );
    await _openByKeyboard(tester);
    await _press(tester, LogicalKeyboardKey.end);
    expect(tester.getRect(find.text('Row 59')).bottom, lessThan(600));
    await _press(tester, LogicalKeyboardKey.home);
    expect(tester.getRect(find.text('Row 0')).top, greaterThan(300));
  });

  testWidgets('holding Enter opens the menu and picks nothing', (tester) async {
    final picked = <String>[];
    await tester.pumpWidget(_app(_menu(picked: picked)));
    await _press(tester, LogicalKeyboardKey.tab);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.enter);
    await _settle(tester);
    await tester.sendKeyRepeatEvent(LogicalKeyboardKey.enter);
    await _settle(tester);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.enter);
    expect(picked, isEmpty);
    expect(find.text('Copy'), findsOneWidget);
  });

  testWidgets('names are said once, and the trigger says it is open', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(_app(_menu()));
    await _openByKeyboard(tester);
    final trigger = tester.getSemantics(find.text('Open')).getSemanticsData();
    expect(trigger.flagsCollection.isButton, isTrue);
    expect(trigger.flagsCollection.isExpanded, Tristate.isTrue);
    expect(tester.getSemantics(find.text('Copy')).label, 'Copy');
    expect(
      tester
          .getSemantics(find.text('Share'))
          .getSemanticsData()
          .flagsCollection
          .isExpanded,
      Tristate.isFalse,
    );
    handle.dispose();
  });
}
