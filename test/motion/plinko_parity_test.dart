import 'dart:math' as math;

import 'package:beui/beui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _app(Widget child) => MaterialApp(
  theme: ThemeData(extensions: [BeuiColors.dark()]),
  home: Scaffold(
    body: SingleChildScrollView(child: Center(child: child)),
  ),
);

/// Steps frames of 16ms until [done] holds or [maxMilliseconds] pass.
Future<void> _stepUntil(
  WidgetTester tester,
  bool Function() done,
  int maxMilliseconds,
) async {
  for (var elapsed = 0; elapsed < maxMilliseconds && !done(); elapsed += 16) {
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
  testWidgets('labels override the drop button and the board name', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(
      _app(
        const BeuiPlinko(
          rows: 4,
          labels: {'drop': 'Throw ball', 'board': 'Pachinko'},
        ),
      ),
    );

    expect(find.text('Throw ball'), findsOneWidget);
    expect(find.bySemanticsLabel('Pachinko'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('a seeded random sets the slot every ball lands in', (
    tester,
  ) async {
    const rows = 4;
    final rng = math.Random(5);
    final expected = List<bool>.generate(
      rows,
      (_) => rng.nextBool(),
    ).where((right) => right).length;
    final landings = <int>[];
    await tester.pumpWidget(
      _app(
        BeuiPlinko(
          rows: rows,
          random: math.Random(5),
          onLand: (slot, _) => landings.add(slot),
        ),
      ),
    );

    await tester.tap(find.text('Drop ball'));
    await tester.pump();
    await _stepUntil(tester, () => landings.isNotEmpty, 2000);

    expect(landings, [expected]);
  });

  testWidgets('a throwing landing callback is reported and drops go on', (
    tester,
  ) async {
    final reported = <Object>[];
    final previous = FlutterError.onError;
    FlutterError.onError = (details) => reported.add(details.exception);
    addTearDown(() => FlutterError.onError = previous);
    final landings = <int>[];
    await tester.pumpWidget(
      _app(
        BeuiPlinko(
          rows: 1,
          onLand: (slot, _) {
            landings.add(slot);
            throw StateError('consumer');
          },
        ),
      ),
    );

    await tester.tap(find.text('Drop ball'));
    await tester.pump();
    await _stepUntil(tester, () => landings.length == 1, 1500);
    await tester.tap(find.text('Drop ball'));
    await tester.pump();
    await _stepUntil(tester, () => landings.length == 2, 1500);

    expect(landings, hasLength(2));
    expect(reported, hasLength(2));
    expect(tester.takeException(), isNull);
  });

  testWidgets('the landing announcement is a live region that speaks', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    final landings = <int>[];
    await tester.pumpWidget(
      _app(
        BeuiPlinko(
          slots: const <Object>['left', 'right'],
          onLand: (slot, _) => landings.add(slot),
        ),
      ),
    );

    await tester.tap(find.text('Drop ball'));
    await tester.pump();
    await _stepUntil(tester, () => landings.isNotEmpty, 1500);
    await tester.pump();

    final spoken = find.bySemanticsLabel(
      RegExp(r'Ball 1 landed in slot [12]: (left|right)'),
    );
    expect(spoken, findsOneWidget);
    expect(tester.getSemantics(spoken).flagsCollection.isLiveRegion, isTrue);
    semantics.dispose();
  });

  testWidgets('the ticker runs only while a ball or a pulse is moving', (
    tester,
  ) async {
    final landings = <int>[];
    await tester.pumpWidget(
      _app(BeuiPlinko(rows: 2, onLand: (slot, _) => landings.add(slot))),
    );
    // The binding's own frame callbacks are counted too, so compare to this.
    final idle = SchedulerBinding.instance.transientCallbackCount;

    await tester.tap(find.text('Drop ball'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 16));
    expect(SchedulerBinding.instance.transientCallbackCount, greaterThan(idle));

    await _stepUntil(tester, () => landings.isNotEmpty, 2000);
    // A ticker that never stopped would keep frames scheduled, and
    // pumpAndSettle would time out. Settling means the board went idle.
    await tester.pumpAndSettle();
    expect(landings, hasLength(1));
  });

  testWidgets('a ball waits while its TickerMode is off, then lands', (
    tester,
  ) async {
    final landings = <int>[];
    Widget board(bool enabled) => _app(
      TickerMode(
        enabled: enabled,
        child: BeuiPlinko(rows: 1, onLand: (slot, _) => landings.add(slot)),
      ),
    );
    await tester.pumpWidget(board(false));
    await tester.tap(find.text('Drop ball'));
    await tester.pump();
    await _stepUntil(tester, () => false, 1500);
    expect(landings, isEmpty);

    await tester.pumpWidget(board(true));
    await _stepUntil(tester, () => landings.isNotEmpty, 1500);
    expect(landings, hasLength(1));
  });

  testWidgets('the board fits a 360px phone in right-to-left', (tester) async {
    tester.view.physicalSize = const Size(360, 780);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(extensions: [BeuiColors.light()]),
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: const Scaffold(
            body: Padding(
              padding: EdgeInsets.all(16),
              child: BeuiPlinko(rows: 12),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Drop ball'));
    await _stepUntil(tester, () => false, 1200);

    expect(tester.takeException(), isNull);
  });

  testWidgets('sound clicks on pegs and lands lower than it clicks', (
    tester,
  ) async {
    final output = _record();
    var landed = false;
    await tester.pumpWidget(
      _app(
        BeuiPlinko(
          rows: 4,
          defaultSound: true,
          random: math.Random(5),
          onLand: (_, _) => landed = true,
        ),
      ),
    );
    await tester.tap(find.text('Drop ball'));
    await _stepUntil(tester, () => landed, 8000);
    expect(output.plays.length, 5, reason: 'four pegs and one landing');
    expect(output.plays.take(4).map((p) => p.$2), everyElement(1));
    expect(output.plays.last.$2, inInclusiveRange(0.55, 0.95));
    await tester.pumpAndSettle();
  });
}
