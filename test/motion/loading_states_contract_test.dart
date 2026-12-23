import 'package:beui/beui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support.dart';

Widget _host(
  Widget child, {
  bool reduce = false,
  double width = 360,
  double textScale = 1,
}) {
  Widget inner = SizedBox(width: width, child: child);
  if (textScale != 1) {
    final scaled = inner;
    inner = Builder(
      builder: (context) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: TextScaler.linear(textScale)),
        child: scaled,
      ),
    );
  }
  return beuiTestApp(inner, reduce: reduce);
}

void main() {
  group('loading states contract', () {
    testWidgets(
      'the thinking shimmer reads its labels, then the app provider',
      (tester) async {
        await tester.pumpWidget(
          _host(const BeuiThinkingShimmer(labels: {'thinking': 'Denke…'})),
        );
        await tester.pump();
        expect(find.text('Denke…'), findsOneWidget);

        await tester.pumpWidget(
          _host(
            BeuiLocaleProvider(
              messages: const {
                'loadingStates': {'thinking': 'Nachdenken…'},
              },
              child: const BeuiThinkingShimmer(),
            ),
          ),
        );
        await tester.pump();
        expect(find.text('Nachdenken…'), findsOneWidget);
      },
    );

    testWidgets('an explicit text wins over every label', (tester) async {
      await tester.pumpWidget(
        _host(
          const BeuiThinkingShimmer(
            text: 'Explicit',
            labels: {'thinking': 'Denke…'},
          ),
        ),
      );
      await tester.pump();
      expect(find.text('Explicit'), findsOneWidget);
    });

    testWidgets(
      'agent progress names its verb and its status line per instance',
      (tester) async {
        final semantics = tester.ensureSemantics();
        await tester.pumpWidget(
          _host(
            const BeuiAgentProgress(
              elapsedSeconds: 3.5,
              labels: {'churning': 'Rechnet', 'inProgress': '{label} läuft'},
            ),
          ),
        );
        await tester.pump();
        expect(find.text('Rechnet'), findsOneWidget);
        expect(find.semantics.byLabel('Rechnet läuft'), findsOneWidget);
        semantics.dispose();
      },
    );

    testWidgets('a label given to the widget wins over the provider', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(
        _host(
          BeuiLocaleProvider(
            messages: const {
              'loadingStates': {
                'churning': 'Rechnet',
                'inProgress': '{label}, läuft',
              },
            },
            child: const BeuiAgentProgress(
              label: 'Indexing',
              elapsedSeconds: 1,
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.text('Indexing'), findsOneWidget);
      expect(find.semantics.byLabel('Indexing, läuft'), findsOneWidget);
      semantics.dispose();
    });

    testWidgets('the default phrases come from labels, then the provider', (
      tester,
    ) async {
      await tester.pumpWidget(
        _host(
          const BeuiReasoningText(labels: {'phraseThinking': 'Denke nach'}),
        ),
      );
      await tester.pump();
      expect(find.textContaining('Denke nach'), findsWidgets);

      await tester.pumpWidget(
        _host(
          BeuiLocaleProvider(
            messages: const {
              'loadingStates': {'phraseThinking': 'Grübelt'},
            },
            child: const BeuiReasoningText(),
          ),
        ),
      );
      await tester.pump();
      expect(find.textContaining('Grübelt'), findsWidgets);
    });

    testWidgets('a cascade keeps its letters plain until the last one lands, '
        'then fades the highlight band in', (tester) async {
      // A long interval, so the next change falls after this check.
      await tester.pumpWidget(
        _host(
          const BeuiReasoningText(
            interval: Duration(milliseconds: 2000),
            phrases: ['Thinking', 'Reading the context'],
          ),
        ),
      );
      await tester.pump();
      // The first phrase is settled: one shimmer over the whole phrase.
      expect(find.byType(BeuiTextShimmer), findsOneWidget);

      // The phrase changes at 2000ms. The letters roll in, and the highlight
      // is not there yet: no shimmer yet, only letters.
      await tester.pump(const Duration(milliseconds: 2000));
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byType(BeuiTextShimmer), findsNothing);

      // The band comes in only after the last letter has landed (about 675ms
      // after the change for this phrase), so it is not there at once. Step
      // through until it is.
      var waited = 0;
      while (find.byType(BeuiTextShimmer).evaluate().isEmpty && waited < 1000) {
        await tester.pump(const Duration(milliseconds: 20));
        waited += 20;
      }
      expect(find.byType(BeuiTextShimmer), findsOneWidget);
      expect(waited, greaterThan(0));
      // Once the transition is over the phrase is the settled shimmer: still
      // one band, not two. (Stays inside the 2000ms interval.)
      await pumpFrames(tester, 40);
      expect(find.byType(BeuiTextShimmer), findsOneWidget);
    });

    testWidgets('reduced motion shows the phrase at once, with no roll', (
      tester,
    ) async {
      await tester.pumpWidget(
        _host(
          const BeuiReasoningText(
            interval: Duration(milliseconds: 600),
            phrases: ['Thinking', 'Reading the context'],
          ),
          reduce: true,
        ),
      );
      await tester.pump(const Duration(milliseconds: 650));
      await tester.pump();
      expect(find.byType(BeuiTextShimmer), findsOneWidget);
      expect(find.text('Reading the context…'), findsWidgets);
    });

    testWidgets('disposal in the middle of a cascade throws nothing', (
      tester,
    ) async {
      await tester.pumpWidget(
        _host(
          const BeuiReasoningText(
            interval: Duration(milliseconds: 600),
            phrases: ['Thinking', 'Reading the context'],
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 650));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pumpWidget(const SizedBox.shrink());
      expect(tester.takeException(), isNull);
    });

    testWidgets(
      'text scale 2 at 360px fits the progress line and the cascade',
      (tester) async {
        await tester.pumpWidget(
          _host(
            const Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                BeuiAgentProgress(elapsedSeconds: 125.4, label: 'Churning'),
                BeuiReasoningText(),
              ],
            ),
            textScale: 2,
          ),
        );
        await pumpFrames(tester, 10);
        expect(tester.takeException(), isNull);
      },
    );
  });
}
