import 'package:beui/beui.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support.dart';

const _collapsedCard = 54.0;

BeuiBouncyAccordionItem _row(String id, {bool disabled = false}) =>
    BeuiBouncyAccordionItem(
      id: id,
      title: Text('Title ${id.toUpperCase()}'),
      description: Text(
        'Description ${id.toUpperCase()} with a few words so it wraps on a '
        'narrow card.',
      ),
      disabled: disabled,
    );

/// The card that holds row [id]: the nearest card-coloured box above its title.
Rect _card(WidgetTester tester, String id, Color card) => tester.getRect(
  find
      .ancestor(
        of: find.text('Title ${id.toUpperCase()}'),
        matching: find.byWidgetPredicate(
          (w) =>
              w is Container &&
              w.decoration is BoxDecoration &&
              (w.decoration as BoxDecoration).color == card,
        ),
      )
      .first,
);

/// Keyboard focus draws the trigger's 2px outline as a foreground border.
Iterable<Container> _outlines(WidgetTester tester) => tester
    .widgetList<Container>(
      find.byWidgetPredicate(
        (w) =>
            w is Container &&
            w.foregroundDecoration is BoxDecoration &&
            ((w.foregroundDecoration! as BoxDecoration).border?.top.width ??
                    0) ==
                2,
      ),
    );

Future<void> _frames(WidgetTester tester, int ms) async {
  for (var t = 0; t < ms; t += 16) {
    await tester.pump(const Duration(milliseconds: 16));
  }
}

Future<void> _tabToTrigger(WidgetTester tester, String title) async {
  for (var i = 0; i < 8; i++) {
    if (Focus.of(tester.element(find.text(title))).hasPrimaryFocus) return;
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
  }
}

void main() {
  final colors = BeuiColors.light();

  testWidgets('the title is 16px and the description 14px', (tester) async {
    await tester.pumpWidget(
      beuiTestApp(
        BeuiBouncyAccordion(items: [_row('a')], defaultValue: 'a'),
        width: 360,
      ),
    );
    await tester.pumpAndSettle();
    expect(
      DefaultTextStyle.of(tester.element(find.text('Title A'))).style.fontSize,
      16,
    );
    expect(
      DefaultTextStyle.of(
        tester.element(find.textContaining('Description A')),
      ).style.fontSize,
      14,
    );
  });

  testWidgets('no row overlaps the one above it, sampled every frame while it '
      'opens and closes', (tester) async {
    await tester.pumpWidget(
      beuiTestApp(
        BeuiBouncyAccordion(items: [_row('a'), _row('b'), _row('c')]),
        width: 360,
      ),
    );
    await tester.pumpAndSettle();

    Future<void> expectStacked(int ms) async {
      for (var t = 0; t <= ms; t += 16) {
        final a = _card(tester, 'a', colors.card);
        final b = _card(tester, 'b', colors.card);
        final c = _card(tester, 'c', colors.card);
        expect(b.top, greaterThanOrEqualTo(a.bottom - 0.5), reason: 'b @$t');
        expect(c.top, greaterThanOrEqualTo(b.bottom - 0.5), reason: 'c @$t');
        await tester.pump(const Duration(milliseconds: 16));
      }
    }

    await tester.tap(find.text('Title A'));
    await expectStacked(1200);
    await tester.pumpAndSettle();
    expect(_card(tester, 'a', colors.card).height, greaterThan(_collapsedCard));

    await tester.tap(find.text('Title A'));
    await expectStacked(1200);
    await tester.pumpAndSettle();
    expect(_card(tester, 'a', colors.card).height, closeTo(_collapsedCard, 1));
  });

  testWidgets('the card holds its open panel, so its fill grows with it', (
    tester,
  ) async {
    await tester.pumpWidget(
      beuiTestApp(
        BeuiBouncyAccordion(items: [_row('a')], defaultValue: 'a'),
        width: 360,
      ),
    );
    await tester.pumpAndSettle();
    final card = _card(tester, 'a', colors.card);
    final text = tester.getRect(find.textContaining('Description A'));
    expect(card.bottom, greaterThanOrEqualTo(text.bottom));
    expect(card.height, greaterThan(_collapsedCard));
  });

  testWidgets('reversing mid-animation ends closed with nothing left open', (
    tester,
  ) async {
    await tester.pumpWidget(
      beuiTestApp(BeuiBouncyAccordion(items: [_row('a')]), width: 360),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Title A'));
    await _frames(tester, 100);
    await tester.tap(find.text('Title A'));
    await tester.pumpAndSettle();
    expect(_card(tester, 'a', colors.card).height, closeTo(_collapsedCard, 1));
  });

  testWidgets('switching rows mid-animation leaves only the new row open', (
    tester,
  ) async {
    await tester.pumpWidget(
      beuiTestApp(
        BeuiBouncyAccordion(items: [_row('a'), _row('b')], defaultValue: 'a'),
        width: 360,
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Title B'));
    await _frames(tester, 100);
    await tester.pumpAndSettle();
    expect(_card(tester, 'a', colors.card).height, closeTo(_collapsedCard, 1));
    expect(
      _card(tester, 'b', colors.card).height,
      greaterThan(_collapsedCard),
    );
  });

  testWidgets('keyboard alone opens a row and draws the outline; a pointer '
      'press draws none', (tester) async {
    await tester.pumpWidget(
      beuiTestApp(BeuiBouncyAccordion(items: [_row('a')]), width: 360),
    );
    await tester.pumpAndSettle();
    expect(_outlines(tester), isEmpty);

    await _tabToTrigger(tester, 'Title A');
    await tester.pumpAndSettle();
    expect(_outlines(tester), hasLength(1));
    final outline =
        _outlines(tester).single.foregroundDecoration! as BoxDecoration;
    expect(outline.borderRadius, BorderRadius.circular(14));
    expect(
      (outline.border! as Border).top.color,
      colors.mutedForeground,
    );

    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(_card(tester, 'a', colors.card).height, greaterThan(_collapsedCard));

    // A pointer press moves focus without drawing the outline.
    final pointer = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await pointer.addPointer(location: Offset.zero);
    await pointer.down(tester.getCenter(find.text('Title A')));
    await pointer.up();
    await tester.pumpAndSettle();
    expect(_outlines(tester), isEmpty);
    await pointer.removePointer();
  });

  testWidgets('a closed panel cannot be reached by a screen reader or a Tab', (
    tester,
  ) async {
    await tester.pumpWidget(
      beuiTestApp(
        BeuiBouncyAccordion(
          items: const [
            BeuiBouncyAccordionItem(
              id: 'a',
              title: Text('Title A'),
              description: TextButton(
                onPressed: null,
                child: Text('Hidden action'),
              ),
            ),
          ],
        ),
        width: 360,
      ),
    );
    await tester.pumpAndSettle();
    expect(
      find.semantics.byPredicate((n) => n.label == 'Hidden action'),
      findsNothing,
    );
  });

  testWidgets('a controlled value going back to null closes every row', (
    tester,
  ) async {
    late StateSetter rebuild;
    String? value = 'a';
    await tester.pumpWidget(
      beuiTestApp(
        StatefulBuilder(
          builder: (context, setState) {
            rebuild = setState;
            return BeuiBouncyAccordion(
              items: [_row('a'), _row('b')],
              value: value,
            );
          },
        ),
        width: 360,
      ),
    );
    await tester.pumpAndSettle();
    expect(
      _card(tester, 'a', colors.card).height,
      greaterThan(_collapsedCard),
    );

    rebuild(() => value = null);
    await tester.pumpAndSettle();
    expect(_card(tester, 'a', colors.card).height, closeTo(_collapsedCard, 1));
    expect(_card(tester, 'b', colors.card).height, closeTo(_collapsedCard, 1));
  });

  testWidgets('disposing while a row is still moving throws nothing', (
    tester,
  ) async {
    await tester.pumpWidget(
      beuiTestApp(BeuiBouncyAccordion(items: [_row('a')]), width: 360),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Title A'));
    await _frames(tester, 64);
    await tester.pumpWidget(const SizedBox());
    await _frames(tester, 400);
    expect(tester.takeException(), isNull);
  });

  testWidgets('at text scale 2 in a 360px column nothing overflows', (
    tester,
  ) async {
    await tester.pumpWidget(
      beuiTestApp(
        Builder(
          builder: (context) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: const TextScaler.linear(2),
            ),
            child: BeuiBouncyAccordion(
              items: [_row('a')],
              defaultValue: 'a',
            ),
          ),
        ),
        width: 360,
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('Title A'), findsOneWidget);
  });

  testWidgets('right to left, a tap still opens the row', (tester) async {
    await tester.pumpWidget(
      beuiTestApp(
        Directionality(
          textDirection: TextDirection.rtl,
          child: BeuiBouncyAccordion(items: [_row('a')]),
        ),
        width: 360,
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Title A'));
    await tester.pumpAndSettle();
    expect(_card(tester, 'a', colors.card).height, greaterThan(_collapsedCard));
  });
}
