import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../tokens/motion.dart';
import '_engine.dart';

// Letters arrive one at a time and spring up into place. A little looser than
// SPRING_SWAP on purpose: the small settle on each letter is what makes the
// sequence read as letters landing rather than a fade.
const _letterSpring = SpringMotion(
  SpringDescription(mass: 0.6, stiffness: 520, damping: 22),
);
const _staggerIn = Duration(milliseconds: 35);
// Leaving letters go faster than new ones arrive, so the exit never holds up
// the entry.
const _staggerOut = Duration(milliseconds: 20);
const _fadeIn = Duration(milliseconds: 160);
const _fadeOut = Duration(milliseconds: 120);
const double _rise = 8;

/// Morphs one string into another, the Flutter port of beUI's `text-morph`.
///
/// Letters the two strings share (paired by their longest common subsequence)
/// glide on a spring to their new place. Letters that leave ride along with
/// their nearest neighbour that stays while they drop and fade; new letters
/// spring up from just below, one after another; the box springs to the new
/// width. A change mid-morph retargets every spring from where it is.
///
/// Reduced motion swaps the letters with a fade and no movement.
class BeuiTextMorph extends StatefulWidget {
  /// Creates a morphing label showing [text].
  const BeuiTextMorph(this.text, {this.style, super.key});

  /// The text to show. Changing it morphs from the previous string.
  final String text;

  /// Merged onto the ambient [DefaultTextStyle].
  final TextStyle? style;

  @override
  State<BeuiTextMorph> createState() => _BeuiTextMorphState();
}

class _Glyph {
  _Glyph(this.id, this.char);

  final int id;
  final String char;

  /// Where the glyph starts its slide, and how long it waits to appear.
  double from = 0;
  Duration delay = Duration.zero;
  double x = 0;
  bool entering = false;
  bool leaving = false;
}

class _BeuiTextMorphState extends State<BeuiTextMorph> {
  int _nextId = 0;
  late List<_Glyph> _glyphs;
  final List<_Glyph> _leaving = [];
  Map<int, double> _layout = {};
  double _width = 0;
  double _height = 0;
  TextStyle _style = const TextStyle();
  TextScaler _scaler = TextScaler.noScaling;
  TextDirection _direction = TextDirection.ltr;

  @override
  void initState() {
    super.initState();
    _glyphs = [
      for (final char in widget.text.characters) _Glyph(_nextId++, char),
    ];
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _measure();
  }

  @override
  void didUpdateWidget(BeuiTextMorph oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.text != oldWidget.text) {
      _morph();
    } else if (widget.style != oldWidget.style) {
      _measure();
    }
  }

  /// Lays the current glyphs out left to right and records each one's x.
  void _measure() {
    _style = DefaultTextStyle.of(context).style.merge(widget.style);
    if (MediaQuery.boldTextOf(context)) {
      _style = _style.merge(const TextStyle(fontWeight: FontWeight.bold));
    }
    _scaler = MediaQuery.textScalerOf(context);
    _direction = Directionality.of(context);
    final painter = TextPainter(
      textDirection: _direction,
      textScaler: _scaler,
      maxLines: 1,
    );
    final advances = <double>[];
    // An empty label keeps its line height, as an inline box does.
    painter
      ..text = TextSpan(text: ' ', style: _style)
      ..layout();
    _height = painter.height;
    for (final glyph in _glyphs) {
      painter
        ..text = TextSpan(text: glyph.char, style: _style)
        ..layout();
      advances.add(painter.width);
      _height = math.max(_height, painter.height);
    }
    _width = advances.fold(0, (sum, advance) => sum + advance);
    _layout = {};
    final text = _glyphs.map((glyph) => glyph.char).join();
    if (_direction == TextDirection.rtl || _rightToLeft.hasMatch(text)) {
      // Words and numbers keep their own direction inside a line that runs the
      // other way, so ask the whole line where each letter goes.
      painter
        ..text = TextSpan(text: text, style: _style)
        ..layout();
      _width = painter.width;
      var offset = 0;
      for (final glyph in _glyphs) {
        final end = offset + glyph.char.length;
        final boxes = painter.getBoxesForSelection(
          TextSelection(baseOffset: offset, extentOffset: end),
        );
        glyph.x = boxes.isEmpty ? 0 : boxes.first.left;
        _layout[glyph.id] = glyph.x;
        offset = end;
      }
    } else {
      var cursor = 0.0;
      for (final (index, glyph) in _glyphs.indexed) {
        glyph.x = cursor;
        cursor += advances[index];
        _layout[glyph.id] = glyph.x;
      }
    }
    painter.dispose();
  }

  /// Hebrew, Arabic and their neighbours.
  static final _rightToLeft = RegExp(
    '[\u0590-\u08FF\uFB1D-\uFDFF\uFE70-\uFEFF]',
  );

  void _morph() {
    final reduce = MediaQuery.disableAnimationsOf(context);
    final old = _glyphs;
    final before = _layout;
    final chars = widget.text.characters.toList();
    final reuse = _commonGlyphs(old, chars);
    _glyphs = [
      for (final (index, char) in chars.indexed)
        reuse[index] ?? (_Glyph(_nextId++, char)..entering = true),
    ];
    _measure();

    final kept = {for (final glyph in reuse.values) glyph.id};
    double travel(_Glyph? anchor) =>
        anchor == null ? 0 : _layout[anchor.id]! - before[anchor.id]!;

    var order = 0;
    for (final (index, glyph) in _glyphs.indexed) {
      if (kept.contains(glyph.id)) continue;
      final anchor = _nearest(_glyphs, index, kept, forwardFirst: false);
      glyph
        ..from = reduce ? glyph.x : glyph.x - travel(anchor)
        ..delay = reduce ? Duration.zero : _staggerIn * order++;
    }
    order = 0;
    for (var index = old.length - 1; index >= 0; index--) {
      final glyph = old[index];
      if (kept.contains(glyph.id)) continue;
      final anchor = _nearest(old, index, kept, forwardFirst: true);
      glyph
        ..leaving = true
        ..x += reduce ? 0 : travel(anchor)
        ..delay = reduce ? Duration.zero : _staggerOut * order++;
      _leaving.add(glyph);
    }
  }

  /// Pairs new indices with old glyphs by longest common subsequence.
  static Map<int, _Glyph> _commonGlyphs(List<_Glyph> a, List<String> b) {
    final table = List.generate(
      a.length + 1,
      (_) => List<int>.filled(b.length + 1, 0),
    );
    for (var i = a.length - 1; i >= 0; i--) {
      for (var j = b.length - 1; j >= 0; j--) {
        table[i][j] = a[i].char == b[j]
            ? table[i + 1][j + 1] + 1
            : math.max(table[i + 1][j], table[i][j + 1]);
      }
    }
    final pairs = <int, _Glyph>{};
    var i = 0, j = 0;
    while (i < a.length && j < b.length) {
      if (a[i].char == b[j]) {
        pairs[j++] = a[i++];
      } else if (table[i + 1][j] >= table[i][j + 1]) {
        i++;
      } else {
        j++;
      }
    }
    return pairs;
  }

  /// The nearest kept glyph, searching one way first and then the other.
  static _Glyph? _nearest(
    List<_Glyph> glyphs,
    int index,
    Set<int> kept, {
    required bool forwardFirst,
  }) {
    _Glyph? scan(int step) {
      for (var k = index + step; k >= 0 && k < glyphs.length; k += step) {
        if (kept.contains(glyphs[k].id)) return glyphs[k];
      }
      return null;
    }

    return forwardFirst ? scan(1) ?? scan(-1) : scan(-1) ?? scan(1);
  }

  @override
  Widget build(BuildContext context) {
    final reduce = MediaQuery.disableAnimationsOf(context);
    final letters = Stack(
      clipBehavior: Clip.none,
      children: [
        // Carries the line's height and baseline for the row around it.
        Text('\u200B', style: _style, textScaler: _scaler, maxLines: 1),
        for (final glyph in [..._leaving, ..._glyphs])
          Positioned(
            key: ValueKey(glyph.id),
            left: 0,
            top: 0,
            child: _GlyphView(
              glyph: glyph,
              x: glyph.x,
              leaving: glyph.leaving,
              reduce: reduce,
              style: _style,
              scaler: _scaler,
              onGone: () => setState(() => _leaving.remove(glyph)),
            ),
          ),
      ],
    );
    return Semantics(
      label: widget.text,
      child: ExcludeSemantics(
        child: reduce
            ? SizedBox(width: _width, height: _height, child: letters)
            : SingleMotionBuilder(
                motion: beuiSpringSwap,
                value: _width,
                child: letters,
                builder: (context, width, child) => SizedBox(
                  width: math.max(0, width),
                  height: _height,
                  child: child,
                ),
              ),
      ),
    );
  }
}

class _GlyphView extends StatefulWidget {
  const _GlyphView({
    required this.glyph,
    required this.x,
    required this.leaving,
    required this.reduce,
    required this.style,
    required this.scaler,
    required this.onGone,
  });

  final _Glyph glyph;
  final double x;
  final bool leaving;
  final bool reduce;
  final TextStyle style;
  final TextScaler scaler;
  final VoidCallback onGone;

  @override
  State<_GlyphView> createState() => _GlyphViewState();
}

class _GlyphViewState extends State<_GlyphView> {
  Timer? _beat;
  late bool _shown = !widget.glyph.entering;

  @override
  void initState() {
    super.initState();
    if (!_shown) _after(widget.glyph.delay, () => _shown = true);
  }

  @override
  void didUpdateWidget(_GlyphView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.leaving && !oldWidget.leaving) {
      _after(widget.glyph.delay, () {
        // A letter that never appeared has no fade to report its end.
        if (!_shown) scheduleMicrotask(_gone);
        _shown = false;
      });
    }
  }

  void _gone() {
    if (mounted) widget.onGone();
  }

  void _after(Duration delay, VoidCallback change) {
    _beat?.cancel();
    _beat = Timer(delay, () => setState(change));
  }

  @override
  void dispose() {
    _beat?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final letter = AnimatedOpacity(
      opacity: _shown ? 1 : 0,
      duration: widget.leaving ? _fadeOut : _fadeIn,
      curve: beuiEaseOut,
      onEnd: widget.leaving && !_shown ? _gone : null,
      child: Text(
        widget.glyph.char,
        style: widget.style,
        textScaler: widget.scaler,
        maxLines: 1,
        softWrap: false,
      ),
    );
    if (widget.reduce) {
      return Transform.translate(offset: Offset(widget.x, 0), child: letter);
    }
    return SingleMotionBuilder(
      motion: beuiSpringLayout,
      from: widget.glyph.entering ? widget.glyph.from : widget.x,
      value: widget.x,
      child: letter,
      builder: (context, x, child) => SingleMotionBuilder(
        motion: _letterSpring,
        value: _shown ? 0 : _rise,
        child: child,
        builder: (context, y, child) =>
            Transform.translate(offset: Offset(x, y), child: child),
      ),
    );
  }
}
