import 'package:beui/src/motion/micro/resend_button.dart';
import 'package:flutter/widgets.dart';

/// Gallery route for [BeuiResendButton]. Starts cooling down, short so the
/// charge reads in a glance; the send takes 0.7s when the cooldown ends.
Widget resendButtonDemo(BuildContext context) => BeuiResendButton(
  seconds: 5,
  sound: true,
  onResend: () => Future<void>.delayed(const Duration(milliseconds: 700)),
);
