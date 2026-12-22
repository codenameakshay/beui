// The casino games' feedback sounds, ported from lib/game-sounds.ts. Each
// sound is a BeuiSound recipe played through beuiPlaySound, so it obeys the
// nearest BeuiSoundProvider and the widget's `sound` prop. Nothing is played
// from build: callers invoke these from event handlers and frame callbacks.

import 'dart:math' as math;

import '../../sound/sound_engine.dart';

/// Pentatonic steps from G5, so any run of gems stays in key. Two octaves of
/// climb tops out at G7, bright but not shrill.
const double _base = 783.99;
const List<int> _scale = [0, 2, 4, 7, 9];

/// The frequency of the [step]th note of the pentatonic climb. Steps below
/// zero play the lowest note.
double casinoGemNote(int step) {
  final clamped = math.max(0, step);
  final octave = clamped ~/ _scale.length;
  final semitones = _scale[clamped % _scale.length] + octave * 12;
  return _base * math.pow(2, semitones / 12).toDouble();
}

/// A gem chime for the [streak]th gem in a row, counted from 1. Each gem climbs
/// the scale, capped two octaves up. Every fifth gem leads in with a quick
/// two-note run, and from the third gem a sparkle a fifth above answers.
BeuiSound casinoGemSound(int streak) {
  final frequency = casinoGemNote(math.min(streak - 1, _scale.length * 2));
  final run = streak % 5 == 0;
  return BeuiSound(
    name: 'Gem',
    duration: 0.24,
    room: 0.12,
    build: (v) {
      if (run) {
        // The run runs ahead of the chime, which waits 0.06s for it.
        for (var index = 0; index < 2; index++) {
          v.tone(
            freq: casinoGemNote(streak - 1 + (index == 0 ? -2 : -1)),
            decay: 0.08,
            gain: 0.35,
            at: index * 0.03,
          );
        }
      }
      final at = run ? 0.06 : 0.0;
      // Glassy: a sine fundamental with a quiet partial an octave up. Upstream
      // uses a triangle here; the engine has no triangle, and a sine is nearer
      // than a sawtooth.
      v.tone(freq: frequency, decay: 0.18, gain: 0.9, at: at);
      v.tone(freq: frequency * 2, decay: 0.12, gain: 0.15, at: at);
      if (streak >= 3) {
        v.tone(freq: frequency * 1.5, decay: 0.1, gain: 0.25, at: at + 0.05);
      }
    },
  );
}

/// A mine's blast: a burst of noise swept down through a low-pass filter, over
/// a low thump that drops in pitch.
final BeuiSound casinoMineSound = BeuiSound(
  name: 'Mine',
  duration: 0.45,
  room: 0,
  build: (v) {
    v.noise(
      filter: BeuiNoiseFilter.lowpass,
      freq: 1600,
      to: 180,
      attack: 0.002,
      decay: 0.43,
      gain: 1.1,
    );
    v.tone(freq: 110, to: 42, glide: 0.3, decay: 0.32, gain: 1.4);
  },
);

/// A cash-out arpeggio: a rising major C5 E5 G5 C6, ending on a held shimmer.
final BeuiSound casinoCashOutSound = BeuiSound(
  name: 'Cash out',
  duration: 0.5,
  room: 0.25,
  build: (v) {
    const notes = <double>[523.25, 659.25, 783.99, 1046.5];
    for (var index = 0; index < notes.length; index++) {
      final last = index == notes.length - 1;
      final at = index * 0.06;
      // Upstream uses a triangle; the engine has no triangle, so a sine.
      v.tone(freq: notes[index], decay: last ? 0.45 : 0.14, gain: 0.6, at: at);
      if (last) {
        v.tone(freq: notes[index] * 2, decay: 0.5, gain: 0.15, at: at);
      }
    }
  },
);
