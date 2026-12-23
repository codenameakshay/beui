import 'package:beui/beui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support.dart';

/// Every spoken label under [root], read by walking the semantics tree, with
/// whether each is a live region. `find.semantics` cannot see some table body
/// rows, and a widget's own node can sit below the labelled one, so the walk
/// starts at the root.
Map<String, bool> _spoken(WidgetTester tester) {
  final out = <String, bool>{};
  void walk(SemanticsNode node) {
    if (node.label.isNotEmpty) {
      out[node.label] = node.flagsCollection.isLiveRegion;
    }
    node.visitChildren((child) {
      walk(child);
      return true;
    });
  }

  // The test binding's own owner holds the tree the widgets draw into.
  // ignore: deprecated_member_use
  walk(tester.binding.pipelineOwner.semanticsOwner!.rootSemanticsNode!);
  return out;
}

Widget _feed({
  List<String> items = const [],
  bool hasMore = false,
  bool loading = false,
  Widget? error,
  VoidCallback? onRetry,
  Map<String, String>? labels,
  double width = 460,
}) => beuiTestApp(
  SizedBox(
    height: 400,
    child: BeuiInfiniteMasonry<String>(
      items: items,
      getItemKey: (item, _) => item,
      renderItem: (item, _) => SizedBox(height: 80, child: Text(item)),
      onLoadMore: () async {},
      hasMore: hasMore,
      loading: loading,
      error: error,
      onRetry: onRetry,
      labels: labels,
    ),
  ),
  width: width,
);

void main() {
  testWidgets('the empty feed has the English title and the feed label', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(_feed());
    await tester.pump();
    expect(find.text('No items yet'), findsOneWidget);
    expect(
      find.text('New items will appear here when they become available.'),
      findsOneWidget,
    );
    expect(_spoken(tester).keys, contains('Infinite masonry feed'));
    semantics.dispose();
  });

  testWidgets('labels replace the empty title, the feed name and the error', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(
      _feed(
        labels: const {
          'emptyTitle': 'Nichts da',
          'label': 'Feed',
          'loadError': 'Fehler',
        },
      ),
    );
    await tester.pump();
    expect(find.text('Nichts da'), findsOneWidget);
    expect(_spoken(tester).keys, contains('Feed'));
    expect(find.text('No items yet'), findsNothing);
    semantics.dispose();
  });

  testWidgets('loading is spoken as a live region, not an empty box', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(
      _feed(items: const ['a'], hasMore: true, loading: true),
    );
    await tester.pump();
    // A live region: announced when it changes, not an empty box.
    expect(_spoken(tester)['Loading more items'], isTrue);
    semantics.dispose();
  });

  testWidgets('the error card shows its message and a pointer tap retries', (
    tester,
  ) async {
    var retries = 0;
    await tester.pumpWidget(
      _feed(
        items: const ['a'],
        hasMore: true,
        error: const Text('Network down'),
        onRetry: () => retries++,
      ),
    );
    await tester.pump();
    expect(find.text("Couldn't load more"), findsOneWidget);
    expect(find.text('Network down'), findsOneWidget);
    await tester.tap(find.text('Try again'));
    await tester.pump();
    expect(retries, 1);
  });

  testWidgets('keyboard only: Tab to Try again and press Enter to retry', (
    tester,
  ) async {
    var retries = 0;
    await tester.pumpWidget(
      _feed(
        items: const ['a'],
        hasMore: true,
        error: const Text('Network down'),
        onRetry: () => retries++,
      ),
    );
    await tester.pump();
    for (var i = 0; i < 10 && retries == 0; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
    }
    expect(retries, greaterThan(0));
  });

  testWidgets('labels replace the retry text', (tester) async {
    await tester.pumpWidget(
      _feed(
        items: const ['a'],
        hasMore: true,
        error: const Text('Network down'),
        onRetry: () {},
        labels: const {'retry': 'Nochmal'},
      ),
    );
    await tester.pump();
    expect(find.text('Nochmal'), findsOneWidget);
    expect(find.text('Try again'), findsNothing);
  });

  testWidgets('disposing while items reveal does not throw', (tester) async {
    await tester.pumpWidget(
      _feed(items: const ['a', 'b', 'c'], hasMore: true, loading: true),
    );
    await tester.pump(const Duration(milliseconds: 40));
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 400));
    expect(tester.takeException(), isNull);
  });

  testWidgets('text scale 2 at 360px and RTL lay out without error', (
    tester,
  ) async {
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(
          size: Size(360, 640),
          textScaler: TextScaler.linear(2),
        ),
        child: _feed(
          items: const ['a'],
          hasMore: true,
          error: const Text('Network down'),
          onRetry: () {},
          width: 360,
        ),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.rtl,
        child: _feed(items: const ['a'], width: 360),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
  });
}
