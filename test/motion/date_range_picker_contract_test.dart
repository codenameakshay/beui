import 'dart:io';

import 'package:beui/src/motion/date_range_picker.dart';
import 'package:flutter_test/flutter_test.dart';

/// The keys of the source's `dateRangePickerMessages`, in its order.
const _sourceKeys = <String>[
  'label',
  'placeholder',
  'triggerLabel',
  'selectEnd',
  'startDate',
  'endDate',
  'selectDate',
  'chooseMonth',
  'chooseYear',
  'previousMonth',
  'nextMonth',
  'previousYear',
  'nextYear',
  'previousYears',
  'nextYears',
  'monthChoices',
  'yearChoices',
  'help',
  'daySelected',
  'daysSelected',
  'chooseStartDate',
  'chooseEndDate',
  'clear',
  'clearLabel',
  'startSelected',
  'rangeUnavailable',
  'rangeSelected',
  'cleared',
  'presetSelected',
  'singleLabel',
  'singleSummaryLabel',
  'singlePlaceholder',
  'singleSelected',
  'singleClearLabel',
  'singleCleared',
];

void main() {
  test('the key set is the source dateRangePickerMessages', () {
    expect(beuiDateRangePickerMessages.keys.toList(), _sourceKeys);
  });

  test('the English defaults are the source copy', () {
    expect(beuiDateRangePickerMessages['label'], 'Choose a date range');
    expect(beuiDateRangePickerMessages['triggerLabel'], '{label}: {summary}');
    expect(
      beuiDateRangePickerMessages['daysSelected'],
      '{count} days selected',
    );
    expect(beuiDateRangePickerMessages['singleSelected'], '{date} selected.');
  });

  test('every key is read by the component source', () {
    // A key nobody reads is a string a translator can never see change.
    final source = File(
      'lib/src/motion/date_range_picker.dart',
    ).readAsStringSync();
    final unused = [
      for (final key in _sourceKeys)
        if (!source.contains("'$key'")) key,
    ];
    expect(unused, isEmpty);
  });
}
