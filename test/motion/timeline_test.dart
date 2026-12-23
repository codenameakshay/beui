import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:beui/src/motion/timeline.dart';
import '../support.dart';

const _events = [
  BeuiTimelineEvent(
    id: 'beta',
    date: '2025-06-12',
    title: 'Private beta opens',
  ),
  BeuiTimelineEvent(
    id: 'android',
    date: '2025-08-03',
    title: 'Lumen for Android',
  ),
  BeuiTimelineEvent(id: 'offline', date: '2025-10-14', title: 'Offline drafts'),
  BeuiTimelineEvent(
    id: 'signups',
    date: '2025-11-20',
    title: 'Weekly signups double',
  ),
];

Widget _app({
  String? value,
  String? defaultValue,
  ValueChanged<String>? onChanged,
  bool reduce = false,
  double height = 360,
}) => beuiTestApp(
  BeuiTimeline(
    events: _events,
    value: value,
    defaultValue: defaultValue,
    onChanged: onChanged,
    height: height,
  ),
  reduce: reduce,
  width: 800,
);

void main() {
  group('BeuiTimeline selection', () {
    testWidgets('defaultValue selects the signup milestone', (tester) async {
      await tester.pumpWidget(_app(defaultValue: 'signups'));
      expect(
        find.ancestor(
          of: find.text('Weekly signups double'),
          matching: find.byWidgetPredicate(
            (widget) =>
                widget is Semantics && widget.properties.selected == true,
          ),
        ),
        findsOneWidget,
      );
    });

    testWidgets('controlled selection reports the requested id', (
      tester,
    ) async {
      String? changed;
      await tester.pumpWidget(
        _app(value: 'beta', onChanged: (id) => changed = id),
      );
      await tester.tap(find.text('Lumen for Android'));
      await tester.pump();
      expect(changed, 'android');
      expect(find.text('Lumen for Android'), findsOneWidget);
    });

    testWidgets(
      'uncontrolled selection starts at defaultValue and changes on tap',
      (tester) async {
        await tester.pumpWidget(_app(defaultValue: 'android'));
        final handle = tester.ensureSemantics();
        expect(
          find.ancestor(
            of: find.text('Lumen for Android'),
            matching: find.byWidgetPredicate(
              (widget) =>
                  widget is Semantics && widget.properties.selected == true,
            ),
          ),
          findsOneWidget,
        );
        await tester.tap(find.text('Offline drafts'));
        await tester.pump();
        expect(
          find.ancestor(
            of: find.text('Offline drafts'),
            matching: find.byWidgetPredicate(
              (widget) =>
                  widget is Semantics && widget.properties.selected == true,
            ),
          ),
          findsOneWidget,
        );
        handle.dispose();
      },
    );

    testWidgets('arrow keys move selection and focus', (tester) async {
      String? changed;
      await tester.pumpWidget(
        _app(defaultValue: 'android', onChanged: (id) => changed = id),
      );
      await tester.tap(find.text('Lumen for Android'));
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pumpAndSettle();
      expect(changed, 'offline');
      await tester.sendKeyEvent(LogicalKeyboardKey.end);
      await tester.pumpAndSettle();
      expect(changed, 'signups');
    });

    testWidgets('hovering a card leaves it as it was', (tester) async {
      await tester.pumpWidget(_app(defaultValue: 'beta'));
      final title = find.text('Private beta opens');
      final before = tester.getRect(title);
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer();
      await mouse.moveTo(tester.getCenter(title));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 180));
      expect(tester.getRect(title), before);
    });

    testWidgets('reduced motion snaps directly to the chosen event', (
      tester,
    ) async {
      String? changed;
      await tester.pumpWidget(
        _app(
          defaultValue: 'beta',
          onChanged: (id) => changed = id,
          reduce: true,
        ),
      );
      await tester.tap(find.text('Private beta opens'));
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pump();
      expect(changed, 'android');
      expect(
        tester.getSemantics(
          find.bySemanticsLabel('Aug 3 ’25, Lumen for Android'),
        ),
        isSemantics(isSelected: true),
      );
    });
  });

  group('BeuiTimeline track', () {
    // At 800px a card is 288 wide with a 63.36 gap, so one event is
    // 288 * 0.72 + 63.36 = 270.72px of track, and a neighbour rests
    // 288 * 1.72 / 2 + 63.36 = 311.04px from the centre.
    const step = 270.72;
    const near = 311.04;

    double centre(WidgetTester tester, String title) => tester
        .getCenter(
          find
              .ancestor(of: find.text(title), matching: find.byType(Column))
              .at(1),
        )
        .dx;

    // On the stage, above the cards.
    Offset stage(WidgetTester tester, [double dx = 0]) =>
        tester.getRect(find.byType(BeuiTimeline)).topCenter + Offset(dx, 8);

    testWidgets('a held drag keeps the card under the pointer', (tester) async {
      await tester.pumpWidget(_app(defaultValue: 'beta'));
      final start = centre(tester, 'Private beta opens');
      final gesture = await tester.startGesture(stage(tester));
      await gesture.moveBy(const Offset(-30, 0));
      await tester.pump();
      final grabbed = centre(tester, 'Private beta opens');
      await gesture.moveBy(const Offset(-step / 4, 0));
      // One frame, no settling: the card is already there.
      await tester.pump();
      expect(
        centre(tester, 'Private beta opens') - grabbed,
        closeTo(-near / 4, 0.5),
      );
      expect(grabbed, lessThanOrEqualTo(start));
      await gesture.up();
      await tester.pumpAndSettle();
      expect(centre(tester, 'Private beta opens'), closeTo(start, 0.5));
    });

    testWidgets('a flick carries on past the finger and lands on an event', (
      tester,
    ) async {
      final changes = <String>[];
      await tester.pumpWidget(
        _app(defaultValue: 'beta', onChanged: changes.add),
      );
      await tester.flingFrom(stage(tester, 100), const Offset(-100, 0), 2000);
      expect(changes, isNotEmpty);
      await tester.pumpAndSettle();
      expect(changes.last, isNot('beta'));
      final landed = _events.firstWhere((event) => event.id == changes.last);
      expect(
        centre(tester, landed.title),
        closeTo(tester.getCenter(find.byType(BeuiTimeline)).dx, 0.5),
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('letting go of a caught glide finishes it', (tester) async {
      await tester.pumpWidget(_app(defaultValue: 'beta'));
      await tester.tap(find.text('Lumen for Android'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 80));
      final catcher = await tester.startGesture(stage(tester));
      await tester.pump();
      final held = centre(tester, 'Lumen for Android');
      await tester.pump(const Duration(milliseconds: 200));
      expect(centre(tester, 'Lumen for Android'), held);
      await catcher.up();
      await tester.pumpAndSettle();
      expect(centre(tester, 'Lumen for Android'), closeTo(400, 0.5));
    });

    testWidgets('a sideways wheel moves the track; a vertical one does not', (
      tester,
    ) async {
      final changes = <String>[];
      await tester.pumpWidget(
        _app(defaultValue: 'beta', onChanged: changes.add),
      );
      final mouse = TestPointer(1, PointerDeviceKind.mouse)
        ..hover(stage(tester));
      await tester.sendEventToBinding(mouse.scroll(const Offset(0, 300)));
      await tester.pumpAndSettle();
      expect(changes, isEmpty);
      await tester.sendEventToBinding(mouse.scroll(const Offset(200, 0)));
      await tester.pump();
      expect(changes, ['android']);
      await tester.pump(const Duration(milliseconds: 150));
      await tester.pumpAndSettle();
      expect(centre(tester, 'Lumen for Android'), closeTo(400, 0.5));
    });

    testWidgets('a value set from outside glides there', (tester) async {
      await tester.pumpWidget(_app(value: 'beta'));
      await tester.pumpWidget(_app(value: 'offline'));
      await tester.pump(const Duration(milliseconds: 60));
      expect(centre(tester, 'Offline drafts'), greaterThan(401));
      await tester.pumpAndSettle();
      expect(centre(tester, 'Offline drafts'), closeTo(400, 0.5));
    });

    testWidgets('a screen reader can activate a card by its name', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      String? changed;
      await tester.pumpWidget(
        _app(defaultValue: 'beta', onChanged: (id) => changed = id),
      );
      tester.semantics.tap(
        find.semantics.byLabel('Aug 3 ’25, Lumen for Android'),
      );
      await tester.pumpAndSettle();
      expect(changed, 'android');
      handle.dispose();
    });
  });

  testWidgets('rest-state golden', (tester) async {
    await tester.pumpWidget(_app(defaultValue: 'offline', height: 360));
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(BeuiTimeline),
      matchesGoldenFile('goldens/beui_timeline.png'),
    );
  });
}
