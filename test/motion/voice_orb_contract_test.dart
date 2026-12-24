import 'package:beui/beui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support.dart';

/// Forces the orb's fallback copy, then pumps the frames that show it.
Future<void> _failOrb(
  WidgetTester tester,
  BeuiVoiceOrb orb, {
  List<ThemeExtension<dynamic>> extensions = const [],
}) async {
  BeuiVoiceOrb.debugLoadError = Object();
  addTearDown(() => BeuiVoiceOrb.debugLoadError = null);
  await tester.pumpWidget(beuiTestApp(orb, extensions: extensions));
  await pumpFrames(tester, 10);
}

void main() {
  group('BeuiVoiceOrb contract', () {
    testWidgets('the fallback reads the default English copy', (tester) async {
      await _failOrb(tester, const BeuiVoiceOrb());
      expect(find.text('Orb rendering unavailable'), findsOneWidget);
    });

    testWidgets('labels replace the fallback copy per instance', (
      tester,
    ) async {
      await _failOrb(
        tester,
        const BeuiVoiceOrb(labels: {'unavailable': 'Orb nicht verfügbar'}),
      );
      expect(find.text('Orb nicht verfügbar'), findsOneWidget);
    });

    testWidgets('the app provider replaces the fallback copy', (tester) async {
      await _failOrb(tester, const BeuiVoiceOrb());
      await tester.pumpWidget(
        beuiTestApp(
          BeuiLocaleProvider(
            messages: const {
              'voiceOrb': {'unavailable': 'Kugel fehlt'},
            },
            child: const BeuiVoiceOrb(),
          ),
        ),
      );
      await pumpFrames(tester, 10);
      expect(find.text('Kugel fehlt'), findsOneWidget);
    });

    testWidgets('a themed orbUnavailable wins over the default, and labels win '
        'over the theme', (tester) async {
      final theme = BeuiAgentTheme(
        strings: const BeuiAgentStrings().copyWith(
          orbUnavailable: 'Themed copy',
        ),
      );
      await _failOrb(tester, const BeuiVoiceOrb(), extensions: [theme]);
      expect(find.text('Themed copy'), findsOneWidget);

      await tester.pumpWidget(
        beuiTestApp(
          const BeuiVoiceOrb(labels: {'unavailable': 'Labelled copy'}),
          extensions: [theme],
        ),
      );
      await pumpFrames(tester, 10);
      expect(find.text('Labelled copy'), findsOneWidget);
      expect(find.text('Themed copy'), findsNothing);
    });
  });
}
