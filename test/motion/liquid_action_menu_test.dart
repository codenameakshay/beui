import 'package:beui/src/motion/liquid_action_menu.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support.dart';
import 'package:beui/src/motion/_focus_ring.dart';

/// Pumps in 16ms steps, the way a real frame clock does.
Future<void> _run(WidgetTester tester, int ms) async {
  for (var t = 0; t < ms; t += 16) {
    await tester.pump(const Duration(milliseconds: 16));
  }
}

bool _spoken(String text) => find.semantics.byLabel(text).evaluate().isNotEmpty;

Widget _menu({
  List<String>? picked,
  bool? open,
  List<bool>? changes,
  bool disabledNote = false,
  BeuiLiquidActionSide side = BeuiLiquidActionSide.top,
  BeuiLiquidActionAlign align = BeuiLiquidActionAlign.end,
  Map<String, String>? labels,
  bool closeOnSelect = true,
}) {
  return BeuiLiquidActionMenu(
    open: open,
    side: side,
    align: align,
    labels: labels,
    closeOnSelect: closeOnSelect,
    onOpenChanged: changes?.add,
    items: [
      BeuiLiquidActionItem(
        id: 'upload',
        label: 'Upload file',
        icon: const Icon(Icons.upload, size: 16),
        onSelect: () => picked?.add('upload'),
      ),
      BeuiLiquidActionItem(
        id: 'note',
        label: 'New note',
        onSelect: () => picked?.add('note'),
      ),
      BeuiLiquidActionItem(
        id: 'share',
        label: 'Share link',
        onSelect: () => picked?.add('share'),
      ),
      BeuiLiquidActionItem(
        id: 'scan',
        label: 'Scan',
        disabled: disabledNote,
        onSelect: () => picked?.add('scan'),
      ),
    ],
  );
}

void main() {
  testWidgets(
    'the trigger opens the pills, and picking one runs it and closes the menu',
    (tester) async {
      final handle = tester.ensureSemantics();
      final picked = <String>[];
      final changes = <bool>[];
      await tester.pumpWidget(
        beuiTestApp(_menu(picked: picked, changes: changes)),
      );
      await _run(tester, 300);
      expect(_spoken('New note'), isFalse, reason: 'closed: no pills spoken');

      await tester.tap(_trigger());
      await _run(tester, 1200);
      expect(changes, [true]);
      expect(_spoken('New note'), isTrue);

      await tester.tap(find.text('New note'));
      await _run(tester, 1200);
      expect(picked, ['note']);
      expect(changes, [true, false]);
      expect(_spoken('New note'), isFalse, reason: 'closed again');
      handle.dispose();
    },
  );

  testWidgets('keyboard alone: Enter opens, Tab to an action, Enter picks it', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    final picked = <String>[];
    await tester.pumpWidget(beuiTestApp(_menu(picked: picked)));
    await _run(tester, 300);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await _run(tester, 60);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await _run(tester, 1200);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await _run(tester, 60);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await _run(tester, 1200);
    expect(picked, ['upload']);
    expect(_spoken('Upload file'), isFalse, reason: 'closed after the pick');
    handle.dispose();
  });

  testWidgets('Escape closes the menu and returns focus to the trigger', (
    tester,
  ) async {
    final changes = <bool>[];
    await tester.pumpWidget(beuiTestApp(_menu(changes: changes)));
    await _run(tester, 300);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await _run(tester, 60);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await _run(tester, 1200);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await _run(tester, 60);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await _run(tester, 1200);
    expect(changes, [true, false]);
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      'liquid trigger',
      reason: 'focus goes back to the trigger',
    );
  });

  testWidgets('a tap outside the menu closes it', (tester) async {
    final handle = tester.ensureSemantics();
    final changes = <bool>[];
    await tester.pumpWidget(
      beuiTestApp(
        Stack(
          children: [
            Positioned(
              left: 0,
              top: 0,
              child: SizedBox(width: 40, height: 40, child: Container()),
            ),
            Align(
              alignment: Alignment.bottomRight,
              child: _menu(changes: changes),
            ),
          ],
        ),
      ),
    );
    await _run(tester, 300);
    await tester.tap(_trigger(), warnIfMissed: false);
    await _run(tester, 1000);
    expect(changes, [true]);
    await tester.tapAt(const Offset(10, 10));
    await _run(tester, 1000);
    expect(changes, [true, false]);
    handle.dispose();
  });

  testWidgets('a disabled action shows but does not pick', (tester) async {
    final handle = tester.ensureSemantics();
    final picked = <String>[];
    await tester.pumpWidget(
      beuiTestApp(_menu(picked: picked, disabledNote: true)),
    );
    await _run(tester, 300);
    await tester.tap(_trigger());
    await _run(tester, 1200);
    await tester.tap(find.text('Scan'));
    await _run(tester, 400);
    expect(picked, isEmpty);
    expect(_spoken('Scan'), isTrue, reason: 'still shown');
    handle.dispose();
  });

  testWidgets('controlled: the parent owns the open state', (tester) async {
    final handle = tester.ensureSemantics();
    final changes = <bool>[];
    await tester.pumpWidget(beuiTestApp(_menu(open: false, changes: changes)));
    await _run(tester, 300);
    await tester.tap(_trigger());
    await _run(tester, 1200);
    expect(changes, [true]);
    expect(_spoken('New note'), isFalse, reason: 'the parent did not open it');
    await tester.pumpWidget(beuiTestApp(_menu(open: true, changes: changes)));
    await _run(tester, 1200);
    expect(_spoken('New note'), isTrue);
    handle.dispose();
  });

  testWidgets('reduced motion: the pills fade in within about 150ms', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    final picked = <String>[];
    await tester.pumpWidget(beuiTestApp(reduce: true, _menu(picked: picked)));
    await _run(tester, 100);
    await tester.tap(_trigger());
    await _run(tester, 250);
    expect(_spoken('Scan'), isTrue);
    await tester.tap(find.text('Scan'));
    await _run(tester, 250);
    expect(picked, ['scan']);
    handle.dispose();
  });

  testWidgets('a full open and close with semantics on speaks every pill', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(beuiTestApp(_menu()));
    await _run(tester, 300);
    await tester.tap(_trigger());
    await _run(tester, 1400);
    for (final label in ['Upload file', 'New note', 'Share link', 'Scan']) {
      expect(_spoken(label), isTrue, reason: label);
    }
    await tester.tap(_trigger());
    await _run(tester, 1400);
    expect(_spoken('Upload file'), isFalse);
    handle.dispose();
  });

  testWidgets('disposing mid open is clean', (tester) async {
    await tester.pumpWidget(beuiTestApp(_menu()));
    await _run(tester, 300);
    await tester.tap(_trigger());
    await _run(tester, 200);
    await tester.pumpWidget(const SizedBox());
    await _run(tester, 800);
    expect(tester.takeException(), isNull);
  });

  testWidgets('turning around mid flight and changing props is safe', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(beuiTestApp(_menu()));
    await _run(tester, 300);
    await tester.tap(_trigger());
    await _run(tester, 250);
    await tester.tap(_trigger());
    await _run(tester, 120);
    await tester.pumpWidget(
      beuiTestApp(
        _menu(
          side: BeuiLiquidActionSide.bottom,
          align: BeuiLiquidActionAlign.start,
        ),
      ),
    );
    await _run(tester, 1000);
    await tester.pumpWidget(
      beuiTestApp(_menu(labels: const {'trigger': 'More'})),
    );
    await _run(tester, 300);
    expect(tester.takeException(), isNull);
    expect(_spoken('More'), isTrue);
    handle.dispose();
  });

  testWidgets('closed pills take no focus, and Tab goes trigger first', (
    tester,
  ) async {
    await tester.pumpWidget(beuiTestApp(_menu()));
    await _run(tester, 100);
    for (var i = 0; i < 3; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      final context = FocusManager.instance.primaryFocus?.context;
      final inMenu =
          context?.findAncestorWidgetOfExactType<BeuiLiquidActionMenu>() !=
          null;
      if (inMenu) {
        expect(
          FocusManager.instance.primaryFocus?.debugLabel,
          'liquid trigger',
        );
      }
    }
    final ring = tester.getSize(_trigger());
    expect(ring, const Size(44, 44));
  });

  testWidgets('Escape closes it wherever focus is', (tester) async {
    final changes = <bool>[];
    await tester.pumpWidget(beuiTestApp(_menu(changes: changes)));
    await tester.tap(_trigger());
    await _run(tester, 1000);
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await _run(tester, 1000);
    expect(changes, [true, false]);
  });

  testWidgets("the trigger's spoken area is the trigger", (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(beuiTestApp(_menu()));
    final node = find.semantics.byLabel('Actions').evaluate().single;
    expect(node.rect.size, const Size(44, 44));
    expect(
      tester.getSize(find.byType(BeuiLiquidActionMenu)).width,
      lessThan(360),
      reason: 'hugs its pills',
    );
    handle.dispose();
  });

  testWidgets(
    'hugs its content, and builds at 360px, RTL, text scale 2 and dark',
    (tester) async {
      await tester.pumpWidget(
        beuiTestApp(
          dark: true,
          Directionality(
            textDirection: TextDirection.rtl,
            child: MediaQuery(
              data: const MediaQueryData(
                size: Size(360, 780),
                textScaler: TextScaler.linear(2),
              ),
              child: Center(child: _menu()),
            ),
          ),
        ),
      );
      await _run(tester, 300);
      expect(tester.takeException(), isNull);
    },
  );
}

/// The trigger is the first focus ring in the tree. Its semantics node reports
/// bounds that cover the whole menu, so taps go to the rendered box instead.
Finder _trigger() => find.byType(BeuiFocusRing).first;
