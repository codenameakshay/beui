import 'package:beui/beui.dart';
import 'package:beui/src/motion/card_folder.dart' show beuiCardFolderMessages;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support.dart';

Widget _folder({
  bool open = false,
  String? semanticLabel,
  String? actionLabel,
  VoidCallback? onAction,
  BeuiMessages? labels,
}) {
  return beuiTestApp(
    SizedBox(
      width: 384,
      child: BeuiCardFolder(
        title: 'Visa',
        cardNumber: '4242 4242 4242 4242',
        expiry: '08/29',
        cvv: '123',
        card: const ColoredBox(color: Colors.indigo),
        defaultOpen: open,
        semanticLabel: semanticLabel,
        actionLabel: actionLabel,
        onAction: onAction,
        labels: labels,
      ),
    ),
  );
}

void main() {
  test('messages map carries every source key in English', () {
    expect(beuiCardFolderMessages, {
      'open': 'Open {title}, card ending in {lastFour}, expires {expiry}',
      'close': 'Close {title}, card ending in {lastFour}, expires {expiry}',
      'showDetails': 'Show card details',
      'hideDetails': 'Hide card details',
      'expiry': 'Expiry',
      'cvv': 'CVV',
      'actions': 'Open actions for {title}',
    });
  });

  testWidgets('labels map fills the folder name with the placeholders', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      _folder(
        labels: {
          'open': 'Karte {title} öffnen, endet auf {lastFour}, gültig {expiry}',
        },
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.bySemanticsLabel('Karte Visa öffnen, endet auf 4242, gültig 08/29'),
      findsOneWidget,
    );
    handle.dispose();
  });

  testWidgets('labels map translates the expiry and CVV captions', (
    tester,
  ) async {
    await tester.pumpWidget(
      _folder(labels: {'expiry': 'Ablauf', 'cvv': 'Prüfnummer'}),
    );
    await tester.pumpAndSettle();

    expect(find.text('ABLAUF'), findsOneWidget);
    expect(find.text('PRÜFNUMMER'), findsOneWidget);
    expect(find.text('EXPIRY'), findsNothing);
  });

  testWidgets('labels map translates the actions button name', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      _folder(onAction: () {}, labels: {'actions': 'Aktionen für {title}'}),
    );
    await tester.pumpAndSettle();

    expect(find.bySemanticsLabel('Aktionen für Visa'), findsOneWidget);
    handle.dispose();
  });

  testWidgets('a direct semanticLabel wins over the labels map', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      _folder(
        semanticLabel: 'Direct name',
        labels: {'open': 'From map {title}'},
      ),
    );
    await tester.pumpAndSettle();

    expect(find.bySemanticsLabel('Direct name'), findsOneWidget);
    expect(find.bySemanticsLabel('From map Visa'), findsNothing);
    handle.dispose();
  });

  testWidgets('locale provider translates the details toggle name', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      beuiTestApp(
        const BeuiLocaleProvider(
          messages: {
            'cardFolder': {'showDetails': 'Details zeigen'},
          },
          child: SizedBox(
            width: 384,
            child: BeuiCardFolder(
              title: 'Visa',
              cardNumber: '4242424242424242',
              expiry: '08/29',
              cvv: '123',
              card: ColoredBox(color: Colors.indigo),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.bySemanticsLabel('Details zeigen'), findsOneWidget);
    handle.dispose();
  });

  testWidgets('the details panel is out of focus and semantics while open', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(_folder(open: true));
    await tester.pumpAndSettle();

    expect(find.bySemanticsLabel('Show card details'), findsNothing);
    expect(
      find.byWidgetPredicate(
        (widget) => widget is ExcludeFocus && widget.excluding,
      ),
      findsOneWidget,
    );
    handle.dispose();
  });

  testWidgets('nothing overflows on a narrow screen with large text', (
    tester,
  ) async {
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(
          size: Size(800, 600),
          textScaler: TextScaler.linear(2),
        ),
        child: Builder(
          builder: (context) => MaterialApp(
            theme: ThemeData.light().copyWith(extensions: [BeuiColors.light()]),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: const TextScaler.linear(2)),
              child: child!,
            ),
            home: const Scaffold(
              body: Center(
                child: SizedBox(
                  width: 328,
                  child: BeuiCardFolder(
                    title: 'Visa Gold Business',
                    cardNumber: '4242 4242 4242 4242',
                    expiry: '08/29',
                    cvv: '123',
                    card: ColoredBox(color: Colors.indigo),
                    defaultDetailsVisible: true,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    final folder = tester.getRect(find.byType(BeuiCardFolder));
    for (final text in ['Expiry'.toUpperCase(), '08/29']) {
      final box = tester.getRect(find.text(text));
      expect(folder.contains(box.topLeft), isTrue);
      expect(folder.contains(box.bottomRight), isTrue);
    }
  });
}
