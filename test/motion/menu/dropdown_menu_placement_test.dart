import 'package:beui/beui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support.dart';

const _trigger = Key('trigger');

List<BeuiDropdownEntry> _entries({
  ValueChanged<bool>? onOffline,
  bool closeOnSelect = false,
}) {
  return [
    const BeuiDropdownItem(label: 'Profile'),
    BeuiDropdownCheckboxItem(
      label: 'Keep offline',
      checked: false,
      onCheckedChange: onOffline,
      closeOnSelect: closeOnSelect,
    ),
    const BeuiDropdownSubMenu(
      label: 'Share',
      items: [
        BeuiDropdownItem(label: 'Copy link'),
        BeuiDropdownItem(label: 'Email'),
      ],
    ),
  ];
}

Widget _menu({
  bool sound = false,
  double? width,
  List<BeuiDropdownEntry>? items,
}) {
  return BeuiDropdownMenu(
    trigger: const Padding(
      key: _trigger,
      padding: EdgeInsets.all(8),
      child: Text('Open menu'),
    ),
    items: items ?? _entries(),
    sound: sound,
    width: width,
  );
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 40; i++) {
    await tester.pump(const Duration(milliseconds: 16));
  }
}

/// The rounded panel that holds [text]: the nearest box with the panel radius.
Rect _panelRect(WidgetTester tester, String text) {
  return tester.getRect(
    find
        .ancestor(
          of: find.text(text),
          matching: find.byWidgetPredicate(
            (w) =>
                w is Container &&
                w.decoration is BoxDecoration &&
                (w.decoration! as BoxDecoration).borderRadius ==
                    BorderRadius.circular(16),
          ),
        )
        .first,
  );
}

/// The origin the nearest scale transform around [text] grows from.
Alignment _originOf(WidgetTester tester, String text) {
  // The scale transform is the one that carries a plain alignment; the other
  // transforms around the text (translate, fade) do not.
  final transforms = tester.widgetList<Transform>(
    find.ancestor(of: find.text(text), matching: find.byType(Transform)),
  );
  return transforms.firstWhere((t) => t.alignment is Alignment).alignment!
      as Alignment;
}

void main() {
  testWidgets('a flipped panel grows from the edge that touches its trigger', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    // Preferred below, but the screen has no room there: the panel flips above.
    await tester.pumpWidget(
      beuiTestApp(_menu(), alignment: Alignment.bottomCenter),
    );
    await tester.tap(find.byKey(_trigger));
    await _settle(tester);
    expect(
      _panelRect(tester, 'Profile').bottom,
      lessThanOrEqualTo(tester.getTopLeft(find.byKey(_trigger)).dy),
    );
    // Its bottom edge is the one that touches the trigger.
    expect(_originOf(tester, 'Profile').y, 1.0);
  });

  testWidgets('a submenu grows from its row, not from a fixed corner', (
    tester,
  ) async {
    await tester.pumpWidget(beuiTestApp(_menu()));
    await tester.tap(find.byKey(_trigger));
    await _settle(tester);
    await tester.tap(find.text('Share'));
    await _settle(tester);

    final sub = _panelRect(tester, 'Copy link');
    final rowCenterY = tester.getCenter(find.text('Share')).dy;
    final expectedY =
        (rowCenterY - sub.top).clamp(0.0, sub.height) / sub.height * 2 - 1;
    expect(
      _originOf(tester, 'Copy link').x,
      -1,
      reason: 'left edge: it opens right',
    );
    expect(_originOf(tester, 'Copy link').y, closeTo(expectedY, 0.02));
  });

  testWidgets('a width sets the panel width, as source w-56', (tester) async {
    await tester.pumpWidget(beuiTestApp(_menu(width: 224)));
    await tester.tap(find.byKey(_trigger));
    await _settle(tester);
    expect(_panelRect(tester, 'Profile').width, 224);
  });

  testWidgets('without a width the panel is at least 192 wide', (tester) async {
    await tester.pumpWidget(beuiTestApp(_menu()));
    await tester.tap(find.byKey(_trigger));
    await _settle(tester);
    expect(_panelRect(tester, 'Profile').width, greaterThanOrEqualTo(192));
  });

  testWidgets('disposing an open menu removes its outside-press route', (
    tester,
  ) async {
    await tester.pumpWidget(beuiTestApp(_menu()));
    await tester.tap(find.byKey(_trigger));
    await _settle(tester);
    await tester.pumpWidget(const SizedBox());
    await _settle(tester);
    // A press after dispose must not reach the disposed menu.
    await tester.tapAt(const Offset(5, 5));
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  testWidgets('a checkbox pick that stays open plays the select sound', (
    tester,
  ) async {
    final output = _RecordingSound();
    final previous = BeuiSoundOutput.instance;
    BeuiSoundOutput.instance = output;
    addTearDown(() => BeuiSoundOutput.instance = previous);

    await tester.pumpWidget(
      beuiTestApp(_menu(sound: true, items: _entries(onOffline: (_) {}))),
    );
    await tester.tap(find.byKey(_trigger));
    await _settle(tester);
    output.plays.clear();
    await tester.tap(find.text('Keep offline'));
    await _settle(tester);
    expect(output.plays, [BeuiSounds.select]);
  });

  testWidgets('a checkbox pick that closes the menu plays no select sound', (
    tester,
  ) async {
    final output = _RecordingSound();
    final previous = BeuiSoundOutput.instance;
    BeuiSoundOutput.instance = output;
    addTearDown(() => BeuiSoundOutput.instance = previous);

    await tester.pumpWidget(
      beuiTestApp(
        _menu(
          sound: true,
          items: _entries(onOffline: (_) {}, closeOnSelect: true),
        ),
      ),
    );
    await tester.tap(find.byKey(_trigger));
    await _settle(tester);
    output.plays.clear();
    await tester.tap(find.text('Keep offline'));
    await _settle(tester);
    expect(output.plays, isNot(contains(BeuiSounds.select)));
  });

  testWidgets('in right-to-left text a submenu opens to the left of its row', (
    tester,
  ) async {
    await tester.pumpWidget(
      beuiTestApp(
        Directionality(textDirection: TextDirection.rtl, child: _menu()),
      ),
    );
    await tester.tap(find.byKey(_trigger));
    await _settle(tester);
    await tester.tap(find.text('Share'));
    await _settle(tester);
    final row = tester.getRect(find.text('Share'));
    expect(_panelRect(tester, 'Copy link').right, lessThanOrEqualTo(row.left));
  });

  testWidgets('the submenu chevron mirrors in right-to-left text', (
    tester,
  ) async {
    await tester.pumpWidget(
      beuiTestApp(
        Directionality(textDirection: TextDirection.rtl, child: _menu()),
      ),
    );
    await tester.tap(find.byKey(_trigger));
    await _settle(tester);
    final chevron = find.byWidgetPredicate(
      (w) => w is Icon && w.icon == LucideIcons.chevron_right,
    );
    final flip = tester.widget<Transform>(
      find.ancestor(of: chevron, matching: find.byType(Transform)).first,
    );
    expect(flip.transform.storage[0], -1);
  });

  testWidgets('on a 360px screen the menu and its submenu stay on screen', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      beuiTestApp(_menu(), alignment: Alignment.centerRight),
    );
    await tester.tap(find.byKey(_trigger));
    await _settle(tester);
    await tester.tap(find.text('Share'));
    await _settle(tester);
    for (final text in ['Profile', 'Copy link']) {
      final rect = _panelRect(tester, text);
      expect(rect.left, greaterThanOrEqualTo(0), reason: text);
      expect(rect.right, lessThanOrEqualTo(360), reason: text);
    }
  });
}

/// Records every sound played, in place of the speaker.
class _RecordingSound extends BeuiSoundOutput {
  final plays = <BeuiSound>[];

  @override
  void play(BeuiSound sound, {required double volume, required double pitch}) {
    plays.add(sound);
  }
}
