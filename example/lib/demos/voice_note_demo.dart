import 'dart:math' as math;

import 'package:beui/beui.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

/// Gallery route for [BeuiVoiceNote], mirroring `voice-note.preview.tsx`:
/// simulated syllables and pauses stand in for a microphone.
Widget voiceNoteDemo(BuildContext context) => const _VoiceNoteDemo();

class _VoiceNoteDemo extends StatefulWidget {
  const _VoiceNoteDemo();

  @override
  State<_VoiceNoteDemo> createState() => _VoiceNoteDemoState();
}

class _VoiceNoteDemoState extends State<_VoiceNoteDemo>
    with SingleTickerProviderStateMixin {
  final ValueNotifier<double> _level = ValueNotifier(0.3);
  late final Ticker _ticker;
  String _note = '';

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_speak);
  }

  @override
  void dispose() {
    _ticker.dispose();
    _level.dispose();
    super.dispose();
  }

  void _speak(Duration elapsed) {
    final t = elapsed.inMicroseconds / 1e6;
    // Mostly speaking, with short breaths between phrases.
    final phrase = 0.55 + 0.45 * math.sin(t * 0.9);
    final syllable = math.max(0.0, math.sin(t * 8.7 + math.sin(t * 2.3)));
    _level.value = 0.1 + phrase * (0.18 + syllable * syllable * 0.72);
  }

  void _finish(String note) {
    _ticker.stop();
    setState(() => _note = note);
  }

  @override
  Widget build(BuildContext context) {
    final colors = BeuiColors.resolve(context);
    return Center(
      widthFactor: 1,
      heightFactor: 1,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 384),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            BeuiVoiceNote(
              levelListenable: _level,
              onRecordStart: () {
                setState(() => _note = '');
                if (MediaQuery.disableAnimationsOf(context)) {
                  _level.value = 0.3;
                } else if (!_ticker.isActive) {
                  _ticker.start();
                }
              },
              onDiscard: () => _finish('Recording discarded.'),
              onSend: (length) => _finish(
                'Sent a ${math.max(1, (length.inMilliseconds / 1000).round())}s '
                'voice note.',
              ),
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: 16,
              child: Text(
                _note,
                style: TextStyle(
                  fontSize: 12,
                  height: 16 / 12,
                  color: colors.mutedForeground,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
