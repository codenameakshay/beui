import 'package:beui/beui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support.dart';

/// The scroller at [surface], inside the themed app. [textScale] and [reduce]
/// are applied inside the app, where `MaterialApp` cannot reset them.
Widget _host(
  Widget child, {
  Size surface = const Size(400, 280),
  bool reduce = false,
  double textScale = 1,
}) {
  Widget inner = SizedBox(
    width: surface.width,
    height: surface.height,
    child: child,
  );
  if (textScale != 1) {
    // Capture first: see the note in message_bubble_contract_test.dart.
    final scaled = inner;
    inner = Builder(
      builder: (context) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: TextScaler.linear(textScale)),
        child: scaled,
      ),
    );
  }
  return beuiTestApp(inner, reduce: reduce);
}

/// [n] rows of 60px, alternating user and assistant, each an anchor.
Widget _rows(int n, {int from = 0}) => Column(
  mainAxisSize: MainAxisSize.min,
  children: [
    for (var i = from; i < n; i++)
      BeuiMessageScrollerAnchor(
        id: 'm$i',
        from: i.isEven ? BeuiMessageFrom.user : BeuiMessageFrom.assistant,
        label: 'row $i',
        child: SizedBox(
          height: 60,
          child: Align(alignment: Alignment.centerLeft, child: Text('row $i')),
        ),
      ),
  ],
);

/// Presses Tab until the primary focus is the control that owns [target].
Future<void> _tabTo(WidgetTester tester, Finder target) async {
  final element = tester.element(target.first);
  for (var i = 0; i < 30; i++) {
    final primary = FocusManager.instance.primaryFocus;
    // A focus scope above everything would match at once: skip it, so Tab
    // really walks to the control.
    if (primary != null &&
        primary is! FocusScopeNode &&
        _ownsElement(primary, element)) {
      return;
    }
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
  }
  fail('Tab never reached the target');
}

/// Whether [node]'s own widget sits above [element] in the tree.
bool _ownsElement(FocusNode node, Element element) {
  final owner = node.context;
  if (owner == null) return false;
  var found = false;
  element.visitAncestorElements((ancestor) {
    if (ancestor == owner) {
      found = true;
      return false;
    }
    return true;
  });
  return found;
}

/// Scrolls the transcript away from the live edge, as a reader does.
Future<void> _leaveLiveEdge(WidgetTester tester, ScrollController c) async {
  c.jumpTo(0);
  await tester.pump();
  await tester.drag(find.text('row 1'), const Offset(0, 30));
  await tester.pumpAndSettle();
}

void main() {
  group('BeuiMessageScroller contract', () {
    testWidgets('labels name the transcript, the rail and every tick', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        _host(
          BeuiMessageScroller(
            navigation: BeuiMessageScrollerNavigation.rail,
            labels: const {
              'label': 'Verlauf',
              'navigationLabel': 'Nachrichten',
              'goToUser': 'Nutzer {index} von {total}',
              'goToAssistant': 'Antwort {index} von {total}',
            },
            child: _rows(6),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('Verlauf'), findsWidgets);
      expect(find.bySemanticsLabel('Nachrichten'), findsOneWidget);
      expect(find.bySemanticsLabel('Nutzer 1 von 6'), findsOneWidget);
      expect(find.bySemanticsLabel('Antwort 2 von 6'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('the app provider labels the jump button', (tester) async {
      final handle = tester.ensureSemantics();
      final controller = ScrollController();
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        BeuiLocaleProvider(
          messages: const {
            'messageScroller': {'jumpToLatest': 'Nach unten'},
          },
          child: _host(
            BeuiMessageScroller(controller: controller, child: _rows(10)),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await _leaveLiveEdge(tester, controller);
      expect(find.bySemanticsLabel('Nach unten'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('the jump button is named by the same label it shows', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      final controller = ScrollController();
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        _host(BeuiMessageScroller(controller: controller, child: _rows(10))),
      );
      await tester.pumpAndSettle();
      await _leaveLiveEdge(tester, controller);
      expect(find.bySemanticsLabel('Jump to latest'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('streamed output while scrolled away shows the button', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      final controller = ScrollController();
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        _host(BeuiMessageScroller(controller: controller, child: _rows(10))),
      );
      await tester.pumpAndSettle();
      await _leaveLiveEdge(tester, controller);
      expect(find.bySemanticsLabel('Jump to latest'), findsOneWidget);

      // A stream grows the transcript while the reader is away. The button
      // stays, and the reader is not pulled down.
      await tester.pumpWidget(
        _host(BeuiMessageScroller(controller: controller, child: _rows(14))),
      );
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel(RegExp('^Jump to latest')), findsOneWidget);
      expect(controller.offset, lessThan(controller.position.maxScrollExtent));
      handle.dispose();
    });

    testWidgets(
      'the button is reached and pressed by keyboard, then goes away',
      (tester) async {
        final handle = tester.ensureSemantics();
        final controller = ScrollController();
        addTearDown(controller.dispose);
        await tester.pumpWidget(
          _host(BeuiMessageScroller(controller: controller, child: _rows(10))),
        );
        await tester.pumpAndSettle();
        await _leaveLiveEdge(tester, controller);
        final button = find.bySemanticsLabel('Jump to latest');
        expect(button, findsOneWidget);

        await _tabTo(tester, find.byIcon(LucideIcons.arrow_down));
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pumpAndSettle();

        expect(
          controller.offset,
          closeTo(controller.position.maxScrollExtent, 1),
          reason: 'Enter scrolls to the live edge',
        );
        expect(
          find.bySemanticsLabel('Jump to latest'),
          findsNothing,
          reason: 'the button is gone once the reader is back at the edge',
        );
        handle.dispose();
      },
    );

    testWidgets('a tap on the button scrolls to the latest message', (
      tester,
    ) async {
      final controller = ScrollController();
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        _host(BeuiMessageScroller(controller: controller, child: _rows(10))),
      );
      await tester.pumpAndSettle();
      await _leaveLiveEdge(tester, controller);
      await tester.tap(find.byIcon(LucideIcons.arrow_down));
      await tester.pumpAndSettle();
      expect(
        controller.offset,
        closeTo(controller.position.maxScrollExtent, 1),
      );
    });

    testWidgets('the button rises in and settles with no Opacity left behind', (
      tester,
    ) async {
      final controller = ScrollController();
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        _host(BeuiMessageScroller(controller: controller, child: _rows(10))),
      );
      await tester.pumpAndSettle();
      controller.jumpTo(0);
      await tester.pump();
      await tester.drag(find.text('row 1'), const Offset(0, 30));
      await tester.pump(const Duration(milliseconds: 16));

      final icon = find.byIcon(LucideIcons.arrow_down);
      // Mid rise: still under the rest position, and partly transparent.
      await tester.pump(const Duration(milliseconds: 40));
      final rising = tester.widgetList<Transform>(
        find.ancestor(of: icon, matching: find.byType(Transform)),
      );
      expect(
        rising.any((t) => t.transform.getTranslation().y > 0),
        isTrue,
        reason: 'the button rises from 8px below its rest position',
      );
      expect(
        tester
            .widgetList<Opacity>(
              find.ancestor(of: icon, matching: find.byType(Opacity)),
            )
            .map((o) => o.opacity)
            .fold<double>(1, (a, b) => a < b ? a : b),
        lessThan(1),
      );

      await tester.pumpAndSettle();
      expect(
        find.ancestor(of: icon, matching: find.byType(Opacity)),
        findsNothing,
        reason: 'a settled button holds no Opacity layer',
      );
      expect(
        tester
            .widgetList<Transform>(
              find.ancestor(of: icon, matching: find.byType(Transform)),
            )
            .every((t) => t.transform.getTranslation().y == 0),
        isTrue,
        reason: 'and no leftover rise',
      );
    });

    testWidgets('reduced motion: the button fades but does not rise', (
      tester,
    ) async {
      final controller = ScrollController();
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        _host(
          BeuiMessageScroller(controller: controller, child: _rows(10)),
          reduce: true,
        ),
      );
      await tester.pumpAndSettle();
      controller.jumpTo(0);
      await tester.pump();
      await tester.drag(find.text('row 1'), const Offset(0, 30));
      await tester.pump(const Duration(milliseconds: 40));

      final icon = find.byIcon(LucideIcons.arrow_down);
      expect(
        tester
            .widgetList<Transform>(
              find.ancestor(of: icon, matching: find.byType(Transform)),
            )
            .every((t) => t.transform.getTranslation().y == 0),
        isTrue,
        reason: 'movement is dropped under reduced motion',
      );
      expect(
        find.ancestor(of: icon, matching: find.byType(Opacity)),
        findsWidgets,
        reason: 'the fade survives',
      );
    });

    testWidgets('a long programmatic glide never reads as the reader leaving', (
      tester,
    ) async {
      final changes = <bool>[];
      final controller = ScrollController();
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        _host(
          BeuiMessageScroller(
            controller: controller,
            onFollowChange: changes.add,
            child: _rows(10),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // A big append: the glide to the new end is far longer than the
      // threshold, and runs over many frames.
      await tester.pumpWidget(
        _host(
          BeuiMessageScroller(
            controller: controller,
            onFollowChange: changes.add,
            child: _rows(80),
          ),
        ),
      );
      for (var i = 0; i < 40; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      await tester.pumpAndSettle();

      expect(changes, isEmpty, reason: 'the reader never left the live edge');
      expect(
        controller.offset,
        closeTo(controller.position.maxScrollExtent, 1),
      );
    });

    testWidgets('disposal in the middle of a glide throws nothing', (
      tester,
    ) async {
      final controller = ScrollController();
      addTearDown(controller.dispose);
      Widget tree(bool show) => _host(
        show
            ? BeuiMessageScroller(controller: controller, child: _rows(80))
            : const SizedBox.shrink(),
      );
      await tester.pumpWidget(tree(true));
      await tester.pumpAndSettle();
      await tester.pumpWidget(tree(true));
      await tester.pump(const Duration(milliseconds: 16));
      await tester.pumpWidget(tree(false));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });

    testWidgets('text scale 2 at 360px lays out without overflow', (
      tester,
    ) async {
      final controller = ScrollController();
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        _host(
          BeuiMessageScroller(controller: controller, child: _rows(10)),
          surface: const Size(360, 400),
          textScale: 2,
        ),
      );
      await tester.pumpAndSettle();
      await _leaveLiveEdge(tester, controller);
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets('the jump button says how many messages are new', (tester) async {
    Widget app(int n) => _host(BeuiMessageScroller(child: _rows(n)));
    await tester.pumpWidget(app(12));
    await tester.pumpAndSettle();
    await tester.drag(find.byType(BeuiMessageScroller), const Offset(0, 200));
    await tester.pumpAndSettle();
    expect(find.semantics.byLabel('Jump to latest').evaluate(), isNotEmpty);
    await tester.pumpWidget(app(14));
    await tester.pumpAndSettle();
    expect(
      find.semantics
          .byLabel(RegExp(r'^Jump to latest, \d+ new message'))
          .evaluate(),
      isNotEmpty,
    );
  });
}
