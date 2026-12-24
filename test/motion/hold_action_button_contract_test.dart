// Contract tests for BeuiHoldActionButton against the source's
// components/motion/hold-action-button.tsx at 2a02046db.
import 'package:beui/beui.dart';
import 'package:beui/src/motion/_focus_ring.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support.dart';

/// Pumps in 16ms steps, as the brief asks, so a repeating wave never pins the
/// test the way pumpAndSettle would.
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
  group('BeuiHoldActionButton contract', () {
    testWidgets('is a full pill, 64px tall (source rounded-[9999px] h-16)', (
      tester,
    ) async {
      await tester.pumpWidget(
        beuiTestApp(const BeuiHoldActionButton(child: Text('Hold me'))),
      );
      final clip = tester.widget<ClipRRect>(
        find.descendant(
          of: find.byType(BeuiHoldActionButton),
          matching: find.byType(ClipRRect),
        ),
      );
      expect(clip.borderRadius, BorderRadius.circular(32));
      expect(tester.getSize(find.byType(BeuiHoldActionButton)).height, 64);
    });

    testWidgets('keyboard: Space holds and a key-up before the end cancels', (
      tester,
    ) async {
      var done = 0;
      await tester.pumpWidget(
        beuiTestApp(
          BeuiHoldActionButton(
            holdDuration: const Duration(milliseconds: 400),
            onHoldComplete: () => done++,
            child: const Text('Hold me'),
          ),
        ),
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      expect(
        tester.widget<BeuiFocusRing>(find.byType(BeuiFocusRing)).focused,
        isTrue,
        reason: 'keyboard focus shows the ring',
      );

      await tester.sendKeyDownEvent(LogicalKeyboardKey.space);
      await _advance(tester, const Duration(milliseconds: 200));
      await tester.sendKeyUpEvent(LogicalKeyboardKey.space);
      await _advance(tester, const Duration(milliseconds: 400));
      expect(done, 0);
    });

    testWidgets('keyboard: holding Enter to the end completes once', (
      tester,
    ) async {
      var done = 0;
      await tester.pumpWidget(
        beuiTestApp(
          BeuiHoldActionButton(
            holdDuration: const Duration(milliseconds: 300),
            onHoldComplete: () => done++,
            child: const Text('Hold me'),
          ),
        ),
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      await tester.sendKeyDownEvent(LogicalKeyboardKey.enter);
      await _advance(tester, const Duration(milliseconds: 400));
      // A held key repeats: the repeat must not restart or double the hold.
      await tester.sendKeyRepeatEvent(LogicalKeyboardKey.enter);
      await _advance(tester, const Duration(milliseconds: 200));
      expect(done, 1);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.enter);
      await _advance(tester, const Duration(milliseconds: 300));
      expect(done, 1);
    });

    testWidgets('disabled: a keyboard hold does nothing', (tester) async {
      var done = 0;
      await tester.pumpWidget(
        beuiTestApp(
          BeuiHoldActionButton(
            enabled: false,
            holdDuration: const Duration(milliseconds: 200),
            onHoldComplete: () => done++,
            child: const Text('Hold me'),
          ),
        ),
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.space);
      await _advance(tester, const Duration(milliseconds: 400));
      expect(done, 0);
    });

    testWidgets('losing focus mid hold cancels it', (tester) async {
      var done = 0;
      await tester.pumpWidget(
        beuiTestApp(
          BeuiHoldActionButton(
            holdDuration: const Duration(milliseconds: 300),
            onHoldComplete: () => done++,
            child: const Text('Hold me'),
          ),
        ),
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.space);
      await _advance(tester, const Duration(milliseconds: 100));
      FocusManager.instance.primaryFocus?.unfocus();
      await _advance(tester, const Duration(milliseconds: 400));
      expect(done, 0);
    });

    testWidgets('pointer: moving off the button mid hold cancels it', (
      tester,
    ) async {
      var done = 0;
      await tester.pumpWidget(
        beuiTestApp(
          BeuiHoldActionButton(
            holdDuration: const Duration(milliseconds: 300),
            onHoldComplete: () => done++,
            child: const Text('Hold me'),
          ),
        ),
      );
      final center = tester.getCenter(find.byType(BeuiHoldActionButton));
      final gesture = await tester.startGesture(center);
      await tester.pump(const Duration(milliseconds: 50));
      await gesture.moveBy(const Offset(0, 200));
      await _advance(tester, const Duration(milliseconds: 400));
      expect(done, 0);
      await gesture.up();
      await _advance(tester, const Duration(milliseconds: 300));
    });

    testWidgets('pointer: holding in place completes', (tester) async {
      var done = 0;
      await tester.pumpWidget(
        beuiTestApp(
          BeuiHoldActionButton(
            holdDuration: const Duration(milliseconds: 300),
            onHoldComplete: () => done++,
            child: const Text('Hold me'),
          ),
        ),
      );
      final gesture = await tester.startGesture(
        tester.getCenter(find.byType(BeuiHoldActionButton)),
      );
      await _advance(tester, const Duration(milliseconds: 360));
      expect(done, 1);
      await gesture.up();
      await _advance(tester, const Duration(milliseconds: 300));
    });

    testWidgets('states: Keep holding while held, Done once complete', (
      tester,
    ) async {
      await tester.pumpWidget(
        beuiTestApp(
          BeuiHoldActionButton(
            holdDuration: const Duration(milliseconds: 300),
            child: const Text('Hold me'),
          ),
        ),
      );
      final gesture = await tester.startGesture(
        tester.getCenter(find.byType(BeuiHoldActionButton)),
      );
      await _advance(tester, const Duration(milliseconds: 100));
      expect(find.text('Keep holding'), findsOneWidget);
      await _advance(tester, const Duration(milliseconds: 300));
      expect(find.text('Done'), findsOneWidget);
      await gesture.up();
      await _advance(tester, const Duration(milliseconds: 300));
    });

    testWidgets('labels: per-instance strings win over the defaults', (
      tester,
    ) async {
      await tester.pumpWidget(
        beuiTestApp(
          BeuiHoldActionButton(
            holdDuration: const Duration(milliseconds: 300),
            labels: const {'holding': 'Hang on', 'complete': 'Confirmed'},
            child: const Text('Hold me'),
          ),
        ),
      );
      final gesture = await tester.startGesture(
        tester.getCenter(find.byType(BeuiHoldActionButton)),
      );
      await _advance(tester, const Duration(milliseconds: 100));
      expect(find.text('Hang on'), findsOneWidget);
      await _advance(tester, const Duration(milliseconds: 300));
      expect(find.text('Confirmed'), findsOneWidget);
      await gesture.up();
      await _advance(tester, const Duration(milliseconds: 300));
    });

    testWidgets('the accessible name is the child text', (tester) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        beuiTestApp(const BeuiHoldActionButton(child: Text('Hold me'))),
      );
      expect(find.bySemanticsLabel('Hold me'), findsOneWidget);
      handle.dispose();
    });

    testWidgets(
      'reduced motion: the fill fades in over the hold and completes',
      (tester) async {
        var done = 0;
        await tester.pumpWidget(
          beuiTestApp(
            MediaQuery(
              data: const MediaQueryData(disableAnimations: true),
              child: BeuiHoldActionButton(
                holdDuration: const Duration(milliseconds: 300),
                onHoldComplete: () => done++,
                child: const Text('Hold me'),
              ),
            ),
          ),
        );
        final gesture = await tester.startGesture(
          tester.getCenter(find.byType(BeuiHoldActionButton)),
        );
        await _advance(tester, const Duration(milliseconds: 150));
        // The fill is the one Opacity that wraps a ColoredBox.
        final halfway = tester.widget<Opacity>(
          find.byWidgetPredicate((w) => w is Opacity && w.child is ColoredBox),
        );
        expect(halfway.opacity, closeTo(0.5, 0.15));
        await _advance(tester, const Duration(milliseconds: 250));
        expect(done, 1);
        await gesture.up();
        await _advance(tester, const Duration(milliseconds: 300));
      },
    );

    testWidgets('disposing mid hold does not throw', (tester) async {
      await tester.pumpWidget(
        beuiTestApp(const BeuiHoldActionButton(child: Text('Hold me'))),
      );
      await tester.startGesture(
        tester.getCenter(find.byType(BeuiHoldActionButton)),
      );
      await _advance(tester, const Duration(milliseconds: 200));
      await tester.pumpWidget(beuiTestApp(const SizedBox()));
      await _advance(tester, const Duration(milliseconds: 200));
      expect(tester.takeException(), isNull);
    });
  });
}
