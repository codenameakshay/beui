import 'package:flutter/widgets.dart';

import 'sound_engine.dart';
import 'sound_output.dart';

/// App-wide sound settings, the port of the source's `SoundProvider`.
///
/// `enabled: false` mutes every beUI sound below it, and [volume] scales them.
/// Without a provider, sounds play at full volume. A nested provider overrides
/// the one around it.
///
/// Component sounds are off by default: turn them on per widget with
/// `sound: true`.
class BeuiSoundProvider extends InheritedWidget {
  /// Creates a scope of sound settings.
  const BeuiSoundProvider({
    required super.child,
    this.enabled = true,
    this.volume = 1,
    super.key,
  });

  /// False mutes every beUI sound under the provider.
  final bool enabled;

  /// 0 to 1, scales every beUI sound under the provider.
  final double volume;

  /// The volume to play at under [context]: 0 while muted, 1 with no provider.
  ///
  /// Does not subscribe [context] to changes, so it is safe in event handlers.
  static double volumeOf(BuildContext context) {
    final scope = context.getInheritedWidgetOfExactType<BeuiSoundProvider>();
    if (scope == null) return 1;
    return scope.enabled ? scope.volume.clamp(0.0, 1.0) : 0;
  }

  @override
  bool updateShouldNotify(BeuiSoundProvider oldWidget) =>
      enabled != oldWidget.enabled || volume != oldWidget.volume;
}

/// Plays [sound] under the nearest [BeuiSoundProvider].
///
/// Pass a component's `sound` flag as [enabled]. Call it from event handlers,
/// not from `build`.
void beuiPlaySound(
  BuildContext context,
  BeuiSound sound, {
  bool enabled = true,
  double volume = 1,
  double pitch = 1,
}) {
  if (!enabled || !context.mounted) return;
  final level = BeuiSoundProvider.volumeOf(context) * volume;
  if (level <= 0) return;
  sound.play(volume: level, pitch: pitch);
}

/// Renders [sound] ahead of its first play. Does nothing unless [enabled].
void beuiWarmSound(BeuiSound sound, {required bool enabled}) {
  if (enabled) BeuiSoundOutput.instance.warm(sound);
}
