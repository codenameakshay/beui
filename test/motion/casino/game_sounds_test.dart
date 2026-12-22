import 'package:beui/src/motion/casino/_game_sounds.dart';
import 'package:beui/src/sound/sound_engine.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // The same recipes with a sine where upstream uses a triangle. The shipped
  // recipes must render differently, or the triangle is missing.
  BeuiSound cashOutWithSine() => BeuiSound(
    name: 'Cash out',
    duration: 0.5,
    room: 0.25,
    build: (v) {
      const notes = <double>[523.25, 659.25, 783.99, 1046.5];
      for (var index = 0; index < notes.length; index++) {
        final last = index == notes.length - 1;
        v.tone(
          freq: notes[index],
          decay: last ? 0.45 : 0.14,
          gain: 0.6,
          at: index * 0.06,
        );
        if (last) {
          v.tone(
            freq: notes[index] * 2,
            decay: 0.5,
            gain: 0.15,
            at: index * 0.06,
          );
        }
      }
    },
  );

  test(
    'the cash-out arpeggio is a triangle, as upstream game-sounds.ts draws it',
    () {
      final shipped = casinoCashOutSound.render(seed: 1);
      expect(shipped, isNot(equals(cashOutWithSine().render(seed: 1))));
    },
  );

  test('the gem chime adds a triangle partial an octave up', () {
    BeuiSound gemWithSine() => BeuiSound(
      name: 'Gem',
      duration: 0.24,
      room: 0.12,
      build: (v) {
        final frequency = beuiCasinoGemNote(0);
        v.tone(freq: frequency, decay: 0.18, gain: 0.9);
        v.tone(freq: frequency * 2, decay: 0.12, gain: 0.15);
      },
    );

    final shipped = beuiCasinoGemSound(1).render(seed: 1);
    expect(shipped, isNot(equals(gemWithSine().render(seed: 1))));
  });
}
