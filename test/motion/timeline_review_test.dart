import 'package:beui/beui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support.dart';

List<BeuiTimelineEvent> _events(int count) => [
  for (var i = 0; i < count; i++)
    BeuiTimelineEvent(id: '$i', date: '2025-0${i + 1}-12', title: 'Event $i'),
];

void main() {
  testWidgets('lays out where the width is unbounded', (tester) async {
    await tester.pumpWidget(
      beuiTestApp(
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: BeuiTimeline(events: _events(3), height: 360),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
    expect(tester.getSize(find.byType(BeuiTimeline)), const Size(800, 360));
  });

  testWidgets('a screen reader scroll moves the track both ways', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    final chosen = <String>[];
    await tester.pumpWidget(
      beuiTestApp(
        BeuiTimeline(
          events: _events(5),
          defaultValue: '2',
          height: 360,
          onChanged: chosen.add,
        ),
        width: 800,
      ),
    );
    SemanticsNode? stage;
    bool visit(SemanticsNode node) {
      if (node.getSemanticsData().hasAction(SemanticsAction.scrollLeft)) {
        stage = node;
      }
      node.visitChildren(visit);
      return true;
    }

    final owner = tester.binding.renderViews.first.owner!.semanticsOwner!;
    visit(owner.rootSemanticsNode!);
    expect(stage, isNotNull);
    owner.performAction(stage!.id, SemanticsAction.scrollLeft);
    await tester.pumpAndSettle();
    expect(int.parse(chosen.last), greaterThan(2));
    owner.performAction(stage!.id, SemanticsAction.scrollRight);
    await tester.pumpAndSettle();
    expect(int.parse(chosen.last), lessThan(3));
    handle.dispose();
  });

  testWidgets('events removed under a drag, down to none', (tester) async {
    Widget app(int count) => beuiTestApp(
      BeuiTimeline(events: _events(count), defaultValue: '4', height: 360),
      width: 800,
    );
    await tester.pumpWidget(app(5));
    final drag = await tester.startGesture(const Offset(400, 300));
    await drag.moveBy(const Offset(-40, 0));
    await drag.moveBy(const Offset(-40, 0));
    await tester.pump();
    for (final count in [2, 0]) {
      await tester.pumpWidget(app(count));
      await drag.moveBy(const Offset(30, 0));
      await tester.pump();
      expect(tester.takeException(), isNull);
    }
    await drag.up();
    await tester.pumpAndSettle();
    await tester.pumpWidget(app(3));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    // The drag had chosen event 1 of the two that were left.
    expect(tester.getCenter(find.text('Event 1')).dx, closeTo(400, 120));
  });
}
