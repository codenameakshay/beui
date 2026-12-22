import 'package:beui/src/motion/micro/password_reveal.dart';
import 'package:flutter/widgets.dart';

/// Gallery route for [BeuiPasswordReveal]. A real field: type, select, paste.
Widget passwordRevealDemo(BuildContext context) =>
    const SizedBox(width: 256, child: _PasswordRevealDemo());

class _PasswordRevealDemo extends StatefulWidget {
  const _PasswordRevealDemo();

  @override
  State<_PasswordRevealDemo> createState() => _PasswordRevealDemoState();
}

class _PasswordRevealDemoState extends State<_PasswordRevealDemo> {
  final TextEditingController _text = TextEditingController(
    text: 'hunter2-beui',
  );

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return BeuiPasswordReveal(controller: _text, sound: true);
  }
}
