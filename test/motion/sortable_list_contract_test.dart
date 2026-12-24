import 'package:beui/beui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Steps 16ms frames, as the rules ask: one long pump would skip the motion.
Future<void> _run(WidgetTester tester, int ms) async {
  for (var t = 0; t < ms; t += 16) {
    await tester.pump(const Duration(milliseconds: 16));
  }
}

bool _focusedWithin(Finder finder) {
  final focus = FocusManager.instance.primaryFocus?.context;
  if (focus == null) return false;
  return finder.evaluate().any((element) {
    if (element == focus) return true;
    var found = false;
    focus.visitAncestorElements((ancestor) {
      if (ancestor == element) found = true;
      return !found;
    });
    return found;
  });
}

Future<void> _tabTo(WidgetTester tester, Finder finder) async {
  for (var i = 0; i < 40; i++) {
    if (_focusedWithin(finder)) return;
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
  }
  fail('Tab did not reach ${finder.describeMatch(Plurality.one)}');
}

/// The live regions a screen reader would speak, by their label.
List<String> _spoken() => find.semantics
    .byPredicate((node) => node.flagsCollection.isLiveRegion)
    .evaluate()
    .map((node) => node.label)
    .toList();

typedef _Row = ({String id, String label});

const _rows = <_Row>[
  (id: 'a', label: 'Alpha'),
  (id: 'b', label: 'Bravo'),
  (id: 'c', label: 'Charlie'),
];

Widget _list({
  List<_Row>? items,
  List<_Row> defaults = _rows,
  ValueChanged<List<_Row>>? onChanged,
  BeuiMessages? labels,
  String? label,
  bool disabled = false,
  bool showUndo = true,
  double width = 360,
  bool reduce = false,
  double textScale = 1,
  bool rtl = false,
}) {
  Widget child = SizedBox(
    width: width,
    child: BeuiSortableList<_Row>(
      items: items,
      defaultItems: defaults,
      onItemsChange: onChanged,
      getItemId: (item) => item.id,
      getItemLabel: (item) => item.label,
      renderItem: (item, index) => Text(item.label),
      label: label,
      labels: labels,
      disabled: disabled,
      showUndo: showUndo,
    ),
  );
  if (reduce || textScale != 1) {
    final inner = child;
    child = Builder(
      builder: (context) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          disableAnimations: reduce,
          textScaler: TextScaler.linear(textScale),
        ),
        child: inner,
      ),
    );
  }
  if (rtl) {
    child = Directionality(textDirection: TextDirection.rtl, child: child);
  }
  return MaterialApp(
    theme: BeuiTextTheme.trackingNormal(
      ThemeData.light().copyWith(extensions: [BeuiColors.light()]),
    ),
    home: Scaffold(
      body: Align(alignment: Alignment.topCenter, child: child),
    ),
  );
}

/// Holds the order and feeds each change back, as an app would.
class _Harness extends StatefulWidget {
  const _Harness({required this.log});

  final List<List<_Row>> log;

  @override
  State<_Harness> createState() => _HarnessState();
}

class _HarnessState extends State<_Harness> {
  List<_Row> _items = List.of(_rows);

  @override
  Widget build(BuildContext context) => _list(
    items: _items,
    onChanged: (next) {
      widget.log.add(next);
      setState(() => _items = next);
    },
  );
}

void main() {
  group('messages', () {
    const labels = {
      'label': 'Lista',
      'instructions': 'Arrastra un asa.',
      'moved': '{item} pasa a la posición {position} de {total}.',
      'restored': 'Orden anterior restaurado.',
      'reorder': 'Reordenar {item}',
      'undo': 'Deshacer',
    };

    testWidgets('labels name the list, the handles and undo; speech follows', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      final log = <List<_Row>>[];
      await tester.pumpWidget(_Harness(log: log).let(labels));
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('Lista'), findsWidgets);
      expect(find.bySemanticsLabel('Reordenar Alpha'), findsOneWidget);
      expect(find.text('Deshacer'), findsOneWidget);

      await _tabTo(tester, find.bySemanticsLabel('Reordenar Alpha'));
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await _run(tester, 400);
      expect(_spoken(), contains('Alpha pasa a la posición 2 de 3.'));
      expect(
        tester.getSemantics(find.bySemanticsLabel('Reordenar Alpha')).hint,
        'Arrastra un asa.',
      );
      semantics.dispose();
    });

    testWidgets('a provider sets the strings; a label passed directly wins', (
      tester,
    ) async {
      await tester.pumpWidget(
        BeuiLocaleProvider(
          messages: const {
            'sortableList': {'undo': 'Annuler', 'label': 'Provided'},
          },
          child: _list(label: 'Direct'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Annuler'), findsOneWidget);
      expect(find.bySemanticsLabel('Direct'), findsWidgets);
      expect(find.bySemanticsLabel('Provided'), findsNothing);
    });
  });

  group('keyboard alone', () {
    testWidgets('Down, Home, End and Up move; undo restores and speaks', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      final log = <List<_Row>>[];
      await tester.pumpWidget(_Harness(log: log));
      await tester.pumpAndSettle();
      await _tabTo(tester, find.bySemanticsLabel('Reorder Alpha'));

      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await _run(tester, 300);
      expect(log.last.map((r) => r.id).toList(), ['b', 'a', 'c']);
      expect(_spoken(), contains('Alpha moved to position 2 of 3.'));

      await tester.sendKeyEvent(LogicalKeyboardKey.end);
      await _run(tester, 300);
      expect(log.last.map((r) => r.id).toList(), ['b', 'c', 'a']);

      await tester.sendKeyEvent(LogicalKeyboardKey.home);
      await _run(tester, 300);
      expect(log.last.map((r) => r.id).toList(), ['a', 'b', 'c']);

      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await _run(tester, 300);
      expect(log.last.map((r) => r.id).toList(), ['a', 'b', 'c']);

      // Move once more, then undo from the button by keyboard.
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await _run(tester, 300);
      await _tabTo(
        tester,
        find.ancestor(
          of: find.text('Undo reorder'),
          matching: find.byType(TextButton),
        ),
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await _run(tester, 400);
      // Undo returns to the order before the last move.
      expect(log.last.map((r) => r.id).toList(), ['a', 'b', 'c']);
      expect(_spoken(), contains('Previous order restored.'));
      semantics.dispose();
    });

    testWidgets('a disabled list does not move on keys', (tester) async {
      final log = <List<_Row>>[];
      await tester.pumpWidget(
        _list(items: _rows, disabled: true, onChanged: log.add),
      );
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await _run(tester, 200);
      expect(log, isEmpty);
    });
  });

  group('pointer and controlled values', () {
    testWidgets('a pointer press on undo restores after a key move', (
      tester,
    ) async {
      final log = <List<_Row>>[];
      await tester.pumpWidget(_Harness(log: log));
      await tester.pumpAndSettle();
      await _tabTo(tester, find.bySemanticsLabel('Reorder Charlie'));
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await _run(tester, 300);
      expect(log.last.map((r) => r.id).toList(), ['a', 'c', 'b']);
      await tester.tap(find.text('Undo reorder'));
      await _run(tester, 400);
      expect(log.last.map((r) => r.id).toList(), ['a', 'b', 'c']);
    });

    testWidgets('a controlled order that the owner refuses stays put', (
      tester,
    ) async {
      final log = <List<_Row>>[];
      await tester.pumpWidget(_list(items: _rows, onChanged: log.add));
      await tester.pumpAndSettle();
      await _tabTo(tester, find.bySemanticsLabel('Reorder Alpha'));
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await _run(tester, 300);
      expect(log, hasLength(1));
      expect(find.bySemanticsLabel('Reorder Alpha'), findsOneWidget);
      expect(
        tester.getTopLeft(find.text('Alpha')).dy,
        lessThan(tester.getTopLeft(find.text('Bravo')).dy),
      );
    });

    testWidgets('a controlled order going back to null restarts the defaults', (
      tester,
    ) async {
      await tester.pumpWidget(_list(items: const [(id: 'z', label: 'Zulu')]));
      await tester.pumpAndSettle();
      expect(find.text('Zulu'), findsOneWidget);
      await tester.pumpWidget(_list(items: null));
      await tester.pumpAndSettle();
      expect(find.text('Zulu'), findsNothing);
      expect(find.text('Alpha'), findsOneWidget);
    });
  });

  group('layout and motion', () {
    testWidgets('reduced motion moves at once', (tester) async {
      final log = <List<_Row>>[];
      await tester.pumpWidget(_list(reduce: true, onChanged: log.add));
      await tester.pumpAndSettle();
      await _tabTo(tester, find.bySemanticsLabel('Reorder Alpha'));
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump();
      expect(log, hasLength(1));
    });

    testWidgets('disposed mid move', (tester) async {
      final log = <List<_Row>>[];
      await tester.pumpWidget(_Harness(log: log));
      await tester.pumpAndSettle();
      await _tabTo(tester, find.bySemanticsLabel('Reorder Alpha'));
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await _run(tester, 48);
      await tester.pumpWidget(const SizedBox());
      await _run(tester, 400);
      expect(tester.takeException(), isNull);
    });

    testWidgets('text scale 2 at 360 px and right to left move', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(360, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final log = <List<_Row>>[];
      await tester.pumpWidget(
        _list(items: _rows, onChanged: log.add, textScale: 2, rtl: true),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await _tabTo(tester, find.bySemanticsLabel('Reorder Alpha'));
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await _run(tester, 300);
      expect(log, hasLength(1));
      expect(tester.takeException(), isNull);
    });
  });
}

extension on _Harness {
  Widget let(BeuiMessages labels) => _LabelledHarness(log: log, labels: labels);
}

class _LabelledHarness extends StatefulWidget {
  const _LabelledHarness({required this.log, required this.labels});

  final List<List<_Row>> log;
  final BeuiMessages labels;

  @override
  State<_LabelledHarness> createState() => _LabelledHarnessState();
}

class _LabelledHarnessState extends State<_LabelledHarness> {
  List<_Row> _items = List.of(_rows);

  @override
  Widget build(BuildContext context) => _list(
    items: _items,
    labels: widget.labels,
    onChanged: (next) {
      widget.log.add(next);
      setState(() => _items = next);
    },
  );
}
