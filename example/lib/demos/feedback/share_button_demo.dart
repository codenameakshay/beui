// ignore: implementation_imports
import 'package:beui/src/motion/feedback/share_button.dart';
import 'package:flutter/widgets.dart';

/// Gallery route for [BeuiShareButton]. The button only reports the choice; it
/// copies or sends nothing itself.
Widget shareButtonDemo(BuildContext context) => const Center(
  child: Padding(
    padding: EdgeInsets.only(top: 80),
    child: BeuiShareButton(sound: true, onAction: _pretendShare),
  ),
);

Future<void> _pretendShare(String id) =>
    Future<void>.delayed(const Duration(milliseconds: 300));
