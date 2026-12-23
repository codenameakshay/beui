// Contract for the source's timeline changes: translated label and hint, the
// stage-coloured veil that replaces the fade, and a focus ring shown only
// after keyboard input.
import 'package:beui/beui.dart';
import 'package:beui/src/motion/timeline.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support.dart';

const _events = [
  BeuiTimelineEvent(id: 'a', date: '2025-01-10', title: 'Alpha'),
  BeuiTimelineEvent(id: 'b', date: '2025-06-02', title: 'Bravo'),
  BeuiTimelineEvent(id: 'c', date: '2026-03-17', title: 'Charlie'),
];

Widget _timeline({String? semanticLabel, BeuiMessages? labels}) => beuiTestApp(
  width: 800,
  BeuiTimeline(
    events: _events,
    semanticLabel: semanticLabel,
    labels: labels,
  ),
);

void main() {
  test('English messages are the source strings, with every key', () {
    expect(beuiTimelineMessages, {
      'label': 'Timeline',
      'hint': 'Use the left and right arrow keys to move between events.',
    });
  });

  testWidgets('labels translate the name and hint; semanticLabel wins', (
    tester,
  ) async {
    await tester.pumpWidget(
      _timeline(
        labels: const {
          'label': 'Cronología',
          'hint': 'Usa las flechas para moverte.',
        },
      ),
    );
    final node = tester.getSemantics(find.bySemanticsLabel('Cronología'));
    expect(node.hint, 'Usa las flechas para moverte.');

    await tester.pumpWidget(
      _timeline(semanticLabel: 'Historia', labels: const {'label': 'Cronología'}),
    );
    expect(find.bySemanticsLabel('Historia'), findsOneWidget);
    expect(find.bySemanticsLabel('Cronología'), findsNothing);
  });

  testWidgets('side cards are veiled, not faded, so none is an Opacity', (
    tester,
  ) async {
    await tester.pumpWidget(_timeline());
    expect(
      find.descendant(
        of: find.byType(BeuiTimeline),
        matching: find.byType(Opacity),
      ),
      findsNothing,
    );
  });

  testWidgets('focus ring appears for keyboard focus, not for a pointer press', (
    tester,
  ) async {
    final colors = BeuiColors.light();
    bool ringed(Widget w) {
      if (w is! DecoratedBox) return false;
      final decoration = w.decoration;
      if (decoration is! BoxDecoration) return false;
      final border = decoration.border;
      return border is Border &&
          border.top.color == colors.focusRing &&
          border.top.width == 2;
    }

    await tester.pumpWidget(_timeline());
    expect(find.byWidgetPredicate(ringed), findsNothing);

    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    expect(find.byWidgetPredicate(ringed), findsOneWidget);

    await tester.tap(find.text('Bravo'));
    await tester.pump();
    expect(find.byWidgetPredicate(ringed), findsNothing);
  });
}
