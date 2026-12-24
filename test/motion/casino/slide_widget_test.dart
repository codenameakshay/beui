// BeuiSlideGame as a widget: the live readouts, the announcements, the keyboard
// path, reduced motion, TickerMode, disposal and callbacks that throw.
import 'dart:async';
import 'dart:math' as math;

import 'package:beui/src/motion/button/base.dart';
import 'package:beui/src/motion/casino/_game_widgets.dart';
import 'package:beui/src/motion/casino/slide_game.dart';
import 'package:beui/src/motion/select.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'casino_test_support.dart';

/// Live regions that reach the semantics tree, with their labels.
List<String> _spoken() => find.semantics
    .byPredicate((node) => node.flagsCollection.isLiveRegion)
    .evaluate()
    .map((node) => node.label)
    .toList();

/// The focus node of the Start button, the last button in the game.
FocusNode _startFocus(WidgetTester tester) => tester
    .widget<BeuiButton>(find.byKey(const ValueKey('slideStart')))
    .focusNode!;

/// Whether the keyboard focus is on the control with [key].
bool _focusOnKey(String key) {
  var found = false;
  FocusManager.instance.primaryFocus?.context?.visitAncestorElements((element) {
    found = element.widget.key == ValueKey(key);
    return !found;
  });
  return found;
}

/// Plays a round by tapping Start and runs its frames until it settles.
Future<void> _playAndSettle(WidgetTester tester) async {
  await tester.tap(find.byKey(const ValueKey('slideStart')));
  await casinoRunFrames(tester, 200);
  await casinoRunFrames(tester, 5000);
}

void main() {
  testWidgets(
    'the ready state shows the idle line, the chance and the profit',
    (tester) async {
      await tester.pumpWidget(casinoTestHost(const BeuiSlideGame()));
      expect(find.text('Slide'), findsOneWidget);
      expect(find.text('49.50%'), findsOneWidget);
      expect(find.text('\$1.00'), findsOneWidget);
      expect(
        find.text('49.50% CHANCE OF 2× · MARKED CARDS WIN'),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'a win: the readout, the button and the announcement all say so',
    (tester) async {
      final handle = tester.ensureSemantics();
      // The draw waits on a completer, so the round is seen while it starts.
      final draw = Completer<double>();
      await tester.pumpWidget(
        casinoTestHost(BeuiSlideGame(getResult: () => draw.future)),
      );
      await tester.tap(find.byKey(const ValueKey('slideStart')));
      await tester.pump();
      expect(find.text('STARTING'), findsOneWidget);
      expect(find.text('Starting…'), findsOneWidget);

      draw.complete(3);
      await casinoRunFrames(tester, 300);
      expect(find.text('SLIDING · NEEDS 2×'), findsOneWidget);
      expect(find.text('Sliding…'), findsOneWidget);

      await casinoRunFrames(tester, 5000);
      expect(find.text('WON · BEAT 2×'), findsOneWidget);
      expect(find.text('Slide again'), findsOneWidget);
      expect(_spoken(), ['Landed on 3.00×. Win, target 2×.']);
      handle.dispose();
    },
  );

  testWidgets('a loss says it missed, and announces once', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      casinoTestHost(BeuiSlideGame(getResult: () => 1.5)),
    );
    await _playAndSettle(tester);
    expect(find.text('MISSED · NEEDED 2×'), findsOneWidget);
    expect(_spoken(), ['Landed on 1.50×. Loss, target 2×.']);
    handle.dispose();
  });

  testWidgets(
    'the Start button, the eyebrow and the profit follow a bet change',
    (tester) async {
      await tester.pumpWidget(casinoTestHost(const BeuiSlideGame()));
      await tester.tap(find.byKey(const ValueKey('slideHalve')));
      await tester.pump();
      expect(find.text('0.50'), findsOneWidget);
      expect(find.text('\$0.50'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('slideDouble')));
      await tester.pump();
      expect(find.text('1.00'), findsOneWidget);
      expect(find.text('\$1.00'), findsOneWidget);
    },
  );

  testWidgets('an empty bet reads Enter a bet and cannot start', (
    tester,
  ) async {
    var draws = 0;
    await tester.pumpWidget(
      casinoTestHost(
        BeuiSlideGame(
          defaultBet: 0,
          getResult: () {
            draws++;
            return 3;
          },
        ),
      ),
    );
    expect(find.text('Enter a bet'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('slideStart')));
    await casinoRunFrames(tester, 100);
    expect(draws, 0);
  });

  testWidgets('a controlled target and bet drive the stats', (tester) async {
    await tester.pumpWidget(
      casinoTestHost(const BeuiSlideGame(target: 3, bet: 10)),
    );
    expect(find.text('33.00%'), findsOneWidget);
    expect(find.text('\$20.00'), findsOneWidget);
  });

  testWidgets(
    'keyboard alone: bet, target, Start, then a repeat that starts nothing',
    (tester) async {
      final targets = <double>[];
      var draws = 0;
      final random = math.Random(2);
      await tester.pumpWidget(
        casinoTestHost(
          BeuiSlideGame(
            random: random,
            onTargetChange: targets.add,
            getResult: () {
              draws++;
              return 3;
            },
          ),
        ),
      );
      final start = _startFocus(tester);

      // Halve the bet from the keyboard: Tab to ½, Enter.
      await casinoTabUntil(tester, () => _focusOnKey('slideHalve'));
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(find.text('0.50'), findsOneWidget);

      // Pick target 3× from the menu: Tab to the select, Enter opens it, Down,
      // Enter chooses.
      await casinoTabUntil(
        tester,
        () =>
            FocusManager.instance.primaryFocus?.context
                ?.findAncestorWidgetOfExactType<BeuiSelect>() !=
            null,
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      // The open menu takes focus after a frame; let it land first.
      await casinoRunFrames(tester, 400);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await casinoRunFrames(tester, 100);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await casinoRunFrames(tester, 400);
      expect(targets, isNotEmpty);
      expect(targets.last, 3);
      expect(find.text('33.00%'), findsOneWidget);

      // Start: Tab until the Start button has focus, then Enter.
      await casinoTabUntil(tester, () => start.hasPrimaryFocus);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await casinoRunFrames(tester, 200);
      expect(draws, 1);
      expect(find.text('SLIDING · NEEDS 3×'), findsOneWidget);
      // Focus stays on Start while the round runs.
      expect(start.hasPrimaryFocus, isTrue);

      await casinoRunFrames(tester, 5000);
      expect(find.text('WON · BEAT 3×'), findsOneWidget);
      expect(start.hasPrimaryFocus, isTrue);

      // A held Enter repeats presses; the repeat must not start a round.
      await casinoPassGuard(tester);
      await tester.sendKeyRepeatEvent(LogicalKeyboardKey.enter);
      await casinoRunFrames(tester, 100);
      expect(draws, 1);

      // A fresh press after the guard starts the next round.
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await casinoRunFrames(tester, 200);
      expect(draws, 2);
    },
  );

  testWidgets('reduced motion lands the reel at once', (tester) async {
    await tester.pumpWidget(
      casinoTestHost(
        BeuiSlideGame(getResult: () => 3),
        disableAnimations: true,
      ),
    );
    await tester.tap(find.byKey(const ValueKey('slideStart')));
    await tester.pump();
    await tester.pump();
    expect(find.text('WON · BEAT 2×'), findsOneWidget);
  });

  testWidgets(
    'TickerMode off freezes the reel; turning it on finishes the round',
    (tester) async {
      Widget game(bool enabled) => TickerMode(
        enabled: enabled,
        child: BeuiSlideGame(getResult: () => 3),
      );
      await tester.pumpWidget(casinoTestHost(game(false)));
      await tester.tap(find.byKey(const ValueKey('slideStart')));
      await casinoRunFrames(tester, 2000);
      expect(find.text('SLIDING · NEEDS 2×'), findsOneWidget);

      await tester.pumpWidget(casinoTestHost(game(true)));
      await casinoRunFrames(tester, 5000);
      expect(find.text('WON · BEAT 2×'), findsOneWidget);
    },
  );

  testWidgets('the frame loop stops once the round has settled', (
    tester,
  ) async {
    await tester.pumpWidget(casinoTestHost(BeuiSlideGame(getResult: () => 3)));
    await _playAndSettle(tester);
    await tester.pump(const Duration(seconds: 1));
    expect(SchedulerBinding.instance.transientCallbackCount, 0);
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('disposing mid animation is clean', (tester) async {
    await tester.pumpWidget(casinoTestHost(BeuiSlideGame(getResult: () => 3)));
    await tester.tap(find.byKey(const ValueKey('slideStart')));
    await casinoRunFrames(tester, 800);
    await tester.pumpWidget(casinoTestHost(const SizedBox()));
    await casinoRunFrames(tester, 200);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a throwing onResult is reported and the game carries on', (
    tester,
  ) async {
    final reported = <FlutterErrorDetails>[];
    final previous = FlutterError.onError;
    FlutterError.onError = reported.add;
    addTearDown(() => FlutterError.onError = previous);

    var draws = 0;
    await tester.pumpWidget(
      casinoTestHost(
        BeuiSlideGame(
          getResult: () {
            draws++;
            return 3;
          },
          onResult: (result, target, bet) => throw StateError('callback'),
        ),
      ),
    );
    await _playAndSettle(tester);
    expect(reported, hasLength(1));
    expect(find.text('WON · BEAT 2×'), findsOneWidget);

    await casinoPassGuard(tester);
    await tester.tap(find.byKey(const ValueKey('slideStart')));
    await casinoRunFrames(tester, 200);
    expect(draws, 2);
  });

  testWidgets('onResult may unmount the game without an error', (tester) async {
    var mounted = true;
    await tester.pumpWidget(
      casinoTestHost(
        StatefulBuilder(
          builder: (context, setState) {
            if (!mounted) return const SizedBox();
            return BeuiSlideGame(
              getResult: () => 3,
              onResult: (_, _, _) => setState(() => mounted = false),
            );
          },
        ),
      ),
    );
    await _playAndSettle(tester);
    expect(tester.takeException(), isNull);
    expect(find.byType(BeuiSlideGame), findsNothing);
  });

  testWidgets('a failed draw cancels the round and says so', (tester) async {
    await tester.pumpWidget(
      casinoTestHost(
        BeuiSlideGame(getResult: () => Future<double>.error('down')),
      ),
    );
    await tester.tap(find.byKey(const ValueKey('slideStart')));
    await tester.pump();
    await tester.pump();
    expect(find.text('Slide'), findsOneWidget);
    expect(_spoken(), ["Couldn't start the round. Try again."]);
  });

  testWidgets('lays out at 360px and 640px in both themes', (tester) async {
    for (final brightness in Brightness.values) {
      for (final width in [360.0, 640.0]) {
        await tester.pumpWidget(
          casinoTestHost(
            BeuiSlideGame(getResult: () => 3),
            brightness: brightness,
            width: width,
          ),
        );
        await _playAndSettle(tester);
        expect(tester.takeException(), isNull, reason: '$width $brightness');
      }
    }
  });

  testWidgets('a screen reader can work the bet keys and hears every field', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(casinoTestHost(const BeuiSlideGame()));

    final halve = find.semantics.byLabel('Halve bet');
    expect(halve, findsOne);
    tester.semantics.tap(halve);
    await tester.pump();
    expect(find.text('0.50'), findsOneWidget);

    expect(find.semantics.byLabel('Target 2×'), findsOne);
    expect(find.semantics.byLabel(RegExp(r'Win chance\s+49\.50%')), findsOne);
    expect(
      find.semantics.byLabel(RegExp(r'Profit on win\s+\$0\.50')),
      findsOne,
    );
    handle.dispose();
  });

  testWidgets('the same outcome twice in a row is announced twice', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    var fail = true;
    final draw = Completer<double>();
    await tester.pumpWidget(
      casinoTestHost(
        BeuiSlideGame(
          getResult: () => fail ? Future<double>.error('down') : draw.future,
        ),
      ),
    );
    await tester.tap(find.byKey(const ValueKey('slideStart')));
    await casinoRunFrames(tester, 100);
    expect(_spoken(), ["Couldn't start the round. Try again."]);
    fail = false;
    await tester.tap(find.byKey(const ValueKey('slideStart')));
    await casinoRunFrames(tester, 100);
    expect(_spoken().where((line) => line.isNotEmpty), isEmpty);
    handle.dispose();
  });

  testWidgets('a controlled bet the owner refuses is put back', (tester) async {
    await tester.pumpWidget(casinoTestHost(const BeuiSlideGame(bet: 5)));
    await tester.enterText(find.byType(TextField), '80');
    await tester.pump();
    await tester.pump();
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      '5',
    );
  });

  testWidgets('the card hugs its height, and the reel fills beside controls', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(900, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(casinoTestHost(const BeuiSlideGame(), width: 700));
    expect(tester.takeException(), isNull);
    final card = tester.getRect(find.byType(BeuiSlideGame));
    expect(card.height, lessThan(400));
    // The Start button and the status line both end at the card's padding: the
    // reel has taken up the difference.
    final start = tester.getRect(find.byKey(const ValueKey('slideStart')));
    final status = tester.getRect(find.byType(BeuiCasinoEyebrow));
    expect(start.bottom, moreOrLessEquals(card.bottom - 12, epsilon: 1));
    expect(status.center.dy, moreOrLessEquals(card.bottom - 28, epsilon: 1));
  });
}
