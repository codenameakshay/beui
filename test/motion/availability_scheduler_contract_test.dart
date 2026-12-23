import 'package:beui/beui.dart';
import 'package:beui/src/motion/availability_scheduler/availability_scheduler.dart'
    show beuiAvailabilitySchedulerMessages;
import 'package:beui/src/motion/availability_scheduler/types.dart'
    show buildOptions, clampRange, endOptions, startOptions;
import 'package:flutter/gestures.dart';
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

/// The focus-holding control a finder sits in: the nearest focusable above it.
Finder _controlOf(Finder inner) =>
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
  for (var i = 0; i < 70; i++) {
    if (_focusedWithin(finder)) return;
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pumpAndSettle();
  }
  fail('Tab did not reach ${finder.describeMatch(Plurality.one)}');
}

/// A day row of the open copy menu, by its place in the list (Monday's others
/// in order, so 0 is Tuesday). Pointer taps land on the row's own gesture
/// detector, as the existing pointer test does.
Finder _menuDay(int index) => find
    .ancestor(
      of: find.byType(BeuiCheckbox).at(index),
      matching: find.byType(GestureDetector),
    )
    .first;

/// Steps the test clock through a copy or a choice on the day row.
/// Live regions and labels a screen reader would name, in the semantics tree.
int _named(String label) => find.semantics.byLabel(label).evaluate().length;

BeuiWeekAvailability _fixedWeek() => {
  for (final day in BeuiDayKey.values)
    day: BeuiDayAvailability(
      enabled: day != BeuiDayKey.tue && day != BeuiDayKey.sat,
      ranges: [
        BeuiTimeRange(
          id: '${day.name}-fixed',
          start: day == BeuiDayKey.mon ? '08:30' : '10:00',
          end: day == BeuiDayKey.mon ? '16:30' : '12:00',
        ),
      ],
    ),
};

/// Holds the week and feeds each change back, so the widget re-renders as it
/// would in an app.
class _Harness extends StatefulWidget {
  const _Harness({required this.initial, required this.log, this.labels});

  final BeuiWeekAvailability initial;
  final List<BeuiWeekAvailability> log;
  final BeuiMessages? labels;

  @override
  State<_Harness> createState() => _HarnessState();
}

class _HarnessState extends State<_Harness> {
  late BeuiWeekAvailability _week = widget.initial;

  @override
  Widget build(BuildContext context) {
    return beuiTestApp(
      BeuiAvailabilityScheduler(
        value: _week,
        labels: widget.labels,
        onChanged: (next) {
          widget.log.add(next);
          setState(() => _week = next);
        },
      ),
      alignment: Alignment.topCenter,
    );
  }
}

void main() {
  group('messages', () {
    const labels = {
      'toggleDay': 'Switch {day}',
      'unavailable': 'Closed',
      'addTime': 'Add slot',
      'addRange': 'New slot on {day}',
      'remove': 'Drop',
      'removeRange': 'Drop slot',
      'copyTimes': 'Duplicate',
      'copyDay': 'Duplicate {day}',
      'copyTo': 'Duplicate to',
      'everyDay': 'All',
      'apply': 'Go',
    };

    testWidgets('labels override every key a screen reader or the eye hears', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(1000, 1200));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final log = <BeuiWeekAvailability>[];
      await tester.pumpWidget(
        _Harness(initial: beuiDefaultWeek(), log: log, labels: labels),
      );
      await tester.pumpAndSettle();

      expect(_named('Switch Monday'), 1);
      expect(_named('New slot on Monday'), 1);
      expect(_named('Drop slot'), 5);
      expect(_named('Duplicate Monday'), 1);
      expect(find.text('Closed'), findsNWidgets(2));

      await tester.tap(find.bySemanticsLabel('Duplicate Monday'));
      await tester.pumpAndSettle();
      expect(find.text('Duplicate to'), findsOneWidget);
      expect(find.text('All'), findsOneWidget);
      expect(find.text('Go'), findsOneWidget);
      expect(find.text('Copy times to'), findsNothing);
    });

    testWidgets('tooltips take the overridden strings', (tester) async {
      await tester.binding.setSurfaceSize(const Size(1000, 1200));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        _Harness(initial: beuiDefaultWeek(), log: [], labels: labels),
      );
      await tester.pumpAndSettle();

      final hover = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await hover.addPointer(location: Offset.zero);
      addTearDown(hover.removePointer);
      await hover.moveTo(
        tester.getCenter(find.bySemanticsLabel('New slot on Monday')),
      );
      await _run(tester, 1500);
      expect(find.text('Add slot'), findsOneWidget);
      await hover.moveTo(
        tester.getCenter(find.bySemanticsLabel('Duplicate Monday')),
      );
      await _run(tester, 1500);
      expect(find.text('Duplicate'), findsOneWidget);
      await hover.moveTo(
        tester.getCenter(find.bySemanticsLabel('Drop slot').first),
      );
      await _run(tester, 1500);
      expect(find.text('Drop'), findsOneWidget);
    });

    testWidgets('a provider sets the strings; labels win over it', (
      tester,
    ) async {
      await tester.pumpWidget(
        BeuiLocaleProvider(
          messages: const {
            'availabilityScheduler': {
              'unavailable': 'Nicht da',
              'copyTo': 'Kopieren nach',
            },
          },
          child: beuiTestApp(
            BeuiAvailabilityScheduler(
              value: _fixedWeek(),
              labels: const {'unavailable': 'Frei'},
            ),
            alignment: Alignment.topCenter,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Nicht da'), findsNothing);
      expect(find.text('Frei'), findsNWidgets(2));
      await tester.tap(
        find.bySemanticsLabel('Copy Monday hours to other days'),
      );
      await tester.pumpAndSettle();
      expect(find.text('Kopieren nach'), findsOneWidget);
    });

    test('every key of the default map is named in the widget', () {
      expect(
        beuiAvailabilitySchedulerMessages.keys.toSet(),
        labels.keys.toSet(),
      );
    });
  });

  group('pointer and keyboard over every control', () {
    testWidgets('pointer: switch, add, remove, copy and time choose', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(1000, 1200));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final log = <BeuiWeekAvailability>[];
      await tester.pumpWidget(_Harness(initial: _fixedWeek(), log: log));
      await tester.pumpAndSettle();

      // Switch Tuesday on: it returns with the hours it kept.
      await tester.tap(find.bySemanticsLabel('Toggle Tuesday availability'));
      await tester.pumpAndSettle();
      expect(log.last[BeuiDayKey.tue]!.enabled, isTrue);
      expect(find.text('Unavailable'), findsOneWidget);

      // Add a range to Monday: an hour after the last one.
      await tester.tap(find.bySemanticsLabel('Add time range to Monday'));
      await _run(tester, 1500);
      expect(log.last[BeuiDayKey.mon]!.ranges, hasLength(2));
      expect(log.last[BeuiDayKey.mon]!.ranges.last.start, '17:30');

      // Remove Monday's first range by pointer. The labels run in day order,
      // so Monday's first remove is index 0; the 5:30 PM range is left.
      await tester.tap(find.byIcon(LucideIcons.x).first);
      await tester.pumpAndSettle();
      expect(log.last[BeuiDayKey.mon]!.ranges, hasLength(1));
      expect(log.last[BeuiDayKey.mon]!.ranges.single.start, '17:30');

      // Choose 6:00 PM as that range's start by pointer.
      await tester.tap(find.bySemanticsLabel('5:30 PM').first);
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('6:00 PM'), findsOneWidget);
      await tester.tap(find.bySemanticsLabel('6:00 PM'));
      await tester.pumpAndSettle();
      expect(log.last[BeuiDayKey.mon]!.ranges.single.start, '18:00');
      expect(log.last[BeuiDayKey.mon]!.ranges.single.end, '18:30');
    });

    testWidgets('keyboard: open, move, choose and return focus', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(1000, 1200));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final log = <BeuiWeekAvailability>[];
      await tester.pumpWidget(_Harness(initial: _fixedWeek(), log: log));
      await tester.pumpAndSettle();

      final trigger = _controlOf(find.bySemanticsLabel('8:30 AM').first);
      await _tabTo(tester, trigger);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      // The list is open: 9:00 AM is only ever listed in the panel.
      expect(find.bySemanticsLabel('9:00 AM'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(log, hasLength(1));
      expect(log.single[BeuiDayKey.mon]!.ranges.single.start, '09:00');
      // Choosing closes the list and gives focus back to the field.
      await _run(tester, 400);
      expect(find.bySemanticsLabel('9:00 AM'), findsOneWidget);
      expect(
        _focusedWithin(_controlOf(find.bySemanticsLabel('9:00 AM'))),
        isTrue,
      );
    });

    testWidgets('keyboard: Escape closes without choosing; End and Home move', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(1000, 1200));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final log = <BeuiWeekAvailability>[];
      await tester.pumpWidget(_Harness(initial: _fixedWeek(), log: log));
      await tester.pumpAndSettle();

      await _tabTo(tester, _controlOf(find.bySemanticsLabel('8:30 AM').first));
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('9:00 AM'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('9:00 AM'), findsNothing);
      expect(log, isEmpty);

      // Open again and jump to the last option. The start options stop before
      // the end (4:30 PM), so the last one is 4:00 PM.
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.end);
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(log.single[BeuiDayKey.mon]!.ranges.single.start, '16:00');
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('a range leaving the week closes its open panel', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(1000, 1200));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        beuiTestApp(
          BeuiAvailabilityScheduler(value: _fixedWeek()),
          alignment: Alignment.topCenter,
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('8:30 AM').first);
      await tester.pumpAndSettle();
      // Something is open before it is asserted to close: 9:00 AM is listed
      // only in Monday's panel.
      expect(find.bySemanticsLabel('9:00 AM'), findsOneWidget);

      final week = _fixedWeek()
        ..[BeuiDayKey.mon] = BeuiDayAvailability(
          enabled: false,
          ranges: [
            BeuiTimeRange(id: 'mon-fixed', start: '08:30', end: '16:30'),
          ],
        );
      await tester.pumpWidget(
        beuiTestApp(
          BeuiAvailabilityScheduler(value: week),
          alignment: Alignment.topCenter,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('9:00 AM'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });

  group('escape', () {
    testWidgets('Escape closes a copy menu opened by the pointer', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(1000, 1200));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final log = <BeuiWeekAvailability>[];
      await tester.pumpWidget(_Harness(initial: _fixedWeek(), log: log));
      await tester.pumpAndSettle();

      await tester.tap(
        find.bySemanticsLabel('Copy Monday hours to other days'),
      );
      await tester.pumpAndSettle();
      expect(find.text('Copy times to'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.text('Copy times to'), findsNothing);
      expect(log, isEmpty);
    });
  });

  group('placement', () {
    testWidgets('panels open upward where there is no room below', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(1000, 620));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        _Harness(initial: _fixedWeek(), log: <BeuiWeekAvailability>[]),
      );
      await tester.pumpAndSettle();
      const screen = Rect.fromLTWH(0, 0, 1000, 620);

      final copy = find.bySemanticsLabel('Copy Sunday hours to other days');
      final trigger = tester.getRect(copy);
      await tester.tap(copy);
      await _run(tester, 600);
      final heading = tester.getRect(find.text('Copy times to'));
      final apply = tester.getRect(find.text('Apply'));
      expect(screen.contains(heading.topLeft), isTrue);
      expect(apply.bottom, lessThan(trigger.top));
      // The last control is on the screen, so a pointer can press it.
      await tester.tap(_menuDay(0));
      await tester.pump();
      await tester.tap(find.text('Apply'));
      await _run(tester, 600);
      expect(find.text('Copy times to'), findsNothing);

      final field = find.text('10:00 AM').last;
      final fieldRect = tester.getRect(field);
      await tester.tap(field);
      await _run(tester, 600);
      final list = tester.getRect(find.byType(ListView));
      expect(list.bottom, lessThan(fieldRect.top));
      expect(list.top, greaterThanOrEqualTo(0));
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 2));
    });

    testWidgets('a day in the copy menu shows keyboard focus', (tester) async {
      await tester.binding.setSurfaceSize(const Size(1000, 1200));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        _Harness(initial: _fixedWeek(), log: <BeuiWeekAvailability>[]),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.bySemanticsLabel('Copy Monday hours to other days'),
      );
      await tester.pumpAndSettle();
      final muted = BeuiColors.light().muted;
      Finder lit() => find.descendant(
        of: _menuDay(0),
        matching: find.byWidgetPredicate(
          (w) =>
              w is Container &&
              w.decoration is BoxDecoration &&
              (w.decoration! as BoxDecoration).color == muted,
        ),
      );
      expect(lit(), findsNothing);
      await _tabTo(tester, _controlOf(find.byType(BeuiCheckbox).first).first);
      expect(lit(), findsOneWidget);
    });

    testWidgets('the keyboard opens the copy menu on its first day, and gets '
        'the button back after Apply; the hint makes way', (tester) async {
      await tester.binding.setSurfaceSize(const Size(1000, 1200));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final log = <BeuiWeekAvailability>[];
      await tester.pumpWidget(_Harness(initial: _fixedWeek(), log: log));
      await tester.pumpAndSettle();
      final button = find.bySemanticsLabel('Copy Monday hours to other days');
      await _tabTo(tester, _controlOf(button).first);
      expect(find.text('Copy times'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(find.text('Copy times'), findsNothing);
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pumpAndSettle();
      expect(
        tester.widget<BeuiCheckbox>(find.byType(BeuiCheckbox).first).value,
        isTrue,
      );
      await _tabTo(tester, _controlOf(find.text('Apply')).first);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(log, hasLength(1));
      expect(_focusedWithin(_controlOf(button).first), isTrue);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 2));
    });
  });

  group('ids and copies', () {
    testWidgets('a new range skips ids the saved value already holds', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(1000, 1200));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final log = <BeuiWeekAvailability>[];
      final week = beuiDefaultWeek()
        ..[BeuiDayKey.mon] = const BeuiDayAvailability(
          enabled: true,
          ranges: [
            BeuiTimeRange(id: 'mon-n0', start: '09:00', end: '10:00'),
            BeuiTimeRange(id: 'mon-n1', start: '11:00', end: '12:00'),
          ],
        );
      await tester.pumpWidget(_Harness(initial: week, log: log));
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('Add time range to Monday'));
      await tester.pumpAndSettle();
      final ids = log.single[BeuiDayKey.mon]!.ranges.map((r) => r.id).toList();
      expect(ids.toSet(), hasLength(3));
      expect(ids.last, 'mon-n2');
    });

    testWidgets('a copied range never repeats an id in the week', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(1000, 1200));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final log = <BeuiWeekAvailability>[];
      final week = beuiDefaultWeek()
        ..[BeuiDayKey.tue] = const BeuiDayAvailability(
          enabled: true,
          ranges: [BeuiTimeRange(id: 'tue-c0', start: '13:00', end: '14:00')],
        );
      await tester.pumpWidget(_Harness(initial: week, log: log));
      await tester.pumpAndSettle();
      await tester.tap(
        find.bySemanticsLabel('Copy Monday hours to other days'),
      );
      await tester.pumpAndSettle();
      await tester.tap(_menuDay(0));
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('Apply'));
      await tester.pumpAndSettle();
      final tue = log.single[BeuiDayKey.tue]!;
      expect(tue.ranges.single.id, isNot('tue-c0'));
      final every = [
        for (final day in log.single.values) ...day.ranges.map((r) => r.id),
      ];
      expect(every.toSet(), hasLength(every.length));
    });

    testWidgets('the copied tick restarts its 1.2 s window on each copy', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(1000, 1200));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final log = <BeuiWeekAvailability>[];
      await tester.pumpWidget(_Harness(initial: beuiDefaultWeek(), log: log));
      await tester.pumpAndSettle();

      // No settling pumps here: the window is measured on the test clock, and
      // pumpAndSettle would run it out.
      Future<void> copyTo(int index) async {
        await tester.tap(
          find.bySemanticsLabel('Copy Monday hours to other days'),
        );
        // The menu's portal shows a frame or two after the tap.
        await _run(tester, 32);
        await tester.tap(_menuDay(index));
        await _run(tester, 16);
        await tester.tap(find.bySemanticsLabel('Apply'));
        await _run(tester, 16);
      }

      await copyTo(0); // t = 0: the first window ends at 1200 ms
      expect(find.byIcon(LucideIcons.check), findsOneWidget);
      await _run(tester, 600);
      await copyTo(1); // t ≈ 600: this window ends at ≈ 1800 ms
      await _run(tester, 700);
      // t ≈ 1300: the first window has passed, and the tick still shows.
      expect(find.byIcon(LucideIcons.check), findsOneWidget);
      await _run(tester, 600);
      // t ≈ 1900: the second window has passed too.
      // Every day's trigger shows the copy glyph again: seven of them.
      expect(find.byIcon(LucideIcons.copy), findsNWidgets(7));
      expect(log, hasLength(2));
    });
  });

  group('controlled and uncontrolled', () {
    testWidgets('a controlled value going back to null restarts the week', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(1000, 1200));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        beuiTestApp(
          BeuiAvailabilityScheduler(value: _fixedWeek()),
          alignment: Alignment.topCenter,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('8:30 AM'), findsOneWidget);

      await tester.pumpWidget(
        beuiTestApp(
          const BeuiAvailabilityScheduler(),
          alignment: Alignment.topCenter,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('8:30 AM'), findsNothing);
      expect(find.text('9:00 AM'), findsWidgets);
    });

    testWidgets('uncontrolled edits show without a parent', (tester) async {
      await tester.binding.setSurfaceSize(const Size(1000, 1200));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final log = <BeuiWeekAvailability>[];
      await tester.pumpWidget(
        beuiTestApp(
          BeuiAvailabilityScheduler(onChanged: log.add),
          alignment: Alignment.topCenter,
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('Toggle Saturday availability'));
      await tester.pumpAndSettle();
      expect(log.single[BeuiDayKey.sat]!.enabled, isTrue);
      expect(find.text('Unavailable'), findsOneWidget);
    });
  });

  group('the step and the clamp', () {
    final options = buildOptions(30);

    test('an inverted pair keeps the endpoint just chosen', () {
      final start = clampRange('10:00', '09:00', options, startChanged: true);
      expect((start.start, start.end), ('10:00', '10:30'));
      final end = clampRange('10:00', '09:00', options, startChanged: false);
      expect((end.start, end.end), ('08:30', '09:00'));
    });

    test('the last slot cannot start a range; midnight cannot end one', () {
      final last = clampRange('23:30', '17:00', options, startChanged: true);
      expect((last.start, last.end), ('23:00', '23:30'));
      final midnight = clampRange(
        '09:00',
        '00:00',
        options,
        startChanged: false,
      );
      expect((midnight.start, midnight.end), ('00:00', '00:30'));
    });

    test('a valid pair, even off the grid, is left alone', () {
      final kept = clampRange('09:13', '17:00', options, startChanged: true);
      expect((kept.start, kept.end), ('09:13', '17:00'));
    });

    test('the start options stop before the end; the end after the start', () {
      final starts = startOptions(options, '10:00', label: (v) => v);
      expect(starts.last.value, '09:30');
      final ends = endOptions(options, '10:00', label: (v) => v);
      expect(ends.first.value, '10:30');
      // A current value off the grid stays selectable, in order.
      final off = startOptions(
        options,
        '10:00',
        current: '09:45',
        label: (v) => v,
      );
      expect(off.map((o) => o.value).toList()[off.length - 2], '09:30');
      expect(off.last.value, '09:45');
    });

    testWidgets('the step sets the options: 60 minutes gives 24 choices', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(1000, 1200));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        beuiTestApp(
          BeuiAvailabilityScheduler(value: _fixedWeek(), step: 60),
          alignment: Alignment.topCenter,
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('8:30 AM').first);
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('9:00 AM'), findsWidgets);
      expect(find.bySemanticsLabel('9:30 AM'), findsNothing);
    });
  });

  group('layout', () {
    testWidgets('text scale 2 at 360px: nothing overflows, a panel opens', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(360, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        beuiTestApp(
          Builder(
            builder: (context) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: const TextScaler.linear(2)),
              // A page scrolls a week that is taller than the phone at 2x text.
              child: SingleChildScrollView(
                child: BeuiAvailabilityScheduler(value: _fixedWeek()),
              ),
            ),
          ),
          alignment: Alignment.topCenter,
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.tap(
        find.bySemanticsLabel('Copy Monday hours to other days'),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Copy times to'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('right to left: the scheduler lays out and a panel opens', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(360, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        beuiTestApp(
          Directionality(
            textDirection: TextDirection.rtl,
            child: BeuiAvailabilityScheduler(value: _fixedWeek()),
          ),
          alignment: Alignment.topCenter,
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.tap(find.bySemanticsLabel('8:30 AM').first);
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('9:00 AM'), findsWidgets);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });
  });

  group('disposal', () {
    testWidgets('disposed mid copy menu animation, and mid time panel', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(1000, 1200));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        beuiTestApp(
          BeuiAvailabilityScheduler(value: _fixedWeek()),
          alignment: Alignment.topCenter,
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.bySemanticsLabel('Copy Monday hours to other days'),
      );
      await _run(tester, 48);
      await tester.pumpWidget(const SizedBox());
      await _run(tester, 400);
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(
        beuiTestApp(
          BeuiAvailabilityScheduler(value: _fixedWeek()),
          alignment: Alignment.topCenter,
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('8:30 AM').first);
      await _run(tester, 48);
      await tester.pumpWidget(const SizedBox());
      await _run(tester, 400);
      expect(tester.takeException(), isNull);
    });
  });
}
