import 'package:beui/beui.dart';
import 'package:flutter/material.dart';

import '../explorer/widgets.dart';

/// Gallery route for [BeuiRadioGroup].
Widget radioDemo(BuildContext context) => const _RadioDemo();

const _requiredPlans = <({String value, String label})>[
  (value: 'starter', label: 'Starter'),
  (value: 'pro', label: 'Pro'),
  (value: 'team', label: 'Team'),
];

/// Exercises the radio group's gliding selection dot and required form state.
class _RadioDemo extends StatefulWidget {
  const _RadioDemo();

  @override
  State<_RadioDemo> createState() => _RadioDemoState();
}

class _RadioDemoState extends State<_RadioDemo> {
  String _plan = 'pro';

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Mirrors RadioPreview: the group carries `min-w-48` (192px).
        ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 192),
          child: BeuiRadioGroup<String>(
            value: _plan,
            onChanged: (v) => setState(() => _plan = v),
            items: const [
              BeuiRadioItem(value: 'starter', label: 'Starter — free'),
              BeuiRadioItem(value: 'pro', label: 'Pro — \$12/mo'),
              BeuiRadioItem(value: 'team', label: 'Team — \$29/mo'),
              BeuiRadioItem(
                value: 'legacy',
                label: 'Legacy plan',
                enabled: false,
              ),
            ],
          ),
        ),
        const SizedBox(height: 40),
        const SectionLabel('Required'),
        const SizedBox(height: 16),
        const _RadioRequiredExample(),
      ],
    );
  }
}

/// Ports `radio-required.preview.tsx`: validates a required radio group and
/// moves focus to the first option after an empty submit.
class _RadioRequiredExample extends StatefulWidget {
  const _RadioRequiredExample();

  @override
  State<_RadioRequiredExample> createState() => _RadioRequiredExampleState();
}

class _RadioRequiredExampleState extends State<_RadioRequiredExample> {
  final FocusNode _firstFocus = FocusNode(debugLabel: 'radio_required_first');
  String? _plan;
  bool _missing = false;
  String _saved = '';

  @override
  void dispose() {
    _firstFocus.dispose();
    super.dispose();
  }

  void _choose(String next) {
    setState(() {
      _plan = next;
      _missing = false;
      _saved = '';
    });
  }

  void _submit() {
    if (_plan == null) {
      setState(() {
        _missing = true;
        _saved = '';
      });
      // Focus the first option after the group is marked invalid and linked to
      // its error message, matching the upstream layout effect.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _firstFocus.requestFocus();
      });
      return;
    }
    final label = _requiredPlans
        .firstWhere((option) => option.value == _plan)
        .label;
    setState(() => _saved = label);
  }

  void _reset() {
    setState(() {
      _plan = null;
      _missing = false;
      _saved = '';
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = BeuiColors.resolve(context);
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 256),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Plan',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w500,
              color: colors.foreground,
            ),
          ),
          const SizedBox(height: 8),
          BeuiRadioGroup<String>(
            value: _plan,
            onChanged: _choose,
            semanticLabel: 'Plan',
            required: true,
            invalid: _missing,
            error: _missing ? 'Choose a plan.' : null,
            items: [
              for (var i = 0; i < _requiredPlans.length; i++)
                BeuiRadioItem(
                  focusNode: i == 0 ? _firstFocus : null,
                  value: _requiredPlans[i].value,
                  label: _requiredPlans[i].label,
                ),
            ],
          ),
          if (_missing) ...[
            const SizedBox(height: 8),
            Semantics(
              liveRegion: true,
              container: true,
              child: Text(
                'Choose a plan.',
                style: TextStyle(fontSize: 12, color: colors.destructive),
              ),
            ),
          ],
          const SizedBox(height: 16),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              BeuiButton(
                size: BeuiButtonSize.sm,
                onPressed: _submit,
                child: const Text('Continue'),
              ),
              const SizedBox(width: 8),
              BeuiButton(
                size: BeuiButtonSize.sm,
                variant: BeuiButtonVariant.ghost,
                onPressed: _reset,
                child: const Text('Reset'),
              ),
            ],
          ),
          const SizedBox(height: 16),
          ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 16),
            child: Semantics(
              liveRegion: true,
              child: Text(
                _saved.isEmpty ? '' : 'Continuing with $_saved.',
                style: TextStyle(fontSize: 12, color: colors.mutedForeground),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
