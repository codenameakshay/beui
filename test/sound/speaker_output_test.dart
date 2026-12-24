import 'package:audioplayers/audioplayers.dart';
import 'package:beui/beui.dart';
import 'package:beui/src/sound/sound_output.dart' show beuiSoundContext;
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

Never _broken(BeuiSoundVoice voice) => throw StateError('broken recipe');

void main() {
  // No widget binding here, so the output's own under-test guard stays off.
  test('warming a broken recipe is not an app error', () async {
    BeuiSpeakerOutput().warm(
      const BeuiSound(name: 'Broken', duration: 0.1, build: _broken),
    );
    await Future<void>.delayed(const Duration(milliseconds: 800));
  });

  for (final platform in TargetPlatform.values) {
    test('the audio session is valid on ${platform.name}', () {
      debugDefaultTargetPlatformOverride = platform;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      final context = beuiSoundContext();
      if (platform == TargetPlatform.iOS) {
        // Obeys the silent switch, and always mixes with other audio.
        expect(context.iOS.category, AVAudioSessionCategory.ambient);
        expect(context.iOS.options, isEmpty);
      } else {
        expect(context.android.audioFocus, AndroidAudioFocus.none);
      }
    });
  }
}
