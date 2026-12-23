import 'dart:async';

import 'package:beui/beui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Wraps a [BeuiFeedbackWidget] in a themed, bounded corner box. [reduce] forces
/// reduced motion.
Widget _app({
  FutureOr<void> Function(BeuiFeedbackData)? onSubmit,
  void Function(Object, StackTrace)? onSubmitError,
  bool reduce = false,
  bool showSentiment = false,
  bool accessibleNavigation = false,
}) {
  // A device-frame surface tall enough for the open form to render fully (the
  // component anchors itself to a corner and grows upward out of it).
  Widget child = Center(
    child: SizedBox(
      width: 380,
      height: 460,
      child: Stack(
        children: [
          Positioned.fill(
            child: BeuiFeedbackWidget(
              onSubmit: onSubmit,
              onSubmitError: onSubmitError,
              showSentiment: showSentiment,
            ),
          ),
        ],
      ),
    ),
  );
  if (accessibleNavigation) {
    final inner = child;
    child = Builder(
      builder: (context) => MediaQuery(
        data: MediaQuery.of(context).copyWith(accessibleNavigation: true),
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
  return MaterialApp(
    theme: BeuiTextTheme.trackingNormal(
      ThemeData.light().copyWith(extensions: [BeuiColors.light()]),
    ),
    home: Scaffold(body: child),
  );
}

Finder _trigger() => find.byIcon(LucideIcons.message_square);

void main() {
  group('BeuiFeedbackWidget interaction', () {
    for (final reduce in [false, true]) {
      for (final closeLabel in ['Cancel', 'Close']) {
        testWidgets('$closeLabel clears draft before reopen, reduce=$reduce', (
          tester,
        ) async {
          final received = <String>[];
          await tester.pumpWidget(
            _app(
              reduce: reduce,
              onSubmit: (data) => received.add(data.message),
            ),
          );
          await tester.tap(_trigger());
          await tester.pumpAndSettle();
          await tester.enterText(find.byType(TextField), 'Discard this draft');
          await tester.pump();
          await tester.tap(
            closeLabel == 'Close'
                ? find.bySemanticsLabel('Close')
                : find.text('Cancel'),
          );
          await tester.pumpAndSettle();
          await tester.tap(_trigger());
          await tester.pumpAndSettle();
          expect(
            tester.widget<TextField>(find.byType(TextField)).controller!.text,
            '',
          );
          expect(
            tester
                .widget<BeuiStatefulButton>(find.byType(BeuiStatefulButton))
                .onPressed,
            isNull,
          );
          await tester.enterText(find.byType(TextField), 'New feedback');
          await tester.pump();
          await tester.tap(find.byType(BeuiStatefulButton));
          await tester.pump();
          expect(received, ['New feedback']);
        });
      }
    }
    testWidgets('tap trigger morphs into the form', (tester) async {
      await tester.pumpWidget(_app());
      expect(_trigger(), findsOneWidget);
      expect(find.byType(TextField), findsNothing);

      await tester.tap(_trigger());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500)); // morph + focus

      expect(find.byType(TextField), findsOneWidget);
      expect(find.text('Cancel'), findsOneWidget);
      expect(find.text('Submit'), findsOneWidget);
    });

    testWidgets('submit calls onSubmit and shows the success view', (
      tester,
    ) async {
      String? received;
      await tester.pumpWidget(
        _app(onSubmit: (data) => received = data.message),
      );

      await tester.tap(_trigger());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      await tester.enterText(find.byType(TextField), 'Love it');
      await tester.pump();

      await tester.tap(find.byType(BeuiStatefulButton));
      await tester.pump(); // sending → await resolves
      await tester.pump(const Duration(milliseconds: 600)); // sent view

      expect(received, 'Love it');
      expect(find.text('Thanks!'), findsOneWidget);
    });

    testWidgets(
      'empty and whitespace messages disable submit until text exists',
      (tester) async {
        final received = <String>[];
        await tester.pumpWidget(
          _app(onSubmit: (data) => received.add(data.message)),
        );

        await tester.tap(_trigger());
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
        expect(
          tester
              .widget<BeuiStatefulButton>(find.byType(BeuiStatefulButton))
              .onPressed,
          isNull,
        );
        await tester.enterText(find.byType(TextField), ' \n ');
        await tester.pump();
        expect(
          tester
              .widget<BeuiStatefulButton>(find.byType(BeuiStatefulButton))
              .onPressed,
          isNull,
        );
        await tester.tap(find.byType(BeuiStatefulButton), warnIfMissed: false);
        await tester.pump(const Duration(milliseconds: 300));

        expect(received, isEmpty);
        expect(find.text('Thanks!'), findsNothing);
        expect(
          find.text('Write a little about what happened first.'),
          findsNothing,
        );

        await tester.enterText(find.byType(TextField), 'ok');
        await tester.pump();
        await tester.tap(find.byType(BeuiStatefulButton));
        await tester.pump();
        expect(received, ['ok']);
      },
    );

    testWidgets('closing discards the draft before reopening', (tester) async {
      await tester.pumpWidget(_app(onSubmit: (_) {}));

      await tester.tap(_trigger());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      await tester.enterText(find.byType(TextField), 'half-written report');
      await tester.pump();

      await tester.tapAt(const Offset(10, 10));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byType(TextField), findsNothing);

      await tester.tap(_trigger());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        '',
      );
      expect(
        tester
            .widget<BeuiStatefulButton>(find.byType(BeuiStatefulButton))
            .onPressed,
        isNull,
      );

      await tester.enterText(find.byType(TextField), 'new report');
      await tester.pump();
      await tester.tap(find.byType(BeuiStatefulButton));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.text('Thanks!'), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 2000));
      await tester.tap(_trigger());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('half-written report'), findsNothing);
    });

    testWidgets('Escape closes and discards the draft', (tester) async {
      await tester.pumpWidget(_app(onSubmit: (_) {}));
      await tester.tap(_trigger());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      await tester.enterText(find.byType(TextField), 'keep me');
      await tester.pump();

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byType(TextField), findsNothing);

      await tester.tap(_trigger());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        '',
      );
      expect(
        tester
            .widget<BeuiStatefulButton>(find.byType(BeuiStatefulButton))
            .onPressed,
        isNull,
      );
    });

    testWidgets('the success view holds while a screen reader is active', (
      tester,
    ) async {
      await tester.pumpWidget(
        _app(onSubmit: (_) {}, accessibleNavigation: true),
      );
      await tester.tap(_trigger());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      await tester.enterText(find.byType(TextField), 'Nice');
      await tester.pump();
      await tester.tap(find.byType(BeuiStatefulButton));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.text('Thanks!'), findsOneWidget);

      // Well past the 1.6s auto-dismiss: the confirmation must not vanish
      // before it has finished being announced.
      await tester.pump(const Duration(seconds: 3));
      expect(find.text('Thanks!'), findsOneWidget);
    });

    testWidgets('sentiment is off by default', (tester) async {
      await tester.pumpWidget(_app(onSubmit: (_) {}));
      await tester.tap(_trigger());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      // Off by default, for fidelity with the source, which has no rating.
      expect(find.text('Good'), findsNothing);
      expect(find.text('How was your experience?'), findsNothing);
    });

    testWidgets('opted-in sentiment rides along with the message', (
      tester,
    ) async {
      BeuiFeedbackData? received;
      await tester.pumpWidget(
        _app(onSubmit: (d) => received = d, showSentiment: true),
      );
      await tester.tap(_trigger());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('Good'), findsOneWidget);

      await tester.tap(find.text('Good'));
      await tester.pump();
      await tester.enterText(find.byType(TextField), 'Smooth');
      await tester.pump();
      await tester.tap(find.byType(BeuiStatefulButton));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));

      expect(received?.sentiment, BeuiFeedbackSentiment.positive);
      expect(received?.message, 'Smooth');
    });

    testWidgets('close and trigger are keyboard-activatable', (tester) async {
      await tester.pumpWidget(_app(onSubmit: (_) {}));
      final semantics = tester.ensureSemantics();

      // Both carry button semantics with a name and a tap action — the
      // contract the bare GestureDetectors they replaced never had.
      expect(
        tester.getSemantics(find.bySemanticsLabel('Help us improve')),
        matchesSemantics(
          isButton: true,
          hasTapAction: true,
          hasFocusAction: true,
          isFocusable: true,
          // Reports its enabled state, as every press-target button does.
          hasEnabledState: true,
          isEnabled: true,
          label: 'Help us improve',
        ),
      );

      await tester.tap(_trigger());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.bySemanticsLabel('Close'), findsOneWidget);
      expect(
        tester.getSemantics(find.bySemanticsLabel('Close')),
        matchesSemantics(
          isButton: true,
          hasTapAction: true,
          hasFocusAction: true,
          isFocusable: true,
          hasEnabledState: true,
          isEnabled: true,
          label: 'Close',
        ),
      );
      semantics.dispose();
    });

    testWidgets('a thrown submit routes to the retry view', (tester) async {
      final semantics = tester.ensureSemantics();
      Object? reportedError;
      final messages = <String>[];
      await tester.pumpWidget(
        _app(
          onSubmit: (data) {
            messages.add(data.message);
            if (messages.length == 1) throw StateError('nope');
          },
          onSubmitError: (error, _) => reportedError = error,
        ),
      );

      await tester.tap(_trigger());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      await tester.enterText(find.byType(TextField), 'Broken');
      await tester.pump();

      await tester.tap(find.byType(BeuiStatefulButton));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      expect(find.text('Something went wrong'), findsOneWidget);
      expect(find.text('Try again'), findsOneWidget);
      expect(
        tester.getSemantics(find.bySemanticsLabel('Try again')),
        matchesSemantics(
          isButton: true,
          hasTapAction: true,
          hasFocusAction: true,
          isFocusable: true,
          hasEnabledState: true,
          isEnabled: true,
          label: 'Try again',
        ),
      );
      expect(
        reportedError,
        isA<StateError>(),
        reason: 'onSubmitError must be told about the thrown error',
      );
      await tester.tap(find.bySemanticsLabel('Try again'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(messages, ['Broken', 'Broken']);
      expect(find.text('Thanks!'), findsOneWidget);
      await tester.pump(const Duration(seconds: 3));
      semantics.dispose();
    });

    testWidgets(
      'a thrown submit without onSubmitError reports through FlutterError',
      (tester) async {
        final originalOnError = FlutterError.onError;
        FlutterErrorDetails? reported;
        FlutterError.onError = (details) => reported = details;
        addTearDown(() => FlutterError.onError = originalOnError);

        await tester.pumpWidget(
          _app(onSubmit: (_) => throw StateError('nope')),
        );

        await tester.tap(_trigger());
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
        await tester.enterText(find.byType(TextField), 'Broken');
        await tester.pump();

        await tester.tap(find.byType(BeuiStatefulButton));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));

        expect(find.text('Something went wrong'), findsOneWidget);
        expect(
          reported?.exception,
          isA<StateError>(),
          reason:
              'without onSubmitError the error must not be swallowed '
              'silently — it goes through FlutterError.reportError',
        );
      },
    );

    testWidgets('success view auto-dismisses back to the trigger', (
      tester,
    ) async {
      await tester.pumpWidget(_app(onSubmit: (_) {}));

      await tester.tap(_trigger());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      await tester.enterText(find.byType(TextField), 'Done');
      await tester.pump();
      await tester.tap(find.byType(BeuiStatefulButton));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.text('Thanks!'), findsOneWidget);

      // SUCCESS_DURATION_MS (1.6s) + close morph.
      await tester.pump(const Duration(milliseconds: 1800));
      await tester.pump(const Duration(milliseconds: 400));

      expect(find.text('Thanks!'), findsNothing);
      expect(_trigger(), findsOneWidget);
    });
  });

  group('BeuiFeedbackWidget motion fidelity', () {
    testWidgets('content morph blurs under normal motion', (tester) async {
      // The open (trigger→form) blur resolves within a single frame, so exercise
      // the inner view swap (form → sent), which morphs with a 4px blur-up over
      // ~240ms and is reliably observable mid-transition.
      await tester.pumpWidget(_app(onSubmit: (_) {}));
      await tester.tap(_trigger());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500)); // form shown
      await tester.enterText(find.byType(TextField), 'Nice');
      await tester.pump();

      await tester.tap(find.byType(BeuiStatefulButton));
      await tester.pump(); // sending → onSubmit resolves, view begins swapping
      await tester.pump(const Duration(milliseconds: 30)); // mid view-swap

      expect(find.byType(ImageFiltered), findsWidgets);
      expect(find.byType(AnimatedSize), findsWidgets);

      await tester.pump(const Duration(milliseconds: 600)); // land on sent view
    });

    testWidgets('reduced motion drops the morph blur', (tester) async {
      await tester.pumpWidget(_app(reduce: true));
      await tester.tap(_trigger());
      await tester.pump(const Duration(milliseconds: 100)); // mid-morph

      expect(find.byType(ImageFiltered), findsNothing);
    });

    testWidgets('reduced motion still reaches the success view', (
      tester,
    ) async {
      await tester.pumpWidget(_app(reduce: true, onSubmit: (_) {}));

      await tester.tap(_trigger());
      await tester.pump(const Duration(milliseconds: 100));
      await tester.enterText(find.byType(TextField), 'Quick');
      await tester.pump();
      await tester.tap(find.byType(BeuiStatefulButton));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('Thanks!'), findsOneWidget);
    });
  });

  testWidgets('rest-state golden (collapsed trigger)', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: BeuiTextTheme.trackingNormal(
          ThemeData.light().copyWith(extensions: [BeuiColors.light()]),
        ),
        home: Scaffold(
          body: Center(
            child: SizedBox(
              key: const ValueKey('feedback-box'),
              width: 200,
              height: 160,
              child: const Stack(
                children: [Positioned.fill(child: BeuiFeedbackWidget())],
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await expectLater(
      find.byKey(const ValueKey('feedback-box')),
      matchesGoldenFile('goldens/beui_feedback_widget.png'),
    );
  });
}
