import 'dart:math' as math;

import 'package:beui/beui.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support.dart';

double _buttonScale(WidgetTester tester) {
  final transforms = tester.widgetList<Transform>(
    find.descendant(
      of: find.byType(BeuiButton),
      matching: find.byType(Transform),
    ),
  );
  return transforms.map((t) => t.transform.storage[0]).reduce(math.min);
}

/// The corner radius of the button's painted surface.
BorderRadius _surfaceRadius(WidgetTester tester) {
  final box = tester.widget<AnimatedContainer>(
    find.descendant(
      of: find.byType(BeuiButton),
      matching: find.byType(AnimatedContainer),
    ),
  );
  return (box.decoration! as BoxDecoration).borderRadius! as BorderRadius;
}

/// Steps 1.5s of 16ms frames. A busy spinner never settles, so this stands in
/// for pumpAndSettle.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 94; i++) {
    await tester.pump(const Duration(milliseconds: 16));
  }
}

void main() {
  group('BeuiButton source sync', () {
    testWidgets('press scales to 0.97 by default', (tester) async {
      await tester.pumpWidget(
        beuiTestApp(BeuiButton(onPressed: () {}, child: const Text('Go'))),
      );
      await _settle(tester);

      final gesture = await tester.createGesture();
      await gesture.down(tester.getCenter(find.byType(BeuiButton)));
      await _settle(tester);
      expect(_buttonScale(tester), closeTo(0.97, 0.005));
      await gesture.up();
      await _settle(tester);
    });

    testWidgets(
      'the icon size is a circle, the same radius as the text sizes',
      (tester) async {
        await tester.pumpWidget(
          beuiTestApp(
            BeuiButton(
              onPressed: () {},
              size: BeuiButtonSize.icon,
              child: const Icon(Icons.add),
            ),
          ),
        );
        await _settle(tester);
        // 32px tall, so a 16px radius is fully round (rounded-full).
        expect(_surfaceRadius(tester), BorderRadius.circular(16));
      },
    );

    testWidgets('a borderRadius passed in still wins over the default', (
      tester,
    ) async {
      await tester.pumpWidget(
        beuiTestApp(
          BeuiButton(
            onPressed: () {},
            size: BeuiButtonSize.icon,
            borderRadius: BorderRadius.circular(4),
            child: const Icon(Icons.add),
          ),
        ),
      );
      await _settle(tester);
      expect(_surfaceRadius(tester), BorderRadius.circular(4));
    });

    testWidgets('hover still reaches the button after a touch', (tester) async {
      // onShowHoverHighlight goes quiet after a touch; a MouseRegion does not.
      await tester.pumpWidget(
        beuiTestApp(
          BeuiButton(
            variant: BeuiButtonVariant.ghost,
            onPressed: () {},
            child: const Text('Go'),
          ),
        ),
      );
      await _settle(tester);

      final touch = await tester.createGesture(kind: PointerDeviceKind.touch);
      await touch.down(tester.getCenter(find.byType(BeuiButton)));
      await touch.up();
      await _settle(tester);

      final mouse = TestPointer(2, PointerDeviceKind.mouse);
      await tester.sendEventToBinding(
        mouse.hover(tester.getCenter(find.byType(BeuiButton))),
      );
      await _settle(tester);

      final box = tester.widget<AnimatedContainer>(
        find.descendant(
          of: find.byType(BeuiButton),
          matching: find.byType(AnimatedContainer),
        ),
      );
      final fill = (box.decoration! as BoxDecoration).color;
      expect(fill, isNot(Colors.transparent));
    });

    testWidgets('a sound-enabled press still does nothing without a provider', (
      tester,
    ) async {
      var pressed = 0;
      await tester.pumpWidget(
        beuiTestApp(
          BeuiButton(
            onPressed: () => pressed++,
            sound: true,
            child: const Text('Go'),
          ),
        ),
      );
      await _settle(tester);
      await tester.tap(find.byType(BeuiButton));
      await tester.pump();
      expect(pressed, 1);
      expect(tester.takeException(), isNull);
    });
  });

  group('BeuiStatefulButton labels', () {
    testWidgets('the labels map supplies loading, success and error text', (
      tester,
    ) async {
      Widget app(BeuiButtonState state) => beuiTestApp(
        BeuiStatefulButton(
          label: 'Save',
          state: state,
          labels: const {
            'loading': 'Guardando',
            'success': 'Listo',
            'error': 'Reintentar',
          },
        ),
      );

      await tester.pumpWidget(app(BeuiButtonState.loading));
      await _settle(tester);
      expect(find.text('Guardando'), findsOneWidget);

      await tester.pumpWidget(app(BeuiButtonState.success));
      await _settle(tester);
      expect(find.text('Listo'), findsOneWidget);

      await tester.pumpWidget(app(BeuiButtonState.error));
      await _settle(tester);
      expect(find.text('Reintentar'), findsOneWidget);
    });

    testWidgets('an explicit loadingText beats the labels map', (tester) async {
      await tester.pumpWidget(
        beuiTestApp(
          const BeuiStatefulButton(
            label: 'Save',
            state: BeuiButtonState.loading,
            loadingText: 'Wait',
            labels: {'loading': 'Guardando'},
          ),
        ),
      );
      await _settle(tester);
      expect(find.text('Wait'), findsOneWidget);
      expect(find.text('Guardando'), findsNothing);
    });

    testWidgets('unset text falls back to the English defaults', (
      tester,
    ) async {
      await tester.pumpWidget(
        beuiTestApp(
          const BeuiStatefulButton(
            label: 'Save',
            state: BeuiButtonState.loading,
          ),
        ),
      );
      await _settle(tester);
      expect(find.text('Loading'), findsOneWidget);
    });
  });
}
