/// A shelf of books: a tap pulls one out, and its cover turns to face you.
///
/// Port of `components/motion/bookshelf.tsx`. Each book is a set of flat faces
/// (shadow, spine, cover) placed under one perspective. The open book comes off
/// the shelf toward the viewer and turns; its neighbours make room.
library;

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../locale/beui_locale.dart';
import '../sound/sound_engine.dart';
import '../sound/sound_provider.dart';
import '../theme/beui_colors.dart';
import '../tokens/motion.dart';
import '_engine.dart';
import '_input_modality.dart';
import '_stopwatch.dart';

/// English defaults for [BeuiBookshelf]. Override them per shelf with
/// `labels`, or app-wide with a `BeuiLocaleProvider`.
///
/// `{title}` and `{author}` are filled in for each book.
const beuiBookshelfMessages = <String, String>{
  'label': 'Bookshelf',
  'book': '{title}',
  'bookWithAuthor': '{title} by {author}',
};

/// One book on a [BeuiBookshelf].
class BeuiBookshelfBook {
  /// Creates a book. [id] is the key used in `value` and `onValueChange`.
  const BeuiBookshelfBook({
    required this.id,
    required this.title,
    required this.color,
    this.author,
    this.textColor,
    this.coverImage,
    this.thickness = 40,
  });

  /// Unique key for the book, used in `value` and `onValueChange`.
  final String id;

  /// Title printed on the spine and the typeset cover. It starts the book's
  /// accessible name.
  final String title;

  /// Author printed on the spine and cover. It is added to the accessible name.
  final String? author;

  /// Cloth colour of the spine and cover.
  final Color color;

  /// Text colour on the spine and cover. Defaults to near-black or near-white,
  /// whichever reads better on [color].
  final Color? textColor;

  /// Front cover image. Without one, the cover is typeset from [title] and
  /// [author].
  final ImageProvider? coverImage;

  /// Spine width in logical pixels.
  final double thickness;
}

/// A shelf of books. Tap a book to pull it out. Arrow keys browse the shelf.
///
/// Controlled when [value] is not null, and uncontrolled otherwise, as
/// Flutter's own `Switch` is. An uncontrolled shelf keeps the open book itself,
/// starting from [defaultValue].
///
/// Each book is a button that reports whether it is open. Tab moves between
/// books, Enter or Space opens one, and the arrow keys, Home and End move along
/// the shelf. A book that is open stays open while the arrows move, as upstream
/// does. Escape closes it.
class BeuiBookshelf extends StatefulWidget {
  /// Creates a shelf of [books].
  const BeuiBookshelf({
    required this.books,
    this.value,
    this.defaultValue,
    this.onValueChange,
    this.height = 300,
    this.coverRatio = 0.68,
    this.gap = 3,
    this.openGap = 16,
    this.tilt = true,
    this.sound = false,
    this.labels,
    super.key,
  });

  /// Books on the shelf, in order.
  final List<BeuiBookshelfBook> books;

  /// Id of the open book. A non-null value controls the shelf, and going back
  /// to null closes the book. A shelf that only ever gets null keeps its own
  /// state.
  final String? value;

  /// Id of the book open at first when uncontrolled. Defaults to none.
  final String? defaultValue;

  /// Called with the book's id, or null when it closes, whenever the open book
  /// changes.
  final ValueChanged<String?>? onValueChange;

  /// Book height in logical pixels.
  final double height;

  /// Cover width as a fraction of [height].
  final double coverRatio;

  /// Space between closed books, in logical pixels.
  final double gap;

  /// Extra space on each side of the open book, in logical pixels.
  final double openGap;

  /// Tilts the open cover toward the pointer. Mouse only, and off with reduced
  /// motion.
  final bool tilt;

  /// Plays a slide as a book comes out or goes back, and a soft tick as the
  /// pointer runs along the spines. Off by default.
  final bool sound;

  /// Overrides any built-in string. See [beuiBookshelfMessages].
  final Map<String, String>? labels;

  @override
  State<BeuiBookshelf> createState() => _BeuiBookshelfState();
}

// A book turning in 3D gets a little more time than a UI move. Opening pulls
// the book forward first and turns it a beat later. Closing turns it back first
// and pushes it in a beat later, so the exit mirrors the entry.
const _pullMotion = CurvedMotion(Duration(milliseconds: 420), beuiEaseOut);
const _turnMotion = CurvedMotion(Duration(milliseconds: 500), beuiEaseOut);
const _fadeMotion = CurvedMotion(Duration(milliseconds: 200), beuiEaseOut);
const _lag = Duration(milliseconds: 80);

const double _perspective = 1600;
// How far the open book comes toward the viewer, past the spines.
const double _pullDepth = 40;
// Hover: a finger hooks the top of the spine, lifts it and tips it out.
const double _hoverLift = 8;
const double _hoverDepth = 10;
const double _hoverTip = 5;
// Largest cursor tilt of the open cover, in degrees.
const double _maxTilt = 6;
// Shade at the far end of a turn: a face side-on to the viewer.
const double _sideShade = 0.5;
// How far a released drag keeps gliding: velocity (px/s) times this.
const double _fling = 0.22;
// Past either end, the row follows the drag at this fraction.
const double _rubber = 0.3;
// Room above and below the books, for the open book coming forward.
const double _headroom = 64;
// Width of the fade where the row runs off the frame.
const double _edgeFade = 28;
// Shortest gap between two tap sounds when the pointer riffles the spines.
const _tapGap = Duration(milliseconds: 45);

// Channels of one book's motion.
const _kShelfX = 0;
const _kPullY = 1;
const _kPullZ = 2;
const _kPullRx = 3;
const _kTurnShift = 4;
const _kTurnRy = 5;
const _kOpenT = 6;
const _kTiltX = 7;
const _kTiltY = 8;
const _kSpineOpacity = 9;
const _kCoverOpacity = 10;
const _channelCount = 11;

// The source plays books at a master gain of 0.2, and the engine runs at 0.16.
const double _bookGain = 0.2 / 0.16;
// When a pulled book lands face-on, and when a pushed one seats.
const double _landAt = 0.2;
const double _seatAt = 0.22;

/// `burst` in the source's `lib/book-sounds.ts`.
void _burst(
  BeuiSoundVoice v,
  BeuiNoiseFilter filter, {
  required double freq,
  required double attack,
  required double decay,
  required double gain,
  double? to,
  double q = 0.8,
  double at = 0,
  bool grain = false,
}) => v.noise(
  filter: filter,
  freq: freq,
  to: to,
  q: q,
  at: at,
  attack: attack,
  decay: decay,
  gain: gain * _bookGain,
  grain: grain,
  softTail: true,
);

/// A short low sine under a thump, settling a touch flat: `body` in the source.
void _thump(
  BeuiSoundVoice v, {
  required double freq,
  required double decay,
  required double gain,
  required double at,
}) => v.tone(
  freq: freq,
  to: freq * 0.88,
  glide: decay,
  attack: 0.003,
  decay: decay - 0.003,
  gain: gain * _bookGain,
  at: at,
);

/// A dry tick as a finger runs along the spines, a little different each time.
final BeuiSound _tapSound = BeuiSound(
  name: 'Book tap',
  duration: 0.07,
  room: 0,
  build: (v) => _burst(
    v,
    BeuiNoiseFilter.bandpass,
    freq: 2600 + v.random() * 900,
    to: 1800,
    attack: 0.004,
    decay: 0.04,
    gain: 0.3,
    grain: true,
  ),
);

/// A finger catches the spine, the book drags out, and its board lands face-on.
final BeuiSound _pullSound = BeuiSound(
  name: 'Book pull',
  duration: 0.32,
  room: 0,
  build: (v) {
    _burst(
      v,
      BeuiNoiseFilter.highpass,
      freq: 3200,
      attack: 0.001,
      decay: 0.012,
      gain: 0.3,
    );
    _burst(
      v,
      BeuiNoiseFilter.bandpass,
      freq: 850,
      to: 2000,
      q: 0.7,
      at: 0.008,
      attack: 0.05,
      decay: 0.17,
      gain: 0.75,
      grain: true,
    );
    _burst(
      v,
      BeuiNoiseFilter.lowpass,
      freq: 1100,
      q: 0.5,
      at: _landAt,
      attack: 0.002,
      decay: 0.06,
      gain: 0.45,
    );
    _thump(v, freq: 190, decay: 0.07, gain: 0.22, at: _landAt);
  },
);

/// The book drags back in and seats with a woody tock.
final BeuiSound _pushSound = BeuiSound(
  name: 'Book push',
  duration: 0.36,
  room: 0,
  build: (v) {
    _burst(
      v,
      BeuiNoiseFilter.bandpass,
      freq: 1800,
      to: 750,
      q: 0.7,
      attack: 0.04,
      decay: 0.17,
      gain: 0.65,
      grain: true,
    );
    _burst(
      v,
      BeuiNoiseFilter.highpass,
      freq: 2200,
      at: _seatAt,
      attack: 0.001,
      decay: 0.01,
      gain: 0.35,
    );
    _burst(
      v,
      BeuiNoiseFilter.lowpass,
      freq: 600,
      q: 0.6,
      at: _seatAt,
      attack: 0.002,
      decay: 0.08,
      gain: 0.75,
    );
    _thump(v, freq: 115, decay: 0.09, gain: 0.4, at: _seatAt);
  },
);

class _Layout {
  const _Layout(this.slots, this.width);
  final List<double> slots;
  final double width;
}

_Layout _layoutShelf(
  List<BeuiBookshelfBook> books,
  int openIndex,
  double cover,
  double gap,
  double openGap,
) {
  final slots = <double>[];
  var x = 0.0;
  for (var i = 0; i < books.length; i++) {
    final open = i == openIndex;
    if (i > 0) x += open || i - 1 == openIndex ? openGap : gap;
    slots.add(x);
    x += open ? cover : books[i].thickness;
  }
  return _Layout(slots, x);
}

double _clampD(double value, double min, double max) =>
    math.min(max, math.max(min, value));

Color _readableText(Color color) {
  final luminance = 0.2126 * color.r + 0.7152 * color.g + 0.0722 * color.b;
  return luminance > 0.55 ? const Color(0xFF1C1917) : const Color(0xFFFAFAF9);
}

// CSS rotateX and rotateY, in degrees, as matrices on column vectors.
Matrix4 _rotX(double degrees) {
  final r = degrees * math.pi / 180;
  final c = math.cos(r);
  final s = math.sin(r);
  return Matrix4.identity()
    ..setEntry(1, 1, c)
    ..setEntry(1, 2, -s)
    ..setEntry(2, 1, s)
    ..setEntry(2, 2, c);
}

Matrix4 _rotY(double degrees) {
  final r = degrees * math.pi / 180;
  final c = math.cos(r);
  final s = math.sin(r);
  return Matrix4.identity()
    ..setEntry(0, 0, c)
    ..setEntry(0, 2, s)
    ..setEntry(2, 0, -s)
    ..setEntry(2, 2, c);
}

/// CSS `transform-origin`: move the origin to ([ox], [oy], [oz]), apply [m],
/// and move back.
Matrix4 _around(double ox, double oy, double oz, Matrix4 m) =>
    Matrix4.translationValues(ox, oy, oz) *
    m *
    Matrix4.translationValues(-ox, -oy, -oz);

/// Projects the point (x, y) of a flat face placed by [m] onto the screen.
Offset _project(Matrix4 m, double x, double y) {
  final w = m.entry(3, 0) * x + m.entry(3, 1) * y + m.entry(3, 3);
  return Offset(
    (m.entry(0, 0) * x + m.entry(0, 1) * y + m.entry(0, 3)) / w,
    (m.entry(1, 0) * x + m.entry(1, 1) * y + m.entry(1, 3)) / w,
  );
}

/// Depth of the point (x, y) of a face placed by [m]. Larger is nearer the
/// viewer.
double _depth(Matrix4 m, double x, double y) {
  final w = m.entry(3, 0) * x + m.entry(3, 1) * y + m.entry(3, 3);
  return (m.entry(2, 0) * x + m.entry(2, 1) * y + m.entry(2, 3)) / w;
}

/// Whether a face of [w] by [h] placed by [m] faces the viewer. A face turned
/// away projects with its winding reversed, which CSS hides with
/// `backface-visibility: hidden`.
bool _facesViewer(Matrix4 m, double w, double h) {
  final p0 = _project(m, 0, 0);
  final p1 = _project(m, w, 0);
  final p2 = _project(m, 0, h);
  final cross =
      (p1.dx - p0.dx) * (p2.dy - p0.dy) - (p1.dy - p0.dy) * (p2.dx - p0.dx);
  return cross > 0;
}

final Matrix4 _perspectiveMatrix = Matrix4.identity()
  ..setEntry(3, 2, -1 / _perspective);

class _BeuiBookshelfState extends State<BeuiBookshelf>
    with TickerProviderStateMixin {
  // Panning the row with a drag or the wheel. Its value is in inner pixels.
  late final SingleMotionController _pan;
  final Map<String, FocusNode> _focusNodes = {};
  final Map<String, ValueNotifier<int>> _bands = {};
  final Stopwatch _tapClock = beuiStopwatch()..start();
  Duration _lastTap = const Duration(hours: -1);

  String? _uncontrolled;
  // The open id as of the last build, to notice a change from outside.
  String? _renderedOpen;
  String? _closingId;
  String? _hoverId;
  bool _reduce = false;

  // Set during layout, read by the drag and wheel handlers.
  double _fit = 1;
  double _panMin = 0;
  double _panMax = 0;
  double _dragStartPan = 0;
  double _dragDx = 0;
  // Last layout, so a book that takes focus can be panned into view.
  List<double> _slots = const [];
  double _rowX = 0;
  double _visible = 0;
  bool _overflowing = false;

  String? get _openId => widget.value ?? _uncontrolled;

  @override
  void initState() {
    super.initState();
    _uncontrolled = widget.defaultValue;
    _renderedOpen = _openId;
    _pan = SingleMotionController(
      motion: _turnMotion,
      vsync: this,
      initialValue: 0,
    );
  }

  @override
  void didUpdateWidget(BeuiBookshelf oldWidget) {
    super.didUpdateWidget(oldWidget);
    final ids = {for (final b in widget.books) b.id};
    for (final id in _bands.keys.toList()) {
      if (!ids.contains(id)) {
        _bands.remove(id)?.dispose();
        _focusNodes.remove(id)?.dispose();
      }
    }
    // A parent that hands back null closes the shelf. Without this the book last
    // opened by a tap would come back.
    if (widget.value != oldWidget.value) _uncontrolled = widget.value;
    if (_openId != _renderedOpen) {
      // A book opened or closed from outside: the old one still turns back.
      _closingId = _renderedOpen;
      _openChanged();
    }
  }

  @override
  void dispose() {
    _pan.dispose();
    for (final node in _focusNodes.values) {
      node.dispose();
    }
    for (final band in _bands.values) {
      band.dispose();
    }
    super.dispose();
  }

  FocusNode _nodeFor(String id) =>
      _focusNodes.putIfAbsent(id, () => FocusNode(debugLabel: 'Book $id'));

  ValueNotifier<int> _bandFor(String id) =>
      _bands.putIfAbsent(id, () => ValueNotifier<int>(1));

  // Re-centres a row the drag panned, on every open, close or switch. The
  // row's own move runs on the same timing, so the two read as one.
  void _openChanged() {
    if (_pan.value == 0) return;
    if (_reduce) {
      _pan.value = 0;
    } else {
      _pan.animateTo(0);
    }
  }

  void _setOpen(String? id) {
    final current = _openId;
    if (id == current) return;
    if (widget.value == null) {
      setState(() {
        _uncontrolled = id;
        _closingId = current;
      });
    } else {
      setState(() => _closingId = current);
    }
    widget.onValueChange?.call(id);
    _openChanged();
    // A switch plays only the new book's slide; two at once is noise.
    beuiPlaySound(
      context,
      id == null ? _pushSound : _pullSound,
      enabled: widget.sound,
    );
  }

  void _onHover(String id, bool over, bool open) {
    setState(() {
      if (over) {
        _hoverId = id;
      } else if (_hoverId == id) {
        _hoverId = null;
      }
    });
    if (over && !open && _tapClock.elapsed - _lastTap >= _tapGap) {
      _lastTap = _tapClock.elapsed;
      beuiPlaySound(context, _tapSound, enabled: widget.sound);
    }
  }

  void _onSettled(String id) {
    if (!mounted || _closingId != id) return;
    setState(() => _closingId = null);
  }

  // A book that takes focus is panned into view. Off the edge of the frame it
  // would be clipped, and a screen reader could not reach it.
  void _reveal(int i) {
    if (!_overflowing || i >= _slots.length) return;
    final book = widget.books[i];
    // The row centres on the open book by itself.
    if (_openId == book.id) return;
    final width = book.thickness;
    final left = _visible / 2 + _rowX + _slots[i] + _pan.value;
    var target = _pan.value;
    if (left < 0) {
      target -= left;
    } else if (left + width > _visible) {
      target -= left + width - _visible;
    }
    target = _clampD(target, _panMin, _panMax);
    if (target == _pan.value) return;
    if (_reduce) {
      _pan.value = target;
    } else {
      _pan.animateTo(target);
    }
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    // A held arrow keeps browsing. Left alone, its repeats would move focus off
    // the shelf.
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    final books = widget.books;
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.escape) {
      if (_openId == null) return KeyEventResult.ignored;
      _setOpen(null);
      return KeyEventResult.handled;
    }
    final index = books.indexWhere((b) => _nodeFor(b.id).hasFocus);
    if (index < 0) return KeyEventResult.ignored;
    int next;
    if (key == LogicalKeyboardKey.arrowRight ||
        key == LogicalKeyboardKey.arrowDown) {
      next = index + 1;
    } else if (key == LogicalKeyboardKey.arrowLeft ||
        key == LogicalKeyboardKey.arrowUp) {
      next = index - 1;
    } else if (key == LogicalKeyboardKey.home) {
      next = 0;
    } else if (key == LogicalKeyboardKey.end) {
      next = books.length - 1;
    } else {
      return KeyEventResult.ignored;
    }
    next = _clampD(next.toDouble(), 0, books.length - 1.0).round();
    _nodeFor(books[next].id).requestFocus();
    // Browsing with a book open keeps one open, like pulling the next one out.
    final openId = _openId;
    if (openId != null) _setOpen(books[next].id);
    return KeyEventResult.handled;
  }

  void _onDragStart(DragStartDetails _) {
    _pan.stop();
    _dragStartPan = _pan.value;
    _dragDx = 0;
  }

  void _onDragUpdate(DragUpdateDetails details) {
    _dragDx += details.delta.dx;
    final raw = _dragStartPan + _dragDx / _fit;
    final over = raw > _panMax
        ? raw - _panMax
        : raw < _panMin
        ? raw - _panMin
        : 0.0;
    _pan.value = raw - over + over * _rubber;
  }

  void _onDragEnd(DragEndDetails details) {
    final velocity = details.primaryVelocity ?? 0;
    final target = _clampD(
      _pan.value + (velocity * _fling) / _fit,
      _panMin,
      _panMax,
    );
    if (_reduce) {
      _pan.value = target;
    } else {
      _pan.animateTo(target);
    }
  }

  void _onPointerSignal(PointerSignalEvent event) {
    if (event is! PointerScrollEvent) return;
    final dx = event.scrollDelta.dx;
    if (_panMax == _panMin || dx.abs() <= event.scrollDelta.dy.abs()) return;
    _pan.stop();
    _pan.value = _clampD(_pan.value - dx / _fit, _panMin, _panMax);
  }

  @override
  Widget build(BuildContext context) {
    final t = BeuiTranslator.of(
      context,
      'bookshelf',
      beuiBookshelfMessages,
      widget.labels,
    );
    final reduce = MediaQuery.disableAnimationsOf(context);
    _reduce = reduce;
    _renderedOpen = _openId;
    final ring = BeuiColors.resolve(context).focusRing;
    final books = widget.books;
    final openId = _openId;
    final openIndex = books.indexWhere((b) => b.id == openId);
    final height = widget.height;
    final cover = (height * widget.coverRatio).roundToDouble();

    return Semantics(
      container: true,
      explicitChildNodes: true,
      label: t('label'),
      child: Focus(
        canRequestFocus: false,
        skipTraversal: true,
        onKeyEvent: _onKey,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final closed = _layoutShelf(
              books,
              -1,
              cover,
              widget.gap,
              widget.openGap,
            );
            final shelf = _layoutShelf(
              books,
              openIndex,
              cover,
              widget.gap,
              widget.openGap,
            );
            final frameWidth = constraints.hasBoundedWidth
                ? constraints.maxWidth
                : shelf.width;
            // Fit the closed shelf to the frame. An open book that no longer
            // fits pans the row, so it stays in view.
            final fit = frameWidth > 0 && closed.width > frameWidth
                ? frameWidth / closed.width
                : 1.0;
            final visible = frameWidth > 0 ? frameWidth / fit : shelf.width;
            // Static per width, so the fade doesn't pop as books open.
            final canOverflow =
                frameWidth > 0 &&
                closed.width + cover + 2 * widget.openGap > visible;
            final overflowing = openIndex >= 0 && shelf.width > visible;

            var rowX = -shelf.width / 2;
            if (overflowing) {
              final center = shelf.slots[openIndex] + cover / 2;
              rowX = _clampD(-center, visible / 2 - shelf.width, -visible / 2);
            }
            _fit = fit;
            _panMin = overflowing ? visible / 2 - shelf.width - rowX : 0;
            _panMax = overflowing ? -visible / 2 - rowX : 0;
            _slots = shelf.slots;
            _rowX = rowX;
            _visible = visible;
            _overflowing = overflowing;

            final frameHeight = (height + _headroom) * fit;
            final inner = Size(visible, height + _headroom);
            final slideDelay = reduce || openIndex < 0 ? Duration.zero : _lag;

            Widget frame = SizedBox(
              width: frameWidth,
              height: frameHeight,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  // Centred on the frame, then scaled about its centre.
                  Positioned(
                    left: frameWidth / 2 - visible / 2,
                    top: frameHeight / 2 - inner.height / 2,
                    width: visible,
                    height: inner.height,
                    child: Transform.scale(
                      scale: fit,
                      alignment: Alignment.center,
                      child: ListenableBuilder(
                        listenable: Listenable.merge([
                          for (final book in books) _bandFor(book.id),
                        ]),
                        builder: (context, _) {
                          // Books paint by band, then in shelf order. The open
                          // book is on top, a closing one behind it.
                          final order = [
                            for (final band in const [1, 2, 3])
                              for (var i = 0; i < books.length; i++)
                                if (_bandFor(books[i].id).value == band) i,
                          ];
                          return SizedBox(
                            width: inner.width,
                            height: inner.height,
                            child: Stack(
                              clipBehavior: Clip.none,
                              children: [
                                for (final i in order)
                                  Positioned.fill(
                                    key: ValueKey(books[i].id),
                                    child: _BeuiBookshelfBookView(
                                      book: books[i],
                                      name: books[i].author == null
                                          ? t('book', {'title': books[i].title})
                                          : t('bookWithAuthor', {
                                              'title': books[i].title,
                                              'author': books[i].author!,
                                            }),
                                      shelfX: rowX + shelf.slots[i],
                                      slideDelay: slideDelay,
                                      pan: _pan,
                                      open: i == openIndex,
                                      closing: books[i].id == _closingId,
                                      hovered: _hoverId == books[i].id,
                                      tilt: widget.tilt,
                                      reduce: reduce,
                                      height: height,
                                      cover: cover,
                                      inner: inner,
                                      ring: ring,
                                      band: _bandFor(books[i].id),
                                      focusNode: _nodeFor(books[i].id),
                                      onToggle: () => _setOpen(
                                        i == openIndex ? null : books[i].id,
                                      ),
                                      onHover: (over) => _onHover(
                                        books[i].id,
                                        over,
                                        i == openIndex,
                                      ),
                                      onSettled: () => _onSettled(books[i].id),
                                      onFocused: () => _reveal(i),
                                    ),
                                  ),
                              ],
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                ],
              ),
            );

            if (canOverflow) {
              // Books cut by the edge fade out, so the row reads as continuing.
              final edge = _clampD(_edgeFade / frameWidth, 0, 0.5);
              frame = ShaderMask(
                blendMode: BlendMode.dstIn,
                shaderCallback: (rect) => LinearGradient(
                  colors: const [
                    Color(0x00000000),
                    Color(0xFF000000),
                    Color(0xFF000000),
                    Color(0x00000000),
                  ],
                  stops: [0, edge, 1 - edge, 1],
                ).createShader(rect),
                child: frame,
              );
            }

            return GestureDetector(
              // Only a shelf that overflows pans. A drag on a shelf that fits
              // belongs to the page, as it does on a vertical one.
              excludeFromSemantics: true,
              onHorizontalDragStart: overflowing ? _onDragStart : null,
              onHorizontalDragUpdate: overflowing ? _onDragUpdate : null,
              onHorizontalDragEnd: overflowing ? _onDragEnd : null,
              child: Listener(
                onPointerSignal: _onPointerSignal,
                child: ClipRect(child: frame),
              ),
            );
          },
        ),
      ),
    );
  }
}

/// One book: its shadow, spine, cover and a flat hit button.
class _BeuiBookshelfBookView extends StatefulWidget {
  const _BeuiBookshelfBookView({
    required this.book,
    required this.name,
    required this.shelfX,
    required this.slideDelay,
    required this.pan,
    required this.open,
    required this.closing,
    required this.hovered,
    required this.tilt,
    required this.reduce,
    required this.height,
    required this.cover,
    required this.inner,
    required this.ring,
    required this.band,
    required this.focusNode,
    required this.onFocused,
    required this.onToggle,
    required this.onHover,
    required this.onSettled,
  });

  final BeuiBookshelfBook book;
  final String name;
  final double shelfX;
  final Duration slideDelay;
  final SingleMotionController pan;
  final bool open;
  final bool closing;
  final bool hovered;
  final bool tilt;
  final bool reduce;
  final double height;
  final double cover;
  final Size inner;
  final Color ring;
  final ValueNotifier<int> band;
  final FocusNode focusNode;
  final VoidCallback onFocused;
  final VoidCallback onToggle;
  final ValueChanged<bool> onHover;
  final VoidCallback onSettled;

  @override
  State<_BeuiBookshelfBookView> createState() => _BeuiBookshelfBookViewState();
}

class _BeuiBookshelfBookViewState extends State<_BeuiBookshelfBookView>
    with BeuiInputModalityAware, TickerProviderStateMixin {
  late final List<SingleMotionController> _c;
  late final List<double?> _targets;
  final List<Timer?> _timers = List.filled(_channelCount, null);
  late final Listenable _scenery;
  bool _bandQueued = false;

  @override
  void initState() {
    super.initState();
    _c = [
      for (var i = 0; i < _channelCount; i++)
        SingleMotionController(
          motion: _turnMotion,
          vsync: this,
          initialValue: 0,
        ),
    ];
    _targets = List<double?>.filled(_channelCount, null);
    // A shelf that mounts is already in its state: no entrance animation.
    _sync(instant: true);
    _scenery = Listenable.merge([..._c, widget.pan]);
    _c[_kTurnRy].addListener(_queueBand);
    _queueBand();
  }

  @override
  void didUpdateWidget(_BeuiBookshelfBookView oldWidget) {
    super.didUpdateWidget(oldWidget);
    _sync(instant: false);
    _queueBand();
  }

  @override
  void dispose() {
    for (var i = 0; i < _channelCount; i++) {
      _timers[i]?.cancel();
    }
    _c[_kTurnRy].removeListener(_queueBand);
    for (final c in _c) {
      c.dispose();
    }
    super.dispose();
  }

  // Drives every channel toward this book's state. A channel moves only when
  // its target changes, so a rebuild never restarts a move.
  void _sync({required bool instant}) {
    final w = widget;
    final turned = w.open && !w.reduce;
    final lifted = w.hovered && !w.open && !w.reduce;
    final leaving = w.closing && !w.open;
    final turn = (w.cover - w.book.thickness) / 2;
    final pullDelay = leaving ? _lag : Duration.zero;
    final turnDelay = w.open ? _lag : Duration.zero;
    final canTilt = w.tilt && turned;
    // Reduced motion never moves a book: its values jump, and only the fades
    // animate.
    final jump = instant || w.reduce;

    _goTo(_kShelfX, w.shelfX, _turnMotion, w.slideDelay, instant: jump);
    _goTo(
      _kPullY,
      lifted ? -_hoverLift : 0,
      _pullMotion,
      pullDelay,
      instant: jump,
    );
    _goTo(
      _kPullZ,
      turned
          ? _pullDepth
          : lifted
          ? _hoverDepth
          : 0,
      _pullMotion,
      pullDelay,
      instant: jump,
      onSettled: leaving ? w.onSettled : null,
    );
    _goTo(
      _kPullRx,
      lifted ? -_hoverTip : 0,
      _pullMotion,
      pullDelay,
      instant: jump,
    );
    _goTo(
      _kTurnShift,
      turned ? turn : 0,
      _turnMotion,
      turnDelay,
      instant: jump,
    );
    _goTo(_kTurnRy, turned ? -90 : 0, _turnMotion, turnDelay, instant: jump);
    _goTo(
      _kOpenT,
      w.open ? 1 : 0,
      w.reduce ? _fadeMotion : _pullMotion,
      Duration.zero,
      instant: instant,
    );
    if (!canTilt) {
      _goTo(_kTiltX, 0, beuiSpringMouse, Duration.zero, instant: instant);
      _goTo(_kTiltY, 0, beuiSpringMouse, Duration.zero, instant: instant);
    }
    // With reduced motion the open book's spine fades out and its cover fades
    // in over the shelf. Otherwise both stay put, as upstream.
    _goTo(
      _kSpineOpacity,
      w.reduce && w.open ? 0 : 1,
      _fadeMotion,
      Duration.zero,
      instant: instant,
    );
    _goTo(
      _kCoverOpacity,
      w.reduce && !w.open ? 0 : 1,
      _fadeMotion,
      Duration.zero,
      instant: instant,
    );
  }

  void _goTo(
    int i,
    double target,
    Motion motion,
    Duration delay, {
    required bool instant,
    VoidCallback? onSettled,
  }) {
    final c = _c[i];
    if (instant) {
      _timers[i]?.cancel();
      _timers[i] = null;
      _targets[i] = target;
      c.value = target;
      return;
    }
    if (_targets[i] == target) return;
    _targets[i] = target;
    _timers[i]?.cancel();
    _timers[i] = null;
    c.motion = motion;
    if (delay == Duration.zero) {
      _settle(c.animateTo(target), onSettled);
    } else {
      _timers[i] = Timer(delay, () {
        _timers[i] = null;
        if (mounted) _settle(c.animateTo(target), onSettled);
      });
    }
  }

  void _settle(Future<void> move, VoidCallback? onSettled) {
    if (onSettled == null) return;
    move.then((_) {
      if (mounted) onSettled();
    }, onError: (_) {});
  }

  // Which of the book's faces is in front. A book that is more than half
  // turned toward the viewer paints over its neighbours. The write waits for
  // the frame, since it can come from inside a build.
  void _queueBand() {
    if (_bandQueued) return;
    _bandQueued = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _bandQueued = false;
      if (!mounted) return;
      final turnedFront = _c[_kTurnRy].value < -45;
      final int band;
      if (widget.open) {
        band = widget.reduce || turnedFront ? 3 : 1;
      } else if (widget.closing && !widget.reduce && turnedFront) {
        band = 2;
      } else {
        band = 1;
      }
      if (widget.band.value != band) widget.band.value = band;
    });
  }

  void _pointerMoved(Offset local, Size box) {
    if (!widget.tilt || !widget.open || widget.reduce) return;
    if (box.width <= 0 || box.height <= 0) return;
    final px = _clampD(local.dx / box.width, 0, 1);
    final py = _clampD(local.dy / box.height, 0, 1);
    _goTo(
      _kTiltY,
      (px - 0.5) * 2 * _maxTilt,
      beuiSpringMouse,
      Duration.zero,
      instant: false,
    );
    _goTo(
      _kTiltX,
      (0.5 - py) * 2 * _maxTilt,
      beuiSpringMouse,
      Duration.zero,
      instant: false,
    );
  }

  void _pointerLeft() {
    _goTo(_kTiltX, 0, beuiSpringMouse, Duration.zero, instant: false);
    _goTo(_kTiltY, 0, beuiSpringMouse, Duration.zero, instant: false);
  }

  @override
  Widget build(BuildContext context) {
    final book = widget.book;
    final text = book.textColor ?? _readableText(book.color);
    final base = DefaultTextStyle.of(context).style;
    final spine = _spineContent(base, text);
    final cover = _coverContent(base, text);
    return AnimatedBuilder(
      animation: _scenery,
      builder: (context, _) => _scene(spine, cover),
    );
  }

  Widget _scene(Widget spineContent, Widget coverContent) {
    final w = widget;
    final v = [for (final c in _c) c.value];
    final h = w.height;
    final cover = w.cover;
    final thickness = w.book.thickness;
    final inner = w.inner;
    final reduce = w.reduce;

    final x = v[_kShelfX] + w.pan.value;
    final baseX = inner.width / 2 + x;
    final baseY = (inner.height - h) / 2;
    final camera = _around(
      inner.width / 2,
      inner.height / 2,
      0,
      _perspectiveMatrix,
    );
    final book = Matrix4.translationValues(baseX, baseY, 0);
    // Pull: off the shelf toward the viewer, or a lift and tip on hover. The
    // origin sits on the front-bottom edge, like a book hooked by its top.
    final pull = _around(
      thickness / 2,
      h,
      0,
      Matrix4.translationValues(0, v[_kPullY], v[_kPullZ]) * _rotX(v[_kPullRx]),
    );
    // Tilt: the open cover leans toward the pointer.
    final tilt = _around(
      cover / 2,
      h / 2,
      0,
      _rotX(v[_kTiltX]) * _rotY(v[_kTiltY]),
    );
    // Turn: spine to cover, round the middle of the book.
    final turn = _around(
      thickness / 2,
      h / 2,
      -cover / 2,
      Matrix4.translationValues(v[_kTurnShift], 0, v[_kTurnShift]) *
          _rotY(v[_kTurnRy]),
    );
    final spineM = camera * book * pull * tilt * turn;
    // The cover hinges on the spine's right edge and runs back into the shelf.
    final coverLocal = reduce
        ? Matrix4.identity()
        : _around(
            0,
            h / 2,
            0,
            Matrix4.translationValues(thickness, 0, 0) * _rotY(90),
          );
    final coverM = spineM * coverLocal;
    final openT = _clampD(v[_kOpenT], 0, 1);
    final shadowScale = reduce ? 1.0 : 0.6 + 0.4 * openT;
    // A soft pool under the open book, spreading as it comes off the shelf.
    final shadowM =
        camera *
        book *
        pull *
        Matrix4.translationValues(0, h - 12, -2) *
        _around(cover / 2, 14, 0, Matrix4.diagonal3Values(shadowScale, 1, 1));

    final turnT = _clampD(v[_kTurnRy], -90, 0);
    final spineFace = _face(
      matrix: spineM,
      visible: _facesViewer(spineM, thickness, h),
      width: thickness,
      height: h,
      radius: BorderRadius.circular(2),
      opacity: v[_kSpineOpacity],
      content: spineContent,
      shade: reduce ? 0 : _sideShade * (1 - (turnT + 90) / 90),
    );
    final coverFace = _face(
      matrix: coverM,
      visible: _facesViewer(coverM, cover, h),
      width: cover,
      height: h,
      radius: const BorderRadius.only(
        topLeft: Radius.circular(2),
        bottomLeft: Radius.circular(2),
        topRight: Radius.circular(3),
        bottomRight: Radius.circular(3),
      ),
      opacity: v[_kCoverOpacity],
      content: coverContent,
      shade: reduce ? 0 : _sideShade * ((turnT + 90) / 90),
    );
    // Nearer faces paint over farther ones, as the 3D context sorts them.
    final spineFirst =
        _depth(spineM, thickness / 2, h / 2) <=
        _depth(coverM, cover / 2, h / 2);

    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned(
          left: 0,
          top: 0,
          child: ExcludeSemantics(
            child: IgnorePointer(
              child: Transform(
                transform: shadowM,
                transformHitTests: false,
                child: Opacity(
                  opacity: openT,
                  child: CustomPaint(
                    size: Size(cover, 28),
                    painter: const _ShadowPainter(),
                  ),
                ),
              ),
            ),
          ),
        ),
        if (spineFirst) spineFace else coverFace,
        if (spineFirst) coverFace else spineFace,
        Positioned(
          left: baseX,
          top: baseY,
          child: _hitButton(w.open ? cover : thickness, h),
        ),
      ],
    );
  }

  /// One face of the book, placed by its own 3D matrix. The focus ring goes
  /// round the face, so it turns with the book.
  Widget _face({
    required Matrix4 matrix,
    required bool visible,
    required double width,
    required double height,
    required BorderRadius radius,
    required double opacity,
    required Widget content,
    required double shade,
  }) {
    final focused = widget.focusNode.hasFocus && focusFromKeyboard;
    return Positioned(
      left: 0,
      top: 0,
      child: ExcludeSemantics(
        child: IgnorePointer(
          child: Offstage(
            offstage: !visible,
            child: Transform(
              transform: matrix,
              transformHitTests: false,
              child: SizedBox(
                width: width,
                height: height,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Positioned.fill(
                      child: ClipRRect(
                        borderRadius: radius,
                        child: Opacity(
                          opacity: opacity.clamp(0.0, 1.0),
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              content,
                              if (shade > 0)
                                ColoredBox(
                                  color: Color.fromRGBO(0, 0, 0, shade),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    if (focused)
                      Positioned(
                        left: -4,
                        top: -4,
                        right: -4,
                        bottom: -4,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            border: Border.all(color: widget.ring, width: 2),
                            borderRadius: BorderRadius.only(
                              topLeft:
                                  radius.topLeft + const Radius.circular(4),
                              topRight:
                                  radius.topRight + const Radius.circular(4),
                              bottomLeft:
                                  radius.bottomLeft + const Radius.circular(4),
                              bottomRight:
                                  radius.bottomRight + const Radius.circular(4),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _hitButton(double width, double height) {
    return MouseRegion(
      onEnter: (_) => widget.onHover(true),
      onExit: (_) {
        widget.onHover(false);
        _pointerLeft();
      },
      onHover: (event) =>
          _pointerMoved(event.localPosition, Size(width, height)),
      child: Focus(
        focusNode: widget.focusNode,
        onFocusChange: (hasFocus) {
          setState(() {});
          if (hasFocus) widget.onFocused();
        },
        onKeyEvent: (node, event) {
          if (event is! KeyDownEvent) return KeyEventResult.ignored;
          final key = event.logicalKey;
          if (key == LogicalKeyboardKey.enter ||
              key == LogicalKeyboardKey.numpadEnter ||
              key == LogicalKeyboardKey.space) {
            widget.onToggle();
            return KeyEventResult.handled;
          }
          return KeyEventResult.ignored;
        },
        child: Semantics(
          button: true,
          enabled: true,
          toggled: widget.open,
          label: widget.name,
          onTap: widget.onToggle,
          child: GestureDetector(
            excludeFromSemantics: true,
            behavior: HitTestBehavior.opaque,
            onTap: widget.onToggle,
            child: SizedBox(width: width, height: height),
          ),
        ),
      ),
    );
  }

  Widget _spineContent(TextStyle base, Color text) {
    final author = widget.book.author;
    final height = widget.height;
    return SizedBox(
      width: widget.book.thickness,
      height: height,
      child: ColoredBox(
        color: widget.book.color,
        child: Stack(
          fit: StackFit.expand,
          children: [
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    Color(0x47000000),
                    Color(0x24FFFFFF),
                    Color(0x00FFFFFF),
                    Color(0x38000000),
                  ],
                  stops: [0, 0.28, 0.55, 1],
                ),
              ),
            ),
            // Rounded cloth: a hairline near each end of the spine.
            Positioned(
              left: 0,
              right: 0,
              top: 8,
              child: SizedBox(
                height: 1,
                child: ColoredBox(color: text.withValues(alpha: 0.3)),
              ),
            ),
            Positioned(
              left: 0,
              right: 0,
              bottom: 8,
              child: SizedBox(
                height: 1,
                child: ColoredBox(color: text.withValues(alpha: 0.3)),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Column(
                children: [
                  if (author != null)
                    ConstrainedBox(
                      constraints: BoxConstraints(
                        maxHeight: 0.3 * (height - 24),
                      ),
                      child: RotatedBox(
                        quarterTurns: 1,
                        child: Text(
                          author.toUpperCase(),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: _authorStyle(base, text),
                        ),
                      ),
                    ),
                  const SizedBox(height: 12),
                  Expanded(
                    child: Align(
                      alignment: Alignment.topCenter,
                      child: RotatedBox(
                        quarterTurns: 1,
                        child: Text(
                          widget.book.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: base.merge(
                            TextStyle(
                              color: text,
                              fontFamily: 'Georgia',
                              fontFamilyFallback: const [
                                'Cambria',
                                'Times New Roman',
                                'serif',
                              ],
                              fontSize: 14,
                              height: 1,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _coverContent(TextStyle base, Color text) {
    final author = widget.book.author;
    final image = widget.book.coverImage;
    final width = widget.cover;
    final height = widget.height;
    return SizedBox(
      width: width,
      height: height,
      child: ColoredBox(
        color: widget.book.color,
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (image != null)
              Image(
                image: image,
                fit: BoxFit.cover,
                width: width,
                height: height,
                excludeFromSemantics: true,
              )
            else
              Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    // The title takes the room above the author. At large text
                    // scales it is cut to the cover, as upstream clips it.
                    Expanded(
                      child: Text(
                        widget.book.title,
                        maxLines: 4,
                        overflow: TextOverflow.ellipsis,
                        style: base.merge(
                          TextStyle(
                            color: text,
                            fontFamily: 'Georgia',
                            fontFamilyFallback: const [
                              'Cambria',
                              'Times New Roman',
                              'Times',
                              'serif',
                            ],
                            fontSize: 20,
                            height: 1.25,
                          ),
                        ),
                      ),
                    ),
                    if (author != null)
                      Text(
                        author.toUpperCase(),
                        style: _authorStyle(base, text),
                      ),
                  ],
                ),
              ),
            // The hinge: the board folds into the spine a few px in.
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    Color(0x59000000),
                    Color(0x1AFFFFFF),
                    Color(0x1F000000),
                    Color(0x00000000),
                  ],
                  stops: [0, 0.03, 0.05, 0.09],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  TextStyle _authorStyle(TextStyle base, Color text) => base.merge(
    TextStyle(
      color: text.withValues(alpha: 0.75),
      fontSize: 11,
      height: 16 / 11,
      letterSpacing: 0.14 * 11,
    ),
  );
}

/// The soft pool under an open book: a closest-side radial gradient in an
/// ellipse as wide as the cover and 28px tall.
class _ShadowPainter extends CustomPainter {
  const _ShadowPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final radius = size.height / 2;
    canvas.save();
    canvas.translate(size.width / 2, radius);
    canvas.scale(size.width / (radius * 2), 1);
    canvas.drawCircle(
      Offset.zero,
      radius,
      Paint()
        ..shader = const RadialGradient(
          colors: [Color(0x6B000000), Color(0x00000000)],
        ).createShader(Rect.fromCircle(center: Offset.zero, radius: radius)),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_ShadowPainter oldDelegate) => false;
}
