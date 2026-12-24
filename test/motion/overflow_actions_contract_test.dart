import 'package:beui/beui.dart';
import 'package:flutter_test/flutter_test.dart';
import '../support.dart';

const _primary = [BeuiOverflowActionItem(id: 'save', label: 'Save')];
const _overflow = [BeuiOverflowActionItem(id: 'share', label: 'Share')];

void main() {
  group('BeuiOverflowActions contract', () {
    testWidgets('labels translate the toggle; a string parameter still wins', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(
        beuiTestApp(
          const BeuiOverflowActions(
            primaryActions: _primary,
            overflowActions: _overflow,
            labels: {'open': 'Más', 'close': 'Menos'},
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.semantics.byLabel('Más'), findsOneWidget);

      await tester.tap(find.byIcon(LucideIcons.ellipsis));
      await tester.pumpAndSettle();
      expect(find.semantics.byLabel('Menos'), findsOneWidget);
      semantics.dispose();
    });

    testWidgets('openLabel and closeLabel override the labels map', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(
        beuiTestApp(
          const BeuiOverflowActions(
            primaryActions: _primary,
            overflowActions: _overflow,
            openLabel: 'Abrir',
            closeLabel: 'Cerrar',
            labels: {'open': 'Más', 'close': 'Menos'},
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.semantics.byLabel('Abrir'), findsOneWidget);
      expect(find.semantics.byLabel('Más'), findsNothing);
      semantics.dispose();
    });

    testWidgets('the English defaults stand when nothing is passed', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(
        beuiTestApp(
          const BeuiOverflowActions(
            primaryActions: _primary,
            overflowActions: _overflow,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.semantics.byLabel('Show extra actions'), findsOneWidget);
      semantics.dispose();
    });
  });
}
