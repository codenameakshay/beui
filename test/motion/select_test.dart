import 'package:beui/beui.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

const _options = <BeuiSelectOption>[
  BeuiSelectOption(value: 'apple', label: 'Apple'),
  BeuiSelectOption(value: 'banana', label: 'Banana'),
  BeuiSelectOption(value: 'cherry', label: 'Cherry', enabled: false),
];

Widget _app(Widget child, {bool reduce = false}) {
  Widget body = Align(alignment: Alignment.topCenter, child: child);
  if (reduce) {
    final inner = body;
    body = Builder(
      builder: (context) => MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: true),
        child: inner,
      ),
    );
  }
  return MaterialApp(
    theme: BeuiTextTheme.trackingNormal(
      ThemeData.light().copyWith(extensions: [BeuiColors.light()]),
    ),
    home: Scaffold(
      body: Padding(padding: const EdgeInsets.all(40), child: body),
    ),
  );
}

Widget _select({
  ValueChanged<String>? onChanged,
  String? defaultValue,
  bool enabled = true,
}) => SizedBox(
  width: 200,
  child: BeuiSelect(
    options: _options,
    defaultValue: defaultValue,
    enabled: enabled,
    placeholder: 'Pick',
    onChanged: onChanged,
  ),
);

Widget _compactSelect({
  required List<BeuiSelectOption> options,
  String? value,
  String placeholder = 'Pick',
  bool enabled = true,
}) => BeuiSelect(
  options: options,
  value: value,
  placeholder: placeholder,
  enabled: enabled,
  variant: BeuiSelectVariant.compact,
);

Rect _panelRectForOption(WidgetTester tester, String label) {
  final containers = find.ancestor(
    of: find.text(label),
    matching: find.byType(Container),
  );
  final panel = containers
      .evaluate()
      .map((element) {
        final box = element.renderObject! as RenderBox;
        return box.size.width == 208 ? box : null;
      })
      .whereType<RenderBox>()
      .first;
  return panel.localToGlobal(Offset.zero) & panel.size;
}

double _rowRevealY(WidgetTester tester, String label) {
  final value = label.startsWith('Row ')
      ? 'row-${label.substring(4)}'
      : label.toLowerCase();
  return tester
      .widget<Transform>(find.byKey(ValueKey('beui-select-row-reveal-$value')))
      .transform
      .getTranslation()
      .y;
}

double _rowRevealOpacity(WidgetTester tester, String label) {
  final value = label.startsWith('Row ')
      ? 'row-${label.substring(4)}'
      : label.toLowerCase();
  return tester
      .widget<Opacity>(
        find
            .ancestor(
              of: find.byKey(ValueKey('beui-select-row-reveal-$value')),
              matching: find.byType(Opacity),
            )
            .first,
      )
      .opacity;
}

Container _triggerContainer(WidgetTester tester) => tester.widget<Container>(
  find
      .descendant(of: find.byType(BeuiSelect), matching: find.byType(Container))
      .first,
);

Widget _morph({ValueChanged<String>? onChanged, String? defaultValue}) =>
    SizedBox(
      width: 200,
      child: BeuiMorphSelect(
        options: _options,
        defaultValue: defaultValue,
        placeholder: 'Pick',
        onChanged: onChanged,
      ),
    );

void main() {
  group('BeuiSelect compact trigger', () {
    testWidgets('3x text grows the compact trigger instead of clipping', (
      tester,
    ) async {
      await tester.pumpWidget(
        _app(
          MediaQuery(
            data: const MediaQueryData(textScaler: TextScaler.linear(3)),
            child: _compactSelect(
              options: const [
                BeuiSelectOption(
                  value: 'long',
                  label: 'GPT',
                  icon: Icon(Icons.star),
                ),
              ],
              value: 'long',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final paragraph = tester.renderObject<RenderParagraph>(find.text('GPT'));
      expect(paragraph.textSize.height, 48);
      expect(paragraph.size.height, paragraph.textSize.height);
      expect(tester.getSize(find.byType(BeuiSelect)).height, 48);
      expect(tester.getSize(find.byIcon(Icons.star)), const Size(14, 14));
    });

    testWidgets('caps long labels at 208px and truncates them', (tester) async {
      const label =
          'A very long selected model label that should not widen the picker';
      await tester.pumpWidget(
        _app(
          _compactSelect(
            options: const [BeuiSelectOption(value: 'long', label: label)],
            value: 'long',
          ),
        ),
      );
      await tester.pumpAndSettle();

      final trigger = find.byType(BeuiSelect);
      expect(tester.getSize(trigger).width, lessThanOrEqualTo(208));
      final paragraph = tester.renderObject<RenderParagraph>(find.text(label));
      expect(paragraph.overflow, TextOverflow.ellipsis);
      expect(paragraph.maxLines, 1);
      expect(paragraph.didExceedMaxLines, isTrue);
    });

    testWidgets('single-lines a long placeholder without options', (
      tester,
    ) async {
      const placeholder = 'Choose a very long model name';
      await tester.pumpWidget(
        _app(_compactSelect(options: const [], placeholder: placeholder)),
      );
      await tester.pumpAndSettle();

      final paragraph = tester.renderObject<RenderParagraph>(
        find.text(placeholder),
      );
      expect(paragraph.maxLines, 1);
      expect(paragraph.didExceedMaxLines, isTrue);
      await tester.tap(find.text(placeholder));
      await tester.pumpAndSettle();
      expect(find.text(placeholder), findsOneWidget);
      expect(find.byType(CompositedTransformFollower), findsOneWidget);
    });

    testWidgets('uses muted fill on hover and focus ring on focus', (
      tester,
    ) async {
      await tester.pumpWidget(_app(_compactSelect(options: _options)));
      await tester.pumpAndSettle();
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: tester.getCenter(find.text('Pick')));
      await mouse.moveTo(tester.getCenter(find.text('Pick')));
      await tester.pumpAndSettle();

      var trigger = _triggerContainer(tester);
      expect(
        (trigger.decoration! as BoxDecoration).color,
        BeuiColors.light().muted,
      );

      await mouse.removePointer();
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
      trigger = _triggerContainer(tester);
      expect(
        (trigger.foregroundDecoration! as BoxDecoration).border?.top.width,
        2,
      );
      await tester.pumpAndSettle();
    });

    testWidgets('pointer focus does not show the keyboard focus ring', (
      tester,
    ) async {
      await tester.pumpWidget(_app(_compactSelect(options: _options)));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Pick'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Banana'));
      await tester.pumpAndSettle();

      expect(
        (_triggerContainer(tester).foregroundDecoration! as BoxDecoration)
            .border,
        isNull,
      );
    });

    testWidgets('keeps the 208px panel on-screen at the right edge', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MaterialApp(
          theme: BeuiTextTheme.trackingNormal(
            ThemeData.light().copyWith(extensions: [BeuiColors.light()]),
          ),
          home: Scaffold(
            body: Padding(
              padding: const EdgeInsets.all(8),
              child: Align(
                alignment: Alignment.topRight,
                child: _compactSelect(options: _options),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Pick'));
      await tester.pumpAndSettle();

      final panelRect = _panelRectForOption(tester, 'Apple');
      expect(panelRect.width, 208);
      expect(panelRect.right, lessThanOrEqualTo(312));
    });

    testWidgets('clamps the transformed panel in root-overlay coordinates', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MaterialApp(
          theme: BeuiTextTheme.trackingNormal(
            ThemeData.light().copyWith(extensions: [BeuiColors.light()]),
          ),
          home: Scaffold(
            body: Padding(
              padding: const EdgeInsets.only(left: 200),
              child: Align(
                alignment: Alignment.topLeft,
                child: Transform.scale(
                  scale: 1.5,
                  alignment: Alignment.topLeft,
                  child: _compactSelect(options: _options),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Pick'));
      await tester.pumpAndSettle();

      final panelFinder = find
          .ancestor(of: find.text('Apple'), matching: find.byType(Container))
          .evaluate()
          .map((element) => element.renderObject! as RenderBox)
          .firstWhere((box) => box.size.width == 208);
      final panel = panelFinder;
      final panelBounds = MatrixUtils.transformRect(
        panel.getTransformTo(null),
        Offset.zero & panel.size,
      );

      expect(panelBounds.width, closeTo(312, 0.01));
      expect(panelBounds.left, greaterThanOrEqualTo(0));
      expect(panelBounds.right, lessThanOrEqualTo(320));
    });

    testWidgets('keeps the panel on-screen at the left edge', (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MaterialApp(
          theme: BeuiTextTheme.trackingNormal(
            ThemeData.light().copyWith(extensions: [BeuiColors.light()]),
          ),
          home: Scaffold(
            body: Padding(
              padding: const EdgeInsets.all(8),
              child: Align(
                alignment: Alignment.topLeft,
                child: _compactSelect(options: _options),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Pick'));
      await tester.pumpAndSettle();

      final panelRect = _panelRectForOption(tester, 'Apple');
      expect(panelRect.width, 208);
      expect(panelRect.left, greaterThanOrEqualTo(0));
    });

    testWidgets('flips the panel above a trigger near the bottom edge', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 320);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MaterialApp(
          theme: BeuiTextTheme.trackingNormal(
            ThemeData.light().copyWith(extensions: [BeuiColors.light()]),
          ),
          home: Scaffold(
            body: Align(
              alignment: Alignment.bottomLeft,
              child: _compactSelect(options: _options),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final triggerRect = tester.getRect(find.byType(BeuiSelect));
      await tester.tap(find.text('Pick'));
      await tester.pumpAndSettle();

      final panelRect = _panelRectForOption(tester, 'Apple');
      expect(panelRect.bottom, lessThanOrEqualTo(triggerRect.top));
    });

    testWidgets('does not retain hover fill across a disabled transition', (
      tester,
    ) async {
      Widget build({required bool enabled}) =>
          _app(_compactSelect(options: _options, enabled: enabled));

      await tester.pumpWidget(build(enabled: true));
      await tester.pumpAndSettle();
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: tester.getCenter(find.text('Pick')));
      await mouse.moveTo(tester.getCenter(find.text('Pick')));
      await tester.pumpAndSettle();

      await tester.pumpWidget(build(enabled: false));
      await tester.pumpAndSettle();
      expect(
        (_triggerContainer(tester).decoration! as BoxDecoration).color,
        const Color(0x00000000),
      );
      await mouse.moveTo(const Offset(280, 280));
      await tester.pumpAndSettle();
      expect(
        (_triggerContainer(tester).decoration! as BoxDecoration).color,
        const Color(0x00000000),
      );
      await tester.pumpWidget(build(enabled: true));
      await tester.pumpAndSettle();

      expect(
        (_triggerContainer(tester).decoration! as BoxDecoration).color,
        const Color(0x00000000),
      );
      await mouse.moveTo(tester.getCenter(find.text('Pick')));
      await tester.pumpAndSettle();
      expect(
        (_triggerContainer(tester).decoration! as BoxDecoration).color,
        BeuiColors.light().muted,
      );
      await mouse.removePointer();
    });
  });

  testWidgets(
    'standard and MorphSelect keep their default width and 16px icon',
    (tester) async {
      const option = BeuiSelectOption(
        value: 'icon',
        label: 'Icon option',
        icon: Icon(Icons.star),
      );
      await tester.pumpWidget(
        _app(
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 200,
                child: BeuiSelect(options: const [option], value: 'icon'),
              ),
              SizedBox(
                width: 200,
                child: BeuiMorphSelect(options: const [option], value: 'icon'),
              ),
            ],
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.getSize(find.byType(BeuiSelect)).width, 200);
      expect(tester.getSize(find.byType(BeuiMorphSelect)).width, 200);
      expect(tester.getSize(find.byIcon(Icons.star).first), const Size(16, 16));
      expect(tester.getSize(find.byIcon(Icons.star).last), const Size(16, 16));
    },
  );

  group('BeuiSelect panel placement and focus', () {
    Rect borderedPanelRect(WidgetTester tester, String optionLabel) {
      final containers = find.ancestor(
        of: find.text(optionLabel).last,
        matching: find.byType(Container),
      );
      for (final element in containers.evaluate()) {
        final widget = element.widget as Container;
        final decoration = widget.decoration;
        if (decoration is BoxDecoration && decoration.border != null) {
          final box = element.renderObject! as RenderBox;
          return box.localToGlobal(Offset.zero) & box.size;
        }
      }
      fail('Could not find bordered select panel for "$optionLabel"');
    }

    List<BeuiSelectOption> manyOptions(int count) => [
      for (var i = 0; i < count; i++)
        BeuiSelectOption(value: 'item-$i', label: 'Item $i'),
    ];

    testWidgets(
      'keeps 8px gap to trigger and 8px viewport padding on both sides',
      (tester) async {
        tester.view.physicalSize = const Size(320, 480);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        await tester.pumpWidget(
          MaterialApp(
            theme: BeuiTextTheme.trackingNormal(
              ThemeData.light().copyWith(extensions: [BeuiColors.light()]),
            ),
            home: Scaffold(
              body: Align(
                alignment: Alignment.topLeft,
                child: SizedBox(
                  width: 200,
                  child: BeuiSelect(options: _options, placeholder: 'Pick'),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final triggerRect = tester.getRect(find.byType(BeuiSelect));
        await tester.tap(find.text('Pick'));
        await tester.pumpAndSettle();

        final panelRect = borderedPanelRect(tester, 'Apple');
        expect(panelRect.top - triggerRect.bottom, closeTo(8, 0.5));
        expect(panelRect.left, closeTo(8, 0.5));
        expect(panelRect.bottom, lessThanOrEqualTo(472));
      },
    );

    testWidgets(
      'opens on the roomier side when neither fits and caps height with scroll',
      (tester) async {
        tester.view.physicalSize = const Size(360, 260);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        final options = manyOptions(16);
        await tester.pumpWidget(
          MaterialApp(
            theme: BeuiTextTheme.trackingNormal(
              ThemeData.light().copyWith(extensions: [BeuiColors.light()]),
            ),
            home: Scaffold(
              body: Padding(
                padding: const EdgeInsets.only(top: 150, left: 20),
                child: SizedBox(
                  width: 200,
                  child: BeuiSelect(options: options, placeholder: 'Pick'),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final triggerRect = tester.getRect(find.byType(BeuiSelect));
        await tester.tap(find.text('Pick'));
        await tester.pumpAndSettle();

        final panelRect = borderedPanelRect(tester, 'Item 0');
        // Above has 150 - 8 - 8 = 134px; below has 260 - 190 - 8 - 8 = 54px.
        expect(triggerRect.top - panelRect.bottom, closeTo(8, 0.5));
        expect(panelRect.top, greaterThanOrEqualTo(8 - 0.5));
        expect(panelRect.height, lessThanOrEqualTo(134 + 0.5));

        final scrollable = tester.state<ScrollableState>(
          find
              .ancestor(
                of: find.text('Item 0'),
                matching: find.byType(Scrollable),
              )
              .first,
        );
        expect(scrollable.position.maxScrollExtent, greaterThan(0));
        scrollable.position.jumpTo(120);
        await tester.pumpAndSettle();
        expect(scrollable.position.pixels, closeTo(120, 0.5));
      },
    );

    testWidgets('caps the panel inside the screen under a scaled parent', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(600, 400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        MaterialApp(
          theme: BeuiTextTheme.trackingNormal(
            ThemeData.light().copyWith(extensions: [BeuiColors.light()]),
          ),
          home: Scaffold(
            body: Transform.scale(
              scale: 2,
              alignment: Alignment.topLeft,
              child: Align(
                alignment: Alignment.topLeft,
                child: SizedBox(
                  width: 200,
                  child: BeuiSelect(
                    options: manyOptions(8),
                    placeholder: 'Pick',
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Pick'));
      await tester.pumpAndSettle();
      final box =
          find
                  .ancestor(
                    of: find.text('Item 0'),
                    matching: find.byType(Scrollable),
                  )
                  .evaluate()
                  .first
                  .renderObject!
              as RenderBox;
      final bounds = MatrixUtils.transformRect(
        box.getTransformTo(null),
        Offset.zero & box.size,
      );
      expect(bounds.bottom, lessThanOrEqualTo(392));
    });

    testWidgets(
      'shifts compact RTL panel and standard LTR panel inside 8px edges',
      (tester) async {
        tester.view.physicalSize = const Size(320, 480);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        // Compact RTL trigger near left edge: 208px panel must shift right.
        await tester.pumpWidget(
          MaterialApp(
            theme: BeuiTextTheme.trackingNormal(
              ThemeData.light().copyWith(extensions: [BeuiColors.light()]),
            ),
            home: Directionality(
              textDirection: TextDirection.rtl,
              child: Scaffold(
                body: Align(
                  alignment: Alignment.topLeft,
                  child: Padding(
                    padding: const EdgeInsets.only(left: 12),
                    child: _compactSelect(options: _options),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Pick'));
        await tester.pumpAndSettle();
        final rtlRect = borderedPanelRect(tester, 'Apple');
        expect(rtlRect.left, closeTo(8, 0.5));
        expect(rtlRect.right, lessThanOrEqualTo(312 + 0.5));

        // Standard LTR trigger partially scrolled past the right edge.
        final scroll = ScrollController(initialScrollOffset: 80);
        addTearDown(scroll.dispose);
        await tester.pumpWidget(
          MaterialApp(
            theme: BeuiTextTheme.trackingNormal(
              ThemeData.light().copyWith(extensions: [BeuiColors.light()]),
            ),
            home: Scaffold(
              body: SingleChildScrollView(
                controller: scroll,
                scrollDirection: Axis.horizontal,
                child: Padding(
                  padding: const EdgeInsets.only(left: 240, right: 200),
                  child: SizedBox(
                    width: 220,
                    child: BeuiSelect(options: _options, placeholder: 'Pick'),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Pick'));
        await tester.pumpAndSettle();
        final stdRect = borderedPanelRect(tester, 'Apple');
        expect(stdRect.right, closeTo(312, 0.5));
        expect(stdRect.left, greaterThanOrEqualTo(8 - 0.5));
      },
    );

    testWidgets(
      're-anchors, flips, and resizes when page scrolls or window resizes',
      (tester) async {
        tester.view.physicalSize = const Size(360, 500);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        final scroll = ScrollController();
        addTearDown(scroll.dispose);
        await tester.pumpWidget(
          MaterialApp(
            theme: BeuiTextTheme.trackingNormal(
              ThemeData.light().copyWith(extensions: [BeuiColors.light()]),
            ),
            home: Scaffold(
              body: SingleChildScrollView(
                controller: scroll,
                child: SizedBox(
                  height: 1200,
                  child: Padding(
                    padding: const EdgeInsets.only(top: 300, left: 20),
                    child: Align(
                      alignment: Alignment.topLeft,
                      child: SizedBox(
                        width: 200,
                        child: BeuiSelect(
                          options: manyOptions(8),
                          placeholder: 'Pick',
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Pick'));
        await tester.pumpAndSettle();

        // Trigger at y=300..340 in 500px window: room below = 144, room above = 284.
        var triggerRect = tester.getRect(find.byType(BeuiSelect));
        var panelRect = borderedPanelRect(tester, 'Item 0');
        expect(panelRect.bottom, closeTo(triggerRect.top - 8, 0.5));

        // Scroll trigger near top so below now has plenty of room.
        scroll.jumpTo(260);
        await tester.pumpAndSettle();
        triggerRect = tester.getRect(find.byType(BeuiSelect));
        panelRect = borderedPanelRect(tester, 'Item 0');
        expect(panelRect.top, closeTo(triggerRect.bottom + 8, 0.5));

        // Shrink window height so below is cramped and top is roomier.
        scroll.jumpTo(120);
        await tester.pumpAndSettle();
        tester.view.physicalSize = const Size(360, 260);
        await tester.pumpAndSettle();
        triggerRect = tester.getRect(find.byType(BeuiSelect));
        panelRect = borderedPanelRect(tester, 'Item 0');
        expect(panelRect.bottom, closeTo(triggerRect.top - 8, 0.5));
        expect(panelRect.top, greaterThanOrEqualTo(8 - 0.5));
      },
    );

    testWidgets('closing panel folds back on the side it opened from', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(360, 400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final scroll = ScrollController();
      addTearDown(scroll.dispose);
      await tester.pumpWidget(
        MaterialApp(
          theme: BeuiTextTheme.trackingNormal(
            ThemeData.light().copyWith(extensions: [BeuiColors.light()]),
          ),
          home: Scaffold(
            body: SingleChildScrollView(
              controller: scroll,
              child: SizedBox(
                height: 1000,
                child: Padding(
                  padding: const EdgeInsets.only(top: 300, left: 20),
                  child: Align(
                    alignment: Alignment.topLeft,
                    child: SizedBox(
                      width: 200,
                      child: BeuiSelect(
                        options: manyOptions(6),
                        placeholder: 'Pick',
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Pick'));
      await tester.pumpAndSettle();

      final openTriggerRect = tester.getRect(find.byType(BeuiSelect));
      final openPanelRect = borderedPanelRect(tester, 'Item 0');
      expect(openPanelRect.bottom, closeTo(openTriggerRect.top - 8, 0.5));

      // Start closing via trigger tap, then scroll mid-exit.
      await tester.tap(find.text('Pick'));
      await tester.pump(const Duration(milliseconds: 40));
      scroll.jumpTo(260);
      await tester.pump(const Duration(milliseconds: 40));

      final closingTriggerRect = tester.getRect(find.byType(BeuiSelect));
      final closingPanelRect = borderedPanelRect(tester, 'Item 0');
      // Near-edge gap collapses toward zero while closing, staying on top.
      expect(
        closingPanelRect.bottom,
        lessThanOrEqualTo(closingTriggerRect.top + 0.5),
      );
      expect(closingPanelRect.top, lessThan(closingTriggerRect.top));
      await tester.pumpAndSettle();
    });

    testWidgets('respects safe areas and on-screen keyboard insets', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(360, 600);
      tester.view.devicePixelRatio = 1;
      tester.view.padding = const FakeViewPadding(top: 40, bottom: 20);
      tester.view.viewInsets = const FakeViewPadding(bottom: 240);
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        MaterialApp(
          theme: BeuiTextTheme.trackingNormal(
            ThemeData.light().copyWith(extensions: [BeuiColors.light()]),
          ),
          home: Scaffold(
            body: Padding(
              padding: const EdgeInsets.only(top: 200, left: 20),
              child: Align(
                alignment: Alignment.topLeft,
                child: SizedBox(
                  width: 200,
                  child: BeuiSelect(
                    options: manyOptions(12),
                    placeholder: 'Pick',
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final triggerRect = tester.getRect(find.byType(BeuiSelect));
      await tester.tap(find.text('Pick'));
      await tester.pumpAndSettle();

      // Safe top is 40 -> minTop = 48. Keyboard bottom is 240 -> maxBottom = 352.
      final panelRect = borderedPanelRect(tester, 'Item 0');
      expect(panelRect.top, greaterThanOrEqualTo(48 - 0.5));
      expect(panelRect.bottom, closeTo(triggerRect.top - 8, 0.5));
    });

    testWidgets(
      'pointer pick returns focus to trigger without scrolling the page',
      (tester) async {
        tester.view.physicalSize = const Size(360, 400);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        final scroll = ScrollController(initialScrollOffset: 200);
        addTearDown(scroll.dispose);
        String? picked;
        await tester.pumpWidget(
          MaterialApp(
            theme: BeuiTextTheme.trackingNormal(
              ThemeData.light().copyWith(extensions: [BeuiColors.light()]),
            ),
            home: Scaffold(
              body: SingleChildScrollView(
                controller: scroll,
                child: SizedBox(
                  height: 1200,
                  child: Padding(
                    padding: const EdgeInsets.only(top: 220, left: 20),
                    child: Align(
                      alignment: Alignment.topLeft,
                      child: SizedBox(
                        width: 200,
                        child: BeuiSelect(
                          options: _options,
                          placeholder: 'Pick',
                          onChanged: (v) => picked = v,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(scroll.offset, 200);
        await tester.tap(find.text('Pick'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Banana'));
        await tester.pumpAndSettle();

        expect(picked, 'banana');
        expect(scroll.offset, 200);
        expect(
          FocusManager.instance.primaryFocus?.debugLabel,
          'beui_select_trigger',
        );
      },
    );

    testWidgets('controlled pointer pick restores focus to trigger', (
      tester,
    ) async {
      var open = false;
      String? value;
      await tester.pumpWidget(
        _app(
          StatefulBuilder(
            builder: (context, setState) => SizedBox(
              width: 200,
              child: BeuiSelect(
                options: _options,
                value: value,
                open: open,
                placeholder: 'Pick',
                onOpenChange: (next) => setState(() => open = next),
                onChanged: (next) => setState(() => value = next),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Pick'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Banana'));
      await tester.pumpAndSettle();

      expect(value, 'banana');
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'beui_select_trigger',
      );
    });
  });

  group('BeuiSelect interaction', () {
    testWidgets('tap trigger opens the panel', (tester) async {
      await tester.pumpWidget(_app(_select()));
      await tester.pumpAndSettle();
      // Options live only in the (skipped) offstage measurement while closed.
      expect(find.text('Apple'), findsNothing);

      await tester.tap(find.text('Pick'));
      await tester.pumpAndSettle();
      expect(find.text('Apple'), findsOneWidget);
      expect(find.text('Banana'), findsOneWidget);
    });

    testWidgets('selecting an option commits and closes', (tester) async {
      String? picked;
      await tester.pumpWidget(_app(_select(onChanged: (v) => picked = v)));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Pick'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Banana'));
      await tester.pumpAndSettle();
      expect(picked, 'banana');
      // Panel closed → options gone from the on-stage tree.
      expect(find.text('Apple'), findsNothing);
    });

    testWidgets('disabled option does not commit', (tester) async {
      String? picked;
      await tester.pumpWidget(_app(_select(onChanged: (v) => picked = v)));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Pick'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cherry'), warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(picked, isNull);
    });

    testWidgets('disabled select does not open', (tester) async {
      await tester.pumpWidget(_app(_select(enabled: false)));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Pick'), warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(find.text('Apple'), findsNothing);
    });
  });

  group('BeuiSelect keyboard', () {
    testWidgets('ArrowDown navigates and Enter commits', (tester) async {
      String? picked;
      await tester.pumpWidget(_app(_select(onChanged: (v) => picked = v)));
      await tester.pumpAndSettle();
      // Open via the trigger.
      await tester.tap(find.text('Pick'));
      await tester.pumpAndSettle();
      // Panel autofocuses; active starts at first enabled (Apple).
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown); // -> Banana
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(picked, 'banana');
    });

    testWidgets('Escape closes the panel', (tester) async {
      await tester.pumpWidget(_app(_select()));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Pick'));
      await tester.pumpAndSettle();
      expect(find.text('Apple'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.text('Apple'), findsNothing);
    });
  });

  group('BeuiSelect motion fidelity', () {
    testWidgets('all option rows reveal together in 120ms without blur', (
      tester,
    ) async {
      await tester.pumpWidget(_app(_select()));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Pick'));
      await tester.pump(Duration.zero);
      await tester.pump(const Duration(milliseconds: 30));
      const easeOut = Cubic(0.16, 1, 0.3, 1);
      final expectedProgress = easeOut.transform(0.25);
      expect(
        _rowRevealOpacity(tester, 'Apple'),
        closeTo(expectedProgress, 0.001),
      );
      expect(
        _rowRevealY(tester, 'Apple'),
        closeTo(-4 * (1 - expectedProgress), 0.001),
      );
      expect(
        _rowRevealOpacity(tester, 'Banana'),
        _rowRevealOpacity(tester, 'Apple'),
      );
      expect(_rowRevealY(tester, 'Banana'), _rowRevealY(tester, 'Apple'));
      expect(_rowRevealY(tester, 'Cherry'), _rowRevealY(tester, 'Apple'));
      expect(find.byType(ImageFiltered), findsNothing);
      await tester.pump(const Duration(milliseconds: 90));
      expect(_rowRevealY(tester, 'Apple'), closeTo(0, 0.05));
      expect(_rowRevealY(tester, 'Banana'), closeTo(0, 0.05));
      expect(_rowRevealY(tester, 'Cherry'), closeTo(0, 0.05));
      expect(_rowRevealOpacity(tester, 'Apple'), 1);
      await tester.pumpAndSettle();
    });

    testWidgets('keyboard Escape closes at once with no row exit', (
      tester,
    ) async {
      // Upstream select.tsx: Escape is `close(false, true)`, the instant flag.
      // "Escape hands focus back to the trigger and closes at once".
      await tester.pumpWidget(_app(_select()));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Pick'));
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump(Duration.zero);
      // The overlay keeps the panel mounted for its exit, but the panel is
      // already fully faded: no fade or reveal is left to play.
      expect(
        find.byWidgetPredicate((w) => w is Opacity && w.opacity == 0),
        findsWidgets,
      );
      await tester.pumpAndSettle();
      expect(find.text('Apple'), findsNothing);
    });

    testWidgets('rows exit together over 80ms', (tester) async {
      await tester.pumpWidget(_app(_select()));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Pick'));
      await tester.pump(Duration.zero);
      await tester.pumpAndSettle();
      // A pointer close keeps the animated exit; only a keyboard close is
      // instant (upstream `setOpen(false)` vs `close(false, true)`).
      await tester.tap(find.text('Pick'));
      await tester.pump(Duration.zero);
      await tester.pump(const Duration(milliseconds: 40));
      const easeOut = Cubic(0.16, 1, 0.3, 1);
      final expectedProgress = 1 - easeOut.transform(0.5);
      expect(
        _rowRevealOpacity(tester, 'Apple'),
        closeTo(expectedProgress, 0.001),
      );
      expect(
        _rowRevealY(tester, 'Apple'),
        closeTo(-4 * (1 - expectedProgress), 0.001),
      );
      expect(
        _rowRevealOpacity(tester, 'Banana'),
        _rowRevealOpacity(tester, 'Apple'),
      );
      expect(_rowRevealY(tester, 'Banana'), _rowRevealY(tester, 'Apple'));
      expect(_rowRevealY(tester, 'Cherry'), _rowRevealY(tester, 'Apple'));
      await tester.pump(const Duration(milliseconds: 40));
      expect(_rowRevealY(tester, 'Apple'), -4);
      expect(_rowRevealY(tester, 'Banana'), -4);
      expect(_rowRevealY(tester, 'Cherry'), -4);
      expect(_rowRevealOpacity(tester, 'Apple'), 0);
      expect(_rowRevealOpacity(tester, 'Banana'), 0);
      expect(_rowRevealOpacity(tester, 'Cherry'), 0);
      await tester.pumpAndSettle();
    });

    testWidgets('long-list rows share readiness instead of staggering', (
      tester,
    ) async {
      final options = [
        for (var i = 0; i < 12; i++)
          BeuiSelectOption(value: 'row-$i', label: 'Row $i'),
      ];
      await tester.pumpWidget(
        _app(SizedBox(width: 220, child: BeuiSelect(options: options))),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Select'));
      await tester.pump(Duration.zero);
      await tester.pump(const Duration(milliseconds: 30));
      final offsets = [
        for (var i = 0; i < options.length; i++) _rowRevealY(tester, 'Row $i'),
      ];
      expect(offsets.toSet(), hasLength(1));
      expect(offsets.first, lessThan(0));
      await tester.pump(const Duration(milliseconds: 90));
      for (var i = 0; i < options.length; i++) {
        expect(_rowRevealY(tester, 'Row $i'), closeTo(0, 0.05));
      }
      await tester.pumpAndSettle();
    });

    testWidgets('reduced motion keeps rows static and fades the panel', (
      tester,
    ) async {
      await tester.pumpWidget(_app(_select(), reduce: true));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Pick'));
      await tester.pump(Duration.zero);
      await tester.pump(Duration.zero);
      await tester.pump(const Duration(milliseconds: 60));
      expect(find.byType(ImageFiltered), findsNothing);
      expect(
        find.byKey(const ValueKey('beui-select-row-reveal-apple')),
        findsNothing,
      );
      final panelOpacity = tester
          .widgetList<Opacity>(
            find.ancestor(
              of: find.text('Apple'),
              matching: find.byType(Opacity),
            ),
          )
          .map((opacity) => opacity.opacity)
          .firstWhere((opacity) => opacity > 0 && opacity < 1);
      expect(panelOpacity, greaterThan(0));
      expect(panelOpacity, lessThan(1));
      await tester.pump(const Duration(milliseconds: 60));
      expect(
        tester
            .widgetList<Opacity>(
              find.ancestor(
                of: find.text('Apple'),
                matching: find.byType(Opacity),
              ),
            )
            .map((opacity) => opacity.opacity)
            .every((opacity) => opacity == 1),
        isTrue,
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump(Duration.zero);
      await tester.pump(const Duration(milliseconds: 60));
      final exitOpacity = tester
          .widgetList<Opacity>(
            find.ancestor(
              of: find.text('Apple'),
              matching: find.byType(Opacity),
            ),
          )
          .map((opacity) => opacity.opacity)
          .firstWhere((opacity) => opacity < 1);
      expect(exitOpacity, greaterThan(0));
      await tester.pump(const Duration(milliseconds: 60));
      expect(
        tester
            .widgetList<Opacity>(
              find.ancestor(
                of: find.text('Apple'),
                matching: find.byType(Opacity),
              ),
            )
            .map((opacity) => opacity.opacity)
            .firstWhere((opacity) => opacity < 1),
        0,
      );
      await tester.pumpAndSettle();
      expect(find.text('Apple'), findsNothing);
    });
  });

  group('BeuiMorphSelect', () {
    testWidgets('shows the selected value in the trigger', (tester) async {
      await tester.pumpWidget(_app(_morph(defaultValue: 'banana')));
      await tester.pumpAndSettle();
      // The panel is closed, so its off-stage measurement copy (which also
      // carries the label) is excluded by find.text's default skipOffstage —
      // this must resolve to the closed trigger alone.
      expect(find.text('Banana'), findsOneWidget);
    });

    testWidgets('tap header opens and selecting commits', (tester) async {
      String? picked;
      await tester.pumpWidget(_app(_morph(onChanged: (v) => picked = v)));
      await tester.pumpAndSettle();
      // Tap the collapsed trigger/header (placeholder) to open.
      await tester.tap(find.text('Pick').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Apple').first);
      await tester.pumpAndSettle();
      expect(picked, 'apple');
    });

    testWidgets('reduced motion still commits a selection', (tester) async {
      String? picked;
      await tester.pumpWidget(
        _app(_morph(onChanged: (v) => picked = v), reduce: true),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Pick').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Banana').first);
      await tester.pumpAndSettle();
      expect(picked, 'banana');
    });
  });

  testWidgets('rest-state golden (default + morph closed)', (tester) async {
    await tester.pumpWidget(
      _app(
        Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 200,
              child: BeuiSelect(
                options: _options,
                defaultValue: 'apple',
                placeholder: 'Pick',
                onChanged: _noop,
              ),
            ),
            const SizedBox(height: 24),
            SizedBox(
              width: 200,
              child: BeuiMorphSelect(
                options: _options,
                defaultValue: 'banana',
                placeholder: 'Pick',
                onChanged: _noop,
              ),
            ),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(Column).first,
      matchesGoldenFile('goldens/beui_select.png'),
    );
  });
}

void _noop(String _) {}
