// Regressions found by typing in sheets and modals on a phone, and by walking
// popovers and tables with Tab.
import 'package:beui/beui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _app(Widget child) => MaterialApp(
  theme: ThemeData(extensions: [BeuiColors.light()]),
  home: Scaffold(body: Center(child: child)),
);

Future<void> _settle(WidgetTester tester, [int ms = 700]) async {
  for (var t = 0; t < ms; t += 16) {
    await tester.pump(const Duration(milliseconds: 16));
  }
}

Future<void> _press(WidgetTester tester, LogicalKeyboardKey key) async {
  await tester.sendKeyEvent(key);
  await _settle(tester, 400);
}

const _tall = Padding(
  padding: EdgeInsets.all(20),
  child: Column(
    mainAxisSize: MainAxisSize.min,
    children: [SizedBox(height: 120), TextField()],
  ),
);

void main() {
  final modals = <String, Widget>{
    'bottom sheet': BeuiBottomSheet(
      open: true,
      onOpenChange: (_) {},
      child: _tall,
    ),
    'center morph modal': BeuiCenterMorphModal(
      open: true,
      onOpenChange: (_) {},
      child: _tall,
    ),
    'morphing modal': BeuiMorphingModal(
      viewId: 'a',
      onClose: () {},
      child: _tall,
    ),
  };
  for (final MapEntry(key: name, value: modal) in modals.entries) {
    testWidgets('$name opened from a Scaffold clears the keyboard', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(390, 700);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(_app(modal));
      await _settle(tester);
      tester.view.viewInsets = const FakeViewPadding(bottom: 320);
      await _settle(tester);
      expect(
        tester.getRect(find.byType(TextField)).bottom,
        lessThanOrEqualTo(380),
      );
    });
  }

  testWidgets('a sheet survives losing the snap point it rests at', (
    tester,
  ) async {
    late StateSetter update;
    var points = [0.4, 0.9];
    await tester.pumpWidget(
      _app(
        StatefulBuilder(
          builder: (context, setState) {
            update = setState;
            return BeuiBottomSheet(
              open: true,
              defaultSnap: 1,
              snapPoints: points,
              onOpenChange: (_) {},
              child: const Text('Body'),
            );
          },
        ),
      ),
    );
    await _settle(tester);
    update(() => points = [0.5]);
    await _settle(tester);
    expect(tester.takeException(), isNull);
    expect(
      tester
          .getSize(find.byKey(const ValueKey('beui_bottom_sheet_panel')))
          .height,
      300,
    );
  });

  for (final morph in [false, true]) {
    final name = morph ? 'morph popover' : 'popover';
    testWidgets('Tab never reaches the content of a closed $name', (
      tester,
    ) async {
      var presses = 0;
      final content = TextButton(
        onPressed: () => presses++,
        child: const Text('Inside'),
      );
      await tester.pumpWidget(
        _app(
          morph
              ? BeuiMorphPopover(content: content, child: const Text('Trigger'))
              : BeuiPopover(content: content, child: const Text('Trigger')),
        ),
      );
      await _settle(tester);
      await _press(tester, LogicalKeyboardKey.tab);
      await _press(tester, LogicalKeyboardKey.enter);
      expect(presses, 0);
    });

    testWidgets('Escape in a $name hands focus back to its button', (
      tester,
    ) async {
      var open = false;
      final button = FocusNode(debugLabel: 'trigger button');
      addTearDown(button.dispose);
      await tester.pumpWidget(
        _app(
          StatefulBuilder(
            builder: (context, setState) {
              void change(bool value) => setState(() => open = value);
              final trigger = TextButton(
                focusNode: button,
                onPressed: () => change(!open),
                child: const Text('Trigger'),
              );
              const content = SizedBox(width: 100, height: 40);
              return morph
                  ? BeuiMorphPopover(
                      open: open,
                      onOpenChange: change,
                      content: content,
                      child: trigger,
                    )
                  : BeuiPopover(
                      open: open,
                      onOpenChange: change,
                      content: content,
                      child: trigger,
                    );
            },
          ),
        ),
      );
      await _press(tester, LogicalKeyboardKey.tab);
      await _press(tester, LogicalKeyboardKey.enter);
      expect(open, isTrue);
      await _press(tester, LogicalKeyboardKey.escape);
      expect(open, isFalse);
      expect(button.hasPrimaryFocus, isTrue);
    });
  }

  testWidgets('an editable table cell is one named tab stop', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      _app(
        BeuiTable<String>(
          data: const ['Ann'],
          height: 160,
          onCellEdit: (_, _, _) {},
          columns: [
            BeuiTableColumn(
              key: 'name',
              header: 'Name',
              editable: true,
              value: (row) => row,
            ),
            BeuiTableColumn(
              key: 'nick',
              header: 'Nick',
              editable: true,
              value: (row) => '$row!',
            ),
          ],
        ),
      ),
    );
    final names = find.semantics
        .byPredicate(
          (node) =>
              !node.isMergedIntoParent &&
              node.getSemanticsData().flagsCollection.isTextField,
        )
        .evaluate()
        .map((node) => node.label);
    expect(names, ['name for row 1', 'nick for row 1']);
    await tester.tap(find.text('Ann'));
    await _settle(tester, 100);
    await _press(tester, LogicalKeyboardKey.tab);
    expect(
      tester
          .widget<EditableText>(find.byType(EditableText).last)
          .focusNode
          .hasPrimaryFocus,
      isTrue,
    );
    handle.dispose();
  });

  testWidgets('a table fits a parent shorter than its height', (tester) async {
    await tester.pumpWidget(
      _app(
        SizedBox(
          height: 200,
          child: BeuiTable<int>(
            data: const [1, 2, 3],
            columns: [
              BeuiTableColumn(
                key: 'n',
                header: 'N',
                value: (row) => 'Row $row',
              ),
            ],
          ),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
  });
}
