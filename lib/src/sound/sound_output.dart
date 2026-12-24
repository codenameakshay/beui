import 'dart:async';
import 'dart:collection';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';

import 'sound_engine.dart';

/// Where beUI sounds go once an app asks for one.
///
/// The default plays through the platform's speakers, mixes with other audio
/// and respects the silent switch. Replace [instance] to route sounds
/// elsewhere, or with a fake in tests:
///
/// ```dart
/// BeuiSoundOutput.instance = MyOutput();
/// ```
abstract class BeuiSoundOutput {
  /// Creates an output.
  const BeuiSoundOutput();

  /// The output every beUI sound uses.
  static BeuiSoundOutput instance = BeuiSpeakerOutput();

  /// Plays [sound] at [volume] (0 to 1) and [pitch] (1 is as designed).
  void play(BeuiSound sound, {required double volume, required double pitch});

  /// Prepares [sound], so its first play starts without a delay.
  void warm(BeuiSound sound) {}
}

Uint8List _renderSound((BeuiSound, double) job) => job.$1.render(pitch: job.$2);

/// Mixes with other audio and stays quiet when the device is silenced.
@visibleForTesting
AudioContext beuiSoundContext() => AudioContextConfig(
  // iOS has no mix option next to the silent switch: the category that obeys
  // the switch always mixes, and asking for both is an error.
  focus: defaultTargetPlatform == TargetPlatform.iOS
      ? AudioContextConfigFocus.gain
      : AudioContextConfigFocus.mixWithOthers,
  respectSilence: true,
).build();

/// Plays beUI sounds on the device through a small pool of players.
class BeuiSpeakerOutput extends BeuiSoundOutput {
  /// Creates the output. Nothing is allocated until the first sound.
  BeuiSpeakerOutput();

  // Sounds are short: past this many at once, the oldest is cut.
  static const int _voices = 6;
  // Renders kept per sound, so its random pitch spread stays audible.
  static const int _takes = 3;
  static const int _maxCached = 48;

  static final AudioContext _context = beuiSoundContext();

  final List<AudioPlayer> _players = [];
  final LinkedHashMap<(BeuiSound, double, int), Future<Uint8List>> _cache =
      LinkedHashMap();
  int _next = 0;
  int _take = 0;

  Future<Uint8List> _samples(BeuiSound sound, double pitch, int take) {
    // Fine enough to be inaudible, coarse enough that a slider sweeping the
    // pitch reuses renders.
    final step = (pitch * 50).round() / 50;
    final key = (sound, step, sound.vary == 0 ? 0 : take);
    final hit = _cache.remove(key);
    if (hit != null) return _cache[key] = hit;
    if (_cache.length >= _maxCached) _cache.remove(_cache.keys.first);
    return _cache[key] = _render(sound, step);
  }

  // Off the UI thread where the platform allows. A recipe that captured
  // something an isolate cannot receive still renders, in place.
  static Future<Uint8List> _render(BeuiSound sound, double pitch) async {
    try {
      return await compute(_renderSound, (sound, pitch));
    } on ArgumentError {
      return sound.render(pitch: pitch);
    }
  }

  // Widget tests have no audio plugin, and the plugin reports that straight to
  // FlutterError, past any zone. Without this, a consumer's own test would fail
  // on tapping a widget with `sound: true`.
  static final bool _underTest =
      kDebugMode &&
      '${BindingBase.debugBindingType()}'.startsWith('AutomatedTest');

  @override
  void warm(BeuiSound sound) {
    if (!_underTest) _samples(sound, 1, 0).ignore();
  }

  @override
  void play(BeuiSound sound, {required double volume, required double pitch}) {
    if (_underTest) return;
    // A sound is decoration: a missing plugin, a browser that wants a gesture
    // first or a busy device must never surface as an app error.
    runZonedGuarded(
      () => unawaited(_play(sound, volume, pitch)),
      (error, _) => debugPrint('beUI sound "${sound.name}" skipped: $error'),
    );
  }

  Future<void> _play(BeuiSound sound, double volume, double pitch) async {
    final bytes = await _samples(sound, pitch, _take++ % _takes);
    final AudioPlayer player;
    if (_players.length < _voices) {
      player = AudioPlayer();
      _players.add(player);
      await player.setReleaseMode(ReleaseMode.stop);
      await player.setAudioContext(_context);
    } else {
      player = _players[_next++ % _voices];
      await player.stop();
    }
    await player.play(
      BytesSource(bytes, mimeType: 'audio/wav'),
      volume: volume,
    );
  }
}
