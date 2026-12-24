import 'package:beui/beui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support.dart';

Future<void> _run(WidgetTester tester, int ms) async {
  for (var t = 0; t < ms; t += 16) {
    await tester.pump(const Duration(milliseconds: 16));
  }
}

bool _spoken(String text) => find.semantics.byLabel(text).evaluate().isNotEmpty;

String? get _focus => FocusManager.instance.primaryFocus?.debugLabel;

void main() {
  late int started;
  late int discarded;
  late List<Duration> sent;

  setUp(() {
    started = 0;
    discarded = 0;
    sent = [];
  });

  Widget note({Duration? max, bool disabled = false, bool reduce = false}) =>
      beuiTestApp(
        width: 384,
        reduce: reduce,
        BeuiVoiceNote(
          maxDuration: max,
          disabled: disabled,
          onRecordStart: () => started++,
          onDiscard: () => discarded++,
          onSend: sent.add,
        ),
      );

  final center = find.byType(BeuiVoiceNote);

  testWidgets('it records, counts up and sends the length', (tester) async {
    await tester.pumpWidget(note());
    await tester.tapAt(tester.getCenter(center));
    await _run(tester, 2100);
    expect(started, 1);
    expect(find.text('0:02'), findsOneWidget);
    expect(_spoken('Recording'), isTrue);
    expect(_spoken('Record voice note'), isFalse);
    await tester.tapAt(tester.getTopRight(center) + const Offset(-20, 20));
    await tester.pump();
    expect(sent.single.inMilliseconds, closeTo(2100, 60));
    expect(discarded, 0);
    expect(_spoken('Voice note sent'), isTrue);
    await _run(tester, 1500);
    expect(find.text('0:02'), findsNothing);
    expect(_spoken('Record voice note'), isTrue);
    expect(_spoken('Voice note sent'), isFalse);
  });

  testWidgets('the discard button throws it away', (tester) async {
    await tester.pumpWidget(note());
    await tester.tapAt(tester.getCenter(center));
    await _run(tester, 800);
    await tester.tapAt(tester.getTopLeft(center) + const Offset(20, 20));
    await _run(tester, 1200);
    expect(discarded, 1);
    expect(sent, isEmpty);
    expect(_spoken('Record voice note'), isTrue);
  });

  testWidgets('the whole job works from the keyboard', (tester) async {
    await tester.pumpWidget(note());
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await _run(tester, 300);
    expect(started, 1);
    expect(_focus, 'voice note send');
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await _run(tester, 1500);
    expect(discarded, 1);
    expect(_focus, 'voice note mic');
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await _run(tester, 300);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await _run(tester, 1500);
    expect(started, 2);
    expect(sent, hasLength(1));
    expect(_focus, 'voice note mic');
  });

  testWidgets('a tap does not pop the Send tooltip open', (tester) async {
    await tester.pumpWidget(note());
    await tester.tapAt(tester.getCenter(center));
    await _run(tester, 800);
    expect(_focus, 'voice note send');
    expect(find.text('Send voice note'), findsNothing);
  });

  testWidgets('it sends by itself at the limit, once', (tester) async {
    await tester.pumpWidget(note(max: const Duration(seconds: 1)));
    await tester.tapAt(tester.getCenter(center));
    await _run(tester, 3000);
    expect(sent, hasLength(1));
    expect(sent.single.inMilliseconds, inInclusiveRange(1000, 1100));
  });

  testWidgets('disabled does not record', (tester) async {
    await tester.pumpWidget(note(disabled: true));
    await tester.tapAt(tester.getCenter(center));
    await _run(tester, 200);
    expect(started, 0);
  });

  testWidgets('reduced motion opens and closes at once', (tester) async {
    await tester.pumpWidget(note(reduce: true));
    await tester.tapAt(tester.getCenter(center));
    await _run(tester, 200);
    expect(find.text('0:00'), findsOneWidget);
    await tester.tapAt(tester.getTopRight(center) + const Offset(-20, 20));
    await _run(tester, 32);
    expect(sent, hasLength(1));
    expect(find.text('0:00'), findsNothing);
    await _run(tester, 1500);
  });

  testWidgets('it can go away while recording', (tester) async {
    await tester.pumpWidget(note());
    await tester.tapAt(tester.getCenter(center));
    await _run(tester, 200);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 2));
    expect(tester.takeException(), isNull);
  });
}
