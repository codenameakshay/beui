import 'dart:io';

import 'package:beui/src/motion/morphing_tabs.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support.dart';

BeuiMorphingTabsItem _item(String id, {bool disabled = false}) =>
    BeuiMorphingTabsItem(
      id: id,
      label: 'Item ${id.toUpperCase()}',
      content: Text('Panel ${id.toUpperCase()}'),
      disabled: disabled,
    );

void main() {
  test('the key set is the source morphingTabsMessages', () {
    expect(beuiMorphingTabsMessages.keys.toList(), ['label', 'close']);
  });

  test('every key is read by the component source', () {
    final source = File('lib/src/motion/morphing_tabs.dart').readAsStringSync();
    final unused = [
      for (final key in beuiMorphingTabsMessages.keys)
        if (!source.contains("_t('$key'")) key,
    ];
    expect(unused, isEmpty);
  });

  testWidgets('the tab list name and the close name come from the labels', (
    tester,
  ) async {
    await tester.pumpWidget(
      beuiTestApp(
        BeuiMorphingTabs(
          items: [_item('a'), _item('b')],
          labels: const {'label': 'Reiter', 'close': 'Schließen {label}'},
          onClose: (_) {},
        ),
        width: 600,
      ),
    );
    await tester.pumpAndSettle();
    expect(
      find.semantics.byPredicate((node) => node.label == 'Reiter'),
      findsOneWidget,
    );
    expect(find.byTooltip('Schließen Item B'), findsOneWidget);
  });

  testWidgets('a disabled first tab is skipped by default', (tester) async {
    await tester.pumpWidget(
      beuiTestApp(
        BeuiMorphingTabs(items: [_item('a', disabled: true), _item('b')]),
        width: 600,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Panel B'), findsOneWidget);
    expect(find.text('Panel A'), findsNothing);
  });

  testWidgets('a controlled value that names a disabled tab shows the first '
      'enabled one and reports it', (tester) async {
    final reported = <String?>[];
    await tester.pumpWidget(
      beuiTestApp(
        BeuiMorphingTabs(
          items: [_item('a', disabled: true), _item('b'), _item('c')],
          value: 'a',
          onValueChange: reported.add,
        ),
        width: 600,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Panel B'), findsOneWidget);
    expect(reported, ['b']);
  });

  testWidgets('arrow keys step over a disabled tab', (tester) async {
    String? value = 'a';
    await tester.pumpWidget(
      beuiTestApp(
        StatefulBuilder(
          builder: (context, setState) => BeuiMorphingTabs(
            items: [_item('a'), _item('b', disabled: true), _item('c')],
            value: value,
            onValueChange: (next) => setState(() => value = next),
          ),
        ),
        width: 600,
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Item A'));
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    expect(value, 'c');
    expect(find.text('Panel C'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pumpAndSettle();
    expect(value, 'a');
  });

  testWidgets('closing the active tab moves the selection to the first '
      'enabled tab and reports it', (tester) async {
    final reported = <String?>[];
    final items = [_item('a'), _item('b', disabled: true), _item('c')];
    late StateSetter rebuild;
    await tester.pumpWidget(
      beuiTestApp(
        StatefulBuilder(
          builder: (context, setState) {
            rebuild = setState;
            return BeuiMorphingTabs(
              items: List.of(items),
              onValueChange: reported.add,
              onClose: (id) =>
                  setState(() => items.removeWhere((item) => item.id == id)),
            );
          },
        ),
        width: 600,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Panel A'), findsOneWidget);

    await tester.tap(find.byTooltip('Close Item A'));
    await tester.pumpAndSettle();
    expect(find.text('Panel C'), findsOneWidget);
    expect(reported.last, 'c');
    rebuild(() {});
  });

  testWidgets('a controlled value going back to null selects the first '
      'enabled tab', (tester) async {
    final reported = <String?>[];
    late StateSetter rebuild;
    String? value = 'b';
    await tester.pumpWidget(
      beuiTestApp(
        StatefulBuilder(
          builder: (context, setState) {
            rebuild = setState;
            return BeuiMorphingTabs(
              items: [_item('a'), _item('b')],
              value: value,
              onValueChange: reported.add,
            );
          },
        ),
        width: 600,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Panel B'), findsOneWidget);

    rebuild(() => value = null);
    await tester.pumpAndSettle();
    expect(find.text('Panel A'), findsOneWidget);
    expect(reported, ['a']);
  });

  testWidgets('a parent that keeps a disabled tab is told once', (
    tester,
  ) async {
    final told = <String>[];
    Widget tabs() => beuiTestApp(
      BeuiMorphingTabs(
        value: 'b',
        onValueChange: (id) => told.add('$id'),
        items: const [
          BeuiMorphingTabsItem(id: 'a', label: 'A', content: Text('Panel A')),
          BeuiMorphingTabsItem(
            id: 'b',
            label: 'B',
            content: Text('Panel B'),
            disabled: true,
          ),
        ],
      ),
      width: 360,
    );
    for (var i = 0; i < 5; i++) {
      await tester.pumpWidget(tabs());
      await tester.pump();
    }
    expect(told, ['a']);
  });
}
