import 'package:beui/beui.dart';
import 'package:beui/src/motion/menu/dropdown_menu.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support.dart';

const _trigger = Key('trigger');

List<BeuiDropdownEntry> _entries({
  List<String>? picked,
  bool offline = false,
  ValueChanged<bool>? onOffline,
  String view = 'grid',
  ValueChanged<String>? onView,
}) {
  return [
    const BeuiDropdownLabel('Account'),
    BeuiDropdownItem(
      label: 'Profile',
      shortcut: '⌘P',
      onSelect: () => picked?.add('profile'),
    ),
    BeuiDropdownItem(
      label: 'Billing',
      enabled: false,
      onSelect: () => picked?.add('billing'),
    ),
    BeuiDropdownItem(label: 'Rename', onSelect: () => picked?.add('rename')),
    const BeuiDropdownSeparator(),
    BeuiDropdownCheckboxItem(
      label: 'Keep offline',
      checked: offline,
      onCheckedChange: onOffline,
    ),
    BeuiDropdownRadioGroup(
      value: view,
      onValueChange: onView,
      items: const [
        BeuiDropdownRadioItem(value: 'grid', label: 'Grid'),
        BeuiDropdownRadioItem(value: 'list', label: 'List'),
      ],
    ),
    BeuiDropdownSubMenu(
      label: 'Share',
      items: [
        BeuiDropdownItem(
          label: 'Copy link',
          onSelect: () => picked?.add('copy'),
        ),
        BeuiDropdownItem(label: 'Email', onSelect: () => picked?.add('email')),
      ],
    ),
    BeuiDropdownItem(
      label: 'Delete',
      destructive: true,
      onSelect: () => picked?.add('delete'),
    ),
  ];
}

Widget _menu({
  List<BeuiDropdownEntry>? items,
  bool sound = false,
  ValueChanged<bool>? onOpenChange,
}) {
  return BeuiDropdownMenu(
    trigger: const Padding(
      key: _trigger,
      padding: EdgeInsets.all(8),
      child: Text('Open menu'),
    ),
    items: items ?? _entries(),
    sound: sound,
    onOpenChange: onOpenChange,
  );
}

/// Steps 16ms frames until the menu has settled: the animation is short, but
/// the overlay mounts on a post-frame callback, so a single pump is not enough.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 40; i++) {
    await tester.pump(const Duration(milliseconds: 16));
  }
}

/// A modal-like host: a non-dismissing overlay with [child] in it.
Widget _host(Widget child, {VoidCallback? onDismiss}) {
  return beuiTestApp(
    BeuiOverlay(
      open: true,
      onDismiss: onDismiss ?? () {},
      barrier: false,
      overlayBuilder: (context, animation, link) => Center(child: child),
      child: const SizedBox.shrink(),
    ),
  );
}

void main() {
  group('BeuiDropdownMenu', () {
    testWidgets('opens on tap and lists its rows', (tester) async {
      await tester.pumpWidget(beuiTestApp(_menu()));
      expect(find.text('Profile'), findsNothing);
      await tester.tap(find.byKey(_trigger));
      await _settle(tester);
      expect(find.text('Profile'), findsOneWidget);
      expect(find.text('Account'), findsOneWidget);
      expect(find.text('Delete'), findsOneWidget);
    });

    testWidgets('a click outside closes it and still reaches what is beneath', (
      tester,
    ) async {
      var outside = 0;
      await tester.pumpWidget(
        beuiTestApp(
          // The menu is tall and flips above its trigger when it has to, so
          // the target sits in the top-left corner, clear of any panel.
          Stack(
            children: [
              Positioned(
                left: 0,
                top: 0,
                child: GestureDetector(
                  key: const Key('outside'),
                  onTap: () => outside++,
                  child: const SizedBox(
                    width: 120,
                    height: 40,
                    child: Text('Other'),
                  ),
                ),
              ),
              Center(child: _menu()),
            ],
          ),
        ),
      );
      await tester.tap(find.byKey(_trigger));
      await _settle(tester);
      await tester.tap(find.byKey(const Key('outside')));
      await _settle(tester);
      expect(find.text('Profile'), findsNothing);
      expect(outside, 1, reason: 'the click is not swallowed');
    });

    testWidgets('Escape and Tab close it', (tester) async {
      final changes = <bool>[];
      await tester.pumpWidget(beuiTestApp(_menu(onOpenChange: changes.add)));
      await tester.tap(find.byKey(_trigger));
      await _settle(tester);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await _settle(tester);
      expect(find.text('Profile'), findsNothing);

      await tester.tap(find.byKey(_trigger));
      await _settle(tester);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await _settle(tester);
      expect(find.text('Profile'), findsNothing);
      expect(changes, [true, false, true, false]);
    });

    testWidgets(
      'ArrowDown on the focused trigger opens onto the first enabled row',
      (tester) async {
        final picked = <String>[];
        await tester.pumpWidget(
          beuiTestApp(_menu(items: _entries(picked: picked))),
        );
        // A click focuses the trigger; closing it again hands focus back there.
        await tester.tap(find.byKey(_trigger));
        await _settle(tester);
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await _settle(tester);

        await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
        await _settle(tester);
        expect(find.text('Profile'), findsOneWidget);
        // The disabled Billing row is never a stop, so Enter picks Profile.
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await _settle(tester);
        expect(picked, ['profile']);
        expect(find.text('Profile'), findsNothing);
      },
    );

    testWidgets(
      'arrow keys skip disabled rows and Enter picks the highlighted one',
      (tester) async {
        final picked = <String>[];
        await tester.pumpWidget(
          beuiTestApp(_menu(items: _entries(picked: picked))),
        );
        await tester.tap(find.byKey(_trigger));
        await _settle(tester);
        // Profile is first; Down skips Billing and lands on Rename.
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
        await _settle(tester);
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await _settle(tester);
        expect(picked, ['rename']);
        expect(find.text('Rename'), findsNothing);
      },
    );

    testWidgets('a disabled row is never picked by tap', (tester) async {
      final picked = <String>[];
      await tester.pumpWidget(
        beuiTestApp(_menu(items: _entries(picked: picked))),
      );
      await tester.tap(find.byKey(_trigger));
      await _settle(tester);
      await tester.tap(find.text('Billing'));
      await _settle(tester);
      expect(picked, isEmpty);
      expect(find.text('Billing'), findsOneWidget);
    });

    testWidgets('a checkbox toggles and stays open', (tester) async {
      var checked = false;
      late StateSetter set;
      await tester.pumpWidget(
        beuiTestApp(
          StatefulBuilder(
            builder: (context, setState) {
              set = setState;
              return _menu(
                items: _entries(
                  offline: checked,
                  onOffline: (value) => set(() => checked = value),
                ),
              );
            },
          ),
        ),
      );
      await tester.tap(find.byKey(_trigger));
      await _settle(tester);
      await tester.tap(find.text('Keep offline'));
      await _settle(tester);
      expect(checked, isTrue);
      expect(find.text('Keep offline'), findsOneWidget);
    });

    testWidgets('radio group picks one value and stays open', (tester) async {
      final views = <String>[];
      await tester.pumpWidget(
        beuiTestApp(_menu(items: _entries(onView: views.add))),
      );
      await tester.tap(find.byKey(_trigger));
      await _settle(tester);
      await tester.tap(find.text('List'));
      await _settle(tester);
      expect(views, ['list']);
      expect(find.text('List'), findsOneWidget);
    });

    testWidgets('a submenu opens beside its row and Escape closes only it', (
      tester,
    ) async {
      var dismissedOuter = false;
      final picked = <String>[];
      await tester.pumpWidget(
        _host(
          _menu(items: _entries(picked: picked)),
          onDismiss: () => dismissedOuter = true,
        ),
      );
      await _settle(tester);
      await tester.tap(find.byKey(_trigger));
      await _settle(tester);
      await tester.tap(find.text('Share'));
      await _settle(tester);
      expect(find.text('Copy link'), findsOneWidget);

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await _settle(tester);
      expect(find.text('Copy link'), findsNothing);
      expect(
        find.text('Profile'),
        findsOneWidget,
        reason: 'the menu stays open',
      );
      expect(dismissedOuter, isFalse, reason: 'the modal stays open');
    });

    testWidgets(
      'a dropdown inside a modal: Escape closes the dropdown, not the modal',
      (tester) async {
        var dismissed = false;
        await tester.pumpWidget(
          _host(_menu(), onDismiss: () => dismissed = true),
        );
        await _settle(tester);
        await tester.tap(find.byKey(_trigger));
        await _settle(tester);
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await _settle(tester);
        expect(find.text('Profile'), findsNothing);
        expect(dismissed, isFalse);
      },
    );

    testWidgets('a menu opened near the bottom flips above its trigger', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(400, 600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        beuiTestApp(_menu(), alignment: Alignment.bottomCenter),
      );
      final triggerTop = tester.getTopLeft(find.byKey(_trigger)).dy;
      await tester.tap(find.byKey(_trigger));
      await _settle(tester);
      final lastRow = tester.getRect(find.text('Delete'));
      expect(lastRow.bottom, lessThanOrEqualTo(triggerTop));
      expect(tester.getRect(find.text('Profile')).top, greaterThanOrEqualTo(0));
    });

    testWidgets('stays inside a 360px screen', (tester) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(beuiTestApp(_menu()));
      await tester.tap(find.byKey(_trigger));
      await _settle(tester);
      final rect = tester.getRect(find.text('Profile'));
      expect(rect.left, greaterThanOrEqualTo(0));
      expect(rect.right, lessThanOrEqualTo(360));
    });

    testWidgets('reduced motion drops movement', (tester) async {
      await tester.pumpWidget(beuiTestApp(_menu(), reduce: true));
      await tester.tap(find.byKey(_trigger));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 30));
      // Mid fade: the row is already where it will rest, so nothing moves.
      final midTop = tester.getTopLeft(find.text('Profile')).dy;
      await _settle(tester);
      final restTop = tester.getTopLeft(find.text('Profile')).dy;
      expect(
        midTop,
        closeTo(restTop, 0.5),
        reason: 'no movement under reduced motion',
      );
    });

    testWidgets('disposing mid animation is clean', (tester) async {
      await tester.pumpWidget(beuiTestApp(_menu()));
      await tester.tap(find.byKey(_trigger));
      await tester.pump(const Duration(milliseconds: 40));
      await tester.pumpWidget(const SizedBox());
      await _settle(tester);
      expect(tester.takeException(), isNull);
    });

    testWidgets('closing from inside returns focus to the trigger', (
      tester,
    ) async {
      await tester.pumpWidget(beuiTestApp(_menu()));
      await tester.tap(find.byKey(_trigger));
      await _settle(tester);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await _settle(tester);
      final focused = FocusManager.instance.primaryFocus;
      expect(focused, isNotNull);
      expect(focused!.debugLabel, 'BeuiDropdownMenu trigger');
    });

    testWidgets('sound opts in per menu and the menu still opens with it on', (
      tester,
    ) async {
      await tester.pumpWidget(beuiTestApp(_menu(sound: true)));
      await tester.tap(find.byKey(_trigger));
      await _settle(tester);
      expect(find.text('Profile'), findsOneWidget);
    });
  });
}
