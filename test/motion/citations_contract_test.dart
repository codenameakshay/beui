import 'package:beui/beui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support.dart';

final _items = [
  for (var i = 1; i <= 8; i++)
    BeuiCitationItem(
      id: 'c$i',
      title: Text('Title $i'),
      domain: Text('site$i.example'),
      onTap: () {},
    ),
];

final _plain = [
  for (var i = 1; i <= 8; i++)
    BeuiCitationItem(id: 'c$i', title: Text('Title $i')),
];

/// The expanded flag of the header button whose name starts "Sources, ".
bool? _sourcesExpanded(WidgetTester tester) {
  final header = tester
      .widgetList<Semantics>(find.byType(Semantics))
      .where((s) => (s.properties.label ?? '').startsWith('Sources, '))
      .toList();
  expect(header, hasLength(1));
  return header.single.properties.expanded;
}

/// The marker that links to citation [n] in the panels below.
Finder _marker(int n) =>
    find.byWidgetPredicate((w) => w is BeuiCitation && w.citationId == 'c$n');

/// The citations, with [above] placed before the panel, in the themed app.
/// [textScale] and [reduce] are applied inside the app, where `MaterialApp`
/// cannot reset them.
Widget _host({
  required Widget child,
  Size surface = const Size(400, 400),
  bool reduce = false,
  double textScale = 1,
  TextDirection? direction,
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
  if (direction != null) {
    inner = Directionality(textDirection: direction, child: inner);
  }
  return beuiTestApp(inner, reduce: reduce);
}

/// A marker row above a panel of [citations], sharing [prefix].
Widget _panel({
  List<BeuiCitationItem>? citations,
  String prefix = 'p',
  bool defaultOpen = false,
  Map<String, String>? labels,
  ValueChanged<BeuiCitationItem>? onCitationTap,
}) => Column(
  mainAxisSize: MainAxisSize.min,
  crossAxisAlignment: CrossAxisAlignment.start,
  children: [
    Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Text('See'),
        BeuiCitation(citationId: 'c5', idPrefix: prefix),
        const Text('and'),
        BeuiCitation(citationId: 'c2', idPrefix: prefix),
      ],
    ),
    BeuiCitations(
      citations: citations ?? _items,
      idPrefix: prefix,
      defaultOpen: defaultOpen,
      labels: labels,
      onCitationTap: onCitationTap,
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

/// The background of the row titled [title]: the colour of the surface that
/// wraps it.
Color _rowFill(WidgetTester tester, String title) {
  final boxes = tester.widgetList<AnimatedContainer>(
    find.ancestor(
      of: find.text(title),
      matching: find.byType(AnimatedContainer),
    ),
  );
  final decoration = boxes.first.decoration! as BoxDecoration;
  return decoration.color!;
}

void main() {
  group('BeuiCitations contract', () {
    testWidgets('labels name the header and the markers of their list', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        _host(
          child: _panel(
            labels: const {
              'title': 'Quellen',
              'viewCitation': 'Quelle {index}',
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Quellen'), findsOneWidget);
      expect(find.bySemanticsLabel('Quelle 5'), findsOneWidget);
      expect(find.bySemanticsLabel('Quelle 2'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('the app provider labels the header', (tester) async {
      await tester.pumpWidget(
        BeuiLocaleProvider(
          messages: const {
            'citations': {'title': 'Fonti'},
          },
          child: _host(child: _panel()),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Fonti'), findsOneWidget);
    });

    testWidgets(
      'a marker pressed while the list is folded opens it and lights its row',
      (tester) async {
        final handle = tester.ensureSemantics();
        await tester.pumpWidget(_host(child: _panel()));
        await tester.pumpAndSettle();
        expect(_sourcesExpanded(tester), isFalse);

        await tester.tap(_marker(5));
        await tester.pumpAndSettle();

        expect(
          _sourcesExpanded(tester),
          isTrue,
          reason: 'the marker opened the folded list',
        );
        expect(
          _rowFill(tester, 'Title 5').a,
          closeTo(0.07, 0.01),
          reason: 'the row the marker led to is lit',
        );
        expect(_rowFill(tester, 'Title 4').a, lessThan(0.01));
        handle.dispose();
      },
    );

    testWidgets('following a second marker moves the lit row', (tester) async {
      await tester.pumpWidget(_host(child: _panel(defaultOpen: true)));
      await tester.pumpAndSettle();
      await tester.tap(_marker(5));
      await tester.pumpAndSettle();
      expect(_rowFill(tester, 'Title 5').a, closeTo(0.07, 0.01));

      await tester.tap(_marker(2));
      await tester.pumpAndSettle();
      expect(_rowFill(tester, 'Title 2').a, closeTo(0.07, 0.01));
      expect(_rowFill(tester, 'Title 5').a, lessThan(0.01));
    });

    testWidgets('a row that cannot be tapped is still lit by its marker', (
      tester,
    ) async {
      await tester.pumpWidget(
        _host(child: _panel(citations: _plain, defaultOpen: true)),
      );
      await tester.pumpAndSettle();
      await tester.tap(_marker(5));
      await tester.pumpAndSettle();
      expect(_rowFill(tester, 'Title 5').a, closeTo(0.07, 0.01));
    });

    testWidgets(
      'the row is brought into view by the least scroll that shows it',
      (tester) async {
        final controller = ScrollController();
        addTearDown(controller.dispose);
        await tester.pumpWidget(
          _host(
            surface: const Size(400, 300),
            child: SingleChildScrollView(
              controller: controller,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // The marker sits at the top; the panel is far below it.
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text('See'),
                      BeuiCitation(citationId: 'c5', idPrefix: 'p'),
                    ],
                  ),
                  const SizedBox(height: 600),
                  BeuiCitations(citations: _items, idPrefix: 'p'),
                  const SizedBox(height: 600),
                ],
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(controller.offset, 0);

        await tester.tap(_marker(5));
        await tester.pumpAndSettle();

        final viewport = tester.getRect(find.byType(SingleChildScrollView));
        final row = tester.getRect(find.text('Title 5'));
        expect(row.top, greaterThanOrEqualTo(viewport.top - 0.5));
        expect(row.bottom, lessThanOrEqualTo(viewport.bottom + 0.5));
        // Minimal: the row's bottom edge meets the viewport's bottom, not its
        // middle or top.
        // The text sits a few pixels above the row's own bottom edge.
        expect(
          viewport.bottom - row.bottom,
          closeTo(0, 12),
          reason: 'scrolled no further than the row needed',
        );
        expect(controller.offset, greaterThan(0));
      },
    );

    testWidgets('a row already in view is not scrolled at all', (tester) async {
      final controller = ScrollController();
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        _host(
          surface: const Size(400, 300),
          child: SingleChildScrollView(
            controller: controller,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text('See'),
                    BeuiCitation(citationId: 'c5', idPrefix: 'p'),
                  ],
                ),
                BeuiCitations(
                  citations: _items,
                  idPrefix: 'p',
                  defaultOpen: true,
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(_marker(5));
      await tester.pumpAndSettle();
      expect(controller.offset, 0, reason: 'the row was already visible');
    });

    testWidgets('reduced motion brings the row into view in one frame', (
      tester,
    ) async {
      final controller = ScrollController();
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        _host(
          reduce: true,
          surface: const Size(400, 300),
          child: SingleChildScrollView(
            controller: controller,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text('See'),
                    BeuiCitation(citationId: 'c5', idPrefix: 'p'),
                  ],
                ),
                const SizedBox(height: 600),
                BeuiCitations(citations: _items, idPrefix: 'p'),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(_marker(5));
      await tester.pump(const Duration(milliseconds: 16));
      await tester.pump(const Duration(milliseconds: 16));
      final viewport = tester.getRect(find.byType(SingleChildScrollView));
      final row = tester.getRect(find.text('Title 5'));
      expect(row.bottom, lessThanOrEqualTo(viewport.bottom + 0.5));
    });

    testWidgets('Tab and Enter open a folded list from its marker', (
      tester,
    ) async {
      await tester.pumpWidget(_host(child: _panel()));
      await tester.pumpAndSettle();
      await _tabTo(
        tester,
        find.descendant(of: _marker(5), matching: find.byType(Text)),
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(_rowFill(tester, 'Title 5').a, closeTo(0.07, 0.01));
    });

    testWidgets('a marker is a round foreground tint at 11px medium', (
      tester,
    ) async {
      await tester.pumpWidget(_host(child: _panel()));
      await tester.pumpAndSettle();
      final badge = find.text('5');
      final container = tester.widget<Container>(
        find.ancestor(of: badge.first, matching: find.byType(Container)).first,
      );
      final decoration = container.decoration! as BoxDecoration;
      expect(decoration.borderRadius, BorderRadius.circular(999));
      expect(
        decoration.color!.a,
        closeTo(0.07, 0.01),
        reason: 'bg-foreground/[0.07]',
      );
      final text = tester.widget<Text>(badge.first);
      expect(text.style!.fontSize, 11);
      expect(text.style!.fontWeight, FontWeight.w500);
    });

    testWidgets('the row number and the header count are round, 11px, medium', (
      tester,
    ) async {
      await tester.pumpWidget(_host(child: _panel(defaultOpen: true)));
      await tester.pumpAndSettle();
      final numberText = tester.widget<Text>(find.text('3'));
      expect(numberText.style!.fontSize, 11);
      expect(numberText.style!.fontWeight, FontWeight.w500);
      final count = tester.widget<Text>(find.text('8').first);
      expect(count.style!.fontSize, 11);
      expect(count.style!.fontWeight, FontWeight.w500);
    });

    testWidgets('text scale 2 at 360px lays out without overflow', (
      tester,
    ) async {
      // The default test view is 600px tall, which the scaffold would clamp the
      // panel to. Give the view room for eight rows at twice the type size.
      tester.view.physicalSize = const Size(800, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        _host(
          surface: const Size(360, 1400),
          textScale: 2,
          child: _panel(citations: _items),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(_marker(5));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });

    testWidgets('RTL lays the marker and rows out without overflow', (
      tester,
    ) async {
      await tester.pumpWidget(
        _host(direction: TextDirection.rtl, child: _panel(defaultOpen: true)),
      );
      await tester.pumpAndSettle();
      await tester.tap(_marker(2));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(_rowFill(tester, 'Title 2').a, closeTo(0.07, 0.01));
    });

    testWidgets('disposal in the middle of a scroll throws nothing', (
      tester,
    ) async {
      final controller = ScrollController();
      addTearDown(controller.dispose);
      Widget tree(bool show) => _host(
        surface: const Size(400, 300),
        child: show
            ? SingleChildScrollView(
                controller: controller,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Text('See'),
                        BeuiCitation(citationId: 'c5', idPrefix: 'p'),
                      ],
                    ),
                    const SizedBox(height: 600),
                    BeuiCitations(citations: _items, idPrefix: 'p'),
                  ],
                ),
              )
            : const SizedBox.shrink(),
      );
      await tester.pumpWidget(tree(true));
      await tester.pumpAndSettle();
      await tester.tap(_marker(5));
      await tester.pump(const Duration(milliseconds: 16));
      await tester.pumpWidget(tree(false));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets('a list gives its labels to a marker above it, and lets go', (
    tester,
  ) async {
    Widget app({required bool list}) => beuiTestApp(
      Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const BeuiCitation(citationId: 'a', idPrefix: 'late', index: 1),
          if (list)
            const BeuiCitations(
              idPrefix: 'late',
              labels: {'viewCitation': 'Voir la source {index}'},
              citations: [BeuiCitationItem(id: 'a', title: Text('A'))],
            ),
        ],
      ),
      width: 360,
    );
    await tester.pumpWidget(app(list: true));
    await tester.pumpAndSettle();
    expect(find.semantics.byLabel('Voir la source 1').evaluate(), isNotEmpty);
    await tester.pumpWidget(app(list: false));
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(app(list: false));
    await tester.pumpAndSettle();
    expect(find.semantics.byLabel('View citation 1').evaluate(), isNotEmpty);
  });
}
