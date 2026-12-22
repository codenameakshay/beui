import 'package:beui/beui.dart';
import 'package:beui/src/motion/_clip_resize_frame.dart';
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

List<BeuiTodoItem> _open() => [
  BeuiTodoItem(id: '1', title: const Text('Read the spec')),
  BeuiTodoItem(
    id: '2',
    title: const Text('Port the frame'),
    status: BeuiTodoItemStatus.inProgress,
    // A fixed progress: an indeterminate ring spins forever and would keep
    // pumpAndSettle from ever settling.
    progress: 40,
  ),
  BeuiTodoItem(id: '3', title: const Text('Write the tests')),
];

void main() {
  group('BeuiTodoList contract', () {
    testWidgets('a list that mounts complete starts folded', (tester) async {
      await tester.pumpWidget(
        beuiTestApp(
          BeuiTodoList(
            items: [
              BeuiTodoItem(
                id: '1',
                title: const Text('Done already'),
                status: BeuiTodoItemStatus.completed,
              ),
            ],
          ),
          width: 360,
        ),
      );
      await tester.pumpAndSettle();
      // Folded at mount, so the row is not in the tree at all.
      expect(find.text('Done already'), findsNothing);
      expect(find.text('To-dos'), findsOneWidget);
    });

    testWidgets('labels override the title and the card name', (tester) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        beuiTestApp(
          BeuiTodoList(
            items: _open(),
            labels: const {'title': 'Aufgaben', 'label': 'Aufgabenliste'},
          ),
          width: 360,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Aufgaben'), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('Aufgabenliste')), findsOneWidget);
      handle.dispose();
    });

    testWidgets('the completed count goes through the number formatting', (
      tester,
    ) async {
      await tester.pumpWidget(
        beuiTestApp(
          BeuiLocaleProvider(
            formatNumber: (n) => 'n$n',
            child: BeuiTodoList(
              items: [
                BeuiTodoItem(
                  id: '1',
                  title: const Text('a'),
                  status: BeuiTodoItemStatus.completed,
                ),
                BeuiTodoItem(
                  id: '2',
                  title: const Text('b'),
                  status: BeuiTodoItemStatus.completed,
                ),
              ],
              collapseOnComplete: false,
            ),
          ),
          width: 360,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('n2'), findsOneWidget);
    });

    testWidgets('the card glides its bottom edge as the list folds', (
      tester,
    ) async {
      await tester.pumpWidget(
        beuiTestApp(BeuiTodoList(items: _open()), width: 360),
      );
      await tester.pumpAndSettle();
      final open = tester.getSize(find.byType(BeuiClipResizeFrame)).height;
      expect(open, greaterThan(46));

      await tester.tap(find.text('To-dos'));
      await tester.pump();
      // The edge holds where it was for the first frame, then glides up.
      expect(tester.getSize(find.byType(BeuiClipResizeFrame)).height, open);
      await tester.pumpAndSettle();
      // Folded: the header and its 1px frame, 44 + 2.
      expect(tester.getSize(find.byType(BeuiClipResizeFrame)).height, 46);
    });

    testWidgets('disposing mid-glide does not throw', (tester) async {
      await tester.pumpWidget(
        beuiTestApp(BeuiTodoList(items: _open()), width: 360),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('To-dos'));
      await tester.pump(const Duration(milliseconds: 60));
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 500));
      expect(tester.takeException(), isNull);
    });

    testWidgets('the header and rows fit at text scale 2 in 360px', (
      tester,
    ) async {
      await tester.pumpWidget(
        beuiTestApp(
          _scaled2(
            BeuiTodoList(
              items: [
                BeuiTodoItem(
                  id: '1',
                  title: const Text('A long task title that must truncate'),
                  detail: const Text('25%'),
                  status: BeuiTodoItemStatus.inProgress,
                  progress: 25,
                ),
              ],
            ),
          ),
          width: 360,
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });

    testWidgets('Tab then Enter reaches and folds the header', (tester) async {
      await tester.pumpWidget(
        beuiTestApp(BeuiTodoList(items: _open()), width: 360),
      );
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(find.text('Read the spec'), findsNothing);
    });
  });

  testWidgets('the progress sentence can be translated', (tester) async {
    await tester.pumpWidget(
      beuiTestApp(
        const BeuiTodoList(
          labels: {'progress': '{completed} sur {total} faites'},
          items: [
            BeuiTodoItem(
              id: 'a',
              title: Text('A'),
              status: BeuiTodoItemStatus.completed,
            ),
            BeuiTodoItem(id: 'b', title: Text('B')),
          ],
        ),
        width: 360,
      ),
    );
    expect(
      find.semantics.byLabel(RegExp('^1 sur 2 faites')).evaluate(),
      isNotEmpty,
    );
  });

  testWidgets('glass is not covered by a solid surface', (tester) async {
    await tester.pumpWidget(
      beuiTestApp(
        const BeuiTodoList(items: []),
        width: 360,
        extensions: [
          const BeuiAgentTheme().copyWith(
            structure: const BeuiAgentStructure(useGlassSurfaces: true),
          ),
        ],
      ),
    );
    final frame = tester.widget<BeuiClipResizeFrame>(
      find.byType(BeuiClipResizeFrame),
    );
    expect(frame.surface?.a, 0);
  });
}
