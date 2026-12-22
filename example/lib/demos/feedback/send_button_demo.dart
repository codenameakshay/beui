import 'package:beui/beui.dart';
import 'package:flutter/widgets.dart';

/// Gallery route for [BeuiSendButton]. Press it to watch the send.
Widget sendButtonDemo(BuildContext context) =>
    const Center(child: BeuiSendButton(sound: true, onSend: _pretendSend));

Future<void> _pretendSend() =>
    Future<void>.delayed(const Duration(milliseconds: 900));
