// CSS defines the length of `filter: blur()` and `backdrop-filter: blur()` as
// the standard deviation itself, so the two numbers are the same.
import 'dart:io';

import 'package:beui/beui.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('a CSS blur length is the sigma', () {
    expect(beuiBlurSigma(8), 8);
    expect(beuiBlurSigma(0), 0);
  });

  test('no component halves a blur by hand', () {
    final halved = RegExp(
      r'[bB]lur\w*\s*/\s*2\b|sigma\s*(≈|→|=)\s*\S+\s*/\s*2',
    );
    final bad = [
      for (final file in Directory('lib/src').listSync(recursive: true))
        if (file is File && file.path.endsWith('.dart'))
          for (final (index, line) in file.readAsLinesSync().indexed)
            if (halved.hasMatch(line)) '${file.path}:${index + 1} $line',
    ];
    expect(bad, isEmpty);
  });
}
