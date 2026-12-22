// ignore_for_file: implementation_imports

import 'package:beui/src/motion/feedback/share_button.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support.dart';

Finder _label(String text) =>
    find.bySemanticsLabel(RegExp('^${RegExp.escape(text)}\$'));

void main() {
  testWidgets('tap opens the fan; an action shows its check, then folds back', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    final chosen = <String>[];
    await tester.pumpWidget(
      beuiTestApp(BeuiShareButton(onAction: (id) async => chosen.add(id))),
    );
    await tester.tap(find.byKey(const ValueKey('share-trigger')));
    await pumpFrames(tester, 75);
    expect(_label('Close'), findsOneWidget);

    await tester.tapAt(tester.getCenter(_label('Copy link')));
    // Inside the 1s Copied hold, before the fan folds back.
    await pumpFrames(tester, 30);
    expect(chosen, ['copy']);
    expect(_label('Copied'), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 1500));
    expect(_label('Share'), findsOneWidget);
    handle.dispose();
  });

  testWidgets('a tap outside closes the fan', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      beuiTestApp(BeuiShareButton(onAction: (_) async {})),
    );
    await tester.tap(find.byKey(const ValueKey('share-trigger')));
    await pumpFrames(tester, 75);
    await tester.tapAt(const Offset(4, 4));
    await tester.pump(const Duration(seconds: 1));
    expect(_label('Share'), findsOneWidget);
    handle.dispose();
  });

  testWidgets('Escape closes the fan from the keyboard', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      beuiTestApp(BeuiShareButton(onAction: (_) async {})),
    );
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await pumpFrames(tester, 75);
    expect(_label('Close'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump(const Duration(seconds: 1));
    expect(_label('Share'), findsOneWidget);
    handle.dispose();
  });

  testWidgets('a failing action keeps the fan open', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      beuiTestApp(
        BeuiShareButton(onAction: (_) async => throw StateError('no network')),
      ),
    );
    await tester.tap(find.byKey(const ValueKey('share-trigger')));
    await pumpFrames(tester, 75);
    await tester.tapAt(tester.getCenter(_label('Email')));
    await tester.pump(const Duration(seconds: 2));
    expect(_label('Close'), findsOneWidget);
    handle.dispose();
  });

  testWidgets('reduced motion opens the fan without a spring', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      beuiTestApp(BeuiShareButton(onAction: (_) async {}), reduce: true),
    );
    await tester.tap(find.byKey(const ValueKey('share-trigger')));
    await tester.pump();
    expect(_label('Close'), findsOneWidget);
    handle.dispose();
  });

  testWidgets('disposing mid fan is safe', (tester) async {
    await tester.pumpWidget(
      beuiTestApp(BeuiShareButton(onAction: (_) async {})),
    );
    await tester.tap(find.byKey(const ValueKey('share-trigger')));
    await tester.pump(const Duration(milliseconds: 150));
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 2));
    expect(tester.takeException(), isNull);
  });
}
