import 'package:beui/beui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support.dart';

/// A modal with one button, driven from the test.
class _Modal extends StatefulWidget {
  const _Modal({this.trigger});

  /// Focus node of a button that opened it, or null for none.
  final FocusNode? trigger;

  @override
  State<_Modal> createState() => _ModalState();
}

class _ModalState extends State<_Modal> {
  bool open = false;
  bool triggerEnabled = true;
  bool anchored = true;
  int dismissed = 0;
  int pressed = 0;
  final FocusNode inside = FocusNode(debugLabel: 'inside');

  void update(VoidCallback change) => setState(change);

  @override
  void dispose() {
    inside.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => BeuiOverlay(
    open: open,
    onDismiss: () {
      dismissed++;
      setState(() => open = false);
    },
    overlayBuilder: (context, animation, link) => Center(
      child: TextButton(
        focusNode: inside,
        autofocus: true,
        onPressed: () {
          pressed++;
          setState(() => open = false);
        },
        child: const Text('Delete'),
      ),
    ),
    child: !anchored
        ? null
        : widget.trigger == null
        ? const SizedBox(width: 50, height: 50)
        : TextButton(
            focusNode: widget.trigger,
            onPressed: triggerEnabled ? () {} : null,
            child: const Text('Open'),
          ),
  );
}

void main() {
  _ModalState state(WidgetTester tester) => tester.state(find.byType(_Modal));

  Future<void> open(WidgetTester tester) async {
    state(tester).update(() => state(tester).open = true);
    await tester.pumpAndSettle();
    expect(state(tester).inside.hasPrimaryFocus, isTrue);
  }

  testWidgets('a closing overlay answers no second Escape', (tester) async {
    await tester.pumpWidget(beuiTestApp(const _Modal()));
    await open(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 40));
    expect(find.text('Delete'), findsOneWidget, reason: 'still leaving');
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(state(tester).dismissed, 1);
  });

  testWidgets('a closing overlay with no opener takes no more keys', (
    tester,
  ) async {
    await tester.pumpWidget(beuiTestApp(const _Modal()));
    await open(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 40));
    expect(find.text('Delete'), findsOneWidget, reason: 'still leaving');
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(state(tester).pressed, 1);
  });

  testWidgets('a closing overlay whose opener is gone takes no more keys', (
    tester,
  ) async {
    final trigger = FocusNode();
    addTearDown(trigger.dispose);
    await tester.pumpWidget(beuiTestApp(_Modal(trigger: trigger)));
    trigger.requestFocus();
    await tester.pump();
    await open(tester);
    state(tester).update(() => state(tester).triggerEnabled = false);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 40));
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(state(tester).pressed, 1);
  });

  testWidgets('a dialog opened from a menu returns focus to the menu button', (
    tester,
  ) async {
    final button = FocusNode(debugLabel: 'button');
    final item = FocusNode(debugLabel: 'item');
    addTearDown(button.dispose);
    addTearDown(item.dispose);
    var menu = false, dialog = false;
    late StateSetter set;
    await tester.pumpWidget(
      beuiTestApp(
        StatefulBuilder(
          builder: (context, setState) {
            set = setState;
            return Column(
              children: [
                BeuiOverlay(
                  open: menu,
                  barrier: false,
                  onDismiss: () => setState(() => menu = false),
                  overlayBuilder: (context, animation, link) => Center(
                    child: TextButton(
                      focusNode: item,
                      autofocus: true,
                      onPressed: () {},
                      child: const Text('Item'),
                    ),
                  ),
                  child: TextButton(
                    focusNode: button,
                    onPressed: () {},
                    child: const Text('Menu'),
                  ),
                ),
                BeuiOverlay(
                  open: dialog,
                  onDismiss: () => setState(() => dialog = false),
                  overlayBuilder: (context, animation, link) =>
                      const Center(child: Text('Dialog')),
                ),
              ],
            );
          },
        ),
      ),
    );
    button.requestFocus();
    await tester.pump();
    set(() => menu = true);
    await tester.pumpAndSettle();
    expect(item.hasPrimaryFocus, isTrue);
    set(() {
      menu = false;
      dialog = true;
    });
    await tester.pumpAndSettle();
    expect(find.text('Dialog'), findsOneWidget);
    expect(button.hasPrimaryFocus, isFalse);
    set(() => dialog = false);
    await tester.pumpAndSettle();
    expect(button.hasPrimaryFocus, isTrue);
  });

  testWidgets('an open overlay survives losing and gaining its anchor', (
    tester,
  ) async {
    await tester.pumpWidget(beuiTestApp(const _Modal()));
    await open(tester);
    for (final anchored in [false, true]) {
      state(tester).update(() => state(tester).anchored = anchored);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Delete'), findsOneWidget);
    }
    state(tester).update(() => state(tester).open = false);
    await tester.pumpAndSettle();
    expect(find.text('Delete'), findsNothing);
  });

  testWidgets('removing an open overlay gives focus back', (tester) async {
    final trigger = FocusNode();
    addTearDown(trigger.dispose);
    Widget app({required bool open}) => beuiTestApp(
      Column(
        children: [
          TextButton(
            focusNode: trigger,
            onPressed: () {},
            child: const Text('Open'),
          ),
          if (open)
            BeuiOverlay(
              open: true,
              overlayBuilder: (context, animation, link) => Center(
                child: TextButton(onPressed: () {}, child: const Text('In')),
              ),
            ),
        ],
      ),
    );
    await tester.pumpWidget(app(open: false));
    trigger.requestFocus();
    await tester.pump();
    await tester.pumpWidget(app(open: true));
    await tester.pumpAndSettle();
    expect(trigger.hasPrimaryFocus, isFalse);
    await tester.pumpWidget(app(open: false));
    await tester.pumpAndSettle();
    expect(trigger.hasPrimaryFocus, isTrue);
  });
}
