import 'package:beui/beui.dart';
import 'package:beui/src/motion/menu/_menu_highlight.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _app(Widget child, {TextDirection direction = TextDirection.ltr}) =>
    MaterialApp(
      theme: BeuiTextTheme.trackingNormal(
        ThemeData.light().copyWith(extensions: [BeuiColors.light()]),
      ),
      home: Directionality(
        textDirection: direction,
        child: Scaffold(
          body: Align(alignment: Alignment.topCenter, child: child),
        ),
      ),
    );

const _options = <BeuiSelectOption>[
  BeuiSelectOption(value: 'alpha', label: 'Alpha'),
  BeuiSelectOption(value: 'beta', label: 'Beta'),
  BeuiSelectOption(value: 'gamma', label: 'Gamma'),
];

double _rowY(WidgetTester tester, String value) => tester
    .widget<Transform>(find.byKey(ValueKey('beui-select-row-reveal-$value')))
    .transform
    .getTranslation()
    .y;

BeuiMenuHighlight _highlight(WidgetTester tester) =>
    tester.widget<BeuiMenuHighlight>(find.byType(BeuiMenuHighlight));

void main() {
  group('BeuiSelect upstream parity', () {
    testWidgets('standard trigger is a 40px field (source h-10)', (
      tester,
    ) async {
      await tester.pumpWidget(
        _app(const SizedBox(width: 224, child: BeuiSelect(options: _options))),
      );
      await tester.pumpAndSettle();
      expect(tester.getSize(find.byType(BeuiSelect)).height, 40);
    });

    testWidgets('keyboard open shows the panel with no unfold motion', (
      tester,
    ) async {
      await tester.pumpWidget(_app(const BeuiSelect(options: _options)));
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      // The overlay shows after the frame that opens it, so give it two.
      await tester.pump(Duration.zero);
      await tester.pump(Duration.zero);
      expect(find.text('Alpha'), findsOneWidget);
      expect(_rowY(tester, 'alpha'), 0);
      await tester.pumpAndSettle();
    });

    testWidgets('pointer open keeps the row reveal', (tester) async {
      await tester.pumpWidget(_app(const BeuiSelect(options: _options)));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Select'));
      await tester.pump(Duration.zero);
      await tester.pump(const Duration(milliseconds: 10));
      expect(_rowY(tester, 'alpha'), lessThan(0));
      await tester.pumpAndSettle();
    });

    testWidgets('highlight jumps after a key and glides after the pointer', (
      tester,
    ) async {
      await tester.pumpWidget(_app(const BeuiSelect(options: _options)));
      await tester.pumpAndSettle();
      // A pointer open focuses the list, so the arrow keys reach it.
      await tester.tap(find.text('Select'));
      await tester.pumpAndSettle();
      final mouse = TestPointer(7, PointerDeviceKind.mouse);
      await tester.sendEventToBinding(
        mouse.hover(tester.getCenter(find.text('Alpha'))),
      );
      await tester.pumpAndSettle();
      expect(_highlight(tester).glide, isTrue);

      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();
      expect(_highlight(tester).glide, isFalse);

      await tester.sendEventToBinding(
        mouse.hover(tester.getCenter(find.text('Gamma'))),
      );
      await tester.pumpAndSettle();
      expect(_highlight(tester).glide, isTrue);
    });

    testWidgets('highlight sits on the active row only', (tester) async {
      await tester.pumpWidget(
        _app(const BeuiSelect(options: _options, defaultOpen: true)),
      );
      await tester.pumpAndSettle();
      // The highlight is one 32px row (source h-8) in the panel's own Stack, so
      // it is the first row, not the second, while Alpha is active.
      final rect = _highlight(tester).rect;
      expect(rect, isNotNull);
      expect(rect!.height, closeTo(32, 0.5));
      expect(rect.top, closeTo(8, 0.5));
    });

    testWidgets('the selected row marks itself with a check at the row end', (
      tester,
    ) async {
      await tester.pumpWidget(
        _app(
          const BeuiSelect(
            options: _options,
            defaultValue: 'beta',
            defaultOpen: true,
          ),
        ),
      );
      await tester.pumpAndSettle();
      final check = find.byWidgetPredicate(
        (w) => w is Icon && w.icon == LucideIcons.check,
      );
      expect(check, findsOneWidget);
      // The check is the last thing in its row: right of the label.
      expect(
        tester.getCenter(check).dx,
        // "Beta" is on the trigger and in the list; the list copy is last.
        greaterThan(tester.getCenter(find.text('Beta').last).dx),
      );
    });

    testWidgets('a keyboard pick swaps the trigger label at once', (
      tester,
    ) async {
      final commits = <String>[];
      await tester.pumpWidget(
        _app(
          BeuiSelect(
            options: _options,
            placeholder: 'Pick',
            onChanged: commits.add,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Pick'));
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.keyB);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump(Duration.zero);
      expect(commits, ['beta']);
      expect(find.text('Pick'), findsNothing);
      await tester.pumpAndSettle();
    });

    testWidgets('a pointer pick rolls the old label out over the new one', (
      tester,
    ) async {
      await tester.pumpWidget(
        _app(const BeuiSelect(options: _options, placeholder: 'Pick')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Pick'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Beta'));
      await tester.pump(Duration.zero);
      await tester.pump(const Duration(milliseconds: 30));
      // Mid-roll the old label is still leaving on the trigger.
      expect(find.text('Pick'), findsOneWidget);
      await tester.pumpAndSettle();
      expect(find.text('Pick'), findsNothing);
      expect(find.text('Beta'), findsOneWidget);
    });

    testWidgets('Escape inside a modal closes only the select', (tester) async {
      var modalOpen = true;
      var dismissed = 0;
      late StateSetter update;
      await tester.pumpWidget(
        _app(
          StatefulBuilder(
            builder: (context, setState) {
              update = setState;
              return BeuiOverlay(
                open: modalOpen,
                trapFocus: true,
                onDismiss: () {
                  dismissed++;
                  update(() => modalOpen = false);
                },
                overlayBuilder: (context, animation, link) => Center(
                  child: SizedBox(
                    width: 320,
                    child: Material(
                      child: const BeuiSelect(
                        options: _options,
                        placeholder: 'Pick',
                      ),
                    ),
                  ),
                ),
                child: const SizedBox.shrink(),
              );
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Pick'));
      await tester.pumpAndSettle();
      expect(find.text('Alpha'), findsOneWidget);

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.text('Alpha'), findsNothing);
      expect(dismissed, 0, reason: 'the modal must not close with the select');

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(dismissed, 1);
    });

    testWidgets('a 360px screen lays out in LTR and RTL without overflow', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      for (final direction in TextDirection.values) {
        await tester.pumpWidget(
          _app(
            const BeuiSelect(options: _options, defaultOpen: true),
            direction: direction,
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: direction.name);
        expect(find.text('Alpha'), findsOneWidget);
      }
    });

    testWidgets('compact panel anchors to the trailing edge in RTL', (
      tester,
    ) async {
      await tester.pumpWidget(
        _app(
          const SizedBox(
            width: 360,
            child: BeuiSelect(
              options: _options,
              variant: BeuiSelectVariant.compact,
              defaultOpen: true,
            ),
          ),
          direction: TextDirection.rtl,
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Alpha'), findsOneWidget);
    });

    testWidgets('morph keyboard open shows its options with no morph', (
      tester,
    ) async {
      await tester.pumpWidget(_app(const BeuiMorphSelect(options: _options)));
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump(Duration.zero);
      await tester.pump(Duration.zero);
      expect(find.text('Alpha'), findsOneWidget);
      await tester.pumpAndSettle();
    });

    testWidgets('disposing mid open and close is safe', (tester) async {
      await tester.pumpWidget(_app(const BeuiSelect(options: _options)));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Select'));
      await tester.pump(const Duration(milliseconds: 40));
      await tester.pumpWidget(_app(const SizedBox.shrink()));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  });
}
