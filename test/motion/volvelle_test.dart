import 'dart:math' as math;
import 'dart:ui' show Tristate;

import 'package:beui/beui.dart';
import 'package:beui/src/motion/_volvelle_geometry.dart';
import 'package:beui/src/motion/_volvelle_wheel.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support.dart';

BeuiVolvelleAction _a(String name, String value, String note) =>
    BeuiVolvelleAction(name: name, value: value, note: note);

List<BeuiVolvelleItem> _sampleItems({String mailCount = '3'}) => [
  BeuiVolvelleItem(
    id: 'mail',
    name: 'Mail',
    key: 'M',
    icon: BeuiVolvelleIcons.mail,
    value: mailCount,
    note: 'unread messages',
    actions: [
      _a('Compose', 'New', 'blank mail'),
      _a('Unread', mailCount, 'waiting for you'),
      _a('Drafts', '1', 'left unsent'),
    ],
  ),
  BeuiVolvelleItem(
    id: 'calendar',
    name: 'Calendar',
    key: 'C',
    icon: BeuiVolvelleIcons.calendar,
    value: '12m',
    note: 'until standup',
    actions: [
      _a('Today', '4', 'events today'),
      _a('Week', '17', 'events this week'),
      _a('Book', '30m', 'next free slot'),
    ],
  ),
  BeuiVolvelleItem(
    id: 'tasks',
    name: 'Tasks',
    key: 'T',
    icon: BeuiVolvelleIcons.tasks,
    value: '2',
    note: 'due today',
    actions: [
      _a('Add', 'New', 'task for today'),
      _a('Today', '2', 'still to do'),
      _a('Later', '9', 'can wait'),
    ],
  ),
  BeuiVolvelleItem(
    id: 'notes',
    name: 'Notes',
    key: 'N',
    icon: BeuiVolvelleIcons.notes,
    value: '5',
    note: 'pinned notes',
    actions: [
      _a('Write', 'New', 'empty page'),
      _a('Recent', '8', 'edited this week'),
      _a('Pinned', '5', 'kept on top'),
    ],
  ),
];

Widget _app({
  required List<BeuiVolvelleItem> items,
  String? value,
  String? defaultValue,
  void Function(BeuiVolvelleItem, BeuiVolvelleAction?)? onChoose,
  Map<String, String>? labels,
  double size = 520,
  double? width,
  bool dark = false,
  bool reduce = false,
  TextScaler textScaler = TextScaler.noScaling,
  TextDirection direction = TextDirection.ltr,
  TargetPlatform platform = TargetPlatform.macOS,
}) {
  Widget body = BeuiVolvelle(
    items: items,
    value: value,
    defaultValue: defaultValue,
    onChoose: onChoose,
    labels: labels,
    size: size,
  );
  if (width != null) {
    body = SizedBox(width: width, child: body);
  }
  return MaterialApp(
    theme: ThemeData(
      brightness: dark ? Brightness.dark : Brightness.light,
      platform: platform,
      extensions: [dark ? BeuiColors.dark() : BeuiColors.light()],
    ),
    home: Scaffold(
      body: Directionality(
        textDirection: direction,
        child: Builder(
          builder: (context) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(disableAnimations: reduce, textScaler: textScaler),
            child: Center(child: body),
          ),
        ),
      ),
    ),
  );
}

Future<void> _settle(WidgetTester tester, {int ms = 600}) async {
  final steps = (ms / 16).ceil();
  for (var i = 0; i < steps; i++) {
    await tester.pump(const Duration(milliseconds: 16));
  }
}

Offset _polar(Offset center, double side, double r, double angle) {
  final k = side / (234 * 2);
  return center + Offset(r * math.sin(angle) * k, -r * math.cos(angle) * k);
}

void main() {
  test('geometry helpers preserve invariants', () {
    expect(volvelleFisheye(0, 1.15), closeTo(0, 1e-6));
    expect(volvelleFisheye(math.pi, 1.15), closeTo(math.pi, 1e-6));
    expect(volvelleFisheye(-math.pi, 1.15), closeTo(-math.pi, 1e-6));
    expect(volvelleFisheye(0.4, 1.15), greaterThan(0.4));
    expect(math.pi - volvelleFisheye(2.8, 1.15), lessThan(math.pi - 2.8));

    final p = volvellePill(60, 24);
    expect(p(0), closeTo(24, 1e-6));
    expect(p(math.pi / 2), closeTo(60, 1e-6));

    final wedge = volvellePiece(
      0,
      volvelleTau / 8,
      (_) => 84,
      (_) => 138,
      6,
      12,
    );
    expect(wedge.getBounds().isEmpty, isFalse);
  });

  test('all eight preset icons keep fixed layer counts across 0..1', () {
    final icons = <BeuiVolvelleIcon>[
      BeuiVolvelleIcons.mail,
      BeuiVolvelleIcons.calendar,
      BeuiVolvelleIcons.tasks,
      BeuiVolvelleIcons.notes,
      BeuiVolvelleIcons.files,
      BeuiVolvelleIcons.people,
      BeuiVolvelleIcons.focus,
      BeuiVolvelleIcons.search,
    ];
    for (final icon in icons) {
      final base = icon(0);
      expect(base, isNotEmpty);
      for (final t in [0.0, 0.25, 0.5, 0.75, 1.0]) {
        final layers = icon(t);
        expect(layers.length, base.length);
        for (var i = 0; i < layers.length; i++) {
          expect(layers[i].kind, base[i].kind);
        }
      }
    }
  });

  testWidgets(
    'names the trigger, exposes actions and returns focus on Escape',
    (tester) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(_app(items: _sampleItems()));

      final trigger = find.bySemanticsLabel('Mail. Open the wheel');
      expect(trigger, findsOneWidget);
      expect(find.bySemanticsLabel('Choose a destination'), findsNothing);
      expect(
        tester.getSemantics(trigger).flagsCollection.isExpanded,
        Tristate.isFalse,
      );

      // Move focus to the trigger and open with Enter.
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await _settle(tester);

      expect(find.bySemanticsLabel('Choose a destination'), findsOneWidget);
      expect(
        tester.getSemantics(trigger).flagsCollection.isExpanded,
        Tristate.isTrue,
      );
      final mailItem = find.bySemanticsLabel('Mail. 3 unread messages');
      expect(mailItem, findsOneWidget);
      expect(
        tester.getSemantics(mailItem).flagsCollection.isSelected,
        Tristate.isTrue,
      );

      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await _settle(tester, ms: 200);
      final compose = find.bySemanticsLabel('Compose. New blank mail');
      expect(compose, findsOneWidget);
      expect(
        tester.getSemantics(compose).flagsCollection.isSelected,
        Tristate.isTrue,
      );
      // Group node named "Mail" wraps Mail's actions.
      expect(find.bySemanticsLabel('Mail'), findsOneWidget);

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await _settle(tester);

      expect(find.bySemanticsLabel('Choose a destination'), findsNothing);
      expect(
        tester.getSemantics(trigger).flagsCollection.isExpanded,
        Tristate.isFalse,
      );
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'BeuiVolvelleButton',
      );
      handle.dispose();
    },
  );

  testWidgets('stays open and keeps focus when items change', (tester) async {
    final handle = tester.ensureSemantics();
    final chosen = <String?>[];
    await tester.pumpWidget(_app(items: _sampleItems(mailCount: '3')));
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await _settle(tester, ms: 200);

    await tester.pumpWidget(
      _app(
        items: _sampleItems(mailCount: '4'),
        onChoose: (_, action) => chosen.add(action?.name),
      ),
    );
    await tester.pump();

    expect(FocusManager.instance.primaryFocus?.debugLabel, 'BeuiVolvelleMenu');
    final mailItem = find.bySemanticsLabel('Mail. 4 unread messages');
    expect(mailItem, findsOneWidget);
    expect(
      tester.getSemantics(mailItem).flagsCollection.isSelected,
      Tristate.isTrue,
    );

    final compose = find.semantics.byLabel('Compose. New blank mail');
    tester.semantics.tap(compose);
    await _settle(tester);

    expect(chosen, ['Compose']);
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'BeuiVolvelleButton',
    );
    handle.dispose();
  });

  testWidgets('exposes translated names and removes empty controls', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    final items = [
      const BeuiVolvelleItem(
        id: 'mail',
        name: 'Correo',
        key: 'C',
        icon: BeuiVolvelleIcons.mail,
        value: '2',
        note: 'sin leer',
      ),
      const BeuiVolvelleItem(
        id: 'notes',
        name: 'Notas',
        key: 'N',
        icon: BeuiVolvelleIcons.notes,
        value: '1',
        note: 'nueva',
      ),
    ];
    await tester.pumpWidget(
      _app(
        items: items,
        labels: const {'trigger': 'Abrir {name}', 'menu': 'Destino'},
      ),
    );

    final trigger = find.bySemanticsLabel('Abrir Correo');
    expect(trigger, findsOneWidget);
    // Screen-reader tap opens with the current item pre-highlighted.
    tester.semantics.tap(find.semantics.byLabel('Abrir Correo'));
    await _settle(tester);

    expect(find.bySemanticsLabel('Destino'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await _settle(tester);

    expect(find.bySemanticsLabel('Abrir Notas'), findsOneWidget);
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'BeuiVolvelleButton',
    );

    await tester.pumpWidget(_app(items: const []));
    await tester.pump();
    expect(find.bySemanticsLabel('Abrir Notas'), findsNothing);
    expect(find.bySemanticsLabel('Destino'), findsNothing);
    handle.dispose();
  });

  testWidgets('click leaves open, drag chooses item or action', (tester) async {
    final handle = tester.ensureSemantics();
    final results = <String>[];
    await tester.pumpWidget(
      _app(
        items: _sampleItems(),
        onChoose: (item, action) => results.add(
          action == null ? item.name : '${item.name}/${action.name}',
        ),
      ),
    );

    final wheel = find.byType(BeuiVolvelle);
    final center = tester.getCenter(wheel);
    final side = tester.getSize(wheel).width;

    // Click and release within slop leaves the wheel open.
    await tester.tapAt(center);
    await _settle(tester);
    expect(find.bySemanticsLabel('Choose a destination'), findsOneWidget);

    // Click outside closes without choosing.
    await tester.tapAt(const Offset(8, 8));
    await _settle(tester);
    expect(find.bySemanticsLabel('Choose a destination'), findsNothing);
    expect(results, isEmpty);

    // Drag straight from the pill to Calendar (quadrant 2: angle ~3*pi/4) and release.
    final gesture = await tester.startGesture(center);
    await tester.pump();
    await gesture.moveTo(_polar(center, side, 110, volvelleTau * 0.375));
    await _settle(tester, ms: 200);
    await gesture.up();
    await _settle(tester);
    expect(results, ['Calendar']);

    // Drag to Mail (angle ~pi/8), then out into its action band.
    final drag2 = await tester.startGesture(center);
    await tester.pump();
    await drag2.moveTo(_polar(center, side, 110, volvelleTau * 0.125));
    await _settle(tester, ms: 300);
    await drag2.moveTo(_polar(center, side, 175, volvelleTau * 0.125));
    await _settle(tester, ms: 300);
    await drag2.up();
    await _settle(tester);
    expect(results.length, 2);
    expect(results.last, startsWith('Mail/'));
    handle.dispose();
  });

  testWidgets('pointer cancel closes without choosing', (tester) async {
    final handle = tester.ensureSemantics();
    final results = <String>[];
    await tester.pumpWidget(
      _app(
        items: _sampleItems(),
        onChoose: (item, _) => results.add(item.name),
      ),
    );
    final wheel = find.byType(BeuiVolvelle);
    final center = tester.getCenter(wheel);
    final side = tester.getSize(wheel).width;

    final g = await tester.startGesture(center);
    await tester.pump();
    await g.moveTo(_polar(center, side, 110, volvelleTau * 0.375));
    await tester.pump(const Duration(milliseconds: 50));
    await g.cancel();
    await _settle(tester);

    expect(find.bySemanticsLabel('Choose a destination'), findsNothing);
    expect(results, isEmpty);
    handle.dispose();
  });

  testWidgets('wins the gesture arena against a surrounding scroll view', (
    tester,
  ) async {
    final chosen = <String>[];
    final controller = ScrollController();
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(extensions: [BeuiColors.light()]),
        home: Scaffold(
          body: SingleChildScrollView(
            controller: controller,
            child: Column(
              children: [
                const SizedBox(height: 120),
                BeuiVolvelle(
                  items: _sampleItems(),
                  onChoose: (item, _) => chosen.add(item.name),
                ),
                const SizedBox(height: 900),
              ],
            ),
          ),
        ),
      ),
    );

    final wheel = find.byType(BeuiVolvelle);
    final center = tester.getCenter(wheel);
    final side = tester.getSize(wheel).width;

    // Vertical drag straight up from the pill chooses Mail/top item instead of scrolling.
    final g = await tester.startGesture(center);
    await tester.pump();
    await g.moveTo(_polar(center, side, 115, 0.25));
    await _settle(tester, ms: 200);
    await g.up();
    await _settle(tester);

    expect(controller.offset, 0);
    expect(chosen, isNotEmpty);
  });

  testWidgets('Space held + arrow + Space up commits, shortcuts and Tab work', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    final chosen = <String>[];
    final nextFocus = FocusNode(debugLabel: 'Next');
    addTearDown(nextFocus.dispose);

    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(extensions: [BeuiColors.light()]),
        home: Scaffold(
          body: Column(
            children: [
              BeuiVolvelle(
                items: _sampleItems(),
                onChoose: (item, _) => chosen.add(item.name),
              ),
              Focus(
                focusNode: nextFocus,
                child: const SizedBox(width: 40, height: 40),
              ),
            ],
          ),
        ),
      ),
    );

    // Space hold -> arrow right -> Space release commits Calendar.
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.space);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    await tester.sendKeyUpEvent(LogicalKeyboardKey.space);
    await _settle(tester);
    expect(chosen, ['Calendar']);

    // Shortcut 'T' selects Tasks immediately.
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.keyT, character: 't');
    await _settle(tester);
    expect(chosen, ['Calendar', 'Tasks']);

    // Tab closes the wheel and lets focus move away.
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await _settle(tester);
    expect(find.bySemanticsLabel('Choose a destination'), findsNothing);
    expect(nextFocus.hasFocus, isTrue);
    handle.dispose();
  });

  testWidgets('a press lands where it looks when a parent stretches it', (
    tester,
  ) async {
    final chosen = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(extensions: [BeuiColors.light()]),
        home: Scaffold(
          body: SizedBox(
            width: 760,
            height: 560,
            child: BeuiVolvelle(
              size: 400,
              items: _sampleItems(),
              onChoose: (item, _) => chosen.add(item.name),
            ),
          ),
        ),
      ),
    );
    const center = Offset(380, 280);
    await tester.tapAt(center);
    await _settle(tester);
    // Four items, so the second one is in the lower right.
    await tester.tapAt(_polar(center, 400, 115, math.pi * 0.75));
    await _settle(tester);
    expect(chosen, ['Calendar']);
  });

  testWidgets('a press in the corner closes the open wheel', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(_app(items: _sampleItems()));
    final box = tester.getRect(find.byType(CustomPaint).last);
    await tester.tapAt(box.center);
    await _settle(tester);
    expect(find.bySemanticsLabel('Choose a destination'), findsOneWidget);
    await tester.tapAt(
      tester.getCenter(find.byType(BeuiVolvelle)) + const Offset(-250, -250),
    );
    await _settle(tester);
    expect(find.bySemanticsLabel('Choose a destination'), findsNothing);
    handle.dispose();
  });

  testWidgets('straight icon lines are drawn', (tester) async {
    // A level line has no height, which must not count as empty.
    List<BeuiVolvelleLayer> rule(double _) => [
      BeuiVolvelleLayer.line(
        Path()
          ..moveTo(4, 12)
          ..lineTo(20, 12),
      ),
    ];
    await tester.pumpWidget(
      _app(
        items: [
          BeuiVolvelleItem(
            id: 'a',
            name: 'A',
            key: 'A',
            icon: rule,
            value: '1',
            note: 'one',
          ),
        ],
      ),
    );
    final wheel = find.descendant(
      of: find.byType(BeuiVolvelle),
      matching: find.byType(CustomPaint),
    );
    expect(
      wheel,
      paints..something((method, arguments) {
        if (method != #drawPath) return false;
        final bounds = (arguments[0] as Path).getBounds();
        return bounds.height == 0 && bounds.width == 16;
      }),
    );
  });

  testWidgets('mouse hover swells only with a real mouse', (tester) async {
    await tester.pumpWidget(
      _app(items: _sampleItems(), platform: TargetPlatform.android),
    );
    final center = tester.getCenter(find.byType(BeuiVolvelle));

    // Real mouse hover triggers swell.
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: const Offset(0, 0));
    await mouse.moveTo(center);
    await _settle(tester, ms: 200);
    await mouse.moveTo(const Offset(0, 0));
    await mouse.removePointer();
    await _settle(tester, ms: 200);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'renders cleanly across light, dark, 320px, scaled text, RTL, reduced motion',
    (tester) async {
      for (final dark in [false, true]) {
        await tester.pumpWidget(
          _app(
            items: _sampleItems(),
            dark: dark,
            width: 320,
            textScaler: const TextScaler.linear(1.4),
            direction: TextDirection.rtl,
            reduce: dark,
          ),
        );
        await tester.pump();
        await tester.tapAt(tester.getCenter(find.byType(BeuiVolvelle)));
        await _settle(tester, ms: 200);
        expect(tester.takeException(), isNull);
      }

      // Disposes cleanly mid-animation.
      await tester.pumpWidget(beuiTestApp(BeuiVolvelle(items: _sampleItems())));
      await tester.tapAt(tester.getCenter(find.byType(BeuiVolvelle)));
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 50));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Space held, aimed with the mouse, chooses on release', (
    tester,
  ) async {
    final chosen = <String>[];
    await tester.pumpWidget(
      _app(items: _sampleItems(), onChoose: (item, _) => chosen.add(item.name)),
    );
    final box = tester.getRect(find.byType(BeuiVolvelle));
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    addTearDown(mouse.removePointer);
    await mouse.addPointer(location: Offset.zero);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.space);
    await tester.pump();
    // The middle of the third of four pieces.
    await mouse.moveTo(
      _polar(box.center, box.width, 115, 2.5 / 4 * 2 * math.pi),
    );
    await tester.pump();
    await tester.sendKeyUpEvent(LogicalKeyboardKey.space);
    await _settle(tester);
    expect(chosen, ['Tasks']);
  });

  testWidgets('measures its words again when a font arrives', (tester) async {
    await tester.pumpWidget(_app(items: _sampleItems()));
    await _settle(tester);
    VolvelleWheel wheel() => tester
        .widgetList<CustomPaint>(find.byType(CustomPaint))
        .map((paint) => paint.painter)
        .whereType<VolvellePainter>()
        .single
        .wheel;
    var repaints = 0;
    void count() => repaints++;
    wheel().addListener(count);
    await tester.binding.handleSystemMessage({'type': 'fontsChange'});
    wheel().removeListener(count);
    expect(repaints, greaterThan(0));
    await _settle(tester);
  });

  testWidgets(
    'every choice reaches a screen reader, with the focus on the menu',
    (tester) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(_app(items: _sampleItems()));
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await _settle(tester);
      final nodes = tester.semantics.simulatedAccessibilityTraversal().toList();
      final labels = [for (final node in nodes) node.label];
      expect(
        labels,
        containsAll(['Mail. 3 unread messages', 'Book. 30m next free slot']),
      );
      final focused = find.semantics
          .byPredicate((n) => n.flagsCollection.isFocused == Tristate.isTrue)
          .evaluate();
      expect(focused.single.label, 'Choose a destination');
      handle.dispose();
    },
  );
}
