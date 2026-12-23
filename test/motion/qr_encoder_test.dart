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

  // The standard's byte capacity of every version, 1 to 40. It is the raw size
  // less the error correction, so a wrong entry in a block table shows.
  const capacity = {
    QrEcc.low:
        '17 32 53 78 106 134 154 192 230 271 321 367 425 458 520 586 644 '
        '718 792 858 929 1003 1091 1171 1273 1367 1465 1528 1628 1732 1840 '
        '1952 2068 2188 2303 2431 2563 2699 2809 2953',
    QrEcc.medium:
        '14 26 42 62 84 106 122 152 180 213 251 287 331 362 412 450 504 '
        '560 624 666 711 779 857 911 997 1059 1125 1190 1264 1370 1452 '
        '1538 1628 1722 1809 1911 1989 2099 2213 2331',
    QrEcc.quartile:
        '11 20 32 46 60 74 86 108 130 151 177 203 241 258 292 322 364 394 '
        '442 482 509 565 611 661 715 751 805 868 908 982 1030 1112 1168 '
        '1228 1283 1351 1423 1499 1579 1663',
    QrEcc.high:
        '7 14 24 34 44 58 64 84 98 119 137 155 177 194 220 250 280 310 338 '
        '382 403 439 461 511 535 593 625 658 698 742 790 842 898 958 983 '
        '1051 1093 1139 1219 1273',
  };
  for (final MapEntry(key: ecc, value: sizes) in capacity.entries) {
    test('every version holds what the standard says: ${ecc.name}', () {
      final bytes = sizes.split(' ').map(int.parse).toList();
      expect(bytes, hasLength(40));
      int version(int length) =>
          encodeQrBytes('x' * length, ecc: ecc, mask: 0).version;
      for (final (index, size) in bytes.indexed) {
        expect(version(size), index + 1);
        if (index < 39) expect(version(size + 1), index + 2);
      }
      expect(() => version(bytes.last + 1), throwsArgumentError);
    });
  }
}
