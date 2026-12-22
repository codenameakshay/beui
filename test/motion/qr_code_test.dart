import 'package:beui/src/motion/qr_code.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support.dart';

/// Pumps in 16ms steps, the way a real frame clock does.
Future<void> _run(WidgetTester tester, int ms) async {
  for (var t = 0; t < ms; t += 16) {
    await tester.pump(const Duration(milliseconds: 16));
  }
}

Widget _code({
  bool shown = true,
  BeuiQrCodeVariant variant = BeuiQrCodeVariant.swarm,
  String value = 'https://beui.dev',
  double size = 296,
  bool reduce = false,
  List<bool>? settled,
  Map<String, String>? labels,
}) => beuiTestApp(
  reduce: reduce,
  BeuiQrCode(
    value: value,
    shown: shown,
    variant: variant,
    size: size,
    labels: labels,
    onSettled: settled?.add,
  ),
);

void main() {
  testWidgets('a shown code is spoken with its value, a hidden one is not', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(_code());
    expect(
      find.bySemanticsLabel('QR code for https://beui.dev'),
      findsOneWidget,
    );
    await tester.pumpWidget(_code(shown: false));
    await _run(tester, 1500);
    expect(find.bySemanticsLabel('QR code for https://beui.dev'), findsNothing);
    handle.dispose();
  });

  testWidgets('labels override the spoken text', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(_code(labels: const {'label': 'Code für {value}'}));
    expect(find.bySemanticsLabel('Code für https://beui.dev'), findsOneWidget);
    handle.dispose();
  });

  testWidgets('settles once on the shown value and reports it', (tester) async {
    final settled = <bool>[];
    await tester.pumpWidget(_code(shown: false, settled: settled));
    await tester.pumpWidget(_code(settled: settled));
    await _run(tester, 1000);
    expect(settled, isEmpty, reason: 'still building');
    await _run(tester, 1600);
    expect(settled, [true]);
    await tester.pumpWidget(_code(shown: false, settled: settled));
    await _run(tester, 1500);
    expect(settled, [true, false]);
  });

  testWidgets(
    'turning off mid build plays it back and reports the hidden end',
    (tester) async {
      final settled = <bool>[];
      await tester.pumpWidget(_code(shown: false, settled: settled));
      await tester.pumpWidget(_code(settled: settled));
      await _run(tester, 300);
      await tester.pumpWidget(_code(shown: false, settled: settled));
      await _run(tester, 1500);
      expect(settled, [false]);
    },
  );

  testWidgets('reduced motion fades in about 200ms', (tester) async {
    final settled = <bool>[];
    await tester.pumpWidget(
      _code(shown: false, reduce: true, settled: settled),
    );
    await tester.pumpWidget(_code(reduce: true, settled: settled));
    await _run(tester, 240);
    expect(settled, [true]);
  });

  testWidgets('every variant settles', (tester) async {
    for (final variant in BeuiQrCodeVariant.values) {
      final settled = <bool>[];
      await tester.pumpWidget(_code(shown: false, variant: variant));
      await tester.pumpWidget(_code(variant: variant, settled: settled));
      await _run(tester, 2800);
      expect(settled, [true], reason: variant.name);
    }
  });

  testWidgets('disposing mid build is clean', (tester) async {
    await tester.pumpWidget(_code(shown: false));
    await tester.pumpWidget(_code());
    await _run(tester, 300);
    await tester.pumpWidget(const SizedBox());
    await _run(tester, 400);
    expect(tester.takeException(), isNull);
  });

  testWidgets('changing every prop mid build is safe', (tester) async {
    await tester.pumpWidget(_code(shown: false));
    await tester.pumpWidget(_code());
    await _run(tester, 200);
    await tester.pumpWidget(
      _code(
        variant: BeuiQrCodeVariant.scan,
        value: 'https://example.com/other',
        size: 200,
      ),
    );
    await _run(tester, 200);
    await tester.pumpWidget(
      _code(variant: BeuiQrCodeVariant.smoke, reduce: true, size: 240),
    );
    await _run(tester, 600);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the canvas keeps its exact size, outline included', (
    tester,
  ) async {
    await tester.pumpWidget(_code(size: 296));
    expect(
      tester.getSize(
        find.descendant(
          of: find.byType(BeuiQrCode),
          matching: find.byType(CustomPaint),
        ),
      ),
      const Size(296, 296),
    );
  });
}
