import 'dart:ui' show Tristate;

import 'package:beui/src/motion/_press_target.dart';
import 'package:beui/src/motion/flight_seat_map.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support.dart';

const _layout = BeuiSeatMapLayout(
  columns: ['A', 'B', 'C', '', 'D', 'E', 'F'],
  sections: [
    BeuiSeatSection(from: 1, to: 2, type: BeuiSeatType.premium, price: 89),
    BeuiSeatSection(from: 3, to: 4, type: BeuiSeatType.extraLegroom, price: 39),
    BeuiSeatSection(from: 5, to: 12),
  ],
  exitRows: [4],
);

const _maya = BeuiSeatPassenger(id: 'p1', name: 'Maya Chen');
const _leo = BeuiSeatPassenger(id: 'p2', name: 'Leo Park');

const _taken = [
  '1A', '2E', '3C', '4F', '5A', '5B', '6E', '7C', '7D', '8F', '9B', '10A', //
  '10E', '11C', '12D', '12F',
];

/// A test that gives the page room for the cabin, which is taller than the
/// default 600px surface.
void _widgetTest(
  String description,
  Future<void> Function(WidgetTester tester) body,
) {
  testWidgets(description, (tester) async {
    tester.view.physicalSize = const Size(1000, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await body(tester);
  });
}

Future<void> _run(WidgetTester tester, int ms) async {
  for (var t = 0; t < ms; t += 16) {
    await tester.pump(const Duration(milliseconds: 16));
  }
}

bool _spoken(Pattern text) =>
    find.semantics.byLabel(text).evaluate().isNotEmpty;

String? _focused() => FocusManager.instance.primaryFocus?.debugLabel;

/// Finds the button whose accessible label matches [label], and taps it where
/// it really is on screen, through the same transforms hit testing uses.
Future<void> _tap(WidgetTester tester, RegExp label) async {
  final finder = find.byWidgetPredicate(
    (w) => w is BeuiPressTarget && label.hasMatch(w.label),
  );
  await tester.tapAt(tester.getCenter(finder));
  await _run(tester, 300);
}

Future<void> _tapSeat(WidgetTester tester, String id) =>
    _tap(tester, RegExp('^Seat $id,'));

BeuiFlightSeatMap _map({
  BeuiSeatSelection? value,
  BeuiSeatSelection defaultValue = const {},
  ValueChanged<BeuiSeatSelection>? onChanged,
  List<BeuiSeatPassenger> passengers = const [_maya, _leo],
  Map<String, String>? labels,
  bool sound = false,
}) => BeuiFlightSeatMap(
  layout: _layout,
  passengers: passengers,
  taken: _taken,
  value: value,
  defaultValue: defaultValue,
  onChanged: onChanged,
  labels: labels,
  sound: sound,
);

/// Owns the selection for a controlled test: the parent sets it, and a test
/// can clear it from outside.
class _Host extends StatefulWidget {
  const _Host({required this.initial, required this.log, super.key});

  final BeuiSeatSelection? initial;
  final List<BeuiSeatSelection> log;

  @override
  State<_Host> createState() => _HostState();
}

class _HostState extends State<_Host> {
  late BeuiSeatSelection? value = widget.initial;

  /// The parent drops its value, as a rebuild with `value: null` would.
  void clear() => setState(() => value = null);

  @override
  Widget build(BuildContext context) {
    return _map(
      value: value,
      onChanged: (next) {
        widget.log.add(next);
        setState(() => value = next);
      },
    );
  }
}

void main() {
  _widgetTest(
    'each seat reads as the source labels it, with its price and state',
    (tester) async {
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(beuiTestApp(_map(), width: 860));
      await _run(tester, 300);

      expect(
        _spoken('Seat 3B, Middle, Extra legroom, \$39, Available'),
        isTrue,
      );
      expect(_spoken('Seat 1A, Window, Premium, \$89, Taken'), isTrue);
      expect(_spoken('Seat 5C, Aisle, Standard, Included, Available'), isTrue);
      expect(_spoken('Seat map'), isTrue);
      expect(_spoken('Seat types'), isTrue);
      expect(_spoken('Passengers'), isTrue);
      expect(find.text('Total'), findsOneWidget);
      expect(find.text('\$0'), findsOneWidget);
      expect(find.text('Premium'), findsOneWidget);
      expect(find.text('Extra legroom'), findsOneWidget);
      expect(find.text('Standard'), findsOneWidget);
      semantics.dispose();
    },
  );

  _widgetTest('a tap chooses an open seat, moves on to the next passenger and '
      'totals it', (tester) async {
    final semantics = tester.ensureSemantics();
    final log = <BeuiSeatSelection>[];
    await tester.pumpWidget(
      beuiTestApp(
        _map(defaultValue: const {'p1': null, 'p2': null}, onChanged: log.add),
        width: 860,
      ),
    );
    await _run(tester, 300);
    await _tapSeat(tester, '3B');

    expect(log.single, {'p1': '3B', 'p2': null});
    expect(
      _spoken('Seat 3B, Middle, Extra legroom, \$39, selected for Maya Chen'),
      isTrue,
    );
    // Maya is seated, so the next passenger, Leo, is up.
    expect(find.text('Pick a seat for Leo'), findsOneWidget);
    // Maya's row and the total both read $39.
    expect(find.text('\$39'), findsNWidgets(2));
    semantics.dispose();
  });

  _widgetTest('a tap on a seat already chosen gives it up', (tester) async {
    final semantics = tester.ensureSemantics();
    final log = <BeuiSeatSelection>[];
    await tester.pumpWidget(
      beuiTestApp(
        _map(defaultValue: const {'p1': '3B', 'p2': null}, onChanged: log.add),
        width: 860,
      ),
    );
    await _run(tester, 300);
    // Leo is up by default. A seat taken by someone else switches to them, so
    // pick Maya's row first; then her own seat gives up.
    await _tap(tester, RegExp('^Maya Chen,'));
    await _tapSeat(tester, '3B');

    expect(log.single, {'p1': null, 'p2': null});
    expect(_spoken('Seat 3B, Middle, Extra legroom, \$39, Available'), isTrue);
    expect(find.text('\$0'), findsOneWidget);
    semantics.dispose();
  });

  _widgetTest('a taken seat cannot be chosen by tap or by keyboard', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    final log = <BeuiSeatSelection>[];
    await tester.pumpWidget(
      beuiTestApp(
        _map(defaultValue: const {'p1': null, 'p2': null}, onChanged: log.add),
        width: 860,
      ),
    );
    await _run(tester, 300);
    await _tapSeat(tester, '3C');
    expect(log, isEmpty);
    expect(_spoken('Seat 3C, Aisle, Extra legroom, \$39, Taken'), isTrue);
    expect(find.text('\$0'), findsOneWidget);
    semantics.dispose();
  });

  _widgetTest('a taken seat is reached and refused by keyboard alone', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    final log = <BeuiSeatSelection>[];
    await tester.pumpWidget(
      beuiTestApp(
        _map(defaultValue: const {'p1': null, 'p2': null}, onChanged: log.add),
        width: 860,
      ),
    );
    await _run(tester, 300);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    expect(_focused(), 'seat 1B');
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown); // 2B
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown); // 3B
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight); // 3C, taken
    expect(_focused(), 'seat 3C');
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await _run(tester, 100);
    expect(log, isEmpty);
    semantics.dispose();
  });

  _widgetTest('a seat can be chosen and given up by keyboard alone', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    final log = <BeuiSeatSelection>[];
    await tester.pumpWidget(
      beuiTestApp(
        _map(defaultValue: const {'p1': null, 'p2': null}, onChanged: log.add),
        width: 860,
      ),
    );
    await _run(tester, 300);

    // The tab stop is the first free seat, 1B.
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    expect(_focused(), 'seat 1B');
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight); // 1C
    expect(_focused(), 'seat 1C');
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await _run(tester, 200);
    expect(log.last, {'p1': '1C', 'p2': null});
    expect(
      _spoken('Seat 1C, Aisle, Premium, \$89, selected for Maya Chen'),
      isTrue,
    );

    // Leave the grid: the next stop is Maya's row, then her remove button.
    await tester.sendKeyEvent(LogicalKeyboardKey.tab); // Maya's row
    await tester.sendKeyEvent(LogicalKeyboardKey.tab); // Remove seat for Maya
    expect(_focused(), isNot(startsWith('seat ')));
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await _run(tester, 300);

    expect(log.last, {'p1': null, 'p2': null});
    expect(_spoken('Seat 1C, Aisle, Premium, \$89, Available'), isTrue);
    expect(find.text('\$0'), findsOneWidget);
    semantics.dispose();
  });

  _widgetTest('arrow, home, end and page keys move one seat at a time', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(
      beuiTestApp(
        _map(defaultValue: const {'p1': null, 'p2': null}),
        width: 860,
      ),
    );
    await _run(tester, 300);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    expect(_focused(), 'seat 1B');
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    expect(_focused(), 'seat 1A'); // taken, but still focusable
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft); // edge: stays
    expect(_focused(), 'seat 1A');
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    expect(_focused(), 'seat 2A');
    await tester.sendKeyEvent(LogicalKeyboardKey.end);
    expect(_focused(), 'seat 2F');
    await tester.sendKeyEvent(LogicalKeyboardKey.home);
    expect(_focused(), 'seat 2A');
    await tester.sendKeyEvent(LogicalKeyboardKey.pageDown);
    expect(_focused(), 'seat 7A');
    await tester.sendKeyEvent(LogicalKeyboardKey.pageUp);
    expect(_focused(), 'seat 2A');

    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.end);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    expect(_focused(), 'seat 12F');
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.home);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    expect(_focused(), 'seat 1A');
    semantics.dispose();
  });

  _widgetTest('a controlled selection moves only when the parent says so', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    final log = <BeuiSeatSelection>[];
    await tester.pumpWidget(
      beuiTestApp(
        _map(value: const {'p1': null, 'p2': null}, onChanged: log.add),
        width: 860,
      ),
    );
    await _run(tester, 300);
    await _tapSeat(tester, '5C');

    expect(log.single, {'p1': '5C', 'p2': null});
    // The parent did not rebuild with it, so the seat still reads free.
    expect(_spoken('Seat 5C, Aisle, Standard, Included, Available'), isTrue);
    semantics.dispose();
  });

  _widgetTest('a parent that goes from a value back to null clears the seats', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    final log = <BeuiSeatSelection>[];
    final key = GlobalKey<_HostState>();
    await tester.pumpWidget(
      beuiTestApp(
        _Host(key: key, initial: const {'p1': '5C', 'p2': null}, log: log),
        width: 860,
      ),
    );
    await _run(tester, 300);
    expect(
      _spoken('Seat 5C, Aisle, Standard, Included, selected for Maya Chen'),
      isTrue,
    );

    key.currentState!.clear();
    await _run(tester, 300);
    expect(_spoken('Seat 5C, Aisle, Standard, Included, Available'), isTrue);
    expect(find.text('\$0'), findsOneWidget);
    semantics.dispose();
  });

  _widgetTest(
    'uncontrolled use starts from defaultValue and keeps its own picks',
    (tester) async {
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(
        beuiTestApp(
          _map(defaultValue: const {'p1': '3B', 'p2': null}),
          width: 860,
        ),
      );
      await _run(tester, 300);
      expect(
        _spoken('Seat 3B, Middle, Extra legroom, \$39, selected for Maya Chen'),
        isTrue,
      );
      await _tapSeat(tester, '5C');
      expect(
        _spoken('Seat 5C, Aisle, Standard, Included, selected for Leo Park'),
        isTrue,
      );
      semantics.dispose();
    },
  );

  _widgetTest('a passenger row picks who is being seated, by tap', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    final log = <BeuiSeatSelection>[];
    await tester.pumpWidget(
      beuiTestApp(
        _map(defaultValue: const {'p1': '3B', 'p2': null}, onChanged: log.add),
        width: 860,
      ),
    );
    await _run(tester, 300);
    // Maya is seated, so Leo is up. Pick Maya's row, then a seat for her.
    await _tap(tester, RegExp('^Maya Chen,'));
    await _tapSeat(tester, '6A');
    expect(log.last, {'p1': '6A', 'p2': null});
    semantics.dispose();
  });

  _widgetTest(
    'a single passenger gets no switcher and no remove button before a seat',
    (tester) async {
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(
        beuiTestApp(
          _map(passengers: const [_maya], defaultValue: const {'p1': null}),
          width: 860,
        ),
      );
      await _run(tester, 300);
      expect(_spoken(RegExp('^Maya Chen,')), isFalse);
      expect(_spoken('Remove seat for Maya Chen'), isFalse);
      expect(find.text('Pick a seat for Maya'), findsOneWidget);
      semantics.dispose();
    },
  );

  _widgetTest(
    'resizing from wide to narrow keeps the picks and the cabin standing',
    (tester) async {
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(
        beuiTestApp(
          _map(defaultValue: const {'p1': '3B', 'p2': null}),
          width: 860,
        ),
      );
      await _run(tester, 2000); // the intro has finished
      await tester.pumpWidget(
        beuiTestApp(
          _map(defaultValue: const {'p1': '3B', 'p2': null}),
          width: 360,
        ),
      );
      await _run(tester, 500);
      expect(tester.takeException(), isNull);
      expect(
        _spoken('Seat 3B, Middle, Extra legroom, \$39, selected for Maya Chen'),
        isTrue,
      );
      semantics.dispose();
    },
  );

  _widgetTest('labels overrides replace the built-in strings', (tester) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(
      beuiTestApp(
        _map(labels: const {'map': 'Cabin', 'taken': 'Booked'}),
        width: 860,
      ),
    );
    await _run(tester, 300);
    expect(_spoken('Cabin'), isTrue);
    expect(_spoken('Seat 1A, Window, Premium, \$89, Booked'), isTrue);
    expect(find.text('Booked'), findsOneWidget);
    semantics.dispose();
  });

  _widgetTest('a currency code changes the prices', (tester) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(
      beuiTestApp(
        const BeuiFlightSeatMap(
          layout: _layout,
          passengers: [_maya],
          currency: 'EUR',
        ),
        width: 860,
      ),
    );
    await _run(tester, 300);
    expect(_spoken('Seat 1B, Middle, Premium, €89, Available'), isTrue);
    semantics.dispose();
  });

  _widgetTest('reduced motion chooses without the ring and without a delay', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    final log = <BeuiSeatSelection>[];
    await tester.pumpWidget(
      beuiTestApp(
        _map(defaultValue: const {'p1': null, 'p2': null}, onChanged: log.add),
        width: 860,
        reduce: true,
      ),
    );
    await tester.pump();
    await _tapSeat(tester, '5C');
    expect(log.single, {'p1': '5C', 'p2': null});
    // The ring is the only TweenAnimationBuilder in the map; reduced motion
    // leaves it out.
    expect(find.byType(TweenAnimationBuilder<double>), findsNothing);
    expect(
      _spoken('Seat 5C, Aisle, Standard, Included, selected for Maya Chen'),
      isTrue,
    );
    semantics.dispose();
  });

  _widgetTest(
    'disposing mid animation is safe, during the intro and the pick ring',
    (tester) async {
      await tester.pumpWidget(
        beuiTestApp(
          _map(defaultValue: const {'p1': null, 'p2': null}),
          width: 860,
        ),
      );
      await _run(tester, 200); // the intro is running now
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 2));

      await tester.pumpWidget(
        beuiTestApp(
          _map(defaultValue: const {'p1': null, 'p2': null}),
          width: 860,
        ),
      );
      await _run(tester, 2000);
      await _tapSeat(tester, '5C');
      await _run(tester, 150); // the ring is at its widest
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 2));
      expect(tester.takeException(), isNull);
    },
  );

  _widgetTest(
    'a 360px wide page stacks passengers above the cabin, with no overflow',
    (tester) async {
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(
        beuiTestApp(
          _map(defaultValue: const {'p1': '3B', 'p2': null}),
          width: 360,
        ),
      );
      await _run(tester, 300);
      expect(tester.takeException(), isNull);
      final maya = tester.getTopLeft(find.text('Maya Chen')).dy;
      final legend = tester.getTopLeft(find.text('Premium')).dy;
      expect(maya, lessThan(legend), reason: 'passengers sit above the cabin');
      expect(tester.getSize(find.byType(BeuiFlightSeatMap)).width, 360);
      semantics.dispose();
    },
  );

  _widgetTest('a wide page puts the passengers beside the cabin', (
    tester,
  ) async {
    await tester.pumpWidget(beuiTestApp(_map(), width: 860));
    await _run(tester, 300);
    final maya = tester.getTopLeft(find.text('Maya Chen')).dx;
    final legend = tester.getTopLeft(find.text('Premium')).dx;
    expect(maya, greaterThan(legend), reason: 'passengers sit to the right');
  });

  _widgetTest('text at twice the scale lays out with no overflow', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(
      beuiTestApp(
        Builder(
          builder: (context) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: const TextScaler.linear(2)),
            child: _map(defaultValue: const {'p1': '3B', 'p2': null}),
          ),
        ),
        width: 360,
      ),
    );
    await _run(tester, 300);
    expect(tester.takeException(), isNull);
    expect(_spoken(RegExp('Maya Chen')), isTrue);
    semantics.dispose();
  });

  _widgetTest('sound on a buzz and a pick plays without error', (tester) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(
      beuiTestApp(
        _map(defaultValue: const {'p1': null, 'p2': null}, sound: true),
        width: 860,
      ),
    );
    await _run(tester, 300);
    await _tapSeat(tester, '3C'); // taken: buzz
    await _tapSeat(tester, '5C'); // pick
    expect(tester.takeException(), isNull);
    semantics.dispose();
  });

  _widgetTest('screen readers hear the seat, the price and what is taken', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      beuiTestApp(_map(defaultValue: const {'p1': '3B'}), width: 900),
    );
    await _run(tester, 1500);
    expect(_spoken('Maya Chen, Middle, Extra legroom, 3B, \$39'), isTrue);
    final active = find.semantics
        .byLabel(RegExp('^Leo Park'))
        .evaluate()
        .single
        .getSemanticsData();
    expect(active.flagsCollection.isToggled, Tristate.isTrue);
    final taken = find.semantics
        .byLabel(RegExp('^Seat 1A'))
        .evaluate()
        .single
        .getSemanticsData();
    expect(taken.flagsCollection.isEnabled, Tristate.isFalse);
    final picked = find.semantics
        .byLabel(RegExp('^Seat 3B'))
        .evaluate()
        .single
        .getSemanticsData();
    expect(picked.flagsCollection.isSelected, Tristate.isTrue);
    expect(picked.flagsCollection.isEnabled, Tristate.isTrue);
    handle.dispose();
  });

  testWidgets('arrow keys scroll the page to the seat they reach', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 360);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final scroll = ScrollController();
    addTearDown(scroll.dispose);
    await tester.pumpWidget(
      beuiTestApp(
        SingleChildScrollView(controller: scroll, child: _map()),
        width: 360,
        reduce: true,
      ),
    );
    await tester.pump();
    final seat = find.byWidgetPredicate(
      (w) => w is BeuiPressTarget && w.label.startsWith('Seat 1B,'),
    );
    tester.widget<BeuiPressTarget>(seat).focusNode!.requestFocus();
    await tester.pump();
    expect(scroll.offset, 0);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.end);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await _run(tester, 100);
    expect(_focused(), 'seat 12F');
    expect(scroll.offset, greaterThan(0));
    final last = find.byWidgetPredicate(
      (w) => w is BeuiPressTarget && w.label.startsWith('Seat 12F,'),
    );
    expect(tester.getRect(last).bottom, lessThanOrEqualTo(361));
  });

  // An upright seatback is edge-on to the floor. In a layer of its own the
  // engine sees no height and drops it, so the drawing must not make layers.
  for (final reduce in [false, true]) {
    _widgetTest('the cabin is drawn without layers (reduce: $reduce)', (
      tester,
    ) async {
      await tester.pumpWidget(
        beuiTestApp(
          _map(defaultValue: const {'p1': '3B'}),
          width: 900,
          reduce: reduce,
        ),
      );
      final drawing = find
          .descendant(
            of: find.byType(BeuiFlightSeatMap),
            matching: find.byType(RepaintBoundary),
          )
          .first;
      void expectFlat() => expect(
        tester
            .renderObject<RenderRepaintBoundary>(drawing)
            .child!
            .needsCompositing,
        isFalse,
      );
      expectFlat();
      await _run(tester, 1500);
      expectFlat();
      await _tapSeat(tester, '6A');
      expectFlat();
      await tester.tap(find.text('Maya Chen'));
      await _run(tester, 1500);
      expectFlat();
    });
  }
}
