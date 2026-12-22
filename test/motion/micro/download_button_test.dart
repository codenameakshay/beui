import 'package:beui/src/motion/micro/download_button.dart';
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
}
