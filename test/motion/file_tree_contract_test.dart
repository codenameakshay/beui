import 'package:beui/beui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support.dart';

Widget _tree({
  String? ariaLabel,
  Map<String, String>? labels,
  ValueChanged<String>? onChanged,
}) {
  return beuiTestApp(
    SizedBox(
      width: 260,
      child: BeuiFileTree(
        ariaLabel: ariaLabel,
        labels: labels,
        onChanged: onChanged,
        children: const [
          BeuiFileTreeFile(value: 'readme', name: 'README.md'),
          BeuiFileTreeFile(value: 'pubspec', name: 'pubspec.yaml'),
        ],
      ),
    ),
  );
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 40; i++) {
    await tester.pump(const Duration(milliseconds: 16));
  }
}

/// The focus ring paints as a foreground decoration on the focused row.
Finder get _ring => find.byWidgetPredicate(
  (w) => w is Container && w.foregroundDecoration != null,
);

void main() {
  group('BeuiFileTree strings', () {
    testWidgets('labels override the tree name', (tester) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(_tree(labels: const {'label': 'Archivos'}));
      await _settle(tester);
      expect(find.bySemanticsLabel('Archivos'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('ariaLabel prop still wins over the labels map', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        _tree(ariaLabel: 'Project', labels: const {'label': 'Archivos'}),
      );
      await _settle(tester);
      expect(find.bySemanticsLabel('Project'), findsOneWidget);
      expect(find.bySemanticsLabel('Archivos'), findsNothing);
      handle.dispose();
    });

    testWidgets('the English default names the tree Files', (tester) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(_tree());
      await _settle(tester);
      expect(find.bySemanticsLabel('Files'), findsOneWidget);
      handle.dispose();
    });
  });

  group('BeuiFileTree focus and keyboard', () {
    testWidgets('keyboard focus draws the ring; a pointer tap does not', (
      tester,
    ) async {
      await tester.pumpWidget(_tree());
      await _settle(tester);

      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await _settle(tester);
      expect(_ring, findsOneWidget);

      await tester.tap(find.text('pubspec.yaml'));
      await _settle(tester);
      // A pointer press focuses the row, but the ring is keyboard-only.
      expect(_ring, findsNothing);
    });

    testWidgets('Tab then Enter picks the focused file', (tester) async {
      String? chosen;
      await tester.pumpWidget(_tree(onChanged: (v) => chosen = v));
      await _settle(tester);

      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await _settle(tester);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await _settle(tester);

      expect(chosen, 'readme');
    });

    testWidgets('a pointer tap picks the file under the pointer', (
      tester,
    ) async {
      String? chosen;
      await tester.pumpWidget(_tree(onChanged: (v) => chosen = v));
      await _settle(tester);

      await tester.tap(find.text('pubspec.yaml'));
      await _settle(tester);
      expect(chosen, 'pubspec');
    });
  });
}
