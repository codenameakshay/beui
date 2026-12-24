// Keeps the recorded previews complete: every gallery entry has a scene, and
// the README shows all of them for the version being released.
//
// After changing the catalog or the version: `dart tool/previews.dart readme`.
import 'dart:io';
import 'dart:typed_data';

import 'package:beui_example/explorer/catalog.dart';
import 'package:flutter_test/flutter_test.dart';

import '../previews/readme.dart';
import '../previews/recorder.dart';
import '../previews/scenes.dart';

void main() {
  test('every gallery entry has a scene, and no scene is left over', () {
    final expected = {
      for (final entry in kAllEntries)
        if (!isSoundPad(entry.slug)) entry.slug,
    };
    expect(
      expected.difference(kScenes.keys.toSet()),
      isEmpty,
      reason: 'Add these to example/previews/scenes.dart',
    );
    expect(kScenes.keys.toSet().difference(expected), isEmpty);
  });

  test('the README gallery matches the catalog and the version', () {
    final version = RegExp(
      r'^version: (\S+)',
      multiLine: true,
    ).firstMatch(File('../pubspec.yaml').readAsStringSync())!.group(1)!;
    final file = File('../README.md');
    final readme = file.readAsStringSync();
    final expected = withGallery(readme, version);
    if (autoUpdateGoldenFiles) {
      file.writeAsStringSync(expected);
      return;
    }
    expect(
      readme == expected,
      isTrue,
      reason: 'Run `dart tool/previews.dart readme` and commit README.md',
    );
  });

  test('changes to the high bits of two pixels do not cancel out', () {
    String print(List<int> pixels) =>
        fingerprint(Uint8List.sublistView(Uint32List.fromList(pixels)));
    expect(print([0x80000001, 0x80000002]), isNot(print([1, 2])));
  });
}
