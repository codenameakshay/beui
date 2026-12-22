// ignore: implementation_imports
import 'package:beui/src/motion/feedback/status_icon.dart';
import 'package:flutter/widgets.dart';

/// Gallery route for [BeuiStatusIcon]. Tap it to step through a sync: syncing,
/// then each result in turn.
Widget statusIconDemo(BuildContext context) => const _StatusIconDemo();

const _sequence = [
  (BeuiStatusIconStatus.syncing, 'Syncing changes'),
  (BeuiStatusIconStatus.success, 'All changes saved'),
  (BeuiStatusIconStatus.syncing, 'Syncing changes'),
  (BeuiStatusIconStatus.warning, '2 files need review'),
  (BeuiStatusIconStatus.syncing, 'Syncing changes'),
  (BeuiStatusIconStatus.error, 'Could not reach the server'),
  (BeuiStatusIconStatus.idle, 'Waiting for changes'),
];

class _StatusIconDemo extends StatefulWidget {
  const _StatusIconDemo();

  @override
  State<_StatusIconDemo> createState() => _StatusIconDemoState();
}

class _StatusIconDemoState extends State<_StatusIconDemo> {
  int _step = 0;

  @override
  Widget build(BuildContext context) {
    final (status, text) = _sequence[_step];
    return Center(
      child: GestureDetector(
        onTap: () => setState(() => _step = (_step + 1) % _sequence.length),
        child: DefaultTextStyle.merge(
          style: const TextStyle(fontSize: 14),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              BeuiStatusIcon(status: status, decorative: true),
              const SizedBox(width: 10),
              Text(text),
            ],
          ),
        ),
      ),
    );
  }
}
