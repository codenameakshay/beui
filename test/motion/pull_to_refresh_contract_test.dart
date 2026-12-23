import 'package:beui/beui.dart';
import 'package:beui/src/motion/pull_to_refresh.dart'
    show beuiPullToRefreshMessages;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support.dart';

/// The live regions a screen reader would speak, by their label.
List<String> _spoken() => find.semantics
    .byPredicate((node) => node.flagsCollection.isLiveRegion)
    .evaluate()
    .map((node) => node.label)
    .where((label) => label.isNotEmpty)
    .toList();

Widget _refresh({bool refreshing = false, BeuiMessages? labels}) {
  return beuiTestApp(
    SizedBox(
      height: 400,
      width: 360,
      child: BeuiPullToRefresh(
        onRefresh: () async {},
        refreshing: refreshing,
        labels: labels,
        child: const SizedBox(height: 800, child: Text('content')),
      ),
    ),
  );
}

void main() {
  test('messages map carries every source key in English', () {
    expect(beuiPullToRefreshMessages, {
      'pulling': 'Pull to refresh',
      'release': 'Release to refresh',
      'refreshing': 'Refreshing',
      'label': 'Refreshable content',
    });
  });

  testWidgets('labels map names the refreshable region', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(_refresh(labels: {'label': 'Liste aktualisieren'}));
    await tester.pumpAndSettle();

    expect(find.bySemanticsLabel('Liste aktualisieren'), findsOneWidget);
    expect(find.bySemanticsLabel('Refreshable content'), findsNothing);
    handle.dispose();
  });

  testWidgets('labels map translates the refreshing status text', (
    tester,
  ) async {
    await tester.pumpWidget(
      _refresh(refreshing: true, labels: {'refreshing': 'Lädt'}),
    );
    // The refresh indicator loops, so it never settles: pump a fixed time.
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text('Lädt'), findsOneWidget);
    expect(find.text('Refreshing'), findsNothing);
  });

  testWidgets('the status is silent at mount', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(_refresh());
    await tester.pumpAndSettle();

    expect(_spoken(), isEmpty);
    handle.dispose();
  });

  testWidgets('starting a refresh speaks the new status once', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(_refresh());
    await tester.pumpAndSettle();

    await tester.pumpWidget(_refresh(refreshing: true));
    await tester.pump(const Duration(milliseconds: 400));

    expect(_spoken(), ['Refreshing']);
    handle.dispose();
  });
}
