// Regressions found by driving the combobox and the multi-select through lists
// that change, long lists, and parents that open or disable them.
import 'dart:ui' show Tristate;

import 'package:beui/beui.dart';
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

Widget _combobox(
  List<String> items, {
  bool disabled = false,
  bool defaultOpen = false,
  ValueChanged<String>? onPick,
}) => BeuiCombobox(
  disabled: disabled,
  defaultOpen: defaultOpen,
  onValueChange: onPick,
  trigger: const BeuiComboboxTrigger(child: BeuiComboboxInput()),
  content: BeuiComboboxContent(
    child: BeuiComboboxList(
      children: [
        for (final item in items)
          BeuiComboboxItem(key: ValueKey(item), value: item, child: Text(item)),
        const BeuiComboboxEmpty(),
      ],
    ),
  ),
);

List<BeuiMultiSelectOption> _options(int count) => [
  for (var i = 0; i < count; i++)
    BeuiMultiSelectOption(value: '$i', label: 'Item $i'),
];

void main() {
  testWidgets('keys follow a combobox list that was put in another order', (
    tester,
  ) async {
    late StateSetter update;
    var items = ['b', 'a'];
    final picked = <String>[];
    await tester.pumpWidget(
      _app(
        StatefulBuilder(
          builder: (context, setState) {
            update = setState;
            return _combobox(items, onPick: picked.add);
          },
        ),
      ),
    );
    update(() => items = ['a', 'new', 'b']);
    await _settle(tester);
    await _press(tester, LogicalKeyboardKey.tab);
    await _press(tester, LogicalKeyboardKey.home);
    await _press(tester, LogicalKeyboardKey.arrowDown);
    await _press(tester, LogicalKeyboardKey.enter);
    expect(picked, ['new']);
  });

  testWidgets('a constant combobox trigger follows disabled', (tester) async {
    late StateSetter update;
    var disabled = false;
    await tester.pumpWidget(
      _app(
        StatefulBuilder(
          builder: (context, setState) {
            update = setState;
            return _combobox(['a'], disabled: disabled);
          },
        ),
      ),
    );
    update(() => disabled = true);
    await _settle(tester);
    expect(tester.widget<TextField>(find.byType(TextField)).enabled, isFalse);
  });

  testWidgets('a combobox that starts open closes on a pick', (tester) async {
    await tester.pumpWidget(_app(_combobox(['a', 'b'], defaultOpen: true)));
    await _settle(tester);
    await tester.tap(find.text('b').hitTestable());
    await _settle(tester);
    expect(find.byType(BeuiComboboxItem).hitTestable(), findsNothing);
  });

  testWidgets('a multi-select that starts open stays closed after Escape', (
    tester,
  ) async {
    await tester.pumpWidget(
      _app(BeuiMultiSelect(defaultOpen: true, items: _options(2))),
    );
    await _settle(tester);
    expect(find.byType(BeuiMultiSelectItem).hitTestable(), findsNWidgets(2));
    await _press(tester, LogicalKeyboardKey.escape);
    expect(find.byType(BeuiMultiSelectItem).hitTestable(), findsNothing);
  });

  testWidgets('a multi-select closes when it is disabled', (tester) async {
    late StateSetter update;
    var disabled = false;
    await tester.pumpWidget(
      _app(
        StatefulBuilder(
          builder: (context, setState) {
            update = setState;
            return BeuiMultiSelect(disabled: disabled, items: _options(2));
          },
        ),
      ),
    );
    await _press(tester, LogicalKeyboardKey.tab);
    expect(find.byType(BeuiMultiSelectItem).hitTestable(), findsNWidgets(2));
    update(() => disabled = true);
    await _settle(tester);
    expect(find.byType(BeuiMultiSelectItem).hitTestable(), findsNothing);
  });

  for (final multi in [false, true]) {
    testWidgets('arrows scroll only as far as needed, multi=$multi', (
      tester,
    ) async {
      await tester.pumpWidget(
        _app(
          multi
              ? BeuiMultiSelect(items: _options(40))
              : _combobox([for (var i = 0; i < 40; i++) 'Item $i']),
        ),
      );
      await _press(tester, LogicalKeyboardKey.tab);
      await _press(tester, LogicalKeyboardKey.arrowDown);
      expect(find.text('Item 0').hitTestable(), findsOneWidget);
      await _press(tester, LogicalKeyboardKey.end);
      expect(find.text('Item 39').hitTestable(), findsOneWidget);
    });

    testWidgets('the field is one named node, multi=$multi', (tester) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        _app(
          multi
              ? BeuiMultiSelect(items: _options(2), defaultValue: const ['1'])
              : _combobox(['a']),
        ),
      );
      final fields = find.semantics
          .byPredicate(
            (node) =>
                !node.isMergedIntoParent &&
                node.getSemanticsData().flagsCollection.isTextField,
          )
          .evaluate()
          .toList();
      expect(fields, hasLength(1));
      expect(fields.single.label, startsWith('Search options'));
      expect(
        fields.single.getSemanticsData().flagsCollection.isExpanded,
        Tristate.isFalse,
      );
      handle.dispose();
    });
  }

  testWidgets('a token grows with large text', (tester) async {
    await tester.pumpWidget(
      _app(
        BeuiMultiSelect(items: _options(2), defaultValue: const ['1']),
        textScale: 3,
      ),
    );
    final box = tester.renderObject<RenderParagraph>(find.text('Item 1'));
    expect(
      box.size.height,
      greaterThanOrEqualTo(box.getMaxIntrinsicHeight(double.infinity)),
    );
  });
}
