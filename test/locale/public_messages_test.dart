import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Every default string map is public, as the source exports each of its own,
/// so an app can see what there is to translate.
void main() {
  test('each messages map is exported from the barrel', () {
    final barrel = File('lib/beui.dart').readAsStringSync();
    final declaration = RegExp(
      r'^const (?:Map<String, String> |BeuiMessages )?(\w*[mM]essages) =',
      multiLine: true,
    );
    final missing = <String>[];
    for (final entity in Directory('lib/src').listSync(recursive: true)) {
      if (entity is! File || !entity.path.endsWith('.dart')) continue;
      final path = entity.path.substring('lib/'.length);
      for (final match in declaration.allMatches(entity.readAsStringSync())) {
        final name = match.group(1)!;
        final export = RegExp(
          "export '${RegExp.escape(path)}'([^;]*);",
        ).firstMatch(barrel);
        final shown =
            export != null &&
            (!export.group(1)!.contains('show') ||
                RegExp('\\b$name\\b').hasMatch(export.group(1)!));
        // The wallet card's file exports its own on the way.
        final viaWallet =
            name == 'beuiWalletCardMessages' && barrel.contains(name);
        if (name.startsWith('_') || !(shown || viaWallet)) {
          missing.add('$path: $name');
        }
      }
    }
    expect(missing, isEmpty);
  });
}
