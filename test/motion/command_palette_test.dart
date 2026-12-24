import 'package:beui/beui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support.dart';

List<BeuiCommandItem> _items(List<String> selected) => [
  BeuiCommandItem(
    id: 'new',
    label: 'New file',
    group: 'Actions',
    hint: '⌘N',
    onSelect: () => selected.add('new'),
  ),
  BeuiCommandItem(
    id: 'github',
    label: 'GitHub',
    group: 'Links',
    keywords: const ['repo'],
    onSelect: () => selected.add('github'),
  ),
  BeuiCommandItem(
    id: 'settings',
    label: 'Open settings',
    group: 'Actions',
    onSelect: () => selected.add('settings'),
  ),
];

Future<void> _openWithShortcut(WidgetTester tester) async {
  await tester.sendKeyDownEvent(LogicalKeyboardKey.metaLeft);
  await tester.sendKeyEvent(LogicalKeyboardKey.keyK);
  await tester.sendKeyUpEvent(LogicalKeyboardKey.metaLeft);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 16)); // first ticker tick
  await tester.pump(const Duration(milliseconds: 300));
}

void main() {
  group('BeuiCommandPalette', () {
    testWidgets('closed by default; ⌘K opens with input focused', (
      tester,
    ) async {
      await tester.pumpWidget(
        beuiTestApp(BeuiCommandPalette(items: _items([]))),
      );
      await tester.pump();
      expect(find.text('New file'), findsNothing);

      await _openWithShortcut(tester);
      expect(find.text('New file'), findsOneWidget);
      expect(find.text('GitHub'), findsOneWidget);
      expect(find.byType(EditableText), findsOneWidget);
      expect(
        tester
            .widget<EditableText>(find.byType(EditableText))
            .focusNode
            .hasFocus,
        isTrue,
      );
    });

    testWidgets('renders group headers', (tester) async {
      await tester.pumpWidget(
        beuiTestApp(BeuiCommandPalette(items: _items([]))),
      );
      await _openWithShortcut(tester);
      // Upstream draws the group label as written (`{entry.group}`, text-xs),
      // not uppercased.
      expect(find.text('Actions'), findsOneWidget);
      expect(find.text('Links'), findsOneWidget);
    });

    testWidgets('Esc closes the palette', (tester) async {
      await tester.pumpWidget(
        beuiTestApp(BeuiCommandPalette(items: _items([]))),
      );
      await _openWithShortcut(tester);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('New file'), findsNothing);
    });

    testWidgets('filter matches word starts and keywords', (tester) async {
      await tester.pumpWidget(
        beuiTestApp(BeuiCommandPalette(items: _items([]))),
      );
      await _openWithShortcut(tester);
      // Upstream command-search.ts replaced the subsequence match, so "gh" no
      // longer finds GitHub.
      await tester.enterText(find.byType(EditableText), 'git');
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('GitHub'), findsOneWidget);
      expect(find.text('New file'), findsNothing);

      await tester.enterText(find.byType(EditableText), 'repo');
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('GitHub'), findsOneWidget); // keyword match
    });

    testWidgets('shows the empty message when nothing matches', (tester) async {
      await tester.pumpWidget(
        beuiTestApp(
          BeuiCommandPalette(items: _items([]), emptyMessage: 'Nothing here'),
        ),
      );
      await _openWithShortcut(tester);
      await tester.enterText(find.byType(EditableText), 'zzzz');
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('Nothing here'), findsOneWidget);
    });

    testWidgets('arrow keys + Enter select the active item and close', (
      tester,
    ) async {
      final selected = <String>[];
      await tester.pumpWidget(
        beuiTestApp(BeuiCommandPalette(items: _items(selected))),
      );
      await _openWithShortcut(tester);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump(const Duration(milliseconds: 50));
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(selected, ['settings']); // Actions group: new(0) → settings(1)
      expect(find.text('New file'), findsNothing, reason: 'closed on select');
    });

    testWidgets('tapping a row selects it', (tester) async {
      final selected = <String>[];
      await tester.pumpWidget(
        beuiTestApp(BeuiCommandPalette(items: _items(selected))),
      );
      await _openWithShortcut(tester);
      await tester.tap(find.text('GitHub'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(selected, ['github']);
    });

    testWidgets('controlled open works without the shortcut', (tester) async {
      final opens = <bool>[];
      await tester.pumpWidget(
        beuiTestApp(
          BeuiCommandPalette(
            items: _items([]),
            open: true,
            onOpenChange: opens.add,
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('New file'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump();
      expect(opens.last, isFalse);
    });

    // The active-row highlight is a `MotionBuilder<Rect>` that was handed
    // `const NoMotion()` under reduced motion. NoMotion holds the rect it was
    // seeded with and never reaches the target (see
    // `_no_motion_semantics_test.dart`), so the highlight parked on the first
    // row: arrow-key navigation moved the selection with no visible indicator
    // at all — the palette looked frozen to exactly the users who most need
    // the keyboard path.
    //
    // Reduced motion is forced through the platform dispatcher rather than an
    // in-tree MediaQuery because the panel renders into the ROOT overlay,
    // above the test's widget wrapper, so a wrapper-level MediaQuery never
    // reaches it. (That is why the fade-only test above could not have caught
    // this.)
    testWidgets('reduced motion: arrow keys move the selection highlight', (
      tester,
    ) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );

      await tester.pumpWidget(
        beuiTestApp(BeuiCommandPalette(items: _items([]))),
      );
      await _openWithShortcut(tester);

      Rect highlight() => tester.getRect(
        find.byKey(const ValueKey('beui-command-palette-highlight')),
      );

      final first = highlight();

      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();
      await tester.pump(const Duration(milliseconds: 400));
      final second = highlight();

      expect(
        second.top,
        greaterThan(first.top),
        reason:
            'the highlight must follow the active row under reduced motion; '
            'it froze at the first row (first=$first second=$second)',
      );

      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await tester.pumpAndSettle();
      await tester.pump(const Duration(milliseconds: 400));

      expect(
        highlight().top,
        closeTo(first.top, 1),
        reason: 'and back up again',
      );
    });

    testWidgets('a key chip is 20px tall, not the height of its row', (
      tester,
    ) async {
      await tester.pumpWidget(
        beuiTestApp(BeuiCommandPalette(items: _items([]))),
      );
      await _openWithShortcut(tester);

      // The chip is the nearest DecoratedBox around the hint '⌘N'.
      final chip = find.ancestor(
        of: find.text('⌘N'),
        matching: find.byType(DecoratedBox),
      );
      expect(tester.getSize(chip.first).height, closeTo(20, 0.5));
    });

    testWidgets('row labels keep the theme font, not the default one', (
      tester,
    ) async {
      await tester.pumpWidget(
        beuiTestApp(BeuiCommandPalette(items: _items([]))),
      );
      await _openWithShortcut(tester);

      // AnimatedDefaultTextStyle replaces the style rather than merging into it,
      // which dropped the app's font family from every row.
      final rowFamily = DefaultTextStyle.of(
        tester.element(find.text('New file')),
      ).style.fontFamily;
      final inputFamily = DefaultTextStyle.of(
        tester.element(find.byType(EditableText)),
      ).style.fontFamily;
      expect(rowFamily, inputFamily);
    });
  });
}
