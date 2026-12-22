// ignore: implementation_imports
import 'package:beui/src/motion/feedback/message_status.dart';
import 'package:flutter/widgets.dart';

/// Gallery route for [BeuiMessageStatus]. Tap the badges to step through the
/// states: sending, sent, delivered, read.
Widget messageStatusDemo(BuildContext context) => const _MessageStatusDemo();

const _steps = BeuiMessageStatusValue.values;

class _MessageStatusDemo extends StatefulWidget {
  const _MessageStatusDemo();

  @override
  State<_MessageStatusDemo> createState() => _MessageStatusDemoState();
}

class _MessageStatusDemoState extends State<_MessageStatusDemo> {
  int _step = 0;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: GestureDetector(
        onTap: () => setState(() => _step = (_step + 1) % _steps.length),
        child: BeuiMessageStatus(status: _steps[_step], showLabel: true),
      ),
    );
  }
}
