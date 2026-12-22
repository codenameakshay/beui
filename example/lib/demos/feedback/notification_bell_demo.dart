// ignore: implementation_imports
import 'package:beui/src/motion/feedback/notification_bell.dart';
import 'package:flutter/widgets.dart';

/// Gallery route for [BeuiNotificationBell]. Add a notification, then press the
/// bell to read them.
Widget notificationBellDemo(BuildContext context) =>
    const _NotificationBellDemo();

class _NotificationBellDemo extends StatefulWidget {
  const _NotificationBellDemo();

  @override
  State<_NotificationBellDemo> createState() => _NotificationBellDemoState();
}

class _NotificationBellDemoState extends State<_NotificationBellDemo> {
  int _count = 0;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        BeuiNotificationBell(
          sound: true,
          count: _count,
          onCountChange: (count) => setState(() => _count = count),
        ),
        const SizedBox(width: 16),
        GestureDetector(
          onTap: () => setState(() => _count += 1),
          child: const Text('Add notification'),
        ),
      ],
    );
  }
}
