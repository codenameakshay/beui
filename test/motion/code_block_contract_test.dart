import 'package:beui/beui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support.dart';

/// The child at 2x text scale, as a user with large type would see it.
Widget _scaled2(Widget child) => Builder(
  builder: (context) => MediaQuery(
    data: MediaQuery.of(
      context,
    ).copyWith(textScaler: const TextScaler.linear(2)),
    child: child,
  ),
);

void main() {
  group('BeuiCodeBlock contract', () {
    testWidgets('labels override the status and copy strings', (tester) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        beuiTestApp(
          BeuiCodeBlock(
            code: 'x',
            status: BeuiCodeBlockStatus.streaming,
            labels: const {
              'writing': 'Schreibt',
              'copy': 'Kopieren',
              'copied': 'Kopiert',
            },
            onCopy: () async {},
          ),
          width: 360,
        ),
      );
      // Streaming keeps a spinner running, so frames are stepped, not settled.
      await tester.pump();
      expect(find.text('Schreibt'), findsOneWidget);
      expect(find.bySemanticsLabel('Kopieren'), findsOneWidget);

      await tester.tap(find.byIcon(LucideIcons.copy));
      await tester.pump();
      expect(find.bySemanticsLabel('Kopiert'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('a copy that fails shows no copied state', (tester) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        beuiTestApp(
          BeuiCodeBlock(
            code: 'x',
            onCopy: () async => throw StateError('clipboard refused'),
          ),
          width: 360,
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(LucideIcons.copy));
      await tester.pumpAndSettle();
      // Nothing was copied, so nothing claims it was. The button and its
      // hover tooltip both say "Copy code", hence findsWidgets.
      expect(find.bySemanticsLabel('Copied'), findsNothing);
      expect(find.bySemanticsLabel('Copy code'), findsWidgets);
      expect(tester.takeException(), isNull);
      handle.dispose();
    });

    testWidgets('the copy control is reachable and activatable by keyboard', (
      tester,
    ) async {
      var copies = 0;
      await tester.pumpWidget(
        beuiTestApp(
          BeuiCodeBlock(
            code: 'x',
            onCopy: () {
              copies++;
            },
          ),
          width: 360,
        ),
      );
      await tester.pumpAndSettle();
      // Tab reaches the copy button, Space presses it.
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pump();
      expect(copies, 1);
    });

    testWidgets('reduced motion holds the streaming glyph still', (
      tester,
    ) async {
      await tester.pumpWidget(
        beuiTestApp(
          const BeuiCodeBlock(code: 'x', status: BeuiCodeBlockStatus.streaming),
          reduce: true,
          width: 360,
        ),
      );
      await tester.pump();
      // The loader glyph itself does not turn. (The shared icon swap may use
      // its own transitions, so look at the glyph's ancestors only.)
      expect(
        find.ancestor(
          of: find.byIcon(LucideIcons.loader_circle),
          matching: find.byType(RotationTransition),
        ),
        findsNothing,
      );
    });

    testWidgets('disposing while copied cancels the feedback timer', (
      tester,
    ) async {
      await tester.pumpWidget(
        beuiTestApp(BeuiCodeBlock(code: 'x', onCopy: () async {}), width: 360),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(LucideIcons.copy));
      await tester.pump();
      await tester.pumpWidget(const SizedBox());
      // The 1.6s timer would call setState on a dead state if it were live.
      await tester.pump(const Duration(seconds: 2));
      expect(tester.takeException(), isNull);
    });

    testWidgets('the header fits at text scale 2 in 360px', (tester) async {
      await tester.pumpWidget(
        beuiTestApp(
          _scaled2(
            const BeuiCodeBlock(
              code: 'const a = 1;',
              filename: 'a_long_file_name_for_the_header.tsx',
            ),
          ),
          width: 360,
        ),
      );
      await tester.pumpAndSettle();
      // Any overflow in the header is a reported test failure.
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets('the copy button sits at the end of the header', (tester) async {
    await tester.pumpWidget(
      beuiTestApp(
        const BeuiCodeBlock(code: 'a', filename: 'task.ts'),
        width: 360,
      ),
    );
    await tester.pump();
    final block = tester.getRect(find.byType(BeuiCodeBlock));
    final icon = tester.getRect(find.byIcon(LucideIcons.copy));
    // 12px of padding, then a 28px button with its 14px icon centred.
    expect(block.right - icon.right, moreOrLessEquals(12 + 7, epsilon: 0.5));
  });
}
