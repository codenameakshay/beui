import 'package:beui/beui.dart';
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support.dart';

/// Every spoken label under [root], read by walking the semantics tree, with
/// whether each is a live region. `find.semantics` cannot see some table body
/// rows, and a widget's own node can sit below the labelled one, so the walk
/// starts at the root.
Map<String, bool> _spoken(WidgetTester tester) {
  final out = <String, bool>{};
  void walk(SemanticsNode node) {
    if (node.label.isNotEmpty) {
      out[node.label] = node.flagsCollection.isLiveRegion;
    }
    node.visitChildren((child) {
      walk(child);
      return true;
    });
  }

  // The test binding's own owner holds the tree the widgets draw into.
  // ignore: deprecated_member_use
  walk(tester.binding.pipelineOwner.semanticsOwner!.rootSemanticsNode!);
  return out;
}

typedef _Row = Map<String, String>;

final List<_Row> _people = [
  {'id': '1', 'name': 'Ava', 'role': 'Owner'},
  {'id': '2', 'name': 'Leo', 'role': 'Admin'},
  {'id': '3', 'name': 'Mia', 'role': 'Member'},
];

List<BeuiTableColumn<_Row>> _columns() => [
  BeuiTableColumn(
    key: 'name',
    header: 'Name',
    value: (r) => r['name'] ?? '',
    editable: true,
  ),
  BeuiTableColumn(key: 'role', header: 'Role', value: (r) => r['role'] ?? ''),
];

Widget _table({
  List<_Row>? data,
  bool selectable = false,
  bool resizable = false,
  Map<String, String>? labels,
  ValueChanged<List<String>>? onSelectionChange,
  void Function(String key, double width)? onColumnResize,
  void Function(int index, BeuiTableInsertPosition position)? onInsertRow,
  double width = 560,
}) => beuiTestApp(
  BeuiTable<_Row>(
    data: data ?? _people,
    columns: _columns(),
    getRowId: (r, _) => r['id'] ?? '',
    selectable: selectable,
    resizable: resizable,
    labels: labels,
    onSelectionChange: onSelectionChange,
    onColumnResize: onColumnResize,
    onInsertRow: onInsertRow,
    height: 320,
    rowHeight: 48,
  ),
  width: width,
);

void main() {
  testWidgets('the default names are spoken, and labels replace them', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(_table(selectable: true));
    await tester.pump();
    final names = _spoken(tester).keys;
    expect(names, containsAll(['Select all rows', 'Select row 1']));

    await tester.pumpWidget(
      _table(
        selectable: true,
        labels: const {
          'selectAll': 'Alle wählen',
          'selectRow': 'Zeile {row} wählen',
        },
      ),
    );
    await tester.pump();
    final translated = _spoken(tester).keys;
    expect(translated, containsAll(['Alle wählen', 'Zeile 1 wählen']));
    expect(translated, isNot(contains('Select all rows')));
    semantics.dispose();
  });

  testWidgets('an empty table shows the translated empty message', (
    tester,
  ) async {
    await tester.pumpWidget(
      _table(data: const [], labels: const {'empty': 'Nichts hier'}),
    );
    await tester.pump();
    expect(find.text('Nichts hier'), findsOneWidget);
  });

  testWidgets('a cancelled resize drag ends the drag and reports it once', (
    tester,
  ) async {
    final resized = <String>[];
    await tester.pumpWidget(
      _table(resizable: true, onColumnResize: (key, _) => resized.add(key)),
    );
    await tester.pump();
    final handle = find.bySemanticsLabel('Resize name column');
    expect(handle, findsOneWidget);
    final drag = await tester.startGesture(tester.getCenter(handle));
    await drag.moveBy(const Offset(30, 0));
    await tester.pump();
    await drag.cancel();
    await tester.pump();
    expect(resized, ['name']);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'an outside press closes the menu and never reaches the box under it',
    (tester) async {
      final selections = <List<String>>[];
      final inserts = <(int, BeuiTableInsertPosition)>[];
      await tester.pumpWidget(
        _table(
          selectable: true,
          onSelectionChange: selections.add,
          onInsertRow: (i, p) => inserts.add((i, p)),
        ),
      );
      await tester.pump();
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset.zero);
      addTearDown(mouse.removePointer);
      await mouse.moveTo(tester.getCenter(find.text('Ava')));
      await tester.pump();

      await tester.tap(find.bySemanticsLabel('Row 1 options'));
      await tester.pumpAndSettle();
      expect(find.text('Insert before'), findsOneWidget); // open first

      await tester.tap(find.byType(BeuiCheckbox).at(2)); // row 2's box
      await tester.pumpAndSettle();
      expect(find.text('Insert before'), findsNothing); // then it closed
      expect(selections, isEmpty); // and the box under it was not pressed
    },
  );

  testWidgets('Escape closes an open menu', (tester) async {
    await tester.pumpWidget(_table(onInsertRow: (_, _) {}));
    await tester.pump();
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    addTearDown(mouse.removePointer);
    await mouse.moveTo(tester.getCenter(find.text('Ava')));
    await tester.pump();
    await tester.tap(find.bySemanticsLabel('Row 1 options'));
    await tester.pumpAndSettle();
    expect(find.text('Insert before'), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('Insert before'), findsNothing);
  });

  testWidgets(
    'keyboard: Tab into the menu, arrow to Insert after, press Enter',
    (tester) async {
      final inserts = <(int, BeuiTableInsertPosition)>[];
      await tester.pumpWidget(
        _table(onInsertRow: (i, p) => inserts.add((i, p))),
      );
      await tester.pump();
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset.zero);
      addTearDown(mouse.removePointer);
      await mouse.moveTo(tester.getCenter(find.text('Ava')));
      await tester.pump();
      await tester.tap(find.bySemanticsLabel('Row 1 options'));
      await tester.pumpAndSettle();
      expect(find.text('Insert after'), findsOneWidget);

      await tester.sendKeyEvent(LogicalKeyboardKey.tab); // first item
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown); // Insert after
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(inserts, [(0, BeuiTableInsertPosition.after)]);
    },
  );

  testWidgets('disposing with a menu open does not throw', (tester) async {
    await tester.pumpWidget(_table(onInsertRow: (_, _) {}));
    await tester.pump();
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    addTearDown(mouse.removePointer);
    await mouse.moveTo(tester.getCenter(find.text('Ava')));
    await tester.pump();
    await tester.tap(find.bySemanticsLabel('Row 1 options'));
    await tester.pump(const Duration(milliseconds: 80));
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 400));
    expect(tester.takeException(), isNull);
  });

  testWidgets('text scale 2 at 360px lays out without error', (tester) async {
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(
          size: Size(360, 640),
          textScaler: TextScaler.linear(2),
        ),
        child: _table(selectable: true, resizable: true, width: 360),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  testWidgets('arrows go from the open handle into its menu, both ways', (
    tester,
  ) async {
    final inserted = <String>[];
    await tester.pumpWidget(
      beuiTestApp(
        BeuiTable<int>(
          data: const [1, 2, 3],
          getRowId: (row, _) => '$row',
          onInsertRow: (id, at) => inserted.add('$id $at'),
          columns: [
            BeuiTableColumn(
              key: 'Name',
              header: 'Name',
              value: (row) => 'Row $row',
            ),
          ],
        ),
        width: 600,
      ),
    );
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    addTearDown(mouse.removePointer);
    await mouse.moveTo(tester.getCenter(find.text('Row 2')));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(LucideIcons.ellipsis_vertical).last);
    await tester.pumpAndSettle();
    expect(find.text('Insert before'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(inserted, hasLength(1));
    expect(inserted.single, contains('before'));
    expect(find.text('Insert before'), findsNothing);
  });
}
