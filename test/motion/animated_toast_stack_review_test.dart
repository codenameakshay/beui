// Regressions found by holding, reading and enlarging toasts.
import 'dart:ui' show Tristate;

import 'package:beui/beui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _app(BeuiToastController controller, {double textScale = 1}) =>
    MaterialApp(
      theme: ThemeData(extensions: [BeuiColors.light()]),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: TextScaler.linear(textScale)),
        child: BeuiToaster(controller: controller, child: child!),
      ),
      home: const Scaffold(body: Center(child: Text('app'))),
    );

Future<void> _settle(WidgetTester tester, [int ms = 400]) async {
  for (var t = 0; t < ms; t += 16) {
    await tester.pump(const Duration(milliseconds: 16));
  }
}

void main() {
  testWidgets('a toast may time out under a resting finger', (tester) async {
    final toasts = BeuiToastController(
      defaultDuration: const Duration(milliseconds: 500),
    );
    await tester.pumpWidget(_app(toasts));
    toasts.success('Saved');
    await _settle(tester);
    final finger = await tester.startGesture(
      tester.getCenter(find.text('Saved')),
    );
    await _settle(tester, 800);
    expect(tester.takeException(), isNull);
    expect(find.text('Saved'), findsNothing);
    await finger.up();
    toasts.dispose();
  });

  testWidgets('the region is a named focus stop, and the toaster adds none', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    final toasts = BeuiToastController(
      defaultDuration: const Duration(minutes: 1),
    );
    Iterable<String> stops() => find.semantics
        .byPredicate(
          (node) =>
              !node.isMergedIntoParent &&
              node.getSemanticsData().flagsCollection.isFocused !=
                  Tristate.none,
        )
        .evaluate()
        .map((node) => node.label);
    await tester.pumpWidget(_app(toasts));
    expect(stops(), isEmpty);
    toasts.success('Saved');
    await _settle(tester);
    expect(stops(), ['Notifications']);
    toasts.dispose();
    handle.dispose();
  });

  testWidgets('large text is not cut off', (tester) async {
    final toasts = BeuiToastController(
      defaultDuration: const Duration(minutes: 1),
    );
    await tester.pumpWidget(_app(toasts, textScale: 2.5));
    toasts.show(
      title: 'Saved',
      action: BeuiToastAction(label: 'Undo', onPressed: (_) {}),
    );
    await _settle(tester);
    for (final text in ['Saved', 'Undo']) {
      final box = tester.renderObject<RenderParagraph>(find.text(text));
      expect(
        box.size.height,
        greaterThanOrEqualTo(box.getMaxIntrinsicHeight(double.infinity)),
        reason: text,
      );
    }
    toasts.dispose();
  });
}
