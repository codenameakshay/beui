import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:beui/src/motion/_listbox_panel.dart';
import 'package:beui/src/motion/_option_filter.dart';
import 'package:beui/src/overlay/beui_overlay.dart';
import 'package:beui/src/theme/beui_colors.dart';
import 'package:beui/src/theme/beui_text_theme.dart';

void main() {
  group('option filter', () {
    test('empty and blank queries match everything', () {
      expect(beuiOptionSubsequenceMatch('Apple', '', const []), isTrue);
      expect(beuiOptionSubsequenceMatch('Apple', '   ', const []), isTrue);
    });

    test('query characters must appear in order, case-folded', () {
      expect(beuiOptionSubsequenceMatch('Apple', 'apl', const []), isTrue);
      expect(beuiOptionSubsequenceMatch('Apple', 'lpa', const []), isFalse);
      expect(beuiOptionSubsequenceMatch('Apple', 'APL', const []), isTrue);
    });

    test('keywords and the label count as haystack', () {
      expect(
        beuiOptionSubsequenceMatch('apple', 'red', const ['red fruit']),
        isTrue,
      );
      expect(beuiOptionSubsequenceMatch('apple', 'red', const []), isFalse);
    });

    test('a match can span the value and a keyword', () {
      expect(
        beuiOptionSubsequenceMatch('studio', 'sp', const ['12 projects']),
        isTrue,
      );
    });
  });

  group('active option', () {
    test('rests on the selection when it can be chosen', () {
      expect(
        beuiRestingActiveOption(enabled: const ['a', 'b', 'c'], selected: 'b'),
        'b',
      );
    });

    test('rests on the first enabled row when the selection is hidden', () {
      expect(
        beuiRestingActiveOption(enabled: const ['a', 'b'], selected: 'z'),
        'a',
      );
      expect(beuiRestingActiveOption(enabled: const <String>[]), isNull);
    });

    test('keeps the highlight while it is still enabled and visible', () {
      expect(
        beuiKeptActiveOption(
          current: 'b',
          enabled: const ['a', 'b'],
          selected: 'a',
        ),
        'b',
      );
    });

    test('moves off a row that was filtered out or disabled', () {
      expect(
        beuiKeptActiveOption(
          current: 'gone',
          enabled: const ['a', 'b'],
          selected: 'b',
        ),
        'b',
      );
    });

    test('steps wrap at both ends and skip nothing enabled', () {
      const enabled = ['a', 'b', 'c'];
      expect(
        beuiSteppedActiveOption(current: 'c', enabled: enabled, delta: 1),
        'a',
      );
      expect(
        beuiSteppedActiveOption(current: 'a', enabled: enabled, delta: -1),
        'c',
      );
      expect(
        beuiSteppedActiveOption(current: null, enabled: enabled, delta: 1),
        'a',
      );
      expect(
        beuiSteppedActiveOption(current: null, enabled: enabled, delta: -1),
        'c',
      );
    });

    test('Home and End take the first and last enabled row', () {
      const enabled = ['a', 'b'];
      expect(beuiEdgeActiveOption(enabled: enabled, last: false), 'a');
      expect(beuiEdgeActiveOption(enabled: enabled, last: true), 'b');
      expect(beuiEdgeActiveOption(enabled: const [], last: true), isNull);
    });
  });

  group('BeuiListboxPanel', () {
    testWidgets('opens below the field when there is room', (tester) async {
      tester.view.physicalSize = const Size(400, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(const _Harness(open: true, bottomField: false));
      await _settle(tester);
      final field = tester.getRect(find.byKey(_Harness.fieldKey));
      final row = tester.getRect(find.text('Row 1'));
      expect(row.top, greaterThanOrEqualTo(field.bottom));
    });

    testWidgets('flips above a field near the bottom edge', (tester) async {
      tester.view.physicalSize = const Size(400, 600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(const _Harness(open: true, bottomField: true));
      await _settle(tester);
      final field = tester.getRect(find.byKey(_Harness.fieldKey));
      final row = tester.getRect(find.text('Row 3'));
      expect(row.bottom, lessThanOrEqualTo(field.top));
    });

    testWidgets('reveals with a clip and fully opens', (tester) async {
      await tester.pumpWidget(const _Harness(open: false));
      await tester.pump();
      await _toggle(tester, open: true);
      await _step(tester, 32);
      expect(_revealClip(), findsOneWidget);
      await _settle(tester);
      expect(_revealClip(), findsNothing);
      expect(find.text('Row 1'), findsOneWidget);
    });

    testWidgets('closed panels take no pointer input', (tester) async {
      await tester.pumpWidget(const _Harness(open: true));
      await _settle(tester);
      await _toggle(tester, open: false);
      await _step(tester, 16);
      // The panel's own IgnorePointer is the outermost one inside it.
      final ignore = tester.widget<IgnorePointer>(
        find
            .descendant(
              of: find.byType(BeuiListboxPanel),
              matching: find.byType(IgnorePointer),
            )
            .first,
      );
      expect(ignore.ignoring, isTrue);
    });

    testWidgets('reduced motion opens without a clip or travel', (
      tester,
    ) async {
      await tester.pumpWidget(const _Harness(open: false, reduce: true));
      await tester.pump();
      await _toggle(tester, open: true);
      await tester.pump();
      expect(_revealClip(), findsNothing);
      expect(find.text('Row 1'), findsOneWidget);
    });

    testWidgets('disposing mid reveal releases the controller', (tester) async {
      await tester.pumpWidget(const _Harness(open: false));
      await tester.pump();
      await _toggle(tester, open: true);
      await _step(tester, 48);
      await tester.pumpWidget(const SizedBox());
      await _settle(tester);
      expect(tester.takeException(), isNull);
    });
  });
}

/// The panel's own reveal clip, not the framework's ClipPaths.
Finder _revealClip() => find.byWidgetPredicate(
  (widget) =>
      widget is ClipPath &&
      widget.clipper?.runtimeType.toString() == '_RevealClipper',
);

Future<void> _step(WidgetTester tester, int ms) async {
  for (var t = 0; t < ms; t += 16) {
    await tester.pump(const Duration(milliseconds: 16));
  }
}

Future<void> _settle(WidgetTester tester) => _step(tester, 1500);

Future<void> _toggle(WidgetTester tester, {required bool open}) async {
  final state = tester.state<_HarnessState>(find.byType(_Harness));
  state.setOpen(open);
  await tester.pump();
}

class _Harness extends StatefulWidget {
  const _Harness({
    required this.open,
    this.reduce = false,
    this.bottomField = false,
  });

  static const fieldKey = ValueKey('field');

  final bool open;
  final bool reduce;
  final bool bottomField;

  @override
  State<_Harness> createState() => _HarnessState();
}

class _HarnessState extends State<_Harness> with TickerProviderStateMixin {
  final GlobalKey _triggerKey = GlobalKey();
  final GlobalKey _contentKey = GlobalKey();
  late bool _open;
  late final BeuiListboxReveal _reveal;

  @override
  void initState() {
    super.initState();
    _open = widget.open;
    _reveal = BeuiListboxReveal(vsync: this, open: _open);
  }

  @override
  void dispose() {
    _reveal.dispose();
    super.dispose();
  }

  void setOpen(bool open) {
    setState(() => _open = open);
    _reveal.run(open: open, instant: widget.reduce);
  }

  @override
  Widget build(BuildContext context) {
    final reduce = widget.reduce;
    return MediaQuery(
      data: MediaQuery.of(context).copyWith(disableAnimations: reduce),
      child: MaterialApp(
        theme: BeuiTextTheme.trackingNormal(
          ThemeData.light().copyWith(
            extensions: <ThemeExtension<dynamic>>[BeuiColors.light()],
          ),
        ),
        home: Scaffold(
          body: Align(
            alignment: widget.bottomField
                ? Alignment.bottomCenter
                : Alignment.topCenter,
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: BeuiOverlay(
                open: _open,
                barrier: false,
                trapFocus: false,
                onDismiss: () => setOpen(false),
                overlayBuilder: (context, animation, link) => BeuiListboxPanel(
                  link: link,
                  reveal: _reveal,
                  open: _open,
                  reduce: reduce,
                  triggerKey: _triggerKey,
                  contentKey: _contentKey,
                  width: 200,
                  measuredHeight: 96,
                  side: BeuiListboxSide.bottom,
                  child: const Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SizedBox(height: 32, child: Text('Row 1')),
                      SizedBox(height: 32, child: Text('Row 2')),
                      SizedBox(height: 32, child: Text('Row 3')),
                    ],
                  ),
                ),
                child: SizedBox(
                  key: _Harness.fieldKey,
                  width: 200,
                  height: 40,
                  child: KeyedSubtree(
                    key: _triggerKey,
                    child: const ColoredBox(color: Color(0xFFEEEEEE)),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
