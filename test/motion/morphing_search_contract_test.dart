import 'package:beui/beui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support.dart';

const _items = [
  BeuiMorphingSearchItem(id: 'docs', title: 'Documentation'),
  BeuiMorphingSearchItem(id: 'pricing', title: 'Pricing'),
];

Widget _search({Map<String, String>? labels, String? placeholder}) {
  return beuiTestApp(
    BeuiMorphingSearch(items: _items, labels: labels, placeholder: placeholder),
    width: 320,
  );
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 60; i++) {
    await tester.pump(const Duration(milliseconds: 16));
  }
}

void main() {
  group('BeuiMorphingSearch strings', () {
    testWidgets('labels override the trigger, dialog and results names', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        _search(
          labels: const {
            'placeholder': 'Buscar',
            'dialog': 'Búsqueda',
            'results': 'Resultados',
          },
        ),
      );
      await _settle(tester);
      expect(find.bySemanticsLabel('Buscar'), findsOneWidget);

      await tester.tap(find.bySemanticsLabel('Buscar'));
      await _settle(tester);
      expect(find.bySemanticsLabel('Búsqueda'), findsOneWidget);
      expect(find.bySemanticsLabel('Resultados'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('the empty message comes from labels when no item matches', (
      tester,
    ) async {
      await tester.pumpWidget(
        _search(labels: const {'empty': 'Sin resultados.'}),
      );
      await _settle(tester);
      await tester.tap(
        find.byKey(const ValueKey('beui-morphing-search-trigger')),
      );
      await _settle(tester);

      await tester.enterText(find.byType(TextField), 'zzz');
      await _settle(tester);
      expect(find.text('Sin resultados.'), findsOneWidget);
      expect(find.text('No results found.'), findsNothing);
    });

    testWidgets('placeholder prop still wins over the labels map', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        _search(placeholder: 'Find', labels: const {'placeholder': 'Buscar'}),
      );
      await _settle(tester);
      expect(find.bySemanticsLabel('Find'), findsOneWidget);
      expect(find.bySemanticsLabel('Buscar'), findsNothing);
      handle.dispose();
    });
  });

  testWidgets('the trigger opens and closes by keyboard, and the panel keeps '
      'its size while the query narrows it', (tester) async {
    await tester.pumpWidget(_search());
    await _settle(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await _settle(tester);
    final panel = find.byKey(const ValueKey('beui-morphing-search-panel'));
    final size = tester.getSize(panel);
    await tester.enterText(find.byType(TextField), 'pric');
    await _settle(tester);
    expect(find.text('Documentation'), findsNothing);
    expect(tester.getSize(panel), size);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await _settle(tester);
    expect(panel, findsNothing);
    expect(
      Focus.of(
        tester.element(
          find.byKey(const ValueKey('beui-morphing-search-trigger')),
        ),
      ).hasFocus,
      isTrue,
    );
  });

  testWidgets('Enter belongs to the input method while it composes', (
    tester,
  ) async {
    final chosen = <String>[];
    await tester.pumpWidget(
      beuiTestApp(
        BeuiMorphingSearch(
          items: _items,
          defaultOpen: true,
          onSelect: (item) => chosen.add(item.id),
        ),
      ),
    );
    await _settle(tester);
    final field = tester.widget<TextField>(find.byType(TextField));
    field.controller!.value = const TextEditingValue(
      text: 'pri',
      selection: TextSelection.collapsed(offset: 3),
      composing: TextRange(start: 0, end: 3),
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await _settle(tester);
    expect(chosen, isEmpty);
    field.controller!.value = const TextEditingValue(
      text: 'pri',
      selection: TextSelection.collapsed(offset: 3),
    );
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await _settle(tester);
    expect(chosen, ['pricing']);
  });
}
