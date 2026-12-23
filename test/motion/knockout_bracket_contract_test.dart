import 'dart:io';

import 'package:beui/beui.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support.dart';

const _names = ['Round of 8', 'Quarter-finals', 'Semi-finals', 'Final'];

/// A draw of [names] rounds, each half the size of the one before, all TBD.
List<BeuiBracketRound> _draw(List<String> names) => [
  for (var r = 0; r < names.length; r++)
    BeuiBracketRound(
      name: names[r],
      matches: [
        for (var k = 0; k < 1 << (names.length - 1 - r); k++)
          BeuiMatch(
            id: 'r$r-$k',
            status: BeuiMatchStatus.upcoming,
            home: const BeuiMatchSide(),
            away: const BeuiMatchSide(),
          ),
      ],
    ),
];

/// Three rounds where the first one covers every case the labels must speak:
/// a win, a fixture still to be played with a schedule, and a shootout.
List<BeuiBracketRound> _sample() => [
  BeuiBracketRound(
    name: 'Quarter-finals',
    matches: [
      const BeuiMatch(
        id: 'q1',
        status: BeuiMatchStatus.finished,
        home: BeuiMatchSide(team: BeuiTeam(name: 'Alpha'), score: 2),
        away: BeuiMatchSide(team: BeuiTeam(name: 'Bravo'), score: 1),
        winner: BeuiMatchWinner.home,
      ),
      const BeuiMatch(
        id: 'q2',
        status: BeuiMatchStatus.upcoming,
        date: 'Wed 1 Jul',
        time: '4:00 am',
        home: BeuiMatchSide(),
        away: BeuiMatchSide(),
      ),
      const BeuiMatch(
        id: 'q3',
        status: BeuiMatchStatus.finished,
        home: BeuiMatchSide(
          team: BeuiTeam(name: 'Charlie'),
          score: 1,
          penalties: 3,
        ),
        away: BeuiMatchSide(
          team: BeuiTeam(name: 'Delta'),
          score: 1,
          penalties: 4,
        ),
        winner: BeuiMatchWinner.away,
      ),
      const BeuiMatch(
        id: 'q4',
        status: BeuiMatchStatus.upcoming,
        home: BeuiMatchSide(),
        away: BeuiMatchSide(),
      ),
    ],
  ),
  ..._draw(const ['Semi-finals', 'Final']),
];

/// A bracket in a vertical scroll view, as an app would host it: its first
/// round is taller than a test surface, and it must not overflow the test.
Widget _bracket({
  required List<BeuiBracketRound> rounds,
  Map<String, String>? labels,
  BeuiMatch? thirdPlace,
  String? thirdPlaceLabel,
  int initialRound = 0,
  ValueChanged<int>? onRoundChanged,
}) => SingleChildScrollView(
  child: BeuiKnockoutBracket(
    rounds: rounds,
    initialRound: initialRound,
    labels: labels,
    thirdPlace: thirdPlace,
    thirdPlaceLabel: thirdPlaceLabel,
    onRoundChanged: onRoundChanged,
  ),
);

/// Live regions that really reach the semantics tree, with their labels.
List<String> _spoken() => find.semantics
    .byPredicate((node) => node.flagsCollection.isLiveRegion)
    .evaluate()
    .map((node) => node.label)
    .toList();

/// The widget that declares [name] as its accessible label. A card's node is
/// not reachable through `find.semantics` in this layout, so the declared
/// label is what is checked.
Finder _named(String name) =>
    find.byWidgetPredicate((w) => w is Semantics && w.properties.label == name);

/// Pumps [app] on a surface wide enough for three columns (about 850px) plus
/// the chevrons at either edge, so every control is on screen to be tapped.
Future<void> _pumpApp(WidgetTester tester, Widget app) async {
  tester.view.physicalSize = const Size(1000, 1400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(app);
}

/// The name of the nearest labelled semantics above [context].
String? _nameAbove(BuildContext? context) {
  String? name;
  context?.visitAncestorElements((element) {
    final widget = element.widget;
    if (widget is Semantics && widget.properties.label != null) {
      name = widget.properties.label;
      return false;
    }
    return true;
  });
  return name;
}

/// Tabs until the focused control is the one named [label].
Future<void> _tabTo(WidgetTester tester, String label) async {
  for (var i = 0; i < 25; i++) {
    if (_nameAbove(FocusManager.instance.primaryFocus?.context) == label) {
      return;
    }
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
  }
  fail('Tab never reached "$label"');
}

void main() {
  test('the key set is the source knockoutBracketMessages', () {
    expect(beuiKnockoutBracketMessages.keys.toList(), [
      'label',
      'previousRound',
      'nextRound',
      'showing',
      'thirdPlace',
      'tbd',
      'fullTime',
      'fullTimePenalties',
      'sideScore',
      'sideScorePenalties',
      'matchResult',
      'matchVersus',
      'winner',
    ]);
  });

  test('every key is read by the component source', () {
    final source = File(
      'lib/src/motion/knockout_bracket.dart',
    ).readAsStringSync();
    final unused = [
      for (final key in beuiKnockoutBracketMessages.keys)
        if (!source.contains("'$key'")) key,
    ];
    expect(unused, isEmpty);
  });

  testWidgets('the section, the cards and the badges speak the messages', (
    tester,
  ) async {
    await _pumpApp(tester, beuiTestApp(_bracket(rounds: _sample())));
    await tester.pumpAndSettle();
    expect(
      find.semantics.byPredicate((n) => n.label == 'Tournament bracket'),
      findsOneWidget,
    );
    expect(
      _named('Quarter-finals: Alpha 2, Bravo 1, Alpha won'),
      findsOneWidget,
    );
    expect(
      _named('Quarter-finals: TBD versus TBD, Wed 1 Jul, 4:00 am'),
      findsOneWidget,
    );
    expect(
      _named(
        'Quarter-finals: Charlie 1 (3 on penalties), Delta 1 (4 on penalties), '
        'Delta won',
      ),
      findsOneWidget,
    );
    expect(find.text('FT'), findsOneWidget);
    expect(find.text('FT (P)'), findsOneWidget);
  });

  testWidgets('labels replace the strings, and beat the app provider', (
    tester,
  ) async {
    await _pumpApp(
      tester,
      BeuiLocaleProvider(
        messages: const {
          'knockoutBracket': {'fullTime': 'Provider', 'tbd': 'Provider TBD'},
        },
        child: beuiTestApp(
          _bracket(
            rounds: _sample(),
            labels: const {
              'fullTime': 'Endstand',
              'previousRound': 'Zurück',
              'nextRound': 'Weiter',
              'winner': '{team} gewinnt',
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Endstand'), findsOneWidget);
    expect(find.text('Provider'), findsNothing);
    expect(find.text('Provider TBD'), findsWidgets);
    expect(
      _named('Quarter-finals: Alpha 2, Bravo 1, Alpha gewinnt'),
      findsOneWidget,
    );
  });

  testWidgets('the third place heading comes from the app provider unless a '
      'label is passed', (tester) async {
    const thirdPlace = BeuiMatch(
      id: 'third',
      status: BeuiMatchStatus.upcoming,
      home: BeuiMatchSide(),
      away: BeuiMatchSide(),
    );
    await _pumpApp(
      tester,
      BeuiLocaleProvider(
        messages: const {
          'knockoutBracket': {'thirdPlace': 'Spiel um Platz 3'},
        },
        child: beuiTestApp(_bracket(rounds: _sample(), thirdPlace: thirdPlace)),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Spiel um Platz 3'), findsOneWidget);

    await _pumpApp(
      tester,
      beuiTestApp(_bracket(rounds: _sample(), thirdPlace: thirdPlace)),
    );
    await tester.pumpAndSettle();
    expect(find.text('Third place play-off'), findsOneWidget);

    await _pumpApp(
      tester,
      beuiTestApp(
        _bracket(
          rounds: _sample(),
          thirdPlace: thirdPlace,
          thirdPlaceLabel: 'Bronze match',
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Bronze match'), findsOneWidget);
  });

  testWidgets('the page status is announced each time the page changes', (
    tester,
  ) async {
    await _pumpApp(tester, beuiTestApp(_bracket(rounds: _draw(_names))));
    await tester.pumpAndSettle();
    expect(
      _spoken(),
      contains('Showing Round of 8, Quarter-finals, and Semi-finals'),
    );

    await tester.tap(find.bySemanticsLabel('Next round'));
    await tester.pumpAndSettle();
    expect(
      _spoken(),
      contains('Showing Quarter-finals, Semi-finals, and Final'),
    );

    await tester.tap(find.bySemanticsLabel('Next round'));
    await tester.pumpAndSettle();
    expect(_spoken(), contains('Showing Semi-finals and Final'));
  });

  testWidgets('paging with the pointer reaches both ends and stops there', (
    tester,
  ) async {
    final reported = <int>[];
    await _pumpApp(
      tester,
      beuiTestApp(
        _bracket(
          rounds: _draw(_names),
          initialRound: 1,
          onRoundChanged: reported.add,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Previous round'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('Previous round'));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Previous round'), findsNothing);
    expect(
      _spoken(),
      contains('Showing Round of 8, Quarter-finals, and Semi-finals'),
    );

    await tester.tap(find.bySemanticsLabel('Next round'));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Next round'));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Next round'), findsNothing);
    expect(reported, [0, 1, 2]);
  });

  testWidgets('paging with the keyboard alone moves the page', (tester) async {
    await _pumpApp(tester, beuiTestApp(_bracket(rounds: _draw(_names))));
    await tester.pumpAndSettle();
    await _tabTo(tester, 'Next round');
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(
      _spoken(),
      contains('Showing Quarter-finals, Semi-finals, and Final'),
    );
  });

  testWidgets('hovering a chevron shows its round tooltip', (tester) async {
    await _pumpApp(tester, beuiTestApp(_bracket(rounds: _draw(_names))));
    await tester.pumpAndSettle();
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    await mouse.moveTo(tester.getCenter(find.bySemanticsLabel('Next round')));
    for (var t = 0; t < 400; t += 16) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(find.text('Next round'), findsOneWidget);
    await mouse.removePointer();
  });

  testWidgets(
    'a shrinking draw holds the page inside the rounds that are left',
    (tester) async {
      late StateSetter rebuild;
      var rounds = _draw(_names);
      await _pumpApp(
        tester,
        beuiTestApp(
          StatefulBuilder(
            builder: (context, setState) {
              rebuild = setState;
              return _bracket(rounds: rounds, initialRound: 2);
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Round of 8'), findsOneWidget);

      rebuild(() => rounds = _draw(const ['Semi-finals', 'Final']));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Round of 8'), findsNothing);
      expect(_spoken(), contains('Showing Semi-finals and Final'));
      expect(find.text('Final'), findsOneWidget);
    },
  );

  testWidgets('an empty draw renders nothing and throws nothing', (
    tester,
  ) async {
    await _pumpApp(tester, beuiTestApp(_bracket(rounds: const [])));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.bySemanticsLabel('Next round'), findsNothing);
  });

  testWidgets('a team with no artwork shows 11px medium initials', (
    tester,
  ) async {
    await _pumpApp(tester, beuiTestApp(_bracket(rounds: _sample())));
    await tester.pumpAndSettle();
    // One word gives one initial: "Alpha" is "A".
    final initials = tester.widget<Text>(find.text('A'));
    expect(initials.style?.fontSize, 11);
    expect(initials.style?.fontWeight, FontWeight.w500);
  });

  testWidgets('disposing while a page is still moving throws nothing', (
    tester,
  ) async {
    await _pumpApp(tester, beuiTestApp(_bracket(rounds: _draw(_names))));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Next round'));
    await tester.pump(const Duration(milliseconds: 50));
    await _pumpApp(tester, const SizedBox());
    await tester.pump(const Duration(milliseconds: 400));
    expect(tester.takeException(), isNull);
  });

  testWidgets('at text scale 2 in a 360px column nothing overflows', (
    tester,
  ) async {
    await _pumpApp(
      tester,
      beuiTestApp(
        Builder(
          builder: (context) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: const TextScaler.linear(2)),
            child: _bracket(rounds: _sample()),
          ),
        ),
        width: 360,
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    // The bracket grows with the text: cards, lines and all.
    final name = tester.renderObject<RenderBox>(find.text('Quarter-finals'));
    expect(
      name.localToGlobal(const Offset(0, 10)).dy -
          name.localToGlobal(Offset.zero).dy,
      moreOrLessEquals(20),
    );
  });

  testWidgets('right to left, paging still works', (tester) async {
    await _pumpApp(
      tester,
      beuiTestApp(
        Directionality(
          textDirection: TextDirection.rtl,
          child: _bracket(rounds: _draw(_names)),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Next round'));
    await tester.pumpAndSettle();
    expect(
      _spoken(),
      contains('Showing Quarter-finals, Semi-finals, and Final'),
    );
  });
}
