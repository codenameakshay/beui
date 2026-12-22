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

BeuiToolResult _result({
  VoidCallback? onRetry,
  VoidCallback? onCopy,
  Map<String, String>? labels,
  String title = 'Run the suite',
}) => BeuiToolResult(
  tool: 'terminal.run',
  title: title,
  status: BeuiToolResultStatus.success,
  copyText: 'output',
  onCopy: onCopy == null ? null : () async => onCopy(),
  onRetry: onRetry,
  labels: labels,
  child: const BeuiToolResultOutput(code: 'npm test'),
);

void main() {
  group('BeuiToolResult contract', () {
    testWidgets('labels override the copy and retry actions', (tester) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        beuiTestApp(
          _result(
            onRetry: () {},
            labels: const {'copy': 'Kopieren', 'retry': 'Wiederholen'},
          ),
          width: 360,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('Kopieren'), findsOneWidget);
      expect(find.bySemanticsLabel('Wiederholen'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('a copy that fails shows no copied state', (tester) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        beuiTestApp(
          BeuiToolResult(
            tool: 'x',
            title: 'Refused',
            status: BeuiToolResultStatus.success,
            copyText: 'output',
            onCopy: () async => throw StateError('clipboard refused'),
            child: const BeuiToolResultOutput(code: 'x'),
          ),
          width: 360,
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('Copy result'));
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('Copied'), findsNothing);
      expect(tester.takeException(), isNull);
      handle.dispose();
    });

    testWidgets('Tab reaches the copy action and Enter runs it', (
      tester,
    ) async {
      var copies = 0;
      await tester.pumpWidget(
        beuiTestApp(_result(onCopy: () => copies++), width: 360),
      );
      await tester.pumpAndSettle();
      // Focus order: the header toggle, the output (selectable text), then the
      // copy action.
      for (var i = 0; i < 3; i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pumpAndSettle();
      }
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(copies, 1);
    });

    testWidgets('Tab reaches the retry action and Space runs it', (
      tester,
    ) async {
      var retries = 0;
      await tester.pumpWidget(
        beuiTestApp(_result(onRetry: () => retries++), width: 360),
      );
      await tester.pumpAndSettle();
      // Header, output, copy (copyText is set), then retry.
      for (var i = 0; i < 4; i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pumpAndSettle();
      }
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pump();
      expect(retries, 1);
    });

    testWidgets('disposing while copied cancels the feedback timer', (
      tester,
    ) async {
      await tester.pumpWidget(beuiTestApp(_result(onCopy: () {}), width: 360));
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('Copy result'));
      await tester.pump();
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 2));
      expect(tester.takeException(), isNull);
    });

    testWidgets('the header wraps and fits at text scale 2 in 360px', (
      tester,
    ) async {
      await tester.pumpWidget(
        beuiTestApp(
          _scaled2(
            _result(
              title: 'A long tool title that must wrap or truncate cleanly',
              onRetry: () {},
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
