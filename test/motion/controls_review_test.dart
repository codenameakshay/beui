// Regressions found by using the form controls and the navigation widgets with
// a keyboard, with a screen reader, on a narrow screen and with large text.
import 'dart:ui' show Tristate;

import 'package:beui/beui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _app(
  Widget child, {
  double textScale = 1,
  double? width,
  bool reduce = false,
}) => MaterialApp(
  theme: ThemeData(extensions: [BeuiColors.light()]),
  builder: (context, child) => MediaQuery(
    data: MediaQuery.of(context).copyWith(
      textScaler: TextScaler.linear(textScale),
      disableAnimations: reduce,
    ),
    child: child!,
  ),
  home: Scaffold(
    body: Center(
      child: SizedBox(width: width, child: child),
    ),
  ),
);

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 40; i++) {
    await tester.pump(const Duration(milliseconds: 16));
  }
}

Future<void> _press(WidgetTester tester, LogicalKeyboardKey key) async {
  await tester.sendKeyEvent(key);
  await _settle(tester);
}

SemanticsData _node(String label) => find.semantics
    .byPredicate(
      (node) =>
          !node.isMergedIntoParent && node.getSemanticsData().label == label,
    )
    .evaluate()
    .single
    .getSemanticsData();

List<String> _focused() => find.semantics
    .byPredicate(
      (node) =>
          !node.isMergedIntoParent &&
          node.getSemanticsData().flagsCollection.isFocused == Tristate.isTrue,
    )
    .evaluate()
    .map((node) => node.getSemanticsData().label)
    .toList();

void _expectWhole(WidgetTester tester, Finder text) {
  final box = tester.renderObject<RenderParagraph>(text);
  expect(
    box.size.height,
    greaterThanOrEqualTo(box.getMaxIntrinsicHeight(double.infinity)),
  );
}

void main() {
  testWidgets('a screen reader can enter the passcode field, and does not '
      'read a masked code', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      _app(const BeuiOtpInput(mask: true, defaultValue: '12')),
    );
    expect(_node('One-time passcode').value, isNot(contains('1')));
    tester.semantics.tap(
      find.semantics.byPredicate((node) => node.label == 'One-time passcode'),
    );
    await _settle(tester);
    expect(_focused(), ['One-time passcode']);
    await _press(tester, LogicalKeyboardKey.digit3);
    expect(_node('One-time passcode').value, hasLength(3));
    handle.dispose();
  });

  testWidgets('the passcode shrinks to a narrow parent', (tester) async {
    await tester.pumpWidget(_app(const BeuiOtpInput(), width: 260));
    expect(tester.takeException(), isNull);
  });

  testWidgets('the arrow button keeps its name while its label is covered', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      _app(
        BeuiExpandingArrowButton(onPressed: () {}, child: const Text('Start')),
      ),
    );
    await _press(tester, LogicalKeyboardKey.tab);
    expect(_focused(), ['Start']);
    handle.dispose();
  });

  testWidgets('buttons, fields and rows grow with large text', (tester) async {
    await tester.pumpWidget(
      _app(
        SingleChildScrollView(
          child: Column(
            children: [
              BeuiButton(onPressed: () {}, child: const Text('Save')),
              const BeuiInput(placeholder: 'Mail'),
              const BeuiFileTree(
                children: [BeuiFileTreeFile(value: 'a', name: 'File')],
              ),
              const BeuiWheelPicker(
                options: [BeuiWheelPickerOption.text('Hour')],
              ),
              const BeuiPagination(totalPages: 1),
            ],
          ),
        ),
        width: 320,
        textScale: 3,
      ),
    );
    await _settle(tester);
    for (final text in ['Save', 'Mail', 'File', 'Hour', '1']) {
      _expectWhole(tester, find.text(text).first);
    }
  });

  testWidgets('a long pagination fits a phone', (tester) async {
    await tester.pumpWidget(
      _app(const BeuiPagination(totalPages: 200, defaultPage: 90), width: 280),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('a screen reader moves the inline slider', (tester) async {
    final handle = tester.ensureSemantics();
    final changes = <double>[];
    await tester.pumpWidget(
      _app(
        BeuiInlineSlider(
          label: 'Volume',
          defaultValue: 40,
          onChanged: changes.add,
        ),
        width: 300,
      ),
    );
    final slider = find.semantics.byPredicate(
      (node) => node.getSemanticsData().label == 'Volume',
    );
    final before = _node('Volume');
    expect(before.value, '40');
    expect(before.increasedValue, isNot('40'));
    tester.semantics.increase(slider);
    await _settle(tester);
    expect(changes.single, greaterThan(40));
    expect(_node('Volume').value, before.increasedValue);
    handle.dispose();
  });

  testWidgets('sliders and pickers are named once', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      _app(
        const Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            BeuiRulerSlider(label: 'Ruler'),
            BeuiFluidSlider(labelText: 'Fluid'),
            BeuiArcPicker(
              semanticLabel: 'Arc',
              defaultValue: 'a',
              radius: 140,
              options: [
                BeuiArcPickerOption(value: 'a', label: 'One'),
                BeuiArcPickerOption(value: 'b', label: 'Two'),
              ],
            ),
          ],
        ),
        width: 300,
      ),
    );
    await _settle(tester);
    expect(_node('Ruler').value, '0');
    expect(_node('Fluid').value, '0%');
    expect(_node('One').label, 'One');
    for (final name in ['Ruler', 'Fluid', 'Arc']) {
      await _press(tester, LogicalKeyboardKey.tab);
      expect(_focused(), [name]);
    }
    handle.dispose();
  });

  testWidgets('the sidebar works from the keyboard', (tester) async {
    final handle = tester.ensureSemantics();
    final picked = <String>[];
    Widget sidebar({required bool reduce}) => _app(
      BeuiAnimatedSidebar(
        key: ValueKey(reduce),
        onSelected: picked.add,
        groups: const [
          BeuiAnimatedSidebarGroup(
            items: [
              BeuiAnimatedSidebarItem(id: 'a', label: 'Inbox'),
              BeuiAnimatedSidebarItem(
                id: 'b',
                label: 'Team',
                children: [BeuiAnimatedSidebarItem(id: 'c', label: 'Design')],
              ),
              BeuiAnimatedSidebarItem(id: 'd', label: 'Last'),
            ],
          ),
        ],
      ),
      reduce: reduce,
    );
    for (final reduce in [false, true]) {
      picked.clear();
      await tester.pumpWidget(sidebar(reduce: reduce));
      await _settle(tester);
      for (var i = 0; i < 6 && !_focused().contains('Inbox'); i++) {
        await _press(tester, LogicalKeyboardKey.tab);
      }
      expect(_focused(), ['Inbox']);
      await _press(tester, LogicalKeyboardKey.enter);
      expect(picked, ['a']);
      await _press(tester, LogicalKeyboardKey.tab);
      expect(_focused(), ['Team']);
      // The closed section is no stop, and takes no room.
      await _press(tester, LogicalKeyboardKey.tab);
      expect(_focused(), ['Last'], reason: 'reduce: $reduce');
      final gap =
          tester.getTopLeft(find.text('Last')).dy -
          tester.getTopLeft(find.text('Team')).dy;
      expect(gap, lessThan(60), reason: 'reduce: $reduce');
    }
    handle.dispose();
  });

  testWidgets('the bounce sidebar says which row is chosen', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      _app(
        const BeuiBounceSidebar(
          defaultValue: 'a',
          items: [
            BeuiBounceSidebarItem(id: 'a', label: Text('Inbox')),
            BeuiBounceSidebarItem(id: 'b', label: Text('Team')),
          ],
        ),
        width: 200,
      ),
    );
    await _settle(tester);
    expect(_node('Inbox').flagsCollection.isButton, isTrue);
    expect(_node('Inbox').flagsCollection.isSelected, Tristate.isTrue);
    expect(_node('Team').flagsCollection.isSelected, Tristate.isFalse);
    handle.dispose();
  });

  testWidgets('every expandable tab stays in the bar beside a narrow panel', (
    tester,
  ) async {
    await tester.pumpWidget(
      _app(
        const BeuiExpandableTabs(
          items: [
            BeuiExpandableTabsItem(
              id: 'a',
              label: 'Home',
              icon: LucideIcons.x,
              content: SizedBox(width: 20, height: 40),
            ),
            BeuiExpandableTabsItem(
              id: 'b',
              label: 'Work',
              icon: LucideIcons.check,
              content: SizedBox(width: 20, height: 40),
            ),
          ],
        ),
      ),
    );
    await tester.tap(find.byIcon(LucideIcons.x));
    await _settle(tester);
    expect(find.byIcon(LucideIcons.check).hitTestable(), findsOneWidget);
    await tester.tap(find.byIcon(LucideIcons.x));
    await _settle(tester);
    expect(tester.takeException(), isNull);
  });

  testWidgets('following a link in the breadcrumb overflow closes it', (
    tester,
  ) async {
    final picked = <String>[];
    await tester.pumpWidget(
      _app(
        BeuiBreadcrumb(
          child: BeuiBreadcrumbList(
            maxItems: 3,
            children: [
              for (final name in ['Home', 'Docs', 'Api', 'More', 'Here'])
                BeuiBreadcrumbItem(
                  child: BeuiBreadcrumbLink(
                    onPressed: () => picked.add(name),
                    child: Text(name),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
    await _press(tester, LogicalKeyboardKey.tab);
    await _press(tester, LogicalKeyboardKey.tab);
    await _press(tester, LogicalKeyboardKey.enter);
    expect(find.text('Api').hitTestable(), findsOneWidget);
    await _press(tester, LogicalKeyboardKey.arrowDown);
    await _press(tester, LogicalKeyboardKey.enter);
    expect(picked, ['Api']);
    expect(find.text('Api').hitTestable(), findsNothing);
  });

  testWidgets('bloom cells and the chip field are each one named node', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(_app(const BeuiBloomMenu(), width: 400));
    await _press(tester, LogicalKeyboardKey.tab);
    await _press(tester, LogicalKeyboardKey.enter);
    await _settle(tester);
    expect(_focused(), ['Doc']);
    await tester.pumpWidget(_app(const BeuiMorphingSearchChips(), width: 400));
    await tester.enterText(find.byType(TextField), 'a');
    await _settle(tester);
    expect(
      find.semantics
          .byPredicate(
            (node) =>
                !node.isMergedIntoParent &&
                node.getSemanticsData().flagsCollection.isTextField,
          )
          .evaluate()
          .map((node) => node.getSemanticsData().label),
      ['Search'],
    );
    handle.dispose();
  });

  // Lists change while they are in use: rows are sorted, dropped and reloaded.
  final lists = <String, Widget Function(List<String>)>{
    'tabs': (ids) => BeuiTabs(
      defaultValue: 'b',
      tabs: [for (final id in ids) BeuiTab(value: id, label: Text(id))],
    ),
    'morphing tabs': (ids) => BeuiMorphingTabs(
      defaultValue: 'b',
      items: [
        for (final id in ids)
          BeuiMorphingTabsItem(id: id, label: id, content: Text('panel $id')),
      ],
    ),
    'wheel picker': (ids) => BeuiWheelPicker(
      defaultValue: 'c',
      options: [for (final id in ids) BeuiWheelPickerOption.text(id)],
    ),
    'arc picker': (ids) => BeuiArcPicker(
      defaultValue: 'c',
      options: [
        for (final id in ids) BeuiArcPickerOption(value: id, label: id),
      ],
    ),
  };
  for (final MapEntry(key: name, value: build) in lists.entries) {
    testWidgets('$name survives a list that changes in use', (tester) async {
      late StateSetter update;
      var ids = ['a', 'b', 'c'];
      await tester.pumpWidget(
        _app(
          StatefulBuilder(
            builder: (context, setState) {
              update = setState;
              return build(ids);
            },
          ),
          width: 340,
        ),
      );
      await _press(tester, LogicalKeyboardKey.tab);
      for (final next in [
        ['c', 'a', 'b', 'd'],
        ['a'],
        <String>[],
        ['b', 'z'],
      ]) {
        update(() => ids = next);
        await tester.pump(const Duration(milliseconds: 16));
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
        await tester.sendKeyEvent(LogicalKeyboardKey.end);
        await _settle(tester);
        expect(tester.takeException(), isNull, reason: '$next');
      }
    });
  }

  testWidgets('a picker keeps its choice when its options move', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    late StateSetter update;
    var ids = ['a', 'b', 'c'];
    await tester.pumpWidget(
      _app(
        StatefulBuilder(
          builder: (context, setState) {
            update = setState;
            return BeuiWheelPicker(
              semanticLabel: 'Wheel',
              defaultValue: 'c',
              options: [for (final id in ids) BeuiWheelPickerOption.text(id)],
            );
          },
        ),
      ),
    );
    update(() => ids = ['c', 'a', 'b']);
    await _settle(tester);
    expect(_node('Wheel').value, 'c');
    handle.dispose();
  });

  testWidgets('a focused tab keeps focus when another one is added', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    late StateSetter update;
    var ids = ['a', 'b'];
    await tester.pumpWidget(
      _app(
        StatefulBuilder(
          builder: (context, setState) {
            update = setState;
            return BeuiTabs(
              tabs: [for (final id in ids) BeuiTab(value: id, label: Text(id))],
            );
          },
        ),
      ),
    );
    await _press(tester, LogicalKeyboardKey.tab);
    expect(_focused(), ['a']);
    update(() => ids = ['a', 'b', 'new']);
    await _settle(tester);
    expect(_focused(), ['a']);
    handle.dispose();
  });

  testWidgets('a held arrow key keeps the arc picker moving', (tester) async {
    final changes = <String>[];
    await tester.pumpWidget(
      _app(
        BeuiArcPicker(
          defaultValue: '0',
          onChanged: changes.add,
          options: [
            for (var i = 0; i < 6; i++)
              BeuiArcPickerOption(value: '$i', label: 'Option $i'),
          ],
        ),
        width: 340,
      ),
    );
    await _press(tester, LogicalKeyboardKey.tab);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    await tester.sendKeyRepeatEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    await tester.sendKeyUpEvent(LogicalKeyboardKey.arrowDown);
    await _settle(tester);
    expect(changes, ['1', '2']);
  });
}
