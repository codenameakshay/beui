import 'package:beui/beui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support.dart';

/// Pumps in 16ms steps, the way a real frame clock does.
Future<void> _run(WidgetTester tester, int ms) async {
  for (var t = 0; t < ms; t += 16) {
    await tester.pump(const Duration(milliseconds: 16));
  }
}

const _label = 'Before and after comparison';

Widget _slider({
  double? value,
  double defaultValue = 50,
  ValueChanged<double>? onChanged,
  bool showLabels = true,
  bool hint = false,
  bool disabled = false,
  bool reduce = false,
  Map<String, String>? labels,
}) => beuiTestApp(
  reduce: reduce,
  width: 400,
  BeuiBeforeAfterSlider(
    before: const ColoredBox(color: Color(0xFF223344)),
    after: const ColoredBox(color: Color(0xFFEEDDCC)),
    value: value,
    defaultValue: defaultValue,
    onChanged: onChanged,
    showLabels: showLabels,
    hint: hint,
    disabled: disabled,
    labels: labels,
  ),
);

/// Checks the handle as a screen reader sees it: a slider with this label and
/// value, which can be increased and decreased.
void _expectSpokenSlider(WidgetTester tester, String label, String value) {
  final node = tester.getSemantics(find.bySemanticsLabel(label));
  expect(node.label, label);
  expect(node.value, value);
  expect(node.flagsCollection.isSlider, isTrue);
  final data = node.getSemanticsData();
  expect(data.hasAction(SemanticsAction.increase), isTrue);
  expect(data.hasAction(SemanticsAction.decrease), isTrue);
}

/// The frame's left edge and width, in global coordinates.
Rect _frame(WidgetTester tester) =>
    tester.getRect(find.byType(BeuiBeforeAfterSlider));

void main() {
  testWidgets('keyboard moves the divider with each key and reports it', (
    tester,
  ) async {
    final values = <double>[];
    await tester.pumpWidget(_slider(onChanged: values.add));
    // Tab moves focus to the only slider on the page, as a keyboard user would.
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    expect(values, [51, 50, 51, 50]);
    await tester.sendKeyEvent(LogicalKeyboardKey.pageUp);
    expect(values.last, 60);
    await tester.sendKeyEvent(LogicalKeyboardKey.pageDown);
    expect(values.last, 50);
    await tester.sendKeyEvent(LogicalKeyboardKey.home);
    expect(values.last, 0);
    await tester.sendKeyEvent(LogicalKeyboardKey.end);
    expect(values.last, 100);
  });

  testWidgets('shift with an arrow key moves ten', (tester) async {
    final values = <double>[];
    await tester.pumpWidget(_slider(onChanged: values.add));
    // Tab moves focus to the only slider on the page, as a keyboard user would.
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    expect(values, [60]);
  });

  testWidgets('the handle is a slider that speaks its value', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(_slider(defaultValue: 30));
    _expectSpokenSlider(tester, _label, '30% before');
    handle.dispose();
  });

  testWidgets('a controlled slider stays put until the parent moves it', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    final values = <double>[];
    await tester.pumpWidget(_slider(value: 40, onChanged: values.add));
    // Tab moves focus to the only slider on the page, as a keyboard user would.
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    expect(values, [41]);
    await _run(tester, 200);
    // The parent did not take the new value, so the divider stays at 40.
    _expectSpokenSlider(tester, _label, '40% before');
    await tester.pumpWidget(_slider(value: 80, onChanged: values.add));
    await _run(tester, 2500);
    expect(tester.takeException(), isNull);
    handle.dispose();
  });

  testWidgets('a tap glides the divider to the tap', (tester) async {
    final values = <double>[];
    await tester.pumpWidget(_slider(onChanged: values.add));
    final frame = _frame(tester);
    await tester.tapAt(
      Offset(frame.left + frame.width * 0.25, frame.center.dy),
    );
    await tester.pump();
    expect(values.single, closeTo(25, 0.5));
    await _run(tester, 2000);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a vertical touch swipe scrolls the page, not the divider', (
    tester,
  ) async {
    final values = <double>[];
    await tester.pumpWidget(_slider(onChanged: values.add));
    final frame = _frame(tester);
    final start = Offset(frame.center.dx + 80, frame.center.dy);
    final touch = await tester.startGesture(
      start,
      kind: PointerDeviceKind.touch,
    );
    await touch.moveBy(const Offset(2, 40));
    await touch.moveBy(const Offset(2, 40));
    await touch.up();
    await tester.pump();
    expect(values, isEmpty);
  });

  testWidgets('a sideways touch keeps the page still for the whole drag', (
    tester,
  ) async {
    final scroll = ScrollController();
    addTearDown(scroll.dispose);
    final values = <double>[];
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.light().copyWith(extensions: [BeuiColors.light()]),
        home: Scaffold(
          body: ListView(
            controller: scroll,
            children: [
              BeuiBeforeAfterSlider(
                hint: false,
                before: const ColoredBox(color: Colors.black),
                after: const ColoredBox(color: Colors.white),
                onChanged: values.add,
              ),
              const SizedBox(height: 2000),
            ],
          ),
        ),
      ),
    );
    final touch = await tester.startGesture(
      tester.getCenter(find.byType(BeuiBeforeAfterSlider)),
      kind: PointerDeviceKind.touch,
    );
    await touch.moveBy(const Offset(40, 0));
    await touch.moveBy(const Offset(10, -120));
    await touch.moveBy(const Offset(10, -120));
    await touch.up();
    await tester.pump();
    expect(values, isNotEmpty);
    expect(scroll.offset, 0);
  });

  testWidgets('a horizontal touch drag moves the divider with the finger', (
    tester,
  ) async {
    final values = <double>[];
    await tester.pumpWidget(_slider(onChanged: values.add));
    final frame = _frame(tester);
    final touch = await tester.startGesture(
      frame.center,
      kind: PointerDeviceKind.touch,
    );
    await touch.moveBy(const Offset(40, 0));
    await touch.moveBy(const Offset(40, 0));
    await touch.up();
    await tester.pump();
    expect(values, isNotEmpty);
    expect(values.last, greaterThan(50));
  });

  testWidgets('disabled ignores keys, taps and focus', (tester) async {
    final values = <double>[];
    await tester.pumpWidget(_slider(disabled: true, onChanged: values.add));
    // Tab moves focus to the only slider on the page, as a keyboard user would.
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.tapAt(
      Offset(_frame(tester).left + 10, _frame(tester).center.dy),
    );
    await _run(tester, 1000);
    expect(values, isEmpty);
  });

  testWidgets('show labels hides the chips when off', (tester) async {
    await tester.pumpWidget(_slider());
    expect(find.text('Before'), findsOneWidget);
    expect(find.text('After'), findsOneWidget);
    await tester.pumpWidget(_slider(showLabels: false));
    expect(find.text('Before'), findsNothing);
  });

  testWidgets('labels override the strings, including the spoken ones', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      _slider(
        labels: const {
          'label': 'Vorher und nachher',
          'before': 'Vorher',
          'after': 'Nachher',
          'valueText': '{value} % vorher',
        },
      ),
    );
    expect(find.text('Vorher'), findsOneWidget);
    _expectSpokenSlider(tester, 'Vorher und nachher', '50 % vorher');
    handle.dispose();
  });

  testWidgets('reduced motion jumps to a new value, with no glide', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(_slider(value: 20, reduce: true));
    await tester.pumpWidget(_slider(value: 80, reduce: true));
    // One frame is enough: there is no glide to wait for.
    await tester.pump(const Duration(milliseconds: 16));
    final frame = _frame(tester);
    // The handle, a semantics node, is centred on 80% of the frame width.
    final centre = tester.getCenter(find.bySemanticsLabel(_label));
    expect(centre.dx, closeTo(frame.left + frame.width * 0.8, 2));
    handle.dispose();
  });

  testWidgets('the hint sweeps the picture but never the value', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    final values = <double>[];
    await tester.pumpWidget(_slider(hint: true, onChanged: values.add));
    await _run(tester, 32);
    final rest = tester.getCenter(find.bySemanticsLabel(_label)).dx;
    // Partway through the sweep the divider has moved off 50%.
    await _run(tester, 800);
    final swept = tester.getCenter(find.bySemanticsLabel(_label)).dx;
    expect((swept - rest).abs(), greaterThan(5));
    // It comes back to where the value says, and nothing was reported.
    await _run(tester, 2000);
    expect(
      tester.getCenter(find.bySemanticsLabel(_label)).dx,
      closeTo(rest, 1),
    );
    expect(values, isEmpty);
    expect(tester.takeException(), isNull);
    handle.dispose();
  });

  testWidgets('disposing mid glide is clean', (tester) async {
    await tester.pumpWidget(_slider());
    await tester.tapAt(_frame(tester).topLeft + const Offset(20, 20));
    await _run(tester, 120);
    await tester.pumpWidget(const SizedBox());
    await _run(tester, 400);
    expect(tester.takeException(), isNull);
  });

  testWidgets('changing every prop mid glide is safe', (tester) async {
    await tester.pumpWidget(_slider(hint: true));
    await tester.tapAt(_frame(tester).topLeft + const Offset(40, 20));
    await _run(tester, 100);
    await tester.pumpWidget(
      _slider(defaultValue: 10, showLabels: false, disabled: true),
    );
    await _run(tester, 400);
    await tester.pumpWidget(_slider(value: 65, reduce: true));
    await _run(tester, 400);
    expect(tester.takeException(), isNull);
  });
}
