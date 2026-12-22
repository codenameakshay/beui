import 'package:beui/src/motion/micro/task_check.dart';
import 'package:flutter/widgets.dart';

/// Gallery route for [BeuiTaskCheck]. Three rows, each checked on its own.
Widget taskCheckDemo(BuildContext context) => const Column(
  mainAxisSize: MainAxisSize.min,
  crossAxisAlignment: CrossAxisAlignment.start,
  children: [
    BeuiTaskCheck(sound: true, child: Text('Review the pull request')),
    SizedBox(height: 12),
    BeuiTaskCheck(sound: true, child: Text('Write release notes')),
    SizedBox(height: 12),
    BeuiTaskCheck(sound: true, child: Text('Ship the update')),
  ],
);
