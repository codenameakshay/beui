// Regressions found by using the composer with large text, held keys, a parent
// that refuses an edit, and a dialog around it.
import 'package:beui/beui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support.dart';

const _commands = [
  BeuiPromptCommand(value: 'plan', label: 'Plan'),
  BeuiPromptCommand(value: 'review', label: 'Review'),
];

Widget _app(Widget child, {double textScale = 1, bool reduce = false}) =>
    MaterialApp(
      theme: ThemeData(extensions: [BeuiColors.light()]),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(textScale),
          disableAnimations: reduce,
        ),
        child: child!,
      ),
      home: Scaffold(
        body: Align(
          alignment: Alignment.bottomCenter,
          child: SizedBox(width: 400, child: child),
        ),
      ),
    );

String _fieldText(WidgetTester tester) =>
    tester.widget<EditableText>(find.byType(EditableText)).controller.text;

void main() {
  testWidgets('the field grows with large text, so its rows stay visible', (
    tester,
  ) async {
    const text = 'one\ntwo\nthree\nfour';
    await tester.pumpWidget(_app(const BeuiPromptInput(defaultValue: text)));
    final normal = tester.getSize(find.byType(TextField)).height;
    // Four lines, and the 6px above the first.
    expect(normal, 96 + 6);
    await tester.pumpWidget(
      _app(const BeuiPromptInput(defaultValue: text), textScale: 2),
    );
    await tester.pumpAndSettle();
    expect(tester.getSize(find.byType(TextField)).height, 192 + 6);
  });

  testWidgets('the field wraps where its height was measured to wrap', (
    tester,
  ) async {
    // 26 glyphs fit the 366px box, but not beside the caret the field keeps
    // room for: 78 of them take four rows, not three.
    await tester.pumpWidget(_app(BeuiPromptInput(defaultValue: 'a' * 78)));
    expect(tester.getSize(find.byType(TextField)).height, 96 + 6);
  });

  testWidgets('a value taken away starts the field from its default', (
    tester,
  ) async {
    await tester.pumpWidget(_app(const BeuiPromptInput(value: 'abc')));
    await tester.pumpWidget(_app(const BeuiPromptInput()));
    expect(_fieldText(tester), '');
  });

  testWidgets('holding Enter sends once and leaves the field empty', (
    tester,
  ) async {
    final sent = <String>[];
    await tester.pumpWidget(
      _app(
        BeuiPromptInput(
          defaultValue: 'hello',
          autofocus: true,
          onSubmit: (v, _) => sent.add(v),
        ),
      ),
    );
    await tester.pump();
    expect(await tester.sendKeyDownEvent(LogicalKeyboardKey.enter), isTrue);
    await tester.pump();
    // An unhandled repeat reaches the platform, which types a newline.
    expect(await tester.sendKeyRepeatEvent(LogicalKeyboardKey.enter), isTrue);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.enter);
    expect(sent, ['hello']);
  });

  testWidgets('holding Enter on a command picks it once', (tester) async {
    final picked = <String>[];
    await tester.pumpWidget(
      _app(
        BeuiPromptInput(
          defaultValue: '/pl',
          autofocus: true,
          commands: _commands,
          onCommand: picked.add,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Plan'), findsOneWidget);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(await tester.sendKeyRepeatEvent(LogicalKeyboardKey.enter), isTrue);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(picked, ['plan']);
    expect(_fieldText(tester), '/plan ');
  });

  testWidgets('a parent that caps the text keeps the field at the cap', (
    tester,
  ) async {
    var value = 'abc';
    await tester.pumpWidget(
      _app(
        StatefulBuilder(
          builder: (context, setState) => BeuiPromptInput(
            value: value,
            onValueChange: (v) =>
                setState(() => value = v.length > 3 ? v.substring(0, 3) : v),
          ),
        ),
      ),
    );
    await tester.enterText(find.byType(TextField), 'abcd');
    await tester.pump();
    expect(_fieldText(tester), 'abc');
  });

  testWidgets('a parent that ignores an edit keeps its own text', (
    tester,
  ) async {
    await tester.pumpWidget(_app(const BeuiPromptInput(value: 'abc')));
    await tester.enterText(find.byType(TextField), 'abcd');
    await tester.pump();
    await tester.pump();
    expect(_fieldText(tester), 'abc');
  });

  testWidgets('Escape closes the command list, not the dialog around it', (
    tester,
  ) async {
    await tester.pumpWidget(
      _app(
        Builder(
          builder: (context) => TextButton(
            onPressed: () => showDialog<void>(
              context: context,
              builder: (_) => const Dialog(
                child: BeuiPromptInput(
                  defaultValue: '/',
                  autofocus: true,
                  commands: _commands,
                ),
              ),
            ),
            child: const Text('Open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    expect(find.text('Plan'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('Plan'), findsNothing);
    expect(find.byType(BeuiPromptInput), findsOneWidget);
  });

  testWidgets('a key handler on the caller\'s focus node still runs', (
    tester,
  ) async {
    final keys = <LogicalKeyboardKey>[];
    KeyEventResult log(FocusNode _, KeyEvent event) {
      if (event is KeyDownEvent) keys.add(event.logicalKey);
      return KeyEventResult.ignored;
    }

    final node = FocusNode(onKeyEvent: log);
    addTearDown(node.dispose);
    await tester.pumpWidget(
      _app(BeuiPromptInput(focusNode: node, autofocus: true)),
    );
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.f1);
    expect(keys, [LogicalKeyboardKey.f1]);
    await tester.pumpWidget(_app(const SizedBox()));
    expect(node.onKeyEvent, log);
  });

  testWidgets('an upload that learns its progress stops the sweep', (
    tester,
  ) async {
    Widget at(double? progress) => _app(
      BeuiPromptInput(
        attachments: [
          BeuiPromptAttachment(
            id: 'a',
            name: 'a.png',
            status: BeuiPromptAttachmentStatus.uploading,
            progress: progress,
          ),
        ],
      ),
    );
    await tester.pumpWidget(at(null));
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.hasRunningAnimations, isTrue);
    await tester.pumpWidget(at(0.5));
    await pumpFrames(tester, 40);
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(at(null));
    await pumpFrames(tester, 40);
    expect(tester.hasRunningAnimations, isTrue);
  });

  testWidgets('the attachment rail grows with large text', (tester) async {
    await tester.pumpWidget(
      _app(
        const BeuiPromptInput(
          attachments: [BeuiPromptAttachment(id: 'a', name: 'a.png')],
        ),
        textScale: 3,
      ),
    );
    final name = tester.getSize(find.text('a.png')).height;
    expect(tester.getSize(find.byType(ListView)).height, greaterThan(name));
  });

  testWidgets('send is one node with its name, state and action', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    var sent = 0;
    await tester.pumpWidget(
      _app(BeuiPromptInput(defaultValue: 'hello', onSubmit: (_, _) => sent++)),
    );
    await tester.pumpAndSettle();
    final node = tester.getSemantics(find.bySemanticsLabel('Send prompt'));
    final data = node.getSemanticsData();
    expect(data.hasAction(SemanticsAction.tap), isTrue);
    expect(data.hasAction(SemanticsAction.focus), isTrue);
    node.owner!.performAction(node.id, SemanticsAction.tap);
    await tester.pump();
    expect(sent, 1);
    handle.dispose();
  });

  testWidgets('the last line keeps the tails of its letters', (tester) async {
    Future<double> height(String text) async {
      await tester.pumpWidget(
        _app(BeuiPromptInput(key: ValueKey(text), defaultValue: text)),
      );
      return tester.getSize(find.byType(TextField)).height;
    }

    expect(await height('one'), 48, reason: 'the source height, with room');
    expect(await height('one\ngypsy'), 48 + 6);
    expect(await height('a\n' * 20), 8 * 24 + 6, reason: 'capped at maxRows');
  });

  double fieldScroll(WidgetTester tester) => tester
      .state<ScrollableState>(
        find.descendant(
          of: find.byType(EditableText),
          matching: find.byType(Scrollable),
        ),
      )
      .position
      .maxScrollExtent;

  testWidgets('a prompt under maxRows does not scroll at any text size', (
    tester,
  ) async {
    // Tall enough for eight lines at 3x.
    tester.view.physicalSize = const Size(800, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    // At 1.15 the engine rounds each 27.6px line up to 28.
    for (final scale in [1.0, 1.15, 1.2, 2.0, 3.0]) {
      for (final lines in [2, 5, 8]) {
        await tester.pumpWidget(
          _app(
            BeuiPromptInput(
              key: UniqueKey(),
              defaultValue: List.filled(lines, 'gypsy').join('\n'),
            ),
            textScale: scale,
          ),
        );
        expect(fieldScroll(tester), 0, reason: '$lines lines at $scale');
      }
    }
  });

  testWidgets('a scrolled prompt stays inside its box', (tester) async {
    await tester.pumpWidget(
      _app(BeuiPromptInput(defaultValue: List.filled(12, 'g').join('\n'))),
    );
    final field = tester.getRect(find.byType(TextField));
    final text = tester.getRect(find.byType(EditableText));
    expect(text.top, field.top + 6);
    expect(text.bottom, field.bottom);
  }, variant: TargetPlatformVariant.all());

  testWidgets('a wrapping placeholder does not lift the first line', (
    tester,
  ) async {
    for (final text in ['one', 'one\ntwo', 'one\ntwo\nthree']) {
      await tester.pumpWidget(
        _app(
          BeuiPromptInput(
            key: ValueKey(text),
            placeholder: 'a long placeholder ' * 4,
            defaultValue: text,
          ),
        ),
      );
      expect(
        tester.getRect(find.byType(EditableText)).top,
        tester.getRect(find.byType(TextField)).top + 6,
        reason: text,
      );
    }
  });

  testWidgets('the keyboard does not cover the send button', (tester) async {
    tester.view.physicalSize = const Size(402, 874);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      beuiTestApp(
        SingleChildScrollView(
          child: Column(
            children: [
              const SizedBox(height: 700),
              BeuiPromptInput(onSubmit: (_, _) {}),
              const SizedBox(height: 400),
            ],
          ),
        ),
      ),
    );
    await tester.showKeyboard(find.byType(TextField));
    tester.view.viewInsets = const FakeViewPadding(bottom: 336);
    await tester.pumpAndSettle();
    expect(
      tester.getRect(find.byType(BeuiPromptInput)).bottom,
      lessThanOrEqualTo(874 - 336),
    );
  });
}
