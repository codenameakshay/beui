// Contract tests for BeuiAiSidebar after the sync with source beUI 2a02046db:
// the messages map and `labels`, the row menu's Move commands, pointer drag and
// drop, controlled moves that show before the parent echoes them, and a
// controlled value going back to null.
import 'dart:async';

import 'package:beui/beui.dart';
import 'package:beui/src/motion/_corner_morph.dart';
import 'package:beui/src/motion/ai_sidebar.dart'
    show beuiAiSidebarRenameKey, beuiAiSidebarRowKey;
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support.dart';

const _tree = <BeuiSidebarResource>[
  BeuiSidebarResource(
    id: 'a',
    label: 'Alpha notes',
    kind: BeuiSidebarResourceKind.file,
  ),
  BeuiSidebarResource(
    id: 'b',
    label: 'Bravo brief',
    kind: BeuiSidebarResourceKind.file,
  ),
  BeuiSidebarResource(
    id: 'c',
    label: 'Charlie folder',
    kind: BeuiSidebarResourceKind.folder,
    children: [
      BeuiSidebarResource(
        id: 'd',
        label: 'Delta file',
        kind: BeuiSidebarResourceKind.file,
      ),
    ],
  ),
  BeuiSidebarResource(
    id: 'e',
    label: 'Echo notes',
    kind: BeuiSidebarResourceKind.file,
  ),
];

/// Ids in tree order, depth-first, with every container expanded.
List<String> _ids(List<BeuiSidebarResource> items) => [
  for (final item in items) ...[item.id, ..._ids(item.children ?? const [])],
];

Widget _host({
  List<BeuiSidebarResource>? items,
  List<BeuiSidebarResource> defaultItems = _tree,
  List<String> expanded = const ['c'],
  String? activeId,
  ValueChanged<List<BeuiSidebarResource>>? onItemsChange,
  FutureOr<void> Function(BeuiSidebarResourceMove move)? onMove,
  FutureOr<void> Function(BeuiSidebarResource item, String label)? onRename,
  void Function(Object error, BeuiSidebarResource item, String label)?
  onRenameError,
  Map<String, String>? labels,
  String? semanticLabel,
  double width = 240,
  bool reduce = false,
}) {
  // The sidebar reads the theme's platform to tell touch from pointer. The
  // test default is Android, which would switch hover and drag off, so this
  // host is a desktop one.
  return beuiTestApp(
    Builder(
      builder: (context) => Theme(
        data: Theme.of(context).copyWith(platform: TargetPlatform.macOS),
        child: BeuiAiSidebar(
          items: items,
          defaultItems: defaultItems,
          defaultExpandedIds: expanded,
          activeId: activeId,
          onItemsChange: onItemsChange,
          onMove: onMove,
          onRename: onRename,
          onRenameError: onRenameError,
          labels: labels,
          semanticLabel: semanticLabel,
        ),
      ),
    ),
    width: width,
    reduce: reduce,
  );
}

Future<void> _altShift(WidgetTester tester, LogicalKeyboardKey key) async {
  await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
  await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
  await tester.sendKeyEvent(key);
  await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
  await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
  await tester.pumpAndSettle();
}

Future<void> _focusRow(WidgetTester tester, String id) async {
  await tester.tap(find.byKey(beuiAiSidebarRowKey(id)));
  await tester.pump(kDoubleTapTimeout);
  await tester.pumpAndSettle();
}

Future<void> _openMenuWithKeyboard(WidgetTester tester, String id) async {
  await _focusRow(tester, id);
  await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
  await tester.sendKeyEvent(LogicalKeyboardKey.f10);
  await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
  await tester.pumpAndSettle();
}

/// Presses the mouse on row [fromId], drags it onto row [toId] at [dy] of that
/// row's height (or onto the top-level zone when [toId] is null), and releases.
Future<void> _dragRow(
  WidgetTester tester,
  String fromId, {
  String? toId,
  double dy = 0.5,
}) async {
  final from = tester.getCenter(find.byKey(beuiAiSidebarRowKey(fromId)));
  final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
  await gesture.addPointer(location: from);
  await gesture.down(from);
  await gesture.moveBy(const Offset(0, 6));
  await tester.pump();
  final Offset to;
  if (toId == null) {
    to = tester.getCenter(find.text('Move to top level'));
  } else {
    final rect = tester.getRect(find.byKey(beuiAiSidebarRowKey(toId)));
    to = Offset(rect.center.dx, rect.top + rect.height * dy);
  }
  await gesture.moveTo(to);
  await tester.pump();
  await gesture.moveTo(to + const Offset(0, 1));
  await tester.pump();
  await gesture.up();
  await tester.pumpAndSettle();
  await gesture.removePointer();
}

void main() {
  group('BeuiAiSidebar messages', () {
    testWidgets('English defaults name the tree and each row menu', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(_host());
      await tester.pumpAndSettle();
      expect(find.semantics.byLabel('Resources'), findsOneWidget);
      expect(find.semantics.byLabel('Actions for Bravo brief'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('labels overrides a string and semanticLabel wins over it', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        _host(
          labels: const {'label': 'Project files', 'actions': 'Menu: {item}'},
        ),
      );
      await tester.pumpAndSettle();
      expect(find.semantics.byLabel('Project files'), findsOneWidget);
      expect(find.semantics.byLabel('Menu: Bravo brief'), findsOneWidget);

      await tester.pumpWidget(
        _host(labels: const {'label': 'Project files'}, semanticLabel: 'Docs'),
      );
      await tester.pumpAndSettle();
      expect(find.semantics.byLabel('Docs'), findsOneWidget);
      expect(find.semantics.byLabel('Project files'), findsNothing);
      handle.dispose();
    });

    testWidgets('the menu strings for Rename and the moves come from the map', (
      tester,
    ) async {
      await tester.pumpWidget(_host(labels: const {'rename': 'Edit name'}));
      await tester.pumpAndSettle();
      // Delta is a child of Charlie: up, down and out are all possible.
      await _openMenuWithKeyboard(tester, 'd');
      expect(find.text('Edit name'), findsOneWidget);
      expect(find.text('Rename'), findsNothing);
      expect(find.text('Move up'), findsOneWidget);
      expect(find.text('Move down'), findsOneWidget);
      expect(find.text('Move out'), findsOneWidget);
    });

    testWidgets('the menu names the folder a move-into lands in', (
      tester,
    ) async {
      await tester.pumpWidget(_host(expanded: const []));
      await tester.pumpAndSettle();
      // Charlie is folded, so Echo's row above is Charlie itself: Echo can move
      // into it.
      await _openMenuWithKeyboard(tester, 'e');
      expect(find.text('Move into Charlie folder'), findsOneWidget);
    });

    testWidgets('a move announces itself, in the source words', (tester) async {
      final handle = tester.ensureSemantics();
      final changes = <List<BeuiSidebarResource>>[];
      await tester.pumpWidget(_host(onItemsChange: changes.add));
      await tester.pumpAndSettle();

      await _focusRow(tester, 'b');
      await _altShift(tester, LogicalKeyboardKey.arrowUp);

      expect(_ids(changes.last), ['b', 'a', 'c', 'd', 'e']);
      expect(
        find.semantics.byLabel('Moved Bravo brief before Alpha notes.'),
        findsOneWidget,
      );
      handle.dispose();
    });

    testWidgets('a move that fails announces that it was restored', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      final changes = <List<BeuiSidebarResource>>[];
      await tester.pumpWidget(
        _host(
          onItemsChange: changes.add,
          onMove: (_) async => throw StateError('server rejected'),
        ),
      );
      await tester.pumpAndSettle();

      await _focusRow(tester, 'b');
      await _altShift(tester, LogicalKeyboardKey.arrowUp);

      // Rolled back to the order the tree had before the move.
      expect(_ids(changes.last), ['a', 'b', 'c', 'd', 'e']);
      expect(
        find.semantics.byLabel('Move failed. Bravo brief was restored.'),
        findsOneWidget,
      );
      handle.dispose();
    });

    testWidgets('a rename that fails announces that it was restored', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        _host(
          onRename: (_, _) async => throw StateError('nope'),
          // Handled here, so the failure is not reported as an uncaught error.
          onRenameError: (_, _, _) {},
        ),
      );
      await tester.pumpAndSettle();

      await _focusRow(tester, 'a');
      await tester.sendKeyEvent(LogicalKeyboardKey.f2);
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(beuiAiSidebarRenameKey('a')),
        'Renamed',
      );
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();

      expect(
        find.semantics.byLabel('Rename failed. Alpha notes was restored.'),
        findsOneWidget,
      );
      handle.dispose();
    });

    testWidgets('a second move while one is pending says to wait', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      final gate = Completer<void>();
      await tester.pumpWidget(_host(onMove: (_) => gate.future));
      await tester.pumpAndSettle();

      await _focusRow(tester, 'b');
      await _altShift(tester, LogicalKeyboardKey.arrowUp);
      await _altShift(tester, LogicalKeyboardKey.arrowDown);

      expect(
        find.semantics.byLabel('Wait for the current move to finish.'),
        findsOneWidget,
      );
      gate.complete();
      await tester.pumpAndSettle();
      handle.dispose();
    });
  });

  group('BeuiAiSidebar row menu moves', () {
    testWidgets('Move out, chosen by keyboard, lands just after the folder', (
      tester,
    ) async {
      final changes = <List<BeuiSidebarResource>>[];
      await tester.pumpWidget(_host(onItemsChange: changes.add));
      await tester.pumpAndSettle();

      await _openMenuWithKeyboard(tester, 'd');
      // Rename, Move up, Move down, Move out: Tab three times to reach the last.
      for (var i = 0; i < 3; i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pumpAndSettle();
      }
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();

      expect(_ids(changes.last), ['a', 'b', 'c', 'd', 'e']);
      expect(find.text('Move out'), findsNothing);
    });

    testWidgets('Move down from the menu moves the row past the next one', (
      tester,
    ) async {
      final changes = <List<BeuiSidebarResource>>[];
      await tester.pumpWidget(_host(onItemsChange: changes.add));
      await tester.pumpAndSettle();

      await _openMenuWithKeyboard(tester, 'a');
      await tester.tap(find.text('Move down').hitTestable());
      await tester.pumpAndSettle();

      expect(_ids(changes.last), ['b', 'a', 'c', 'd', 'e']);
    });

    testWidgets('the menu offers no move that would change nothing', (
      tester,
    ) async {
      await tester.pumpWidget(_host());
      await tester.pumpAndSettle();

      // Alpha is the first row: nothing above it, so no Move up.
      await _openMenuWithKeyboard(tester, 'a');
      expect(find.text('Move up'), findsNothing);
      expect(find.text('Move down'), findsOneWidget);
    });
  });

  group('BeuiAiSidebar pointer drag and drop', () {
    testWidgets('dropping on the upper part of a row places it before', (
      tester,
    ) async {
      final changes = <List<BeuiSidebarResource>>[];
      await tester.pumpWidget(_host(onItemsChange: changes.add));
      await tester.pumpAndSettle();

      await _dragRow(tester, 'b', toId: 'a', dy: 0.2);

      expect(_ids(changes.last), ['b', 'a', 'c', 'd', 'e']);
    });

    testWidgets('dropping on the lower part of a file places it after', (
      tester,
    ) async {
      final changes = <List<BeuiSidebarResource>>[];
      await tester.pumpWidget(_host(onItemsChange: changes.add));
      await tester.pumpAndSettle();

      await _dragRow(tester, 'a', toId: 'b', dy: 0.8);

      expect(_ids(changes.last), ['b', 'a', 'c', 'd', 'e']);
    });

    testWidgets('dropping in the middle of a folder places it inside', (
      tester,
    ) async {
      final changes = <List<BeuiSidebarResource>>[];
      await tester.pumpWidget(_host(onItemsChange: changes.add));
      await tester.pumpAndSettle();

      await _dragRow(tester, 'e', toId: 'c', dy: 0.5);

      final charlie = changes.last.firstWhere((r) => r.id == 'c');
      expect(charlie.children!.map((r) => r.id), ['d', 'e']);
    });

    testWidgets('the top-level zone appears while dragging, and appends', (
      tester,
    ) async {
      final changes = <List<BeuiSidebarResource>>[];
      await tester.pumpWidget(_host(onItemsChange: changes.add));
      await tester.pumpAndSettle();

      final from = tester.getCenter(find.byKey(beuiAiSidebarRowKey('a')));
      final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await gesture.addPointer(location: from);
      await gesture.down(from);
      await gesture.moveBy(const Offset(0, 6));
      await tester.pump();
      expect(find.text('Move to top level'), findsOneWidget);
      await gesture.moveTo(tester.getCenter(find.text('Move to top level')));
      await tester.pump();
      await gesture.up();
      await tester.pumpAndSettle();
      await gesture.removePointer();

      expect(_ids(changes.last), ['b', 'c', 'd', 'e', 'a']);
      expect(find.text('Move to top level'), findsNothing);
    });

    testWidgets('a folder cannot be dropped inside its own child', (
      tester,
    ) async {
      final changes = <List<BeuiSidebarResource>>[];
      await tester.pumpWidget(_host(onItemsChange: changes.add));
      await tester.pumpAndSettle();

      await _dragRow(tester, 'c', toId: 'd', dy: 0.5);

      expect(changes, isEmpty);
    });

    testWidgets('a row cannot be dropped on itself', (tester) async {
      final changes = <List<BeuiSidebarResource>>[];
      await tester.pumpWidget(_host(onItemsChange: changes.add));
      await tester.pumpAndSettle();

      await _dragRow(tester, 'a', toId: 'a', dy: 0.5);

      expect(changes, isEmpty);
    });

    testWidgets('a disabled row cannot be dragged', (tester) async {
      final changes = <List<BeuiSidebarResource>>[];
      await tester.pumpWidget(
        _host(
          defaultItems: const [
            BeuiSidebarResource(
              id: 'x',
              label: 'Locked',
              kind: BeuiSidebarResourceKind.file,
              disabled: true,
            ),
            BeuiSidebarResource(
              id: 'y',
              label: 'Open',
              kind: BeuiSidebarResourceKind.file,
            ),
          ],
          onItemsChange: changes.add,
        ),
      );
      await tester.pumpAndSettle();

      await _dragRow(tester, 'x', toId: 'y', dy: 0.2);

      expect(changes, isEmpty);
    });
  });

  group('BeuiAiSidebar controlled moves', () {
    testWidgets(
      'a controlled move shows at once, before the parent echoes it',
      (tester) async {
        // The parent passes the same list and ignores onItemsChange.
        await tester.pumpWidget(_host(items: _tree, onItemsChange: (_) {}));
        await tester.pumpAndSettle();

        await _focusRow(tester, 'b');
        await _altShift(tester, LogicalKeyboardKey.arrowUp);

        final bravo = tester.getTopLeft(find.byKey(beuiAiSidebarRowKey('b')));
        final alpha = tester.getTopLeft(find.byKey(beuiAiSidebarRowKey('a')));
        expect(bravo.dy, lessThan(alpha.dy));
      },
    );

    testWidgets('a failed controlled move goes back to the parent list', (
      tester,
    ) async {
      final changes = <List<BeuiSidebarResource>>[];
      await tester.pumpWidget(
        _host(
          items: _tree,
          onItemsChange: changes.add,
          onMove: (_) async => throw StateError('rejected'),
        ),
      );
      await tester.pumpAndSettle();

      await _focusRow(tester, 'b');
      await _altShift(tester, LogicalKeyboardKey.arrowUp);

      expect(_ids(changes.last), ['a', 'b', 'c', 'd', 'e']);
      final alpha = tester.getTopLeft(find.byKey(beuiAiSidebarRowKey('a')));
      final bravo = tester.getTopLeft(find.byKey(beuiAiSidebarRowKey('b')));
      expect(alpha.dy, lessThan(bravo.dy));
    });

    testWidgets('a controlled value going back to null keeps the tree shown', (
      tester,
    ) async {
      final controlled = ValueNotifier<List<BeuiSidebarResource>?>(_tree);
      addTearDown(controlled.dispose);
      await tester.pumpWidget(
        ValueListenableBuilder<List<BeuiSidebarResource>?>(
          valueListenable: controlled,
          builder: (context, items, _) => _host(items: items),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Alpha notes'), findsOneWidget);

      controlled.value = null;
      await tester.pumpAndSettle();
      expect(find.text('Alpha notes'), findsOneWidget);
      expect(find.text('Bravo brief'), findsOneWidget);
    });

    testWidgets(
      'a controlled activeId going back to null clears the selection',
      (tester) async {
        final handle = tester.ensureSemantics();
        final selection = ValueNotifier<String?>('b');
        addTearDown(selection.dispose);
        await tester.pumpWidget(
          ValueListenableBuilder<String?>(
            valueListenable: selection,
            builder: (context, active, _) => _host(activeId: active),
          ),
        );
        await tester.pumpAndSettle();
        // The row's own Semantics widget carries `selected`; the row's outer
        // node merges its children and does not.
        final bravo = find.byWidgetPredicate(
          (w) => w is Semantics && w.properties.label == 'Bravo brief',
        );
        expect(tester.getSemantics(bravo), isSemantics(isSelected: true));

        selection.value = null;
        await tester.pumpAndSettle();
        expect(tester.getSemantics(bravo), isSemantics(isSelected: false));
        handle.dispose();
      },
    );
  });

  group('BeuiAiSidebar long names', () {
    const longLabel =
        'Review resource sidebar interaction details across every surface';
    final wide = <BeuiSidebarResource>[
      const BeuiSidebarResource(
        id: 'long',
        label: longLabel,
        kind: BeuiSidebarResourceKind.file,
      ),
    ];

    testWidgets(
      'focus alone does not start a label travelling, as the source',
      (tester) async {
        await tester.pumpWidget(_host(defaultItems: wide, width: 200));
        await tester.pumpAndSettle();
        // Keyboard focus, with the pointer nowhere near the row.
        await tester.tap(find.byKey(beuiAiSidebarRowKey('long')));
        await tester.pump(kDoubleTapTimeout);
        await tester.pumpAndSettle();
        final gesture = await tester.createGesture(
          kind: PointerDeviceKind.mouse,
        );
        await gesture.addPointer(location: const Offset(1, 1));
        addTearDown(gesture.removePointer);
        await gesture.moveTo(const Offset(1, 2));
        await tester.pump(const Duration(milliseconds: 500));
        expect(find.text(longLabel), findsOneWidget);
      },
    );

    testWidgets('disposal mid-loop stops cleanly', (tester) async {
      await tester.pumpWidget(_host(defaultItems: wide, width: 200));
      await tester.pumpAndSettle();
      final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await gesture.addPointer(location: Offset.zero);
      addTearDown(gesture.removePointer);
      await gesture.moveTo(
        tester.getCenter(find.byKey(beuiAiSidebarRowKey('long'))),
      );
      await tester.pump(const Duration(seconds: 3));
      // Unmount while the label is mid-travel and its rest timer may be armed.
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 5));
      expect(tester.takeException(), isNull);
    });

    testWidgets('text scale 2 at 360px keeps the rows and their menus', (
      tester,
    ) async {
      await tester.pumpWidget(
        beuiTestApp(
          Builder(
            builder: (context) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: const TextScaler.linear(2)),
              child: BeuiAiSidebar(
                defaultItems: _tree,
                defaultExpandedIds: const ['c'],
              ),
            ),
          ),
          width: 360,
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Alpha notes'), findsOneWidget);
      expect(find.byKey(beuiAiSidebarRowKey('e')), findsOneWidget);
    });

    testWidgets('RTL lays out without a layout error', (tester) async {
      await tester.pumpWidget(
        beuiTestApp(
          Directionality(
            textDirection: TextDirection.rtl,
            child: BeuiAiSidebar(
              defaultItems: _tree,
              defaultExpandedIds: const ['c'],
            ),
          ),
          width: 240,
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Alpha notes'), findsOneWidget);
    });
  });

  testWidgets('rows slide to their new places after a move', (tester) async {
    for (final reduce in [false, true]) {
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(_host(items: _tree, reduce: reduce));
      await tester.pumpAndSettle();
      double top() => tester.getTopLeft(find.text('Alpha notes')).dy;
      final before = top();
      final moved = [_tree[1], _tree[2], _tree[3], _tree[0]];
      await tester.pumpWidget(_host(items: moved, reduce: reduce));
      await tester.pump(const Duration(milliseconds: 16));
      await tester.pump(const Duration(milliseconds: 48));
      final mid = top();
      await tester.pumpAndSettle();
      final after = top();
      expect(after, greaterThan(before + 100));
      if (reduce) {
        expect(mid, after);
      } else {
        expect(mid, inExclusiveRange(before, after));
      }
    }
  });

  testWidgets('the row menu is unclipped from the corner by its button', (
    tester,
  ) async {
    await tester.pumpWidget(_host());
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    addTearDown(mouse.removePointer);
    await mouse.moveTo(tester.getCenter(find.text('Bravo brief')));
    await tester.pumpAndSettle();
    // A press on the button opens the menu at once, and is not a press on the
    // row under it.
    await tester.tap(find.byIcon(LucideIcons.ellipsis).at(1));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 48));
    expect(find.text('Rename'), findsOneWidget);
    RRect clip() {
      final box = tester.renderObject<RenderClipRRect>(
        find.descendant(
          of: find.byType(BeuiCornerMorph),
          matching: find.byType(ClipRRect),
        ),
      );
      return box.clipper!.getClip(box.size);
    }

    final early = clip();
    await tester.pumpAndSettle();
    final open = clip();
    expect(early.width, lessThan(open.width));
    expect(early.right, open.right);
    expect(early.top, open.top);
    expect(open.width, 160);
  });

  testWidgets('a long name glides back when the pointer leaves', (
    tester,
  ) async {
    const name = 'A very long resource name that cannot fit in this row at all';
    await tester.pumpWidget(
      _host(
        defaultItems: const [
          BeuiSidebarResource(
            id: 'x',
            label: name,
            kind: BeuiSidebarResourceKind.file,
          ),
        ],
      ),
    );
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    addTearDown(mouse.removePointer);
    double left() => tester.getTopLeft(find.text(name).first).dx;
    final rest = left();
    await mouse.moveTo(tester.getCenter(find.byType(BeuiAiSidebar)));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    final away = left();
    expect(away, lessThan(rest - 20));
    await mouse.moveTo(Offset.zero);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 16));
    expect(left(), inExclusiveRange(away - 1, rest));
    await tester.pump(const Duration(milliseconds: 200));
    expect(left(), rest);
  });
}
