// Regressions found by using the tool surfaces with a keyboard, a screen
// reader, large text, right to left, emoji and a parent that builds below the
// state it owns: code block, file diff, approvals, tool result, to-dos.
import 'dart:ui' show Tristate;

import 'package:beui/beui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support.dart';

Widget _app(
  Widget child, {
  double textScale = 1,
  double width = 360,
  TextDirection direction = TextDirection.ltr,
}) => beuiTestApp(
  Builder(
    builder: (context) => MediaQuery(
      data: MediaQuery.of(
        context,
      ).copyWith(textScaler: TextScaler.linear(textScale)),
      child: Directionality(
        textDirection: direction,
        child: SingleChildScrollView(child: child),
      ),
    ),
  ),
  width: width,
);

List<SemanticsData> _nodes(bool Function(SemanticsData) test) => find.semantics
    .byPredicate(
      (node) => !node.isMergedIntoParent && test(node.getSemanticsData()),
    )
    .evaluate()
    .map((node) => node.getSemanticsData())
    .toList();

SemanticsData _button(String label) =>
    _nodes((d) => d.flagsCollection.isButton && d.label == label).single;

String _live() =>
    _nodes((d) => d.flagsCollection.isLiveRegion).map((d) => d.label).join('|');

BeuiFileDiffLine _line(int n, {String? text, BeuiFileDiffLineType? type}) =>
    BeuiFileDiffLine(
      id: '$n',
      oldLine: n,
      newLine: n,
      type: type ?? BeuiFileDiffLineType.added,
      content: text ?? 'line $n',
    );

void main() {
  group('code', () {
    testWidgets('an emoji in code stays whole, even mid-stream', (
      tester,
    ) async {
      for (final language in BeuiCodeLanguage.values) {
        for (final code in [
          '<p>🎉 é Done</p>',
          '<p>🎉'.substring(0, 4),
          '🎉'[0],
        ]) {
          await tester.pumpWidget(
            _app(
              BeuiCodeBlock(
                code: code,
                language: language,
                status: BeuiCodeBlockStatus.streaming,
              ),
            ),
          );
          expect(tester.takeException(), isNull, reason: '$language $code');
        }
      }
    });

    testWidgets('long line numbers and large text keep one line each', (
      tester,
    ) async {
      await tester.pumpWidget(
        _app(BeuiFileDiff(file: 'a.ts', lines: [_line(12345)])),
      );
      expect(tester.getSize(find.text('12345').first).height, 20);
      await tester.pumpWidget(
        _app(
          BeuiCodeBlock(code: [for (var i = 0; i < 100; i++) 'x'].join('\n')),
          textScale: 2,
        ),
      );
      expect(tester.getSize(find.text('100')).height, 40);
      // 280px of viewport less 16px of padding shows about 7 of 100 lines.
      await tester.pumpAndSettle();
      expect(find.textContaining('9'), findsWidgets);
      expect(
        tester.widget<Text>(find.textContaining('more lines')).data,
        startsWith('9'),
      );
    });

    testWidgets('code reads left to right in a right to left app', (
      tester,
    ) async {
      await tester.pumpWidget(
        _app(const BeuiCodeBlock(code: 'foo();'), direction: TextDirection.rtl),
      );
      final code = find.textContaining('foo', findRichText: true);
      expect(Directionality.of(tester.element(code)), TextDirection.ltr);
      expect(
        tester.getTopLeft(find.text('1')).dx,
        lessThan(tester.getTopLeft(code).dx),
      );
    });

    testWidgets('a long path keeps its file name at large text', (
      tester,
    ) async {
      await tester.pumpWidget(
        _app(
          BeuiFileDiff(
            file: 'packages/some/deep/🎉🎉/name.ts',
            lines: [_line(1)],
          ),
          textScale: 2,
          width: 500,
        ),
      );
      final path = find.textContaining('/name.ts');
      expect(tester.takeException(), isNull);
      expect(tester.widget<Text>(path).data, contains('…'));
      final paragraph = tester.renderObject<RenderBox>(
        find.descendant(of: path, matching: find.byType(RichText)),
      );
      expect(
        paragraph.getMaxIntrinsicWidth(double.infinity),
        lessThanOrEqualTo(paragraph.size.width + 0.5),
      );
    });
  });

  group('file diff', () {
    testWidgets('says its status, not every line', (tester) async {
      final handle = tester.ensureSemantics();
      Widget at(int lines, BeuiFileDiffStatus status) => _app(
        BeuiFileDiff(
          file: 'a.ts',
          status: status,
          lines: [for (var i = 1; i <= lines; i++) _line(i)],
        ),
      );
      await tester.pumpWidget(at(1, BeuiFileDiffStatus.streaming));
      expect(_live(), 'Applying changes');
      await tester.pumpWidget(at(2, BeuiFileDiffStatus.streaming));
      expect(_live(), 'Applying changes');
      await tester.pumpWidget(at(2, BeuiFileDiffStatus.complete));
      await tester.pumpAndSettle();
      expect(_live(), 'Changes applied');
      expect(
        _nodes((d) => d.label.contains('2 additions')).single.label,
        isNot(contains('+2')),
      );
      await tester.pumpWidget(_app(const SizedBox()));
      await tester.pumpWidget(at(1, BeuiFileDiffStatus.complete));
      expect(_live(), '');
      expect(_nodes((d) => d.label.contains('1 addition,')), hasLength(1));
      handle.dispose();
    });

    testWidgets('a list the caller adds to in place is followed', (
      tester,
    ) async {
      final lines = [for (var i = 1; i < 30; i++) _line(i)];
      Widget host() => _app(BeuiFileDiff(file: 'a.ts', lines: lines));
      await tester.pumpWidget(host());
      await pumpFrames(tester, 20);
      for (var i = 30; i < 40; i++) {
        lines.add(_line(i));
      }
      await tester.pumpWidget(host());
      await pumpFrames(tester, 20);
      final position = tester
          .stateList<ScrollableState>(
            find.descendant(
              of: find.byType(BeuiFileDiff),
              matching: find.byType(Scrollable),
            ),
          )
          .firstWhere((s) => s.position.axis == Axis.vertical)
          .position;
      expect(position.maxScrollExtent - position.pixels, closeTo(0, 1));
    });
  });

  // A parent that owns `open` and hears the status from something it builds
  // below itself, as with a stream or a provider.
  for (final (name, build)
      in <(String, Widget Function(bool, bool, ValueChanged<bool>))>[
        (
          'file diff',
          (done, open, onOpen) => BeuiFileDiff(
            file: 'a.ts',
            open: open,
            onOpenChange: onOpen,
            status: done
                ? BeuiFileDiffStatus.complete
                : BeuiFileDiffStatus.streaming,
            lines: [_line(1)],
          ),
        ),
        (
          'tool result',
          (done, open, onOpen) => BeuiToolResult(
            tool: 'run',
            title: 'Tests',
            open: open,
            onOpenChange: onOpen,
            status: done
                ? BeuiToolResultStatus.success
                : BeuiToolResultStatus.running,
            child: const Text('ok'),
          ),
        ),
        (
          'to-do list',
          (done, open, onOpen) => BeuiTodoList(
            open: open,
            onOpenChange: onOpen,
            items: [
              BeuiTodoItem(
                id: 'a',
                title: const Text('A'),
                status: done
                    ? BeuiTodoItemStatus.completed
                    : BeuiTodoItemStatus.pending,
              ),
            ],
          ),
        ),
      ]) {
    testWidgets('$name folds under a parent that builds above the status', (
      tester,
    ) async {
      final done = ValueNotifier(false);
      addTearDown(done.dispose);
      final calls = <bool>[];
      var open = true;
      await tester.pumpWidget(
        _app(
          StatefulBuilder(
            builder: (context, setState) => ValueListenableBuilder(
              valueListenable: done,
              builder: (_, value, _) => build(value, open, (next) {
                calls.add(next);
                setState(() => open = next);
              }),
            ),
          ),
        ),
      );
      done.value = true;
      await tester.pump();
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(calls, [false]);
      expect(open, isFalse);
    });
  }

  group('approval card', () {
    BeuiApprovalCardQuestion question(String id) => BeuiApprovalCardQuestion(
      id: id,
      title: 'Question $id',
      options: [BeuiApprovalCardOption(value: '$id-1', label: 'Pick $id')],
    );

    testWidgets('a press on the leaving question answers that question', (
      tester,
    ) async {
      final answers = <Map<String, BeuiApprovalCardAnswer>>[];
      Widget at(int step) => _app(
        BeuiApprovalCard(
          step: step,
          questions: [question('a'), question('b'), question('c')],
          onAnswersChange: answers.add,
          onStepChange: (_) {},
        ),
      );
      await tester.pumpWidget(at(0));
      await tester.pumpWidget(at(1));
      await tester.pump(const Duration(milliseconds: 30));
      await tester.tap(find.text('Pick a'));
      await tester.pump(const Duration(milliseconds: 400));
      expect(answers.single.keys, ['a']);
      await tester.pumpAndSettle();
    });

    testWidgets('its icon buttons have names, enabled or not', (tester) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        _app(
          BeuiApprovalCard(
            questions: [question('a'), question('b')],
            onDismiss: () {},
          ),
        ),
      );
      await tester.pumpAndSettle();
      for (final name in ['Previous question', 'Next question', 'Dismiss']) {
        expect(_button(name).label, name);
      }
      await tester.pumpWidget(
        _app(BeuiApprovalCard(questions: [question('a')])),
      );
      await tester.pumpAndSettle();
      expect(_button('Submit response').label, 'Submit response');
      await tester.pumpWidget(_app(BeuiApprovalCard(onApprove: () {})));
      await tester.pumpAndSettle();
      expect(_button('Approve').hasAction(SemanticsAction.tap), isTrue);
      handle.dispose();
    });

    testWidgets('an expandable card still says its title', (tester) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        _app(
          const BeuiApprovalCard(
            title: 'Send the email',
            compactChild: Text('Summary'),
            expandedChild: Text('Editor'),
          ),
        ),
      );
      expect(_nodes((d) => d.label.contains('Send the email')), isNotEmpty);
      handle.dispose();
    });

    testWidgets('an expanded body that grows by itself is not cut', (
      tester,
    ) async {
      final height = ValueNotifier<double>(60);
      addTearDown(height.dispose);
      await tester.pumpWidget(
        _app(
          BeuiApprovalCard(
            defaultExpanded: true,
            compactChild: const SizedBox(height: 20),
            expandedChild: ValueListenableBuilder(
              valueListenable: height,
              builder: (_, h, _) =>
                  SizedBox(key: const ValueKey('body'), height: h),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final before = tester.getSize(find.byType(BeuiApprovalCard)).height;
      height.value = 160;
      await tester.pumpAndSettle();
      expect(
        tester.getSize(find.byType(BeuiApprovalCard)).height,
        before + 100,
      );
    });

    testWidgets('a card with no body leaves no gap for one', (tester) async {
      Future<double> height(Widget? body) async {
        await tester.pumpWidget(
          _app(BeuiApprovalCard(key: UniqueKey(), child: body)),
        );
        await tester.pumpAndSettle();
        return tester.getSize(find.byType(BeuiApprovalCard)).height;
      }

      // Source: `mt-3` comes with the body.
      final empty = await height(null);
      expect(await height(const SizedBox(height: 10)), empty + 22);
    });

    testWidgets('dismiss shows focus and takes a near miss', (tester) async {
      var dismissed = 0;
      await tester.pumpWidget(
        _app(BeuiApprovalCard(onDismiss: () => dismissed++)),
      );
      final box = tester.getRect(find.byIcon(LucideIcons.x));
      await tester.tapAt(box.center + const Offset(-15, 0));
      await tester.pump();
      expect(dismissed, 1);
    });
  });

  group('tool approval', () {
    Widget card(BeuiToolApprovalStatus status, {VoidCallback? onApprove}) =>
        _app(
          BeuiToolApproval(
            tool: 'shell',
            status: status,
            onApprove: onApprove ?? () {},
            onAlwaysAllow: () {},
            onDeny: () {},
            parameters: const [
              BeuiToolApprovalParameter(id: 'a', label: 'A', value: 'b'),
            ],
          ),
        );

    testWidgets('Enter cannot approve twice', (tester) async {
      var approved = 0;
      var status = BeuiToolApprovalStatus.pending;
      late StateSetter update;
      await tester.pumpWidget(
        StatefulBuilder(
          builder: (context, setState) {
            update = setState;
            return card(
              status,
              onApprove: () => update(() {
                approved++;
                status = BeuiToolApprovalStatus.approved;
              }),
            );
          },
        ),
      );
      Focus.of(tester.element(find.text('Allow once'))).requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(approved, 1);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(approved, 1);
    });

    testWidgets('each action is one focusable node', (tester) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(card(BeuiToolApprovalStatus.pending));
      await tester.pumpAndSettle();
      for (final name in [
        'Allow once',
        'Always allow',
        'Deny',
        'View details',
      ]) {
        final data = _button(name);
        expect(data.hasAction(SemanticsAction.tap), isTrue, reason: name);
        expect(data.flagsCollection.isFocused, isNot(Tristate.none));
      }
      handle.dispose();
    });
  });

  group('tool result', () {
    Widget at(BeuiToolResultStatus status, {String meta = '1s'}) => _app(
      BeuiToolResult(
        tool: 'run',
        title: 'Tests',
        meta: meta,
        status: status,
        collapseOnComplete: false,
        copyText: 'x',
        onRetry: () {},
        child: const Text('ok'),
      ),
    );

    testWidgets('speaks its outcome, not its running clock', (tester) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(at(BeuiToolResultStatus.running));
      await tester.pump();
      expect(_live(), 'Tests, Running');
      await tester.pumpWidget(at(BeuiToolResultStatus.running, meta: '2s'));
      await pumpFrames(tester, 40);
      expect(_live(), 'Tests, Running');
      await tester.pumpWidget(at(BeuiToolResultStatus.success));
      await tester.pumpAndSettle();
      expect(_live(), 'Tests, Completed');
      expect(
        _nodes((d) => d.flagsCollection.isButton && d.label.contains('Tests')),
        hasLength(1),
      );
      for (final name in ['Copy result', 'Run again']) {
        final data = _button(name);
        expect(data.hasAction(SemanticsAction.tap), isTrue);
        expect(data.flagsCollection.isFocused, isNot(Tristate.none));
      }
      handle.dispose();
    });
  });

  group('to-dos', () {
    BeuiTodoItem item(String id, {bool done = false}) => BeuiTodoItem(
      id: id,
      title: Text('Task $id'),
      status: done ? BeuiTodoItemStatus.completed : BeuiTodoItemStatus.pending,
    );

    testWidgets('a finished list opened again stays open', (tester) async {
      Widget host() => _app(BeuiTodoList(items: [item('a', done: true)]));
      await tester.pumpWidget(host());
      await tester.pumpAndSettle();
      expect(find.text('Task a'), findsNothing);
      await tester.tap(find.text('To-dos'));
      await tester.pumpAndSettle();
      expect(find.text('Task a'), findsOneWidget);
      await tester.pumpWidget(host());
      await tester.pumpAndSettle();
      expect(find.text('Task a'), findsOneWidget);
    });

    testWidgets('rows there at the start are simply there; one that moves '
        'slides', (tester) async {
      await tester.pumpWidget(
        _app(BeuiTodoList(items: [item('a'), item('b'), item('c')])),
      );
      final first = tester.getTopLeft(find.text('Task a')).dy;
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(find.text('Task a')).dy, first);
      final from = tester.getTopLeft(find.text('Task c')).dy;
      await tester.pumpWidget(
        _app(BeuiTodoList(items: [item('c'), item('a'), item('b')])),
      );
      await tester.pump(const Duration(milliseconds: 16));
      await tester.pump(const Duration(milliseconds: 32));
      final during = tester.getTopLeft(find.text('Task c')).dy;
      await tester.pumpAndSettle();
      final to = tester.getTopLeft(find.text('Task c')).dy;
      expect(during, inExclusiveRange(to, from));
    });

    testWidgets('titles start beside their mark, right to left too', (
      tester,
    ) async {
      await tester.pumpWidget(
        _app(BeuiTodoList(items: [item('a')]), direction: TextDirection.rtl),
      );
      await tester.pumpAndSettle();
      final card = tester.getRect(find.byType(BeuiTodoList));
      final title = tester.getRect(find.text('Task a'));
      expect(card.right - title.right, lessThan(60));
    });

    testWidgets('the header says the count once', (tester) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(_app(BeuiTodoList(items: [item('a')])));
      final header = _nodes((d) => d.flagsCollection.isButton).single;
      expect(header.label.split('\n').last, 'To-dos');
      handle.dispose();
    });
  });

  testWidgets('settled activity rows hold no layer', (tester) async {
    await tester.pumpWidget(
      _app(
        const BeuiAgentActivity(
          status: BeuiAgentActivityStatus.complete,
          defaultOpen: true,
          items: [
            BeuiAgentActivityStep(
              id: 'a',
              label: 'Read the file',
              status: BeuiAgentStepStatus.complete,
            ),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      find.ancestor(
        of: find.text('Read the file'),
        matching: find.descendant(
          of: find.byType(BeuiAgentActivity),
          matching: find.byType(FadeTransition),
        ),
      ),
      findsNothing,
    );
  });

  testWidgets('the activity summary is one focusable button', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      _app(
        const BeuiAgentActivity(
          status: BeuiAgentActivityStatus.complete,
          items: [BeuiAgentActivityText(id: 'a', content: 'x')],
        ),
      ),
    );
    await tester.pumpAndSettle();
    final data = _nodes((d) => d.flagsCollection.isButton).single;
    expect(data.label, 'Thought for 0s');
    expect(data.hasAction(SemanticsAction.tap), isTrue);
    expect(data.flagsCollection.isFocused, isNot(Tristate.none));
    handle.dispose();
  });

  testWidgets('headers grow with large text', (tester) async {
    await tester.pumpWidget(
      _app(
        const BeuiAgentActivity(
          status: BeuiAgentActivityStatus.complete,
          items: [BeuiAgentActivityText(id: 'a', content: 'x')],
        ),
        textScale: 2.5,
      ),
    );
    await tester.pumpAndSettle();
    final label = find.textContaining('Thought for');
    final paragraph = tester.renderObject<RenderBox>(
      find.descendant(of: label, matching: find.byType(RichText)),
    );
    expect(
      paragraph.size.height,
      greaterThanOrEqualTo(paragraph.getMaxIntrinsicHeight(1000) - 0.5),
    );
  });
}
