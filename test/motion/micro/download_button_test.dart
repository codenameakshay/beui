import 'dart:async';

import 'package:beui/beui.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support.dart';

Widget _app({
  Future<void> Function(ValueChanged<double> report)? onDownload,
  bool disabled = false,
  bool reduce = false,
}) => beuiTestApp(
  BeuiDownloadButton(onDownload: onDownload, disabled: disabled),
  reduce: reduce,
);

void main() {
  testWidgets('reports progress, then shows Downloaded', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      _app(
        onDownload: (report) async {
          report(0.5);
          await Future<void>.delayed(const Duration(milliseconds: 100));
          report(1);
        },
      ),
    );
    await tester.tap(find.byType(BeuiDownloadButton));
    await tester.pump(const Duration(milliseconds: 20));
    expect(find.bySemanticsLabel(RegExp('Downloading')), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump(const Duration(milliseconds: 1400));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.bySemanticsLabel('Download'), findsOneWidget);
    handle.dispose();
  });

  testWidgets('a second press while busy is ignored', (tester) async {
    var runs = 0;
    await tester.pumpWidget(
      _app(
        onDownload: (report) async {
          runs++;
          await Future<void>.delayed(const Duration(milliseconds: 500));
        },
      ),
    );
    await tester.tap(find.byType(BeuiDownloadButton));
    await tester.pump(const Duration(milliseconds: 20));
    await tester.tap(find.byType(BeuiDownloadButton), warnIfMissed: false);
    await tester.pump(const Duration(milliseconds: 20));
    expect(runs, 1);
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('a failed download returns to idle', (tester) async {
    await tester.pumpWidget(
      _app(onDownload: (report) async => throw StateError('offline')),
    );
    await tester.tap(find.byType(BeuiDownloadButton));
    await tester.pump(const Duration(milliseconds: 20));
    expect(find.bySemanticsLabel('Download'), findsOneWidget);
  });

  testWidgets('disabled ignores taps', (tester) async {
    var runs = 0;
    await tester.pumpWidget(
      _app(disabled: true, onDownload: (report) async => runs++),
    );
    await tester.tap(find.byType(BeuiDownloadButton), warnIfMissed: false);
    await tester.pump(const Duration(milliseconds: 20));
    expect(runs, 0);
  });

  testWidgets('Enter starts the download when focused', (tester) async {
    var runs = 0;
    await tester.pumpWidget(_app(onDownload: (report) async => runs++));
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump(const Duration(milliseconds: 20));
    expect(runs, 1);
  });

  testWidgets('reduced motion shows the badge at once', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      _app(reduce: true, onDownload: (report) async => report(1)),
    );
    await tester.tap(find.byType(BeuiDownloadButton));
    await tester.pump(const Duration(milliseconds: 20));
    expect(find.bySemanticsLabel('Downloaded'), findsWidgets);
    handle.dispose();
  });

  testWidgets('disposing mid download does not throw', (tester) async {
    await tester.pumpWidget(_app());
    await tester.tap(find.byType(BeuiDownloadButton));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 3));
    expect(tester.takeException(), isNull);
  });

  testWidgets('the copy on the fill reads against the fill', (tester) async {
    await tester.pumpWidget(_app(onDownload: (_) => Completer<void>().future));
    await tester.tap(find.byType(BeuiDownloadButton));
    await tester.pump(const Duration(milliseconds: 20));
    final colors = BeuiColors.light();
    final percents = tester
        .widgetList<Text>(find.text('0%'))
        .map((text) => text.style?.color);
    expect(percents, {colors.foreground, colors.primaryForeground});
    final labels = tester
        .widgetList<BeuiTextMorph>(find.byType(BeuiTextMorph))
        .map((label) => label.style?.color);
    expect(labels, {colors.foreground, colors.primaryForeground});
  });

  testWidgets('removing it unpressed or mid-demo is clean', (tester) async {
    await tester.pumpWidget(_app(reduce: true));
    await tester.pumpWidget(const SizedBox());
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(_app());
    await tester.tap(find.byType(BeuiDownloadButton));
    await tester.pump(const Duration(milliseconds: 20));
    // Leaves no timer behind; the test binding fails if it does.
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('both copies of the label count together', (tester) async {
    await tester.pumpWidget(_app());
    await tester.tap(find.byType(BeuiDownloadButton));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 900));
    final shown = tester
        .widgetList<Text>(find.textContaining('%'))
        .map((text) => text.data)
        .toList();
    expect(shown, hasLength(2));
    expect(shown.first, isNot('0%'));
    expect(shown.first, shown.last);
    await tester.pumpWidget(const SizedBox());
  });
}
