// Shared helpers for the casino widget tests.
import 'package:beui/src/theme/beui_colors.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// A themed host with a bounded width, the way a card sits in an app.
Widget casinoTestHost(
  Widget child, {
  bool disableAnimations = false,
  Brightness brightness = Brightness.light,
  double width = 360,
}) {
  return MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: ThemeData(
      brightness: brightness,
      fontFamily: 'Arial',
      extensions: [BeuiColors.of(BeuiColorTheme.defaultMono, brightness)],
    ),
    home: MediaQuery(
      data: MediaQueryData(
        size: const Size(400, 900),
        disableAnimations: disableAnimations,
      ),
      child: Scaffold(
        body: Center(
          child: SizedBox(width: width, child: child),
        ),
      ),
    ),
  );
}

/// Pumps 16ms frames for [ms] of fake time, the way a real frame loop runs.
Future<void> casinoRunFrames(WidgetTester tester, int ms) async {
  for (var t = 0; t < ms; t += 16) {
    await tester.pump(const Duration(milliseconds: 16));
  }
}

/// Waits real time. The press guard reads the wall clock, which fake pumps do
/// not advance, so a second press needs this.
Future<void> casinoRealDelay(WidgetTester tester, [int ms = 450]) =>
    tester.runAsync(() => Future<void>.delayed(Duration(milliseconds: ms)));

/// Presses Tab until [isFocused] holds, the way a keyboard user reaches a
/// control. Fails the test if it never gets there.
Future<void> casinoTabUntil(
  WidgetTester tester,
  bool Function() isFocused, {
  int max = 12,
}) async {
  for (var i = 0; i < max && !isFocused(); i++) {
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
  }
  expect(isFocused(), isTrue, reason: 'Tab never reached the control');
}

/// Whether the primary focus sits inside a widget of type [T].
bool casinoFocusIsIn<T extends Widget>() {
  final context = FocusManager.instance.primaryFocus?.context;
  return context != null && context.findAncestorWidgetOfExactType<T>() != null;
}
