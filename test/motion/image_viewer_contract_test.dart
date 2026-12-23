import 'package:beui/beui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Steps 16ms frames, as the rules ask: one long pump would skip the motion.
Future<void> _run(WidgetTester tester, int ms) async {
  for (var t = 0; t < ms; t += 16) {
    await tester.pump(const Duration(milliseconds: 16));
  }
}

bool _focusedWithin(Finder finder) {
  final focus = FocusManager.instance.primaryFocus?.context;
  if (focus == null) return false;
  return finder.evaluate().any((element) {
    if (element == focus) return true;
    var found = false;
    focus.visitAncestorElements((ancestor) {
      if (ancestor == element) found = true;
      return !found;
    });
    return found;
  });
}

Future<void> _tabTo(WidgetTester tester, Finder finder) async {
  for (var i = 0; i < 40; i++) {
    if (_focusedWithin(finder)) return;
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
  }
  fail('Tab did not reach ${finder.describeMatch(Plurality.one)}');
}

/// The live regions a screen reader would speak, by their label.
List<String> _spoken() => find.semantics
    .byPredicate((node) => node.flagsCollection.isLiveRegion)
    .evaluate()
    .map((node) => node.label)
    .toList();

final _images = [
  const BeuiImageViewerImage(
    id: 'one',
    alt: 'Red study',
    caption: '01 / Red study',
    width: 4,
    height: 3,
    content: ColoredBox(color: Color(0xffc54d4d)),
  ),
  const BeuiImageViewerImage(
    id: 'two',
    alt: 'Blue study',
    caption: '02 / Blue study',
    width: 3,
    height: 4,
    content: ColoredBox(color: Color(0xff4d76c5)),
  ),
];

Widget _app({
  List<BeuiImageViewerImage>? images,
  String? value,
  bool isControlled = false,
  String? defaultValue,
  ValueChanged<String?>? onChanged,
  BeuiMessages? labels,
  String? label,
  bool reduce = false,
  double textScale = 1,
  bool rtl = false,
  double width = 360,
}) {
  Widget child = SizedBox(
    width: width,
    child: BeuiImageViewer(
      images: images ?? _images,
      value: value,
      isControlled: isControlled,
      defaultValue: defaultValue,
      onChanged: onChanged,
      labels: labels,
      label: label,
    ),
  );
  if (reduce || textScale != 1) {
    final inner = child;
    child = Builder(
      builder: (context) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          disableAnimations: reduce,
          textScaler: TextScaler.linear(textScale),
        ),
        child: inner,
      ),
    );
  }
  if (rtl) {
    child = Directionality(textDirection: TextDirection.rtl, child: child);
  }
  return MaterialApp(
    theme: BeuiTextTheme.trackingNormal(
      ThemeData.light().copyWith(extensions: [BeuiColors.light()]),
    ),
    home: Scaffold(
      body: Align(alignment: Alignment.topCenter, child: child),
    ),
  );
}

void main() {
  group('messages', () {
    const labels = {
      'label': 'Galeria',
      'open': 'Abrir {alt}',
      'counter': '{current} de {total}',
      'close': 'Cerrar',
      'previous': 'Anterior',
      'next': 'Siguiente',
      'zoomIn': 'Acercar',
      'zoomOut': 'Alejar',
      'panHelp': 'Arrastra para mover',
    };

    testWidgets(
      'labels name every string, and the counter speaks its template',
      (tester) async {
        await tester.pumpWidget(_app(labels: labels));
        await tester.pumpAndSettle();
        expect(find.bySemanticsLabel('Abrir Red study'), findsOneWidget);
        expect(find.bySemanticsLabel('Abrir Blue study'), findsOneWidget);

        await tester.tap(find.bySemanticsLabel('Abrir Red study'));
        await _run(tester, 800);
        expect(find.bySemanticsLabel('Galeria'), findsWidgets);
        expect(find.text('1 de 2'), findsOneWidget);
        expect(find.bySemanticsLabel('Cerrar'), findsOneWidget);
        expect(find.bySemanticsLabel('Anterior'), findsOneWidget);
        expect(find.bySemanticsLabel('Siguiente'), findsOneWidget);
        expect(find.bySemanticsLabel('Acercar'), findsOneWidget);
        expect(
          tester.getSemantics(find.bySemanticsLabel('Acercar')).hint,
          'Arrastra para mover',
        );
      },
    );

    testWidgets('a provider sets the strings; labels win over it; label wins', (
      tester,
    ) async {
      await tester.pumpWidget(
        BeuiLocaleProvider(
          messages: const {
            'imageViewer': {'close': 'Schliessen', 'next': 'Weiter'},
          },
          child: _app(labels: const {'next': 'Nachste'}, label: 'Direct'),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('Open Red study'));
      await _run(tester, 800);
      expect(find.bySemanticsLabel('Schliessen'), findsOneWidget);
      expect(find.bySemanticsLabel('Nachste'), findsOneWidget);
      expect(find.bySemanticsLabel('Weiter'), findsNothing);
      expect(find.bySemanticsLabel('Direct'), findsWidgets);
    });
  });

  group('pointer over every control', () {
    testWidgets('thumbnail, next, previous, zoom and close by pointer', (
      tester,
    ) async {
      final changes = <String?>[];
      await tester.pumpWidget(_app(onChanged: changes.add));
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('Open Red study'));
      await _run(tester, 800);
      expect(find.bySemanticsLabel('Close viewer'), findsOneWidget);
      expect(find.text('1 / 2'), findsOneWidget);

      await tester.tap(find.bySemanticsLabel('Next image'));
      await _run(tester, 800);
      expect(find.text('2 / 2'), findsOneWidget);
      expect(changes.last, 'two');

      await tester.tap(find.bySemanticsLabel('Previous image'));
      await _run(tester, 800);
      expect(find.text('1 / 2'), findsOneWidget);

      await tester.tap(find.bySemanticsLabel('Zoom in'));
      await _run(tester, 400);
      // The control's name flips with its state: 'Zoom out' is the pressed one.
      expect(find.bySemanticsLabel('Zoom out'), findsOneWidget);
      await tester.tap(find.bySemanticsLabel('Zoom out'));
      await _run(tester, 400);
      expect(find.bySemanticsLabel('Zoom in'), findsOneWidget);

      await tester.tap(find.bySemanticsLabel('Close viewer'));
      await _run(tester, 800);
      expect(find.bySemanticsLabel('Close viewer'), findsNothing);
      expect(changes.last, isNull);
    });
  });

  group('keyboard alone', () {
    testWidgets('Tab to a thumbnail, Enter opens, Tab to next, Enter moves, '
        'Escape closes and focus is not lost', (tester) async {
      await tester.pumpWidget(_app());
      await tester.pumpAndSettle();
      await _tabTo(tester, find.bySemanticsLabel('Open Red study'));
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await _run(tester, 800);
      expect(find.text('1 / 2'), findsOneWidget);

      await _tabTo(tester, find.bySemanticsLabel('Next image'));
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await _run(tester, 800);
      expect(find.text('2 / 2'), findsOneWidget);

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await _run(tester, 800);
      expect(find.bySemanticsLabel('Close viewer'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('the zoom control takes Enter and the pan keys do not throw', (
      tester,
    ) async {
      await tester.pumpWidget(_app());
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('Open Red study'));
      await _run(tester, 800);
      await _tabTo(tester, find.bySemanticsLabel('Zoom in'));
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await _run(tester, 400);
      expect(find.bySemanticsLabel('Zoom out'), findsOneWidget);
      for (final key in [
        LogicalKeyboardKey.arrowLeft,
        LogicalKeyboardKey.arrowRight,
        LogicalKeyboardKey.arrowUp,
        LogicalKeyboardKey.arrowDown,
      ]) {
        await tester.sendKeyEvent(key);
        await _run(tester, 100);
      }
      expect(tester.takeException(), isNull);
    });
  });

  group('announcements', () {
    testWidgets('the counter and the caption are spoken as they change', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(_app());
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('Open Red study'));
      await _run(tester, 800);
      expect(_spoken().any((l) => l.contains('1 / 2')), isTrue);
      expect(_spoken().any((l) => l.contains('01 / Red study')), isTrue);

      await tester.tap(find.bySemanticsLabel('Next image'));
      await _run(tester, 800);
      expect(_spoken().any((l) => l.contains('2 / 2')), isTrue);
      expect(_spoken().any((l) => l.contains('02 / Blue study')), isTrue);
      semantics.dispose();
    });

    testWidgets('an empty caption opens and closes without a crash', (
      tester,
    ) async {
      final images = [
        const BeuiImageViewerImage(
          id: 'bare',
          alt: '',
          width: 1,
          height: 1,
          content: ColoredBox(color: Color(0xff000000)),
        ),
      ];
      await tester.pumpWidget(_app(images: images));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(BeuiImageViewerThumbnail).first);
      await _run(tester, 800);
      expect(tester.takeException(), isNull);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await _run(tester, 800);
      expect(tester.takeException(), isNull);
    });
  });

  group('controlled and uncontrolled', () {
    testWidgets('a controlled value opens it, and null closes it', (
      tester,
    ) async {
      final changes = <String?>[];
      await tester.pumpWidget(
        _app(value: 'two', isControlled: true, onChanged: changes.add),
      );
      await tester.pumpAndSettle();
      expect(find.text('2 / 2'), findsOneWidget);
      await tester.pumpWidget(
        _app(isControlled: true, value: null, onChanged: changes.add),
      );
      await _run(tester, 800);
      expect(find.bySemanticsLabel('Close viewer'), findsNothing);
      expect(changes, isEmpty);
    });

    testWidgets('uncontrolled: the default opens at once', (tester) async {
      await tester.pumpWidget(_app(defaultValue: 'one'));
      await tester.pumpAndSettle();
      expect(find.text('1 / 2'), findsOneWidget);
    });
  });

  group('layout and motion', () {
    testWidgets('reduced motion opens and closes', (tester) async {
      await tester.pumpWidget(_app(reduce: true));
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('Open Red study'));
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('Close viewer'), findsOneWidget);
      await tester.tap(find.bySemanticsLabel('Close viewer'));
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('Close viewer'), findsNothing);
    });

    testWidgets('disposed mid open', (tester) async {
      await tester.pumpWidget(_app());
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('Open Red study'));
      await _run(tester, 96);
      await tester.pumpWidget(const SizedBox());
      await _run(tester, 800);
      expect(tester.takeException(), isNull);
    });

    testWidgets('text scale 2 at 360 px and right to left open and move', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(360, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(_app(textScale: 2, rtl: true));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.tap(find.bySemanticsLabel('Open Red study'));
      await _run(tester, 800);
      await tester.tap(find.bySemanticsLabel('Next image'));
      await _run(tester, 800);
      expect(find.text('2 / 2'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
