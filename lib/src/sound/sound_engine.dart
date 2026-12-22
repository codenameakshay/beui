/// The beUI sound engine: turns a short recipe into samples.
///
/// A port of the source's `lib/sounds/engine.ts`. The source schedules Web
/// Audio nodes; Flutter has no such graph, so [BeuiSound.render] computes the
/// same graph offline: envelopes, biquad filters and a small convolved room.
/// Playback goes through [BeuiSoundOutput].
library;

import 'dart:math' as math;
import 'dart:typed_data';

import 'sound_output.dart';

/// Oscillator shapes a tone can use.
enum BeuiWaveform {
  /// A pure sine.
  sine,

  /// A band-limited sawtooth.
  sawtooth,

  /// A band-limited triangle: a sine with a little edge.
  triangle,
}

/// Filter shapes a noise burst can use.
enum BeuiNoiseFilter {
  /// Keeps a band around the frequency.
  bandpass,

  /// Keeps everything under the frequency.
  lowpass,

  /// Keeps everything over the frequency.
  highpass,
}

/// How a struck material rings: partials as `(ratio, level)` pairs, and how
/// fast the high ones die (wood is high, metal low).
enum BeuiSoundMaterial {
  /// A free wooden bar.
  wood([(1, 1), (2.76, 0.3), (5.4, 0.08)], 1.3),

  /// A small plastic part.
  plastic([(1, 1), (2.43, 0.4), (4.86, 0.14)], 0.9),

  /// A glass cup.
  glass([(1, 1), (2.32, 0.42), (4.25, 0.2), (6.63, 0.08)], 0.55),

  /// A free metal bar.
  metal([(1, 1), (2.76, 0.5), (5.4, 0.26), (8.93, 0.1)], 0.4),

  /// A tuned mallet bar.
  mallet([(1, 1), (3.99, 0.2), (9.14, 0.05)], 0.8),

  /// A small bell.
  bell([(1, 1), (2.0, 0.34), (2.76, 0.2), (5.4, 0.07)], 0.5);

  const BeuiSoundMaterial(this.partials, this.damping);

  /// `(frequency ratio, level)` per mode.
  final List<(double, double)> partials;

  /// Higher partials decay in `decay / ratio ** damping`.
  final double damping;
}

// Keeps a sum of voices well under clipping at volume 1.
const double _masterGain = 0.16;
const double _silent = 0.0001;
// Time a strike or bend takes to settle onto its pitch.
const double _settle = 0.015;
const double _roomLength = 0.3;
const double _roomGain = 6;

/// The layers a recipe can add. Times are in seconds, frequencies in Hz.
class BeuiSoundVoice {
  BeuiSoundVoice._(this._out, this._pitch, this._rate, this._random);

  final Float64List _out;
  final double _pitch;
  final int _rate;
  final math.Random _random;

  /// A random number from 0 to 1, for recipes that differ on every render.
  double random() => _random.nextDouble();

  // A linear attack to the peak, then an exponential fall to silence.
  static double _envelope(double t, double attack, double decay, double peak) {
    final top = math.max(peak, _silent);
    if (t < attack) return top * t / attack;
    final fall = (t - attack) / decay;
    return fall >= 1 ? 0 : top * math.pow(_silent / top, fall);
  }

  /// An oscillator with an attack, a decay, an optional glide to [to] and an
  /// optional [bend] that starts higher and settles onto the pitch.
  void tone({
    required double freq,
    required double decay,
    required double gain,
    BeuiWaveform type = BeuiWaveform.sine,
    double? to,
    double? glide,
    double? bend,
    double at = 0,
    double attack = 0.002,
  }) {
    final base = freq * _pitch;
    final start = (at * _rate).round();
    final length = ((attack + decay) * _rate).ceil();
    final glideTime = math.max(glide ?? attack + decay, _settle);
    // The other shapes are their harmonics under Nyquist; a sine is just the
    // first.
    final harmonics = type == BeuiWaveform.sine
        ? 1
        : math.max(1, (_rate * 0.45 / base).floor());
    var phase = 0.0;
    for (var i = 0; i < length && start + i < _out.length; i++) {
      final t = i / _rate;
      var hz = base;
      if (to != null) {
        hz = base * math.pow(to * _pitch / base, math.min(1, t / glideTime));
      } else if (bend != null) {
        hz = base * bend * math.pow(1 / bend, math.min(1, t / _settle));
      }
      double wave;
      if (harmonics == 1) {
        wave = math.sin(phase);
      } else {
        wave = 0;
        if (type == BeuiWaveform.triangle) {
          for (var n = 1; n <= harmonics; n += 2) {
            wave += (n % 4 == 1 ? 1 : -1) * math.sin(n * phase) / (n * n);
          }
          wave *= 8 / (math.pi * math.pi);
        } else {
          for (var n = 1; n <= harmonics; n++) {
            wave += (n.isOdd ? 1 : -1) * math.sin(n * phase) / n;
          }
          wave *= 2 / math.pi;
        }
      }
      _out[start + i] += wave * _envelope(t, attack, decay, gain);
      phase += 2 * math.pi * hz / _rate;
    }
  }

  /// A burst of filtered white noise, sweeping to [to] over its length.
  ///
  /// [grain] gives it the stick-slip judder of cloth on wood. [softTail] lets it
  /// die away in time constants of a third of [decay], as the source's book
  /// sounds do, so a slide keeps its length instead of reading as a click.
  void noise({
    required double freq,
    required double decay,
    required double gain,
    BeuiNoiseFilter filter = BeuiNoiseFilter.bandpass,
    double? to,
    double q = 1,
    double at = 0,
    double attack = 0.002,
    bool grain = false,
    bool softTail = false,
  }) {
    final base = freq * _pitch;
    final start = (at * _rate).round();
    final total = attack + decay;
    final length = ((softTail ? attack + decay * 1.6 : total) * _rate).ceil();
    // Web Audio reads Q as decibels for a low-pass or high-pass and as a plain
    // ratio for a band-pass.
    final sharpness = filter == BeuiNoiseFilter.bandpass
        ? q
        : math.pow(10, q / 20).toDouble();
    final grainLength = math.max(1, (_rate * 0.003).round());
    var grainTarget = 0.6, grainLevel = 0.6;
    var x1 = 0.0, x2 = 0.0, y1 = 0.0, y2 = 0.0;
    var b0 = 0.0, b1 = 0.0, b2 = 0.0, a1 = 0.0, a2 = 0.0;
    for (var i = 0; i < length && start + i < _out.length; i++) {
      final t = i / _rate;
      if (i == 0 || to != null) {
        final hz = to == null
            ? base
            : base * math.pow(to * _pitch / base, math.min(1, t / total));
        final w = 2 * math.pi * math.min(hz, _rate * 0.49) / _rate;
        final alpha = math.sin(w) / (2 * sharpness);
        final cosine = math.cos(w);
        final a0 = 1 + alpha;
        if (filter == BeuiNoiseFilter.bandpass) {
          b0 = alpha / a0;
          b1 = 0;
          b2 = -alpha / a0;
        } else if (filter == BeuiNoiseFilter.highpass) {
          b0 = (1 + cosine) / 2 / a0;
          b1 = -(1 + cosine) / a0;
          b2 = b0;
        } else {
          b0 = (1 - cosine) / 2 / a0;
          b1 = (1 - cosine) / a0;
          b2 = b0;
        }
        a1 = -2 * cosine / a0;
        a2 = (1 - alpha) / a0;
      }
      var x = _random.nextDouble() * 2 - 1;
      if (grain) {
        if (i % grainLength == 0) {
          // Its loudness wanders, with the odd louder catch.
          grainTarget = _random.nextDouble() < 0.06
              ? 1.5
              : 0.3 + _random.nextDouble() * 0.7;
        }
        grainLevel += (grainTarget - grainLevel) * 0.02;
        x *= grainLevel;
      }
      final y = b0 * x + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2;
      x2 = x1;
      x1 = x;
      y2 = y1;
      y1 = y;
      final level = softTail && t >= attack
          ? gain * math.exp(-(t - attack) / (decay / 3))
          : _envelope(t, attack, decay, gain);
      _out[start + i] += y * level;
    }
  }

  /// The contact of a tap: a few milliseconds of band-passed noise.
  void click({
    required double freq,
    required double gain,
    double q = 2,
    double at = 0,
    double decay = 0.005,
  }) {
    // A little spread on the band, so no two contacts are identical.
    noise(
      freq: freq * (0.94 + random() * 0.12),
      q: q,
      at: at,
      attack: 0.0005,
      decay: decay,
      gain: gain,
    );
  }

  /// A struck object: one partial per mode of [material].
  void strike({
    required double freq,
    required double decay,
    required double gain,
    BeuiSoundMaterial material = BeuiSoundMaterial.plastic,
    double bend = 1.01,
    double at = 0,
  }) {
    // Partials above this only add hiss, or alias near Nyquist.
    final ceiling = math.min(12000, _rate * 0.45);
    for (final (ratio, level) in material.partials) {
      if (freq * ratio * _pitch * bend > ceiling) continue;
      tone(
        // Real objects are never perfectly tuned.
        freq: freq * ratio * (1 + (random() * 2 - 1) * 0.003),
        bend: bend,
        at: at,
        attack: 0.001,
        decay: decay / math.pow(ratio, material.damping),
        gain: gain * level,
      );
    }
  }
}

/// One synthesized interface sound.
class BeuiSound {
  /// Creates a sound from a recipe that adds its layers to a [BeuiSoundVoice].
  const BeuiSound({
    required this.name,
    required this.duration,
    required this.build,
    this.vary = 0,
    this.room = 0.12,
  });

  /// Display name, like "Tap".
  final String name;

  /// Length in seconds; the room tail rings a little past it.
  final double duration;

  /// Random pitch spread per play (0.04 = ±4%), so repeats don't sound stamped.
  final double vary;

  /// How much of the small room the sound is played in, 0 (dry) to 1.
  final double room;

  /// Adds the sound's layers to the voice on each render.
  final void Function(BeuiSoundVoice voice) build;

  /// Plays the sound now, unless sounds are muted.
  ///
  /// [volume] runs 0 to 1 and [pitch] multiplies the designed pitch. Inside a
  /// widget prefer `beuiPlaySound`, which also obeys the nearest
  /// `BeuiSoundProvider`.
  void play({double volume = 1, double pitch = 1}) {
    if (volume <= 0) return;
    BeuiSoundOutput.instance.play(
      this,
      volume: volume.clamp(0.0, 1.0),
      pitch: pitch,
    );
  }

  /// Renders the sound as interleaved 16-bit stereo samples in a WAV file.
  Uint8List render({double pitch = 1, int sampleRate = 44100, int? seed}) {
    final random = math.Random(seed);
    final spread = vary == 0 ? 1 : 1 + (random.nextDouble() * 2 - 1) * vary;
    // Layers may outlast `duration`; the longest recipe tail is under 0.1 s.
    final dry = Float64List(((duration + 0.1) * sampleRate).ceil());
    build(BeuiSoundVoice._(dry, pitch * spread, sampleRate, random));
    for (var i = 0; i < dry.length; i++) {
      dry[i] *= _masterGain;
    }
    if (room <= 0) return _wav(dry, dry, sampleRate);
    final ir = _roomFor(sampleRate);
    final (left, right) = _convolve(dry, ir.$1, ir.$2, room * _roomGain);
    return _wav(left, right, sampleRate);
  }
}

final Map<int, (Float64List, Float64List)> _rooms = {};

/// A small, soft room: 8 early reflections, then a diffuse tail that falls
/// 60 dB in 0.3 s and darkens as it fades. Scaled the way Web Audio's
/// convolver normalizes its buffer.
(Float64List, Float64List) _roomFor(int rate) {
  return _rooms.putIfAbsent(rate, () {
    final random = math.Random(7);
    final length = (_roomLength * rate).ceil();
    Float64List channel() {
      final data = Float64List(length);
      var smooth = 0.0;
      for (var i = (0.004 * rate).floor(); i < length; i++) {
        final t = i / rate;
        final brightness = 0.7 * math.exp(-t / 0.08) + 0.08;
        smooth += brightness * (random.nextDouble() * 2 - 1 - smooth);
        data[i] = smooth * math.exp(-t / 0.043);
      }
      for (var r = 0; r < 8; r++) {
        final at = ((0.005 + random.nextDouble() * 0.022) * rate).floor();
        data[at] += (random.nextBool() ? -1 : 1) * (0.5 - r * 0.05);
      }
      return data;
    }

    final left = channel(), right = channel();
    var power = 0.0;
    for (var i = 0; i < length; i++) {
      power += left[i] * left[i] + right[i] * right[i];
    }
    power = math.max(math.sqrt(power / (2 * length)), 0.000125);
    final scale = 0.00125 / power * (44100 / rate);
    for (var i = 0; i < length; i++) {
      left[i] *= scale;
      right[i] *= scale;
    }
    return (left, right);
  });
}

/// `dry + send * (dry ⊛ room)` for both ears in one complex FFT: the two
/// impulse responses ride the real and imaginary parts.
(Float64List, Float64List) _convolve(
  Float64List dry,
  Float64List left,
  Float64List right,
  double send,
) {
  final length = dry.length + left.length;
  var size = 1;
  while (size < length) {
    size <<= 1;
  }
  final ar = Float64List(size)..setAll(0, dry);
  final ai = Float64List(size);
  final br = Float64List(size)..setAll(0, left);
  final bi = Float64List(size)..setAll(0, right);
  _fft(ar, ai, inverse: false);
  _fft(br, bi, inverse: false);
  for (var i = 0; i < size; i++) {
    final re = ar[i] * br[i] - ai[i] * bi[i];
    final im = ar[i] * bi[i] + ai[i] * br[i];
    br[i] = re;
    bi[i] = im;
  }
  _fft(br, bi, inverse: true);
  final outLeft = Float64List(length), outRight = Float64List(length);
  for (var i = 0; i < length; i++) {
    final direct = i < dry.length ? dry[i] : 0.0;
    outLeft[i] = direct + br[i] / size * send;
    outRight[i] = direct + bi[i] / size * send;
  }
  return (outLeft, outRight);
}

/// An in-place radix-2 FFT, unscaled in both directions.
void _fft(Float64List re, Float64List im, {required bool inverse}) {
  final n = re.length;
  for (var i = 1, j = 0; i < n; i++) {
    var bit = n >> 1;
    for (; j & bit != 0; bit >>= 1) {
      j ^= bit;
    }
    j ^= bit;
    if (i < j) {
      final r = re[i], m = im[i];
      re[i] = re[j];
      im[i] = im[j];
      re[j] = r;
      im[j] = m;
    }
  }
  for (var size = 2; size <= n; size <<= 1) {
    final half = size >> 1;
    final angle = (inverse ? 2 : -2) * math.pi / size;
    final cosines = Float64List(half), sines = Float64List(half);
    for (var k = 0; k < half; k++) {
      cosines[k] = math.cos(angle * k);
      sines[k] = math.sin(angle * k);
    }
    for (var i = 0; i < n; i += size) {
      for (var k = 0; k < half; k++) {
        final a = i + k, b = a + half;
        final r = re[b] * cosines[k] - im[b] * sines[k];
        final m = re[b] * sines[k] + im[b] * cosines[k];
        re[b] = re[a] - r;
        im[b] = im[a] - m;
        re[a] += r;
        im[a] += m;
      }
    }
  }
}

Uint8List _wav(Float64List left, Float64List right, int rate) {
  final bytes = left.length * 4;
  final data = ByteData(44 + bytes);
  void text(int at, String value) {
    for (var i = 0; i < value.length; i++) {
      data.setUint8(at + i, value.codeUnitAt(i));
    }
  }

  text(0, 'RIFF');
  data.setUint32(4, 36 + bytes, Endian.little);
  text(8, 'WAVEfmt ');
  data
    ..setUint32(16, 16, Endian.little)
    ..setUint16(20, 1, Endian.little)
    ..setUint16(22, 2, Endian.little)
    ..setUint32(24, rate, Endian.little)
    ..setUint32(28, rate * 4, Endian.little)
    ..setUint16(32, 4, Endian.little)
    ..setUint16(34, 16, Endian.little);
  text(36, 'data');
  data.setUint32(40, bytes, Endian.little);
  for (var i = 0; i < left.length; i++) {
    final l = (left[i].clamp(-1.0, 1.0) * 32767).round();
    final r = (right[i].clamp(-1.0, 1.0) * 32767).round();
    data
      ..setInt16(44 + i * 4, l, Endian.little)
      ..setInt16(46 + i * 4, r, Endian.little);
  }
  return data.buffer.asUint8List();
}
