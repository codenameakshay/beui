// Regressions found by handing the scheduler weeks it did not make itself, and
// by reading its lists at large text sizes and with a screen reader.
import 'dart:ui' show Tristate;

import 'package:beui/beui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _app(Widget child, {double textScale = 1}) => MaterialApp(
  theme: ThemeData(extensions: [BeuiColors.light()]),
  builder: (context, child) => MediaQuery(
    data: MediaQuery.of(
      context,
    ).copyWith(textScaler: TextScaler.linear(textScale)),
    child: child!,
  ),
  home: Scaffold(body: SingleChildScrollView(child: child)),
);

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 40; i++) {
    await tester.pump(const Duration(milliseconds: 16));
  }
}

BeuiWeekAvailability _monday(List<BeuiTimeRange> ranges) => {
  BeuiDayKey.mon: BeuiDayAvailability(enabled: true, ranges: ranges),
};

const _late = BeuiTimeRange(id: 'late', start: '14:00', end: '15:00');
const _early = BeuiTimeRange(id: 'early', start: '08:00', end: '09:00');

void main() {
  testWidgets('a week that skips days shows them as unavailable', (
    tester,
  ) async {
    await tester.pumpWidget(
      _app(BeuiAvailabilityScheduler(value: _monday([_late]))),
    );
    await _settle(tester);
    expect(tester.takeException(), isNull);
    expect(find.text('Unavailable'), findsNWidgets(6));
  });

  testWidgets('ranges follow the order of the value', (tester) async {
    late StateSetter update;
    var week = _monday([_late]);
    await tester.pumpWidget(
      _app(
        StatefulBuilder(
          builder: (context, setState) {
            update = setState;
            return BeuiAvailabilityScheduler(value: week);
          },
        ),
      ),
    );
    update(() => week = _monday([_early, _late]));
    await _settle(tester);
    expect(
      tester.getTopLeft(find.text('8:00 AM')).dy,
      lessThan(tester.getTopLeft(find.text('2:00 PM')).dy),
    );
  });

  testWidgets('the time list grows with large text and names its option', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      _app(BeuiAvailabilityScheduler(value: _monday([_early])), textScale: 2),
    );
    await _settle(tester);
    await tester.tap(find.text('8:00 AM').first);
    await _settle(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await _settle(tester);
    final box = tester.renderObject<RenderParagraph>(find.text('7:30 AM'));
    expect(
      box.size.height,
      greaterThanOrEqualTo(box.getMaxIntrinsicHeight(double.infinity)),
    );
    final focused = find.semantics.byPredicate(
      (node) =>
          node.getSemanticsData().flagsCollection.isFocused == Tristate.isTrue,
    );
    expect(focused.evaluate().map((node) => node.label), ['7:30 AM']);
    handle.dispose();
  });
}
