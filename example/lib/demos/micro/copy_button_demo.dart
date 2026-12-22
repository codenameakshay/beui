import 'package:flutter/widgets.dart';
import 'package:beui/beui.dart';

/// Gallery route for [BeuiCopyButton]. Still until pressed.
Widget copyButtonDemo(BuildContext context) => const BeuiCopyButton(
  sound: true,
  value: 'npx shadcn@latest add @beui/copy-button',
  showLabel: true,
);
