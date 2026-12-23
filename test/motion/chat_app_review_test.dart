// Regressions found by typing in the shell while the keyboard opens, resizing
// the window, and using the drawer from the keyboard.
import 'package:beui/beui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _app(Widget child, {double width = 400, double keyboard = 0}) =>
    MaterialApp(
      theme: ThemeData(extensions: [BeuiColors.light()]),
      home: Material(
        child: Builder(
          builder: (context) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(viewInsets: EdgeInsets.only(bottom: keyboard)),
            child: Center(
              child: SizedBox(width: width, height: 500, child: child),
            ),
          ),
        ),
      ),
    );

void main() {
  testWidgets('the composer keeps its text and focus as the keyboard opens', (
    tester,
  ) async {
    const shell = BeuiChatApp(body: SizedBox(), prompt: BeuiPromptInput());
    await tester.pumpWidget(_app(shell));
    await tester.enterText(find.byType(TextField), 'draft');
    await tester.pumpWidget(_app(shell, keyboard: 200));
    await tester.pump();
    expect(find.text('draft'), findsOneWidget);
    expect(
      tester.widget<EditableText>(find.byType(EditableText)).focusNode.hasFocus,
      isTrue,
    );
  });

  testWidgets('a draft survives the window crossing the breakpoint', (
    tester,
  ) async {
    const shell = BeuiChatApp(
      sidebar: Text('Rail'),
      sidebarOpen: false,
      body: SizedBox(),
      prompt: BeuiPromptInput(),
    );
    await tester.pumpWidget(_app(shell, width: 780));
    expect(find.text('Rail'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'draft');
    await tester.pumpWidget(_app(shell));
    await tester.pumpAndSettle();
    expect(find.text('Rail'), findsNothing);
    expect(find.text('draft'), findsOneWidget);
  });

  for (final items in [true, false]) {
    testWidgets('the drawer takes focus, closes on Escape and gives it back '
        '(${items ? 'with' : 'without'} controls)', (tester) async {
      final trigger = FocusNode();
      final inside = FocusNode();
      addTearDown(trigger.dispose);
      addTearDown(inside.dispose);
      var open = false;
      late StateSetter update;
      await tester.pumpWidget(
        _app(
          StatefulBuilder(
            builder: (context, setState) {
              update = setState;
              return BeuiChatApp(
                sidebar: items
                    ? TextButton(
                        focusNode: inside,
                        onPressed: () {},
                        child: const Text('Thread'),
                      )
                    : const Text('Thread'),
                sidebarOpen: open,
                onSidebarDismiss: () => setState(() => open = false),
                body: TextButton(
                  focusNode: trigger,
                  onPressed: () {},
                  child: const Text('Open'),
                ),
              );
            },
          ),
        ),
      );
      trigger.requestFocus();
      await tester.pump();
      update(() => open = true);
      await tester.pumpAndSettle();
      expect(trigger.hasFocus, isFalse);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      expect(trigger.hasFocus, isFalse, reason: 'behind the scrim');
      if (items) expect(inside.hasFocus, isTrue);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.text('Thread'), findsNothing);
      expect(trigger.hasFocus, isTrue);
    });
  }
}
