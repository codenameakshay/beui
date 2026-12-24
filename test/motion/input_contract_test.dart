import 'package:beui/beui.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support.dart';

/// Steps 16ms frames, as the rules ask: one long pump would skip the motion.
Future<void> _run(WidgetTester tester, int ms) async {
  for (var t = 0; t < ms; t += 16) {
    await tester.pump(const Duration(milliseconds: 16));
  }
}

Future<void> _pump(WidgetTester tester, {String? value, String? defaultValue}) {
  return tester.pumpWidget(
    beuiTestApp(
      BeuiInput(
        label: 'Email',
        placeholder: 'you@example.com',
        value: value,
        defaultValue: defaultValue,
        onChanged: (_) {},
      ),
    ),
  );
}

void main() {
  testWidgets('a controlled value going back to null restarts from the '
      'default, not the parent’s last text', (tester) async {
    await _pump(tester, value: 'ada@example.com');
    await tester.pump();
    expect(find.text('ada@example.com'), findsOneWidget);

    await _pump(tester, defaultValue: 'hello@example.com');
    await tester.pump();
    expect(find.text('ada@example.com'), findsNothing);
    expect(find.text('hello@example.com'), findsOneWidget);
  });

  testWidgets('the error line is announced through a live region', (
    tester,
  ) async {
    await tester.pumpWidget(
      beuiTestApp(const BeuiInput(label: 'Email', error: 'Enter an email.')),
    );
    await _run(tester, 300);
    final spoken = find.semantics
        .byPredicate((node) => node.flagsCollection.isLiveRegion)
        .evaluate()
        .map((node) => node.label);
    expect(spoken, contains('Enter an email.'));
  });
}
