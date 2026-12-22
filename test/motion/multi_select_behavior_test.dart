import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:beui/src/locale/beui_locale.dart';
import 'package:beui/src/motion/multi_select.dart';
import 'package:beui/src/motion/menu/_menu_highlight.dart';
import 'package:beui/src/overlay/beui_overlay.dart';
import 'package:beui/src/theme/beui_colors.dart';
import 'package:beui/src/theme/beui_text_theme.dart';

const _items = <BeuiMultiSelectOption>[
  BeuiMultiSelectOption(value: 'design', label: 'Design'),
  BeuiMultiSelectOption(value: 'engineering', label: 'Engineering'),
  BeuiMultiSelectOption(value: 'product', label: 'Product'),
  BeuiMultiSelectOption(value: 'research', label: 'Research'),
  BeuiMultiSelectOption(value: 'marketing', label: 'Marketing', disabled: true),
  BeuiMultiSelectOption(value: 'operations', label: 'Operations'),
];

Widget _app(
  Widget child, {
  bool reduce = false,
  TextDirection direction = TextDirection.ltr,
}) => MaterialApp(
  theme: BeuiTextTheme.trackingNormal(
    ThemeData.light().copyWith(
      extensions: <ThemeExtension<dynamic>>[BeuiColors.light()],
    ),
  ),
  builder: (context, navigator) => Directionality(
    textDirection: direction,
    child: MediaQuery(
      data: MediaQuery.of(context).copyWith(disableAnimations: reduce),
      child: navigator!,
    ),
  ),
  home: Scaffold(body: Center(child: child)),
);

Widget _select({
  List<String>? value,
  List<String> defaultValue = const <String>[],
  ValueChanged<List<String>>? onChanged,
  ValueChanged<bool>? onOpenChanged,
  BeuiMessages? labels,
  double width = 300,
}) => SizedBox(
  width: width,
  child: BeuiMultiSelect(
    items: _items,
    value: value,
    defaultValue: defaultValue,
    onChanged: onChanged,
    onOpenChanged: onOpenChanged,
    labels: labels,
  ),
);

Future<void> _settle(WidgetTester tester) async {
  for (var t = 0; t < 1500; t += 16) {
    await tester.pump(const Duration(milliseconds: 16));
  }
}

Finder _highlight() => find.descendant(
  of: find.byType(BeuiMenuHighlight),
  matching: find.byType(DecoratedBox),
);

void main() {
  group('keyboard, focus and copy', () {
    testWidgets('Escape closes only the multi-select inside a modal', (
      tester,
    ) async {
      var modalOpen = true;
      final opens = <bool>[];
      await tester.pumpWidget(
        _app(
          StatefulBuilder(
            builder: (context, update) => BeuiOverlay(
              open: modalOpen,
              barrier: false,
              trapFocus: false,
              onDismiss: () => update(() => modalOpen = false),
              overlayBuilder: (context, animation, link) => Center(
                child: Material(child: _select(onOpenChanged: opens.add)),
              ),
              child: const SizedBox.shrink(),
            ),
          ),
        ),
      );
      await _settle(tester);
      await tester.tap(find.byType(TextField));
      await _settle(tester);
      expect(find.text('Design'), findsOneWidget);

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await _settle(tester);
      expect(opens, <bool>[true, false]);
      expect(modalOpen, isTrue, reason: 'the modal stays under the list');

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await _settle(tester);
      expect(modalOpen, isFalse);
    });

    testWidgets('Escape returns focus to the field', (tester) async {
      await tester.pumpWidget(_app(_select()));
      await _settle(tester);
      await tester.tap(find.byType(TextField));
      await _settle(tester);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await _settle(tester);
      expect(
        tester.widget<TextField>(find.byType(TextField)).focusNode!.hasFocus,
        isTrue,
      );
    });

    testWidgets('keyboard alone opens, moves, toggles and closes', (
      tester,
    ) async {
      List<String>? changed;
      await tester.pumpWidget(_app(_select(onChanged: (v) => changed = v)));
      await _settle(tester);
      tester
          .widget<TextField>(find.byType(TextField))
          .focusNode!
          .requestFocus();
      await tester.pump();
      // Down opens instantly and rests on the first option.
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.end);
      await _settle(tester);
      // Marketing is disabled, so End lands on Operations.
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await _settle(tester);
      expect(changed, <String>['operations']);
      expect(find.text('Operations'), findsWidgets);
      await tester.sendKeyEvent(LogicalKeyboardKey.home);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await _settle(tester);
      expect(changed, <String>['operations', 'design']);
    });

    testWidgets('Home and End move the highlight while open', (tester) async {
      await tester.pumpWidget(_app(_select()));
      await _settle(tester);
      await tester.tap(find.byType(TextField));
      await _settle(tester);
      await tester.sendKeyEvent(LogicalKeyboardKey.end);
      await _settle(tester);
      expect(
        tester.getRect(_highlight()).center.dy,
        closeTo(tester.getCenter(find.text('Operations')).dy, 4),
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.home);
      await _settle(tester);
      expect(
        tester.getRect(_highlight()).center.dy,
        closeTo(tester.getCenter(find.text('Design')).dy, 4),
      );
    });

    testWidgets('arrow keys keep moving the caret inside the field', (
      tester,
    ) async {
      await tester.pumpWidget(_app(_select()));
      await _settle(tester);
      await tester.tap(find.byType(TextField));
      await _settle(tester);
      await tester.enterText(find.byType(TextField), 'abc');
      await _settle(tester);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await _settle(tester);
      expect(
        tester
            .widget<TextField>(find.byType(TextField))
            .controller!
            .selection
            .baseOffset,
        2,
      );
    });

    testWidgets('labels override the empty and remove strings', (tester) async {
      await tester.pumpWidget(
        _app(
          _select(
            value: const <String>['design'],
            labels: const <String, String>{
              'empty': 'Nothing here',
              'removeValue': 'Drop {label}',
            },
          ),
        ),
      );
      await _settle(tester);
      expect(find.bySemanticsLabel('Drop Design'), findsOneWidget);
      await tester.tap(find.byType(TextField));
      await _settle(tester);
      await tester.enterText(find.byType(TextField), 'zzzz');
      await _settle(tester);
      expect(find.text('Nothing here'), findsOneWidget);
    });
  });

  group('layout', () {
    testWidgets('typing puts the highlight back on the first match', (
      tester,
    ) async {
      List<String>? picked;
      await tester.pumpWidget(_app(_select(onChanged: (v) => picked = v)));
      await tester.tap(find.byType(TextField));
      await _settle(tester);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await _settle(tester);
      // Design and Engineering both match; the first one is the aim.
      await tester.enterText(find.byType(TextField), 'e');
      await _settle(tester);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await _settle(tester);
      expect(picked, ['design']);
    });

    testWidgets('the list does not refill while it folds away', (tester) async {
      await tester.pumpWidget(_app(_select()));
      await tester.tap(find.byType(TextField));
      await _settle(tester);
      await tester.enterText(find.byType(TextField), 'operat');
      await _settle(tester);
      expect(find.text('Design'), findsNothing);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump(const Duration(milliseconds: 16));
      await tester.pump(const Duration(milliseconds: 16));
      expect(find.text('Operations'), findsOneWidget);
      expect(find.text('Design'), findsNothing);
      await _settle(tester);
    });

    testWidgets('a screen reader can pick an option', (tester) async {
      final handle = tester.ensureSemantics();
      List<String>? picked;
      await tester.pumpWidget(_app(_select(onChanged: (v) => picked = v)));
      await tester.tap(find.byType(TextField));
      await _settle(tester);
      tester.semantics.tap(find.semantics.byLabel('Product'));
      await _settle(tester);
      expect(picked, ['product']);
      handle.dispose();
    });

    testWidgets('touch text is 16px so focusing cannot zoom', (tester) async {
      await tester.pumpWidget(_app(_select()));
      await _settle(tester);
      expect(
        tester.widget<TextField>(find.byType(TextField)).style!.fontSize,
        16,
      );
      await tester.tap(find.byType(TextField));
      await _settle(tester);
      expect(
        tester.widget<TextField>(find.byType(TextField)).style!.fontSize,
        16,
      );
    });

    testWidgets('flips above a field near the bottom edge', (tester) async {
      tester.view.physicalSize = const Size(400, 600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        _app(
          Align(
            alignment: Alignment.bottomCenter,
            child: Padding(
              padding: const EdgeInsets.only(bottom: 20),
              child: _select(),
            ),
          ),
        ),
      );
      await _settle(tester);
      await tester.tap(find.byType(TextField));
      await _settle(tester);
      final field = tester.getRect(find.byType(BeuiMultiSelectTrigger));
      expect(tester.getRect(find.text('Design')).bottom, lessThan(field.top));
    });

    testWidgets('chips wrap on a 360px screen in RTL with no overflow', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        _app(
          _select(
            value: const <String>[
              'design',
              'engineering',
              'product',
              'research',
              'operations',
            ],
            width: 328,
          ),
          direction: TextDirection.rtl,
        ),
      );
      await _settle(tester);
      final field = tester.getRect(find.byType(BeuiMultiSelectTrigger));
      expect(field.width, closeTo(328, 1));
      expect(tester.takeException(), isNull);
      await tester.tap(find.byType(TextField));
      await _settle(tester);
      expect(tester.takeException(), isNull);
      expect(find.text('Operations'), findsWidgets);
    });
  });
}
