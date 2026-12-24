import 'dart:async';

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

/// The focus-holding control a finder sits in: the nearest focusable above it.
Finder _controlOf(Finder inner) =>
    find.ancestor(of: inner, matching: find.byType(FocusableActionDetector));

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

/// The trigger: the one control named by the title while the panel is shut.
Finder get _trigger => find.bySemanticsLabel('Help us improve');

Widget _app({
  FutureOr<void> Function(BeuiFeedbackData)? onSubmit,
  void Function(Object, StackTrace)? onSubmitError,
  bool showSentiment = false,
  BeuiMessages? labels,
  String? title,
  String? placeholder,
  bool reduce = false,
  double? textScale,
  bool rtl = false,
  double width = 380,
  double height = 460,
}) {
  Widget child = Center(
    child: SizedBox(
      width: width,
      height: height,
      child: Stack(
        children: [
          Positioned.fill(
            child: BeuiFeedbackWidget(
              onSubmit: onSubmit,
              onSubmitError: onSubmitError,
              showSentiment: showSentiment,
              labels: labels,
              title: title,
              placeholder: placeholder,
            ),
          ),
        ],
      ),
    ),
  );
  if (textScale != null) {
    final inner = child;
    child = Builder(
      builder: (context) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: TextScaler.linear(textScale)),
        child: inner,
      ),
    );
  }
  if (reduce) {
    final inner = child;
    child = Builder(
      builder: (context) => MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: true),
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
    home: Scaffold(body: child),
  );
}

void main() {
  group('messages', () {
    const labels = {
      'title': 'Tell us more',
      'placeholder': 'Type here',
      'close': 'Dismiss',
      'cancel': 'Later',
      'submit': 'Send it',
      'sending': 'Working',
      'sentTitle': 'Got it',
      'sentDescription': 'We read every note.',
      'errorTitle': 'Could not send',
      'errorDescription': 'Check the connection.',
      'retry': 'Again',
    };

    testWidgets('labels name every string the panel shows', (tester) async {
      final semantics = tester.ensureSemantics();
      final messages = <String>[];
      await tester.pumpWidget(
        _app(
          labels: labels,
          onSubmit: (_) async {
            messages.add('sent');
            throw StateError('boom');
          },
          onSubmitError: (_, _) {},
        ),
      );
      await tester.tap(find.bySemanticsLabel('Tell us more'));
      await _run(tester, 600);
      expect(find.text('Tell us more'), findsOneWidget);
      expect(find.bySemanticsLabel('Dismiss'), findsOneWidget);
      expect(find.text('Later'), findsOneWidget);
      expect(find.bySemanticsLabel('Send it'), findsWidgets);
      expect(find.text('Type here'), findsOneWidget);

      await tester.enterText(find.byType(TextField), 'hello');
      await _run(tester, 300);
      await tester.tap(find.bySemanticsLabel('Send it'));
      await _run(tester, 300);
      expect(messages, ['sent']);
      expect(find.text('Could not send'), findsOneWidget);
      expect(find.text('Check the connection.'), findsOneWidget);
      expect(find.text('Again'), findsOneWidget);
      semantics.dispose();
    });

    testWidgets('a provider sets the strings; labels win over it', (
      tester,
    ) async {
      await tester.pumpWidget(
        BeuiLocaleProvider(
          messages: const {
            'feedbackWidget': {'cancel': 'Nein', 'close': 'Schließen'},
          },
          child: _app(labels: const {'cancel': 'Abbrechen'}),
        ),
      );
      await tester.tap(_trigger);
      await _run(tester, 600);
      expect(find.text('Abbrechen'), findsOneWidget);
      expect(find.text('Nein'), findsNothing);
      expect(find.bySemanticsLabel('Schließen'), findsOneWidget);
    });

    testWidgets('a title or placeholder passed directly wins over labels', (
      tester,
    ) async {
      await tester.pumpWidget(
        _app(
          title: 'Direct',
          placeholder: 'Direct hint',
          labels: const {'title': 'From labels', 'placeholder': 'Labels hint'},
        ),
      );
      await tester.tap(find.bySemanticsLabel('Direct'));
      await _run(tester, 600);
      expect(find.text('Direct'), findsOneWidget);
      expect(find.text('From labels'), findsNothing);
      expect(find.text('Direct hint'), findsOneWidget);
      expect(find.text('Labels hint'), findsNothing);
    });

    testWidgets('headings are medium weight', (tester) async {
      await tester.pumpWidget(_app());
      await tester.tap(_trigger);
      await _run(tester, 600);
      expect(
        tester.widget<Text>(find.text('Help us improve')).style!.fontWeight,
        FontWeight.w500,
      );
    });
  });

  group('keyboard', () {
    testWidgets('Enter opens, typing and Tab to Submit, Enter sends', (
      tester,
    ) async {
      final sent = <String>[];
      await tester.pumpWidget(_app(onSubmit: (d) => sent.add(d.message)));
      await _tabTo(tester, _controlOf(_trigger));
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await _run(tester, 600);
      expect(find.text('Help us improve'), findsOneWidget);
      // The field takes focus as the panel opens.
      await tester.enterText(find.byType(TextField), 'typed by keyboard');
      await _run(tester, 100);
      await _tabTo(tester, _controlOf(find.text('Submit')));
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await _run(tester, 400);
      expect(sent, ['typed by keyboard']);
      expect(find.text('Thanks!'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('Escape closes and gives focus back to the trigger', (
      tester,
    ) async {
      await tester.pumpWidget(_app());
      await _tabTo(tester, _controlOf(_trigger));
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await _run(tester, 600);
      // Something is open before it is asserted to close.
      expect(find.text('Help us improve'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await _run(tester, 600);
      expect(find.byType(TextField), findsNothing);
      expect(_focusedWithin(_controlOf(_trigger)), isTrue);
    });

    testWidgets('Cancel closes by keyboard, and its trigger takes focus', (
      tester,
    ) async {
      await tester.pumpWidget(_app());
      await _tabTo(tester, _controlOf(_trigger));
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await _run(tester, 600);
      await _tabTo(tester, _controlOf(find.text('Cancel')));
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await _run(tester, 600);
      expect(find.byType(TextField), findsNothing);
      expect(_focusedWithin(_controlOf(_trigger)), isTrue);
    });

    testWidgets('sentiment chips toggle by keyboard as well as pointer', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(_app(showSentiment: true));
      await tester.tap(_trigger);
      await _run(tester, 600);
      final good = find.bySemanticsLabel('Good');
      await _tabTo(tester, _controlOf(good));
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await _run(tester, 200);
      expect(
        tester.getSemantics(good),
        matchesSemantics(
          isButton: true,
          hasTapAction: true,
          hasFocusAction: true,
          isFocusable: true,
          isFocused: true,
          hasEnabledState: true,
          isEnabled: true,
          hasToggledState: true,
          isToggled: true,
        ),
      );
      await tester.tap(good);
      await _run(tester, 200);
      expect(
        tester.getSemantics(good),
        matchesSemantics(
          isButton: true,
          hasTapAction: true,
          hasFocusAction: true,
          isFocusable: true,
          isFocused: true,
          hasEnabledState: true,
          isEnabled: true,
          hasToggledState: true,
          isToggled: false,
        ),
      );
      semantics.dispose();
    });
  });

  group('pointer over every control', () {
    testWidgets('trigger, close, cancel and submit by pointer', (tester) async {
      final sent = <String>[];
      await tester.pumpWidget(_app(onSubmit: (d) => sent.add(d.message)));
      await tester.tap(_trigger);
      await _run(tester, 600);
      expect(find.byType(TextField), findsOneWidget);

      await tester.tap(find.bySemanticsLabel('Close'));
      await _run(tester, 600);
      expect(find.byType(TextField), findsNothing);

      await tester.tap(_trigger);
      await _run(tester, 600);
      await tester.tap(find.text('Cancel'));
      await _run(tester, 600);
      expect(find.byType(TextField), findsNothing);

      await tester.tap(_trigger);
      await _run(tester, 600);
      // Submit stays off until something is typed.
      await tester.enterText(find.byType(TextField), 'by pointer');
      await _run(tester, 100);
      await tester.tap(find.text('Submit'));
      await _run(tester, 400);
      expect(sent, ['by pointer']);
      expect(find.text('Thanks!'), findsOneWidget);
    });
  });

  group('sending', () {
    testWidgets('Escape and an outside tap do nothing while it sends', (
      tester,
    ) async {
      final completer = Completer<void>();
      await tester.pumpWidget(_app(onSubmit: (_) => completer.future));
      await tester.tap(_trigger);
      await _run(tester, 600);
      await tester.enterText(find.byType(TextField), 'slow send');
      await _run(tester, 100);
      await tester.tap(find.text('Submit'));
      await _run(tester, 400);
      // The send is in flight: the form is still up and busy.
      expect(find.byType(TextField), findsOneWidget);

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await _run(tester, 400);
      expect(find.byType(TextField), findsOneWidget);

      await tester.tapAt(const Offset(4, 4));
      await _run(tester, 400);
      expect(find.byType(TextField), findsOneWidget);

      completer.complete();
      await _run(tester, 400);
      expect(find.text('Thanks!'), findsOneWidget);
    });

    testWidgets('a rejected send keeps the draft and retries it', (
      tester,
    ) async {
      var calls = 0;
      final sent = <String>[];
      final errors = <Object>[];
      await tester.pumpWidget(
        _app(
          onSubmit: (d) {
            calls++;
            if (calls == 1) throw StateError('offline');
            sent.add(d.message);
          },
          onSubmitError: (error, _) => errors.add(error),
        ),
      );
      await tester.tap(_trigger);
      await _run(tester, 600);
      await tester.enterText(find.byType(TextField), 'keep me');
      await _run(tester, 100);
      await tester.tap(find.text('Submit'));
      await _run(tester, 400);
      expect(errors, hasLength(1));
      expect(find.text('Something went wrong'), findsOneWidget);

      await tester.tap(find.text('Try again'));
      await _run(tester, 400);
      expect(sent, ['keep me']);
      expect(find.text('Thanks!'), findsOneWidget);
    });

    testWidgets('the sent view closes itself after 1.6 s, focus to trigger', (
      tester,
    ) async {
      await tester.pumpWidget(_app(onSubmit: (_) {}));
      await _tabTo(tester, _controlOf(_trigger));
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await _run(tester, 600);
      await tester.enterText(find.byType(TextField), 'thanks');
      await _run(tester, 100);
      await tester.tap(find.text('Submit'));
      await _run(tester, 400);
      expect(find.text('Thanks!'), findsOneWidget);
      expect(
        tester.widget<Text>(find.text('Thanks!')).style!.fontWeight,
        FontWeight.w500,
      );
      await _run(tester, 1000);
      expect(find.text('Thanks!'), findsOneWidget);
      await _run(tester, 1000);
      expect(find.text('Thanks!'), findsNothing);
      expect(_focusedWithin(_controlOf(_trigger)), isTrue);
    });
  });

  group('layout and motion', () {
    testWidgets('reduced motion opens and closes at once', (tester) async {
      await tester.pumpWidget(_app(reduce: true));
      await tester.tap(_trigger);
      await tester.pump();
      expect(find.byType(TextField), findsOneWidget);
      await tester.tap(find.bySemanticsLabel('Close'));
      await tester.pump();
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsNothing);
    });

    testWidgets('disposed mid open and mid close', (tester) async {
      await tester.pumpWidget(_app());
      await tester.tap(_trigger);
      await _run(tester, 64);
      await tester.pumpWidget(const SizedBox());
      await _run(tester, 400);
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(_app());
      await tester.tap(_trigger);
      await _run(tester, 600);
      await tester.tap(find.bySemanticsLabel('Close'));
      await _run(tester, 48);
      await tester.pumpWidget(const SizedBox());
      await _run(tester, 400);
      expect(tester.takeException(), isNull);
    });

    testWidgets('text scale 2 at 360 px: the panel opens and fits', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(360, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        _app(textScale: 2, width: 328, height: 700, onSubmit: (_) {}),
      );
      await tester.tap(_trigger);
      await _run(tester, 600);
      expect(tester.takeException(), isNull);
      expect(find.text('Submit'), findsOneWidget);
    });

    testWidgets('Cancel and Submit sit side by side, then stack at 2x text', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(360, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      // The harness's usual 380px frame: the test font is wider than the real
      // one, so a phone-width frame would stack here at normal text.
      await tester.pumpWidget(_app(onSubmit: (_) {}));
      await tester.tap(_trigger);
      await _run(tester, 600);
      final side = tester.getTopLeft(find.text('Cancel')).dy;
      expect(tester.getTopLeft(find.text('Submit')).dy, side);

      await tester.pumpWidget(
        _app(textScale: 2, width: 328, height: 700, onSubmit: (_) {}),
      );
      await tester.pumpAndSettle();
      await tester.tap(_trigger);
      await _run(tester, 600);
      final top = tester.getTopLeft(find.text('Cancel')).dy;
      expect(tester.getTopLeft(find.text('Submit')).dy, greaterThan(top));
      expect(tester.takeException(), isNull);
    });

    testWidgets('right to left: the panel opens and the actions show', (
      tester,
    ) async {
      await tester.pumpWidget(_app(rtl: true));
      await tester.tap(_trigger);
      await _run(tester, 600);
      expect(tester.takeException(), isNull);
      expect(find.text('Cancel'), findsOneWidget);
      expect(find.text('Submit'), findsOneWidget);
    });
  });

  testWidgets('the timed close leaves focus where the user moved it', (
    tester,
  ) async {
    final elsewhere = FocusNode();
    addTearDown(elsewhere.dispose);
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.light().copyWith(extensions: [BeuiColors.light()]),
        home: Scaffold(
          body: Column(
            children: [
              TextField(focusNode: elsewhere),
              const Expanded(child: BeuiFeedbackWidget()),
            ],
          ),
        ),
      ),
    );
    await tester.tap(_trigger);
    await _run(tester, 600);
    await tester.enterText(find.byType(TextField).last, 'Nice');
    await tester.pump();
    await tester.tap(find.text('Submit'));
    await _run(tester, 200);
    elsewhere.requestFocus();
    await _run(tester, 2400);
    expect(find.text('Thanks!'), findsNothing);
    expect(elsewhere.hasFocus, isTrue);
  });
}
