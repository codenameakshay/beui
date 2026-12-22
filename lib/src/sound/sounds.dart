/// The beUI interface sounds: one short synthesized recipe each.
///
/// Ported from the source's `lib/sounds/*.ts` by value. Nothing here is an
/// audio file; see `sound_engine.dart` for how a recipe becomes samples.
library;

import 'sound_engine.dart';

/// Every beUI sound, ready to play.
///
/// ```dart
/// BeuiSounds.tap.play();
/// ```
abstract final class BeuiSounds {
  /// A resonant brass bell chime with rich natural partials, for alarms, timers and reminders.
  static final BeuiSound bell = BeuiSound(
    name: 'Bell',
    duration: 0.5,
    room: 0.32,
    build: (v) {
      v.click(freq: 3800, q: 1.4, decay: 0.003, gain: 0.18);
      v.strike(
        freq: 659.25,
        material: BeuiSoundMaterial.bell,
        bend: 1.003,
        decay: 0.45,
        gain: 0.5,
      );
      v.tone(freq: 1318.5, decay: 0.3, gain: 0.25);
      v.tone(freq: 1977.75, decay: 0.18, gain: 0.12);
    },
  );

  /// A rounded liquid droplet pop, for incoming chat bubbles, reactions and comments.
  static final BeuiSound bubble = BeuiSound(
    name: 'Bubble',
    duration: 0.07,
    vary: 0.04,
    room: 0.1,
    build: (v) {
      v.click(freq: 1600, q: 1.2, decay: 0.003, gain: 0.25);
      v.tone(freq: 420, to: 1650, glide: 0.045, decay: 0.055, gain: 0.65);
    },
  );

  /// A celebratory triple-pop sparkle, for rewards, confetti celebrations and level-ups.
  static final BeuiSound burst = BeuiSound(
    name: 'Burst',
    duration: 0.28,
    room: 0.25,
    build: (v) {
      for (final (at, freq, gain) in <(double, double, double)>[
        (0.0, 750, 0.4),
        (0.035, 1150, 0.45),
        (0.07, 1650, 0.5),
      ]) {
        v.click(freq: 3500, q: 1.5, at: at, decay: 0.003, gain: 0.18);
        v.strike(
          freq: freq,
          material: BeuiSoundMaterial.mallet,
          at: at,
          decay: 0.14,
          gain: gain,
        );
      }
    },
  );

  /// A short low haptic buzz, for rejected input, validation errors or boundary collisions.
  static final BeuiSound buzz = BeuiSound(
    name: 'Buzz',
    duration: 0.09,
    room: 0.05,
    build: (v) {
      v.tone(
        type: BeuiWaveform.sawtooth,
        freq: 125,
        attack: 0.004,
        decay: 0.075,
        gain: 0.35,
      );
      v.strike(
        freq: 95,
        material: BeuiSoundMaterial.wood,
        decay: 0.07,
        gain: 0.4,
      );
    },
  );

  /// A two-stroke camera shutter: an initial mirror-flip click and a second curtain strike.
  static final BeuiSound camera = BeuiSound(
    name: 'Camera',
    duration: 0.12,
    vary: 0.03,
    room: 0.15,
    build: (v) {
      v.click(freq: 2800, q: 1.4, decay: 0.005, gain: 0.5);
      v.strike(
        freq: 320,
        material: BeuiSoundMaterial.plastic,
        decay: 0.02,
        gain: 0.35,
      );
      v.click(freq: 1600, q: 1.2, at: 0.038, decay: 0.008, gain: 0.65);
      v.strike(
        freq: 850,
        material: BeuiSoundMaterial.metal,
        at: 0.038,
        decay: 0.045,
        gain: 0.45,
      );
    },
  );

  /// A crisp tactile stroke and warm upward acoustic knock, for checking off a task.
  static final BeuiSound check = BeuiSound(
    name: 'Check',
    duration: 0.12,
    vary: 0.03,
    room: 0.1,
    build: (v) {
      v.click(freq: 3200, q: 1.6, decay: 0.004, gain: 0.45);
      v.strike(
        freq: 520,
        material: BeuiSoundMaterial.wood,
        decay: 0.04,
        gain: 0.5,
      );
      v.click(freq: 4800, q: 1.8, at: 0.04, decay: 0.003, gain: 0.4);
      v.strike(
        freq: 980,
        material: BeuiSoundMaterial.mallet,
        at: 0.04,
        decay: 0.06,
        gain: 0.55,
      );
    },
  );

  /// A three-note ascending arpeggio on tuned bells, for milestones and completions.
  static final BeuiSound chime = BeuiSound(
    name: 'Chime',
    duration: 0.4,
    room: 0.3,
    build: (v) {
      for (final (at, freq) in <(double, double)>[
        (0.0, 880),
        (0.035, 1108.7),
        (0.07, 1318.5),
      ]) {
        v.click(freq: 4500, q: 1.2, at: at, decay: 0.003, gain: 0.15);
        v.strike(
          freq: freq,
          material: BeuiSoundMaterial.bell,
          at: at,
          decay: 0.32,
          gain: 0.4,
        );
      }
    },
  );

  /// The open whoosh falling and a little quicker, settling with a soft low tap, for things closing.
  static final BeuiSound close = BeuiSound(
    name: 'Close',
    duration: 0.16,
    room: 0.18,
    build: (v) {
      v.noise(
        freq: 2600,
        to: 700,
        q: 1.2,
        attack: 0.012,
        decay: 0.09,
        gain: 0.7,
      );
      v.click(freq: 1400, q: 1.2, at: 0.05, decay: 0.006, gain: 0.2);
      v.strike(
        freq: 260,
        material: BeuiSoundMaterial.wood,
        bend: 1.2,
        at: 0.05,
        decay: 0.045,
        gain: 0.3,
      );
    },
  );

  /// A bright metallic coin chime with a high contact ping and long ringing overtone.
  static final BeuiSound coin = BeuiSound(
    name: 'Coin',
    duration: 0.45,
    vary: 0.02,
    room: 0.28,
    build: (v) {
      v.click(freq: 4800, q: 2.5, decay: 0.003, gain: 0.35);
      v.strike(
        freq: 2800,
        material: BeuiSoundMaterial.bell,
        decay: 0.38,
        gain: 0.5,
      );
      v.tone(freq: 3400, decay: 0.28, gain: 0.35);
    },
  );

  /// An inward folding tone settling into a soft tap, for collapsing panels and closing drawers.
  static final BeuiSound collapse = BeuiSound(
    name: 'Collapse',
    duration: 0.13,
    room: 0.14,
    build: (v) {
      v.noise(
        filter: BeuiNoiseFilter.lowpass,
        freq: 1200,
        to: 350,
        attack: 0.008,
        decay: 0.09,
        gain: 0.4,
      );
      v.tone(freq: 520, to: 200, decay: 0.08, gain: 0.28);
      v.click(freq: 1400, q: 1.2, at: 0.065, decay: 0.005, gain: 0.25);
      v.strike(
        freq: 220,
        material: BeuiSoundMaterial.wood,
        at: 0.065,
        decay: 0.04,
        gain: 0.35,
      );
    },
  );

  /// A positive two-step connection chord, for connecting integrations, wallets and devices.
  static final BeuiSound connect = BeuiSound(
    name: 'Connect',
    duration: 0.25,
    room: 0.18,
    build: (v) {
      v.click(freq: 2200, q: 1.5, decay: 0.004, gain: 0.3);
      v.tone(freq: 440, attack: 0.005, decay: 0.08, gain: 0.4);
      v.click(freq: 3600, q: 1.8, at: 0.06, decay: 0.003, gain: 0.35);
      v.strike(
        freq: 880,
        material: BeuiSoundMaterial.metal,
        at: 0.06,
        decay: 0.16,
        gain: 0.5,
      );
    },
  );

  /// Two quick rising glass ticks, like a small duplicate, for copying to the clipboard.
  static final BeuiSound copy = BeuiSound(
    name: 'Copy',
    duration: 0.1,
    room: 0.1,
    build: (v) {
      v.click(freq: 4200, q: 2, decay: 0.003, gain: 0.3);
      v.strike(
        freq: 1900,
        material: BeuiSoundMaterial.glass,
        decay: 0.03,
        gain: 0.4,
      );
      v.click(freq: 5000, q: 2, at: 0.055, decay: 0.003, gain: 0.3);
      v.strike(
        freq: 2500,
        material: BeuiSoundMaterial.glass,
        at: 0.055,
        decay: 0.035,
        gain: 0.4,
      );
    },
  );

  /// A short paper crumple that drops away, for removing or trashing an item.
  static final BeuiSound delete = BeuiSound(
    name: 'Delete',
    duration: 0.2,
    room: 0.15,
    build: (v) {
      // Crackles at random moments, each a little lower and quieter, so every
      // crumple is different.
      for (var i = 0; i < 7; i++) {
        final at = i * 0.016 + v.random() * 0.012;
        v.click(
          freq: 3000 - i * 300,
          q: 1.2,
          at: at,
          decay: 0.006 + v.random() * 0.006,
          gain: 0.7 - i * 0.07,
        );
      }
      v.noise(
        filter: BeuiNoiseFilter.lowpass,
        freq: 2200,
        to: 300,
        q: 0.7,
        attack: 0.005,
        decay: 0.14,
        gain: 0.5,
      );
      v.tone(freq: 240, to: 110, attack: 0.004, decay: 0.12, gain: 0.35);
    },
  );

  /// A gentle downward release pop, for unlinking accounts or disconnecting devices.
  static final BeuiSound disconnect = BeuiSound(
    name: 'Disconnect',
    duration: 0.18,
    room: 0.14,
    build: (v) {
      v.click(freq: 3200, q: 1.4, decay: 0.004, gain: 0.35);
      v.strike(
        freq: 660,
        material: BeuiSoundMaterial.plastic,
        decay: 0.05,
        gain: 0.45,
      );
      v.click(freq: 1800, q: 1.2, at: 0.05, decay: 0.005, gain: 0.3);
      v.strike(
        freq: 330,
        material: BeuiSoundMaterial.wood,
        at: 0.05,
        decay: 0.08,
        gain: 0.5,
      );
    },
  );

  /// A quick airy flick that drops away, for dismissing toasts and notifications.
  static final BeuiSound dismiss = BeuiSound(
    name: 'Dismiss',
    duration: 0.14,
    room: 0.1,
    build: (v) {
      v.noise(
        filter: BeuiNoiseFilter.bandpass,
        freq: 2200,
        to: 500,
        q: 0.9,
        decay: 0.09,
        gain: 0.5,
      );
      v.tone(freq: 620, to: 180, decay: 0.08, gain: 0.3);
    },
  );

  /// A cushioned magnetic dock thump, for pinning side panels and minimizing windows.
  static final BeuiSound dock = BeuiSound(
    name: 'Dock',
    duration: 0.11,
    room: 0.1,
    build: (v) {
      v.click(freq: 2200, q: 1.2, decay: 0.004, gain: 0.35);
      v.strike(
        freq: 210,
        material: BeuiSoundMaterial.wood,
        bend: 1.3,
        decay: 0.05,
        gain: 0.65,
      );
      v.strike(
        freq: 950,
        material: BeuiSoundMaterial.metal,
        decay: 0.03,
        gain: 0.35,
      );
    },
  );

  /// A soft thud with a small bounce, like an item settling on a desk, for dropping a dragged item into place.
  static final BeuiSound drop = BeuiSound(
    name: 'Drop',
    duration: 0.14,
    room: 0.12,
    build: (v) {
      v.click(freq: 1500, q: 1, decay: 0.005, gain: 0.18);
      v.noise(
        filter: BeuiNoiseFilter.lowpass,
        freq: 700,
        attack: 0.001,
        decay: 0.03,
        gain: 0.35,
      );
      v.strike(
        freq: 140,
        material: BeuiSoundMaterial.wood,
        bend: 1.4,
        decay: 0.09,
        gain: 0.9,
      );
      v.click(freq: 1500, q: 1, at: 0.075, decay: 0.004, gain: 0.07);
      v.strike(
        freq: 150,
        material: BeuiSoundMaterial.wood,
        bend: 1.3,
        at: 0.075,
        decay: 0.05,
        gain: 0.3,
      );
    },
  );

  /// Two dull wooden knocks falling, with a soft beat in each, for a failed action.
  static final BeuiSound error = BeuiSound(
    name: 'Error',
    duration: 0.35,
    room: 0.15,
    build: (v) {
      for (final (at, freq, decay) in <(double, double, double)>[
        (0, 330, 0.12),
        (0.1, 262, 0.2),
      ]) {
        v.click(freq: 1200, q: 1, at: at, decay: 0.006, gain: 0.28);
        v.strike(
          freq: freq,
          material: BeuiSoundMaterial.wood,
          bend: 1.08,
          at: at,
          decay: decay,
          gain: 0.5,
        );
        // A second body a hair flat beats against the first: the old buzz, softened.
        v.tone(freq: freq * 1.012, at: at, decay: decay * 0.8, gain: 0.18);
        v.tone(
          freq: freq / 2,
          bend: 1.2,
          at: at,
          decay: decay * 0.5,
          gain: 0.22,
        );
      }
    },
  );

  /// A gentle blooming whoosh opening outward, for expanding accordions, cards and sheets.
  static final BeuiSound expand = BeuiSound(
    name: 'Expand',
    duration: 0.15,
    room: 0.15,
    build: (v) {
      v.noise(
        filter: BeuiNoiseFilter.lowpass,
        freq: 400,
        to: 1400,
        attack: 0.02,
        decay: 0.11,
        gain: 0.4,
      );
      v.tone(freq: 220, to: 520, attack: 0.015, decay: 0.12, gain: 0.3);
    },
  );

  /// A warm two-beat acoustic pulse, for likes, favorites and bookmark interactions.
  static final BeuiSound heart = BeuiSound(
    name: 'Heart',
    duration: 0.3,
    room: 0.18,
    build: (v) {
      v.click(freq: 600, q: 0.8, decay: 0.008, gain: 0.3);
      v.strike(
        freq: 72,
        material: BeuiSoundMaterial.wood,
        decay: 0.08,
        gain: 0.75,
      );
      v.click(freq: 700, q: 0.8, at: 0.08, decay: 0.008, gain: 0.3);
      v.strike(
        freq: 88,
        material: BeuiSoundMaterial.wood,
        at: 0.08,
        decay: 0.1,
        gain: 0.7,
      );
    },
  );

  /// A soft lift click with rising resonance, for picking up or starting to drag an item.
  static final BeuiSound lift = BeuiSound(
    name: 'Lift',
    duration: 0.1,
    vary: 0.03,
    room: 0.08,
    build: (v) {
      v.click(freq: 2400, q: 1.2, decay: 0.004, gain: 0.35);
      v.strike(
        freq: 160,
        material: BeuiSoundMaterial.wood,
        bend: 1.25,
        decay: 0.05,
        gain: 0.5,
      );
      v.tone(freq: 180, to: 340, attack: 0.005, decay: 0.06, gain: 0.25);
    },
  );

  /// A solid mechanical latch engaging with a tumbler click and deep lock body thump.
  static final BeuiSound lock = BeuiSound(
    name: 'Lock',
    duration: 0.12,
    room: 0.14,
    build: (v) {
      v.click(freq: 3400, q: 1.8, decay: 0.004, gain: 0.45);
      v.strike(
        freq: 1950,
        material: BeuiSoundMaterial.metal,
        decay: 0.03,
        gain: 0.5,
      );
      v.strike(
        freq: 160,
        material: BeuiSoundMaterial.wood,
        bend: 1.3,
        decay: 0.06,
        gain: 0.7,
      );
    },
  );

  /// A quick airy slide, like a page passing under a hand, for moving between pages, steps or slides.
  static final BeuiSound navigate = BeuiSound(
    name: 'Navigate',
    duration: 0.1,
    vary: 0.03,
    room: 0.15,
    build: (v) {
      v.noise(
        freq: 1000,
        to: 3600,
        q: 0.7,
        attack: 0.025,
        decay: 0.06,
        gain: 0.55,
      );
      v.noise(freq: 5500, q: 1, attack: 0.02, decay: 0.04, gain: 0.04);
      v.click(freq: 2400, q: 1.2, at: 0.055, decay: 0.004, gain: 0.08);
    },
  );

  /// A small struck bell with a slow shimmer, for a new message or toast.
  static final BeuiSound notify = BeuiSound(
    name: 'Notify',
    duration: 0.55,
    room: 0.3,
    build: (v) {
      v.click(freq: 5000, q: 1.5, decay: 0.003, gain: 0.16);
      v.strike(
        freq: 1568,
        material: BeuiSoundMaterial.bell,
        bend: 1.004,
        decay: 0.48,
        gain: 0.42,
      );
      // A twin 5 Hz sharp beats against it: the shimmer of a real bell.
      v.tone(freq: 1573, decay: 0.45, gain: 0.2);
    },
  );

  /// A soft rising whoosh that lands with a light glass touch, for menus, popovers and dialogs opening.
  static final BeuiSound open = BeuiSound(
    name: 'Open',
    duration: 0.2,
    room: 0.2,
    build: (v) {
      v.noise(
        freq: 600,
        to: 2600,
        q: 1.2,
        attack: 0.035,
        decay: 0.11,
        gain: 0.75,
      );
      v.noise(
        freq: 4500,
        to: 6000,
        q: 1,
        attack: 0.03,
        decay: 0.07,
        gain: 0.05,
      );
      v.strike(
        freq: 1320,
        material: BeuiSoundMaterial.glass,
        at: 0.05,
        decay: 0.07,
        gain: 0.12,
      );
    },
  );

  /// A pure high crystalline bell ring, for mentions, badges and live activity alerts.
  static final BeuiSound ping = BeuiSound(
    name: 'Ping',
    duration: 0.35,
    room: 0.25,
    build: (v) {
      v.click(freq: 6000, q: 2, decay: 0.002, gain: 0.2);
      v.strike(
        freq: 2349,
        material: BeuiSoundMaterial.bell,
        decay: 0.3,
        gain: 0.45,
      );
      v.tone(freq: 4698, decay: 0.15, gain: 0.15);
    },
  );

  /// A rounded bubbly pop sweeping quickly upward, for chips, badges and notifications.
  static final BeuiSound pop = BeuiSound(
    name: 'Pop',
    duration: 0.06,
    vary: 0.04,
    room: 0.08,
    build: (v) {
      v.click(freq: 1800, q: 1, decay: 0.003, gain: 0.3);
      v.tone(freq: 220, to: 750, glide: 0.035, decay: 0.04, gain: 0.65);
    },
  );

  /// A physical button: a switch click that settles twice over a soft thump and a little casing ring.
  static final BeuiSound press = BeuiSound(
    name: 'Press',
    duration: 0.1,
    vary: 0.03,
    room: 0.1,
    build: (v) {
      v.click(freq: 2800, q: 1.8, decay: 0.005, gain: 0.5);
      v.click(freq: 4200, q: 2.5, at: 0.011, decay: 0.003, gain: 0.16);
      v.strike(
        freq: 150,
        material: BeuiSoundMaterial.wood,
        bend: 1.5,
        decay: 0.07,
        gain: 0.75,
      );
      v.strike(
        freq: 1250,
        material: BeuiSoundMaterial.plastic,
        decay: 0.022,
        gain: 0.14,
      );
    },
  );

  /// Two soft descending mallet notes, for incoming chat messages and replies.
  static final BeuiSound receive = BeuiSound(
    name: 'Receive',
    duration: 0.32,
    room: 0.22,
    build: (v) {
      v.click(freq: 4000, q: 1.2, decay: 0.003, gain: 0.18);
      v.strike(
        freq: 1318.5,
        material: BeuiSoundMaterial.mallet,
        decay: 0.18,
        gain: 0.45,
      );
      v.click(freq: 3500, q: 1.2, at: 0.065, decay: 0.003, gain: 0.18);
      v.strike(
        freq: 880,
        material: BeuiSoundMaterial.mallet,
        at: 0.065,
        decay: 0.24,
        gain: 0.5,
      );
    },
  );

  /// A springy upward swirl with a soft release chime, for pull-to-refresh and feed updates.
  static final BeuiSound refresh = BeuiSound(
    name: 'Refresh',
    duration: 0.28,
    room: 0.2,
    build: (v) {
      v.tone(freq: 440, to: 880, attack: 0.005, decay: 0.08, gain: 0.35);
      v.click(freq: 3600, q: 1.5, at: 0.09, decay: 0.003, gain: 0.2);
      v.strike(
        freq: 1318.5,
        material: BeuiSoundMaterial.bell,
        at: 0.09,
        decay: 0.18,
        gain: 0.45,
      );
    },
  );

  /// A soft upward glass flourish, for revealing hidden content, passwords and secret keys.
  static final BeuiSound reveal = BeuiSound(
    name: 'Reveal',
    duration: 0.22,
    room: 0.2,
    build: (v) {
      v.click(freq: 4200, q: 1.8, decay: 0.003, gain: 0.25);
      v.tone(
        freq: 587.3,
        to: 1174.6,
        glide: 0.08,
        attack: 0.01,
        decay: 0.14,
        gain: 0.45,
      );
      v.strike(
        freq: 1760,
        material: BeuiSoundMaterial.glass,
        at: 0.06,
        decay: 0.14,
        gain: 0.4,
      );
    },
  );

  /// A crisp detent, like a dial clicking into a notch, for tabs, segmented controls and menu choices.
  static final BeuiSound select = BeuiSound(
    name: 'Select',
    duration: 0.05,
    room: 0.08,
    build: (v) {
      v.click(freq: 4500, q: 2.5, decay: 0.003, gain: 0.45);
      v.strike(
        freq: 1700,
        material: BeuiSoundMaterial.metal,
        decay: 0.028,
        gain: 0.3,
      );
      v.strike(
        freq: 520,
        material: BeuiSoundMaterial.wood,
        bend: 1.15,
        decay: 0.012,
        gain: 0.25,
      );
    },
  );

  /// An upward airy whoosh with a clean release tap, for sending messages and emails.
  static final BeuiSound send = BeuiSound(
    name: 'Send',
    duration: 0.18,
    room: 0.15,
    build: (v) {
      v.noise(
        filter: BeuiNoiseFilter.bandpass,
        freq: 800,
        to: 2800,
        q: 1,
        decay: 0.12,
        gain: 0.5,
      );
      v.tone(freq: 440, to: 1200, attack: 0.01, decay: 0.1, gain: 0.35);
      v.click(freq: 3800, q: 1.5, at: 0.09, decay: 0.004, gain: 0.25);
    },
  );

  /// A rapid mechanical aperture leaf snap with metallic body ring, for camera snapshots.
  static final BeuiSound shutter = BeuiSound(
    name: 'Shutter',
    duration: 0.09,
    vary: 0.02,
    room: 0.12,
    build: (v) {
      v.click(freq: 4400, q: 2, decay: 0.003, gain: 0.55);
      v.strike(
        freq: 1850,
        material: BeuiSoundMaterial.metal,
        decay: 0.025,
        gain: 0.4,
      );
      v.click(freq: 2800, q: 1.4, at: 0.028, decay: 0.004, gain: 0.45);
      v.strike(
        freq: 950,
        material: BeuiSoundMaterial.metal,
        at: 0.028,
        decay: 0.04,
        gain: 0.45,
      );
    },
  );

  /// A sharp mechanical latch click, for magnets, grid snapping and docking into place.
  static final BeuiSound snap = BeuiSound(
    name: 'Snap',
    duration: 0.05,
    vary: 0.02,
    room: 0.08,
    build: (v) {
      v.click(freq: 4200, q: 2, decay: 0.003, gain: 0.55);
      v.strike(
        freq: 1200,
        material: BeuiSoundMaterial.plastic,
        decay: 0.025,
        gain: 0.4,
      );
      v.strike(
        freq: 320,
        material: BeuiSoundMaterial.wood,
        bend: 1.2,
        decay: 0.03,
        gain: 0.45,
      );
    },
  );

  /// A bright crystalline sparkle chime, for starring repositories and bookmarks.
  static final BeuiSound star = BeuiSound(
    name: 'Star',
    duration: 0.4,
    room: 0.28,
    build: (v) {
      v.click(freq: 5200, q: 2, decay: 0.003, gain: 0.25);
      v.strike(
        freq: 1760,
        material: BeuiSoundMaterial.bell,
        decay: 0.35,
        gain: 0.5,
      );
      v.strike(
        freq: 2637,
        material: BeuiSoundMaterial.bell,
        at: 0.03,
        decay: 0.32,
        gain: 0.4,
      );
      v.tone(freq: 3520, at: 0.03, decay: 0.2, gain: 0.2);
    },
  );

  /// Two soft mallet notes on a wooden bar, rising a fifth, for a saved or completed action.
  static final BeuiSound success = BeuiSound(
    name: 'Success',
    duration: 0.5,
    room: 0.25,
    build: (v) {
      v.click(freq: 2500, q: 1, decay: 0.004, gain: 0.18);
      v.strike(
        freq: 1047,
        material: BeuiSoundMaterial.mallet,
        decay: 0.28,
        gain: 0.5,
      );
      v.click(freq: 2500, q: 1, at: 0.085, decay: 0.004, gain: 0.18);
      v.strike(
        freq: 1568,
        material: BeuiSoundMaterial.mallet,
        at: 0.085,
        decay: 0.38,
        gain: 0.5,
      );
    },
  );

  /// An airy whoosh with subtle friction contact, for gesture swipes, carousels and page turns.
  static final BeuiSound swipe = BeuiSound(
    name: 'Swipe',
    duration: 0.12,
    vary: 0.04,
    room: 0.1,
    build: (v) {
      v.noise(
        filter: BeuiNoiseFilter.bandpass,
        freq: 1600,
        to: 600,
        q: 0.8,
        decay: 0.1,
        gain: 0.45,
      );
      v.tone(freq: 380, to: 160, attack: 0.005, decay: 0.08, gain: 0.25);
    },
  );

  /// A tactile hardware rocker switch with a double micro-click, for toggle switches.
  static final BeuiSound switchFlip = BeuiSound(
    name: 'Switch',
    duration: 0.07,
    vary: 0.03,
    room: 0.1,
    build: (v) {
      v.click(freq: 2600, q: 1.5, decay: 0.004, gain: 0.45);
      v.strike(
        freq: 720,
        material: BeuiSoundMaterial.plastic,
        decay: 0.02,
        gain: 0.35,
      );
      v.click(freq: 3800, q: 1.8, at: 0.022, decay: 0.004, gain: 0.5);
      v.strike(
        freq: 1400,
        material: BeuiSoundMaterial.plastic,
        at: 0.022,
        decay: 0.03,
        gain: 0.4,
      );
    },
  );

  /// A fingertip on glass: a crisp contact, a small glass ring and a soft knock under it.
  static final BeuiSound tap = BeuiSound(
    name: 'Tap',
    duration: 0.08,
    vary: 0.04,
    room: 0.1,
    build: (v) {
      v.click(freq: 3600, q: 1.6, decay: 0.004, gain: 0.55);
      v.strike(
        freq: 2150,
        material: BeuiSoundMaterial.glass,
        decay: 0.04,
        gain: 0.32,
      );
      v.strike(
        freq: 210,
        material: BeuiSoundMaterial.wood,
        bend: 1.25,
        decay: 0.03,
        gain: 0.45,
      );
    },
  );

  /// A tiny dry metal tick, for counters, sliders, pickers and loading steps.
  static final BeuiSound tick = BeuiSound(
    name: 'Tick',
    duration: 0.02,
    vary: 0.02,
    room: 0,
    build: (v) {
      v.click(freq: 5000, q: 3, decay: 0.0025, gain: 0.4);
      v.strike(
        freq: 3400,
        material: BeuiSoundMaterial.metal,
        decay: 0.01,
        gain: 0.32,
      );
    },
  );

  /// A dry hollow woodblock pulse, for countdown timers, metronomes and turn-counters.
  static final BeuiSound timer = BeuiSound(
    name: 'Timer',
    duration: 0.06,
    room: 0,
    build: (v) {
      v.click(freq: 3600, q: 2, decay: 0.003, gain: 0.5);
      v.strike(
        freq: 780,
        material: BeuiSoundMaterial.wood,
        bend: 1.15,
        decay: 0.03,
        gain: 0.65,
      );
    },
  );

  /// A two-stage snap rising into place, for switching something on.
  static final BeuiSound toggleOn = BeuiSound(
    name: 'Toggle on',
    duration: 0.1,
    room: 0.1,
    build: (v) {
      v.click(freq: 2000, q: 1.5, decay: 0.004, gain: 0.22);
      v.click(freq: 3800, q: 2, at: 0.024, decay: 0.005, gain: 0.5);
      v.strike(
        freq: 980,
        material: BeuiSoundMaterial.plastic,
        bend: 1.05,
        at: 0.024,
        decay: 0.045,
        gain: 0.5,
      );
      v.strike(
        freq: 190,
        material: BeuiSoundMaterial.wood,
        bend: 1.3,
        at: 0.024,
        decay: 0.03,
        gain: 0.35,
      );
    },
  );

  /// The same snap falling into place, for switching something off.
  static final BeuiSound toggleOff = BeuiSound(
    name: 'Toggle off',
    duration: 0.1,
    room: 0.1,
    build: (v) {
      v.click(freq: 3800, q: 2, decay: 0.004, gain: 0.22);
      v.click(freq: 2000, q: 1.5, at: 0.024, decay: 0.005, gain: 0.5);
      v.strike(
        freq: 640,
        material: BeuiSoundMaterial.plastic,
        bend: 1.05,
        at: 0.024,
        decay: 0.045,
        gain: 0.5,
      );
      v.strike(
        freq: 160,
        material: BeuiSoundMaterial.wood,
        bend: 1.3,
        at: 0.024,
        decay: 0.03,
        gain: 0.35,
      );
    },
  );

  /// A hollow wooden-metallic drop with a short textured rustle, for discarding an item.
  static final BeuiSound trash = BeuiSound(
    name: 'Trash',
    duration: 0.18,
    room: 0.15,
    build: (v) {
      v.click(freq: 1800, q: 1, decay: 0.006, gain: 0.35);
      v.noise(
        filter: BeuiNoiseFilter.bandpass,
        freq: 1200,
        to: 400,
        decay: 0.08,
        gain: 0.4,
      );
      v.strike(
        freq: 320,
        material: BeuiSoundMaterial.wood,
        bend: 1.3,
        decay: 0.09,
        gain: 0.6,
      );
      v.strike(
        freq: 140,
        material: BeuiSoundMaterial.metal,
        at: 0.03,
        decay: 0.06,
        gain: 0.3,
      );
    },
  );

  /// A keystroke: the key's click, its spring, and a soft thock as it bottoms out.
  static final BeuiSound type = BeuiSound(
    name: 'Type',
    duration: 0.05,
    vary: 0.08,
    room: 0.06,
    build: (v) {
      v.click(freq: 3200, q: 1.2, decay: 0.007, gain: 0.55);
      v.click(freq: 6200, q: 3, at: 0.005, decay: 0.002, gain: 0.12);
      v.strike(
        freq: 330,
        material: BeuiSoundMaterial.wood,
        bend: 1.2,
        at: 0.004,
        decay: 0.025,
        gain: 0.35,
      );
    },
  );

  /// Two quick rising metal clicks, like a mechanical tumbler releasing, for unlocking.
  static final BeuiSound unlock = BeuiSound(
    name: 'Unlock',
    duration: 0.14,
    room: 0.12,
    build: (v) {
      v.click(freq: 2200, q: 1.6, at: 0.01, decay: 0.004, gain: 0.4);
      v.strike(
        freq: 1800,
        material: BeuiSoundMaterial.metal,
        at: 0.01,
        decay: 0.025,
        gain: 0.35,
      );
      v.click(freq: 3600, q: 2, at: 0.032, decay: 0.004, gain: 0.5);
      v.strike(
        freq: 2400,
        material: BeuiSoundMaterial.metal,
        at: 0.032,
        decay: 0.035,
        gain: 0.45,
      );
    },
  );

  /// Two even taps on a small glass block, for a heads-up that needs a look.
  static final BeuiSound warning = BeuiSound(
    name: 'Warning',
    duration: 0.3,
    room: 0.18,
    build: (v) {
      for (final at in <double>[0, 0.12]) {
        v.click(freq: 2200, q: 1.4, at: at, decay: 0.004, gain: 0.22);
        v.strike(
          freq: 740,
          material: BeuiSoundMaterial.glass,
          at: at,
          decay: 0.1,
          gain: 0.45,
        );
      }
    },
  );

  /// An ultra-soft acoustic puff, for subtle hover hints, tooltips and micro-badges.
  static final BeuiSound whisper = BeuiSound(
    name: 'Whisper',
    duration: 0.08,
    vary: 0.03,
    room: 0.06,
    build: (v) {
      v.noise(
        filter: BeuiNoiseFilter.lowpass,
        freq: 1100,
        attack: 0.008,
        decay: 0.05,
        gain: 0.25,
      );
      v.strike(
        freq: 480,
        material: BeuiSoundMaterial.plastic,
        decay: 0.025,
        gain: 0.2,
      );
    },
  );

  /// Every sound, in the order of the source's folder.
  static final List<BeuiSound> values = List.unmodifiable([
    bell,
    bubble,
    burst,
    buzz,
    camera,
    check,
    chime,
    close,
    coin,
    collapse,
    connect,
    copy,
    delete,
    disconnect,
    dismiss,
    dock,
    drop,
    error,
    expand,
    heart,
    lift,
    lock,
    navigate,
    notify,
    open,
    ping,
    pop,
    press,
    receive,
    refresh,
    reveal,
    select,
    send,
    shutter,
    snap,
    star,
    success,
    swipe,
    switchFlip,
    tap,
    tick,
    timer,
    toggleOn,
    toggleOff,
    trash,
    type,
    unlock,
    warning,
    whisper,
  ]);
}
