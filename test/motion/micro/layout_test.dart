// Regression tests for the layout and paint bugs found by rendering the
// buttons. Each one fails on the version that had the bug.
import 'package:beui/src/motion/micro/_micro_button.dart';
import 'package:beui/src/motion/micro/add_to_cart.dart';
import 'package:beui/src/motion/micro/bookmark_button.dart';
import 'package:beui/src/motion/micro/copy_button.dart';
import 'package:beui/src/motion/micro/delete_button.dart';
import 'package:beui/src/motion/micro/follow_button.dart';
import 'package:beui/src/motion/micro/star_rating.dart';
import 'package:beui/src/motion/micro/upvote_button.dart';
import 'package:beui/src/tokens/icons.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support.dart';

/// Steps 16ms frames, so an entrance that starts on the first frame has run.
Future<void> _frames(WidgetTester tester, int ms) async {
  for (var t = 0; t < ms; t += 16) {
    await tester.pump(const Duration(milliseconds: 16));
  }
}

/// A bounded, loose 300px cell: the parent the rendered gallery uses.
Widget _cell(Widget child) =>
    beuiTestApp(SizedBox(width: 300, height: 120, child: Center(child: child)));

void main() {
  group('upvote fill', () {
    testWidgets('at rest the fill is clipped away entirely', (tester) async {
      await tester.pumpWidget(beuiTestApp(BeuiUpvoteButton(count: 482)));
      await tester.pumpAndSettle();
      final clip = tester.widget<ClipRect>(
        find.descendant(
          of: find.byType(BeuiUpvoteButton),
          matching: find.byWidgetPredicate(
            (w) => w is ClipRect && w.clipper is MicroRiseClipper,
          ),
        ),
      );
      final size = tester.getSize(find.byType(BeuiUpvoteButton));
      expect(
        (clip.clipper! as MicroRiseClipper).getClip(size).height,
        0,
        reason: 'inset(100% 0 0 0): nothing of the fill shows at rest',
      );
    });

    testWidgets('voted, the fill covers the whole button', (tester) async {
      await tester.pumpWidget(
        beuiTestApp(BeuiUpvoteButton(count: 482, defaultVoted: true)),
      );
      await tester.pumpAndSettle();
      final clip = tester.widget<ClipRect>(
        find.descendant(
          of: find.byType(BeuiUpvoteButton),
          matching: find.byWidgetPredicate(
            (w) => w is ClipRect && w.clipper is MicroRiseClipper,
          ),
        ),
      );
      final size = tester.getSize(find.byType(BeuiUpvoteButton));
      expect(
        (clip.clipper! as MicroRiseClipper).getClip(size).height,
        size.height,
      );
    });

    testWidgets('the +1 fades 0, 1, 0 while it floats', (tester) async {
      await tester.pumpWidget(beuiTestApp(BeuiUpvoteButton(count: 482)));
      await tester.tap(find.byType(BeuiUpvoteButton));
      await tester.pump();
      double opacity() => tester
          .widgetList<Opacity>(
            find.ancestor(of: find.text('+1'), matching: find.byType(Opacity)),
          )
          .first
          .opacity;
      expect(opacity(), lessThan(0.05), reason: 'starts invisible');
      await _frames(tester, 300);
      // Each keyframe segment eases out, so it leaves its peak quickly.
      expect(opacity(), greaterThan(0.9), reason: 'fully visible mid-float');
      await _frames(tester, 240);
      expect(opacity(), lessThan(0.2), reason: 'fading out at the end');
    });
  });

  group('widths fit their content in a loose parent', () {
    testWidgets('bookmark', (tester) async {
      await tester.pumpWidget(_cell(BeuiBookmarkButton()));
      expect(
        tester.getSize(find.byType(BeuiBookmarkButton)).width,
        lessThan(200),
      );
    });

    testWidgets('copy', (tester) async {
      await tester.pumpWidget(
        _cell(BeuiCopyButton(value: 'x', showLabel: true)),
      );
      expect(tester.getSize(find.byType(BeuiCopyButton)).width, lessThan(200));
    });

    testWidgets('follow', (tester) async {
      await tester.pumpWidget(_cell(BeuiFollowButton()));
      expect(
        tester.getSize(find.byType(BeuiFollowButton)).width,
        lessThan(200),
      );
    });

    testWidgets('delete', (tester) async {
      await tester.pumpWidget(_cell(BeuiDeleteButton()));
      expect(
        tester.getSize(find.byType(BeuiDeleteButton)).width,
        lessThan(200),
      );
    });
  });

  testWidgets('add to cart centres its label in the 40px pill', (tester) async {
    await tester.pumpWidget(beuiTestApp(BeuiAddToCart()));
    await tester.pumpAndSettle();
    final pill = tester.getRect(find.byType(ClipRRect).first);
    // The bag and the label are one centred group, as the source's flex row.
    final bag = tester.getRect(
      find.byWidgetPredicate(
        (w) => w is Icon && w.icon == LucideIcons.shopping_bag,
      ),
    );
    final group = bag.expandToInclude(tester.getRect(find.text('Add to cart')));
    expect(group.center.dy, closeTo(pill.center.dy, 1), reason: 'vertical');
    expect(group.center.dx, closeTo(pill.center.dx, 1), reason: 'horizontal');
  });

  testWidgets('the outgoing minus leaves upward', (tester) async {
    await tester.pumpWidget(beuiTestApp(BeuiAddToCart(defaultQuantity: 2)));
    await tester.pumpAndSettle();
    final handle = tester.ensureSemantics();
    await tester.tap(find.bySemanticsLabel('Remove one'));
    await tester.pump();
    await _frames(tester, 60);
    final minus = find.byWidgetPredicate(
      (w) => w is Icon && w.icon == LucideIcons.minus,
    );
    expect(minus, findsOneWidget, reason: 'the minus is still leaving');
    final offsets = [
      for (final transform in tester.widgetList<Transform>(
        find.ancestor(of: minus, matching: find.byType(Transform)),
      ))
        transform.transform.getTranslation().y,
    ];
    expect(offsets.any((dy) => dy < 0), isTrue, reason: 'exits upward');
    expect(offsets.any((dy) => dy > 0), isFalse);
    handle.dispose();
  });

  testWidgets('the star group has one tab stop, on the checked star', (
    tester,
  ) async {
    final calls = <int>[];
    await tester.pumpWidget(
      beuiTestApp(BeuiStarRating(defaultValue: 2, onValueChange: calls.add)),
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    // Focus is on star 2, so the arrow moves to star 3.
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    expect(calls, [3]);
  });

  testWidgets('the follow check strokes draw 80ms apart', (tester) async {
    await tester.pumpWidget(beuiTestApp(BeuiFollowButton()));
    await tester.tap(find.byType(BeuiFollowButton));
    // Loading ends at 700ms; the check then draws from its own 40ms delay.
    await _frames(tester, 700);
    await _frames(tester, 80);
    final glyph = tester.widget<MicroGlyph>(
      find.byWidgetPredicate((w) => w is MicroGlyph && w.progress.length == 2),
    );
    expect(
      glyph.progress[0],
      greaterThan(0),
      reason: 'first stroke is drawing',
    );
    expect(glyph.progress[1], 0, reason: 'second stroke waits its 80ms');
    await _frames(tester, 200);
    final later = tester.widget<MicroGlyph>(
      find.byWidgetPredicate((w) => w is MicroGlyph && w.progress.length == 2),
    );
    expect(later.progress[1], greaterThan(0));
  });
}
