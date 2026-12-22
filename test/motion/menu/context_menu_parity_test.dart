import 'package:beui/beui.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support.dart';

List<BeuiContextMenuItem> _items() => [
  BeuiContextMenuItem(label: 'Open', onSelect: () {}),
  BeuiContextMenuItem.checkbox(
    label: 'Keep offline',
    checked: true,
    onCheckedChange: (_) {},
  ),
  BeuiContextMenuItem.radio(label: 'Grid', checked: true, onSelect: () {}),
];

Widget _menu({String? labelText, Map<String, String>? labels}) {
  return beuiTestApp(
    BeuiContextMenu(
      items: _items(),
      labels: labels,
      semanticLabel: labelText,
      child: const SizedBox(
        width: 160,
        height: 80,
        child: Center(child: Text('Trigger')),
      ),
    ),
  );
}

Future<void> _openSecondary(WidgetTester tester) async {
  await tester.tap(find.text('Trigger'), buttons: kSecondaryButton);
  for (var i = 0; i < 40; i++) {
    await tester.pump(const Duration(milliseconds: 16));
  }
}

void main() {
  testWidgets('a row is 32px high and the highlight matches it', (
    tester,
  ) async {
    await tester.pumpWidget(_menu());
    await _openSecondary(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    final highlight = tester.getSize(
      find.byKey(const ValueKey('beui-context-menu-highlight')),
    );
    expect(highlight.height, 32);
  });

  testWidgets('a checkbox check sits at the end of its row, after the label', (
    tester,
  ) async {
    await tester.pumpWidget(_menu());
    await _openSecondary(tester);
    final label = tester.getRect(find.text('Keep offline'));
    // The radio row draws a check too: the checkbox row comes first.
    final check = tester.getRect(
      find
          .byWidgetPredicate((w) => w is Icon && w.icon == LucideIcons.check)
          .first,
    );
    expect(check.left, greaterThan(label.right));
  });

  testWidgets('Escape closes at once and returns focus to the trigger', (
    tester,
  ) async {
    await tester.pumpWidget(_menu());
    await _openSecondary(tester);
    expect(find.text('Keep offline'), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    // No exit animation: the menu is gone within a frame or two.
    await tester.pump();
    await tester.pump();
    expect(find.text('Keep offline'), findsNothing);
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'BeuiContextMenu trigger',
    );
  });

  testWidgets('labels overrides the panel label', (tester) async {
    final handle = tester.ensureSemantics();

    await tester.pumpWidget(_menu(labels: const {'label': 'Menu'}));
    await _openSecondary(tester);
    expect(find.bySemanticsLabel('Menu'), findsOneWidget);
    handle.dispose();
  });
}
