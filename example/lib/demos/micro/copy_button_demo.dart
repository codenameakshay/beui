import 'package:flutter/widgets.dart';
// ignore: implementation_imports
import 'package:beui/src/motion/micro/copy_button.dart';

/// Gallery route for [BeuiCopyButton]. Still until pressed.
Widget copyButtonDemo(BuildContext context) => const BeuiCopyButton(
  sound: true,
  value: 'npx shadcn@latest add @beui/copy-button',
  showLabel: true,
);
