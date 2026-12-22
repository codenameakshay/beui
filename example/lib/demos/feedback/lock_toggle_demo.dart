// ignore: implementation_imports
import 'package:beui/src/motion/feedback/lock_toggle.dart';
import 'package:flutter/widgets.dart';

/// Gallery route for [BeuiLockToggle]. Press it to lock and unlock.
Widget lockToggleDemo(BuildContext context) => const _LockToggleDemo();

class _LockToggleDemo extends StatefulWidget {
  const _LockToggleDemo();

  @override
  State<_LockToggleDemo> createState() => _LockToggleDemoState();
}

class _LockToggleDemoState extends State<_LockToggleDemo> {
  bool _locked = true;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: BeuiLockToggle(
        sound: true,
        locked: _locked,
        onLockedChange: (locked) => setState(() => _locked = locked),
      ),
    );
  }
}
