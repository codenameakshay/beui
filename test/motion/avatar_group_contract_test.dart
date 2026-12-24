// Contract for the source's avatar-group changes: translated strings with the
// source's namespace, the number formatter for +N, the muted overflow button,
// and the 11px small size.
import 'package:beui/beui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support.dart';

const _members = [
  BeuiAvatarGroupMember(id: 'maya', name: 'Maya Chen'),
  BeuiAvatarGroupMember(id: 'leo', name: 'Leo Hart'),
  BeuiAvatarGroupMember(id: 'ines', name: 'Ines Duarte'),
  BeuiAvatarGroupMember(id: 'sam', name: 'Sam Okafor'),
  BeuiAvatarGroupMember(id: 'noah', name: 'Noah Berg'),
  BeuiAvatarGroupMember(id: 'aria', name: 'Aria Patel'),
  BeuiAvatarGroupMember(id: 'zoe', name: 'Zoe Laurent'),
  BeuiAvatarGroupMember(id: 'kai', name: 'Kai Moreno'),
];

void main() {
  test('English messages are the source strings, with every key', () {
    expect(beuiAvatarGroupMessages, {
      'label': 'Members',
      'showFewer': 'Show fewer members',
      'showMore': 'Show {count} more members',
    });
  });

  test('small avatars use the source 11px initials', () {
    expect(BeuiAvatarSize.sm.fontSize, 11);
  });

  testWidgets('per-instance labels translate every string', (tester) async {
    await tester.pumpWidget(
      beuiTestApp(
        const BeuiAvatarGroup(
          members: _members,
          labels: {'label': 'Equipo', 'showMore': 'Mostrar {count} más'},
        ),
      ),
    );
    expect(find.bySemanticsLabel('Equipo'), findsOneWidget);
    expect(find.bySemanticsLabel('Mostrar 4 más'), findsOneWidget);

    await tester.tap(find.text('+4'));
    await tester.pump();
    expect(find.bySemanticsLabel('Show fewer members'), findsOneWidget);
  });

  testWidgets('the label parameter still wins over translated labels', (
    tester,
  ) async {
    await tester.pumpWidget(
      beuiTestApp(
        const BeuiAvatarGroup(
          members: _members,
          label: 'Crew',
          labels: {'label': 'Equipo'},
        ),
      ),
    );
    expect(find.bySemanticsLabel('Crew'), findsOneWidget);
    expect(find.bySemanticsLabel('Equipo'), findsNothing);
  });

  testWidgets('app-wide messages and the locale formatter apply to +N', (
    tester,
  ) async {
    await tester.pumpWidget(
      beuiTestApp(
        BeuiLocaleProvider(
          formatNumber: (value) => '<$value>',
          messages: const {
            'avatarGroup': {'showMore': 'Mostrar {count} más'},
          },
          child: const BeuiAvatarGroup(members: _members),
        ),
      ),
    );
    expect(find.bySemanticsLabel('Members'), findsOneWidget);
    expect(find.bySemanticsLabel('Mostrar <4> más'), findsOneWidget);
    expect(find.text('+<4>'), findsOneWidget);
  });

  testWidgets('overflow button is a muted surface with foreground text', (
    tester,
  ) async {
    await tester.pumpWidget(
      beuiTestApp(const BeuiAvatarGroup(members: _members, max: 4)),
    );
    final colors = BeuiColors.resolve(tester.element(find.text('+4')));
    expect(
      tester.widget<Text>(find.text('+4')).style!.color,
      colors.foreground,
    );
    final surfaces = tester
        .widgetList<Material>(
          find.ancestor(of: find.text('+4'), matching: find.byType(Material)),
        )
        .map((m) => m.color);
    expect(surfaces, contains(colors.muted));
    expect(surfaces, isNot(contains(colors.foreground)));
  });

  testWidgets('a pointer press on the +N button expands the group', (
    tester,
  ) async {
    final changes = <bool>[];
    await tester.pumpWidget(
      beuiTestApp(
        BeuiAvatarGroup(
          members: _members,
          max: 4,
          onExpandedChange: changes.add,
        ),
      ),
    );
    await tester.tap(find.text('+4'));
    await tester.pump();
    expect(changes, [true]);
    expect(find.bySemanticsLabel('Show fewer members'), findsOneWidget);
  });

  testWidgets('the ring sits outside the circle, clear of a photo', (
    tester,
  ) async {
    await tester.pumpWidget(
      beuiTestApp(const BeuiAvatarGroup(members: _members, max: 4)),
    );
    final disc = tester.widget<DecoratedBox>(
      find
          .descendant(
            of: find.byType(BeuiAvatar).first,
            matching: find.byType(DecoratedBox),
          )
          .first,
    );
    final border = (disc.decoration as BoxDecoration).border! as Border;
    expect(border.top.strokeAlign, BorderSide.strokeAlignOutside);
    expect(border.top.width, 2);
  });

  testWidgets('the focus ring shows as Tab lands and goes on any press', (
    tester,
  ) async {
    await tester.pumpWidget(
      beuiTestApp(const BeuiAvatarGroup(members: _members, max: 4)),
    );
    final colors = BeuiColors.resolve(tester.element(find.text('+4')));
    Color ring() => tester
        .widgetList<Material>(
          find.ancestor(of: find.text('+4'), matching: find.byType(Material)),
        )
        .map((m) => m.shape)
        .whereType<CircleBorder>()
        .single
        .side
        .color;
    expect(ring(), colors.background);
    // The key goes down on whatever had focus before the group.
    await tester.sendKeyDownEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    expect(ring(), colors.focusRing);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.tab);
    await tester.tapAt(const Offset(5, 5));
    await tester.pump();
    expect(ring(), colors.background);
  });
}
