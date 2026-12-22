import 'package:beui/src/motion/micro/clap_button.dart';
import 'package:flutter/widgets.dart';

/// Gallery route for [BeuiClapButton]. Tap or hold to clap; the cap is 12.
Widget clapButtonDemo(BuildContext context) =>
    const BeuiClapButton(defaultCount: 128, maxClaps: 12, sound: true);
