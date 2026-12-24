// ignore_for_file: implementation_imports

import 'package:beui/src/motion/feedback/poll_vote.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support.dart';

const _options = [
  BeuiPollOption(id: 'springs', label: 'Springs', votes: 42),
  BeuiPollOption(id: 'curves', label: 'Easing curves', votes: 27),
  BeuiPollOption(id: 'both', label: 'Both, it depends', votes: 31),
];

Finder _label(String text) =>
    find.bySemanticsLabel(RegExp('^${RegExp.escape(text)}\$'));

void main() {
  testWidgets('a tap votes and reports the id', (tester) async {
    final handle = tester.ensureSemantics();
    final votes = <String>[];
    await tester.pumpWidget(
      beuiTestApp(BeuiPollVote(options: _options, onValueChange: votes.add)),
    );
    await tester.tap(_label('Springs'));
    await tester.pump(const Duration(seconds: 1));
    expect(votes, ['springs']);
    // 43 of 101 votes, rounded.
    expect(_label('Springs, 43%'), findsOneWidget);
    handle.dispose();
  });

  testWidgets('a controlled poll shows the parent vote, not its own', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      beuiTestApp(
        BeuiPollVote(
          options: _options,
          controlled: true,
          value: 'curves',
          onValueChange: (_) {},
        ),
      ),
    );
    await tester.pump(const Duration(seconds: 1));
    expect(_label('Easing curves, 28%'), findsOneWidget);
    expect(
      tester.getSemantics(_label('Easing curves, 28%')),
      isSemantics(hasToggledState: true, isToggled: true),
    );
    handle.dispose();
  });

  testWidgets('a vote is cast from the keyboard', (tester) async {
    final votes = <String>[];
    await tester.pumpWidget(
      beuiTestApp(BeuiPollVote(options: _options, onValueChange: votes.add)),
    );
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump(const Duration(seconds: 1));
    expect(votes, ['springs']);
  });

  testWidgets('reduced motion shows the totals at once', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      beuiTestApp(
        BeuiPollVote(
          options: _options,
          controlled: true,
          value: 'both',
          onValueChange: (_) {},
        ),
        reduce: true,
      ),
    );
    await tester.pump();
    expect(find.text('101 votes'), findsOneWidget);
    // 32 of 101 votes, rounded.
    expect(_label('Both, it depends, 32%'), findsOneWidget);
    handle.dispose();
  });

  testWidgets('a result bar scales its width only, at the row full height', (
    tester,
  ) async {
    await tester.pumpWidget(
      beuiTestApp(
        BeuiPollVote(
          options: _options,
          controlled: true,
          value: 'springs',
          onValueChange: (_) {},
        ),
        reduce: true,
      ),
    );
    await tester.pump();
    final bars = tester
        .widgetList<FractionallySizedBox>(
          find.descendant(
            of: find.byType(BeuiPollVote),
            matching: find.byType(FractionallySizedBox),
          ),
        )
        .toList();
    // One bar per option. Only the width is a factor, so the height is the row's.
    expect(bars, hasLength(3));
    for (final bar in bars) {
      expect(bar.heightFactor, isNull);
    }
    // 43 of 101 votes for Springs.
    expect(bars.first.widthFactor, closeTo(43 / 101, 0.001));
    expect(
      tester
          .getSize(
            find.descendant(
              of: find.byType(FractionallySizedBox).first,
              matching: find.byType(ColoredBox),
            ),
          )
          .height,
      // The row is 40 tall with its 1px border; the bar fills inside the border.
      38,
    );
  });

  testWidgets('disposing mid animation is safe', (tester) async {
    await tester.pumpWidget(
      beuiTestApp(BeuiPollVote(options: _options, onValueChange: (_) {})),
    );
    await tester.tap(_label('Easing curves'));
    await tester.pump(const Duration(milliseconds: 150));
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 2));
    expect(tester.takeException(), isNull);
  });
}
