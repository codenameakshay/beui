// ignore: implementation_imports
import 'package:beui/src/motion/flight_seat_map.dart';
import 'package:flutter/material.dart';

/// Gallery route for [BeuiFlightSeatMap], mirroring `flight-seat-map.preview.tsx`:
/// two passengers, Maya in 3B, sounds on, capped at 896px wide.
Widget flightSeatMapDemo(BuildContext context) => const _FlightSeatMapDemo();

const _layout = BeuiSeatMapLayout(
  columns: ['A', 'B', 'C', '', 'D', 'E', 'F'],
  sections: [
    BeuiSeatSection(from: 1, to: 2, type: BeuiSeatType.premium, price: 89),
    BeuiSeatSection(from: 3, to: 4, type: BeuiSeatType.extraLegroom, price: 39),
    BeuiSeatSection(from: 5, to: 12),
  ],
  exitRows: [4],
);

const _passengers = [
  BeuiSeatPassenger(id: 'p1', name: 'Maya Chen'),
  BeuiSeatPassenger(id: 'p2', name: 'Leo Park'),
];

const _taken = [
  '1A', '2E', '3C', '4F', '5A', '5B', '6E', '7C', '7D', '8F', '9B', '10A', //
  '10E', '11C', '12D', '12F',
];

class _FlightSeatMapDemo extends StatefulWidget {
  const _FlightSeatMapDemo();

  @override
  State<_FlightSeatMapDemo> createState() => _FlightSeatMapDemoState();
}

class _FlightSeatMapDemoState extends State<_FlightSeatMapDemo> {
  BeuiSeatSelection _seats = const {'p1': '3B', 'p2': null};

  @override
  Widget build(BuildContext context) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 896),
        child: BeuiFlightSeatMap(
          layout: _layout,
          passengers: _passengers,
          taken: _taken,
          value: _seats,
          onChanged: (next) => setState(() => _seats = next),
          sound: true,
        ),
      ),
    );
  }
}
