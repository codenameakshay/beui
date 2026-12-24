import 'package:beui/beui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support.dart';

/// The activity in the themed app. [extensions] adds a theme, after the palette.
Widget _host(
  Widget child, {
  bool reduce = false,
  double width = 400,
  double textScale = 1,
  List<ThemeExtension<dynamic>> extensions = const [],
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
  return beuiTestApp(inner, reduce: reduce, extensions: extensions);
}

/// Owns the open state, the way an app does when it controls `open`.
class _ControlledActivity extends StatefulWidget {
  const _ControlledActivity({
    required this.items,
    required this.status,
    required this.log,
    this.collapseOnComplete = true,
  });

  final List<BeuiAgentActivityItem> items;
  final BeuiAgentActivityStatus status;
  final List<bool> log;
  final bool collapseOnComplete;

  @override
  State<_ControlledActivity> createState() => _ControlledActivityState();
}

class _ControlledActivityState extends State<_ControlledActivity> {
  bool? _open;

  @override
  Widget build(BuildContext context) {
    return BeuiAgentActivity(
      items: widget.items,
      status: widget.status,
      duration: 75,
      collapseOnComplete: widget.collapseOnComplete,
      open: _open,
      onOpenChange: (next) {
        widget.log.add(next);
        // Parent state changes here: this must not run mid-build.
        setState(() => _open = next);
      },
    );
  }
}

const _tool = BeuiAgentActivityTool(
  id: 't1',
  action: 'read',
  target: 'lib/src/app.dart',
);

void main() {
  group('BeuiAgentActivity contract', () {
    testWidgets('labels replace the live label and the summary per instance', (
      tester,
    ) async {
      await tester.pumpWidget(
        _host(
          const BeuiAgentActivity(
            items: [BeuiAgentActivityStep(id: 's', label: 'Lesen')],
            status: BeuiAgentActivityStatus.working,
            labels: {'thinking': 'Überlegt…'},
          ),
        ),
      );
      await tester.pump();
      expect(find.text('Überlegt…'), findsOneWidget);
      expect(find.text('Thinking…'), findsNothing);
    });

    testWidgets('the app provider names the summary; labels win over it', (
      tester,
    ) async {
      await tester.pumpWidget(
        _host(
          BeuiLocaleProvider(
            messages: const {
              'agentActivity': {
                'searched': 'Im Netz gesucht',
                'moreResults': '{count} weitere',
              },
            },
            child: const BeuiAgentActivity(
              items: [
                BeuiAgentActivitySearch(
                  id: 'q',
                  query: 'flutter',
                  results: [BeuiAgentSearchResult(id: 'r', title: 'Docs')],
                  moreCount: 5,
                ),
              ],
              status: BeuiAgentActivityStatus.complete,
              defaultOpen: true,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Im Netz gesucht'), findsOneWidget);
      expect(find.text('5 weitere'), findsOneWidget);
    });

    testWidgets('the plural summary reads from labels, singular and plural', (
      tester,
    ) async {
      await tester.pumpWidget(
        _host(
          const BeuiAgentActivity(
            items: [
              _tool,
              BeuiAgentActivityTool(id: 't2', action: 'run', target: 'ls'),
            ],
            status: BeuiAgentActivityStatus.complete,
            labels: {
              'ranToolsOne': 'Ein Werkzeug',
              'ranToolsOther': 'Führte {count} Werkzeuge aus',
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Führte 2 Werkzeuge aus'), findsOneWidget);
    });

    testWidgets(
      'a themed BeuiAgentStrings still works, and labels win over it',
      (tester) async {
        await tester.pumpWidget(
          _host(
            const BeuiAgentActivity(
              items: [BeuiAgentActivitySearch(id: 'q', query: 'x')],
              status: BeuiAgentActivityStatus.working,
            ),
            extensions: [
              BeuiAgentTheme(
                strings: const BeuiAgentStrings().copyWith(
                  activitySearching: 'Suche…',
                ),
              ),
            ],
          ),
        );
        await tester.pump();
        expect(find.text('Suche…'), findsOneWidget);

        await tester.pumpWidget(
          _host(
            const BeuiAgentActivity(
              items: [BeuiAgentActivitySearch(id: 'q', query: 'x')],
              status: BeuiAgentActivityStatus.working,
              labels: {'searching': 'Recherche…'},
            ),
            extensions: [
              BeuiAgentTheme(
                strings: const BeuiAgentStrings().copyWith(
                  activitySearching: 'Suche…',
                ),
              ),
            ],
          ),
        );
        await tester.pump();
        expect(find.text('Recherche…'), findsOneWidget);
      },
    );

    testWidgets('durations read from labels, down to the seconds', (
      tester,
    ) async {
      await tester.pumpWidget(
        _host(
          const BeuiAgentActivity(
            items: [BeuiAgentActivityStep(id: 's', label: 'Plan')],
            status: BeuiAgentActivityStatus.complete,
            duration: 75,
            labels: {'minutesSeconds': '{minutes} min {seconds} s'},
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Thought for 1 min 15 s'), findsOneWidget);
    });

    testWidgets(
      'a known tool verb is translated; an unknown one is shown as typed',
      (tester) async {
        await tester.pumpWidget(
          _host(
            const BeuiAgentActivity(
              items: [
                _tool,
                BeuiAgentActivityTool(id: 't2', action: 'fetch', target: 'a'),
              ],
              status: BeuiAgentActivityStatus.working,
              contentType: BeuiAgentActivityContentType.tool,
              labels: {'read': 'Lesen'},
            ),
          ),
        );
        await tester.pump();
        expect(find.text('Lesen'), findsOneWidget);
        expect(find.text('Fetch'), findsOneWidget);
        expect(find.text('Read'), findsNothing);
      },
    );

    testWidgets('a run moves through working, then each way it can end', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      Widget run(BeuiAgentActivityStatus status) => _host(
        BeuiAgentActivity(
          items: const [_tool],
          status: status,
          collapseOnComplete: true,
        ),
      );

      // A run starts in the working phase, with the shimmer and the live label.
      await tester.pumpWidget(run(BeuiAgentActivityStatus.working));
      await tester.pump();
      expect(find.text('Running tools…'), findsOneWidget);
      expect(find.semantics.byLabel('Running tools…'), findsOneWidget);

      // A clean finish folds away: the trigger reports it collapsed.
      await tester.pumpWidget(run(BeuiAgentActivityStatus.complete));
      await pumpFrames(tester, 40);
      expect(find.text('Ran 1 tool'), findsOneWidget);
      expect(find.semantics.byLabel('Completed'), findsOneWidget);
      expect(
        tester.getSemantics(find.bySemanticsLabel('Ran 1 tool')),
        isSemantics(hasExpandedState: true, isExpanded: false),
      );

      // Each failure starts from a working run, so it force-opens from there.
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpWidget(run(BeuiAgentActivityStatus.working));
      await tester.pumpWidget(run(BeuiAgentActivityStatus.failed));
      await pumpFrames(tester, 40);
      expect(find.text('Failed · Ran 1 tool'), findsOneWidget);
      expect(find.semantics.byLabel('Failed'), findsOneWidget);
      expect(
        tester.getSemantics(find.bySemanticsLabel('Failed · Ran 1 tool')),
        isSemantics(hasExpandedState: true, isExpanded: true),
      );

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpWidget(run(BeuiAgentActivityStatus.working));
      await tester.pumpWidget(run(BeuiAgentActivityStatus.cancelled));
      await pumpFrames(tester, 40);
      expect(find.text('Cancelled · Ran 1 tool'), findsOneWidget);
      expect(find.semantics.byLabel('Cancelled'), findsOneWidget);
      semantics.dispose();
    });

    testWidgets(
      'folding with status: the consumer hears the change after the frame, '
      'and its own setState is allowed',
      (tester) async {
        final log = <bool>[];
        await tester.pumpWidget(
          _host(
            _ControlledActivity(
              items: const [_tool],
              status: BeuiAgentActivityStatus.working,
              log: log,
              collapseOnComplete: false,
            ),
          ),
        );
        await tester.pump();
        expect(log, isEmpty);

        // Completing with collapseOnComplete false opens the panel. The consumer
        // is told, and its setState runs without a build-phase error.
        await tester.pumpWidget(
          _host(
            _ControlledActivity(
              items: const [_tool],
              status: BeuiAgentActivityStatus.complete,
              log: log,
              collapseOnComplete: false,
            ),
          ),
        );
        await pumpFrames(tester, 20);
        expect(tester.takeException(), isNull);
        expect(log, [true]);
        expect(find.text('Read'), findsOneWidget);
      },
    );

    testWidgets('a failure force-opens and tells the consumer once', (
      tester,
    ) async {
      final log = <bool>[];
      await tester.pumpWidget(
        _host(
          _ControlledActivity(
            items: const [_tool],
            status: BeuiAgentActivityStatus.working,
            log: log,
          ),
        ),
      );
      await tester.pump();
      await tester.pumpWidget(
        _host(
          _ControlledActivity(
            items: const [_tool],
            status: BeuiAgentActivityStatus.failed,
            log: log,
          ),
        ),
      );
      await pumpFrames(tester, 20);
      expect(tester.takeException(), isNull);
      expect(log, [true]);
    });

    testWidgets('an active step pulses: under reduced motion it holds still', (
      tester,
    ) async {
      await tester.pumpWidget(
        _host(
          const BeuiAgentActivity(
            items: [
              BeuiAgentActivityStep(
                id: 's',
                label: 'Reading',
                status: BeuiAgentStepStatus.active,
              ),
            ],
            status: BeuiAgentActivityStatus.complete,
            defaultOpen: true,
          ),
          reduce: true,
        ),
      );
      // Nothing repeats, so the frames run out on their own.
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });

    testWidgets('disposal in the middle of a pulse and a swap throws nothing', (
      tester,
    ) async {
      Widget steps(BeuiAgentStepStatus status) => _host(
        BeuiAgentActivity(
          items: [
            BeuiAgentActivityStep(id: 's', label: 'Reading', status: status),
          ],
          status: BeuiAgentActivityStatus.working,
        ),
      );
      await tester.pumpWidget(steps(BeuiAgentStepStatus.active));
      await tester.pump(const Duration(milliseconds: 200));
      await tester.pumpWidget(steps(BeuiAgentStepStatus.complete));
      await tester.pump(const Duration(milliseconds: 60));
      await tester.pumpWidget(const SizedBox.shrink());
      expect(tester.takeException(), isNull);
    });

    testWidgets(
      'a settled step holds no Opacity or ImageFiltered once its mark has morphed',
      (tester) async {
        await tester.pumpWidget(
          _host(
            const BeuiAgentActivity(
              items: [
                BeuiAgentActivityStep(id: 'a', label: 'One'),
                BeuiAgentActivityStep(id: 'b', label: 'Two'),
              ],
              status: BeuiAgentActivityStatus.complete,
              defaultOpen: true,
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(
          find.descendant(
            of: find.byType(BeuiAgentActivity),
            matching: find.byType(ImageFiltered),
          ),
          findsNothing,
        );
        expect(
          find.descendant(
            of: find.byType(BeuiAgentActivity),
            matching: find.byType(Opacity),
          ),
          findsNothing,
        );
      },
    );

    testWidgets('a result you can open takes a faint tint on hover', (
      tester,
    ) async {
      await tester.pumpWidget(
        _host(
          BeuiAgentActivity(
            items: [
              BeuiAgentActivitySearch(
                id: 'q',
                query: 'flutter',
                results: [
                  BeuiAgentSearchResult(
                    id: 'r',
                    title: 'Docs',
                    url: 'https://example.com',
                    onTap: () {},
                  ),
                ],
              ),
            ],
            status: BeuiAgentActivityStatus.complete,
            defaultOpen: true,
          ),
        ),
      );
      await tester.pumpAndSettle();
      final ink = tester.widget<InkWell>(find.byType(InkWell).first);
      expect(ink.hoverColor!.a, closeTo(0.04, 0.001));
    });

    testWidgets(
      'thinking shows a brain, and a theme that sets its own glyph keeps it',
      (tester) async {
        const trace = BeuiAgentActivityTrace(
          id: 'th',
          kind: BeuiAgentTraceKind.thinking,
          label: 'Considering',
        );
        await tester.pumpWidget(
          _host(
            const BeuiAgentActivity(
              items: [trace],
              status: BeuiAgentActivityStatus.complete,
              defaultOpen: true,
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byIcon(LucideIcons.brain), findsOneWidget);

        await tester.pumpWidget(
          _host(
            const BeuiAgentActivity(
              items: [trace],
              status: BeuiAgentActivityStatus.complete,
              defaultOpen: true,
            ),
            extensions: [
              BeuiAgentTheme(
                icons: const BeuiAgentIcons().copyWith(
                  thinking: LucideIcons.lightbulb,
                ),
              ),
            ],
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byIcon(LucideIcons.lightbulb), findsOneWidget);
        expect(find.byIcon(LucideIcons.brain), findsNothing);
      },
    );

    testWidgets('a tool target sits in a pill', (tester) async {
      await tester.pumpWidget(
        _host(
          const BeuiAgentActivity(
            items: [_tool],
            status: BeuiAgentActivityStatus.complete,
            defaultOpen: true,
          ),
        ),
      );
      await tester.pumpAndSettle();
      final chip = tester
          .widgetList<DecoratedBox>(
            find.ancestor(
              of: find.text('lib/src/app.dart'),
              matching: find.byType(DecoratedBox),
            ),
          )
          .map((b) => b.decoration)
          .whereType<BoxDecoration>()
          .firstWhere((d) => d.borderRadius != null);
      expect(chip.borderRadius, BorderRadius.circular(999));
    });

    testWidgets(
      'text scale 2 at 360px keeps a long target and summary in bounds',
      (tester) async {
        await tester.pumpWidget(
          _host(
            const BeuiAgentActivity(
              items: [
                BeuiAgentActivityTool(
                  id: 't',
                  action: 'edit',
                  target:
                      'lib/src/motion/a/very/long/path/to/a/file/that/keeps/going.dart',
                  additions: 120,
                  deletions: 4,
                ),
              ],
              status: BeuiAgentActivityStatus.failed,
            ),
            width: 360,
            textScale: 2,
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      },
    );
  });
}
