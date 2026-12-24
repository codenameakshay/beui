// Records the gallery. Run it through `tool/previews.dart`, or directly:
//
//   flutter test previews/record_test.dart --name '^switch$'
//
// Environment: BEUI_PREVIEWS_OUT (a folder), BEUI_PREVIEWS_GIF=0 (fingerprints
// only).
import 'dart:io';

import 'package:beui_example/explorer/catalog.dart';
import 'package:flutter_test/flutter_test.dart';

import 'recorder.dart';
import 'scenes.dart';

void main() {
  final env = Platform.environment;
  final out = Directory(env['BEUI_PREVIEWS_OUT'] ?? 'build/previews')
    ..createSync(recursive: true);
  for (final entry in kAllEntries) {
    if (isSoundPad(entry.slug)) continue;
    testWidgets(entry.slug, (tester) async {
      final scene = kScenes[entry.slug];
      expect(
        scene,
        isNotNull,
        reason: 'Add a scene for "${entry.slug}" to previews/scenes.dart',
      );
      await record(
        tester,
        entry,
        scene!,
        out,
        gif: env['BEUI_PREVIEWS_GIF'] != '0',
      );
    }, timeout: const Timeout(Duration(minutes: 5)));
  }
}
