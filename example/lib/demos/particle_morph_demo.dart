import 'package:beui/beui.dart';
import 'package:flutter/material.dart';

/// Gallery route for [BeuiParticleMorph], mirroring
/// `particle-morph.preview.tsx`.
Widget particleMorphDemo(BuildContext context) => const _ParticleMorphDemo();

const _shapes = <({String value, String label, BeuiParticleShape shape})>[
  (value: 'word', label: 'Word', shape: BeuiParticleShape.word('hello')),
  (
    value: 'heart',
    label: 'Heart',
    shape: BeuiParticleShape.icon(
      label: 'Heart',
      path:
          'M19 14c1.49-1.46 3-3.21 3-5.5A5.5 5.5 0 0 0 16.5 3c-1.76 0-3 .5-4.5 2-1.5-1.5-2.74-2-4.5-2A5.5 5.5 0 0 0 2 8.5c0 2.3 1.5 4.05 3 5.5l7 7Z',
    ),
  ),
  (
    value: 'bolt',
    label: 'Bolt',
    shape: BeuiParticleShape.icon(
      label: 'Bolt',
      path:
          'M4 14a1 1 0 0 1-.78-1.63l9.9-10.2a.5.5 0 0 1 .86.46l-1.92 6.02A1 1 0 0 0 13 10h7a1 1 0 0 1 .78 1.63l-9.9 10.2a.5.5 0 0 1-.86-.46l1.92-6.02A1 1 0 0 0 11 14z',
    ),
  ),
  (
    value: 'check',
    label: 'Check',
    shape: BeuiParticleShape.icon(
      label: 'Check',
      path: 'M20 6 9 17l-5-5',
      strokeWidth: 3,
    ),
  ),
];

class _ParticleMorphDemo extends StatefulWidget {
  const _ParticleMorphDemo();

  @override
  State<_ParticleMorphDemo> createState() => _ParticleMorphDemoState();
}

class _ParticleMorphDemoState extends State<_ParticleMorphDemo> {
  String _value = 'word';

  @override
  Widget build(BuildContext context) {
    final active = _shapes.firstWhere(
      (item) => item.value == _value,
      orElse: () => _shapes.first,
    );
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 512),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            BeuiParticleMorph(shape: active.shape, height: 208),
            const SizedBox(height: 16),
            BeuiTabs<String>(
              value: _value,
              onChanged: (next) => setState(() => _value = next),
              variant: BeuiTabsVariant.pill,
              wrap: true,
              tabs: [
                for (final item in _shapes)
                  BeuiTab(
                    value: item.value,
                    label: Text(
                      item.label,
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
