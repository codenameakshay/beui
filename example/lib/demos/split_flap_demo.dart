import 'dart:async';

import 'package:beui/beui.dart';
// Until BeuiSplitFlap is exported from beui.dart, the demo reaches into src.
// ignore: implementation_imports
import 'package:beui/src/motion/split_flap.dart';
import 'package:flutter/material.dart';

/// Gallery route for [BeuiSplitFlap], mirroring `split-flap.preview.tsx`: a
/// departures board whose rows turn over to the next set every 4.5 seconds.
Widget splitFlapDemo(BuildContext context) => const _SplitFlapDemo();

class _Departure {
  const _Departure(this.time, this.to, this.status);

  final String time;
  final String to;
  final String status;
}

const _boards = <List<_Departure>>[
  [
    _Departure('08:15', 'LISBON', 'BOARDING'),
    _Departure('08:40', 'OSLO', 'ON TIME'),
    _Departure('09:05', 'KYOTO', 'DELAYED'),
    _Departure('09:30', 'DENVER', 'ON TIME'),
  ],
  [
    _Departure('08:40', 'OSLO', 'BOARDING'),
    _Departure('09:05', 'KYOTO', 'DELAYED'),
    _Departure('09:30', 'DENVER', 'ON TIME'),
    _Departure('09:55', 'NAIROBI', 'ON TIME'),
  ],
  [
    _Departure('09:05', 'KYOTO', 'GATE 12'),
    _Departure('09:30', 'DENVER', 'BOARDING'),
    _Departure('09:55', 'NAIROBI', 'ON TIME'),
    _Departure('10:20', 'SANTIAGO', 'CANCELED'),
  ],
];

class _SplitFlapDemo extends StatefulWidget {
  const _SplitFlapDemo();

  @override
  State<_SplitFlapDemo> createState() => _SplitFlapDemoState();
}

class _SplitFlapDemoState extends State<_SplitFlapDemo> {
  int _board = 0;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(milliseconds: 4500), (_) {
      if (!mounted) return;
      setState(() => _board = (_board + 1) % _boards.length);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = BeuiColors.resolve(context);
    final rows = _boards[_board];
    const columns = [
      (label: 'Time', length: 5),
      (label: 'Destination', length: 8),
      (label: 'Status', length: 8),
    ];
    const fontSize = 13.0;
    const gap = 0.6 * fontSize;
    const rowGap = 0.3 * fontSize;
    return Center(
      child: Table(
        defaultColumnWidth: const IntrinsicColumnWidth(),
        defaultVerticalAlignment: TableCellVerticalAlignment.middle,
        children: [
          TableRow(
            children: [
              for (final column in columns)
                Padding(
                  padding: const EdgeInsets.only(right: gap, bottom: 4),
                  child: Text(
                    column.label,
                    style: TextStyle(
                      color: colors.mutedForeground,
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
            ],
          ),
          for (var index = 0; index < rows.length; index++)
            TableRow(
              children: [
                for (final column in columns)
                  Padding(
                    padding: const EdgeInsets.only(right: gap, bottom: rowGap),
                    child: BeuiSplitFlap(
                      // Rows are fixed board lines: a new board flips the same tiles.
                      key: ValueKey('$index-${column.label}'),
                      value: switch (column.label) {
                        'Time' => rows[index].time,
                        'Destination' => rows[index].to,
                        _ => rows[index].status,
                      },
                      length: column.length,
                      initialValue: '',
                      delay: Duration(milliseconds: (index * 120)),
                      style: const TextStyle(fontSize: fontSize),
                    ),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}
