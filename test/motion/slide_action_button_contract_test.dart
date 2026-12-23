// Contract tests for BeuiSlideActionButton against the source's
// components/motion/slide-action-button.tsx at 2a02046db.
import 'package:beui/beui.dart';
import 'package:beui/src/motion/_focus_ring.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support.dart';

Future<void> _advance(WidgetTester tester, Duration total) async {
  var left = total;
  while (left > Duration.zero) {
    final step = left < const Duration(milliseconds: 16)
        ? left
        : const Duration(milliseconds: 16);
    await tester.pump(step);
    left -= step;
  }
}

void main() {
  group('BeuiSlideActionButton contract', () {
    testWidgets('keyboard: Enter on the thumb completes and shows Complete', (
      tester,
    ) async {
      var done = 0;
      await tester.pumpWidget(
        beuiTestApp(
          BeuiSlideActionButton(
            resetDelay: const Duration(seconds: 10),
            onComplete: () => done++,
            child: const Text('Slide to continue'),
          ),
        ),
      );
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await _advance(tester, const Duration(milliseconds: 200));
      expect(
        tester.widget<BeuiFocusRing>(find.byType(BeuiFocusRing)).focused,
        isTrue,
        reason: 'keyboard focus shows the thumb ring',
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await _advance(tester, const Duration(milliseconds: 300));
      expect(done, 1);
      expect(find.text('Complete'), findsOneWidget);
    });

    testWidgets('the thumb is named by the child text, not a fixed string', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        beuiTestApp(
          const BeuiSlideActionButton(child: Text('Slide to continue')),
        ),
      );
      expect(find.bySemanticsLabel('Slide to continue'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('a non-text child is named with the thumbLabel string', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        beuiTestApp(
          BeuiSlideActionButton(
            labels: const {'thumbLabel': 'Drag to confirm'},
            child: const Icon(Icons.star),
          ),
        ),
      );
      expect(find.bySemanticsLabel('Drag to confirm'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('labels: the complete string is overridable per instance', (
      tester,
    ) async {
      await tester.pumpWidget(
        beuiTestApp(
          BeuiSlideActionButton(
            resetDelay: const Duration(seconds: 10),
            labels: const {'complete': 'All set'},
            child: const Text('Slide'),
          ),
        ),
      );
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await _advance(tester, const Duration(milliseconds: 300));
      expect(find.text('All set'), findsOneWidget);
    });

    testWidgets('disposing mid drag does not throw', (tester) async {
      await tester.pumpWidget(
        beuiTestApp(const BeuiSlideActionButton(child: Text('Slide'))),
      );
      await tester.pump();
      final thumb = find.byKey(const ValueKey('beui-slide-action-thumb'));
      final gesture = await tester.startGesture(tester.getCenter(thumb));
      await gesture.moveBy(const Offset(60, 0));
      await _advance(tester, const Duration(milliseconds: 100));
      await tester.pumpWidget(beuiTestApp(const SizedBox()));
      await _advance(tester, const Duration(milliseconds: 200));
      expect(tester.takeException(), isNull);
      await gesture.up();
    });
  });
}
