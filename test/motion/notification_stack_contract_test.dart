import 'package:beui/beui.dart';
import 'package:beui/src/motion/notification_stack.dart'
    show beuiNotificationStackMessages;
import 'package:beui/src/motion/_focus_ring.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support.dart';

const _items = [
  BeuiNotificationStackItem(id: 'a', title: 'Build finished'),
  BeuiNotificationStackItem(id: 'b', title: 'New comment'),
  BeuiNotificationStackItem(id: 'c', title: 'Invite accepted'),
];

String? _labelStartingWith(String prefix) {
  final nodes = find.semantics
      .byPredicate((node) => (node.label).startsWith(prefix))
      .evaluate()
      .toList();
  return nodes.isEmpty ? null : nodes.first.label;
}

void main() {
  test('messages map carries every source key in English', () {
    expect(beuiNotificationStackMessages, {
      'collapsedLabel': 'Notifications',
      'expandedLabel': 'View all',
      'emptyLabel': 'All caught up',
      'collapsedAria': 'Notifications: {count}. Expand notifications.',
      'expandedAria': 'Notifications: {count}. {label}.',
    });
  });

  testWidgets('labels map overrides footer and accessible name', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      beuiTestApp(
        const BeuiNotificationStack(
          items: _items,
          labels: {
            'collapsedLabel': 'Benachrichtigungen',
            'collapsedAria': 'Benachrichtigungen: {count}. Aufklappen.',
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Benachrichtigungen'), findsOneWidget);
    expect(find.text('Notifications'), findsNothing);
    expect(
      _labelStartingWith('Benachrichtigungen: 3.'),
      'Benachrichtigungen: 3. Aufklappen.',
    );
    handle.dispose();
  });

  testWidgets('a direct string parameter wins over the labels map', (
    tester,
  ) async {
    await tester.pumpWidget(
      beuiTestApp(
        const BeuiNotificationStack(
          items: _items,
          collapsedLabel: 'Direct',
          labels: {'collapsedLabel': 'FromMap'},
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Direct'), findsOneWidget);
    expect(find.text('FromMap'), findsNothing);
  });

  testWidgets('the locale provider translates the empty state', (tester) async {
    await tester.pumpWidget(
      beuiTestApp(
        const BeuiLocaleProvider(
          messages: {
            'notificationStack': {'emptyLabel': 'Alles erledigt'},
          },
          child: BeuiNotificationStack(items: []),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Alles erledigt'), findsOneWidget);
    expect(find.text('All caught up'), findsNothing);
  });

  testWidgets('expanded accessible name reads the expanded footer text', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      beuiTestApp(
        const BeuiNotificationStack(
          items: _items,
          defaultExpanded: true,
          expandedLabel: 'Alle',
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(_labelStartingWith('Notifications: 3.'), 'Notifications: 3. Alle.');
    handle.dispose();
  });

  testWidgets('the count badge goes through the locale number formatter', (
    tester,
  ) async {
    await tester.pumpWidget(
      beuiTestApp(
        const BeuiLocaleProvider(
          formatNumber: _spell,
          child: BeuiNotificationStack(items: _items),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('three'), findsOneWidget);
    expect(find.text('3'), findsNothing);
  });

  testWidgets('a wide parent does not widen the stack or its empty state', (
    tester,
  ) async {
    for (final items in [_items, const <BeuiNotificationStackItem>[]]) {
      await tester.pumpWidget(
        beuiTestApp(BeuiNotificationStack(items: items), width: 600),
      );
      await tester.pumpAndSettle();
      final box = items.isEmpty
          ? find.ancestor(
              of: find.text('All caught up'),
              matching: find.byType(DecoratedBox),
            )
          : find.byType(BeuiFocusRing);
      expect(tester.getSize(box.first).width, 352);
    }
  });
}

String _spell(num value) => value == 3 ? 'three' : '$value';
