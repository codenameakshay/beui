part of 'flight_seat_map.dart';

/// The cabin model: which seats exist, where they sit, and how the grid steps.
/// Pure Dart, so the widget only reads it.

enum _SeatPosition { window, middle, aisle }

class _Seat {
  const _Seat({
    required this.id,
    required this.row,
    required this.letter,
    required this.rowIndex,
    required this.col,
    required this.type,
    required this.price,
    required this.position,
  });

  final String id;
  final int row;
  final String letter;
  final int rowIndex;
  final int col;
  final BeuiSeatType type;
  final num price;
  final _SeatPosition position;
}

class _CabinRow {
  const _CabinRow({
    required this.row,
    required this.type,
    required this.exit,
    required this.sectionStart,
    required this.seats,
  });

  final int row;
  final BeuiSeatType type;
  final bool exit;
  final bool sectionStart;

  /// One entry per column: a seat, or null for an aisle.
  final List<_Seat?> seats;
}

class _Cabin {
  const _Cabin({required this.rows, required this.seats, required this.grid});

  final List<_CabinRow> rows;
  final Map<String, _Seat> seats;

  /// Seats only, row by row, aisles left out. Indexed like [rows].
  final List<List<_Seat>> grid;
}

bool _isAisleAt(List<String> columns, int i) =>
    i >= 0 && i < columns.length && columns[i].isEmpty;

_Cabin _buildCabin(BeuiSeatMapLayout layout) {
  final columns = layout.columns;
  final skip = layout.skipRows.toSet();
  final exits = layout.exitRows.toSet();
  final seatCols = [
    for (var i = 0; i < columns.length; i++)
      if (columns[i].isNotEmpty) i,
  ];
  final first = seatCols.isEmpty ? -1 : seatCols.first;
  final last = seatCols.isEmpty ? -1 : seatCols.last;
  final rows = <_CabinRow>[];
  final seats = <String, _Seat>{};
  for (final section in layout.sections) {
    final type = section.type;
    for (var n = section.from; n <= section.to; n++) {
      if (skip.contains(n)) continue;
      final rowIndex = rows.length;
      final cells = <_Seat?>[];
      for (var i = 0; i < columns.length; i++) {
        final letter = columns[i];
        if (letter.isEmpty) {
          cells.add(null);
          continue;
        }
        final position = i == first || i == last
            ? _SeatPosition.window
            : (_isAisleAt(columns, i - 1) || _isAisleAt(columns, i + 1)
                  ? _SeatPosition.aisle
                  : _SeatPosition.middle);
        final seat = _Seat(
          id: '$n$letter',
          row: n,
          letter: letter,
          rowIndex: rowIndex,
          col: seatCols.indexOf(i),
          type: type,
          price: section.price,
          position: position,
        );
        seats[seat.id] = seat;
        cells.add(seat);
      }
      rows.add(
        _CabinRow(
          row: n,
          type: type,
          exit: exits.contains(n),
          sectionStart: n == section.from && rowIndex > 0,
          seats: cells,
        ),
      );
    }
  }
  final grid = [
    for (final r in rows) [for (final s in r.seats) ?s],
  ];
  return _Cabin(rows: rows, seats: seats, grid: grid);
}

final Set<LogicalKeyboardKey> _navKeys = {
  LogicalKeyboardKey.arrowLeft,
  LogicalKeyboardKey.arrowRight,
  LogicalKeyboardKey.arrowUp,
  LogicalKeyboardKey.arrowDown,
  LogicalKeyboardKey.home,
  LogicalKeyboardKey.end,
  LogicalKeyboardKey.pageUp,
  LogicalKeyboardKey.pageDown,
};

/// The seat a navigation key lands on from [at], or null at an edge.
_Seat? _stepSeat(
  List<List<_Seat>> grid,
  _Seat at,
  LogicalKeyboardKey key,
  bool ctrl,
) {
  final row = grid[at.rowIndex];
  // Up and down keep the seat letter when the next row has it, else the
  // nearest column, so cabins with narrower rows still step cleanly.
  _Seat? sameColumn(int index) {
    if (index < 0 || index >= grid.length) return null;
    final r = grid[index];
    for (final s in r) {
      if (s.letter == at.letter) return s;
    }
    _Seat? best;
    for (final s in r) {
      if (best == null || (s.col - at.col).abs() < (best.col - at.col).abs()) {
        best = s;
      }
    }
    return best;
  }

  final index = row.indexOf(at);
  if (key == LogicalKeyboardKey.arrowLeft) {
    return index > 0 ? row[index - 1] : null;
  }
  if (key == LogicalKeyboardKey.arrowRight) {
    return index >= 0 && index + 1 < row.length ? row[index + 1] : null;
  }
  if (key == LogicalKeyboardKey.arrowUp) return sameColumn(at.rowIndex - 1);
  if (key == LogicalKeyboardKey.arrowDown) return sameColumn(at.rowIndex + 1);
  if (key == LogicalKeyboardKey.home) {
    if (ctrl) return grid.first.isEmpty ? null : grid.first.first;
    return row.isEmpty ? null : row.first;
  }
  if (key == LogicalKeyboardKey.end) {
    if (ctrl) return grid.last.isEmpty ? null : grid.last.last;
    return row.isEmpty ? null : row.last;
  }
  if (key == LogicalKeyboardKey.pageUp) {
    return sameColumn(math.max(at.rowIndex - 5, 0));
  }
  if (key == LogicalKeyboardKey.pageDown) {
    return sameColumn(math.min(at.rowIndex + 5, grid.length - 1));
  }
  return null;
}

/// Currency text for [value]: the symbol for common codes, otherwise the code
/// before the amount. Whole units only, as the source sets
/// `maximumFractionDigits: 0`.
String _formatMoney(
  num value,
  String currency,
  BeuiNumberFormatter? formatNumber,
) {
  const symbols = {
    'USD': r'$',
    'EUR': '€',
    'GBP': '£',
    'JPY': '¥',
    'INR': '₹',
    'KRW': '₩',
    'CAD': 'CA\$',
    'AUD': 'A\$',
  };
  final amount = value.round().abs();
  final digits = formatNumber != null ? formatNumber(amount) : _group(amount);
  final sign = value < 0 ? '-' : '';
  final symbol = symbols[currency.toUpperCase()];
  if (symbol != null) return '$sign$symbol$digits';
  return '$sign${currency.toUpperCase()}\u00a0$digits';
}

String _group(int value) {
  final text = value.toString();
  final out = StringBuffer();
  for (var i = 0; i < text.length; i++) {
    if (i > 0 && (text.length - i) % 3 == 0) out.write(',');
    out.write(text[i]);
  }
  return out.toString();
}

/// `initials("Maya Chen")` is "MC", as the source's `initials()`.
String _initials(String name) {
  final parts = name.trim().split(RegExp(r'\s+'));
  // Whole characters: half of an emoji cannot be drawn.
  final first = parts.first.characters.firstOrNull ?? '';
  final last = parts.length > 1 ? parts.last.characters.firstOrNull ?? '' : '';
  return (first + last).toUpperCase();
}

/// The hash the source uses to pick a stranger's hair and skin: 32-bit
/// wrapping multiply-add, then the absolute value.
int _hash(String value) {
  var h = 0;
  for (final unit in value.codeUnits) {
    h = (h * 31 + unit) & 0xFFFFFFFF;
  }
  if (h >= 0x80000000) h -= 0x100000000;
  return h.abs();
}

// ---------------------------------------------------------------------------
// OKLab colour mixing: CSS `color-mix(in oklab, a wa, b)`.
// ---------------------------------------------------------------------------

double _toLinear(double c) =>
    c <= 0.04045 ? c / 12.92 : math.pow((c + 0.055) / 1.055, 2.4).toDouble();

double _toSrgb(double c) => c <= 0.0031308
    ? c * 12.92
    : 1.055 * math.pow(c, 1 / 2.4).toDouble() - 0.055;

/// OKLab of [color] as (L, a, b).
List<double> _toOklab(Color color) {
  final r = _toLinear(color.r), g = _toLinear(color.g), b = _toLinear(color.b);
  double cbrt(double c) => math.pow(math.max(0, c), 1 / 3).toDouble();
  final l = cbrt(0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b);
  final m = cbrt(0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b);
  final s = cbrt(0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b);
  return [
    0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s,
    1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s,
    0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s,
  ];
}

Color _fromOklab(double lightness, double a, double b, double alpha) {
  double cube(double c) => c * c * c;
  final l = cube(lightness + 0.3963377774 * a + 0.2158037573 * b);
  final m = cube(lightness - 0.1055613458 * a - 0.0638541728 * b);
  final s = cube(lightness - 0.0894841775 * a - 1.2914855480 * b);
  double channel(double c) => _toSrgb(c.clamp(0.0, 1.0)).clamp(0.0, 1.0);
  return Color.from(
    alpha: alpha.clamp(0.0, 1.0),
    red: channel(4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s),
    green: channel(-1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s),
    blue: channel(-0.0041960863 * l - 0.7034186147 * m + 1.7076147010 * s),
  );
}

/// `color-mix(in oklab, a·wa, b)`: [wa] is the share of [a], 0 to 1.
Color _mix(Color a, double wa, Color b) {
  final la = _toOklab(a), lb = _toOklab(b);
  double lerp(double x, double y) => x * wa + y * (1 - wa);
  return _fromOklab(
    lerp(la[0], lb[0]),
    lerp(la[1], lb[1]),
    lerp(la[2], lb[2]),
    lerp(a.a, b.a),
  );
}

/// Colours the cabin is painted with, resolved from the theme once per build.
class _Palette {
  _Palette(BeuiColors colors)
    : foreground = colors.foreground,
      background = colors.background,
      primary = colors.primary,
      primaryForeground = colors.primaryForeground,
      muted = colors.muted,
      mutedForeground = colors.mutedForeground,
      border = colors.border,
      success = colors.success,
      warning = colors.warning,
      focusRing = colors.focusRing {
    hull = _mix(foreground, 0.05, background);
    floor = _mix(foreground, 0.09, background);
    taken = _mix(foreground, 0.11, background);
  }

  final Color foreground;
  final Color background;
  final Color primary;
  final Color primaryForeground;
  final Color muted;
  final Color mutedForeground;
  final Color border;
  final Color success;
  final Color warning;
  final Color focusRing;
  late final Color hull;
  late final Color floor;
  late final Color taken;

  /// The seat fabric for a seat type.
  Color fabric(BeuiSeatType type) => switch (type) {
    BeuiSeatType.standard => _mix(foreground, 0.22, background),
    BeuiSeatType.extraLegroom => _mix(success, 0.55, background),
    BeuiSeatType.premium => _mix(warning, 0.62, background),
  };
}

String _typeKey(BeuiSeatType type) => switch (type) {
  BeuiSeatType.standard => 'standard',
  BeuiSeatType.extraLegroom => 'extra-legroom',
  BeuiSeatType.premium => 'premium',
};
