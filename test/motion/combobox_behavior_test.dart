import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:beui/src/locale/beui_locale.dart';
import 'package:beui/src/motion/_listbox_panel.dart';
import 'package:beui/src/motion/combobox.dart';
import 'package:beui/src/motion/menu/_menu_highlight.dart';
import 'package:beui/src/overlay/beui_overlay.dart';
import 'package:beui/src/theme/beui_colors.dart';
import 'package:beui/src/theme/beui_text_theme.dart';

/// Screen-level reveal clip of the listbox panel, not the framework's clips.
Finder _revealClip() => find.byWidgetPredicate(
  (widget) =>
      widget is ClipPath &&
      widget.clipper?.runtimeType.toString() == '_RevealClipper',
);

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

Widget _combobox({
  ValueChanged<bool>? onOpenChange,
  ValueChanged<String>? onValueChange,
  String? defaultValue,
  BeuiMessages? labels,
  BeuiComboboxSide side = BeuiComboboxSide.bottom,
}) => SizedBox(
  width: 260,
  child: BeuiCombobox(
    defaultValue: defaultValue,
    onOpenChange: onOpenChange,
    onValueChange: onValueChange,
    labels: labels,
    trigger: const BeuiComboboxTrigger(child: BeuiComboboxInput()),
    content: BeuiComboboxContent(
      side: side,
      child: BeuiComboboxList(
        children: <Widget>[
          const BeuiComboboxEmpty(),
          BeuiComboboxGroup(
            label: 'Fresh',
            children: <Widget>[
              BeuiComboboxItem(
                value: 'apple',
                textValue: 'Apple',
                keywords: <String>['red fruit'],
                child: Text('Apple'),
              ),
              BeuiComboboxItem(
                value: 'banana',
                textValue: 'Banana',
                child: Text('Banana'),
              ),
              BeuiComboboxItem(
                value: 'cherry',
                textValue: 'Cherry',
                disabled: true,
                child: Text('Cherry'),
              ),
            ],
          ),
        ],
      ),
    ),
  ),
);

Future<void> _step(WidgetTester tester, int ms) async {
  for (var t = 0; t < ms; t += 16) {
    await tester.pump(const Duration(milliseconds: 16));
  }
}

void main() {
  group('keyboard and focus', () {
    testWidgets('Escape closes only the combobox inside a modal', (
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
                child: Material(child: _combobox(onOpenChange: opens.add)),
              ),
              child: const SizedBox.shrink(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byType(TextField));
      await tester.pumpAndSettle();
      expect(find.text('Apple'), findsOneWidget);

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(opens, <bool>[true, false]);
      expect(modalOpen, isTrue, reason: 'the modal stays under the list');

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(modalOpen, isFalse);
    });

    testWidgets('picking by keyboard returns focus to the field', (
      tester,
    ) async {
      String? picked;
      await tester.pumpWidget(
        _app(_combobox(onValueChange: (v) => picked = v)),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byType(TextField));
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(picked, 'banana');
      final field = tester.widget<TextField>(find.byType(TextField));
      expect(field.focusNode!.hasFocus, isTrue);
    });

    testWidgets('Tab closes the list and moves focus on', (tester) async {
      final opens = <bool>[];
      final nextFocus = FocusNode();
      addTearDown(nextFocus.dispose);
      await tester.pumpWidget(
        _app(
          Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              _combobox(onOpenChange: opens.add),
              SizedBox(width: 260, child: TextField(focusNode: nextFocus)),
            ],
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byType(TextField).first);
      await tester.pumpAndSettle();
      expect(opens, <bool>[true]);

      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
      expect(opens, <bool>[true, false]);
      expect(nextFocus.hasFocus, isTrue);
    });

    testWidgets('keyboard opens are instant, pointer opens animate', (
      tester,
    ) async {
      await tester.pumpWidget(_app(_combobox()));
      await tester.pumpAndSettle();
      // Focus the field without a pointer, then open with the Down arrow.
      tester
          .widget<TextField>(find.byType(TextField))
          .focusNode!
          .requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump();
      expect(_revealClip(), findsNothing);
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();

      await tester.tap(find.byType(TextField));
      await tester.pump();
      await _step(tester, 16);
      expect(_revealClip(), findsOneWidget);
      await tester.pumpAndSettle();
    });

    testWidgets('Home and End move the highlight while the list is open', (
      tester,
    ) async {
      await tester.pumpWidget(_app(_combobox()));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(TextField));
      await tester.pumpAndSettle();
      final highlight = find.descendant(
        of: find.byType(BeuiMenuHighlight),
        matching: find.byType(DecoratedBox),
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.end);
      await tester.pumpAndSettle();
      // Cherry is disabled, so End lands on Banana.
      expect(
        tester.getRect(highlight).center.dy,
        closeTo(tester.getCenter(find.text('Banana')).dy, 4),
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.home);
      await tester.pumpAndSettle();
      expect(
        tester.getRect(highlight).center.dy,
        closeTo(tester.getCenter(find.text('Apple')).dy, 4),
      );
    });

    testWidgets('arrow keys keep moving the caret inside the field', (
      tester,
    ) async {
      await tester.pumpWidget(_app(_combobox()));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(TextField));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'ban');
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.pumpAndSettle();
      final field = tester.widget<TextField>(find.byType(TextField));
      expect(field.controller!.selection.baseOffset, 2);
    });
  });

  group('layout and copy', () {
    testWidgets('typing puts the highlight back on the first match', (
      tester,
    ) async {
      final picked = <String>[];
      await tester.pumpWidget(_app(_combobox(onValueChange: picked.add)));
      await tester.tap(find.byType(TextField));
      await _step(tester, 600);
      // Move to Banana, then type a query both rows still match.
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await _step(tester, 48);
      await tester.enterText(find.byType(TextField), 'a');
      await _step(tester, 48);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await _step(tester, 700);
      expect(picked, ['apple']);
    });

    testWidgets('the highlight keeps its row while the list folds away', (
      tester,
    ) async {
      await tester.pumpWidget(_app(_combobox()));
      await tester.tap(find.byType(TextField));
      await _step(tester, 600);
      await tester.tap(find.text('Banana'));
      await _step(tester, 48);
      expect(find.text('Banana'), findsWidgets);
      expect(
        tester.widget<BeuiMenuHighlight>(find.byType(BeuiMenuHighlight)).rect,
        isNotNull,
      );
      await _step(tester, 900);
    });

    testWidgets('a screen reader can pick an option', (tester) async {
      final handle = tester.ensureSemantics();
      final picked = <String>[];
      await tester.pumpWidget(_app(_combobox(onValueChange: picked.add)));
      await tester.tap(find.byType(TextField));
      await _step(tester, 600);
      tester.semantics.tap(find.semantics.byLabel('Banana'));
      await _step(tester, 700);
      expect(picked, ['banana']);
      handle.dispose();
    });

    testWidgets('a panel wider than the space beside it stays on screen', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(360, 700);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        _app(
          const Align(
            alignment: Alignment.topRight,
            child: SizedBox(
              width: 208,
              child: BeuiCombobox(
                width: 320,
                trigger: BeuiComboboxTrigger(child: BeuiComboboxInput()),
                content: BeuiComboboxContent(
                  child: BeuiComboboxList(
                    children: [
                      BeuiComboboxItem(value: 'apple', child: Text('Apple')),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.byType(TextField));
      await _step(tester, 900);
      final list = tester.getRect(find.byType(BeuiComboboxList).last);
      expect(list.width, 320);
      expect(list.right, lessThanOrEqualTo(352.5));
      expect(list.left, greaterThanOrEqualTo(7.5));
    });

    testWidgets('no results shows the default empty message', (tester) async {
      await tester.pumpWidget(_app(_combobox()));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(TextField));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'zzzz');
      await tester.pumpAndSettle();
      expect(find.text('No options found.'), findsOneWidget);
    });

    testWidgets('labels override the built-in strings', (tester) async {
      await tester.pumpWidget(
        _app(
          _combobox(
            labels: const <String, String>{
              'empty': 'Nothing here',
              'inputLabel': 'Find a fruit',
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel(RegExp('^Find a fruit')), findsWidgets);
      await tester.tap(find.byType(TextField));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'zzzz');
      await tester.pumpAndSettle();
      expect(find.text('Nothing here'), findsOneWidget);
    });

    testWidgets('the selected label shows before the first open', (
      tester,
    ) async {
      await tester.pumpWidget(_app(_combobox(defaultValue: 'apple')));
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        'Apple',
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
              child: _combobox(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byType(TextField));
      await tester.pumpAndSettle();
      final field = tester.getRect(find.byType(BeuiComboboxTrigger));
      expect(tester.getRect(find.text('Apple')).bottom, lessThan(field.top));
    });

    testWidgets('fits a 360px screen with no overflow, and mirrors in RTL', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        _app(
          SizedBox(
            width: 328,
            child: BeuiCombobox(
              trigger: const BeuiComboboxTrigger(
                child: BeuiComboboxInput(label: 'Search fruits'),
              ),
              content: const BeuiComboboxContent(
                child: BeuiComboboxList(
                  children: <Widget>[
                    BeuiComboboxItem(
                      value: 'long',
                      child: Text(
                        'A very long option label that must ellipsize',
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          direction: TextDirection.rtl,
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byType(TextField));
      await tester.pumpAndSettle();
      // The field's trailing edge is the panel's trailing edge in RTL.
      final field = tester.getRect(find.byType(BeuiComboboxTrigger));
      final panel = tester.getRect(
        find
            .descendant(
              of: find.byType(BeuiListboxPanel),
              matching: find.byType(ClipRRect),
            )
            .first,
      );
      expect(panel.right, closeTo(field.right, 1));
      expect(tester.takeException(), isNull);
    });

    testWidgets('disposing during the open reveal is safe', (tester) async {
      await tester.pumpWidget(_app(_combobox()));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(TextField));
      await _step(tester, 32);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });

    testWidgets('reduced motion opens without a clip', (tester) async {
      await tester.pumpWidget(_app(_combobox(), reduce: true));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(TextField));
      await tester.pumpAndSettle();
      expect(_revealClip(), findsNothing);
      expect(find.text('Apple'), findsOneWidget);
    });

    testWidgets('a pointer pick commits the option', (tester) async {
      String? picked;
      await tester.pumpWidget(
        _app(_combobox(onValueChange: (v) => picked = v)),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byType(TextField));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Banana'));
      await tester.pumpAndSettle();
      expect(picked, 'banana');
    });

    testWidgets('touch text is 16px, so focusing the field cannot zoom', (
      tester,
    ) async {
      // The test platform is Android, a touch platform.
      await tester.pumpWidget(_app(_combobox()));
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextField>(find.byType(TextField)).style!.fontSize,
        16,
      );
      await tester.tap(find.byType(TextField));
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextField>(find.byType(TextField)).style!.fontSize,
        16,
        reason: 'focus must not change the size',
      );
    });

    testWidgets('keyboard moves jump the highlight, pointer moves glide', (
      tester,
    ) async {
      await tester.pumpWidget(_app(_combobox()));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(TextField));
      await tester.pumpAndSettle();
      BeuiMenuHighlight highlight() =>
          tester.widget<BeuiMenuHighlight>(find.byType(BeuiMenuHighlight));
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump();
      expect(highlight().glide, isFalse);
      final banana = tester.getCenter(find.text('Banana'));
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: banana);
      await mouse.moveTo(banana);
      await tester.pump();
      expect(highlight().glide, isTrue);
      await tester.pumpAndSettle();
    });
  });
}
