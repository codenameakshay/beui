// Blurs the source has, at its strength, on widgets whose child must live
// through the filter coming and going.
import 'dart:ui' show ImageFilter;

import 'package:beui/beui.dart';
import 'package:beui/src/motion/availability_scheduler/time_select.dart'
    show TimeSelect;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support.dart';

/// Counts how many times it was started.
class _Started extends StatefulWidget {
  const _Started(this.log);

  final List<int> log;

  @override
  State<_Started> createState() => _StartedState();
}

class _StartedState extends State<_Started> {
  @override
  void initState() {
    super.initState();
    widget.log.add(1);
  }

  @override
  Widget build(BuildContext context) => const SizedBox(width: 100, height: 50);
}

/// Collects the mask filters of the rounded rectangles painted on it.
class _MaskSpy implements Canvas {
  _MaskSpy(this.masks);

  final Set<MaskFilter> masks;

  @override
  void drawRRect(RRect rrect, Paint paint) {
    if (paint.maskFilter case final mask?) masks.add(mask);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

/// The strongest blur over [of], from its own ancestors.
double _blurOver(WidgetTester tester, Finder of) {
  var most = 0.0;
  for (final filter in tester.widgetList<ImageFiltered>(
    find.ancestor(of: of, matching: find.byType(ImageFiltered)),
  )) {
    if (!filter.enabled) continue;
    final sigma = RegExp(r'blur\(([\d.]+)').firstMatch('${filter.imageFilter}');
    final value = double.parse(sigma!.group(1)!);
    if (value > most) most = value;
  }
  return most;
}

void main() {
  testWidgets('a panel of the expandable tabs starts once', (tester) async {
    final log = <int>[];
    Widget app(String? value) => beuiTestApp(
      width: 400,
      BeuiExpandableTabs(
        value: value,
        items: [
          BeuiExpandableTabsItem(
            id: 'a',
            label: 'A',
            icon: LucideIcons.house,
            content: _Started(log),
          ),
          const BeuiExpandableTabsItem(
            id: 'b',
            label: 'B',
            icon: LucideIcons.mail,
            content: SizedBox(height: 40),
          ),
        ],
      ),
    );
    await tester.pumpWidget(app(null));
    log.clear(); // The hidden copy that measures the panels.
    await tester.pumpWidget(app('a'));
    await pumpFrames(tester, 60);
    expect(log, hasLength(1));
    await tester.pumpWidget(app('b'));
    await pumpFrames(tester, 60);
    expect(log, hasLength(1), reason: 'it leaves as it was');
  });

  testWidgets('a view of the morphing modal starts once', (tester) async {
    final log = <int>[];
    Widget app(String? view) => beuiTestApp(
      BeuiMorphingModal(
        viewId: view,
        onClose: () {},
        child: view == 'b' ? _Started(log) : const SizedBox(height: 40),
      ),
    );
    await tester.pumpWidget(app(null));
    await tester.pumpWidget(app('a'));
    await pumpFrames(tester, 40);
    await tester.pumpWidget(app('b'));
    await pumpFrames(tester, 40);
    expect(log, hasLength(1));
    await tester.pumpWidget(app('a'));
    await pumpFrames(tester, 40);
    expect(log, hasLength(1), reason: 'it leaves as it was');
  });

  testWidgets('an overflow action focused while it unfolds keeps the focus', (
    tester,
  ) async {
    final pressed = <String>[];
    await tester.pumpWidget(
      beuiTestApp(
        width: 600,
        BeuiOverflowActions(
          primaryActions: const [
            BeuiOverflowActionItem(id: 'reply', label: 'Reply'),
          ],
          overflowActions: [
            BeuiOverflowActionItem(
              id: 'archive',
              label: 'Archive',
              onPressed: () => pressed.add('archive'),
            ),
          ],
        ),
      ),
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    expect(pressed, ['archive']);
  });

  testWidgets('the time menus of a new range start once', (tester) async {
    await tester.pumpWidget(
      beuiTestApp(
        alignment: Alignment.topCenter,
        SingleChildScrollView(
          child: BeuiAvailabilityScheduler(defaultValue: beuiDefaultWeek()),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final before = tester.stateList(find.byType(TimeSelect)).toSet();
    await tester.tap(find.byIcon(LucideIcons.plus).first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 32));
    final added = tester
        .stateList(find.byType(TimeSelect))
        .toSet()
        .difference(before);
    expect(added, isNotEmpty);
    await tester.pumpAndSettle();
    expect(added.every((state) => state.mounted), isTrue);
  });

  testWidgets('a search chip clears a 4px blur', (tester) async {
    await tester.pumpWidget(
      beuiTestApp(const BeuiMorphingSearchChips(defaultRecents: ['first'])),
    );
    await tester.tap(find.byType(TextField));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'filter');
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    final chip = find.text('filter').first;
    expect(_blurOver(tester, chip), closeTo(4, 0.1));
    await tester.pumpAndSettle();
    expect(_blurOver(tester, chip), 0);
  });

  testWidgets('a stepper sign blurs to 2px as it goes', (tester) async {
    await tester.pumpWidget(
      beuiTestApp(
        const BeuiAdaptiveStepper(
          defaultValue: 1,
          min: 0,
          children: [
            BeuiAdaptiveStepperDecrement(),
            BeuiAdaptiveStepperValue(),
            BeuiAdaptiveStepperIncrement(),
          ],
        ),
      ),
    );
    final minus = find.descendant(
      of: find.byType(BeuiAdaptiveStepperDecrement),
      matching: find.byType(Icon),
    );
    expect(_blurOver(tester, minus), 0);
    await tester.tap(minus);
    await tester.pumpAndSettle();
    expect(_blurOver(tester, minus), 2);
  });

  testWidgets('the morphing search trigger is frosted, at 12px', (
    tester,
  ) async {
    await tester.pumpWidget(beuiTestApp(const BeuiMorphingSearch(items: [])));
    final glass = tester.widget<BackdropFilter>(
      find.ancestor(
        of: find.byKey(const ValueKey('beui-morphing-search-trigger')),
        matching: find.byType(BackdropFilter),
      ),
    );
    expect(glass.filter, ImageFilter.blur(sigmaX: 12, sigmaY: 12));
  });

  testWidgets('both panels of the project folder are frosted', (tester) async {
    await tester.pumpWidget(
      beuiTestApp(
        const BeuiProjectFolder(
          title: 'Brand',
          count: 1,
          previews: [
            BeuiProjectFolderPreview(id: 'a', content: SizedBox.expand()),
          ],
        ),
      ),
    );
    final glass = tester.widgetList<BackdropFilter>(
      find.descendant(
        of: find.byType(BeuiProjectFolder),
        matching: find.byType(BackdropFilter),
      ),
    );
    expect(
      [for (final pane in glass) pane.filter],
      [
        ImageFilter.blur(sigmaX: 24, sigmaY: 24),
        ImageFilter.blur(sigmaX: 40, sigmaY: 40),
      ],
      reason: 'the back, then the front',
    );
  });

  testWidgets('the shadow under a pin has a 1px blur', (tester) async {
    await tester.pumpWidget(
      beuiTestApp(const BeuiPinButton(defaultPinned: false)),
    );
    await tester.tap(find.byType(BeuiPinButton));
    final masks = <MaskFilter>{};
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 16));
      for (final paint in tester.widgetList<CustomPaint>(
        find.descendant(
          of: find.byType(BeuiPinButton),
          matching: find.byType(CustomPaint),
        ),
      )) {
        paint.painter?.paint(_MaskSpy(masks), const Size.square(16));
      }
    }
    expect(masks, {const MaskFilter.blur(BlurStyle.normal, 1)});
  });

  testWidgets('a submenu row holds no layer once it is in place', (
    tester,
  ) async {
    await tester.pumpWidget(
      beuiTestApp(
        BeuiAnimatedSidebar(
          groups: const [
            BeuiAnimatedSidebarGroup(
              items: [
                BeuiAnimatedSidebarItem(
                  id: 'people',
                  label: 'People',
                  children: [
                    BeuiAnimatedSidebarItem(id: 'all', label: 'Everyone'),
                  ],
                ),
                BeuiAnimatedSidebarItem(id: 'tasks', label: 'Tasks'),
              ],
            ),
          ],
          child: const Text('Main'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    if (find.text('Everyone').evaluate().isEmpty) {
      await tester.tap(find.text('People'));
    } else {
      await tester.tap(find.text('People'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('People'));
    }
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
    final row = find.text('Everyone');
    int layers() => find
        .ancestor(of: row, matching: find.byType(Opacity))
        .evaluate()
        .length;
    final moving = layers();
    expect(_blurOver(tester, row), greaterThan(0));
    // Its state lives on as the wrappers go.
    Focus.of(tester.element(row)).requestFocus();
    await tester.pumpAndSettle();
    expect(layers(), moving - 1);
    expect(_blurOver(tester, row), 0);
    expect(Focus.of(tester.element(row)).hasFocus, isTrue);
  });

  testWidgets('a closing color picker fades its rows where they are', (
    tester,
  ) async {
    await tester.pumpWidget(
      beuiTestApp(
        const BeuiColorPicker(
          defaultValue: '#3366ff',
          trigger: BeuiColorPickerTrigger(),
          child: BeuiColorPickerContent(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [BeuiColorPickerArea(), BeuiColorPickerHue()],
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.byType(BeuiColorPickerTrigger));
    await tester.pumpAndSettle();
    final row = find.byType(BeuiColorPickerHue);
    final rest = tester.getTopLeft(row);
    await tester.tap(find.byType(BeuiColorPickerTrigger));
    await tester.pump();
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 16));
      expect(tester.getTopLeft(row).dy, rest.dy);
      expect(_blurOver(tester, row), 0);
    }
    await tester.pumpAndSettle();
  });
}
