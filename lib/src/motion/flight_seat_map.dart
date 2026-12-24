/// A 3D aircraft cabin for picking seats on a booking. The floor tips away from
/// the viewer, every seat stands as a cushion and seatback, and a passenger's
/// head pops up over the seat they pick. The grid is one tab stop with arrow
/// key movement, and a summary totals the chosen seats.
///
/// Port of `components/motion/flight-seat-map.tsx`.
library;

import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show FontFeature, ImageFilter, TileMode;

import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../locale/beui_locale.dart';
import '../sound/sound_engine.dart';
import '../sound/sound_provider.dart';
import '../sound/sounds.dart';
import '../theme/beui_colors.dart';
import '../tokens/icons.dart';
import '../tokens/motion.dart';
import '_announcer.dart';
import '_engine.dart';
import '_press_target.dart';
import '_svg_path.dart';
import 'micro/_micro_button.dart';
import 'tooltip.dart';

part '_flight_seat_map_cabin.dart';
part '_flight_seat_map_seat.dart';

/// English defaults for [BeuiFlightSeatMap]. Override any of them with
/// `labels`, or app-wide with a `BeuiLocaleProvider`.
///
/// `{seat}`, `{name}` are filled in per seat or passenger.
const Map<String, String> beuiFlightSeatMapMessages = {
  'map': 'Seat map',
  'row': 'Row',
  'aisleColumn': 'Aisle',
  'seat': 'Seat {seat}',
  'window': 'Window',
  'middle': 'Middle',
  'aisle': 'Aisle',
  'standard': 'Standard',
  'extra-legroom': 'Extra legroom',
  'premium': 'Premium',
  'available': 'Available',
  'taken': 'Taken',
  'legend': 'Seat types',
  'selectedFor': 'selected for {name}',
  'included': 'Included',
  'passengers': 'Passengers',
  'noSeat': 'No seat yet',
  'total': 'Total',
  'selected': 'Selected',
  'clear': 'Remove seat for {name}',
  'announce': 'Seat {seat} selected for {name}',
  'announceCleared': 'Seat removed for {name}',
  'hint': 'Pick a seat for {name}',
};

/// How a seat is sold: a plain seat, one with more room in front, or a premium
/// cabin seat.
enum BeuiSeatType {
  /// A plain seat.
  standard,

  /// A seat with more room in front, which is why its rows are spaced out.
  extraLegroom,

  /// A premium cabin seat.
  premium,
}

/// A run of rows that share a seat type and price.
@immutable
class BeuiSeatSection {
  /// Creates a section of rows from [from] to [to], inclusive.
  const BeuiSeatSection({
    required this.from,
    required this.to,
    this.type = BeuiSeatType.standard,
    this.price = 0,
  });

  /// First row number in the section.
  final int from;

  /// Last row number in the section, inclusive.
  final int to;

  /// Seat type for every seat in these rows.
  final BeuiSeatType type;

  /// Price of each seat in these rows, in the currency unit. Zero means the
  /// seats are included in the fare.
  final num price;
}

/// The cabin's shape: which seat letters sit where, and which rows exist.
@immutable
class BeuiSeatMapLayout {
  /// Creates a layout. [columns] are seat letters from left to right; an empty
  /// string marks an aisle, e.g. `["A", "B", "C", "", "D", "E", "F"]`.
  const BeuiSeatMapLayout({
    required this.columns,
    required this.sections,
    this.exitRows = const [],
    this.skipRows = const [],
  });

  /// Seat letters from left to right. An empty string is an aisle.
  final List<String> columns;

  /// Row ranges from front to back. Rows not covered by a section are not
  /// drawn.
  final List<BeuiSeatSection> sections;

  /// Rows with an emergency exit beside them, marked in green at both edges of
  /// the cabin floor.
  final List<int> exitRows;

  /// Row numbers the airline skips, such as 13.
  final List<int> skipRows;
}

/// Someone travelling on the booking who needs a seat.
@immutable
class BeuiSeatPassenger {
  /// Creates a passenger. [id] is the key in the selection map.
  const BeuiSeatPassenger({required this.id, required this.name});

  /// Stable id, used as the key in the selection map.
  final String id;

  /// Name shown in the switcher, the summary and seat labels.
  final String name;
}

/// Passenger id to seat id (such as `"12A"`), or null for a passenger without
/// a seat.
typedef BeuiSeatSelection = Map<String, String?>;

/// A seat picker for a booking: one tab stop with arrow key movement, a
/// passenger switcher and a total.
///
/// ```dart
/// BeuiFlightSeatMap(
///   layout: const BeuiSeatMapLayout(
///     columns: ['A', 'B', 'C', '', 'D', 'E', 'F'],
///     sections: [BeuiSeatSection(from: 1, to: 12)],
///   ),
///   passengers: const [BeuiSeatPassenger(id: 'p1', name: 'Maya Chen')],
///   taken: const ['3C', '12A'],
///   value: seats,
///   onChanged: (next) => setState(() => seats = next),
/// )
/// ```
///
/// Pass [value] to control the selection; leave it null to let the map keep
/// its own, starting from [defaultValue]. A parent that goes from a value back
/// to null clears the selection.
class BeuiFlightSeatMap extends StatefulWidget {
  /// Creates a seat map.
  const BeuiFlightSeatMap({
    required this.layout,
    required this.passengers,
    this.taken = const [],
    this.value,
    this.defaultValue = const {},
    this.onChanged,
    this.currency = 'USD',
    this.tilt = 42,
    this.sound = false,
    this.labels,
    super.key,
  });

  /// The cabin: seat columns, aisles, sections, exit rows and skipped rows.
  final BeuiSeatMapLayout layout;

  /// Everyone who needs a seat. One passenger makes it a single-seat picker.
  final List<BeuiSeatPassenger> passengers;

  /// Seat ids that are already taken, such as `["3C", "12A"]`.
  final List<String> taken;

  /// Selected seats, for controlled use. Null means uncontrolled.
  final BeuiSeatSelection? value;

  /// Selected seats at first, when uncontrolled.
  final BeuiSeatSelection defaultValue;

  /// Called with the whole selection whenever a passenger's seat changes.
  final ValueChanged<BeuiSeatSelection>? onChanged;

  /// ISO 4217 currency code for seat prices. Common codes get their symbol;
  /// others are written before the amount, as the code.
  final String currency;

  /// How far the cabin floor tips away from the viewer, in degrees. Zero draws
  /// it flat from above.
  final double tilt;

  /// Plays a pop when a head lands in a seat, a flick when a seat is given up,
  /// a click when switching passengers and a buzz on a taken seat. Off by
  /// default.
  final bool sound;

  /// Overrides any built-in string, keyed as [beuiFlightSeatMapMessages].
  final Map<String, String>? labels;

  @override
  State<BeuiFlightSeatMap> createState() => _BeuiFlightSeatMapState();
}

enum _Intro { waiting, running, done }

// Geometry, in logical pixels, from the source.
const double _seatW = 58;
const double _seatD = 52;
const double _backH = 46;
const double _peek = 19;
const double _head = 25;
const double _aisleW = 42;
const double _pad = 30;
const double _padBlock = 68;
const double _end = 110;
const double _gap = 4;
const double _headerH = 20;
const double _perspective = 2400;
const double _introStep = 0.045;

double _rowTop(_CabinRow row) => _pitch(row.type) + (row.sectionStart ? 14 : 0);

/// Space above each row: more in front of extra legroom rows.
double _pitch(BeuiSeatType type) => switch (type) {
  BeuiSeatType.standard => 10,
  BeuiSeatType.extraLegroom => 26,
  BeuiSeatType.premium => 16,
};

/// The cabin settling into its tilt on entry: a heavy, critically damped
/// glide, slower than any UI spring because it moves the whole scene.
const _cabinSettle = SpringMotion(
  SpringDescription(mass: 1, stiffness: 90, damping: 19),
);

String _positionKey(_SeatPosition position) => switch (position) {
  _SeatPosition.window => 'window',
  _SeatPosition.middle => 'middle',
  _SeatPosition.aisle => 'aisle',
};

class _Labels {
  const _Labels(this._translator, this._formatNumber, this._currency);

  final BeuiTranslator _translator;
  final BeuiNumberFormatter? _formatNumber;
  final String _currency;

  String call(String key, [Map<String, Object>? values]) =>
      _translator(key, values);

  String formatMoney(num value) =>
      _formatMoney(value, _currency, _formatNumber);

  /// The price, or "Included" for a seat in the fare.
  String money(num price) => price > 0 ? formatMoney(price) : this('included');
}

class _BeuiFlightSeatMapState extends State<BeuiFlightSeatMap> {
  late _Cabin _cabin;
  late BeuiSeatSelection _internal;
  late final double _mountTilt;
  String? _activeId;
  String? _cursor;
  String _announcement = '';
  _Intro _intro = _Intro.waiting;
  Timer? _introTimer;
  final Map<String, FocusNode> _nodes = {};
  final ValueNotifier<String?> _ringed = ValueNotifier<String?>(null);
  // Keeps the cabin and the passengers alive when the layout changes width.
  final GlobalKey _cabinKey = GlobalKey();
  final GlobalKey _passengersKey = GlobalKey();

  BeuiSeatSelection get _selection => widget.value ?? _internal;

  @override
  void initState() {
    super.initState();
    _cabin = _buildCabin(widget.layout);
    _internal = {...widget.defaultValue};
    _mountTilt = widget.tilt;
  }

  @override
  void didUpdateWidget(BeuiFlightSeatMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.layout, widget.layout)) {
      _cabin = _buildCabin(widget.layout);
    }
    // A parent that goes from a value back to null clears the selection.
    if (oldWidget.value != null && widget.value == null) {
      _internal = {...widget.defaultValue};
    }
  }

  @override
  void dispose() {
    _introTimer?.cancel();
    _ringed.dispose();
    for (final node in _nodes.values) {
      node.dispose();
    }
    super.dispose();
  }

  FocusNode _nodeFor(String id) => _nodes.putIfAbsent(id, () {
    final node = FocusNode(debugLabel: 'seat $id');
    // Moving focus onto a seat makes it the cursor, as the source's onFocus.
    node.addListener(() {
      if (node.hasFocus && mounted && _cursor != id) {
        setState(() => _cursor = id);
      }
    });
    return node;
  });

  bool _seated(BeuiSeatSelection selection, String id) =>
      (selection[id] ?? '').isNotEmpty;

  /// The passenger being seated: the one picked, else the first without a
  /// seat, else the first.
  BeuiSeatPassenger? _activePassenger(BeuiSeatSelection selection) {
    final passengers = widget.passengers;
    if (passengers.isEmpty) return null;
    for (final p in passengers) {
      if (p.id == _activeId) return p;
    }
    for (final p in passengers) {
      if (!_seated(selection, p.id)) return p;
    }
    return passengers.first;
  }

  /// Seat id to the passenger sitting there.
  Map<String, BeuiSeatPassenger> _occupants(BeuiSeatSelection selection) {
    final map = <String, BeuiSeatPassenger>{};
    for (final p in widget.passengers) {
      final seat = selection[p.id];
      if (seat != null && seat.isNotEmpty) map[seat] = p;
    }
    return map;
  }

  /// The roving tab stop: the cursor, else the active passenger's seat, else
  /// the first free seat.
  String? _tabStop() {
    final cursor = _cursor;
    if (cursor != null && _cabin.seats.containsKey(cursor)) return cursor;
    final selection = _selection;
    final active = _activePassenger(selection);
    final activeSeat = active == null ? null : selection[active.id];
    if (activeSeat != null && _cabin.seats.containsKey(activeSeat)) {
      return activeSeat;
    }
    final taken = widget.taken.toSet();
    final occupied = _occupants(selection);
    for (final row in _cabin.grid) {
      for (final seat in row) {
        if (!taken.contains(seat.id) && !occupied.containsKey(seat.id)) {
          return seat.id;
        }
      }
    }
    final grid = _cabin.grid;
    return grid.isNotEmpty && grid.first.isNotEmpty
        ? grid.first.first.id
        : null;
  }

  void _commit(BeuiSeatSelection next) {
    if (widget.value == null && mounted) setState(() => _internal = next);
    widget.onChanged?.call(next);
  }

  void _play(BeuiSound sound, {double volume = 1}) {
    beuiPlaySound(context, sound, enabled: widget.sound, volume: volume);
  }

  _Labels _labels(BuildContext context) => _Labels(
    BeuiTranslator.of(
      context,
      'flightSeatMap',
      beuiFlightSeatMapMessages,
      widget.labels,
    ),
    BeuiLocaleProvider.maybeOf(context)?.formatNumber,
    widget.currency,
  );

  void _onSeatPressed(_Seat seat) {
    // The seat pressed becomes the cursor, as the source's onPick.
    setState(() => _cursor = seat.id);
    final selection = _selection;
    final active = _activePassenger(selection);
    if (active == null) return;
    if (widget.taken.contains(seat.id)) {
      _play(BeuiSounds.buzz, volume: 0.6);
      return;
    }
    final holder = _occupants(selection)[seat.id];
    if (holder != null && holder.id != active.id) {
      // Someone else's seat: switch to that passenger.
      _play(BeuiSounds.select);
      setState(() => _activeId = holder.id);
      return;
    }
    final labels = _labels(context);
    if (holder != null) {
      _play(BeuiSounds.dismiss);
      _commit({...selection, active.id: null});
      if (mounted) {
        setState(() {
          _announcement = labels('announceCleared', {'name': active.name});
        });
      }
      return;
    }
    _play(BeuiSounds.pop);
    final next = {...selection, active.id: seat.id};
    _commit(next);
    // Move on to the next passenger still waiting for a seat.
    final passengers = widget.passengers;
    final start = passengers.indexOf(active);
    final waiting = [
      ...passengers.sublist(start + 1),
      ...passengers.sublist(0, start),
    ].where((p) => !_seated(next, p.id)).firstOrNull;
    if (!mounted) return;
    setState(() {
      _announcement = labels('announce', {
        'seat': seat.id,
        'name': active.name,
      });
      _activeId = waiting?.id ?? active.id;
    });
  }

  void _clearSeat(BeuiSeatPassenger passenger) {
    _play(BeuiSounds.dismiss);
    _commit({..._selection, passenger.id: null});
    if (!mounted) return;
    setState(() {
      _activeId = passenger.id;
      _announcement = _labels(context)('announceCleared', {
        'name': passenger.name,
      });
    });
  }

  void _switchTo(BeuiSeatPassenger passenger) {
    final active = _activePassenger(_selection);
    if (active?.id != passenger.id) _play(BeuiSounds.select);
    setState(() => _activeId = passenger.id);
  }

  String? _focusedSeatId() {
    for (final entry in _nodes.entries) {
      if (entry.value.hasFocus) return entry.key;
    }
    return null;
  }

  KeyEventResult _onGridKey(FocusNode node, KeyEvent event) {
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    final key = event.logicalKey;
    if (!_navKeys.contains(key)) return KeyEventResult.ignored;
    final ctrl = HardwareKeyboard.instance.isControlPressed;
    // The focused seat is where the keys start from. Each key steps from the
    // cursor as it stands, so two keys in one burst move two seats.
    final origin = _focusedSeatId();
    final tab = _tabStop();
    final current = _cursor;
    final from =
        current != null && current != tab && _cabin.seats.containsKey(current)
        ? current
        : (origin ?? tab);
    final at = from == null ? null : _cabin.seats[from];
    if (at == null) return KeyEventResult.handled;
    final next = _stepSeat(_cabin.grid, at, key, ctrl) ?? at;
    setState(() => _cursor = next.id);
    // Moving focus also scrolls the seat into view, as a browser does.
    final back = next.rowIndex < at.rowIndex;
    FocusTraversalPolicy.defaultTraversalRequestFocusCallback(
      _nodeFor(next.id),
      alignmentPolicy: back
          ? ScrollPositionAlignmentPolicy.keepVisibleAtStart
          : ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
    );
    return KeyEventResult.handled;
  }

  void _startIntro() {
    if (!mounted || _intro != _Intro.waiting) return;
    setState(() => _intro = _Intro.running);
    final span = _cabin.rows.length * _introStep + 0.7;
    _introTimer?.cancel();
    _introTimer = Timer(Duration(microseconds: (span * 1e6).round()), () {
      if (mounted) setState(() => _intro = _Intro.done);
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = BeuiColors.resolve(context);
    final pal = _Palette(colors);
    final reduce = MediaQuery.disableAnimationsOf(context);
    final labels = _labels(context);
    final selection = _selection;
    final occupant = _occupants(selection);
    final takenSet = widget.taken.toSet();
    final active = _activePassenger(selection);
    final tabStop = _tabStop();
    final intro = reduce ? _Intro.done : _intro;
    final risen = intro != _Intro.waiting;
    final rows = _cabin.rows;
    final layout = widget.layout;
    final columns = layout.columns;
    final firstAisle = columns.indexOf('');

    // The plane's flat size, from its parts.
    var gridW = 0.0;
    for (final letter in columns) {
      gridW += letter.isNotEmpty ? _seatW : _aisleW;
    }
    if (columns.length > 1) gridW += _gap * (columns.length - 1);
    final hullW = gridW + 2 * _pad + 2;
    var gridH = _headerH;
    for (final row in rows) {
      gridH += _rowTop(row) + _seatD;
    }
    final hullH = gridH + 2 * _padBlock + 2;

    // The floor's tilt in the stage, which is how far it reaches on screen.
    final tiltRad = widget.tilt * math.pi / 180;
    final perspective = Matrix4.identity()..setEntry(3, 2, -1 / _perspective);

    // Aisle carpet: JS `slice(0, firstAisle)` counts seats before the aisle,
    // and a negative end counts from the back.
    final sliceEnd = firstAisle < 0
        ? (columns.length + firstAisle).clamp(0, columns.length)
        : firstAisle;
    final carpetLeft =
        columns.sublist(0, sliceEnd).where((c) => c.isNotEmpty).length *
        (_seatW + _gap);

    final types = <BeuiSeatType>[];
    for (final row in rows) {
      if (!types.contains(row.type)) types.add(row.type);
    }

    final total = widget.passengers.fold<num>(0, (sum, p) {
      final seat = selection[p.id];
      if (seat == null || seat.isEmpty) return sum;
      return sum + (_cabin.seats[seat]?.price ?? 0);
    });

    String seatName(_Seat seat) {
      final holder = occupant[seat.id];
      final status = takenSet.contains(seat.id)
          ? labels('taken')
          : holder != null
          ? labels('selectedFor', {'name': holder.name})
          : labels('available');
      return [
        labels('seat', {'seat': seat.id}),
        labels(_positionKey(seat.position)),
        labels(_typeKey(seat.type)),
        labels.money(seat.price),
        status,
      ].join(', ');
    }

    final stage = LayoutBuilder(
      builder: (context, constraints) {
        final stageW = constraints.maxWidth;
        final fit = hullW > 0
            ? math.max(0.0, math.min(1.0, (stageW - 16) / hullW))
            : 1.0;
        // With the camera at the stage's bottom edge, a floor of depth h tipped
        // by θ spans h·cosθ·p / (p + h·sinθ), plus 36px of air.
        final stageH =
            (hullH *
                    fit *
                    math.cos(tiltRad) *
                    _perspective /
                    (_perspective + hullH * math.sin(tiltRad)))
                .ceilToDouble() +
            36;
        final floor = _buildFloor(
          pal: pal,
          layout: layout,
          rows: rows,
          gridW: gridW,
          gridH: gridH,
          hullW: hullW,
          hullH: hullH,
          carpetLeft: carpetLeft,
          firstAisle: firstAisle,
          labels: labels,
          occupant: occupant,
          takenSet: takenSet,
          active: active,
          tabStop: tabStop,
          risen: risen,
          intro: intro,
          reduce: reduce,
          seatName: seatName,
        );
        return _InViewProbe(
          amount: 0.25,
          enabled: !reduce && intro == _Intro.waiting,
          screen: MediaQuery.sizeOf(context),
          scrollable: Scrollable.maybeOf(context)?.context,
          onInView: _startIntro,
          // No clip here: the source's `overflow-x-clip` never bites, because
          // the fit keeps the plane inside the stage. A clip would also hide
          // the far rows from the semantics tree, which clips to the box.
          // The cabin settles from a steeper angle while the seats stand up.
          // Its scale follows the fit to the stage.
          child: SizedBox(
            width: stageW,
            height: stageH,
            child: SingleMotionBuilder(
              value: intro == _Intro.waiting ? _mountTilt + 20 : widget.tilt,
              motion: _cabinSettle,
              builder: (context, angle, _) {
                // Plane-local → stage: the floor's tilt and fit about its
                // bottom centre, its place in the stage, then the camera
                // (perspective about the stage's bottom centre).
                final plane =
                    Matrix4.translationValues(hullW / 2, hullH, 0) *
                    Matrix4.diagonal3Values(fit, fit, 1) *
                    Matrix4.rotationX(angle * math.pi / 180) *
                    Matrix4.translationValues(-hullW / 2, -hullH, 0);
                final place = Matrix4.translationValues(
                  stageW / 2 - hullW / 2,
                  stageH - 16 - hullH,
                  0,
                );
                final camera =
                    Matrix4.translationValues(stageW / 2, stageH, 0) *
                    perspective *
                    Matrix4.translationValues(-stageW / 2, -stageH, 0);
                final matrix = (camera * place * plane) as Matrix4;
                final size = Size(hullW, hullH);
                return Stack(
                  children: [
                    RepaintBoundary(
                      child: IgnorePointer(
                        child: ExcludeSemantics(
                          child: _PerspectivePlane(
                            matrix: matrix,
                            planeSize: size,
                            child: floor.drawing,
                          ),
                        ),
                      ),
                    ),
                    _PerspectivePlane(
                      matrix: matrix,
                      planeSize: size,
                      child: floor.targets,
                    ),
                  ],
                );
              },
            ),
          ),
        );
      },
    );

    // Tab order follows the source's DOM: the cabin, then the passengers, at
    // any width.
    final cabinColumn = FocusTraversalOrder(
      key: _cabinKey,
      order: const NumericFocusOrder(1),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        mainAxisSize: MainAxisSize.min,
        children: [
          stage,
          const SizedBox(height: 12),
          _buildLegend(labels, pal, types),
        ],
      ),
    );

    final passengers = FocusTraversalOrder(
      key: _passengersKey,
      order: const NumericFocusOrder(2),
      child: _buildPassengerPanel(
        pal: pal,
        labels: labels,
        selection: selection,
        active: active,
        total: total,
        reduce: reduce,
      ),
    );

    return DefaultTextStyle.merge(
      style: TextStyle(fontSize: 14, height: 20 / 14, color: pal.foreground),
      child: FocusTraversalGroup(
        policy: OrderedTraversalPolicy(),
        child: LayoutBuilder(
          builder: (context, constraints) {
            // The container query @3xl: 48rem.
            final wide = constraints.maxWidth >= 768;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (wide)
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: cabinColumn),
                      const SizedBox(width: 24),
                      SizedBox(width: 272, child: passengers),
                    ],
                  )
                else
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      passengers,
                      const SizedBox(height: 16),
                      cabinColumn,
                    ],
                  ),
                BeuiAnnouncer(_announcement),
              ],
            );
          },
        ),
      ),
    );
  }

  /// The cabin on its floor, as a drawing and as the targets that lie over it.
  ({Widget drawing, Widget targets}) _buildFloor({
    required _Palette pal,
    required BeuiSeatMapLayout layout,
    required List<_CabinRow> rows,
    required double gridW,
    required double gridH,
    required double hullW,
    required double hullH,
    required double carpetLeft,
    required int firstAisle,
    required _Labels labels,
    required Map<String, BeuiSeatPassenger> occupant,
    required Set<String> takenSet,
    required BeuiSeatPassenger? active,
    required String? tabStop,
    required bool risen,
    required _Intro intro,
    required bool reduce,
    required String Function(_Seat) seatName,
  }) {
    final columns = layout.columns;
    const micro = TextStyle(fontSize: 11, height: 16 / 11);

    List<Widget> spaced(List<Widget> items) => [
      for (var i = 0; i < items.length; i++) ...[
        if (i > 0) const SizedBox(width: _gap),
        items[i],
      ],
    ];

    // The whole cabin is drawn on one canvas, with nothing in it that needs a
    // layer of its own. An upright seatback is edge-on to the floor, and the
    // engine drops a layer's drawing when it looks flat in that layer. So what
    // makes layers (a tooltip's anchor) sits in [targets], over the drawing.
    Widget rowOf(_CabinRow row, List<Widget> cells) => Padding(
      padding: EdgeInsets.only(top: _rowTop(row)),
      child: Row(
        // Seat A is on the left of the plane in every language, and the arrow
        // keys and the carpet count on it.
        textDirection: TextDirection.ltr,
        mainAxisSize: MainAxisSize.min,
        children: spaced(cells),
      ),
    );

    final headerStyle = micro.copyWith(
      fontWeight: FontWeight.w600,
      color: pal.mutedForeground,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    final drawnRows = <Widget>[
      SizedBox(
        height: _headerH,
        child: Row(
          textDirection: TextDirection.ltr,
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: spaced([
            for (final letter in columns)
              SizedBox(
                width: letter.isEmpty ? _aisleW : _seatW,
                height: 16,
                child: Center(child: Text(letter, style: headerStyle)),
              ),
          ]),
        ),
      ),
    ];
    final targetRows = <Widget>[
      SizedBox(
        height: _headerH,
        child: Row(
          textDirection: TextDirection.ltr,
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: spaced([
            for (var i = 0; i < columns.length; i++)
              Semantics(
                label: columns[i].isNotEmpty
                    ? columns[i]
                    : labels(i == firstAisle ? 'row' : 'aisleColumn'),
                child: SizedBox(
                  width: columns[i].isEmpty ? _aisleW : _seatW,
                  height: 16,
                ),
              ),
          ]),
        ),
      ),
    ];

    for (final row in rows) {
      final top = _rowTop(row);
      final drawn = <Widget>[];
      final targets = <Widget>[];
      for (var i = 0; i < row.seats.length; i++) {
        final seat = row.seats[i];
        if (seat == null) {
          const blank = SizedBox(width: _aisleW, height: _seatD);
          final numbered = i == firstAisle;
          drawn.add(
            numbered
                ? SizedBox(
                    width: _aisleW,
                    height: _seatD,
                    child: Center(
                      child: Text('${row.row}', style: headerStyle),
                    ),
                  )
                : blank,
          );
          targets.add(
            numbered ? Semantics(label: '${row.row}', child: blank) : blank,
          );
          continue;
        }
        final holder = occupant[seat.id];
        final state = takenSet.contains(seat.id)
            ? _SeatState.taken
            : holder != null
            ? (holder.id == active?.id ? _SeatState.mine : _SeatState.other)
            : _SeatState.available;
        drawn.add(
          ValueListenableBuilder<String?>(
            valueListenable: _ringed,
            builder: (context, ringed, _) => _SeatVisual(
              seat: seat,
              pal: pal,
              state: state,
              holder: holder == null ? null : _initials(holder.name),
              risen: risen,
              introDelay: intro == _Intro.running
                  ? i * 0.015 + seat.rowIndex * _introStep
                  : null,
              reduce: reduce,
              focusVisible: ringed == seat.id,
            ),
          ),
        );
        targets.add(
          ExcludeFocusTraversal(
            excluding: seat.id != tabStop,
            child: BeuiTooltip(
              sideOffset: 14,
              arrow: true,
              content: _seatTip(
                seat: seat,
                state: state,
                holder: holder,
                labels: labels,
                pal: pal,
              ),
              child: BeuiPressTarget(
                label: seatName(seat),
                selected: holder != null,
                refuses: state == _SeatState.taken,
                focusNode: _nodeFor(seat.id),
                onActivate: (_) => _onSeatPressed(seat),
                builder: (context, press) {
                  _ringSeat(seat.id, press.focusVisible);
                  return const SizedBox(width: _seatW, height: _seatD);
                },
              ),
            ),
          ),
        );
      }
      drawnRows.add(
        Stack(
          clipBehavior: Clip.none,
          children: [
            rowOf(row, drawn),
            if (row.exit) ...[
              Positioned(
                left: -20,
                top: top + 4,
                width: 6,
                height: _seatD - 8,
                child: _ExitMark(pal: pal),
              ),
              Positioned(
                right: -20,
                top: top + 4,
                width: 6,
                height: _seatD - 8,
                child: _ExitMark(pal: pal),
              ),
            ],
          ],
        ),
      );
      targetRows.add(rowOf(row, targets));
    }

    final targets = Padding(
      // Past the hull's border and floor margin.
      padding: const EdgeInsets.symmetric(
        horizontal: _pad + 1,
        vertical: _padBlock + 1,
      ),
      child: Semantics(
        container: true,
        label: labels('map'),
        explicitChildNodes: true,
        child: Focus(
          canRequestFocus: false,
          onKeyEvent: _onGridKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: targetRows,
          ),
        ),
      ),
    );

    final grid = SizedBox(
      width: gridW,
      height: gridH,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          // Carpet down the aisle, under the rows.
          Positioned(
            left: carpetLeft,
            top: 0,
            bottom: 0,
            width: _aisleW,
            child: ColoredBox(color: pal.floor),
          ),
          Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: drawnRows,
          ),
        ],
      ),
    );

    final drawing = SizedBox(
      width: hullW,
      height: hullH,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          // Shadow on the ground far below the plane.
          Positioned(
            left: 24,
            right: 24,
            top: 96,
            bottom: 96,
            child: Transform(
              transform: Matrix4.translationValues(0, 0, -70),
              child: CustomPaint(
                painter: _SoftBoxPainter(
                  color: pal.foreground.withValues(alpha: 0.15),
                  sigma: beuiBlurSigma(10),
                  radius: double.infinity,
                ),
              ),
            ),
          ),
          // Hull: the cabin floor, rounded at both ends.
          Container(
            decoration: BoxDecoration(
              color: pal.hull,
              border: Border.all(color: pal.foreground.withValues(alpha: 0.2)),
              borderRadius: BorderRadius.all(
                Radius.elliptical(hullW / 2, _end),
              ),
            ),
            padding: const EdgeInsets.symmetric(
              horizontal: _pad,
              vertical: _padBlock,
            ),
            child: grid,
          ),
        ],
      ),
    );
    return (drawing: drawing, targets: targets);
  }

  /// The seat that shows the focus ring. Set while the targets build, so it
  /// waits for the frame to end.
  void _ringSeat(String id, bool ringed) {
    if (ringed ? _ringed.value == id : _ringed.value != id) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (ringed) {
        _ringed.value = id;
      } else if (_ringed.value == id) {
        _ringed.value = null;
      }
    });
    WidgetsBinding.instance.scheduleFrame();
  }

  Widget _seatTip({
    required _Seat seat,
    required _SeatState state,
    required BeuiSeatPassenger? holder,
    required _Labels labels,
    required _Palette pal,
  }) {
    final right = state == _SeatState.taken
        ? labels('taken')
        : holder != null
        ? holder.name
        : labels.money(seat.price);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Text(
              labels('seat', {'seat': seat.id}),
              softWrap: false,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            const SizedBox(width: 16),
            Text(
              right,
              softWrap: false,
              style: TextStyle(
                color: pal.mutedForeground,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
        Text(
          '${labels(_positionKey(seat.position))} · ${labels(_typeKey(seat.type))}',
          softWrap: false,
          style: TextStyle(color: pal.mutedForeground),
        ),
      ],
    );
  }

  Widget _buildLegend(_Labels labels, _Palette pal, List<BeuiSeatType> types) {
    Widget item(Color swatch, String label) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 12,
          height: 12,
          decoration: BoxDecoration(
            color: swatch,
            borderRadius: BorderRadius.circular(4),
          ),
        ),
        const SizedBox(width: 6),
        Text(label),
      ],
    );

    return Semantics(
      container: true,
      label: labels('legend'),
      explicitChildNodes: true,
      child: DefaultTextStyle.merge(
        style: TextStyle(
          fontSize: 12,
          height: 16 / 12,
          color: pal.mutedForeground,
        ),
        child: Wrap(
          alignment: WrapAlignment.center,
          spacing: 12,
          runSpacing: 6,
          children: [
            for (final type in types)
              item(pal.fabric(type), labels(_typeKey(type))),
            item(pal.primary, labels('selected')),
            item(pal.taken, labels('taken')),
          ],
        ),
      ),
    );
  }

  Widget _buildPassengerPanel({
    required _Palette pal,
    required _Labels labels,
    required BeuiSeatSelection selection,
    required BeuiSeatPassenger? active,
    required num total,
    required bool reduce,
  }) {
    final passengers = widget.passengers;
    final switcher = passengers.length > 1;
    final rows = <Widget>[];
    for (var i = 0; i < passengers.length; i++) {
      final p = passengers[i];
      final seatId = selection[p.id];
      final seat = seatId == null || seatId.isEmpty
          ? null
          : _cabin.seats[seatId];
      final isActive = p.id == active?.id;
      final highlighted = isActive && switcher;
      final subtitle = seat != null
          ? '${labels(_positionKey(seat.position))}, ${labels(_typeKey(seat.type))}'
          : isActive
          ? labels('hint', {'name': p.name.split(' ').first})
          : labels('noSeat');

      Widget body() => Row(
        children: [
          ExcludeSemantics(
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              curve: _colorEase,
              width: 28,
              height: 28,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: highlighted ? pal.primary : pal.muted,
              ),
              child: Text(
                _initials(p.name),
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                  color: highlighted
                      ? pal.primaryForeground
                      : pal.mutedForeground,
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  p.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w500),
                ),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12, color: pal.mutedForeground),
                ),
              ],
            ),
          ),
          if (seat != null) const SizedBox(width: 10),
          MicroSwitch(
            key: const ValueKey('seat'),
            id: seat?.id ?? '',
            enter: reduce
                ? _reducedFade
                : const CurvedMotion(Duration(milliseconds: 200), beuiEaseOut),
            exit: const CurvedMotion(Duration(milliseconds: 120), beuiEaseOut),
            face: (progress) => _seatFace(seat, labels, progress, 1, reduce),
            leave: (progress) => _seatFace(seat, labels, progress, -1, reduce),
          ),
        ],
      );

      final content = Row(
        children: [
          Expanded(
            child: switcher
                ? BeuiPressTarget(
                    toggled: isActive,
                    label: [
                      p.name,
                      subtitle,
                      if (seat != null) ...[seat.id, labels.money(seat.price)],
                    ].join(', '),
                    onActivate: (_) => _switchTo(p),
                    builder: (context, press) => Stack(
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(left: 12, right: 4),
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: body(),
                          ),
                        ),
                        if (press.focusVisible)
                          Positioned.fill(
                            child: IgnorePointer(
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  border: Border.all(
                                    color: pal.focusRing,
                                    width: 2,
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  )
                : Padding(
                    padding: const EdgeInsets.only(left: 12, right: 4),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: body(),
                    ),
                  ),
          ),
          if (seat != null)
            BeuiTooltip(
              content: Text(labels('clear', {'name': p.name})),
              child: SizedBox(
                width: 28,
                height: 28,
                child: BeuiPressTarget(
                  label: labels('clear', {'name': p.name}),
                  onActivate: (_) => _clearSeat(p),
                  builder: (context, press) => Stack(
                    children: [
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 150),
                        curve: _colorEase,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: press.hovered
                              ? pal.muted
                              : pal.muted.withValues(alpha: 0),
                        ),
                        alignment: Alignment.center,
                        child: Icon(
                          LucideIcons.x,
                          size: 14,
                          color: press.hovered
                              ? pal.foreground
                              : pal.mutedForeground,
                        ),
                      ),
                      if (press.focusVisible)
                        Positioned.fill(
                          child: IgnorePointer(
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: pal.focusRing,
                                  width: 2,
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      );

      rows.add(
        AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          curve: _colorEase,
          decoration: BoxDecoration(
            color: pal.primary.withValues(alpha: highlighted ? 0.06 : 0),
            border: i > 0 ? Border(top: BorderSide(color: pal.border)) : null,
          ),
          // The source's `h-14` is fixed. Here it is a floor, so a row grows
          // with its text at large text scales instead of overflowing.
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 56),
            child: Padding(
              padding: const EdgeInsets.only(right: 8),
              child: content,
            ),
          ),
        ),
      );
    }

    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        border: Border.all(color: pal.border),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            container: true,
            label: labels('passengers'),
            explicitChildNodes: true,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: rows,
            ),
          ),
          DecoratedBox(
            decoration: BoxDecoration(
              border: Border(top: BorderSide(color: pal.border)),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    labels('total'),
                    style: TextStyle(color: pal.mutedForeground),
                  ),
                  Text(
                    labels.formatMoney(total),
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// One seat's price and number, sliding and blurring in or out.
  Widget _seatFace(
    _Seat? seat,
    _Labels labels,
    double progress,
    double direction,
    bool reduce,
  ) {
    if (seat == null) return const SizedBox.shrink();
    final text = Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          seat.id,
          style: const TextStyle(
            fontWeight: FontWeight.w600,
            fontFeatures: [FontFeature.tabularFigures()],
          ),
        ),
        Text(
          labels.money(seat.price),
          style: TextStyle(
            fontSize: 12,
            color: _Palette(BeuiColors.resolve(context)).mutedForeground,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
    final t = progress.clamp(0.0, 1.0);
    if (reduce) return Opacity(opacity: t, child: text);
    final sigma = (1 - t) * beuiBlurSigma(4);
    Widget child = Transform.translate(
      offset: Offset(0, direction * (1 - progress) * 6),
      child: text,
    );
    if (sigma > 0.05) {
      child = ImageFiltered(
        imageFilter: ImageFilter.blur(
          sigmaX: sigma,
          sigmaY: sigma,
          tileMode: TileMode.decal,
        ),
        child: child,
      );
    }
    return Opacity(opacity: t, child: child);
  }
}

const CurvedMotion _reducedFade = CurvedMotion(
  Duration(milliseconds: 150),
  beuiEaseOut,
);

// Tailwind's default colour transition.
const Cubic _colorEase = Cubic(0.4, 0, 0.2, 1);

/// The green edge marker beside an emergency exit row.
class _ExitMark extends StatelessWidget {
  const _ExitMark({required this.pal});

  final _Palette pal;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: pal.success.withValues(alpha: 0.8),
        borderRadius: _pill(6, _seatD - 8),
        boxShadow: [
          BoxShadow(
            color: pal.success.withValues(alpha: 0.6),
            blurRadius: _boxBlur(10),
          ),
        ],
      ),
    );
  }
}
