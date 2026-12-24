import 'dart:io';

import 'package:beui/src/motion/_stopwatch.dart';
import 'package:clock/clock.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('an app gets a stopwatch that does not follow the time of day', () {
    expect(beuiStopwatch().runtimeType, Stopwatch);
  });

  test('a replaced clock drives it', () {
    var now = DateTime(2026);
    withClock(Clock(() => now), () {
      final watch = beuiStopwatch()..start();
      now = now.add(const Duration(seconds: 3));
      expect(watch.elapsed, const Duration(seconds: 3));
    });
  });

  test('widgets measure elapsed time only through beuiStopwatch', () {
    final direct = [
      for (final file in Directory('lib').listSync(recursive: true))
        if (file is File &&
            file.path.endsWith('.dart') &&
            !file.path.endsWith('_stopwatch.dart') &&
            RegExp(
              r'clock\.stopwatch\(|\bStopwatch\(',
            ).hasMatch(file.readAsStringSync()))
          file.path,
    ];
    expect(direct, isEmpty);
  });
}
