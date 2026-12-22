import 'package:beui/src/motion/micro/reaction_picker.dart';
import 'package:flutter/widgets.dart';

/// Gallery route for [BeuiReactionPicker]. Hover or press to open the tray.
Widget reactionPickerDemo(BuildContext context) => const Padding(
  padding: EdgeInsets.only(top: 48),
  child: BeuiReactionPicker(count: 24, sound: true),
);
