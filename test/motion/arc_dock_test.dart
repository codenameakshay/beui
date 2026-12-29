import 'dart:ui' show Tristate;

import 'package:beui/beui.dart';
import 'package:beui/src/motion/_arc_dock_motion.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _wrap(
  Widget child, {
  Brightness brightness = Brightness.light,
  bool disableAnimations = false,
  TextDirection textDirection = TextDirection.ltr,
  double textScale = 1.0,
}) {
  final colors = BeuiColors.of(BeuiColorTheme.defaultMono, brightness);
  return MaterialApp(
    theme: ThemeData(brightness: brightness, extensions: [colors]),
    home: Directionality(
      textDirection: textDirection,
      child: MediaQuery(
        data: MediaQueryData(
          disableAnimations: disableAnimations,
          textScaler: TextScaler.linear(textScale),
        ),
        child: Scaffold(
          backgroundColor: colors.background,
          body: Center(child: child),
        ),
      ),
    ),
  );
}

List<BeuiArcDockItem> _customItems({bool includeIcons = true}) => [
  for (final (i, label) in ['Home', 'Inbox', 'Saved', 'Profile'].indexed)
    BeuiArcDockItem(
      id: label.toLowerCase(),
      label: label,
      icon: includeIcons ? Text('$i') : const SizedBox.shrink(),
    ),
];

List<BeuiArcDockAction> _customActions() => [
  for (final label in ['Photo', 'Note', 'Audio'])
    BeuiArcDockAction(id: label.toLowerCase(), label: label, icon: Text(label)),
];

SemanticsNode _findSemantics(WidgetTester tester, String label) {
  final finder = find.bySemanticsLabel(label);
  expect(finder, findsWidgets);
  return tester.getSemantics(finder.first);
}

FocusNode _findFocusNode(WidgetTester tester, String debugLabel) {
  final finder = find.byWidgetPredicate(
    (w) => w is Focus && w.focusNode?.debugLabel == debugLabel,
  );
  expect(finder, findsOneWidget);
  return tester.widget<Focus>(finder).focusNode!;
}

void main() {
  testWidgets(
    'exposes each action only when expanded and restores focus on Escape',
    (tester) async {
      final handle = tester.ensureSemantics();
      try {
        await tester.pumpWidget(_wrap(const BeuiArcDock()));
        await tester.pumpAndSettle();

        final plus = _findSemantics(tester, 'Create');
        expect(plus.flagsCollection.isExpanded, Tristate.isFalse);
        expect(find.semantics.byLabel('Draft'), findsNothing);
        expect(find.semantics.byLabel('Capture'), findsNothing);
        expect(find.semantics.byLabel('Voice'), findsNothing);

        final discover = _findSemantics(tester, 'Discover');
        expect(discover.flagsCollection.isSelected, Tristate.isTrue);

        await tester.tap(find.bySemanticsLabel('Create'));
        await tester.pumpAndSettle();

        final close = _findSemantics(tester, 'Close');
        expect(close.flagsCollection.isExpanded, Tristate.isTrue);
        expect(find.bySemanticsLabel('Draft'), findsOneWidget);
        expect(find.bySemanticsLabel('Capture'), findsOneWidget);
        expect(find.bySemanticsLabel('Voice'), findsOneWidget);

        // Move focus onto Draft, arrow right to Capture, then Escape back.
        final draftTarget = _findFocusNode(tester, 'ArcDockTool(draft)');
        final captureTarget = _findFocusNode(tester, 'ArcDockTool(capture)');
        final plusNode = _findFocusNode(tester, 'ArcDockPlus');
        draftTarget.requestFocus();
        await tester.pump();
        expect(draftTarget.hasFocus, isTrue);

        await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
        await tester.pump();
        expect(captureTarget.hasFocus, isTrue);

        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();

        expect(find.semantics.byLabel('Draft'), findsNothing);
        expect(
          tester
              .getSemantics(find.bySemanticsLabel('Create').last)
              .flagsCollection
              .isExpanded,
          Tristate.isFalse,
        );
        expect(draftTarget.hasFocus, isFalse);
        expect(captureTarget.hasFocus, isFalse);
        expect(plusNode.hasFocus, isTrue);
      } finally {
        handle.dispose();
      }
    },
  );

  testWidgets(
    'changing labels and current page keeps focused action in place',
    (tester) async {
      final handle = tester.ensureSemantics();
      try {
        await tester.pumpWidget(_wrap(const BeuiArcDock(value: 'discover')));
        await tester.pumpAndSettle();

        await tester.tap(find.bySemanticsLabel('Create'));
        await tester.pumpAndSettle();

        final voiceFocus = _findFocusNode(tester, 'ArcDockTool(voice)');
        voiceFocus.requestFocus();
        await tester.pump();
        expect(voiceFocus.hasFocus, isTrue);

        await tester.pumpWidget(
          _wrap(
            const BeuiArcDock(
              value: 'layers',
              labels: {'voice': 'Voz', 'layers': 'Capas'},
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(voiceFocus.hasFocus, isTrue);
        expect(find.bySemanticsLabel('Voz'), findsOneWidget);
        expect(
          _findSemantics(tester, 'Capas').flagsCollection.isSelected,
          Tristate.isTrue,
        );
      } finally {
        handle.dispose();
      }
    },
  );

  testWidgets(
    'keyboard navigation wraps without activating, and only selected page is current',
    (tester) async {
      final handle = tester.ensureSemantics();
      try {
        await tester.pumpWidget(
          _wrap(const BeuiArcDock(defaultValue: 'messages')),
        );
        await tester.pumpAndSettle();

        final discoverFocus = _findFocusNode(tester, 'ArcDockTab(discover)');
        final studioFocus = _findFocusNode(tester, 'ArcDockTab(studio)');

        discoverFocus.requestFocus();
        await tester.pump();
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
        await tester.pump();

        expect(studioFocus.hasFocus, isTrue);
        expect(
          _findSemantics(tester, 'Messages').flagsCollection.isSelected,
          Tristate.isTrue,
        );
        expect(
          _findSemantics(tester, 'Studio').flagsCollection.isSelected,
          Tristate.isFalse,
        );

        await tester.tap(find.bySemanticsLabel('Studio'));
        await tester.pumpAndSettle();
        expect(
          _findSemantics(tester, 'Studio').flagsCollection.isSelected,
          Tristate.isTrue,
        );
        expect(
          _findSemantics(tester, 'Messages').flagsCollection.isSelected,
          Tristate.isFalse,
        );

        await tester.tap(find.bySemanticsLabel('Create'));
        await tester.pumpAndSettle();
        await tester.tap(find.bySemanticsLabel('Close'));
        await tester.pumpAndSettle();
        expect(find.semantics.byLabel('Draft'), findsNothing);
      } finally {
        handle.dispose();
      }
    },
  );

  testWidgets('canceling a touch leaves current page and open fan intact', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    try {
      await tester.pumpWidget(_wrap(const BeuiArcDock()));
      await tester.pumpAndSettle();

      final layersCenter = tester.getCenter(find.bySemanticsLabel('Layers'));
      final g1 = await tester.startGesture(layersCenter);
      await tester.pump(const Duration(milliseconds: 50));
      await g1.cancel();
      await tester.pumpAndSettle();

      expect(
        _findSemantics(tester, 'Discover').flagsCollection.isSelected,
        Tristate.isTrue,
      );

      await tester.tap(find.bySemanticsLabel('Create'));
      await tester.pumpAndSettle();

      final voiceCenter = tester.getCenter(find.bySemanticsLabel('Voice'));
      final g2 = await tester.startGesture(voiceCenter);
      await tester.pump(const Duration(milliseconds: 50));
      await g2.cancel();
      await tester.pumpAndSettle();

      expect(find.bySemanticsLabel('Voice'), findsOneWidget);

      await tester.tap(find.bySemanticsLabel('Voice'));
      await tester.pumpAndSettle();
      expect(find.semantics.byLabel('Voice'), findsNothing);
    } finally {
      handle.dispose();
    }
  });

  testWidgets(
    'early tap while the fan is still opening still triggers action',
    (tester) async {
      final actions = <String>[];
      final handle = tester.ensureSemantics();
      try {
        await tester.pumpWidget(_wrap(BeuiArcDock(onAction: actions.add)));
        await tester.pumpAndSettle();

        await tester.tap(find.bySemanticsLabel('Create'));
        // Advance only part way into the opening sweep (~120ms of ~560ms).
        await tester.pump(const Duration(milliseconds: 120));

        final captureCenter = tester.getCenter(
          find.bySemanticsLabel('Capture'),
        );
        await tester.tapAt(captureCenter);
        await tester.pumpAndSettle();

        expect(actions.length, 1);
        expect(find.semantics.byLabel('Capture'), findsNothing);
      } finally {
        handle.dispose();
      }
    },
  );

  testWidgets('outside tap dismisses an open fan', (tester) async {
    final handle = tester.ensureSemantics();
    try {
      await tester.pumpWidget(_wrap(const BeuiArcDock()));
      await tester.pumpAndSettle();

      await tester.tap(find.bySemanticsLabel('Create'));
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('Draft'), findsOneWidget);

      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();
      expect(find.semantics.byLabel('Draft'), findsNothing);
    } finally {
      handle.dispose();
    }
  });

  testWidgets('incomplete or duplicate slots render nothing', (tester) async {
    final handle = tester.ensureSemantics();
    try {
      await tester.pumpWidget(_wrap(const BeuiArcDock(items: [])));
      expect(find.semantics.byLabel('Dock'), findsNothing);

      final actions = _customActions();
      await tester.pumpWidget(
        _wrap(BeuiArcDock(actions: [actions[0], actions[0], actions[1]])),
      );
      expect(find.semantics.byLabel('Dock'), findsNothing);

      await tester.pumpWidget(
        _wrap(BeuiArcDock(items: _customItems(), actions: actions)),
      );
      expect(find.bySemanticsLabel('Dock'), findsOneWidget);
    } finally {
      handle.dispose();
    }
  });

  testWidgets('missing controlled value selects nothing', (tester) async {
    final handle = tester.ensureSemantics();
    try {
      await tester.pumpWidget(
        _wrap(
          BeuiArcDock(
            items: _customItems(),
            actions: _customActions(),
            value: 'missing',
          ),
        ),
      );
      await tester.pumpAndSettle();

      for (final label in ['Home', 'Inbox', 'Saved', 'Profile']) {
        expect(
          _findSemantics(tester, label).flagsCollection.isSelected,
          Tristate.isFalse,
        );
      }
    } finally {
      handle.dispose();
    }
  });

  testWidgets(
    'reordering actions preserves focus by ID and removing one returns focus to Create',
    (tester) async {
      final chosen = <String>[];
      final items = _customItems();
      final actions = _customActions();
      final handle = tester.ensureSemantics();
      try {
        await tester.pumpWidget(
          _wrap(
            BeuiArcDock(items: items, actions: actions, onAction: chosen.add),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.bySemanticsLabel('Create'));
        await tester.pumpAndSettle();

        final noteFocus = _findFocusNode(tester, 'ArcDockTool(note)');
        noteFocus.requestFocus();
        await tester.pump();
        expect(noteFocus.hasFocus, isTrue);

        await tester.pumpWidget(
          _wrap(
            BeuiArcDock(
              items: items,
              actions: [actions[1], actions[2], actions[0]],
              onAction: chosen.add,
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(noteFocus.hasFocus, isTrue);

        await tester.pumpWidget(
          _wrap(
            BeuiArcDock(
              items: items,
              actions: [
                actions[0],
                const BeuiArcDockAction(
                  id: 'archive',
                  label: 'Archive',
                  icon: Text('Archive'),
                ),
                actions[2],
              ],
              onAction: chosen.add,
            ),
          ),
        );
        await tester.pumpAndSettle();

        final plusFocus = _findFocusNode(tester, 'ArcDockPlus');
        expect(plusFocus.hasFocus, isTrue);
        expect(chosen, isEmpty);
      } finally {
        handle.dispose();
      }
    },
  );

  testWidgets(
    'uncontrolled selection follows an item across reorders and resets when removed',
    (tester) async {
      final items = _customItems();
      final handle = tester.ensureSemantics();
      try {
        await tester.pumpWidget(_wrap(BeuiArcDock(items: items)));
        await tester.pumpAndSettle();

        expect(
          _findSemantics(tester, 'Home').flagsCollection.isSelected,
          Tristate.isTrue,
        );

        await tester.pumpWidget(
          _wrap(BeuiArcDock(items: items.reversed.toList())),
        );
        await tester.pumpAndSettle();
        expect(
          _findSemantics(tester, 'Home').flagsCollection.isSelected,
          Tristate.isTrue,
        );

        await tester.tap(find.bySemanticsLabel('Saved'));
        await tester.pumpAndSettle();
        expect(
          _findSemantics(tester, 'Saved').flagsCollection.isSelected,
          Tristate.isTrue,
        );

        await tester.pumpWidget(
          _wrap(
            BeuiArcDock(
              items: [
                items[0],
                items[1],
                const BeuiArcDockItem(
                  id: 'calendar',
                  label: 'Calendar',
                  icon: Text('C'),
                ),
                items[3],
              ],
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(
          _findSemantics(tester, 'Home').flagsCollection.isSelected,
          Tristate.isTrue,
        );
      } finally {
        handle.dispose();
      }
    },
  );

  testWidgets('reduced motion snaps open/close and keeps controls accessible', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    try {
      await tester.pumpWidget(
        _wrap(const BeuiArcDock(), disableAnimations: false),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.bySemanticsLabel('Layers'));
      await tester.tap(find.bySemanticsLabel('Create'));
      await tester.pump(const Duration(milliseconds: 50));

      await tester.pumpWidget(
        _wrap(const BeuiArcDock(), disableAnimations: true),
      );
      await tester.pump();

      expect(
        _findSemantics(tester, 'Layers').flagsCollection.isSelected,
        Tristate.isTrue,
      );
      expect(find.bySemanticsLabel('Voice'), findsOneWidget);

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump();
    } finally {
      handle.dispose();
    }
  });

  testWidgets(
    'renders safely in dark, 320px width, scroll view, RTL, text scaling, and mid-animation dispose',
    (tester) async {
      await tester.pumpWidget(
        _wrap(
          const SizedBox(
            width: 320,
            child: SingleChildScrollView(child: BeuiArcDock()),
          ),
          brightness: Brightness.dark,
          textDirection: TextDirection.rtl,
          textScale: 1.6,
        ),
      );
      await tester.pumpAndSettle();

      // Mouse hover over dock does not throw.
      final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await gesture.addPointer(location: Offset.zero);
      await gesture.moveTo(tester.getCenter(find.byType(BeuiArcDock)));
      await tester.pump(const Duration(milliseconds: 40));

      await tester.tap(find.bySemanticsLabel('Create'));
      await tester.pump(const Duration(milliseconds: 80));

      // Dispose mid-animation.
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      await gesture.removePointer();
    },
  );

  testWidgets('a screen reader can choose a tool, in the order it sees', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    final chosen = <String>[];
    await tester.pumpWidget(_wrap(BeuiArcDock(onAction: chosen.add)));
    await tester.pumpAndSettle();
    tester.semantics.tap(find.semantics.byLabel('Create'));
    await tester.pumpAndSettle();
    final names = [
      for (final node in tester.semantics.simulatedAccessibilityTraversal())
        if (node.label.isNotEmpty) node.label,
    ];
    expect(names.where((name) => name != 'Dock' && name != 'Create'), [
      'Discover',
      'Layers',
      'Close',
      'Draft',
      'Capture',
      'Voice',
      'Messages',
      'Studio',
    ]);
    tester.semantics.tap(find.semantics.byLabel('Voice'));
    await tester.pumpAndSettle();
    expect(chosen, ['voice']);
    handle.dispose();
  });

  testWidgets('a press dragged off a tool is forgotten', (tester) async {
    final chosen = <String>[];
    await tester.pumpWidget(_wrap(BeuiArcDock(onAction: chosen.add)));
    await tester.pumpAndSettle();
    final dock = tester.getRect(find.byType(BeuiArcDock));
    // The middle of the button, and the first tool up and left of it.
    final center = Offset(dock.center.dx, dock.top + 85);
    await tester.tapAt(center);
    await tester.pumpAndSettle();
    final press = await tester.startGesture(center + const Offset(-50, -25));
    await press.moveBy(const Offset(0, -120));
    await press.up();
    await tester.pumpAndSettle();
    expect(chosen, isEmpty);
    _findFocusNode(tester, 'ArcDockTool(voice)').requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(chosen, ['voice']);
  });

  testWidgets('Escape closes a fan that a press opened', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(_wrap(const BeuiArcDock()));
    await tester.pumpAndSettle();
    final dock = tester.getRect(find.byType(BeuiArcDock));
    await tester.tapAt(Offset(dock.center.dx, dock.top + 85));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Draft'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.semantics.byLabel('Draft'), findsNothing);
    handle.dispose();
  });

  testWidgets('Tab goes left to right, through the tools', (tester) async {
    await tester.pumpWidget(_wrap(const BeuiArcDock()));
    await tester.pumpAndSettle();
    final dock = tester.getRect(find.byType(BeuiArcDock));
    await tester.tapAt(Offset(dock.center.dx, dock.top + 85));
    await tester.pumpAndSettle();
    final visited = <String?>[];
    for (var i = 0; i < 4; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      visited.add(FocusManager.instance.primaryFocus?.debugLabel);
    }
    expect(visited, [
      'ArcDockTool(draft)',
      'ArcDockTool(capture)',
      'ArcDockTool(voice)',
      'ArcDockTab(messages)',
    ]);
  });

  ArcDockMachine machineOf(WidgetTester tester) => tester
      .widgetList<CustomPaint>(find.byType(CustomPaint))
      .map((paint) => paint.painter)
      .whereType<ArcDockSurfacePainter>()
      .single
      .machine;

  testWidgets('a tool focused during the sweep still lights up', (
    tester,
  ) async {
    await tester.pumpWidget(_wrap(const BeuiArcDock()));
    _findFocusNode(tester, 'ArcDockPlus').requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
    final machine = machineOf(tester);
    expect(machine.sheets[2].x, lessThan(1));

    _findFocusNode(tester, 'ArcDockTool(capture)').requestFocus();
    await tester.pump();
    expect(machine.sheets[2].x, 1);
    await tester.pumpAndSettle();
    expect(machine.highlight.x, 1);
    expect(machine.tools[1].fill.x, 1);
  });

  testWidgets('Escape goes past a closed dock', (tester) async {
    final passed = <LogicalKeyboardKey>[];
    await tester.pumpWidget(
      _wrap(
        Focus(
          onKeyEvent: (_, event) {
            if (event is KeyDownEvent) passed.add(event.logicalKey);
            return KeyEventResult.ignored;
          },
          child: const BeuiArcDock(),
        ),
      ),
    );
    for (final name in ['ArcDockPlus', 'ArcDockTab(discover)']) {
      _findFocusNode(tester, name).requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    }
    expect(passed, [LogicalKeyboardKey.escape, LogicalKeyboardKey.escape]);
  });

  testWidgets('a right click on a tool is not a press', (tester) async {
    await tester.pumpWidget(_wrap(const BeuiArcDock()));
    await tester.tap(find.bySemanticsLabel('Create'));
    await tester.pumpAndSettle();
    final machine = machineOf(tester);
    await tester.tapAt(
      tester.getCenter(find.byKey(const ValueKey('tool-capture'))),
      buttons: kSecondaryButton,
    );
    await tester.pumpAndSettle();
    expect(machine.pressSpring.x, 0);
  });

  test('a palette with another card colour is another palette', () {
    final colors = BeuiColors.dark();
    expect(
      ArcDockPalette.from(colors),
      isNot(
        ArcDockPalette.from(colors.copyWith(card: const Color(0xFF223344))),
      ),
    );
  });
}
