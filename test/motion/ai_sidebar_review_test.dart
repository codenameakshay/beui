// Regressions found by using the resource tree with a keyboard, near the edge
// of the window, right to left, with large text, and with slow callbacks.
import 'dart:async';

import 'package:beui/beui.dart';
import 'package:beui/src/motion/ai_sidebar.dart'
    show beuiAiSidebarRenameKey, beuiAiSidebarRowKey;
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support.dart';

BeuiSidebarResource _file(String id, String label) => BeuiSidebarResource(
  id: id,
  label: label,
  kind: BeuiSidebarResourceKind.file,
);

final _tree = [
  _file('a', 'Alpha'),
  _file('b', 'Bravo'),
  BeuiSidebarResource(
    id: 'c',
    label: 'Charlie',
    kind: BeuiSidebarResourceKind.folder,
    children: [_file('d', 'Delta')],
  ),
  _file('e', 'Echo'),
];

Widget _host(
  Widget child, {
  Alignment alignment = Alignment.topLeft,
  TextDirection direction = TextDirection.ltr,
  double textScale = 1,
  double width = 240,
}) => MaterialApp(
  theme: ThemeData(
    platform: TargetPlatform.macOS,
    extensions: [BeuiColors.light()],
  ),
  builder: (context, child) => MediaQuery(
    data: MediaQuery.of(
      context,
    ).copyWith(textScaler: TextScaler.linear(textScale)),
    child: Directionality(textDirection: direction, child: child!),
  ),
  home: Scaffold(
    body: Align(
      alignment: alignment,
      child: SizedBox(width: width, child: child),
    ),
  ),
);

Finder _row(String id) => find.byKey(beuiAiSidebarRowKey(id));

bool _focused(WidgetTester tester, String id) {
  final context = FocusManager.instance.primaryFocus?.context;
  var found = false;
  context?.visitAncestorElements((element) {
    found = element.widget.key == beuiAiSidebarRowKey(id);
    return !found;
  });
  return found;
}

Future<void> _open(WidgetTester tester, String id) async {
  final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
  await mouse.addPointer(location: Offset.zero);
  addTearDown(mouse.removePointer);
  await mouse.moveTo(tester.getCenter(_row(id)));
  await tester.pumpAndSettle();
  await tester.tap(
    find.descendant(of: _row(id), matching: find.byIcon(LucideIcons.ellipsis)),
    kind: PointerDeviceKind.mouse,
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('the tree is one Tab stop, even with its selection folded away', (
    tester,
  ) async {
    final after = FocusNode();
    addTearDown(after.dispose);
    await tester.pumpWidget(
      _host(
        Column(
          children: [
            BeuiAiSidebar(defaultItems: _tree, defaultActiveId: 'd'),
            TextButton(
              focusNode: after,
              onPressed: () {},
              child: const Text('After'),
            ),
          ],
        ),
      ),
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    expect(_focused(tester, 'a'), isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    expect(after.hasFocus, isTrue);
  });

  testWidgets('holding an arrow keeps moving', (tester) async {
    await tester.pumpWidget(_host(BeuiAiSidebar(defaultItems: _tree)));
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    await tester.sendKeyRepeatEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    await tester.sendKeyUpEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(_focused(tester, 'c'), isTrue);
  });

  testWidgets('arrows scroll the focused row into view', (tester) async {
    await tester.pumpWidget(
      _host(
        BeuiAiSidebar(
          maxHeight: 120,
          defaultItems: [for (var i = 0; i < 20; i++) _file('$i', 'Row $i')],
        ),
      ),
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.end);
    await tester.pumpAndSettle();
    expect(_focused(tester, '19'), isTrue);
    // The row, less the 1px gap under it.
    expect(tester.getRect(_row('19')).bottom, lessThanOrEqualTo(121));
  });

  testWidgets('Tab out of a rename commits it', (tester) async {
    final names = <String>[];
    await tester.pumpWidget(
      _host(
        BeuiAiSidebar(
          defaultItems: _tree,
          onRename: (_, label) => names.add(label),
        ),
      ),
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyEvent(LogicalKeyboardKey.f2);
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(beuiAiSidebarRenameKey('a')), 'Atlas');
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsNothing);
    expect(names, ['Atlas']);
  });

  testWidgets('Enter and Escape in a rename go back to the row', (
    tester,
  ) async {
    final names = <String>[];
    await tester.pumpWidget(
      _host(
        BeuiAiSidebar(
          defaultItems: _tree,
          onRename: (_, label) => names.add(label),
        ),
      ),
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    for (final key in [TextInputAction.done, null]) {
      await tester.sendKeyEvent(LogicalKeyboardKey.f2);
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Atlas');
      if (key == null) {
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      } else {
        await tester.testTextInput.receiveAction(key);
      }
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsNothing);
      expect(_focused(tester, 'a'), isTrue);
    }
    expect(names, ['Atlas']);
  });

  testWidgets('a tap selects at once, and a second one renames', (
    tester,
  ) async {
    final picked = <String>[];
    await tester.pumpWidget(
      _host(BeuiAiSidebar(defaultItems: _tree, onActiveChange: picked.add)),
    );
    await tester.tap(find.text('Bravo'));
    await tester.pump();
    expect(picked, ['b']);
    await tester.pump(const Duration(milliseconds: 60));
    await tester.tap(find.text('Bravo'));
    await tester.pumpAndSettle();
    expect(find.byKey(beuiAiSidebarRenameKey('b')), findsOneWidget);
  });

  testWidgets('a rename that fails keeps a later one', (tester) async {
    final first = Completer<void>();
    late List<BeuiSidebarResource> shown;
    await tester.pumpWidget(
      _host(
        BeuiAiSidebar(
          defaultItems: _tree,
          onItemsChange: (items) => shown = items,
          onRename: (item, _) => item.id == 'a' ? first.future : null,
          onRenameError: (_, _, _) {},
        ),
      ),
    );
    Future<void> rename(String id, String label) async {
      await tester.tap(_row(id));
      await tester.pump(const Duration(milliseconds: 400));
      await tester.sendKeyEvent(LogicalKeyboardKey.f2);
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), label);
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
    }

    await rename('a', 'Atlas');
    await rename('b', 'Bronze');
    first.completeError('no');
    await tester.pumpAndSettle();
    expect([for (final item in shown.take(2)) item.label], ['Alpha', 'Bronze']);
  });

  testWidgets('a move that fails keeps a rename made meanwhile', (
    tester,
  ) async {
    final move = Completer<void>();
    late List<BeuiSidebarResource> shown;
    await tester.pumpWidget(
      _host(
        BeuiAiSidebar(
          defaultItems: _tree,
          onItemsChange: (items) => shown = items,
          onMove: (_) => move.future,
          onMoveError: (_, _) {},
        ),
      ),
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
    await tester.pumpAndSettle();
    expect(shown.first.id, 'b');
    await tester.sendKeyEvent(LogicalKeyboardKey.f2);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Atlas');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    move.completeError('no');
    await tester.pumpAndSettle();
    expect([for (final item in shown) item.label], [
      'Atlas',
      'Bravo',
      'Charlie',
      'Echo',
    ]);
  });

  testWidgets('a drag whose row is removed leaves no drop zone behind', (
    tester,
  ) async {
    await tester.pumpWidget(_host(BeuiAiSidebar(items: _tree)));
    final drag = await tester.startGesture(
      tester.getCenter(find.text('Alpha')),
      kind: PointerDeviceKind.mouse,
    );
    await drag.moveBy(const Offset(0, 30));
    await drag.moveBy(const Offset(0, 5));
    await tester.pump();
    expect(find.text('Move to top level'), findsOneWidget);
    await tester.pumpWidget(_host(BeuiAiSidebar(items: _tree.sublist(1))));
    await drag.up();
    await tester.pumpAndSettle();
    expect(find.text('Move to top level'), findsNothing);
  });

  testWidgets('a row shows no landing bar for itself', (tester) async {
    await tester.pumpWidget(_host(BeuiAiSidebar(defaultItems: _tree)));
    final bars = find.byWidgetPredicate(
      (w) => w is Positioned && w.height == 2,
    );
    final drag = await tester.startGesture(
      tester.getCenter(find.text('Alpha')),
      kind: PointerDeviceKind.mouse,
    );
    await drag.moveBy(const Offset(20, 0));
    await drag.moveBy(const Offset(5, 5));
    await drag.moveBy(const Offset(1, 1));
    await tester.pump();
    expect(bars, findsNothing);
    await drag.moveTo(tester.getCenter(find.text('Bravo')));
    await drag.moveBy(const Offset(1, 1));
    await tester.pump();
    expect(bars, findsOneWidget);
    await drag.up();
    await tester.pumpAndSettle();
  });

  for (final direction in TextDirection.values) {
    testWidgets('the row menu stays on the screen, ${direction.name}', (
      tester,
    ) async {
      await tester.pumpWidget(
        _host(
          BeuiAiSidebar(defaultItems: _tree),
          alignment: AlignmentDirectional.bottomStart.resolve(direction),
          direction: direction,
        ),
      );
      await _open(tester, 'e');
      for (final item in ['Rename', 'Move up']) {
        final rect = tester.getRect(find.text(item));
        expect(rect.bottom, lessThanOrEqualTo(600));
        expect(rect.left, greaterThanOrEqualTo(0));
        expect(rect.right, lessThanOrEqualTo(800));
      }
      await tester.tap(find.text('Rename'));
      await tester.pumpAndSettle();
      expect(find.byKey(beuiAiSidebarRenameKey('e')), findsOneWidget);
    });
  }

  testWidgets('right to left, labels start beside their icon and indent', (
    tester,
  ) async {
    await tester.pumpWidget(
      _host(
        BeuiAiSidebar(
          defaultItems: [
            ..._tree,
            _file('l', 'A very long resource name that cannot fit its row'),
          ],
          defaultExpandedIds: const ['c'],
        ),
        direction: TextDirection.rtl,
      ),
    );
    await tester.pumpAndSettle();
    Rect icon(String id) => tester.getRect(
      find.descendant(of: _row(id), matching: find.byType(Icon)).first,
    );
    for (final (id, label) in [('a', 'Alpha'), ('l', 'A very long')]) {
      final text = tester.getRect(find.textContaining(label));
      expect(icon(id).left - text.right, closeTo(12, 1));
    }
    expect(icon('a').right - icon('d').right, 16);
  });

  testWidgets('large text fits the rename field and the row menu', (
    tester,
  ) async {
    await tester.pumpWidget(
      _host(BeuiAiSidebar(defaultItems: _tree), textScale: 3, width: 500),
    );
    await _open(tester, 'a');
    final item = find.ancestor(
      of: find.text('Rename'),
      matching: find.byType(InkWell),
    );
    expect(
      tester.getSize(item).height,
      greaterThanOrEqualTo(tester.getSize(find.text('Rename')).height),
    );
    await tester.tap(find.text('Rename'));
    await tester.pumpAndSettle();
    expect(
      tester.getSize(find.byType(TextField)).height,
      greaterThanOrEqualTo(42),
    );
  });

  testWidgets('a row and a menu item are one named node each', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(_host(BeuiAiSidebar(defaultItems: _tree)));
    final row = tester.getSemantics(find.text('Alpha')).getSemanticsData();
    expect(row.label, 'Alpha');
    expect(row.hasAction(SemanticsAction.tap), isTrue);
    expect(row.hasAction(SemanticsAction.focus), isTrue);
    await _open(tester, 'a');
    final item = tester.getSemantics(find.text('Rename')).getSemanticsData();
    expect(item.label, 'Rename');
    expect(item.flagsCollection.isButton, isTrue);
    expect(item.hasAction(SemanticsAction.tap), isTrue);
    handle.dispose();
  });
}
