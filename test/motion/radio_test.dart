import 'dart:ui' show Tristate;

import 'package:beui/beui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support.dart';

const _dot = ValueKey<String>('beui_radio_dot');

Widget _app({
  String? value,
  String? defaultValue,
  ValueChanged<String>? onChanged,
  bool reduce = false,
}) => beuiTestApp(
  BeuiRadioGroup<String>(
    key: const ValueKey('rg'),
    value: value,
    defaultValue: defaultValue,
    onChanged: onChanged,
    items: const [
      BeuiRadioItem(value: 'a', label: 'A'),
      BeuiRadioItem(value: 'b', label: 'B'),
      BeuiRadioItem(value: 'c', label: 'C'),
      BeuiRadioItem(value: 'd', label: 'D', enabled: false),
    ],
  ),
  reduce: reduce,
);

double _dotY(WidgetTester tester) => tester.getTopLeft(find.byKey(_dot)).dy;

SemanticsNode _itemSemantics(WidgetTester tester, String value) =>
    tester.getSemantics(
      find.byWidgetPredicate(
        (w) => w is BeuiRadioItem<String> && w.value == value,
      ),
    );

void main() {
  group('BeuiRadioGroup interaction', () {
    testWidgets('tap selects via onChanged (controlled)', (tester) async {
      String? changed;
      await tester.pumpWidget(_app(value: 'a', onChanged: (v) => changed = v));
      await tester.pumpAndSettle();
      await tester.tap(find.text('B'));
      await tester.pump();
      expect(changed, 'b');
    });

    testWidgets('dot is inset from inside the ring stroke', (tester) async {
      // Source: a `h-5 w-5 border-2` ring with an `inset-1` dot. CSS resolves
      // `inset` against the padding box, so the dot is 20 − 2×(2+4) = 8px.
      await tester.pumpWidget(_app(defaultValue: 'a'));
      await tester.pumpAndSettle();
      expect(tester.getSize(find.byKey(_dot)), const Size(8, 8));
    });

    testWidgets('uncontrolled selection moves the dot', (tester) async {
      await tester.pumpWidget(_app(defaultValue: 'a'));
      await tester.pumpAndSettle();
      final yA = _dotY(tester);

      await tester.tap(find.text('C'));
      await tester.pumpAndSettle();
      final yC = _dotY(tester);

      expect(yC, greaterThan(yA)); // C is below A, dot followed
      expect(_itemSemantics(tester, 'c'), isSemantics(isChecked: true));
    });

    testWidgets('disabled item does not select', (tester) async {
      String? changed;
      await tester.pumpWidget(
        _app(defaultValue: 'a', onChanged: (v) => changed = v),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('D'), warnIfMissed: false);
      await tester.pump();
      expect(changed, isNull);
    });

    testWidgets('Space activates the focused item', (tester) async {
      String? changed;
      await tester.pumpWidget(_app(value: 'a', onChanged: (v) => changed = v));
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pump();
      expect(changed, isNotNull);
    });
  });

  group('BeuiRadioGroup semantics', () {
    testWidgets('selected item is checked + mutually exclusive', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(_app(value: 'b'));
      await tester.pumpAndSettle();
      expect(
        _itemSemantics(tester, 'b'),
        isSemantics(
          isChecked: true,
          isInMutuallyExclusiveGroup: true,
          isEnabled: true,
        ),
      );
      expect(_itemSemantics(tester, 'a'), isSemantics(isChecked: false));
      handle.dispose();
    });

    testWidgets('disabled item reports not enabled', (tester) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(_app(value: 'a'));
      await tester.pumpAndSettle();
      expect(_itemSemantics(tester, 'd'), isSemantics(isEnabled: false));
      handle.dispose();
    });

    testWidgets('group exposes label, required, invalid, and error text', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      try {
        await tester.pumpWidget(
          beuiTestApp(
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                BeuiRadioGroup<String>(
                  key: const ValueKey('plan'),
                  semanticLabel: 'Plan',
                  required: true,
                  invalid: true,
                  error: 'Choose a plan.',
                  items: const [
                    BeuiRadioItem(value: 'starter', label: 'Starter'),
                    BeuiRadioItem(value: 'pro', label: 'Pro'),
                  ],
                ),
                BeuiRadioGroup<String>(
                  key: const ValueKey('valid'),
                  semanticLabel: 'Valid',
                  required: false,
                  invalid: false,
                  error: '',
                  items: const [BeuiRadioItem(value: 'a', label: 'A')],
                ),
              ],
            ),
          ),
        );
        await tester.pumpAndSettle();

        final planData = tester
            .getSemantics(find.byKey(const ValueKey('plan')))
            .getSemanticsData();
        expect(planData.label, 'Plan');
        expect(planData.flagsCollection.isRequired, Tristate.isTrue);
        expect(planData.validationResult, SemanticsValidationResult.invalid);
        expect(planData.hint, 'Choose a plan.');

        final validData = tester
            .getSemantics(find.byKey(const ValueKey('valid')))
            .getSemanticsData();
        expect(validData.label, 'Valid');
        expect(validData.flagsCollection.isRequired, Tristate.isFalse);
        expect(validData.validationResult, SemanticsValidationResult.none);
        expect(validData.hint, isEmpty);
      } finally {
        handle.dispose();
      }
    });

    testWidgets('validation props add no visuals to the group itself', (
      tester,
    ) async {
      await tester.pumpWidget(
        beuiTestApp(
          Column(
            mainAxisSize: MainAxisSize.min,
            children: const [
              BeuiRadioGroup<String>(
                key: ValueKey('plain'),
                items: [BeuiRadioItem(value: 'a', label: 'A')],
              ),
              BeuiRadioGroup<String>(
                key: ValueKey('marked'),
                semanticLabel: 'Plan',
                required: true,
                invalid: true,
                error: 'Choose a plan.',
                items: [BeuiRadioItem(value: 'a', label: 'A')],
              ),
            ],
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        tester.getSize(find.byKey(const ValueKey('marked'))),
        tester.getSize(find.byKey(const ValueKey('plain'))),
      );
      expect(find.text('Choose a plan.'), findsNothing);
      expect(find.text('Plan'), findsNothing);
    });

    testWidgets('external focusNode allows focusing an item from outside', (
      tester,
    ) async {
      final firstFocus = FocusNode(debugLabel: 'first_radio');
      final nextFocus = FocusNode(debugLabel: 'next_radio');
      addTearDown(firstFocus.dispose);
      addTearDown(nextFocus.dispose);

      await tester.pumpWidget(
        beuiTestApp(
          BeuiRadioGroup<String>(
            items: [
              BeuiRadioItem(
                value: 'starter',
                label: 'Starter',
                focusNode: firstFocus,
              ),
              const BeuiRadioItem(value: 'pro', label: 'Pro'),
            ],
          ),
        ),
      );
      await tester.pumpAndSettle();

      firstFocus.requestFocus();
      await tester.pump();
      expect(firstFocus.hasPrimaryFocus, isTrue);

      await tester.pumpWidget(
        beuiTestApp(
          BeuiRadioGroup<String>(
            items: [
              BeuiRadioItem(
                value: 'starter',
                label: 'Starter',
                focusNode: nextFocus,
              ),
              const BeuiRadioItem(value: 'pro', label: 'Pro'),
            ],
          ),
        ),
      );
      await tester.pump();
      nextFocus.requestFocus();
      await tester.pump();
      expect(nextFocus.hasPrimaryFocus, isTrue);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      // Caller-owned focus nodes remain undisposed.
      expect(() => firstFocus.hasFocus, returnsNormally);
      expect(() => nextFocus.hasFocus, returnsNormally);
    });
  });

  group('BeuiRadioGroup motion fidelity', () {
    testWidgets('dot glides between items under normal motion', (tester) async {
      await tester.pumpWidget(_app(value: 'a'));
      await tester.pumpAndSettle();
      final yA = _dotY(tester);

      await tester.pumpWidget(_app(value: 'c'));
      await tester.pump(); // let the post-frame measure retarget the dot
      await tester.pump(const Duration(milliseconds: 40));
      final yMid = _dotY(tester);
      await tester.pumpAndSettle();
      final yC = _dotY(tester);

      expect(yMid, greaterThan(yA));
      expect(yMid, lessThan(yC));
      expect(yC, greaterThan(yA));
    });

    testWidgets('dot snaps to selection under reduced motion', (tester) async {
      await tester.pumpWidget(_app(value: 'a', reduce: true));
      await tester.pumpAndSettle();
      final yA = _dotY(tester);

      await tester.pumpWidget(_app(value: 'c', reduce: true));
      await tester.pump(); // measure retargets
      await tester.pump(const Duration(milliseconds: 1));
      final yImmediate = _dotY(tester);
      await tester.pumpAndSettle();
      final yC = _dotY(tester);

      expect(yC, greaterThan(yA));
      expect(yImmediate, closeTo(yC, 0.5));
    });
  });

  testWidgets('rest-state golden', (tester) async {
    await tester.pumpWidget(_app(value: 'b'));
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(BeuiRadioGroup<String>),
      matchesGoldenFile('goldens/beui_radio.png'),
    );
  });
}
