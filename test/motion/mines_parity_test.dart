import 'dart:io';
import 'dart:math' show Random;

import 'package:beui/beui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// The board a seeded [Random] places, so tests know which tiles are mines.
Set<int> _minesFor(int seed) =>
    (MinesRound(size: 5, mineCount: 3)..start(Random(seed))).mines;

int _gemTile(Set<int> mines) => List<int>.generate(
  25,
  (tile) => tile,
).firstWhere((tile) => !mines.contains(tile));

/// The game's text is measured in Geist, as in the other Mines tests.
Future<void> _loadFonts() async {
  final loader = FontLoader('Geist');
  for (final weight in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
    loader.addFont(
      File(
        'example/assets/fonts/Geist-$weight.ttf',
      ).readAsBytes().then((bytes) => ByteData.view(bytes.buffer)),
    );
  }
  await loader.load();
}

Future<void> _pumpMines(WidgetTester tester, Widget game) async {
  tester.view.physicalSize = const Size(900, 1000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: ThemeData(fontFamily: 'Geist', extensions: [BeuiColors.light()]),
      home: Scaffold(body: Center(child: game)),
    ),
  );
}

/// Steps frames of 16ms, the way a real display delivers them.
Future<void> _step(WidgetTester tester, int milliseconds) async {
  for (var elapsed = 0; elapsed < milliseconds; elapsed += 16) {
    await tester.pump(const Duration(milliseconds: 16));
  }
}

/// Records every sound played, in place of the speaker.
class _RecordingSound extends BeuiSoundOutput {
  final plays = <(BeuiSound, double)>[];

  @override
  void play(BeuiSound sound, {required double volume, required double pitch}) {
    plays.add((sound, pitch));
  }
}

_RecordingSound _record() {
  final output = _RecordingSound();
  final previous = BeuiSoundOutput.instance;
  BeuiSoundOutput.instance = output;
  addTearDown(() => BeuiSoundOutput.instance = previous);
  return output;
}

void main() {
  setUpAll(_loadFonts);

  testWidgets('labels override built-in text and the round start is spoken', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await _pumpMines(
      tester,
      BeuiMines(
        random: Random(3),
        labels: const {'start': 'Begin', 'mineCount': 'Bombs'},
      ),
    );

    expect(find.text('Begin'), findsOneWidget);
    expect(
      find.bySemanticsLabel('Bombs. Current value: 3 mines'),
      findsOneWidget,
    );
    await tester.tap(find.text('Begin'));
    await tester.pump();

    // The announcer is a live region with text, not an empty box.
    expect(
      find.bySemanticsLabel('Round started with 3 mines.'),
      findsOneWidget,
    );
    semantics.dispose();
  });

  testWidgets('a seeded random places the same mines every round', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    final reveals = <BeuiMinesTile>[];
    await _pumpMines(
      tester,
      BeuiMines(
        random: Random(3),
        onReveal: (tile, result, multiplier) => reveals.add(result),
      ),
    );
    await tester.tap(find.text('Start'));
    await _step(tester, 800);

    final mine = _minesFor(3).first;
    await tester.tap(find.byKey(ValueKey('mines-tile-$mine')));
    await _step(tester, 800);

    expect(reveals.single, BeuiMinesTile.mine);
    expect(find.bySemanticsLabel('Mine. The round is over.'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('the readout and the cash-out button carry the live multiplier', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    final mines = _minesFor(3);
    await _pumpMines(tester, BeuiMines(random: Random(3)));
    await tester.tap(find.text('Start'));
    await _step(tester, 800);

    await tester.tap(find.byKey(ValueKey('mines-tile-${_gemTile(mines)}')));
    await _step(tester, 800);

    final cashOut = beuiFormatMinesMultiplier(beuiMinesMultiplier(25, 3, 1));
    final next = beuiFormatMinesMultiplier(beuiMinesMultiplier(25, 3, 2));
    expect(find.bySemanticsLabel('Cash out $cashOut'), findsOneWidget);
    expect(find.textContaining('next $next'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('a throwing reveal callback is reported and the round goes on', (
    tester,
  ) async {
    final reported = <Object>[];
    final previous = FlutterError.onError;
    FlutterError.onError = (details) => reported.add(details.exception);
    addTearDown(() => FlutterError.onError = previous);
    final semantics = tester.ensureSemantics();
    final mines = _minesFor(3);
    final gems = List<int>.generate(
      25,
      (tile) => tile,
    ).where((tile) => !mines.contains(tile)).take(2).toList();
    var calls = 0;
    await _pumpMines(
      tester,
      BeuiMines(
        random: Random(3),
        onReveal: (tile, result, multiplier) {
          calls++;
          throw StateError('consumer');
        },
      ),
    );
    await tester.tap(find.text('Start'));
    await _step(tester, 800);

    await tester.tap(find.byKey(ValueKey('mines-tile-${gems[0]}')));
    await _step(tester, 800);
    await tester.tap(find.byKey(ValueKey('mines-tile-${gems[1]}')));
    await _step(tester, 800);

    expect(calls, 2);
    expect(reported, hasLength(2));
    expect(
      find.bySemanticsLabel(
        'Gem. ${beuiFormatMinesMultiplier(beuiMinesMultiplier(25, 3, 2))}.',
      ),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
    semantics.dispose();
  });

  testWidgets('a reveal callback that unmounts the game ends without errors', (
    tester,
  ) async {
    final mines = _minesFor(3);
    var shown = true;
    await _pumpMines(
      tester,
      StatefulBuilder(
        builder: (context, setState) => shown
            ? BeuiMines(
                random: Random(3),
                onReveal: (tile, result, multiplier) =>
                    setState(() => shown = false),
              )
            : const SizedBox.shrink(),
      ),
    );
    await tester.tap(find.text('Start'));
    await _step(tester, 800);
    await tester.tap(find.byKey(ValueKey('mines-tile-${_gemTile(mines)}')));
    await _step(tester, 3000);

    expect(tester.takeException(), isNull);
  });

  testWidgets('a pick order number is set at 11px', (tester) async {
    final mines = _minesFor(3);
    await _pumpMines(tester, BeuiMines(random: Random(3)));
    await tester.tap(find.text('Start'));
    await _step(tester, 800);
    await tester.tap(find.byKey(ValueKey('mines-tile-${_gemTile(mines)}')));
    await _step(tester, 400);

    final order = tester.widget<Text>(
      find.descendant(
        of: find.byKey(ValueKey('mines-tile-${_gemTile(mines)}')),
        matching: find.text('1'),
      ),
    );
    expect(order.style?.fontSize, 11);
  });

  testWidgets('the monetary formats truncate and use a lowercase exponent', (
    tester,
  ) async {
    // Upstream game-parts.tsx: a 10,960x payout reads 10.9K, never 11K.
    expect(beuiFormatMinesMultiplier(10960), '10.9K×');
    expect(beuiFormatMinesMultiplier(5250000), '5.2M×');
    expect(beuiFormatMinesMultiplier(1.3e18), '1.3e18×');
  });

  testWidgets('the board fits a 360px phone in right-to-left', (tester) async {
    tester.view.physicalSize = const Size(360, 780);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final mines = _minesFor(3);
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(fontFamily: 'Geist', extensions: [BeuiColors.dark()]),
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            body: Padding(
              padding: const EdgeInsets.all(16),
              child: BeuiMines(random: Random(3)),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Start'));
    await _step(tester, 800);
    await tester.tap(find.byKey(ValueKey('mines-tile-${_gemTile(mines)}')));
    await _step(tester, 1200);

    expect(tester.takeException(), isNull);
  });

  testWidgets('the header spans the board, and the ticket tint its ticket', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await _pumpMines(tester, BeuiMines(random: Random(3)));
    expect(find.bySemanticsLabel('Mines'), findsOneWidget);
    final board = tester.getRect(find.byKey(const ValueKey('mines-board')));
    expect(
      tester.getRect(find.byType(BeuiAdaptiveStepper)).left,
      moreOrLessEquals(board.left, epsilon: 0.5),
    );
    expect(tester.getSize(find.byKey(const ValueKey('mines-sound'))).width, 40);

    await tester.tap(find.text('Start'));
    await _step(tester, 600);
    final mines = _minesFor(3);
    await tester.tap(
      find.bySemanticsLabel(
        'Row ${mines.first ~/ 5 + 1}, column ${mines.first % 5 + 1}, hidden',
      ),
    );
    await _step(tester, 2500);
    final heading = find.ancestor(
      of: find.text('MINE HIT'),
      matching: find.byType(ColoredBox),
    );
    expect(tester.getSize(heading.first).width, greaterThan(200));
    // The notches are cut from the ticket and add nothing outside it.
    final ticket = find.ancestor(
      of: find.text('MINE HIT'),
      matching: find.byType(ClipPath),
    );
    final clip = tester.widget<ClipPath>(ticket.first);
    final size = tester.getSize(ticket.first);
    final outline = clip.clipper!.getClip(size);
    expect(outline.getBounds(), Offset.zero & size);
    expect(outline.contains(const Offset(4, 104)), isFalse);
    semantics.dispose();
  });

  testWidgets('sound plays a gem, then the cash out, and nothing when off', (
    tester,
  ) async {
    final output = _record();
    final semantics = tester.ensureSemantics();
    for (final on in [true, false]) {
      output.plays.clear();
      await _pumpMines(
        tester,
        BeuiMines(key: ValueKey(on), random: Random(3), defaultSound: on),
      );
      await tester.tap(find.text('Start'));
      await _step(tester, 600);
      final gem = _gemTile(_minesFor(3));
      await tester.tap(
        find.bySemanticsLabel(
          'Row ${gem ~/ 5 + 1}, column ${gem % 5 + 1}, hidden',
        ),
      );
      await _step(tester, 600);
      expect(output.plays, hasLength(on ? 1 : 0));
      await tester.tap(find.textContaining('Cash out'));
      await _step(tester, 2500);
      expect(output.plays, hasLength(on ? 2 : 0));
    }
    semantics.dispose();
  });

  testWidgets('a cleared board pays out even if onReveal removed the game', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    var shown = true;
    var cashOuts = 0;
    // 24 mines on 25 tiles: the one gem clears the board.
    final mines = (MinesRound(size: 5, mineCount: 24)..start(Random(3))).mines;
    await _pumpMines(
      tester,
      StatefulBuilder(
        builder: (context, setState) => shown
            ? BeuiMines(
                defaultMines: 24,
                random: Random(3),
                onReveal: (_, _, _) => setState(() => shown = false),
                onCashOut: (_, _) => cashOuts++,
              )
            : const SizedBox(),
      ),
    );
    await tester.tap(find.text('Start'));
    await _step(tester, 600);
    final gem = _gemTile(mines);
    await tester.tap(
      find.bySemanticsLabel(
        'Row ${gem ~/ 5 + 1}, column ${gem % 5 + 1}, hidden',
      ),
    );
    await _step(tester, 600);
    expect(cashOuts, 1);
    expect(find.byType(BeuiMines), findsNothing);
    expect(tester.takeException(), isNull);
    semantics.dispose();
  });
}
