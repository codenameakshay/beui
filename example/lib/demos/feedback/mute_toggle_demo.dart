// ignore: implementation_imports
import 'package:beui/src/motion/feedback/mute_toggle.dart';
import 'package:flutter/widgets.dart';

/// Gallery route for [BeuiMuteToggle]. Press it to mute and unmute.
Widget muteToggleDemo(BuildContext context) => const _MuteToggleDemo();

class _MuteToggleDemo extends StatefulWidget {
  const _MuteToggleDemo();

  @override
  State<_MuteToggleDemo> createState() => _MuteToggleDemoState();
}

class _MuteToggleDemoState extends State<_MuteToggleDemo> {
  bool _muted = false;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: BeuiMuteToggle(
        sound: true,
        muted: _muted,
        onMutedChange: (muted) => setState(() => _muted = muted),
      ),
    );
  }
}
