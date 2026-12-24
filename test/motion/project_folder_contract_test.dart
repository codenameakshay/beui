import 'package:beui/beui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support.dart';

final _previews = [
  for (var i = 0; i < 5; i++)
    BeuiProjectFolderPreview(
      id: '$i',
      content: Center(child: Text('ABCDE'[i])),
    ),
];

Future<void> _run(WidgetTester tester, int ms) async {
  for (var t = 0; t < ms; t += 16) {
    await tester.pump(const Duration(milliseconds: 16));
  }
}

void main() {
  testWidgets('labels fill the count, the description and the close button', (
    tester,
  ) async {
    Widget app(int count, {String? itemLabel}) => beuiTestApp(
      BeuiProjectFolder(
        title: 'Marke',
        previews: _previews,
        count: count,
        itemLabel: itemLabel,
        labels: const {
          'description': 'Neulich',
          'countOne': '{count} Datei',
          'countOther': '{count} Dateien',
          'close': '{title} schließen',
        },
      ),
    );
    await tester.pumpWidget(app(1));
    await tester.pumpAndSettle();
    expect(find.text('1 Datei'), findsOneWidget);
    expect(find.text('Neulich'), findsOneWidget);
    await tester.pumpWidget(app(3));
    expect(find.text('3 Dateien'), findsOneWidget);
    // A noun passed directly is English copy, and wins.
    await tester.pumpWidget(app(2, itemLabel: 'asset'));
    expect(find.text('2 assets'), findsOneWidget);
    await tester.tap(find.text('Marke'));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Marke schließen'), findsOneWidget);
  });

  testWidgets('cards fly out of the folder and home, and are never doubled', (
    tester,
  ) async {
    await tester.pumpWidget(
      beuiTestApp(BeuiProjectFolder(title: 'Brand', previews: _previews)),
    );
    await tester.pumpAndSettle();
    final home = tester.getCenter(find.text('A'));
    await tester.tap(find.text('Brand'));
    await _run(tester, 64);
    final flying = tester.getCenter(find.text('A'));
    await _run(tester, 1000);
    final out = tester.getCenter(find.text('A'));
    expect((out - home).distance, greaterThan(50));
    expect((flying - home).distance, lessThan((out - home).distance));
    expect(flying, isNot(home));

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    var doubled = 0;
    for (var t = 0; t < 640; t += 16) {
      await tester.pump(const Duration(milliseconds: 16));
      final cards = find.text('A').evaluate().length;
      expect(cards, greaterThan(0));
      if (cards > 1) doubled++;
    }
    // They overlap only for the hand-over, when both sit in the same place.
    expect(doubled, lessThanOrEqualTo(2));
    await tester.pumpAndSettle();
    expect((tester.getCenter(find.text('A')) - home).distance, lessThan(1));
  });

  testWidgets('a short screen scrolls to the last card', (tester) async {
    tester.view.physicalSize = const Size(360, 420);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      beuiTestApp(BeuiProjectFolder(title: 'Brand', previews: _previews)),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Brand'));
    await tester.pumpAndSettle();
    expect(tester.getCenter(find.text('E')).dy, greaterThan(420));
    await tester.drag(find.text('A'), const Offset(0, -600));
    await tester.pumpAndSettle();
    expect(tester.getCenter(find.text('E')).dy, lessThan(420));
    // A press beside the cards still closes it.
    await tester.tapAt(const Offset(4, 200));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Close Brand'), findsNothing);
  });

  testWidgets('a parent that closes it gets focus back on the folder', (
    tester,
  ) async {
    Widget app({required bool expanded}) => beuiTestApp(
      BeuiProjectFolder(
        title: 'Brand',
        previews: _previews,
        expanded: expanded,
      ),
    );
    await tester.pumpWidget(app(expanded: true));
    await tester.pumpAndSettle();
    expect(find.text('A'), findsOneWidget);
    await tester.pumpWidget(app(expanded: false));
    await _run(tester, 700);
    await tester.pumpAndSettle();
    expect(find.text('A'), findsOneWidget);
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'BeuiProjectFolder');
  });

  testWidgets('large text grows the front instead of cutting it', (
    tester,
  ) async {
    await tester.pumpWidget(
      Builder(
        builder: (context) => MediaQuery.withClampedTextScaling(
          minScaleFactor: 2,
          maxScaleFactor: 2,
          child: beuiTestApp(
            BeuiProjectFolder(title: 'Brand direction', previews: _previews),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
