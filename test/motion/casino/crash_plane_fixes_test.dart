import 'package:beui/beui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'casino_test_support.dart';

/// The readout's multiplier: the one stage number that is not in the button.
String _readout(WidgetTester tester) => tester
    .widgetList<Text>(find.byType(Text))
    .map((text) => text.data ?? '')
    .singleWhere((text) => RegExp(r'^\d+\.\d{2}×$').hasMatch(text));

/// The main button's visible label.
String _buttonText(WidgetTester tester) {
  final text = tester.widget<Text>(
    find
        .descendant(
          of: find.byKey(const ValueKey('crash-main')),
          matching: find.byType(Text),
        )
        .first,
  );
  return text.data!;
}

/// Whether the primary focus sits in the crash main action. The sound toggle is
/// a button too, so a type check alone would match it.
bool _focusIsMainAction() {
  final context = FocusManager.instance.primaryFocus?.context;
  final button = context?.findAncestorWidgetOfExactType<BeuiButton>();
  return button?.key == const ValueKey('crash-main');
}

void main() {
  testWidgets('the cash-out button climbs with the readout, frame by frame', (
    tester,
  ) async {
    await tester.pumpWidget(
      casinoTestHost(const BeuiCrash(getCrashPoint: _ten)),
    );
    await tester.tap(find.byKey(const ValueKey('crash-main')));
    await casinoRunFrames(tester, 1500);
    final first = _readout(tester);
    expect(_buttonText(tester), 'Cash out $first');

    await casinoRunFrames(tester, 800);
    final later = _readout(tester);
    expect(later, isNot(first), reason: 'the flight is climbing');
    expect(_buttonText(tester), 'Cash out $later');
  });

  testWidgets('the button keeps one spoken name while the number climbs', (
    tester,
  ) async {
    await tester.pumpWidget(
      casinoTestHost(const BeuiCrash(getCrashPoint: _ten)),
    );
    await tester.tap(find.byKey(const ValueKey('crash-main')));
    await casinoRunFrames(tester, 500);
    expect(find.bySemanticsLabel('Cash out'), findsOneWidget);
    // The number is not in the spoken name, so a screen reader does not
    // repeat a changing value.
    await casinoRunFrames(tester, 1000);
    expect(find.bySemanticsLabel('Cash out'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp(r'Cash out \d')), findsNothing);
  });

  testWidgets('the Auto menu shows the Lucide chevron', (tester) async {
    await tester.pumpWidget(casinoTestHost(const BeuiCrash()));
    expect(find.byIcon(LucideIcons.chevron_down), findsOneWidget);
  });

  testWidgets(
    'controlled with a null target means no target, not the default',
    (tester) async {
      await tester.pumpWidget(
        casinoTestHost(
          const BeuiCrash(controlled: true, defaultAutoCashOut: 2),
        ),
      );
      expect(find.bySemanticsLabel('Auto Off'), findsOneWidget);
      expect(find.bySemanticsLabel('Auto 2×'), findsNothing);
    },
  );

  testWidgets('uncontrolled keeps the default target', (tester) async {
    await tester.pumpWidget(
      casinoTestHost(const BeuiCrash(defaultAutoCashOut: 2)),
    );
    expect(find.bySemanticsLabel('Auto 2×'), findsOneWidget);
  });

  testWidgets('keyboard alone: choose the Auto target, then Start and play', (
    tester,
  ) async {
    final changes = <double?>[];
    await tester.pumpWidget(
      casinoTestHost(
        BeuiCrash(getCrashPoint: _ten, onAutoCashOutChange: changes.add),
      ),
    );
    // Tab to the Auto menu, open it, move to 1.5× and choose it.
    await casinoTabUntil(tester, () => casinoFocusIsIn<BeuiSelect>());
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(changes, [1.5]);
    expect(find.bySemanticsLabel('Auto 1.5×'), findsOneWidget);

    // Tab to the main button and start the round with Enter.
    await casinoTabUntil(tester, () => _focusIsMainAction());
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await casinoRunFrames(tester, 200);
    expect(find.text('IN FLIGHT'), findsOneWidget);
  });
}

double _ten() => 10;
