// Regressions found when the calendar was used by keyboard, by screen reader,
// at large text sizes and under a parent that owns its state.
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
  home: Scaffold(
    body: Center(child: SingleChildScrollView(child: child)),
  ),
);

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 25; i++) {
    await tester.pump(const Duration(milliseconds: 16));
  }
}

Future<void> _press(WidgetTester tester, LogicalKeyboardKey key) async {
  await tester.sendKeyEvent(key);
  await _settle(tester);
}

String? _focusLabel() => FocusManager.instance.primaryFocus?.debugLabel;

void main() {
  testWidgets('the focused day is the stop a screen reader hears', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      _app(
        const BeuiDateRangePicker(defaultMonth: '2026-03-01', autoFocus: true),
      ),
    );
    await _settle(tester);
    await _press(tester, LogicalKeyboardKey.arrowRight);
    final stops = find.semantics.byPredicate(
      (node) =>
          !node.isMergedIntoParent &&
          node.getSemanticsData().flagsCollection.isFocused == Tristate.isTrue,
    );
    expect(stops.evaluate().map((node) => node.label), [
      'Monday, March 2, 2026',
    ]);
    handle.dispose();
  });

  testWidgets('disabled controls are not tab stops, and Clear hands focus on', (
    tester,
  ) async {
    await tester.pumpWidget(
      _app(
        const BeuiDateRangePicker(
          defaultValue: BeuiDateRange(from: '2026-03-02', to: '2026-03-04'),
        ),
      ),
    );
    await tester.tap(find.text('Clear'));
    await _settle(tester);
    expect(_focusLabel(), 'date range calendar');
    // Clear has nothing to clear now, so Tab wraps to the first control.
    await _press(tester, LogicalKeyboardKey.tab);
    expect(_focusLabel(), 'date range month');
  });

  testWidgets('a picker disabled while open still closes', (tester) async {
    late StateSetter update;
    var enabled = true;
    await tester.pumpWidget(
      _app(
        StatefulBuilder(
          builder: (context, setState) {
            update = setState;
            return BeuiDateRangePickerDropdown(
              enabled: enabled,
              defaultMonth: '2026-03-01',
            );
          },
        ),
      ),
    );
    await tester.tap(find.byType(BeuiDateRangePickerTrigger));
    await _settle(tester);
    expect(find.byType(BeuiDateRangePickerGrid), findsOneWidget);
    update(() => enabled = false);
    await _settle(tester);
    await _press(tester, LogicalKeyboardKey.escape);
    expect(find.byType(BeuiDateRangePickerGrid), findsNothing);
  });

  testWidgets('focus follows a parent that opens and closes the panel', (
    tester,
  ) async {
    late StateSetter update;
    var open = false;
    await tester.pumpWidget(
      _app(
        StatefulBuilder(
          builder: (context, setState) {
            update = setState;
            return BeuiDateRangePickerDropdown(
              open: open,
              defaultMonth: '2026-03-01',
            );
          },
        ),
      ),
    );
    update(() => open = true);
    await _settle(tester);
    expect(_focusLabel(), 'date range calendar');
    update(() => open = false);
    await _settle(tester);
    expect(_focusLabel(), 'date range trigger');
  });

  testWidgets('Page Down moves on from the month shown', (tester) async {
    late StateSetter update;
    var month = '2026-05-01';
    await tester.pumpWidget(
      _app(
        StatefulBuilder(
          builder: (context, setState) {
            update = setState;
            return BeuiDateRangePicker(defaultMonth: month, autoFocus: true);
          },
        ),
      ),
    );
    await _settle(tester);
    update(() => month = '2027-01-01');
    await _settle(tester);
    await _press(tester, LogicalKeyboardKey.pageDown);
    expect(find.text('February'), findsOneWidget);
    expect(find.text('2027'), findsOneWidget);
  });

  testWidgets('a locale the app has no translations for keeps the app\'s own', (
    tester,
  ) async {
    await tester.pumpWidget(
      _app(
        const BeuiDateRangePickerDropdown(
          locale: 'zh-Hant-TW',
          defaultMonth: '2026-03-01',
          defaultOpen: true,
        ),
      ),
    );
    await _settle(tester);
    expect(tester.takeException(), isNull);
    expect(find.text('March'), findsOneWidget);
  });

  testWidgets('large text is not cut off', (tester) async {
    await tester.pumpWidget(
      _app(
        const BeuiDateRangePicker(
          defaultMonth: '2026-03-01',
          presets: [
            BeuiDateRangePreset(
              label: 'All',
              value: BeuiDateRange(from: '2026-03-03', to: '2026-03-05'),
            ),
          ],
        ),
        textScale: 2,
      ),
    );
    for (final text in ['2026', 'Sun', '12', 'All']) {
      final box = tester.renderObject<RenderParagraph>(find.text(text));
      expect(
        box.size.height,
        greaterThanOrEqualTo(box.getMaxIntrinsicHeight(double.infinity)),
        reason: text,
      );
    }
  });
}
