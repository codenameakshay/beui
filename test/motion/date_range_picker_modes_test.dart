import 'package:beui/beui.dart';
import 'package:beui/src/motion/_corner_morph.dart';
import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support.dart';

Widget _app(Widget child, {bool reduce = false, TextDirection? direction}) =>
    MaterialApp(
      theme: BeuiTextTheme.trackingNormal(
        ThemeData.light().copyWith(
          extensions: <ThemeExtension<dynamic>>[BeuiColors.light()],
        ),
      ),
      home: Scaffold(
        body: Builder(
          builder: (context) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: reduce),
            child: Directionality(
              textDirection: direction ?? TextDirection.ltr,
              child: Center(child: child),
            ),
          ),
        ),
      ),
    );

/// Steps 16ms frames, as the rules ask.
Future<void> _run(WidgetTester tester, int ms) async {
  for (var t = 0; t < ms; t += 16) {
    await tester.pump(const Duration(milliseconds: 16));
  }
}

Future<void> _key(
  WidgetTester tester,
  LogicalKeyboardKey key, {
  int times = 1,
}) async {
  for (var i = 0; i < times; i++) {
    await tester.sendKeyEvent(key);
    await tester.pump();
  }
}

void main() {
  group('single-date mode', () {
    testWidgets('a pointer press picks one day and announces it', (
      tester,
    ) async {
      BeuiDateRange? changed;
      await tester.pumpWidget(
        _app(
          BeuiDateRangePicker(
            mode: BeuiDateRangePickerMode.single,
            defaultMonth: '2026-01-01',
            onChanged: (value) => changed = value,
          ),
        ),
      );
      expect(find.text('Select a date'), findsNothing);
      await tester.tap(find.bySemanticsLabel('Thursday, January 15, 2026'));
      await tester.pump();

      expect(
        changed,
        const BeuiDateRange(from: '2026-01-15', to: '2026-01-15'),
      );
      expect(find.text('DATE'), findsOneWidget);
      expect(
        find.semantics.byLabel('Thursday, January 15, 2026 selected.'),
        findsOneWidget,
      );
      // Single mode shows no day count.
      expect(find.textContaining('selected'), findsNothing);
    });

    testWidgets('the trigger reads one date and its placeholder is single', (
      tester,
    ) async {
      await tester.pumpWidget(
        _app(
          const BeuiDateRangePickerDropdown(
            key: ValueKey('filled'),
            mode: BeuiDateRangePickerMode.single,
            defaultValue: BeuiDateRange(from: '2026-10-17'),
          ),
        ),
      );
      expect(find.text('Oct 17, 2026'), findsOneWidget);
      expect(find.text('Oct 17, 2026 – Select end'), findsNothing);

      await tester.pumpWidget(
        _app(
          const BeuiDateRangePickerDropdown(
            mode: BeuiDateRangePickerMode.single,
          ),
        ),
      );
      expect(find.text('Select a date'), findsOneWidget);
    });

    testWidgets('keyboard picks a day with Enter', (tester) async {
      BeuiDateRange? changed;
      await tester.pumpWidget(
        _app(
          BeuiDateRangePicker(
            mode: BeuiDateRangePickerMode.single,
            defaultMonth: '2026-01-01',
            onChanged: (value) => changed = value,
          ),
        ),
      );
      await _key(tester, LogicalKeyboardKey.tab, times: 5);
      await _key(tester, LogicalKeyboardKey.arrowRight, times: 3);
      await _key(tester, LogicalKeyboardKey.enter);
      expect(
        changed,
        const BeuiDateRange(from: '2026-01-04', to: '2026-01-04'),
      );
    });
  });

  group('range by keyboard, both directions', () {
    testWidgets('moving right then left orders the range either way', (
      tester,
    ) async {
      BeuiDateRange? changed;
      // A parent that feeds the value back, as a controlled picker needs.
      await tester.pumpWidget(
        _app(
          StatefulBuilder(
            builder: (context, setState) => BeuiDateRangePicker(
              defaultMonth: '2026-01-01',
              value: changed,
              onChanged: (value) => setState(() => changed = value),
            ),
          ),
        ),
      );
      await _key(tester, LogicalKeyboardKey.tab, times: 5);
      // Start on the 5th, then end on the 3rd, which is earlier.
      await _key(tester, LogicalKeyboardKey.arrowRight, times: 4);
      await _key(tester, LogicalKeyboardKey.enter);
      expect(find.text('Choose an end date'), findsOneWidget);
      await _key(tester, LogicalKeyboardKey.arrowLeft, times: 2);
      await _key(tester, LogicalKeyboardKey.enter);

      expect(
        changed,
        const BeuiDateRange(from: '2026-01-03', to: '2026-01-05'),
      );
      expect(
        find.semantics.byLabel('Jan 3, 2026 to Jan 5, 2026 selected.'),
        findsOneWidget,
      );
    });

    testWidgets('a range across an unavailable day is refused', (tester) async {
      BeuiDateRange? changed;
      await tester.pumpWidget(
        _app(
          BeuiDateRangePicker(
            value: const BeuiDateRange(from: '2026-01-15'),
            defaultMonth: '2026-01-01',
            isDateDisabled: (date) => date == '2026-01-17',
            onChanged: (value) => changed = value,
          ),
        ),
      );
      await tester.tap(
        find.bySemanticsLabel('Saturday, January 17, 2026'),
        warnIfMissed: false,
      );
      await tester.pump();
      await tester.tap(find.bySemanticsLabel('Monday, January 19, 2026'));
      await tester.pump();

      expect(changed, isNull);
      expect(
        find.semantics.byLabel(
          'This range includes unavailable dates. Choose another end date.',
        ),
        findsOneWidget,
      );
    });
  });

  group('presets', () {
    testWidgets('each preset selects its own range and is pressed when it is', (
      tester,
    ) async {
      BeuiDateRange? changed;
      const presets = <BeuiDateRangePreset>[
        BeuiDateRangePreset(
          label: 'Last week',
          value: BeuiDateRange(from: '2026-01-12', to: '2026-01-18'),
        ),
        BeuiDateRangePreset(
          label: 'This month',
          value: BeuiDateRange(from: '2026-01-01', to: '2026-01-31'),
        ),
      ];
      await tester.pumpWidget(
        _app(
          BeuiDateRangePicker(
            defaultMonth: '2026-01-01',
            presets: presets,
            onChanged: (value) => changed = value,
          ),
        ),
      );
      for (final preset in presets) {
        await tester.tap(find.bySemanticsLabel(preset.label));
        await tester.pump();
        expect(changed, preset.value);
        expect(
          find.semantics.byLabel('${preset.label} selected.'),
          findsOneWidget,
        );
      }
    });

    testWidgets('a preset with an unavailable day is disabled', (tester) async {
      BeuiDateRange? changed;
      await tester.pumpWidget(
        _app(
          BeuiDateRangePicker(
            defaultMonth: '2026-01-01',
            isDateDisabled: (date) => date == '2026-01-14',
            presets: const <BeuiDateRangePreset>[
              BeuiDateRangePreset(
                label: 'Last week',
                value: BeuiDateRange(from: '2026-01-12', to: '2026-01-18'),
              ),
            ],
            onChanged: (value) => changed = value,
          ),
        ),
      );
      await tester.tap(find.bySemanticsLabel('Last week'), warnIfMissed: false);
      await tester.pump();
      expect(changed, isNull);
    });
  });

  group('month and year choices', () {
    testWidgets(
      'keyboard opens the month list, moves, chooses and Escape backs out',
      (tester) async {
        await tester.pumpWidget(
          _app(const BeuiDateRangePicker(defaultMonth: '2026-01-01')),
        );
        await _key(tester, LogicalKeyboardKey.tab);
        await _key(tester, LogicalKeyboardKey.enter);
        await _run(tester, 240);
        expect(
          find.semantics.byLabel('Choose a month in 2026'),
          findsOneWidget,
        );

        // Choose February with the keyboard alone.
        await _key(tester, LogicalKeyboardKey.arrowRight);
        await _key(tester, LogicalKeyboardKey.enter);
        await _run(tester, 240);
        expect(find.semantics.byLabel('February 2026'), findsWidgets);
        expect(find.semantics.byLabel('Choose a month in 2026'), findsNothing);
      },
    );

    testWidgets('Escape leaves the month list without changing the month', (
      tester,
    ) async {
      await tester.pumpWidget(
        _app(const BeuiDateRangePicker(defaultMonth: '2026-01-01')),
      );
      await _key(tester, LogicalKeyboardKey.tab);
      await _key(tester, LogicalKeyboardKey.enter);
      await _run(tester, 240);
      await _key(tester, LogicalKeyboardKey.escape);
      await _run(tester, 240);

      expect(find.semantics.byLabel('Choose a month in 2026'), findsNothing);
      expect(find.semantics.byLabel('January 2026'), findsWidgets);
    });

    testWidgets('years page twelve at a time and Escape backs out', (
      tester,
    ) async {
      await tester.pumpWidget(
        _app(const BeuiDateRangePicker(defaultMonth: '2026-01-01')),
      );
      await tester.tap(find.bySemanticsLabel('Choose year'));
      await _run(tester, 240);
      expect(
        find.semantics.byLabel('Choose a year from 2016 to 2027'),
        findsOneWidget,
      );
      await tester.tap(find.bySemanticsLabel('Next years'));
      await _run(tester, 240);
      expect(
        find.semantics.byLabel('Choose a year from 2028 to 2039'),
        findsOneWidget,
      );
      await _key(tester, LogicalKeyboardKey.escape);
      await _run(tester, 240);
      expect(find.semantics.byLabel('January 2026'), findsWidgets);
    });
  });

  group('bounds, calendar edges and first day', () {
    testWidgets('previous month stops at the minimum month', (tester) async {
      await tester.pumpWidget(
        _app(
          const BeuiDateRangePicker(
            defaultMonth: '2026-01-01',
            min: '2026-01-10',
          ),
        ),
      );
      await tester.tap(
        find.bySemanticsLabel('Previous month'),
        warnIfMissed: false,
      );
      await _run(tester, 240);
      expect(find.semantics.byLabel('January 2026'), findsWidgets);
      expect(find.semantics.byLabel('December 2025'), findsNothing);
    });

    testWidgets('next month stops at the maximum month', (tester) async {
      await tester.pumpWidget(
        _app(
          const BeuiDateRangePicker(
            defaultMonth: '2026-01-01',
            max: '2026-01-20',
          ),
        ),
      );
      await tester.tap(
        find.bySemanticsLabel('Next month'),
        warnIfMissed: false,
      );
      await _run(tester, 240);
      expect(find.semantics.byLabel('January 2026'), findsWidgets);
      expect(find.semantics.byLabel('February 2026'), findsNothing);
    });

    testWidgets('a leap day exists in a leap February', (tester) async {
      await tester.pumpWidget(
        _app(const BeuiDateRangePicker(defaultMonth: '2028-02-01')),
      );
      expect(
        find.semantics.byLabel('Tuesday, February 29, 2028'),
        findsOneWidget,
      );
    });

    testWidgets('weeks start on Sunday', (tester) async {
      await tester.pumpWidget(
        _app(const BeuiDateRangePicker(defaultMonth: '2026-02-01')),
      );
      // 1 February 2026 is a Sunday: the first column, and Monday is next.
      final sunday = tester.getCenter(
        find.bySemanticsLabel('Sunday, February 1, 2026'),
      );
      final monday = tester.getCenter(
        find.bySemanticsLabel('Monday, February 2, 2026'),
      );
      expect(sunday.dy, monday.dy);
      expect(monday.dx, greaterThan(sunday.dx));
    });

    testWidgets('today comes from the clock, not the wall clock', (
      tester,
    ) async {
      await withClock(Clock.fixed(DateTime(2026, 3, 10, 12)), () async {
        await tester.pumpWidget(_app(const BeuiDateRangePicker()));
      });
      expect(find.semantics.byLabel('March 2026'), findsWidgets);
    });
  });

  group('controlled and uncontrolled values', () {
    testWidgets('a controlled value going back to null clears the picker', (
      tester,
    ) async {
      await tester.pumpWidget(
        _app(
          const BeuiDateRangePicker(
            value: BeuiDateRange(from: '2026-01-15', to: '2026-01-20'),
            defaultMonth: '2026-01-01',
          ),
        ),
      );
      expect(find.text('6 days selected'), findsOneWidget);
      await tester.pumpWidget(
        _app(
          const BeuiDateRangePicker(value: null, defaultMonth: '2026-01-01'),
        ),
      );
      await tester.pump();
      expect(find.text('Choose a start date'), findsOneWidget);
    });
  });

  group('announcements, disposal and layout', () {
    testWidgets('a disposed picker mid-animation is clean', (tester) async {
      await tester.pumpWidget(
        _app(const BeuiDateRangePicker(defaultMonth: '2026-01-01')),
      );
      await _key(tester, LogicalKeyboardKey.tab);
      await _key(tester, LogicalKeyboardKey.enter);
      await _run(tester, 32);
      await tester.pumpWidget(_app(const SizedBox()));
      await _run(tester, 240);
      expect(tester.takeException(), isNull);
    });

    testWidgets('text scale 2 in 360px lays out without overflow', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(360, 720);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: BeuiTextTheme.trackingNormal(
            ThemeData.light().copyWith(
              extensions: <ThemeExtension<dynamic>>[BeuiColors.light()],
            ),
          ),
          home: Builder(
            builder: (context) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: const TextScaler.linear(2)),
              child: const Scaffold(
                body: Center(
                  child: BeuiDateRangePicker(
                    defaultMonth: '2026-09-01',
                    value: BeuiDateRange(from: '2026-09-14', to: '2026-09-20'),
                    presets: <BeuiDateRangePreset>[
                      BeuiDateRangePreset(
                        label: 'Last week',
                        value: BeuiDateRange(
                          from: '2026-09-14',
                          to: '2026-09-20',
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('RTL lays out without overflow', (tester) async {
      await tester.pumpWidget(
        _app(
          const BeuiDateRangePicker(
            defaultMonth: '2026-01-01',
            value: BeuiDateRange(from: '2026-01-15', to: '2026-01-20'),
          ),
          direction: TextDirection.rtl,
        ),
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('labels override a string and the provider does not win', (
      tester,
    ) async {
      await tester.pumpWidget(
        _app(
          const BeuiDateRangePicker(
            defaultMonth: '2026-01-01',
            value: BeuiDateRange(from: '2026-01-15', to: '2026-01-20'),
            labels: {'clear': 'Effacer', 'daysSelected': '{count} jours'},
          ),
        ),
      );
      expect(find.text('Effacer'), findsOneWidget);
      expect(find.text('6 jours'), findsOneWidget);
    });
  });

  group('layout and focus', () {
    const range = BeuiDateRange(from: '2026-01-28', to: '2026-02-04');

    Rect panel(WidgetTester tester) =>
        tester.getRect(find.byType(BeuiCornerMorph));

    testWidgets('the panel flips up and stays on screen', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(800, 900);
      addTearDown(tester.view.reset);
      Future<void> open(Alignment at) async {
        await tester.pumpWidget(const SizedBox());
        await tester.pumpWidget(
          beuiTestApp(
            SizedBox(
              width: 800,
              height: 900,
              child: Align(
                alignment: at,
                child: const BeuiDateRangePickerDropdown(defaultValue: range),
              ),
            ),
            width: 800,
          ),
        );
        await tester.tap(find.byType(BeuiDateRangePickerTrigger));
        await tester.pumpAndSettle();
      }

      await open(Alignment.topLeft);
      final trigger = tester.getRect(find.byType(BeuiDateRangePickerTrigger));
      expect(panel(tester).top, trigger.bottom + 8);
      expect(panel(tester).width, 320);
      await open(Alignment.bottomRight);
      final low = tester.getRect(find.byType(BeuiDateRangePickerTrigger));
      expect(panel(tester).bottom, low.top - 8);
      expect(panel(tester).right, lessThanOrEqualTo(788));
    });

    testWidgets('month, year and presets hug their text', (tester) async {
      await tester.pumpWidget(
        beuiTestApp(
          const BeuiDateRangePicker(
            defaultValue: range,
            presets: [BeuiDateRangePreset(label: 'Week', value: range)],
          ),
          width: 400,
        ),
      );
      final month = tester.getRect(find.text('January'));
      final year = tester.getRect(find.text('2026'));
      final box = tester.getRect(find.byType(BeuiDateRangePickerCalendar));
      expect(month.left - box.left, 27); // 1 + 14 + 12
      // 6 + the 12px chevron + 12, a 2px gap, then 12.
      expect(year.left - month.right, 44);
      expect(
        tester.getSize(find.byType(BeuiDateRangePickerPreset)).width,
        lessThan(80),
      );
    });

    testWidgets('a leaving month keeps its own days', (tester) async {
      await tester.pumpWidget(
        beuiTestApp(
          const BeuiDateRangePicker(
            defaultValue: BeuiDateRange(from: '2026-01-10', to: '2026-01-12'),
          ),
          width: 400,
        ),
      );
      await tester.tap(find.byIcon(LucideIcons.chevron_right));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 40));
      // January leaves while February arrives: only January has a 31st.
      expect(find.text('31'), findsOneWidget);
      expect(find.text('28'), findsNWidgets(2));
      await tester.pumpAndSettle();
      expect(find.text('31'), findsNothing);
    });

    testWidgets('names follow the language of the app', (tester) async {
      await tester.pumpWidget(
        beuiTestApp(
          Builder(
            builder: (context) => Localizations.override(
              context: context,
              delegates: const [_FrenchDates()],
              child: const BeuiDateRangePicker(defaultValue: range),
            ),
          ),
          width: 400,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('janvier'), findsOneWidget);
      expect(find.text('dim.'), findsOneWidget);
      await tester.tap(find.text('janvier'));
      await tester.pumpAndSettle();
      expect(find.text('janv.'), findsOneWidget);
    });
  });
}

/// The French forms of the dates the picker reads names from.
class _FrenchDates extends LocalizationsDelegate<MaterialLocalizations> {
  const _FrenchDates();
  @override
  bool isSupported(Locale locale) => true;
  @override
  Future<MaterialLocalizations> load(Locale locale) =>
      SynchronousFuture(const _French());
  @override
  bool shouldReload(_FrenchDates old) => false;
}

class _French extends DefaultMaterialLocalizations {
  const _French();
  static const _months = [
    'janvier',
    'février',
    'mars',
    'avril',
    'mai',
    'juin',
    'juillet',
    'août',
    'septembre',
    'octobre',
    'novembre',
    'décembre',
  ];
  static const _short = [
    'janv.',
    'févr.',
    'mars',
    'avr.',
    'mai',
    'juin',
    'juil.',
    'août',
    'sept.',
    'oct.',
    'nov.',
    'déc.',
  ];
  static const _days = ['lun.', 'mar.', 'mer.', 'jeu.', 'ven.', 'sam.', 'dim.'];
  @override
  String formatMonthYear(DateTime date) =>
      '${_months[date.month - 1]} ${date.year}';
  @override
  String formatShortMonthDay(DateTime date) =>
      '${date.day} ${_short[date.month - 1]}';
  @override
  String formatMediumDate(DateTime date) =>
      '${_days[date.weekday - 1]} ${formatShortMonthDay(date)}';
}
