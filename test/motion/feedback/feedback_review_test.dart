// Regressions found in the review of the feedback buttons.
//
// Reduced motion must land every control in its new state. A movement spring is
// swapped for NoMotion there, which holds a builder at the value it started on.
import 'dart:async';
import 'dart:ui' show Tristate;

import 'package:beui/beui.dart';
import 'package:beui/src/motion/feedback/share_button.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _host(Widget child, {bool reduce = true}) => MaterialApp(
  theme: ThemeData(extensions: [BeuiColors.light()]),
  home: Builder(
    builder: (context) => MediaQuery(
      data: MediaQuery.of(context).copyWith(disableAnimations: reduce),
      child: Scaffold(body: Center(child: child)),
    ),
  ),
);

Future<void> _run(WidgetTester tester, int ms) async {
  for (var t = 0; t < ms; t += 16) {
    await tester.pump(const Duration(milliseconds: 16));
  }
}

void main() {
  testWidgets('poll: the bars reach their shares', (tester) async {
    await tester.pumpWidget(
      _host(
        const BeuiPollVote(
          options: [
            BeuiPollOption(id: 'a', label: 'A', votes: 1),
            BeuiPollOption(id: 'b', label: 'B', votes: 2),
          ],
        ),
      ),
    );
    await tester.tap(find.text('A'));
    await _run(tester, 1500);
    final bars = tester
        .widgetList<FractionallySizedBox>(find.byType(FractionallySizedBox))
        .map((bar) => bar.widthFactor)
        .toList();
    expect(bars, [0.5, 0.5]);
  });

  testWidgets('share: the trigger turns into a close mark', (tester) async {
    await tester.pumpWidget(_host(const BeuiShareButton()));
    await tester.tap(find.byType(BeuiShareButton));
    await _run(tester, 600);
    final swap = find.descendant(
      of: find.byKey(const ValueKey('share-trigger')),
      matching: find.byType(FeedbackSwapIcon),
    );
    final cross = find.descendant(
      of: swap,
      matching: find.byIcon(LucideIcons.x),
    );
    final opacity = tester.widget<Opacity>(
      find.ancestor(of: cross, matching: find.byType(Opacity)).first,
    );
    expect(opacity.opacity, 1);
  });

  testWidgets('share: the bubbles can be seen', (tester) async {
    await tester.pumpWidget(_host(const BeuiShareButton()));
    await tester.tap(find.byType(BeuiShareButton));
    await _run(tester, 600);
    final opacity = tester.widget<Opacity>(
      find
          .ancestor(
            of: find.byIcon(LucideIcons.mail),
            matching: find.byType(Opacity),
          )
          .last,
    );
    expect(opacity.opacity, 1);
  });

  testWidgets('status icon: a settled state is filled', (tester) async {
    Widget icon(BeuiStatusIconStatus status) =>
        _host(BeuiStatusIcon(status: status));
    await tester.pumpWidget(icon(BeuiStatusIconStatus.syncing));
    await tester.pumpWidget(icon(BeuiStatusIconStatus.success));
    await _run(tester, 600);
    final disk = find.byWidgetPredicate(
      (widget) =>
          widget is CustomPaint &&
          widget.painter.runtimeType.toString() == '_DiskPainter',
    );
    final opacity = tester.widget<Opacity>(
      find.ancestor(of: disk, matching: find.byType(Opacity)).first,
    );
    expect(opacity.opacity, 1);
  });

  group('with motion', () {
    testWidgets('share: the bubbles fly out of the trigger', (tester) async {
      await tester.pumpWidget(_host(const BeuiShareButton(), reduce: false));
      await tester.tap(find.byType(BeuiShareButton));
      await _run(tester, 32);
      final home = tester.getCenter(find.byType(BeuiShareButton));
      Offset mail() => tester.getCenter(find.byIcon(LucideIcons.mail));
      expect((mail() - home).distance, lessThan(20));
      await _run(tester, 1000);
      expect((mail() - home).distance, closeTo(62, 1));
    });

    testWidgets('share: a second press while it runs shares once', (
      tester,
    ) async {
      final calls = <String>[];
      final sent = Completer<void>();
      await tester.pumpWidget(
        _host(
          BeuiShareButton(
            onAction: (id) {
              calls.add(id);
              return sent.future;
            },
          ),
          reduce: false,
        ),
      );
      await tester.tap(find.byType(BeuiShareButton));
      await _run(tester, 800);
      await tester.tap(find.byIcon(LucideIcons.mail));
      await tester.tap(find.byIcon(LucideIcons.mail));
      expect(calls, ['email']);

      // Put away and opened again before it finished: the new fan stays up.
      await tester.tapAt(const Offset(4, 4));
      await _run(tester, 600);
      await tester.tap(find.byType(BeuiShareButton));
      await _run(tester, 200);
      sent.complete();
      await _run(tester, 1400);
      expect(find.byIcon(LucideIcons.mail), findsOneWidget);
    });

    testWidgets('share: the keyboard goes into the fan and comes back', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(_host(const BeuiShareButton(), reduce: false));
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await _run(tester, 800);
      SemanticsNode focused() => find.semantics
          .byPredicate(
            (node) =>
                node.getSemanticsData().flagsCollection.isFocused ==
                Tristate.isTrue,
          )
          .evaluate()
          .single;
      expect(focused().label, 'Copy link');
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await _run(tester, 600);
      expect(focused().label, 'Share');
      semantics.dispose();
    });

    testWidgets('bell: the badge keeps its count while it shrinks away', (
      tester,
    ) async {
      await tester.pumpWidget(
        _host(const BeuiNotificationBell(defaultCount: 3), reduce: false),
      );
      expect(find.text('3'), findsOneWidget);
      await tester.tap(find.byType(BeuiNotificationBell));
      await _run(tester, 64);
      expect(find.text('3'), findsOneWidget);
      expect(find.text('0'), findsNothing);
    });

    testWidgets('poll: a vote that was already cast is not announced', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(
        _host(
          const BeuiPollVote(
            defaultValue: 'a',
            options: [
              BeuiPollOption(id: 'a', label: 'A', votes: 1),
              BeuiPollOption(id: 'b', label: 'B', votes: 2),
            ],
          ),
          reduce: false,
        ),
      );
      final live = find.semantics.byPredicate(
        (node) => node.getSemanticsData().flagsCollection.isLiveRegion,
      );
      expect(live.evaluate(), isEmpty);
      await tester.tap(find.text('B'));
      await _run(tester, 1200);
      expect(live.evaluate().single.label, contains('B'));
      semantics.dispose();
    });

    testWidgets('feedback widget: the panel grows out of its trigger', (
      tester,
    ) async {
      await tester.pumpWidget(
        _host(
          const SizedBox(width: 500, height: 500, child: BeuiFeedbackWidget()),
          reduce: false,
        ),
      );
      double width() => tester
          .getSize(
            find
                .descendant(
                  of: find.byType(BeuiFeedbackWidget),
                  matching: find.byType(AnimatedSize),
                )
                .first,
          )
          .width;
      final closed = width();
      await tester.tap(find.byIcon(LucideIcons.message_square));
      await _run(tester, 96);
      final midway = width();
      await _run(tester, 800);
      expect(midway, greaterThan(closed + 10));
      expect(midway, lessThan(width() - 10));
    });
  });
}
