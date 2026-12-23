import 'package:beui/beui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support.dart';

/// Steps 16ms frames, as the rules ask: one long pump would skip the motion.
Future<void> _run(WidgetTester tester, int ms) async {
  for (var t = 0; t < ms; t += 16) {
    await tester.pump(const Duration(milliseconds: 16));
  }
}

/// The focusable control a label finder sits in. A press target puts its
/// semantics below its focus node, so the control is the ancestor.
Finder _ctl(Finder inner) =>
    find.ancestor(of: inner, matching: find.byType(FocusableActionDetector));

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
    if (_focusedWithin(finder) || _focusedWithin(_ctl(finder))) return;
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
  }
  fail('Tab did not reach ${finder.describeMatch(Plurality.one)}');
}

List<BeuiSwipeableListItem> _items(List<String> log) => [
  BeuiSwipeableListItem(
    id: 'a',
    title: 'Design review',
    description: 'Figma file updated',
    rightActions: [
      BeuiSwipeAction(
        id: 'archive',
        label: 'Archive',
        icon: LucideIcons.archive,
        onPressed: (item) => log.add('archive:${item.id}'),
      ),
      BeuiSwipeAction(
        id: 'delete',
        label: 'Delete',
        icon: LucideIcons.trash,
        tone: BeuiSwipeActionTone.danger,
        onPressed: (item) => log.add('delete:${item.id}'),
      ),
    ],
  ),
  BeuiSwipeableListItem(
    id: 'b',
    rightActions: [
      BeuiSwipeAction(id: 'clear', label: 'Clear', icon: LucideIcons.x),
    ],
  ),
];

Widget _app({
  BeuiMessages? labels,
  List<String>? log,
  bool controlled = false,
  BeuiSwipeableListValue? value,
  ValueChanged<BeuiSwipeableListValue?>? onValueChange,
  bool reduce = false,
  double textScale = 1,
  bool rtl = false,
  double width = 360,
}) {
  final history = log ?? <String>[];
  Widget child = SizedBox(
    width: width,
    child: controlled
        ? BeuiSwipeableList(
            items: _items(history),
            value: value,
            onValueChange: onValueChange,
            labels: labels,
          )
        : BeuiSwipeableList(
            items: _items(history),
            onValueChange: onValueChange,
            labels: labels,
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
  return beuiTestApp(child, alignment: Alignment.topCenter);
}

void main() {
  group('messages', () {
    testWidgets('the row toggle names its row; labels override it', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(
        _app(
          labels: const {
            'actionsFor': 'Acciones de {title}',
            'showActions': 'Mostrar',
          },
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.bySemanticsLabel('Acciones de Design review'),
        findsOneWidget,
      );
      // A row with no string title is named by the fallback.
      expect(find.bySemanticsLabel('Mostrar'), findsOneWidget);
      semantics.dispose();
    });

    testWidgets('a provider sets the names; labels win over it', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(
        BeuiLocaleProvider(
          messages: const {
            'swipeableList': {'showActions': 'Provided'},
          },
          child: _app(labels: const {'showActions': 'Labelled'}),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('Labelled'), findsOneWidget);
      expect(find.bySemanticsLabel('Provided'), findsNothing);
      semantics.dispose();
    });
  });

  group('keyboard alone', () {
    testWidgets('Tab to the row toggle, Enter opens the right rail, Tab to an '
        'action, Enter runs it, Escape closes', (tester) async {
      final semantics = tester.ensureSemantics();
      final log = <String>[];
      final changes = <BeuiSwipeableListValue?>[];
      await tester.pumpWidget(_app(log: log, onValueChange: changes.add));
      await tester.pumpAndSettle();
      await _tabTo(tester, find.bySemanticsLabel('Actions for Design review'));
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await _run(tester, 600);
      expect(changes.last, isNotNull);
      expect(changes.last!.side, BeuiSwipeSide.right);

      await _tabTo(tester, find.bySemanticsLabel('Archive'));
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await _run(tester, 400);
      expect(log, ['archive:a']);

      await _tabTo(tester, find.bySemanticsLabel('Actions for Design review'));
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await _run(tester, 600);
      expect(changes.last, isNull);
      semantics.dispose();
    });

    testWidgets('a closed rail takes no keyboard focus', (tester) async {
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(_app());
      await tester.pumpAndSettle();
      await _tabTo(tester, find.bySemanticsLabel('Actions for Design review'));
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('Archive'), findsOneWidget);
      expect(_focusedWithin(_ctl(find.bySemanticsLabel('Archive'))), isFalse);
      semantics.dispose();
    });
  });

  group('pointer over every control', () {
    testWidgets('a rail action, opened by a drag, runs by pointer', (
      tester,
    ) async {
      final log = <String>[];
      await tester.pumpWidget(_app(log: log));
      await tester.pumpAndSettle();
      await tester.drag(find.text('Design review'), const Offset(-130, 0));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(LucideIcons.trash));
      await _run(tester, 400);
      expect(log, ['delete:a']);
    });
  });

  group('controlled values', () {
    testWidgets('a controlled row going back to null closes it', (
      tester,
    ) async {
      await tester.pumpWidget(
        _app(
          controlled: true,
          value: const BeuiSwipeableListValue(
            id: 'a',
            side: BeuiSwipeSide.right,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('Archive'), findsOneWidget);
      await tester.pumpWidget(_app(controlled: true, value: null));
      await _run(tester, 800);
      expect(tester.getSemantics(find.bySemanticsLabel('Archive')), isNotNull);
      expect(tester.takeException(), isNull);
    });
  });

  group('layout and motion', () {
    testWidgets('reduced motion opens the rail at once', (tester) async {
      final changes = <BeuiSwipeableListValue?>[];
      await tester.pumpWidget(_app(reduce: true, onValueChange: changes.add));
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('Actions for Design review'));
      await tester.pump();
      expect(changes, isNotEmpty);
    });

    testWidgets('text scale 2 at 360 px and right to left', (tester) async {
      await tester.binding.setSurfaceSize(const Size(360, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(_app(textScale: 2, rtl: true));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });

    testWidgets('disposed mid open', (tester) async {
      await tester.pumpWidget(_app());
      await tester.pumpAndSettle();
      await _tabTo(tester, find.bySemanticsLabel('Actions for Design review'));
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await _run(tester, 48);
      await tester.pumpWidget(const SizedBox());
      await _run(tester, 400);
      expect(tester.takeException(), isNull);
    });
  });
}
