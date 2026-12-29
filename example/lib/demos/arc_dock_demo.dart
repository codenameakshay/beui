import 'package:beui/beui.dart';
import 'package:flutter/material.dart';

/// Gallery route for [BeuiArcDock], mirroring `arc-dock.preview.tsx`.
Widget arcDockDemo(BuildContext context) => const _ArcDockDemo();

const _actionLabels = <String, String>{
  'draft': 'Draft',
  'capture': 'Capture',
  'voice': 'Voice',
};

class _ArcDockDemo extends StatefulWidget {
  const _ArcDockDemo();

  @override
  State<_ArcDockDemo> createState() => _ArcDockDemoState();
}

class _ArcDockDemoState extends State<_ArcDockDemo> {
  String? _action;

  @override
  Widget build(BuildContext context) {
    final colors = BeuiColors.resolve(context);
    final label = _action == null ? '' : (_actionLabels[_action] ?? _action!);

    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          BeuiArcDock(
            onAction: (id) => setState(() => _action = id),
            onChanged: (_) => setState(() => _action = null),
          ),
          const SizedBox(height: 24),
          SizedBox(
            height: 20,
            child: Semantics(
              liveRegion: true,
              child: Text(
                label,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 14,
                  height: 20 / 14,
                  color: colors.mutedForeground,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
