import 'package:beui/beui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support.dart';

const _track = ValueKey<String>('beui_inline_slider_track');

void main() {
  testWidgets('arrow keys move between stops', (tester) async {
    double? changed;
    await tester.pumpWidget(
      beuiTestApp(
        BeuiInlineSlider(
          label: 'Icon size',
          defaultValue: 48,
          min: 8,
          max: 128,
          step: 8,
          onChanged: (v) => changed = v,
        ),
        width: 320,
      ),
    );
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    expect(changed, isNotNull);
    expect(changed! > 48, isTrue);
  });

  testWidgets('tap on track commits a stop', (tester) async {
    double? changed;
    await tester.pumpWidget(
      beuiTestApp(
        BeuiInlineSlider(
          label: 'Icon size',
          defaultValue: 48,
          min: 8,
          max: 128,
          step: 8,
          onChanged: (v) => changed = v,
        ),
        width: 320,
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(_track));
    await tester.pumpAndSettle();
    expect(changed, isNotNull);
  });

  testWidgets('reduced motion still updates the value', (tester) async {
    double? changed;
    await tester.pumpWidget(
      beuiTestApp(
        BeuiInlineSlider(
          label: 'Icon size',
          defaultValue: 8,
          min: 8,
          max: 128,
          step: 8,
          onChanged: (v) => changed = v,
        ),
        width: 320,
        reduce: true,
      ),
    );
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.end);
    await tester.pumpAndSettle();
    expect(changed, 128);
  });

  testWidgets('rest-state golden', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: BeuiTextTheme.trackingNormal(
          ThemeData.light().copyWith(extensions: [BeuiColors.light()]),
        ),
        home: const Scaffold(
          body: Center(
            child: SizedBox(
              width: 320,
              child: BeuiInlineSlider(
                label: 'Icon size',
                defaultValue: 48,
                min: 8,
                max: 128,
                step: 8,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(BeuiInlineSlider),
      matchesGoldenFile('goldens/beui_inline_slider.png'),
    );
  });

  group('BeuiInlineSlider track focus outline', () {
    List<BoxDecoration> trackOutlines(WidgetTester tester) => tester
        .widgetList<DecoratedBox>(
          find.descendant(
            of: find.byType(BeuiInlineSlider),
            matching: find.byType(DecoratedBox),
          ),
        )
        .map((d) => d.decoration)
        .whereType<BoxDecoration>()
        .where(
          (d) =>
              d.border?.top.color == BeuiColors.light().mutedForeground &&
              d.border?.top.width == 2,
        )
        .toList();

    testWidgets(
      'keyboard focus outlines the track (2px inset mutedForeground, radius 8)',
      (tester) async {
        await tester.pumpWidget(
          beuiTestApp(
            const BeuiInlineSlider(
              label: 'Icon size',
              defaultValue: 48,
              min: 8,
              max: 128,
              step: 8,
            ),
            width: 320,
          ),
        );
        await tester.pumpAndSettle();
        expect(trackOutlines(tester), isEmpty);

        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pumpAndSettle();
        final outlines = trackOutlines(tester);
        expect(outlines, hasLength(1));
        expect(outlines.single.borderRadius, BorderRadius.circular(8));
      },
    );

    testWidgets(
      'tap keeps focus without outline, ignores Alt/Ctrl/Meta, plain key reveals outline',
      (tester) async {
        double? changed;
        await tester.pumpWidget(
          beuiTestApp(
            BeuiInlineSlider(
              label: 'Icon size',
              defaultValue: 48,
              min: 8,
              max: 128,
              step: 8,
              onChanged: (v) => changed = v,
            ),
            width: 320,
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(_track));
        await tester.pumpAndSettle();
        expect(trackOutlines(tester), isEmpty);

        for (final modifier in const [
          LogicalKeyboardKey.altLeft,
          LogicalKeyboardKey.controlLeft,
          LogicalKeyboardKey.metaLeft,
        ]) {
          await tester.sendKeyDownEvent(modifier);
          await tester.sendKeyEvent(LogicalKeyboardKey.keyK);
          await tester.sendKeyUpEvent(modifier);
          await tester.pump();
          expect(
            trackOutlines(tester),
            isEmpty,
            reason: 'shortcut with $modifier must not show focus outline',
          );
        }

        final afterTap = changed ?? 48;
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
        await tester.pumpAndSettle();
        expect(changed, greaterThan(afterTap));
        expect(trackOutlines(tester), hasLength(1));

        // Tapping the already-focused track clears the outline.
        await tester.tap(find.byKey(_track));
        await tester.pumpAndSettle();
        expect(trackOutlines(tester), isEmpty);
      },
    );
  });
}
