import 'package:beui/beui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support.dart';

/// Whether any digit column is translated up, which means it is not at rest
/// on its first digit.
bool _anyColumnTranslated(WidgetTester tester) {
  return tester
      .widgetList<Transform>(
        find.descendant(
          of: find.byType(BeuiNumberTicker),
          matching: find.byType(Transform),
        ),
      )
      .any((transform) => transform.transform.getTranslation().y < 0);
}

void main() {
  testWidgets('locale true uses the locale provider formatter', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      beuiTestApp(
        BeuiLocaleProvider(
          // The formatter gets the rounded number, a double here (1234.0).
          formatNumber: (n) => 'N${n.round()}',
          child: const BeuiNumberTicker(value: 1234, locale: true),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.bySemanticsLabel('N1234'), findsOneWidget);
    handle.dispose();
  });

  testWidgets('locale false ignores the locale provider formatter', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      beuiTestApp(
        BeuiLocaleProvider(
          formatNumber: (n) => 'N$n',
          child: const BeuiNumberTicker(value: 1234),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.bySemanticsLabel('1234'), findsOneWidget);
    handle.dispose();
  });

  testWidgets(
    'a BCP 47 tag is accepted; without formatNumber it groups en-US',
    (tester) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        beuiTestApp(const BeuiNumberTicker(value: 1234, locale: 'de-DE')),
      );
      await tester.pumpAndSettle();

      // Flutter core has no locale-aware grouping: this is the known
      // difference from the source's toLocaleString for a pinned tag.
      expect(find.bySemanticsLabel('1,234'), findsOneWidget);
      handle.dispose();
    },
  );

  testWidgets('a non-bool, non-string locale is rejected', (tester) async {
    expect(() => BeuiNumberTicker(value: 1, locale: 1), throwsAssertionError);
  });

  testWidgets('animateOnMount false starts with the value in place', (
    tester,
  ) async {
    await tester.pumpWidget(
      beuiTestApp(const BeuiNumberTicker(value: 7, animateOnMount: false)),
    );
    await tester.pump();

    expect(_anyColumnTranslated(tester), isTrue);
  });

  testWidgets('animateOnMount true rolls up from zero on mount', (
    tester,
  ) async {
    await tester.pumpWidget(beuiTestApp(const BeuiNumberTicker(value: 7)));
    await tester.pump();

    expect(_anyColumnTranslated(tester), isFalse);
  });

  testWidgets('a prefix keeps its trailing space', (tester) async {
    await tester.pumpWidget(
      beuiTestApp(
        const BeuiNumberTicker(value: 5, prefix: '\$ ', animateOnMount: false),
      ),
    );
    await tester.pump();

    expect(find.text('\$ '), findsOneWidget);
  });
}
