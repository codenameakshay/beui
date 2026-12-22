// ignore: implementation_imports
import 'package:beui/src/motion/feedback/refresh_button.dart';
import 'package:flutter/widgets.dart';

/// Gallery route for [BeuiRefreshButton]. Press it to watch the refresh.
Widget refreshButtonDemo(BuildContext context) => const Center(
  child: BeuiRefreshButton(sound: true, onRefresh: _pretendRefresh),
);

Future<void> _pretendRefresh() =>
    Future<void>.delayed(const Duration(milliseconds: 900));
