import 'package:beui/beui.dart';
import 'package:clock/clock.dart';
import 'package:flutter/material.dart';

/// Gallery route for [BeuiDateRangePicker], as the source preview: a
/// single-day picker beside a reporting-period range.
Widget dateRangePickerDemo(BuildContext context) =>
    const _DateRangePickerDemo();

class _DateRangePickerDemo extends StatefulWidget {
  const _DateRangePickerDemo();

  @override
  State<_DateRangePickerDemo> createState() => _DateRangePickerDemoState();
}

class _DateRangePickerDemoState extends State<_DateRangePickerDemo> {
  late final String _today = _iso(clock.now());
  late final String _weekStart = _iso(
    clock.now().subtract(const Duration(days: 6)),
  );

  @override
  Widget build(BuildContext context) => Wrap(
    alignment: WrapAlignment.center,
    spacing: 12,
    runSpacing: 12,
    children: [
      BeuiDateRangePickerDropdown(
        mode: BeuiDateRangePickerMode.single,
        defaultValue: BeuiDateRange(from: _today),
        max: _today,
        closeOnSelect: true,
      ),
      BeuiDateRangePickerDropdown(
        defaultValue: BeuiDateRange(from: _weekStart, to: _today),
        defaultMonth: _today,
        max: _today,
        label: 'Reporting period',
      ),
    ],
  );

  String _iso(DateTime value) =>
      '${value.year.toString().padLeft(4, '0')}-${value.month.toString().padLeft(2, '0')}-${value.day.toString().padLeft(2, '0')}';
}
