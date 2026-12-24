/// A byte-mode QR code encoder (ISO/IEC 18004), for [BeuiQrCode].
///
/// Package-internal. Not exported from `lib/beui.dart`.
///
/// Byte mode, versions 1 to 40, all four correction levels and all eight
/// masks, scored by the standard's penalty rules. Nothing here is a runtime
/// dependency: the block tables below are the standard's own numbers.
library;

import 'dart:convert';
import 'dart:typed_data';

/// Error-correction levels, from the weakest to the strongest.
enum QrEcc {
  /// About 7% of the codewords can be restored.
  low,

  /// About 15% of the codewords can be restored. The default for [BeuiQrCode].
  medium,

  /// About 25% of the codewords can be restored.
  quartile,

  /// About 30% of the codewords can be restored.
  high,
}

/// A finished symbol, [size] modules square.
final class QrSymbol {
  const QrSymbol._(this.version, this.size, this.mask, this._dark);

  /// The version, 1 to 40, which sets the size.
  final int version;

  /// Width and height in modules, quiet zone excluded.
  final int size;

  /// The mask pattern the symbol was drawn with, 0 to 7.
  final int mask;

  final Uint8List _dark;

  /// Whether the module at column [x], row [y] is dark.
  bool isDark(int x, int y) => _dark[y * size + x] != 0;
}

/// Encodes [text] as UTF-8 bytes in byte mode.
///
/// [mask] of -1 picks the mask with the lowest penalty, the first one on a
/// tie. Throws [ArgumentError] when [text] does not fit in version 40.
QrSymbol encodeQrBytes(String text, {QrEcc ecc = QrEcc.medium, int mask = -1}) {
  assert(mask >= -1 && mask <= 7);
  final bytes = utf8.encode(text);
  var version = 1;
  for (; ; version++) {
    final used = 4 + _countBits(version) + bytes.length * 8;
    if (used <= _dataCodewords(version, ecc) * 8) break;
    if (version == 40) {
      throw ArgumentError.value(text, 'text', 'too long for a QR code');
    }
  }
  final data = _codewords(bytes, version, ecc);
  final symbol = _Symbol(version)..drawFunctionPatterns(ecc);
  symbol.drawCodewords(_interleave(data, version, ecc));
  var chosen = mask;
  if (chosen == -1) {
    var best = 1 << 30;
    for (var i = 0; i < 8; i++) {
      symbol
        ..applyMask(i)
        ..drawFormatBits(ecc, i);
      final penalty = symbol.penalty();
      if (penalty < best) {
        chosen = i;
        best = penalty;
      }
      symbol.applyMask(i);
    }
  }
  symbol
    ..applyMask(chosen)
    ..drawFormatBits(ecc, chosen);
  return QrSymbol._(
    version,
    symbol.size,
    chosen,
    Uint8List.fromList([for (final dark in symbol.modules) dark ? 1 : 0]),
  );
}

// Error-correction codewords per block, then the number of blocks: rows are
// L, M, Q and H, and each has versions 1 to 40 in order.
const List<List<int>> _eccPerBlock = [
  [
    7,
    10,
    15,
    20,
    26,
    18,
    20,
    24,
    30,
    18,
    20,
    24,
    26,
    30,
    22,
    24,
    28,
    30,
    28,
    28,
    28,
    28,
    30,
    30,
    26,
    28,
    30,
    30,
    30,
    30,
    30,
    30,
    30,
    30,
    30,
    30,
    30,
    30,
    30,
    30,
  ],
  [
    10,
    16,
    26,
    18,
    24,
    16,
    18,
    22,
    22,
    26,
    30,
    22,
    22,
    24,
    24,
    28,
    28,
    26,
    26,
    26,
    26,
    28,
    28,
    28,
    28,
    28,
    28,
    28,
    28,
    28,
    28,
    28,
    28,
    28,
    28,
    28,
    28,
    28,
    28,
    28,
  ],
  [
    13,
    22,
    18,
    26,
    18,
    24,
    18,
    22,
    20,
    24,
    28,
    26,
    24,
    20,
    30,
    24,
    28,
    28,
    26,
    30,
    28,
    30,
    30,
    30,
    30,
    28,
    30,
    30,
    30,
    30,
    30,
    30,
    30,
    30,
    30,
    30,
    30,
    30,
    30,
    30,
  ],
  [
    17,
    28,
    22,
    16,
    22,
    28,
    26,
    26,
    24,
    28,
    24,
    28,
    22,
    24,
    24,
    30,
    28,
    28,
    26,
    28,
    30,
    24,
    30,
    30,
    30,
    30,
    30,
    30,
    30,
    30,
    30,
    30,
    30,
    30,
    30,
    30,
    30,
    30,
    30,
    30,
  ],
];

const List<List<int>> _blocks = [
  [
    1,
    1,
    1,
    1,
    1,
    2,
    2,
    2,
    2,
    4,
    4,
    4,
    4,
    4,
    6,
    6,
    6,
    6,
    7,
    8,
    8,
    9,
    9,
    10,
    12,
    12,
    12,
    13,
    14,
    15,
    16,
    17,
    18,
    19,
    19,
    20,
    21,
    22,
    24,
    25,
  ],
  [
    1,
    1,
    1,
    2,
    2,
    4,
    4,
    4,
    5,
    5,
    5,
    8,
    9,
    9,
    10,
    10,
    11,
    13,
    14,
    16,
    17,
    17,
    18,
    20,
    21,
    23,
    25,
    26,
    28,
    29,
    31,
    33,
    35,
    37,
    38,
    40,
    43,
    45,
    47,
    49,
  ],
  [
    1,
    1,
    2,
    2,
    4,
    4,
    6,
    6,
    8,
    8,
    8,
    10,
    12,
    16,
    12,
    17,
    16,
    18,
    21,
    20,
    23,
    23,
    25,
    27,
    29,
    34,
    34,
    35,
    38,
    40,
    43,
    45,
    48,
    51,
    53,
    56,
    59,
    62,
    65,
    68,
  ],
  [
    1,
    1,
    2,
    4,
    4,
    4,
    5,
    6,
    8,
    8,
    11,
    11,
    16,
    16,
    18,
    16,
    19,
    21,
    25,
    25,
    25,
    34,
    30,
    32,
    35,
    37,
    40,
    42,
    45,
    48,
    51,
    54,
    57,
    60,
    63,
    66,
    70,
    74,
    77,
    81,
  ],
];

int _countBits(int version) => version <= 9 ? 8 : 16;

/// Raw data modules: every module that is not a function pattern.
int _rawModules(int version) {
  var result = (16 * version + 128) * version + 64;
  if (version >= 2) {
    final align = version ~/ 7 + 2;
    result -= (25 * align - 10) * align - 55;
    if (version >= 7) result -= 36;
  }
  return result;
}

int _dataCodewords(int version, QrEcc ecc) =>
    _rawModules(version) ~/ 8 -
    _eccPerBlock[ecc.index][version - 1] * _blocks[ecc.index][version - 1];

/// The data codewords: mode, count, data, terminator, padding.
List<int> _codewords(List<int> bytes, int version, QrEcc ecc) {
  final bits = <int>[];
  void append(int value, int count) {
    for (var i = count - 1; i >= 0; i--) {
      bits.add((value >>> i) & 1);
    }
  }

  append(4, 4); // byte mode
  append(bytes.length, _countBits(version));
  for (final byte in bytes) {
    append(byte, 8);
  }
  final capacity = _dataCodewords(version, ecc) * 8;
  append(0, capacity - bits.length < 4 ? capacity - bits.length : 4);
  append(0, (8 - bits.length % 8) % 8);
  for (var pad = 236; bits.length < capacity; pad ^= 236 ^ 17) {
    append(pad, 8);
  }
  final out = List<int>.filled(bits.length ~/ 8, 0);
  for (var i = 0; i < bits.length; i++) {
    out[i >>> 3] |= bits[i] << (7 - (i & 7));
  }
  return out;
}

int _gfMultiply(int x, int y) {
  var z = 0;
  for (var i = 7; i >= 0; i--) {
    z = (z << 1) ^ ((z >>> 7) * 0x11D);
    z ^= ((y >>> i) & 1) * x;
  }
  return z;
}

/// The Reed-Solomon generator polynomial of [degree].
List<int> _rsDivisor(int degree) {
  final result = List<int>.filled(degree, 0);
  result[degree - 1] = 1;
  var root = 1;
  for (var i = 0; i < degree; i++) {
    for (var j = 0; j < degree; j++) {
      result[j] = _gfMultiply(result[j], root);
      if (j + 1 < degree) result[j] ^= result[j + 1];
    }
    root = _gfMultiply(root, 2);
  }
  return result;
}

List<int> _rsRemainder(List<int> data, List<int> divisor) {
  final degree = divisor.length;
  final result = List<int>.filled(degree, 0);
  for (final byte in data) {
    final factor = (byte ^ result[0]) & 0xFF;
    result.setRange(0, degree - 1, result.sublist(1));
    result[degree - 1] = 0;
    for (var i = 0; i < degree; i++) {
      result[i] ^= _gfMultiply(divisor[i], factor);
    }
  }
  return result;
}

/// Splits the data into blocks, adds error correction to each, and
/// interleaves the result the way the symbol stores it.
List<int> _interleave(List<int> data, int version, QrEcc ecc) {
  final numBlocks = _blocks[ecc.index][version - 1];
  final eccLen = _eccPerBlock[ecc.index][version - 1];
  final raw = _rawModules(version) ~/ 8;
  final numShort = numBlocks - raw % numBlocks;
  final shortLen = raw ~/ numBlocks;
  final divisor = _rsDivisor(eccLen);
  final blocks = <List<int>>[];
  var k = 0;
  for (var i = 0; i < numBlocks; i++) {
    final length = shortLen - eccLen + (i < numShort ? 0 : 1);
    final dat = data.sublist(k, k + length);
    k += length;
    final ecc0 = _rsRemainder(dat, divisor);
    // Short blocks get a placeholder so every block is the same length.
    if (i < numShort) dat.add(0);
    blocks.add([...dat, ...ecc0]);
  }
  final out = <int>[];
  for (var i = 0; i < blocks[0].length; i++) {
    for (var j = 0; j < blocks.length; j++) {
      if (i != shortLen - eccLen || j >= numShort) out.add(blocks[j][i]);
    }
  }
  return out;
}

const _formatBits = {
  QrEcc.low: 1,
  QrEcc.medium: 0,
  QrEcc.quartile: 3,
  QrEcc.high: 2,
};

/// A symbol under construction: modules, and which ones are function
/// patterns that data and masks must leave alone.
class _Symbol {
  _Symbol(this.version) : size = version * 4 + 17 {
    modules = List<bool>.filled(size * size, false);
    isFunction = List<bool>.filled(size * size, false);
  }

  final int version;
  final int size;
  late final List<bool> modules;
  late final List<bool> isFunction;

  bool at(int x, int y) => modules[y * size + x];

  void setFunction(int x, int y, bool dark) {
    modules[y * size + x] = dark;
    isFunction[y * size + x] = true;
  }

  void drawFunctionPatterns(QrEcc ecc) {
    for (var i = 0; i < size; i++) {
      setFunction(6, i, i % 2 == 0);
      setFunction(i, 6, i % 2 == 0);
    }
    _finder(3, 3);
    _finder(size - 4, 3);
    _finder(3, size - 4);
    final positions = _alignmentPositions();
    final last = positions.length - 1;
    for (var i = 0; i <= last; i++) {
      for (var j = 0; j <= last; j++) {
        // The three corners that the finder patterns occupy.
        if ((i == 0 && j == 0) ||
            (i == 0 && j == last) ||
            (i == last && j == 0)) {
          continue;
        }
        _alignment(positions[i], positions[j]);
      }
    }
    drawFormatBits(ecc, 0);
    _drawVersion();
  }

  void _finder(int cx, int cy) {
    for (var dy = -4; dy <= 4; dy++) {
      for (var dx = -4; dx <= 4; dx++) {
        final x = cx + dx;
        final y = cy + dy;
        if (x < 0 || y < 0 || x >= size || y >= size) continue;
        final dist = dx.abs() > dy.abs() ? dx.abs() : dy.abs();
        setFunction(x, y, dist != 2 && dist != 4);
      }
    }
  }

  void _alignment(int cx, int cy) {
    for (var dy = -2; dy <= 2; dy++) {
      for (var dx = -2; dx <= 2; dx++) {
        final dist = dx.abs() > dy.abs() ? dx.abs() : dy.abs();
        setFunction(cx + dx, cy + dy, dist != 1);
      }
    }
  }

  List<int> _alignmentPositions() {
    if (version == 1) return const [];
    final align = version ~/ 7 + 2;
    final step = version == 32
        ? 26
        : ((version * 4 + 4 + (align * 2 - 2) - 1) ~/ (align * 2 - 2)) * 2;
    final result = <int>[6];
    for (var pos = size - 7; result.length < align; pos -= step) {
      result.insert(1, pos);
    }
    return result;
  }

  void drawFormatBits(QrEcc ecc, int mask) {
    final data = (_formatBits[ecc]! << 3) | mask;
    var rem = data;
    for (var i = 0; i < 10; i++) {
      rem = (rem << 1) ^ ((rem >>> 9) * 0x537);
    }
    final bits = ((data << 10) | rem) ^ 0x5412;
    bool bit(int i) => ((bits >>> i) & 1) != 0;
    for (var i = 0; i <= 5; i++) {
      setFunction(8, i, bit(i));
    }
    setFunction(8, 7, bit(6));
    setFunction(8, 8, bit(7));
    setFunction(7, 8, bit(8));
    for (var i = 9; i < 15; i++) {
      setFunction(14 - i, 8, bit(i));
    }
    for (var i = 0; i < 8; i++) {
      setFunction(size - 1 - i, 8, bit(i));
    }
    for (var i = 8; i < 15; i++) {
      setFunction(8, size - 15 + i, bit(i));
    }
    // The dark module that always sits beside the format bits.
    setFunction(8, size - 8, true);
  }

  void _drawVersion() {
    if (version < 7) return;
    var rem = version;
    for (var i = 0; i < 12; i++) {
      rem = (rem << 1) ^ ((rem >>> 11) * 0x1F25);
    }
    final bits = (version << 12) | rem;
    for (var i = 0; i < 18; i++) {
      final dark = ((bits >>> i) & 1) != 0;
      final a = size - 11 + i % 3;
      final b = i ~/ 3;
      setFunction(a, b, dark);
      setFunction(b, a, dark);
    }
  }

  /// The data, zigzagging up and down from the bottom-right corner.
  void drawCodewords(List<int> data) {
    var i = 0;
    for (var right = size - 1; right >= 1; right -= 2) {
      if (right == 6) right = 5;
      for (var vert = 0; vert < size; vert++) {
        for (var j = 0; j < 2; j++) {
          final x = right - j;
          final upward = ((right + 1) & 2) == 0;
          final y = upward ? size - 1 - vert : vert;
          if (!isFunction[y * size + x] && i < data.length * 8) {
            modules[y * size + x] =
                ((data[i >>> 3] >>> (7 - (i & 7))) & 1) != 0;
            i++;
          }
        }
      }
    }
  }

  void applyMask(int mask) {
    for (var y = 0; y < size; y++) {
      for (var x = 0; x < size; x++) {
        if (isFunction[y * size + x]) continue;
        final bool invert;
        switch (mask) {
          case 0:
            invert = (x + y) % 2 == 0;
          case 1:
            invert = y % 2 == 0;
          case 2:
            invert = x % 3 == 0;
          case 3:
            invert = (x + y) % 3 == 0;
          case 4:
            invert = (x ~/ 3 + y ~/ 2) % 2 == 0;
          case 5:
            invert = x * y % 2 + x * y % 3 == 0;
          case 6:
            invert = (x * y % 2 + x * y % 3) % 2 == 0;
          default:
            invert = ((x + y) % 2 + x * y % 3) % 2 == 0;
        }
        if (invert) modules[y * size + x] = !modules[y * size + x];
      }
    }
  }

  /// The standard's penalty: runs, 2x2 blocks, finder-like runs and balance.
  int penalty() {
    var result = 0;
    for (var y = 0; y < size; y++) {
      var runColor = false;
      var runX = 0;
      final history = List<int>.filled(7, 0);
      for (var x = 0; x < size; x++) {
        if (at(x, y) == runColor) {
          runX++;
          if (runX == 5) {
            result += 3;
          } else if (runX > 5) {
            result++;
          }
        } else {
          _addHistory(runX, history);
          if (!runColor) result += _countPatterns(history) * 40;
          runColor = at(x, y);
          runX = 1;
        }
      }
      result += _terminate(runColor, runX, history) * 40;
    }
    for (var x = 0; x < size; x++) {
      var runColor = false;
      var runY = 0;
      final history = List<int>.filled(7, 0);
      for (var y = 0; y < size; y++) {
        if (at(x, y) == runColor) {
          runY++;
          if (runY == 5) {
            result += 3;
          } else if (runY > 5) {
            result++;
          }
        } else {
          _addHistory(runY, history);
          if (!runColor) result += _countPatterns(history) * 40;
          runColor = at(x, y);
          runY = 1;
        }
      }
      result += _terminate(runColor, runY, history) * 40;
    }
    for (var y = 0; y < size - 1; y++) {
      for (var x = 0; x < size - 1; x++) {
        final color = at(x, y);
        if (color == at(x + 1, y) &&
            color == at(x, y + 1) &&
            color == at(x + 1, y + 1)) {
          result += 3;
        }
      }
    }
    var dark = 0;
    for (final module in modules) {
      if (module) dark++;
    }
    final total = size * size;
    final k = ((dark * 20 - total * 10).abs() + total - 1) ~/ total - 1;
    return result + k * 10;
  }

  void _addHistory(int length, List<int> history) {
    var run = length;
    if (history[0] == 0) run += size;
    for (var i = 6; i > 0; i--) {
      history[i] = history[i - 1];
    }
    history[0] = run;
  }

  int _countPatterns(List<int> h) {
    final n = h[1];
    final core = n > 0 && h[2] == n && h[3] == n * 3 && h[4] == n && h[5] == n;
    return (core && h[0] >= n * 4 && h[6] >= n ? 1 : 0) +
        (core && h[6] >= n * 4 && h[0] >= n ? 1 : 0);
  }

  int _terminate(bool color, int length, List<int> history) {
    var run = length;
    if (color) {
      _addHistory(run, history);
      run = 0;
    }
    run += size;
    _addHistory(run, history);
    return _countPatterns(history);
  }
}
