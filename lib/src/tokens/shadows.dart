/// The one shadow in the beUI system, under every floating panel.
library;

import 'package:flutter/widgets.dart';

/// Soft shadow for menus, selects, popovers, tooltips and drawers — the
/// source's `shadow-[0_8px_24px_-8px_rgb(0_0_0/0.16)]`.
///
/// CSS blurs with a standard deviation of half the radius (12). Flutter turns a
/// `blurRadius` into `radius * 0.57735 + 0.5`, so matching 12 takes 19.92.
const List<BoxShadow> beuiPanelShadow = [
  BoxShadow(
    color: Color(0x29000000),
    offset: Offset(0, 8),
    blurRadius: 19.92,
    spreadRadius: -8,
  ),
];
