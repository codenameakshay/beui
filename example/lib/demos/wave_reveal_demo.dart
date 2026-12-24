import 'package:beui/beui.dart';
import 'package:flutter/material.dart';

/// Gallery route for [BeuiWaveReveal], mirroring `wave-reveal.preview.tsx`:
/// an upgrade screen that a wave turns into its confirmation, and back.
Widget waveRevealDemo(BuildContext context) => const _WaveRevealDemo();

class _WaveRevealDemo extends StatefulWidget {
  const _WaveRevealDemo();

  @override
  State<_WaveRevealDemo> createState() => _WaveRevealDemoState();
}

class _WaveRevealDemoState extends State<_WaveRevealDemo> {
  BeuiWaveRevealType _type = BeuiWaveRevealType.vertical;
  bool _upgraded = false;

  @override
  Widget build(BuildContext context) => Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: 304,
          child: BeuiWaveReveal(
            type: _type,
            revealed: _upgraded,
            borderRadius: 16,
            revealedContent: _Screen(
              done: true,
              icon: LucideIcons.check,
              eyebrow: "You're now on",
              rows: const [
                ('Projects', 'Unlimited'),
                ('Started', 'Today'),
                ('Next bill', 'Dec 25'),
              ],
              action: 'Done',
              onAction: () => setState(() => _upgraded = false),
            ),
            child: _Screen(
              icon: LucideIcons.crown,
              eyebrow: 'Upgrade to',
              rows: const [
                ('Projects', 'Unlimited'),
                ('Billing', 'Monthly'),
                ('Card', 'Visa ·· 4242'),
              ],
              action: 'Upgrade',
              onAction: () => setState(() => _upgraded = true),
            ),
          ),
        ),
        const SizedBox(height: 20),
        BeuiTabs<BeuiWaveRevealType>(
          // Centred, as the source's `w-auto` list is.
          wrap: true,
          value: _type,
          onChanged: (value) => setState(() => _type = value),
          tabs: [
            for (final (type, label) in const [
              (BeuiWaveRevealType.vertical, 'Vertical'),
              (BeuiWaveRevealType.center, 'Center'),
              (BeuiWaveRevealType.horizontal, 'Horizontal'),
            ])
              BeuiTab(
                value: type,
                label: Text(label, style: const TextStyle(fontSize: 12)),
              ),
          ],
        ),
      ],
    ),
  );
}

/// Both screens share one layout, so each part changes in place as the wave
/// passes over it: the crown turns into the check, the rows into the receipt.
class _Screen extends StatelessWidget {
  const _Screen({
    required this.icon,
    required this.eyebrow,
    required this.rows,
    required this.action,
    required this.onAction,
    this.done = false,
  });

  final bool done;
  final IconData icon;
  final String eyebrow;
  final List<(String, String)> rows;
  final String action;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    final colors = BeuiColors.resolve(context);
    final muted = TextStyle(color: colors.mutedForeground);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.background,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: colors.border),
      ),
      child: DefaultTextStyle.merge(
        style: TextStyle(color: colors.foreground, fontSize: 14),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 28, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 48,
                  height: 48,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: done
                        ? const Color(0xFF10B981) // emerald-500
                        : colors.foreground.withValues(alpha: 0.1),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    icon,
                    size: 20,
                    color: done ? Colors.white : colors.foreground,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                eyebrow,
                textAlign: TextAlign.center,
                style: muted.copyWith(fontSize: 12),
              ),
              const SizedBox(height: 4),
              const Text(
                'Pro plan',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w500),
              ),
              const SizedBox(height: 12),
              Text.rich(
                TextSpan(
                  children: [
                    const TextSpan(
                      text: r'$12',
                      style: TextStyle(
                        fontSize: 30,
                        fontWeight: FontWeight.w600,
                        letterSpacing: -0.75,
                      ),
                    ),
                    TextSpan(text: ' / month', style: muted),
                  ],
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 20),
              DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: colors.border),
                ),
                child: Column(
                  children: [
                    for (final (index, (label, value)) in rows.indexed) ...[
                      if (index > 0)
                        SizedBox(
                          height: 1,
                          width: double.infinity,
                          child: ColoredBox(color: colors.border),
                        ),
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(label, style: muted),
                            Text(
                              value,
                              style: const TextStyle(
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 20),
              BeuiButton(
                onPressed: onAction,
                pressScale: 0.97,
                variant: done
                    ? BeuiButtonVariant.outline
                    : BeuiButtonVariant.primary,
                child: Text(action),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
