import 'package:beui/beui.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support.dart';

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 16));
  }
  await tester.pumpAndSettle();
}

/// Scrolls with the wheel. A drag would be a press outside the label, which
/// closes it by design; a wheel moves the content without one.
Future<void> _wheel(WidgetTester tester, Finder over, double dy) async {
  await tester.sendEventToBinding(
    PointerScrollEvent(
      position: tester.getCenter(over),
      scrollDelta: Offset(0, dy),
    ),
  );
  await _settle(tester);
}

void main() {
  testWidgets(
    'a label hides when its anchor scrolls out of a ListView, and returns',
    (tester) async {
      await tester.pumpWidget(
        beuiTestApp(
          SizedBox(
            height: 200,
            width: 200,
            child: ListView(
              children: [
                BeuiTooltip(
                  defaultOpen: true,
                  content: const Text('Row label'),
                  child: const SizedBox(height: 40, width: 200),
                ),
                for (var i = 1; i < 10; i++)
                  const SizedBox(height: 40, width: 200),
              ],
            ),
          ),
        ),
      );
      await _settle(tester);
      expect(find.text('Row label'), findsOneWidget);

      // Scrolled down 100px: the row is above the viewport, still in the cache.
      await _wheel(tester, find.byType(ListView), 100);
      expect(find.text('Row label'), findsNothing);

      await _wheel(tester, find.byType(ListView), -100);
      expect(find.text('Row label'), findsOneWidget);
    },
  );

  testWidgets(
    'a label hides when its anchor leaves an inner scroll view inside another',
    (tester) async {
      await tester.pumpWidget(
        beuiTestApp(
          SizedBox(
            height: 400,
            width: 200,
            child: ListView(
              children: [
                const SizedBox(height: 300),
                SizedBox(
                  height: 120,
                  child: SingleChildScrollView(
                    child: Column(
                      children: [
                        BeuiTooltip(
                          defaultOpen: true,
                          content: const Text('Nested label'),
                          child: const SizedBox(height: 40, width: 200),
                        ),
                        const SizedBox(height: 300),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
      await _settle(tester);
      expect(find.text('Nested label'), findsOneWidget);

      // Scroll only the inner view: the anchor is now above its viewport.
      await _wheel(tester, find.byType(SingleChildScrollView), 80);
      expect(find.text('Nested label'), findsNothing);

      await _wheel(tester, find.byType(SingleChildScrollView), -80);
      expect(find.text('Nested label'), findsOneWidget);
    },
  );

  testWidgets(
    'a focused label hides when its anchor scrolls away, and returns when it is back',
    (tester) async {
      final focus = FocusNode();
      addTearDown(focus.dispose);
      await tester.pumpWidget(
        beuiTestApp(
          SizedBox(
            height: 200,
            width: 200,
            child: ListView(
              children: [
                BeuiTooltip(
                  content: const Text('Focus label'),
                  child: ElevatedButton(
                    focusNode: focus,
                    onPressed: () {},
                    child: const SizedBox(height: 40, width: 200),
                  ),
                ),
                for (var i = 1; i < 10; i++)
                  const SizedBox(height: 40, width: 200),
              ],
            ),
          ),
        ),
      );
      await _settle(tester);
      focus.requestFocus();
      await _settle(tester);
      expect(find.text('Focus label'), findsOneWidget);

      // Focus stays on the button while it moves out of view.
      await _wheel(tester, find.byType(ListView), 100);
      expect(find.text('Focus label'), findsNothing);
      expect(focus.hasFocus, isTrue);

      await _wheel(tester, find.byType(ListView), -100);
      expect(find.text('Focus label'), findsOneWidget);
    },
  );
}
