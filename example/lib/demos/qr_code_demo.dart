// Until BeuiQrCode is exported from beui.dart, the demo reaches into src.
// ignore: implementation_imports
import 'package:beui/src/motion/qr_code.dart';
import 'package:beui/beui.dart';
import 'package:flutter/material.dart';

/// Gallery route for [BeuiQrCode], mirroring `qr-code.preview.tsx`: pick an
/// arrival style, then show or hide the code for `https://beui.dev`.
Widget qrCodeDemo(BuildContext context) => const _QrCodeDemo();

class _QrCodeDemo extends StatefulWidget {
  const _QrCodeDemo();

  @override
  State<_QrCodeDemo> createState() => _QrCodeDemoState();
}

class _QrCodeDemoState extends State<_QrCodeDemo> {
  BeuiQrCodeVariant _variant = BeuiQrCodeVariant.swarm;
  bool _shown = false;

  static const _labels = {
    BeuiQrCodeVariant.swarm: 'Swarm',
    BeuiQrCodeVariant.ripple: 'Ripple',
    BeuiQrCodeVariant.scan: 'Scan',
    BeuiQrCodeVariant.smoke: 'Smoke',
  };

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          BeuiTabs<BeuiQrCodeVariant>(
            value: _variant,
            onChanged: (value) => setState(() => _variant = value),
            tabs: [
              for (final entry in _labels.entries)
                BeuiTab(
                  value: entry.key,
                  label: Text(entry.value, style: const TextStyle(fontSize: 12)),
                ),
            ],
          ),
          const SizedBox(height: 16),
          BeuiQrCode(
            value: 'https://beui.dev',
            shown: _shown,
            variant: _variant,
          ),
          const SizedBox(height: 16),
          BeuiButton(
            size: BeuiButtonSize.sm,
            onPressed: () => setState(() => _shown = !_shown),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(LucideIcons.qr_code, size: 14),
                const SizedBox(width: 6),
                Text(_shown ? 'Hide code' : 'Show code'),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
