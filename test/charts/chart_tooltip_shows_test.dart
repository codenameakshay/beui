import 'package:beui/src/charts/_shared.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support.dart';

void main() {
  for (final follow in [false, true]) {
    testWidgets('the shared chart pop-up opens on hover, follow: $follow', (
      tester,
    ) async {
      var taps = 0;
      await tester.pumpWidget(
        beuiTestApp(
          BeuiChartTooltip(
            followCursor: follow,
            content: const Text('Readout'),
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => taps++,
              child: const SizedBox(width: 80, height: 40),
            ),
          ),
        ),
      );
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset.zero);
      addTearDown(mouse.removePointer);
      final center = tester.getCenter(find.byType(BeuiChartTooltip));
      await mouse.moveTo(center);
      await tester.pumpAndSettle();
      expect(find.text('Readout'), findsOneWidget);
      await tester.tapAt(center);
      expect(taps, 1);
      await mouse.moveTo(Offset.zero);
      await tester.pumpAndSettle();
      expect(find.text('Readout'), findsNothing);
    });
  }
}
