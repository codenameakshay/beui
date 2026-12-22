/// Parses SVG path data, so icons drawn by hand keep the source's exact shapes.
///
/// Package-internal. Not exported from `lib/beui.dart`.
library;

import 'dart:ui';

final RegExp _token = RegExp(
  r'([MmLlHhVvCcSsQqTtAaZz])|([-+]?(?:\d+\.?\d*|\.\d+)(?:[eE][-+]?\d+)?)',
);
final Map<String, Path> _cache = {};

/// The [Path] for SVG path data [d], in the icon's own units (24 for Lucide).
///
/// Supports every command. The result is cached and shared: transform a copy
/// rather than adding to it.
Path beuiSvgPath(String d) => _cache.putIfAbsent(d, () => _Parser(d).parse());

class _Parser {
  _Parser(this.source) : _tokens = _token.allMatches(source).toList();

  final String source;
  final List<RegExpMatch> _tokens;
  int _at = 0;
  // How far into the current number token, for arc flags packed like `01`.
  int _within = 0;

  bool get _hasNumber => _at < _tokens.length && _tokens[_at][2] != null;

  double _number() {
    if (!_hasNumber) throw FormatException('Expected a number', source);
    final text = _tokens[_at++][2]!.substring(_within);
    _within = 0;
    return double.parse(text);
  }

  /// Arc flags are single digits and may run into what follows: `a1 1 0 01.9-1`.
  bool _flag() {
    if (!_hasNumber) throw FormatException('Expected a flag', source);
    final text = _tokens[_at][2]!;
    final flag = text[_within++];
    if (flag != '0' && flag != '1') {
      throw FormatException('Expected 0 or 1', source);
    }
    if (_within == text.length) {
      _at++;
      _within = 0;
    }
    return flag == '1';
  }

  Path parse() {
    final path = Path();
    var pen = Offset.zero;
    var start = Offset.zero;
    // The last control point, which `S` and `T` mirror.
    Offset? cubic;
    Offset? quadratic;
    while (_at < _tokens.length) {
      final command = _tokens[_at][1];
      if (command == null) throw FormatException('Expected a command', source);
      _at++;
      var upper = command.toUpperCase();
      final relative = command != upper;
      if (upper == 'Z') {
        path.close();
        pen = start;
        cubic = quadratic = null;
        continue;
      }
      do {
        final origin = relative ? pen : Offset.zero;
        Offset point() {
          final x = _number();
          return origin + Offset(x, _number());
        }

        Offset? nextCubic;
        Offset? nextQuadratic;
        switch (upper) {
          case 'M':
            pen = start = point();
            path.moveTo(pen.dx, pen.dy);
            // Further pairs after a move are lines.
            upper = 'L';
          case 'L':
            pen = point();
            path.lineTo(pen.dx, pen.dy);
          case 'H':
            pen = Offset(origin.dx + _number(), pen.dy);
            path.lineTo(pen.dx, pen.dy);
          case 'V':
            pen = Offset(pen.dx, origin.dy + _number());
            path.lineTo(pen.dx, pen.dy);
          case 'C' || 'S':
            final a = upper == 'C' ? point() : pen * 2 - (cubic ?? pen);
            final b = nextCubic = point();
            pen = point();
            path.cubicTo(a.dx, a.dy, b.dx, b.dy, pen.dx, pen.dy);
          case 'Q' || 'T':
            final a = nextQuadratic = upper == 'Q'
                ? point()
                : pen * 2 - (quadratic ?? pen);
            pen = point();
            path.quadraticBezierTo(a.dx, a.dy, pen.dx, pen.dy);
          case 'A':
            final radius = Radius.elliptical(_number(), _number());
            final rotation = _number();
            final large = _flag();
            final sweep = _flag();
            pen = point();
            path.arcToPoint(
              pen,
              radius: radius,
              rotation: rotation,
              largeArc: large,
              clockwise: sweep,
            );
        }
        cubic = nextCubic;
        quadratic = nextQuadratic;
      } while (_hasNumber);
    }
    return path;
  }
}
