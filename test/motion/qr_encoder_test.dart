import 'dart:convert';
import 'dart:io';

import 'package:beui/src/motion/_qr_encoder.dart';
import 'package:flutter_test/flutter_test.dart';

/// Reference symbols made by uqr 0.1.3, a second QR implementation, for the
/// same text, level and mask, one JSON object per file with the rows in it.
///
/// Covers versions 1, 2, 8, 10, 26 and 40; all four levels; the version
/// information (7 and up), the 16-bit byte count (10 and up); and every mask.
Future<void> main() async {
  final files =
      Directory('test/fixtures/qr')
          .listSync()
          .whereType<File>()
          .where((file) => file.path.endsWith('.json'))
          .toList()
        ..sort((a, b) => a.path.compareTo(b.path));

  test('the reference fixtures are present', () {
    expect(files.length, greaterThanOrEqualTo(15));
  });

  for (final file in files) {
    final name = file.uri.pathSegments.last.replaceAll('.json', '');
    test('matches the reference symbol: $name', () {
      final lines = file.readAsLinesSync();
      final header = jsonDecode(lines.first) as Map<String, dynamic>;
      final rows = (header['rows'] as List<dynamic>).cast<String>();
      final ecc = QrEcc.values.firstWhere(
        (level) => level.name[0].toUpperCase() == header['ecc'] as String,
      );
      final forced = header['forced'] as int;
      final symbol = encodeQrBytes(
        header['text'] as String,
        ecc: ecc,
        mask: forced,
      );

      expect(symbol.version, header['version'], reason: 'version');
      expect(symbol.size, header['size'], reason: 'size');
      expect(symbol.mask, header['mask'], reason: 'mask');
      expect(rows.length, symbol.size);
      for (var y = 0; y < symbol.size; y++) {
        final expected = rows[y];
        final actual = StringBuffer();
        for (var x = 0; x < symbol.size; x++) {
          actual.write(symbol.isDark(x, y) ? '1' : '0');
        }
        expect(actual.toString(), expected, reason: 'row $y');
      }
    });
  }

  test('a symbol that is too long for version 40 is refused', () {
    expect(
      () => encodeQrBytes('x' * 3000, ecc: QrEcc.high),
      throwsArgumentError,
    );
  });
}
