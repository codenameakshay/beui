import 'package:beui/beui.dart';
import 'package:beui/src/motion/_announcer.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support.dart';

/// Live regions that really reach the semantics tree, which leaves out any
/// node with an empty rectangle.
List<String> _spoken() => find.semantics
    .byPredicate((node) => node.flagsCollection.isLiveRegion)
    .evaluate()
    .map((node) => node.label)
    .toList();

void main() {
  testWidgets('reaches the semantics tree and takes no space', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(beuiTestApp(const BeuiAnnouncer('Saved')));
    expect(_spoken(), ['Saved']);
    expect(tester.getSize(find.byType(BeuiAnnouncer)), Size.zero);
    await tester.pumpWidget(beuiTestApp(const BeuiAnnouncer('')));
    expect(_spoken(), isEmpty);
    handle.dispose();
  });

  testWidgets('copy says Copied', (tester) async {
    final handle = tester.ensureSemantics();
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (_) async => null,
    );
    await tester.pumpWidget(beuiTestApp(const BeuiCopyButton(value: 'x')));
    await tester.tap(find.byType(BeuiCopyButton));
    await tester.pump(const Duration(milliseconds: 300));
    expect(_spoken(), ['Copied']);
    await tester.pumpWidget(const SizedBox());
    handle.dispose();
  });

  testWidgets('download says Downloaded', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      beuiTestApp(BeuiDownloadButton(onDownload: (_) async {})),
    );
    await tester.tap(find.byType(BeuiDownloadButton));
    await tester.pump(const Duration(milliseconds: 100));
    expect(_spoken(), ['Downloaded']);
    await tester.pumpWidget(const SizedBox());
    handle.dispose();
  });

  testWidgets('a poll says what was voted for', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      beuiTestApp(
        width: 300,
        const BeuiPollVote(
          options: [
            BeuiPollOption(id: 'a', label: 'Springs', votes: 4),
            BeuiPollOption(id: 'b', label: 'Curves', votes: 2),
          ],
        ),
      ),
    );
    await tester.tap(find.text('Springs'));
    await tester.pumpAndSettle();
    expect(_spoken().single, contains('Springs'));
    handle.dispose();
  });
}
