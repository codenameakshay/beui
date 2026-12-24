// Regressions found in the select, the morph select, the context menu and the
// command palette: long lists, large text, and what a screen reader hears.
import 'dart:ui' show Tristate;

import 'package:beui/beui.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _app(Widget child, {double textScale = 1}) => MaterialApp(
  theme: ThemeData(extensions: [BeuiColors.light()]),
  builder: (context, child) => MediaQuery(
    data: MediaQuery.of(
      context,
    ).copyWith(textScaler: TextScaler.linear(textScale)),
    child: child!,
  ),
  home: Scaffold(
    body: Center(child: SizedBox(width: 280, child: child)),
  ),
);

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 45; i++) {
    await tester.pump(const Duration(milliseconds: 16));
  }
}

Future<void> _press(WidgetTester tester, LogicalKeyboardKey key) async {
  await tester.sendKeyEvent(key);
  await _settle(tester);
}

List<BeuiSelectOption> _options(int count) => [
  for (var i = 0; i < count; i++)
    BeuiSelectOption(value: '$i', label: 'Item $i'),
];

void _expectWhole(WidgetTester tester, Finder text) {
  final box = tester.renderObject<RenderParagraph>(text);
  expect(
    box.size.height,
    greaterThanOrEqualTo(box.getMaxIntrinsicHeight(double.infinity)),
  );
}

List<String> _focused() => find.semantics
    .byPredicate(
      (node) =>
          !node.isMergedIntoParent &&
          node.getSemanticsData().flagsCollection.isFocused == Tristate.isTrue,
    )
    .evaluate()
    .map((node) => node.label)
    .toList();

Widget _contextMenu({int rows = 2, VoidCallback? onTap}) => BeuiContextMenu(
  items: [
    for (var i = 0; i < rows; i++)
      BeuiContextMenuItem(label: 'Row $i', shortcut: '⌘$i'),
  ],
  child: GestureDetector(
    onTap: onTap,
    child: const SizedBox(height: 80, child: Center(child: Text('Area'))),
  ),
);

Future<void> _rightClick(WidgetTester tester) async {
  await tester.tap(find.text('Area'), buttons: kSecondaryButton);
  await _settle(tester);
}

void main() {
  for (final morph in [false, true]) {
    final name = morph ? 'morph select' : 'select';
    Widget select(int count) => morph
        ? BeuiMorphSelect(options: _options(count), defaultValue: '1')
        : BeuiSelect(options: _options(count), defaultValue: '1');

    testWidgets('$name keeps a long list on the screen', (tester) async {
      await tester.pumpWidget(_app(select(40)));
      await _press(tester, LogicalKeyboardKey.tab);
      await _press(tester, LogicalKeyboardKey.enter);
      expect(tester.takeException(), isNull);
      // Up from the second row wraps or stops, so walk down to the last one.
      for (var i = 0; i < 38; i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
        await tester.pump();
      }
      await _settle(tester);
      expect(find.text('Item 39').hitTestable(), findsOneWidget);
    });

    testWidgets('$name says its state and the active option', (tester) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(_app(select(3)));
      final trigger = find.semantics
          .byPredicate(
            (node) => !node.isMergedIntoParent && node.label == 'Item 1',
          )
          .evaluate()
          .single
          .getSemanticsData();
      expect(trigger.flagsCollection.isButton, isTrue);
      expect(trigger.flagsCollection.isExpanded, Tristate.isFalse);
      expect(trigger.hasAction(SemanticsAction.tap), isTrue);
      await _press(tester, LogicalKeyboardKey.tab);
      await _press(tester, LogicalKeyboardKey.enter);
      await _press(tester, LogicalKeyboardKey.arrowDown);
      expect(_focused(), ['Item 2']);
      handle.dispose();
    });

    testWidgets('$name grows with large text', (tester) async {
      await tester.pumpWidget(_app(select(3), textScale: 3));
      _expectWhole(tester, find.text('Item 1').first);
    });
  }

  testWidgets('a long press opens the context menu and taps nothing', (
    tester,
  ) async {
    var taps = 0;
    await tester.pumpWidget(_app(_contextMenu(onTap: () => taps++)));
    final finger = await tester.startGesture(
      tester.getCenter(find.text('Area')),
    );
    await _settle(tester);
    expect(find.text('Row 0'), findsOneWidget);
    await finger.up();
    await _settle(tester);
    expect(taps, 0);
  });

  testWidgets('a tall context menu scrolls to its last row', (tester) async {
    await tester.pumpWidget(_app(_contextMenu(rows: 40)));
    await _rightClick(tester);
    await _press(tester, LogicalKeyboardKey.end);
    expect(find.text('Row 39').hitTestable(), findsOneWidget);
  });

  testWidgets('a context menu row grows, and is named once', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(_app(_contextMenu(), textScale: 3));
    await _rightClick(tester);
    _expectWhole(tester, find.text('Row 0'));
    expect(_focused(), ['Row 0']);
    handle.dispose();
  });

  testWidgets('the palette field keeps its name while typing', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      _app(
        BeuiCommandPalette(
          open: true,
          items: [BeuiCommandItem(id: 'a', label: 'Alpha', onSelect: () {})],
        ),
      ),
    );
    await _settle(tester);
    await tester.enterText(find.byType(TextField), 'al');
    await _settle(tester);
    expect(_focused(), ['Type a command or search…']);
    handle.dispose();
  });
}
