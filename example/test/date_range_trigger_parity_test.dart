import 'package:beui/beui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../test/support.dart';

void main() {
  testWidgets('date trigger matches source tabular date width in Geist', (
    tester,
  ) async {
    await tester.pumpWidget(
      beuiTestApp(
        const BeuiDateRangePickerDropdown(
          value: BeuiDateRange(from: '2026-10-17', to: '2026-10-23'),
        ),
        fontFamily: 'Geist',
      ),
    );
    expect(
      tester.getSize(find.byType(BeuiDateRangePickerTrigger)).width,
      // `px-4`, two 1px borders, a 15px and a 13px icon and two 8px gaps
      // around the `text-sm font-medium` date.
      closeTo(
        32 + 2 + 15 + 13 + 16 + tester.getSize(find.byType(Text)).width,
        .05,
      ),
    );
    expect(tester.getSize(find.byType(BeuiDateRangePickerTrigger)).height, 40);
  });
}
