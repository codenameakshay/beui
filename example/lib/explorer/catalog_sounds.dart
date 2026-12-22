// Sounds family catalog, in https://beui.dev/sounds sidebar order.
import 'package:beui/beui.dart';

import '../demos/sounds/sound_pad.dart';
import 'catalog.dart';

/// Every pad on the sound board, with the site's keyboard shortcuts.
final List<SoundItem> kSoundItems = [
  SoundItem('tap-sound', 'Tap', [BeuiSounds.tap], keyHint: '1'),
  SoundItem('press-sound', 'Press', [BeuiSounds.press], keyHint: '2'),
  SoundItem('type-sound', 'Type', [BeuiSounds.type], keyHint: '3'),
  SoundItem('select-sound', 'Select', [BeuiSounds.select], keyHint: '4'),
  SoundItem('toggle-sound', 'Toggle', [
    BeuiSounds.toggleOn,
    BeuiSounds.toggleOff,
  ], keyHint: '5'),
  SoundItem('open-sound', 'Open', [BeuiSounds.open], keyHint: '6'),
  SoundItem('close-sound', 'Close', [BeuiSounds.close], keyHint: '7'),
  SoundItem('navigate-sound', 'Navigate', [BeuiSounds.navigate], keyHint: '8'),
  SoundItem('success-sound', 'Success', [BeuiSounds.success], keyHint: '9'),
  SoundItem('error-sound', 'Error', [BeuiSounds.error], keyHint: '0'),
  SoundItem('warning-sound', 'Warning', [BeuiSounds.warning], keyHint: 'q'),
  SoundItem('notify-sound', 'Notify', [BeuiSounds.notify], keyHint: 'w'),
  SoundItem('copy-sound', 'Copy', [BeuiSounds.copy], keyHint: 'e'),
  SoundItem('delete-sound', 'Delete', [BeuiSounds.delete], keyHint: 'r'),
  SoundItem('drop-sound', 'Drop', [BeuiSounds.drop], keyHint: 't'),
  SoundItem('tick-sound', 'Tick', [BeuiSounds.tick], keyHint: 'y'),
  SoundItem('shutter-sound', 'Shutter', [BeuiSounds.shutter], keyHint: 'u'),
  SoundItem('bell-sound', 'Bell', [BeuiSounds.bell], keyHint: 'i'),
  SoundItem('switch-sound', 'Switch', [BeuiSounds.switchFlip], keyHint: 'o'),
  SoundItem('burst-sound', 'Burst', [BeuiSounds.burst], keyHint: 'p'),
  SoundItem('camera-sound', 'Camera', [BeuiSounds.camera], keyHint: 'a'),
  SoundItem('lock-sound', 'Lock', [BeuiSounds.lock], keyHint: 's'),
  SoundItem('unlock-sound', 'Unlock', [BeuiSounds.unlock], keyHint: 'd'),
  SoundItem('coin-sound', 'Coin', [BeuiSounds.coin], keyHint: 'f'),
  SoundItem('chime-sound', 'Chime', [BeuiSounds.chime], keyHint: 'g'),
  SoundItem('pop-sound', 'Pop', [BeuiSounds.pop], keyHint: 'h'),
  SoundItem('trash-sound', 'Trash', [BeuiSounds.trash], keyHint: 'j'),
  SoundItem('heart-sound', 'Heart', [BeuiSounds.heart], keyHint: 'k'),
  SoundItem('buzz-sound', 'Buzz', [BeuiSounds.buzz], keyHint: 'l'),
  SoundItem('swipe-sound', 'Swipe', [BeuiSounds.swipe], keyHint: 'z'),
  SoundItem('refresh-sound', 'Refresh', [BeuiSounds.refresh], keyHint: 'x'),
  SoundItem('snap-sound', 'Snap', [BeuiSounds.snap], keyHint: 'c'),
  SoundItem('bubble-sound', 'Bubble', [BeuiSounds.bubble], keyHint: 'v'),
  SoundItem('expand-sound', 'Expand', [BeuiSounds.expand], keyHint: 'b'),
  SoundItem('collapse-sound', 'Collapse', [BeuiSounds.collapse], keyHint: 'n'),
  SoundItem('ping-sound', 'Ping', [BeuiSounds.ping], keyHint: 'm'),
  SoundItem('check-sound', 'Check', [BeuiSounds.check]),
  SoundItem('send-sound', 'Send', [BeuiSounds.send]),
  SoundItem('receive-sound', 'Receive', [BeuiSounds.receive]),
  SoundItem('star-sound', 'Star', [BeuiSounds.star]),
  SoundItem('lift-sound', 'Lift', [BeuiSounds.lift]),
  SoundItem('dock-sound', 'Dock', [BeuiSounds.dock]),
  SoundItem('connect-sound', 'Connect', [BeuiSounds.connect]),
  SoundItem('disconnect-sound', 'Disconnect', [BeuiSounds.disconnect]),
  SoundItem('dismiss-sound', 'Dismiss', [BeuiSounds.dismiss]),
  SoundItem('reveal-sound', 'Reveal', [BeuiSounds.reveal]),
  SoundItem('timer-sound', 'Timer', [BeuiSounds.timer]),
  SoundItem('whisper-sound', 'Whisper', [BeuiSounds.whisper]),
];

final Map<String, SoundItem> _bySlug = {
  for (final item in kSoundItems) item.slug: item,
};

ExploreEntry _sound(String slug, String title, String blurb) => ExploreEntry(
  title: title,
  slug: slug,
  section: ExploreSection.sounds,
  blurb: blurb,
  builder: (_) => soundPadDemo(_bySlug[slug]!),
  sourceFile: 'example/lib/demos/sounds/sound_pad.dart',
);

/// Sounds explorer entries: the whole kit, then one page per sound.
final List<ExploreEntry> kSounds = [
  ExploreEntry(
    title: 'Sound Kit',
    slug: 'sound-kit',
    section: ExploreSection.sounds,
    isNew: true,
    blurb:
        'Every beUI sound on one board, with BeuiSoundProvider for app-wide volume and mute.',
    builder: (_) => SoundBoard(items: kSoundItems),
    sourceFile: 'example/lib/demos/sounds/sound_pad.dart',
  ),
  _sound(
    'tap-sound',
    'Tap Sound',
    'A fingertip on glass: a crisp contact, a small glass ring and a soft knock, for taps and plain clicks.',
  ),
  _sound(
    'press-sound',
    'Press Sound',
    'A physical button: a switch click over a soft thump and a little casing ring, for buttons.',
  ),
  _sound(
    'type-sound',
    'Type Sound',
    'A keystroke with a click, a spring and a soft thock, at a little random pitch, for text fields, search and chat inputs.',
  ),
  _sound(
    'select-sound',
    'Select Sound',
    'A crisp detent, like a dial clicking into a notch, for tabs, segmented controls and menu choices.',
  ),
  _sound(
    'toggle-sound',
    'Toggle Sound',
    'A two-stage snap like a real switch, rising for on and falling for off, for switches and checkboxes.',
  ),
  _sound(
    'open-sound',
    'Open Sound',
    'A soft rising whoosh that lands with a light glass touch, for menus, popovers and dialogs opening.',
  ),
  _sound(
    'close-sound',
    'Close Sound',
    'A falling whoosh a little quicker than open, settling with a soft tap, for things closing.',
  ),
  _sound(
    'navigate-sound',
    'Navigate Sound',
    'A quick airy slide, like a page passing under a hand, for moving between pages, steps or slides.',
  ),
  _sound(
    'success-sound',
    'Success Sound',
    'Two soft mallet notes on a wooden bar, rising a fifth, for a saved or completed action.',
  ),
  _sound(
    'error-sound',
    'Error Sound',
    'Two dull wooden knocks falling, each with a soft beat, for a failed action.',
  ),
  _sound(
    'warning-sound',
    'Warning Sound',
    'Two even taps on a small glass block, for a heads-up that needs a look.',
  ),
  _sound(
    'notify-sound',
    'Notify Sound',
    'A single small struck bell with a slow shimmer, for a new message or toast.',
  ),
  _sound(
    'copy-sound',
    'Copy Sound',
    'Two quick rising glass ticks, for copying to the clipboard.',
  ),
  _sound(
    'delete-sound',
    'Delete Sound',
    'A short paper crumple that drops away, for removing or trashing an item.',
  ),
  _sound(
    'drop-sound',
    'Drop Sound',
    'A soft thud with a small bounce, for dropping a dragged item into place.',
  ),
  _sound(
    'tick-sound',
    'Tick Sound',
    'A tiny dry metal tick, for counters, sliders, pickers and loading steps.',
  ),
  _sound(
    'bell-sound',
    'Bell Sound',
    'A resonant brass bell chime with rich natural partials, for alarms, timers and reminders.',
  ),
  _sound(
    'bubble-sound',
    'Bubble Sound',
    'A rounded liquid droplet pop, for incoming chat bubbles, reactions and comments.',
  ),
  _sound(
    'burst-sound',
    'Burst Sound',
    'A celebratory triple-pop sparkle, for rewards, confetti celebrations and level-ups.',
  ),
  _sound(
    'buzz-sound',
    'Buzz Sound',
    'A short low haptic buzz, for rejected input, validation errors or boundary collisions.',
  ),
  _sound(
    'camera-sound',
    'Camera Sound',
    'A two-stroke mechanical shutter click: an initial mirror-flip click and a second curtain strike.',
  ),
  _sound(
    'check-sound',
    'Check Sound',
    'A crisp tactile stroke and warm upward acoustic knock, for checking off a task.',
  ),
  _sound(
    'chime-sound',
    'Chime Sound',
    'A three-note ascending arpeggio on tuned bells, for milestones and completions.',
  ),
  _sound(
    'coin-sound',
    'Coin Sound',
    'A bright metallic coin chime with a high contact ping and long ringing overtone.',
  ),
  _sound(
    'collapse-sound',
    'Collapse Sound',
    'An inward folding tone settling into a soft tap, for collapsing panels and closing drawers.',
  ),
  _sound(
    'connect-sound',
    'Connect Sound',
    'A positive two-step connection chord, for connecting integrations, wallets and devices.',
  ),
  _sound(
    'disconnect-sound',
    'Disconnect Sound',
    'A gentle downward release pop, for unlinking accounts or disconnecting devices.',
  ),
  _sound(
    'dismiss-sound',
    'Dismiss Sound',
    'A quick airy flick that drops away, for dismissing toasts and notifications.',
  ),
  _sound(
    'dock-sound',
    'Dock Sound',
    'A cushioned magnetic dock thump, for pinning side panels and minimizing windows.',
  ),
  _sound(
    'expand-sound',
    'Expand Sound',
    'A gentle blooming whoosh opening outward, for expanding accordions, cards and sheets.',
  ),
  _sound(
    'heart-sound',
    'Heart Sound',
    'A warm two-beat acoustic pulse, for likes, favorites and bookmark interactions.',
  ),
  _sound(
    'lift-sound',
    'Lift Sound',
    'A soft lift click with rising resonance, for picking up or starting to drag an item.',
  ),
  _sound(
    'lock-sound',
    'Lock Sound',
    'A solid mechanical latch engaging with a tumbler click and deep lock body thump.',
  ),
  _sound(
    'ping-sound',
    'Ping Sound',
    'A pure high crystalline bell ring, for mentions, badges and live activity alerts.',
  ),
  _sound(
    'pop-sound',
    'Pop Sound',
    'A rounded bubbly pop sweeping quickly upward, for chips, badges and notifications.',
  ),
  _sound(
    'receive-sound',
    'Receive Sound',
    'Two soft descending mallet notes, for incoming chat messages and replies.',
  ),
  _sound(
    'refresh-sound',
    'Refresh Sound',
    'A springy upward swirl with a soft release chime, for pull-to-refresh and feed updates.',
  ),
  _sound(
    'reveal-sound',
    'Reveal Sound',
    'A soft upward glass flourish, for revealing hidden content, passwords and secret keys.',
  ),
  _sound(
    'send-sound',
    'Send Sound',
    'An upward airy whoosh with a clean release tap, for sending messages and emails.',
  ),
  _sound(
    'shutter-sound',
    'Shutter Sound',
    'A rapid mechanical aperture leaf snap with metallic body ring, for camera snapshots.',
  ),
  _sound(
    'snap-sound',
    'Snap Sound',
    'A sharp mechanical latch click, for magnets, grid snapping and docking into place.',
  ),
  _sound(
    'star-sound',
    'Star Sound',
    'A bright crystalline sparkle chime, for starring repositories and bookmarks.',
  ),
  _sound(
    'swipe-sound',
    'Swipe Sound',
    'An airy whoosh with subtle friction contact, for gesture swipes, carousels and page turns.',
  ),
  _sound(
    'switch-sound',
    'Switch Sound',
    'A tactile hardware rocker switch with a double micro-click, for toggle switches.',
  ),
  _sound(
    'timer-sound',
    'Timer Sound',
    'A dry hollow woodblock pulse, for countdown timers, metronomes and turn-counters.',
  ),
  _sound(
    'trash-sound',
    'Trash Sound',
    'A hollow wooden-metallic drop with a short textured rustle, for discarding an item.',
  ),
  _sound(
    'unlock-sound',
    'Unlock Sound',
    'Two quick rising metal clicks, like a mechanical tumbler releasing, for unlocking.',
  ),
  _sound(
    'whisper-sound',
    'Whisper Sound',
    'An ultra-soft acoustic puff, for subtle hover hints, tooltips and micro-badges.',
  ),
];
