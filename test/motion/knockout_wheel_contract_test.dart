import 'dart:io';

import 'package:beui/beui.dart';
import 'package:beui/src/motion/knockout_wheel.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support.dart';

const _hub = 'Final · Alpha v Echo · 2–1';

/// Two rounds: a semi-final of two played matches and the final that they feed.
const _rounds = [
  BeuiBracketRound(
    name: 'Semi-finals',
    matches: [
      BeuiMatch(
        id: 's1',
        status: BeuiMatchStatus.finished,
        home: BeuiMatchSide(team: BeuiTeam(name: 'Alpha'), score: 1),
        away: BeuiMatchSide(team: BeuiTeam(name: 'Bravo'), score: 0),
        winner: BeuiMatchWinner.home,
      ),
      BeuiMatch(
        id: 's2',
        status: BeuiMatchStatus.finished,
        home: BeuiMatchSide(team: BeuiTeam(name: 'India'), score: 2),
        away: BeuiMatchSide(team: BeuiTeam(name: 'Echo'), score: 3),
        winner: BeuiMatchWinner.away,
      ),
    ],
  ),
  BeuiBracketRound(
    name: 'Final',
    matches: [
      BeuiMatch(
        id: 'f',
        status: BeuiMatchStatus.finished,
        home: BeuiMatchSide(team: BeuiTeam(name: 'Alpha'), score: 2),
        away: BeuiMatchSide(team: BeuiTeam(name: 'Echo'), score: 1),
        winner: BeuiMatchWinner.home,
      ),
    ],
  ),
];

/// The same draw, with one semi-final slot still unknown.
const _undecided = [
  BeuiBracketRound(
    name: 'Semi-finals',
    matches: [
      BeuiMatch(
        id: 's1',
        status: BeuiMatchStatus.upcoming,
        home: BeuiMatchSide(team: BeuiTeam(name: 'Alpha')),
        away: BeuiMatchSide(),
      ),
      BeuiMatch(
        id: 's2',
        status: BeuiMatchStatus.upcoming,
        home: BeuiMatchSide(),
        away: BeuiMatchSide(),
      ),
    ],
  ),
  BeuiBracketRound(
    name: 'Final',
    matches: [
      BeuiMatch(
        id: 'f',
        status: BeuiMatchStatus.upcoming,
        home: BeuiMatchSide(),
        away: BeuiMatchSide(),
      ),
    ],
  ),
];

Future<void> _pump(
  WidgetTester tester,
  List<BeuiBracketRound> rounds, {
  Map<String, String>? labels,
  double? width,
}) => tester.pumpWidget(
  beuiTestApp(
    BeuiKnockoutWheel(rounds: rounds, labels: labels),
    width: width,
  ),
);

/// Parks a mouse over [caption] and lets the caption fade in. The pointer stays
/// where it is: leaving the mark would unpin the caption, so the caller removes
/// it once it has looked.
Future<TestGesture> _hover(WidgetTester tester, String caption) async {
  final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
  await mouse.addPointer(location: Offset.zero);
  await mouse.moveTo(tester.getCenter(find.bySemanticsLabel(caption)));
  for (var t = 0; t < 300; t += 16) {
    await tester.pump(const Duration(milliseconds: 16));
  }
  return mouse;
}

void main() {
  test('the key set is the source knockoutWheelMessages', () {
    expect(beuiKnockoutWheelMessages.keys.toList(), [
      'label',
      'labelWithChampion',
      'tbd',
      'versus',
      'result',
      'resultPenalties',
      'caption',
    ]);
  });

  test('every key is read by the component source', () {
    final source = File('lib/src/motion/knockout_wheel.dart').readAsStringSync();
    final unused = [
      for (final key in beuiKnockoutWheelMessages.keys)
        if (!source.contains("'$key'")) key,
    ];
    expect(unused, isEmpty);
  });

  testWidgets('the wheel is named for the tournament until a champion is '
      'known, then for the champion', (tester) async {
    await _pump(tester, _undecided, labels: const {'label': 'Turnier'});
    await tester.pumpAndSettle();
    expect(
      find.semantics.byPredicate((node) => node.label == 'Turnier'),
      findsOneWidget,
    );

    await _pump(
      tester,
      _rounds,
      labels: const {'labelWithChampion': 'Turnier, Sieger {team}'},
    );
    await tester.pumpAndSettle();
    expect(
      find.semantics.byPredicate(
        (node) => node.label == 'Turnier, Sieger Alpha',
      ),
      findsOneWidget,
    );
  });

  testWidgets('captions and results are built from the default strings', (
    tester,
  ) async {
    await _pump(tester, _rounds);
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel(_hub), findsOneWidget);
    expect(
      find.bySemanticsLabel('Semi-finals · India v Echo · 2–3'),
      findsOneWidget,
    );
  });

  testWidgets('the caption template and TBD come from the labels', (
    tester,
  ) async {
    await _pump(
      tester,
      _undecided,
      labels: const {'tbd': 'offen', 'caption': '{match} ({round})'},
    );
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('offen'), findsWidgets);
    expect(find.bySemanticsLabel('Alpha v offen · 1–0'), findsNothing);
  });

  testWidgets('a new caption template rebuilds the captions in place', (
    tester,
  ) async {
    late StateSetter rebuild;
    var template = '{round} · {match}';
    await tester.pumpWidget(
      beuiTestApp(
        StatefulBuilder(
          builder: (context, setState) {
            rebuild = setState;
            return BeuiKnockoutWheel(
              rounds: _rounds,
              labels: {'caption': template},
            );
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel(_hub), findsOneWidget);

    rebuild(() => template = '{match} ({round})');
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Alpha v Echo · 2–1 (Final)'), findsOneWidget);
    expect(find.bySemanticsLabel(_hub), findsNothing);
  });

  testWidgets('a caption sits in a 16px bubble with 12px side padding', (
    tester,
  ) async {
    await _pump(tester, _rounds);
    await tester.pumpAndSettle();
    final mouse = await _hover(tester, _hub);
    await tester.pumpAndSettle();
    final text = find.text(_hub);
    expect(text, findsOneWidget);
    final bubble = tester.widget<DecoratedBox>(
      find.ancestor(
        of: text,
        matching: find.byWidgetPredicate(
          (w) =>
              w is DecoratedBox &&
              w.decoration is BoxDecoration &&
              (w.decoration as BoxDecoration).borderRadius ==
                  BorderRadius.circular(16),
        ),
      ),
    );
    expect(bubble, isNotNull);
    final padding = tester.widget<Padding>(
      find.ancestor(of: text, matching: find.byType(Padding)).first,
    );
    expect(
      padding.padding,
      const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
    );
    await mouse.removePointer();
  });

  testWidgets('initials are medium weight', (tester) async {
    await _pump(tester, _rounds);
    await tester.pumpAndSettle();
    final initials = tester.widget<Text>(find.text('A').first);
    expect(initials.style?.fontWeight, FontWeight.w500);
  });

  testWidgets('at text scale 2 in a 360px column nothing overflows', (
    tester,
  ) async {
    await tester.pumpWidget(
      beuiTestApp(
        Builder(
          builder: (context) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: const TextScaler.linear(2),
            ),
            child: const BeuiKnockoutWheel(rounds: _rounds),
          ),
        ),
        width: 360,
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('right to left, a hover still captions the mark', (tester) async {
    await tester.pumpWidget(
      beuiTestApp(
        const Directionality(
          textDirection: TextDirection.rtl,
          child: BeuiKnockoutWheel(rounds: _rounds),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final mouse = await _hover(tester, _hub);
    await tester.pumpAndSettle();
    expect(find.text(_hub), findsOneWidget);
    await mouse.removePointer();
  });

  testWidgets('disposing while a mark is still entering throws nothing', (
    tester,
  ) async {
    await _pump(tester, _rounds);
    await tester.pump(const Duration(milliseconds: 60));
    await tester.pumpWidget(const SizedBox());
    for (var t = 0; t < 400; t += 16) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(tester.takeException(), isNull);
  });
}
