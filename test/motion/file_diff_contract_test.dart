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

const _three = <BeuiFileDiffLine>[
  BeuiFileDiffLine(
    id: 'a',
    content: 'const a = 1;',
    type: BeuiFileDiffLineType.added,
    newLine: 1,
  ),
  BeuiFileDiffLine(
    id: 'b',
    content: 'const b = 2;',
    type: BeuiFileDiffLineType.added,
    newLine: 2,
  ),
  BeuiFileDiffLine(
    id: 'c',
    content: 'const c = 3;',
    type: BeuiFileDiffLineType.added,
    newLine: 3,
  ),
  BeuiFileDiffLine(
    id: 'd',
    content: 'const d = 4;',
    type: BeuiFileDiffLineType.removed,
    oldLine: 1,
  ),
];

void main() {
  group('BeuiFileDiff contract', () {
    testWidgets('labels override the header, status and copy strings', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        beuiTestApp(
          BeuiFileDiff(
            file: 'lib/a.ts',
            lines: _three,
            status: BeuiFileDiffStatus.complete,
            labels: const {
              'applied': 'Angewendet',
              'copy': 'Kopieren',
              'changes': 'Änderungen',
            },
            copyText: 'x',
          ),
          width: 360,
        ),
      );
      await tester.pumpAndSettle();
      // The status glyph's label is merged into the header button's label, so
      // match it inside that label.
      expect(find.bySemanticsLabel(RegExp('Angewendet')), findsOneWidget);
      expect(find.bySemanticsLabel('Kopieren'), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('Änderungen')), findsOneWidget);
      handle.dispose();
    });

    testWidgets('a copy that fails shows no copied state', (tester) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        beuiTestApp(
          BeuiFileDiff(
            file: 'a.ts',
            lines: _three,
            status: BeuiFileDiffStatus.complete,
            onCopy: () async => throw StateError('clipboard refused'),
          ),
          width: 360,
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(LucideIcons.copy));
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('Copied'), findsNothing);
      expect(tester.takeException(), isNull);
      handle.dispose();
    });

    testWidgets('Tab reaches the copy control and Space copies', (
      tester,
    ) async {
      var copies = 0;
      await tester.pumpWidget(
        beuiTestApp(
          BeuiFileDiff(
            file: 'a.ts',
            lines: _three,
            status: BeuiFileDiffStatus.complete,
            onCopy: () {
              copies++;
            },
          ),
          width: 360,
        ),
      );
      await tester.pumpAndSettle();
      // The disclosure header takes the first Tab; the copy control the next.
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pump();
      expect(copies, 1);
    });

    testWidgets('the change bar has five blocks split by the counts', (
      tester,
    ) async {
      await tester.pumpWidget(
        beuiTestApp(
          BeuiFileDiff(
            file: 'a.ts',
            lines: _three,
            status: BeuiFileDiffStatus.complete,
          ),
          width: 360,
        ),
      );
      await tester.pumpAndSettle();
      final blocks = tester
          .widgetList<AnimatedContainer>(
            find.descendant(
              of: find.byType(BeuiFileDiff),
              matching: find.byType(AnimatedContainer),
            ),
          )
          .toList();
      // Three additions of four changes: round(3 / 4 * 5) = 4 green blocks.
      expect(blocks, hasLength(5));
      Color colorOf(AnimatedContainer block) =>
          (block.decoration! as BoxDecoration).color!;
      for (var i = 0; i < 4; i++) {
        expect(colorOf(blocks[i]), const Color(0xFF00BC7D));
      }
      expect(colorOf(blocks[4]), const Color(0xFFFF2056));
    });

    testWidgets('a streamed line eases in; lines present at mount do not', (
      tester,
    ) async {
      await tester.pumpWidget(
        beuiTestApp(
          BeuiFileDiff(
            file: 'a.ts',
            lines: _three.sublist(0, 2),
            status: BeuiFileDiffStatus.complete,
          ),
          width: 360,
        ),
      );
      await tester.pumpAndSettle();
      double opacityOf(String text) => tester
          .widgetList<Opacity>(
            find.ancestor(of: find.text(text), matching: find.byType(Opacity)),
          )
          .map((o) => o.opacity)
          .fold<double>(1, (a, b) => a * b);
      // Present at mount: shown at once.
      expect(opacityOf('const a = 1;'), 1);

      await tester.pumpWidget(
        beuiTestApp(
          BeuiFileDiff(
            file: 'a.ts',
            lines: _three,
            status: BeuiFileDiffStatus.complete,
          ),
          width: 360,
        ),
      );
      await tester.pump();
      // The new line starts transparent and eases in over 180ms.
      expect(opacityOf('const c = 3;'), lessThan(1));
      await tester.pump(const Duration(milliseconds: 200));
      expect(opacityOf('const c = 3;'), 1);
    });

    testWidgets('disposing while a line eases in does not throw', (
      tester,
    ) async {
      await tester.pumpWidget(
        beuiTestApp(
          BeuiFileDiff(
            file: 'a.ts',
            lines: _three.sublist(0, 1),
            status: BeuiFileDiffStatus.complete,
          ),
          width: 360,
        ),
      );
      await tester.pumpAndSettle();
      await tester.pumpWidget(
        beuiTestApp(
          BeuiFileDiff(
            file: 'a.ts',
            lines: _three,
            status: BeuiFileDiffStatus.complete,
          ),
          width: 360,
        ),
      );
      await tester.pump(const Duration(milliseconds: 16));
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 300));
      expect(tester.takeException(), isNull);
    });

    testWidgets('the header fits at text scale 2 in 360px', (tester) async {
      await tester.pumpWidget(
        beuiTestApp(
          _scaled2(
            const BeuiFileDiff(
              file: 'lib/features/a_very_long_path/component_name.tsx',
              lines: _three,
              status: BeuiFileDiffStatus.complete,
            ),
          ),
          width: 360,
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  });
}
