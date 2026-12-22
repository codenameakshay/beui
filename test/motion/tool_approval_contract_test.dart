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

/// Presses Tab until the nearest focus of [target] is the primary focus.
Future<void> _tabTo(WidgetTester tester, Finder target) async {
  for (var i = 0; i < 20; i++) {
    if (Focus.maybeOf(tester.element(target)) ==
        FocusManager.instance.primaryFocus) {
      return;
    }
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
  }
  fail('Tab never reached the target');
}

const _parameters = [
  BeuiToolApprovalParameter.text(id: 'cmd', label: 'Command', value: 'ls -la'),
];

/// A card whose status and open state a test drives from outside.
class _Driven extends StatefulWidget {
  const _Driven({required this.onApprove, required this.opened});

  final VoidCallback onApprove;
  final List<bool> opened;

  @override
  State<_Driven> createState() => _DrivenState();
}

class _DrivenState extends State<_Driven> {
  late BeuiToolApprovalStatus _status = BeuiToolApprovalStatus.pending;

  void approve() {
    widget.onApprove();
    setState(() => _status = BeuiToolApprovalStatus.approved);
  }

  @override
  Widget build(BuildContext context) => BeuiToolApproval(
    tool: 'terminal.run',
    parameters: _parameters,
    status: _status,
    onOpenChange: widget.opened.add,
    onApprove: approve,
    onDeny: () {},
  );
}

void main() {
  group('BeuiToolApproval contract', () {
    testWidgets('labels override every string the card shows', (tester) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        beuiTestApp(
          BeuiToolApproval(
            tool: 'terminal.run',
            parameters: _parameters,
            onApprove: () {},
            onAlwaysAllow: () {},
            onDeny: () {},
            labels: const {
              'title': 'Titel',
              'viewDetails': 'Details',
              'allowOnce': 'Einmal',
              'alwaysAllow': 'Immer',
              'deny': 'Nein',
              'pending': 'Freigabe',
            },
          ),
          width: 360,
        ),
      );
      await tester.pumpAndSettle();
      for (final text in [
        'Titel',
        'Details',
        'Einmal',
        'Immer',
        'Nein',
        'Freigabe',
      ]) {
        expect(find.text(text), findsOneWidget, reason: text);
      }
      handle.dispose();
    });

    testWidgets('each status key names the badge in that status', (
      tester,
    ) async {
      const labels = {
        'approving': 'Beim Zustimmen',
        'approved': 'Zugestimmt',
        'denied': 'Abgelehnt',
        'running': 'Läuft',
        'complete': 'Fertig',
        'error': 'Fehlgeschlagen',
      };
      const expected = {
        BeuiToolApprovalStatus.approving: 'Beim Zustimmen',
        BeuiToolApprovalStatus.approved: 'Zugestimmt',
        BeuiToolApprovalStatus.denied: 'Abgelehnt',
        BeuiToolApprovalStatus.running: 'Läuft',
        BeuiToolApprovalStatus.complete: 'Fertig',
        BeuiToolApprovalStatus.error: 'Fehlgeschlagen',
      };
      for (final entry in expected.entries) {
        await tester.pumpWidget(
          beuiTestApp(
            BeuiToolApproval(
              tool: 'terminal.run',
              status: entry.key,
              labels: labels,
            ),
            width: 360,
          ),
        );
        // Approving and running spin, so the frames are stepped, not settled.
        await tester.pump(const Duration(milliseconds: 400));
        expect(find.text(entry.value), findsOneWidget, reason: '${entry.key}');
      }
    });

    testWidgets('a dedicated parameter beats the labels map', (tester) async {
      await tester.pumpWidget(
        beuiTestApp(
          BeuiToolApproval(
            tool: 'terminal.run',
            onApprove: () {},
            allowOnceLabel: 'Explicit',
            labels: const {'allowOnce': 'From the map'},
          ),
          width: 360,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Explicit'), findsOneWidget);
      expect(find.text('From the map'), findsNothing);
    });

    testWidgets('the app provider fills a string the labels do not set', (
      tester,
    ) async {
      await tester.pumpWidget(
        BeuiLocaleProvider(
          messages: const {
            'toolApproval': {'allowOnce': 'Aus der App'},
          },
          child: beuiTestApp(
            BeuiToolApproval(tool: 'terminal.run', onApprove: () {}),
            width: 360,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Aus der App'), findsOneWidget);

      // The per-instance map still wins over the app.
      await tester.pumpWidget(
        BeuiLocaleProvider(
          messages: const {
            'toolApproval': {'allowOnce': 'Aus der App'},
          },
          child: beuiTestApp(
            BeuiToolApproval(
              tool: 'terminal.run',
              onApprove: () {},
              labels: const {'allowOnce': 'Vom Schild'},
            ),
            width: 360,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Vom Schild'), findsOneWidget);
      expect(find.text('Aus der App'), findsNothing);
    });

    testWidgets('the whole approval runs by keyboard and folds the details', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      final opened = <bool>[];
      var approved = 0;
      await tester.pumpWidget(
        beuiTestApp(
          _Driven(onApprove: () => approved++, opened: opened),
          width: 360,
        ),
      );
      await tester.pumpAndSettle();

      await _tabTo(tester, find.text('View details'));
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(opened, [true], reason: 'Enter opens the evidence');

      await _tabTo(tester, find.text('Allow once'));
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(approved, 1);
      // The decision made, the details fold, and the consumer hears it once.
      expect(opened, [true, false]);
      handle.dispose();
    });

    testWidgets('a decision with the details closed tells nobody', (
      tester,
    ) async {
      final opened = <bool>[];
      await tester.pumpWidget(
        beuiTestApp(_Driven(onApprove: () {}, opened: opened), width: 360),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Allow once'));
      await tester.pumpAndSettle();
      expect(opened, isEmpty);
    });

    testWidgets(
      'a controlled open stays with the parent and folds on decision',
      (tester) async {
        final opened = <bool>[];
        await tester.pumpWidget(
          beuiTestApp(
            BeuiToolApproval(
              tool: 'terminal.run',
              parameters: _parameters,
              open: true,
              onOpenChange: opened.add,
              onApprove: () {},
            ),
            width: 360,
          ),
        );
        await tester.pumpAndSettle();

        await tester.pumpWidget(
          beuiTestApp(
            BeuiToolApproval(
              tool: 'terminal.run',
              parameters: _parameters,
              open: true,
              status: BeuiToolApprovalStatus.approved,
              onOpenChange: opened.add,
            ),
            width: 360,
          ),
        );
        await tester.pumpAndSettle();
        expect(opened, [false], reason: 'the fold is asked of the parent');
      },
    );

    testWidgets('reduced motion: the status label rolls without moving', (
      tester,
    ) async {
      Future<double> roll(bool reduce) async {
        await tester.pumpWidget(
          beuiTestApp(
            BeuiToolApproval(tool: 'terminal.run', onApprove: () {}),
            width: 360,
            reduce: reduce,
          ),
        );
        await tester.pumpAndSettle();
        await tester.pumpWidget(
          beuiTestApp(
            BeuiToolApproval(
              tool: 'terminal.run',
              status: BeuiToolApprovalStatus.approved,
            ),
            width: 360,
            reduce: reduce,
          ),
        );
        // Part-way through the roll. The label is measured against its badge,
        // because the card is centred and its header moves as the actions fold.
        double labelOffset() {
          final badge = tester.getTopLeft(
            find
                .ancestor(
                  of: find.text('Approved'),
                  matching: find.byType(DecoratedBox),
                )
                .first,
          );
          return tester.getTopLeft(find.text('Approved')).dy - badge.dy;
        }

        await tester.pump(const Duration(milliseconds: 16));
        final during = labelOffset();
        await tester.pumpAndSettle();
        final settled = labelOffset();
        return during - settled;
      }

      expect(await roll(true), 0, reason: 'reduced motion does not move');
      expect(await roll(false), isNot(0), reason: 'full motion does roll');
    });

    testWidgets('disposing mid-roll does not throw', (tester) async {
      await tester.pumpWidget(
        beuiTestApp(
          BeuiToolApproval(tool: 'terminal.run', onApprove: () {}),
          width: 360,
        ),
      );
      await tester.pumpAndSettle();
      await tester.pumpWidget(
        beuiTestApp(
          BeuiToolApproval(
            tool: 'terminal.run',
            status: BeuiToolApprovalStatus.approved,
          ),
          width: 360,
        ),
      );
      await tester.pump(const Duration(milliseconds: 40));
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 300));
      expect(tester.takeException(), isNull);
    });

    testWidgets('text at 2x scale fits a 360px card without overflow', (
      tester,
    ) async {
      // A real page scrolls, so the card is given room to grow downwards.
      await tester.pumpWidget(
        beuiTestApp(
          _scaled2(
            SingleChildScrollView(
              child: BeuiToolApproval(
                tool: 'terminal.run.with.a.long.name',
                description: 'Runs a shell command in the project folder.',
                parameters: _parameters,
                onApprove: () {},
                onAlwaysAllow: () {},
                onDeny: () {},
              ),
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
