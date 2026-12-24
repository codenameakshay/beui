import 'dart:async';
import 'dart:math' as math;

import 'package:beui/beui.dart';
import 'package:flutter/widgets.dart';

const _limit = 200000;
const _system = 6200;
const _tools = 14800;
const _files = 38500;
const _room = _limit - _system - _tools - _files;
// Each demo message adds roughly one long exchange.
const _message = 18000;

/// Gallery route for [BeuiContextMeter], mirroring `context-meter.preview.tsx`:
/// a growing chat with a simulated compaction.
Widget contextMeterDemo(BuildContext context) => const _ContextMeterDemo();

class _ContextMeterDemo extends StatefulWidget {
  const _ContextMeterDemo();

  @override
  State<_ContextMeterDemo> createState() => _ContextMeterDemoState();
}

class _ContextMeterDemoState extends State<_ContextMeterDemo> {
  int _messages = 84000;
  bool _compacting = false;
  Timer? _timer;

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _compact() {
    setState(() => _compacting = true);
    _timer?.cancel();
    // Stands in for the model summarizing the conversation.
    _timer = Timer(const Duration(milliseconds: 900), () {
      setState(() {
        _messages = 9000;
        _compacting = false;
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    return Center(
      widthFactor: 1,
      heightFactor: 1,
      child: SizedBox(
        height: 288,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            BeuiContextMeter(
              limit: _limit,
              compacting: _compacting,
              onCompact: _compact,
              segments: [
                const BeuiContextSegment(
                  id: 'system',
                  label: 'System prompt',
                  tokens: _system,
                ),
                const BeuiContextSegment(
                  id: 'tools',
                  label: 'Tools',
                  tokens: _tools,
                ),
                const BeuiContextSegment(
                  id: 'files',
                  label: 'Files',
                  tokens: _files,
                ),
                BeuiContextSegment(
                  id: 'messages',
                  label: 'Messages',
                  tokens: _messages,
                ),
              ],
            ),
            const SizedBox(width: 8),
            BeuiButton(
              variant: BeuiButtonVariant.ghost,
              size: BeuiButtonSize.sm,
              onPressed: _messages >= _room
                  ? null
                  : () => setState(
                      () => _messages = math.min(_messages + _message, _room),
                    ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                spacing: 6,
                children: [
                  Icon(LucideIcons.plus, size: 14),
                  Text('Add message'),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
