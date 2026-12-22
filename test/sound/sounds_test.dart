import 'dart:math' as math;
import 'dart:typed_data';

import 'package:beui/beui.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeOutput extends BeuiSoundOutput {
  final List<(String, double, double)> plays = [];

  @override
  void play(BeuiSound sound, {required double volume, required double pitch}) =>
      plays.add((sound.name, volume, pitch));
}

Int16List _samples(Uint8List wav) => Int16List.sublistView(wav, 44, wav.length);

/// Zero crossings per second of the left channel: a cheap pitch estimate.
double _frequency(Int16List samples, double from, double to) {
  var crossings = 0;
  final first = (from * 44100).round(), last = (to * 44100).round();
  var sign = 0;
  for (var i = first; i < last; i++) {
    // Quiet samples round to zero; they are not a crossing.
    final next = samples[i * 2].sign;
    if (next == 0) continue;
    if (sign != 0 && next != sign) crossings++;
    sign = next;
  }
  return crossings / 2 / (to - from);
}

void main() {
  test('every sound renders an audible, unclipped WAV that ends quietly', () {
    expect(BeuiSounds.values, hasLength(49));
    expect(BeuiSounds.values.map((s) => s.name).toSet(), hasLength(49));
    for (final sound in BeuiSounds.values) {
      final wav = sound.render(seed: 1);
      expect(String.fromCharCodes(wav.take(4)), 'RIFF', reason: sound.name);
      final samples = _samples(wav);
      final peak = samples.fold(0, (m, s) => math.max(m, s.abs()));
      expect(peak, inInclusiveRange(300, 32000), reason: sound.name);
      final tail = samples.skip(samples.length - 200);
      expect(tail.every((s) => s.abs() < 40), isTrue, reason: sound.name);
    }
  });

  test('tones land on their pitch, glide and follow the pitch multiplier', () {
    final steady = BeuiSound(
      name: 'Steady',
      duration: 0.4,
      room: 0,
      build: (v) => v.tone(freq: 440, decay: 0.4, gain: 1),
    );
    expect(_frequency(_samples(steady.render()), 0.05, 0.25), closeTo(440, 8));
    expect(
      _frequency(_samples(steady.render(pitch: 1.5)), 0.05, 0.25),
      closeTo(660, 8),
    );
    final glide = BeuiSound(
      name: 'Glide',
      duration: 0.4,
      room: 0,
      build: (v) => v.tone(freq: 400, to: 800, glide: 0.1, decay: 0.4, gain: 1),
    );
    expect(_frequency(_samples(glide.render()), 0.12, 0.27), closeTo(800, 12));
  });

  test('a high-pass drops the lows, and a soft tail outlasts a hard one', () {
    BeuiSound noise(BeuiNoiseFilter filter, {bool soft = false}) => BeuiSound(
      name: 'Noise',
      duration: 0.4,
      room: 0,
      build: (v) => v.noise(
        filter: filter,
        freq: 3000,
        decay: 0.2,
        gain: 1,
        grain: soft,
        softTail: soft,
      ),
    );
    final low = _samples(noise(BeuiNoiseFilter.lowpass).render(seed: 3));
    final high = _samples(noise(BeuiNoiseFilter.highpass).render(seed: 3));
    expect(_frequency(high, 0, 0.05), greaterThan(5000));
    expect(_frequency(low, 0, 0.05), lessThan(3500));

    double loudness(Int16List samples) {
      var sum = 0.0;
      for (var i = 4410; i < 6615; i++) {
        sum += samples[i * 2] * samples[i * 2];
      }
      return math.sqrt(sum / 2205);
    }

    final soft = _samples(
      noise(BeuiNoiseFilter.lowpass, soft: true).render(seed: 3),
    );
    expect(loudness(soft), greaterThan(loudness(low) * 5));
  });

  test('each waveform peaks at full level and keeps its pitch', () {
    for (final type in BeuiWaveform.values) {
      final sound = BeuiSound(
        name: type.name,
        duration: 0.3,
        room: 0,
        build: (v) => v.tone(freq: 220, type: type, decay: 0.3, gain: 1),
      );
      final samples = _samples(sound.render());
      final peak = samples.take(1000).fold(0, (m, s) => math.max(m, s.abs()));
      // 0.16 is the master gain; a band-limited saw overshoots a little.
      expect(peak / 32767 / 0.16, closeTo(1, 0.2), reason: type.name);
      expect(_frequency(samples, 0.02, 0.15), closeTo(220, 10));
    }
  });

  group('playback', () {
    late _FakeOutput output;
    late BeuiSoundOutput previous;
    setUp(() {
      previous = BeuiSoundOutput.instance;
      BeuiSoundOutput.instance = output = _FakeOutput();
    });
    tearDown(() => BeuiSoundOutput.instance = previous);

    Future<BuildContext> pump(
      WidgetTester tester,
      Widget Function(Widget child) wrap,
    ) async {
      late BuildContext context;
      await tester.pumpWidget(
        wrap(
          Builder(
            builder: (c) {
              context = c;
              return const SizedBox();
            },
          ),
        ),
      );
      return context;
    }

    testWidgets('plays at full volume without a provider', (tester) async {
      final context = await pump(tester, (child) => child);
      beuiPlaySound(context, BeuiSounds.tap, pitch: 1.2);
      expect(output.plays, [('Tap', 1.0, 1.2)]);
      beuiPlaySound(context, BeuiSounds.tap, enabled: false);
      expect(output.plays, hasLength(1));
    });

    testWidgets('the nearest provider scales or mutes', (tester) async {
      var context = await pump(
        tester,
        (child) => BeuiSoundProvider(
          enabled: false,
          child: BeuiSoundProvider(volume: 0.5, child: child),
        ),
      );
      beuiPlaySound(context, BeuiSounds.tap, volume: 0.5);
      expect(output.plays.single.$2, 0.25);
      context = await pump(
        tester,
        (child) => BeuiSoundProvider(enabled: false, child: child),
      );
      beuiPlaySound(context, BeuiSounds.tap);
      expect(output.plays, hasLength(1));
    });
  });

  testWidgets('the speaker output stays silent under flutter test', (
    tester,
  ) async {
    await tester.runAsync(() async {
      BeuiSpeakerOutput().play(BeuiSounds.tick, volume: 1, pitch: 1);
      await Future<void>.delayed(const Duration(milliseconds: 300));
    });
    expect(tester.takeException(), isNull);
  });
}
