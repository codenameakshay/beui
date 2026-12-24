import 'package:beui/beui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support.dart';

const _commands = <BeuiPromptCommand>[
  BeuiPromptCommand(
    value: 'review',
    label: 'Review',
    description: 'Check the open changes',
  ),
  BeuiPromptCommand(
    value: 'fix',
    label: 'Fix',
    description: 'Repair a failing test',
  ),
  BeuiPromptCommand(
    value: 'plan',
    label: 'Plan',
    description: 'Break the task into steps',
  ),
];

const _models = <BeuiPromptModel>[
  BeuiPromptModel(value: 'gpt', label: 'GPT'),
  BeuiPromptModel(value: 'claude', label: 'Claude'),
];

const _actions = <BeuiPromptAction>[
  BeuiPromptAction(value: 'image', label: 'Attach image'),
  BeuiPromptAction(value: 'skill', label: 'Use a skill'),
];

Widget _app(Widget child, {bool reduce = false, double width = 400}) =>
    beuiTestApp(child, width: width, reduce: reduce);

/// Replaces the field's text as typing would, and lets the list settle.
Future<void> _type(WidgetTester tester, String text) async {
  await tester.enterText(find.byType(TextField), text);
  await tester.pumpAndSettle();
}

/// Gives the field focus without moving its caret, which a tap would do.
Future<void> _focus(WidgetTester tester, FocusNode node) async {
  node.requestFocus();
  await tester.pump();
}

String _text(WidgetTester tester) =>
    tester.widget<EditableText>(find.byType(EditableText)).controller.text;

void main() {
  group('slash commands: opening and filtering', () {
    testWidgets('a slash at the start of the text lists every command', (
      tester,
    ) async {
      await tester.pumpWidget(_app(const BeuiPromptInput(commands: _commands)));
      await _type(tester, '/');
      expect(find.textContaining('Review'), findsOneWidget);
      expect(find.textContaining('Fix'), findsOneWidget);
      expect(find.textContaining('Plan'), findsOneWidget);
      expect(find.textContaining('Check the open changes'), findsOneWidget);
      expect(find.text('/review'), findsOneWidget);
    });

    testWidgets('the query matches the value and the label, case-free', (
      tester,
    ) async {
      await tester.pumpWidget(_app(const BeuiPromptInput(commands: _commands)));
      await _type(tester, '/PL');
      expect(find.textContaining('Plan'), findsOneWidget);
      expect(find.textContaining('Review'), findsNothing);
      expect(find.textContaining('Fix'), findsNothing);
    });

    testWidgets('no matches shows no list at all', (tester) async {
      await tester.pumpWidget(_app(const BeuiPromptInput(commands: _commands)));
      await _type(tester, '/zzz');
      expect(find.text('Commands'), findsNothing);
      expect(find.textContaining('Review'), findsNothing);
    });

    testWidgets('a slash inside a word or a URL does not open the list', (
      tester,
    ) async {
      await tester.pumpWidget(_app(const BeuiPromptInput(commands: _commands)));
      await _type(tester, 'read the docs/review');
      expect(find.textContaining('Review'), findsNothing);
      await _type(tester, 'see https://example.com/fix');
      expect(find.textContaining('Fix'), findsNothing);
    });

    testWidgets('a disabled composer never opens the list', (tester) async {
      await tester.pumpWidget(
        _app(
          const BeuiPromptInput(
            defaultValue: '/',
            commands: _commands,
            enabled: false,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('Review'), findsNothing);
    });

    testWidgets('the list follows the caret, not the end of the text', (
      tester,
    ) async {
      final controller = TextEditingController(text: 'hello /re world');
      final node = FocusNode();
      addTearDown(node.dispose);
      await tester.pumpWidget(
        _app(
          BeuiPromptInput(
            controller: controller,
            focusNode: node,
            commands: _commands,
          ),
        ),
      );
      await _focus(tester, node);
      controller.selection = const TextSelection.collapsed(offset: 9);
      await tester.pumpAndSettle();
      expect(find.textContaining('Review'), findsOneWidget);

      controller.selection = const TextSelection.collapsed(offset: 4);
      await tester.pumpAndSettle();
      expect(find.textContaining('Review'), findsNothing);
    });
  });

  group('slash commands: keyboard', () {
    testWidgets('arrows move the highlight and Enter picks the row shown', (
      tester,
    ) async {
      String? picked;
      await tester.pumpWidget(
        _app(
          BeuiPromptInput(commands: _commands, onCommand: (v) => picked = v),
        ),
      );
      await tester.tap(find.byType(TextField));
      await tester.pump();
      await tester.enterText(find.byType(TextField), '/');
      await tester.pumpAndSettle();

      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();

      expect(_text(tester), '/fix ');
      expect(picked, 'fix');
      expect(
        find.textContaining('Fix'),
        findsNothing,
        reason: 'the list closed',
      );
    });

    testWidgets('ArrowUp stops at the first row and ArrowDown at the last', (
      tester,
    ) async {
      String? picked;
      await tester.pumpWidget(
        _app(
          BeuiPromptInput(commands: _commands, onCommand: (v) => picked = v),
        ),
      );
      await tester.tap(find.byType(TextField));
      await tester.pump();
      await tester.enterText(find.byType(TextField), '/');
      await tester.pumpAndSettle();

      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(picked, 'review');

      await tester.enterText(find.byType(TextField), '/');
      await tester.pumpAndSettle();
      for (var i = 0; i < 6; i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
        await tester.pump();
      }
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(picked, 'plan');
    });

    testWidgets('Tab picks like Enter', (tester) async {
      String? picked;
      await tester.pumpWidget(
        _app(
          BeuiPromptInput(commands: _commands, onCommand: (v) => picked = v),
        ),
      );
      await tester.tap(find.byType(TextField));
      await tester.pump();
      await tester.enterText(find.byType(TextField), '/');
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
      expect(_text(tester), '/review ');
      expect(picked, 'review');
    });

    testWidgets('Escape closes the list, and typing on keeps it closed', (
      tester,
    ) async {
      await tester.pumpWidget(_app(const BeuiPromptInput(commands: _commands)));
      await tester.tap(find.byType(TextField));
      await tester.pump();
      await tester.enterText(find.byType(TextField), '/');
      await tester.pumpAndSettle();
      expect(find.textContaining('Review'), findsOneWidget);

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.textContaining('Review'), findsNothing);

      await tester.enterText(find.byType(TextField), '/r');
      await tester.pumpAndSettle();
      expect(find.textContaining('Review'), findsNothing);
    });

    testWidgets('after Escape, a fresh slash opens the list again', (
      tester,
    ) async {
      await tester.pumpWidget(_app(const BeuiPromptInput(commands: _commands)));
      await tester.tap(find.byType(TextField));
      await tester.pump();
      await tester.enterText(find.byType(TextField), '/');
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField), '');
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '/');
      await tester.pumpAndSettle();
      expect(find.textContaining('Review'), findsOneWidget);
    });

    testWidgets('Shift+Enter does not pick while the list is open', (
      tester,
    ) async {
      String? picked;
      String? submitted;
      await tester.pumpWidget(
        _app(
          BeuiPromptInput(
            commands: _commands,
            onCommand: (v) => picked = v,
            onSubmit: (v, _) => submitted = v,
          ),
        ),
      );
      await tester.tap(find.byType(TextField));
      await tester.pump();
      await tester.enterText(find.byType(TextField), '/');
      await tester.pumpAndSettle();
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await tester.pumpAndSettle();
      expect(picked, isNull);
      expect(submitted, isNull);
    });

    testWidgets('a highlight follows its row when the list is reordered', (
      tester,
    ) async {
      String? picked;
      await tester.pumpWidget(
        _app(
          BeuiPromptInput(commands: _commands, onCommand: (v) => picked = v),
        ),
      );
      await tester.tap(find.byType(TextField));
      await tester.pump();
      await tester.enterText(find.byType(TextField), '/');
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();

      // Fix is highlighted. The same rows arrive in a new order: Enter still
      // picks the row that was highlighted, not whatever now sits at index 1.
      await tester.pumpWidget(
        _app(
          BeuiPromptInput(
            commands: [_commands[2], _commands[1], _commands[0]],
            onCommand: (v) => picked = v,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(picked, 'fix');
    });

    testWidgets('the highlight resets when its row leaves the list', (
      tester,
    ) async {
      String? picked;
      await tester.pumpWidget(
        _app(
          BeuiPromptInput(commands: _commands, onCommand: (v) => picked = v),
        ),
      );
      await tester.tap(find.byType(TextField));
      await tester.pump();
      await tester.enterText(find.byType(TextField), '/');
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();

      // Fix leaves. The highlight goes back to the first row, and does not
      // land on whichever row now sits where Fix used to be.
      await tester.pumpWidget(
        _app(
          BeuiPromptInput(
            commands: [_commands[0], _commands[2]],
            onCommand: (v) => picked = v,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(picked, 'review');
    });

    testWidgets('Enter is not taken for a pick while IME text is composing', (
      tester,
    ) async {
      String? picked;
      final controller = TextEditingController(text: '/');
      final node = FocusNode();
      addTearDown(node.dispose);
      await tester.pumpWidget(
        _app(
          BeuiPromptInput(
            controller: controller,
            focusNode: node,
            commands: _commands,
            onCommand: (v) => picked = v,
          ),
        ),
      );
      await _focus(tester, node);
      await tester.pumpAndSettle();
      // An IME holds the first character as composing text.
      controller.value = const TextEditingValue(
        text: '/',
        selection: TextSelection.collapsed(offset: 1),
        composing: TextRange(start: 0, end: 1),
      );
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(picked, isNull);
      expect(controller.text, '/');
    });

    testWidgets('the highlighted command is announced as the arrows move', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(_app(const BeuiPromptInput(commands: _commands)));
      await tester.tap(find.byType(TextField));
      await tester.pump();
      await tester.enterText(find.byType(TextField), '/');
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();

      // The live region carries the message, so a screen reader speaks it.
      expect(
        find.semantics.byPredicate(
          (node) =>
              node.flagsCollection.isLiveRegion &&
              (node.label).contains('Fix, /fix'),
        ),
        findsOneWidget,
      );
      handle.dispose();
    });

    testWidgets('commands that change while the list is open are followed', (
      tester,
    ) async {
      await tester.pumpWidget(_app(const BeuiPromptInput(commands: _commands)));
      await tester.tap(find.byType(TextField));
      await tester.pump();
      await tester.enterText(find.byType(TextField), '/');
      await tester.pumpAndSettle();
      expect(find.textContaining('Review'), findsOneWidget);

      await tester.pumpWidget(_app(BeuiPromptInput(commands: [_commands[2]])));
      await tester.pumpAndSettle();
      expect(find.textContaining('Review'), findsNothing);
      expect(find.textContaining('Plan'), findsOneWidget);
    });
  });

  group('slash commands: tap and controlled use', () {
    testWidgets(
      'a tap picks the row, writes it, and keeps focus in the field',
      (tester) async {
        String? picked;
        await tester.pumpWidget(
          _app(
            BeuiPromptInput(commands: _commands, onCommand: (v) => picked = v),
          ),
        );
        await tester.tap(find.byType(TextField));
        await tester.pump();
        await tester.enterText(find.byType(TextField), '/');
        await tester.pumpAndSettle();

        await tester.tap(find.textContaining('Fix'));
        await tester.pumpAndSettle();
        expect(_text(tester), '/fix ');
        expect(picked, 'fix');
        expect(
          tester
              .widget<EditableText>(find.byType(EditableText))
              .focusNode
              .hasFocus,
          isTrue,
        );
      },
    );

    testWidgets('picking in the middle keeps the words after the caret', (
      tester,
    ) async {
      final controller = TextEditingController(text: 'hello /re world');
      final node = FocusNode();
      addTearDown(node.dispose);
      await tester.pumpWidget(
        _app(
          BeuiPromptInput(
            controller: controller,
            focusNode: node,
            commands: _commands,
          ),
        ),
      );
      await _focus(tester, node);
      controller.selection = const TextSelection.collapsed(offset: 9);
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();

      // The word `/re` is replaced by `/review `, and the text after the caret
      // is kept as it was, so the space before `world` is still there.
      expect(controller.text, 'hello /review  world');
      // Right after the space that the command wrote: 'hello ' + '/review '.
      expect(controller.selection, const TextSelection.collapsed(offset: 14));
    });

    testWidgets('a controlled value drives the list from the parent', (
      tester,
    ) async {
      await tester.pumpWidget(
        _app(const BeuiPromptInput(value: '/', commands: _commands)),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('Review'), findsOneWidget);
      expect(find.textContaining('Plan'), findsOneWidget);

      await tester.pumpWidget(
        _app(const BeuiPromptInput(value: '/p', commands: _commands)),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('Plan'), findsOneWidget);
      expect(find.textContaining('Review'), findsNothing);
    });

    testWidgets('labels override the strings, and the list is named', (
      tester,
    ) async {
      await tester.pumpWidget(
        _app(
          const BeuiPromptInput(
            commands: _commands,
            labels: {'commands': 'Befehle', 'send': 'Senden'},
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('Senden'), findsOneWidget);
      final handle = tester.ensureSemantics();
      await tester.enterText(find.byType(TextField), '/');
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('Befehle'), findsOneWidget);
      handle.dispose();
    });
  });

  group('motion, lifecycle and layout', () {
    testWidgets('reduced motion still shows and picks from the list', (
      tester,
    ) async {
      String? picked;
      await tester.pumpWidget(
        _app(
          BeuiPromptInput(commands: _commands, onCommand: (v) => picked = v),
          reduce: true,
        ),
      );
      await tester.tap(find.byType(TextField));
      await tester.pump();
      await tester.enterText(find.byType(TextField), '/');
      await tester.pumpAndSettle();
      expect(find.textContaining('Review'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(picked, 'review');
    });

    testWidgets('disposing with the list open mid-animation does not throw', (
      tester,
    ) async {
      await tester.pumpWidget(_app(const BeuiPromptInput(commands: _commands)));
      await tester.tap(find.byType(TextField));
      await tester.pump();
      await tester.enterText(find.byType(TextField), '/');
      await tester.pump(const Duration(milliseconds: 40));
      await tester.pumpWidget(_app(const SizedBox()));
      await tester.pump(const Duration(milliseconds: 400));
      expect(tester.takeException(), isNull);
    });

    testWidgets('text scale 2 at 360px: the list and footer fit', (
      tester,
    ) async {
      await tester.pumpWidget(
        _app(
          Builder(
            builder: (context) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: const TextScaler.linear(2)),
              child: const BeuiPromptInput(
                defaultValue: '/',
                commands: _commands,
                models: [
                  BeuiPromptModel(
                    value: 'opus',
                    label: 'Claude Opus with a long descriptive name',
                  ),
                ],
                actions: _actions,
              ),
            ),
          ),
          width: 360,
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.textContaining('Review'), findsOneWidget);
    });

    testWidgets('the add menu picks an action from the keyboard', (
      tester,
    ) async {
      String? action;
      await tester.pumpWidget(
        _app(BeuiPromptInput(actions: _actions, onAction: (v) => action = v)),
      );
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(action, 'skill');
      expect(find.text('Use a skill'), findsNothing);
    });

    testWidgets('a model pick reports once and closes its menu', (
      tester,
    ) async {
      final models = <String>[];
      await tester.pumpWidget(
        _app(
          BeuiPromptInput(
            models: _models,
            defaultModel: 'gpt',
            onModelChange: models.add,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('GPT'));
      await tester.pumpAndSettle();
      expect(find.text('Claude'), findsOneWidget);
      await tester.tap(find.text('Claude'));
      await tester.pumpAndSettle();
      expect(models, ['claude']);
      expect(find.text('GPT'), findsNothing, reason: 'the menu closed');
      expect(find.text('Claude'), findsOneWidget, reason: 'the pill shows it');
    });

    testWidgets(
      'a controlled model going back to null returns to its default',
      (tester) async {
        await tester.pumpWidget(
          _app(const BeuiPromptInput(models: _models, model: 'claude')),
        );
        await tester.pumpAndSettle();
        expect(find.text('Claude'), findsOneWidget);

        await tester.pumpWidget(_app(const BeuiPromptInput(models: _models)));
        await tester.pumpAndSettle();
        expect(find.text('GPT'), findsOneWidget);
        expect(find.text('Claude'), findsNothing);
      },
    );

    testWidgets('a loading composer with no stop says it is generating', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        _app(const BeuiPromptInput(defaultValue: 'x', loading: true)),
      );
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.bySemanticsLabel('Generating'), findsOneWidget);
      handle.dispose();
    });
  });

  testWidgets('menu rows show icons and descriptions, and grow with text', (
    tester,
  ) async {
    Future<double> rowHeight(double scale) async {
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(
        beuiTestApp(
          Builder(
            builder: (context) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: TextScaler.linear(scale)),
              child: const BeuiPromptInput(
                actions: [
                  BeuiPromptAction(
                    value: 'file',
                    label: 'Upload a file',
                    description: 'PDF, image or text',
                    icon: Icon(LucideIcons.upload, key: ValueKey('up')),
                  ),
                ],
                models: [
                  BeuiPromptModel(
                    value: 'a',
                    label: 'Alpha',
                    icon: Icon(LucideIcons.cpu),
                  ),
                ],
              ),
            ),
          ),
          width: 360,
        ),
      );
      await tester.tap(find.byIcon(LucideIcons.plus));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('up')), findsOneWidget);
      expect(tester.takeException(), isNull);
      return tester.getSize(find.text('Upload a file')).height +
          tester.getSize(find.text('PDF, image or text')).height;
    }

    expect(await rowHeight(1), 36);
    expect(await rowHeight(2), 72);
  });

  testWidgets('send is a circle', (tester) async {
    await tester.pumpWidget(
      beuiTestApp(const BeuiPromptInput(defaultValue: 'Hi'), width: 360),
    );
    final button = tester.widget<BeuiButton>(
      find.ancestor(
        of: find.byIcon(LucideIcons.arrow_up),
        matching: find.byType(BeuiButton),
      ),
    );
    expect(button.borderRadius, BorderRadius.circular(16));
  });

  testWidgets('the placeholder sits on the line the text will take', (
    tester,
  ) async {
    Future<double> glyphTop(String text) async {
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(
        beuiTestApp(
          BeuiPromptInput(defaultValue: text, placeholder: 'Ask'),
          width: 360,
        ),
      );
      await tester.pump();
      final top = tester.getTopLeft(find.byType(BeuiPromptInput)).dy;
      return tester.getTopLeft(find.byType(EditableText)).dy - top;
    }

    final empty = await glyphTop('');
    final hint = tester.getTopLeft(find.text('Ask')).dy;
    expect(hint, tester.getTopLeft(find.byType(EditableText)).dy);
    expect(await glyphTop('Hi'), empty);
    // 1px border, 8px padding, 6px above the first line.
    expect(empty, 15);
  });
}
