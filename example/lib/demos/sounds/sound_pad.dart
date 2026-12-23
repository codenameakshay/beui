import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:beui/beui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

const int _bars = 32;
final Map<BeuiSound, List<double>> _peaksCache = {};

/// A sound's loudness in [_bars] slices, 0 to 1.
List<double> _measure(BeuiSound sound) => _peaksCache.putIfAbsent(sound, () {
  const rate = 22050;
  final wav = sound.render(sampleRate: rate, seed: 1);
  final samples = Int16List.sublistView(wav, 44);
  final frames = math.min(samples.length ~/ 2, (sound.duration * rate).ceil());
  final size = math.max(1, frames ~/ _bars);
  final peaks = [
    for (var bar = 0; bar < _bars; bar++)
      [
        for (var i = bar * size; i < math.min(frames, (bar + 1) * size); i++)
          samples[i * 2].abs(),
      ].fold(0, math.max),
  ];
  final top = math.max(1, peaks.reduce(math.max));
  return [for (final peak in peaks) peak / top];
});

/// One pad on the sound board.
class SoundItem {
  const SoundItem(this.slug, this.name, this.sounds, {this.keyHint});

  final String slug;
  final String name;

  /// Played in turn on each press; toggle alternates on and off.
  final List<BeuiSound> sounds;

  /// Keyboard shortcut on the board.
  final String? keyHint;
}

/// A card that plays a sound when pressed and draws its real waveform: a
/// borderless card with an inset stage and a name row.
class SoundPad extends StatefulWidget {
  const SoundPad({
    required this.item,
    this.showKey = false,
    this.showVariant = false,
    super.key,
  });

  final SoundItem item;
  final bool showKey;

  /// Adds which of several sounds the waveform shows, such as "toggle on".
  final bool showVariant;

  @override
  State<SoundPad> createState() => SoundPadState();
}

class SoundPadState extends State<SoundPad> with TickerProviderStateMixin {
  int _index = 0;
  int _pulse = 0;
  bool _hovered = false;
  bool _pressed = false;
  bool _focused = false;
  List<double>? _peaks;
  Timer? _measuring;
  // Plain clocks: the sweep is exactly as long as the sound.
  late final AnimationController _sweep;
  late final AnimationController _light;

  BeuiSound get _shown {
    final sounds = widget.item.sounds;
    return sounds[(_index + sounds.length - (_pulse > 0 ? 1 : 0)) %
        sounds.length];
  }

  @override
  void initState() {
    super.initState();
    _sweep = AnimationController(vsync: this);
    _light = AnimationController(vsync: this);
    _loadPeaks();
  }

  @override
  void dispose() {
    _measuring?.cancel();
    _sweep.dispose();
    _light.dispose();
    super.dispose();
  }

  void _loadPeaks() {
    final sound = _shown;
    _peaks = _peaksCache[sound];
    if (_peaks != null) return;
    // One pad per event, so a board full of them never blocks a frame for long.
    _measuring?.cancel();
    _measuring = Timer(Duration.zero, () {
      setState(() => _peaks = _measure(sound));
    });
  }

  /// Plays the next sound and lights the waveform.
  void play() {
    final sounds = widget.item.sounds;
    final sound = sounds[_index % sounds.length];
    beuiPlaySound(context, sound);
    setState(() {
      _index++;
      _pulse++;
      _loadPeaks();
    });
    // Short sounds still get a sweep the eye can follow.
    final seconds = math.max(0.3, sound.duration);
    Duration time(double s) => Duration(milliseconds: (s * 1000).round());
    _sweep
      ..duration = time(seconds)
      ..forward(from: 0);
    _light
      ..duration = time(seconds + 0.25)
      ..forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    final colors = BeuiColors.resolve(context);
    final reduce = MediaQuery.disableAnimationsOf(context);
    final name = widget.showVariant && widget.item.sounds.length > 1
        ? '${widget.item.name} (${_shown.name.toLowerCase()})'
        : widget.item.name;
    final bars = colors.brightness == Brightness.dark
        ? (rest: 0.35, hover: 0.55)
        : (rest: 0.25, hover: 0.45);

    return Semantics(
      button: true,
      label: 'Play $name',
      excludeSemantics: true,
      onTap: play,
      child: FocusableActionDetector(
        mouseCursor: SystemMouseCursors.click,
        onShowHoverHighlight: (value) => setState(() => _hovered = value),
        onShowFocusHighlight: (value) => setState(() => _focused = value),
        actions: {
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              play();
              return null;
            },
          ),
        },
        child: GestureDetector(
          excludeFromSemantics: true,
          onTapDown: (_) => setState(() => _pressed = true),
          onTapCancel: () => setState(() => _pressed = false),
          onTapUp: (_) => setState(() => _pressed = false),
          onTap: play,
          child: AnimatedScale(
            scale: _pressed && !reduce ? 0.98 : 1,
            duration: const Duration(milliseconds: 150),
            curve: beuiEaseOut,
            child: Container(
              foregroundDecoration: BoxDecoration(
                borderRadius: BorderRadius.circular(24),
                border: _focused
                    ? Border.all(color: colors.focusRing, width: 2)
                    : null,
              ),
              decoration: BoxDecoration(
                color: colors.card,
                borderRadius: BorderRadius.circular(24),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    margin: const EdgeInsets.fromLTRB(8, 8, 8, 0),
                    decoration: BoxDecoration(
                      color: colors.background,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Stack(
                      children: [
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 20,
                            vertical: 24,
                          ),
                          child: SizedBox(
                            height: 40,
                            width: double.infinity,
                            child: CustomPaint(
                              painter: _WavePainter(
                                peaks: _peaks,
                                rest: colors.mutedForeground.withValues(
                                  alpha: _hovered ? bars.hover : bars.rest,
                                ),
                                lit: colors.primary,
                                sweep: _sweep,
                                light: _light,
                                head: !reduce,
                              ),
                            ),
                          ),
                        ),
                        if (widget.showKey && widget.item.keyHint != null)
                          Positioned(
                            top: 8,
                            right: 8,
                            child: Container(
                              width: 20,
                              height: 20,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: colors.muted,
                                shape: BoxShape.circle,
                              ),
                              child: Text(
                                widget.item.keyHint!.toUpperCase(),
                                style: TextStyle(
                                  fontSize: 10,
                                  height: 1,
                                  fontWeight: FontWeight.w500,
                                  color: colors.mutedForeground,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 14,
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 16,
                              height: 24 / 16,
                              letterSpacing: -0.4,
                              fontWeight: FontWeight.w500,
                              color: colors.foreground,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          '${(_shown.duration * 1000).round()} ms',
                          style: TextStyle(
                            fontSize: 12,
                            height: 16 / 12,
                            color: colors.mutedForeground,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _WavePainter extends CustomPainter {
  _WavePainter({
    required this.peaks,
    required this.rest,
    required this.lit,
    required this.sweep,
    required this.light,
    required this.head,
  }) : super(repaint: Listenable.merge([sweep, light]));

  final List<double>? peaks;
  final Color rest;
  final Color lit;
  final Animation<double> sweep;
  final Animation<double> light;
  final bool head;

  @override
  void paint(Canvas canvas, Size size) {
    // 3px apart, and closer on a narrow pad so every bar still shows.
    final gap = math.min(3.0, size.width / (_bars * 2));
    final width = (size.width - gap * (_bars - 1)) / _bars;
    void bars(Color color) {
      final paint = Paint()..color = color;
      for (var i = 0; i < _bars; i++) {
        final share = math.max(0.06, peaks?[i] ?? 0);
        final height = math.max(3.0, share * size.height);
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(
              i * (width + gap),
              (size.height - height) / 2,
              width,
              height,
            ),
            Radius.circular(width / 2),
          ),
          paint,
        );
      }
    }

    bars(peaks == null ? rest.withValues(alpha: rest.a / 2) : rest);
    if (light.value > 0 && light.value < 1) {
      final fade = 1 - beuiEaseOut.transform(light.value);
      bars(lit.withValues(alpha: lit.a * fade));
    }
    if (head && sweep.value > 0 && sweep.value < 1) {
      final fade = 1 - beuiEaseOut.transform(sweep.value);
      canvas.drawRect(
        Rect.fromLTWH(sweep.value * size.width, 0, 1, size.height),
        Paint()..color = lit.withValues(alpha: lit.a * fade),
      );
    }
  }

  @override
  bool shouldRepaint(_WavePainter old) =>
      old.peaks != peaks ||
      old.rest != rest ||
      old.lit != lit ||
      old.head != head;
}

/// Every sound as a pad. Each keyed pad also plays from its key while focus
/// isn't in a text field.
class SoundBoard extends StatefulWidget {
  const SoundBoard({required this.items, super.key});

  final List<SoundItem> items;

  @override
  State<SoundBoard> createState() => _SoundBoardState();
}

class _SoundBoardState extends State<SoundBoard> {
  late final Map<String, GlobalKey<SoundPadState>> _pads = {
    for (final item in widget.items) item.slug: GlobalKey(),
  };

  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_onKey);
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_onKey);
    super.dispose();
  }

  bool _onKey(KeyEvent event) {
    final keyboard = HardwareKeyboard.instance;
    if (event is! KeyDownEvent ||
        keyboard.isMetaPressed ||
        keyboard.isControlPressed ||
        keyboard.isAltPressed ||
        FocusManager.instance.primaryFocus?.context?.widget is EditableText ||
        FocusManager.instance.primaryFocus?.context
                ?.findAncestorWidgetOfExactType<EditableText>() !=
            null) {
      return false;
    }
    final label = event.logicalKey.keyLabel.toLowerCase();
    for (final item in widget.items) {
      if (item.keyHint == label) {
        _pads[item.slug]?.currentState?.play();
        return true;
      }
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      child: LayoutBuilder(
        builder: (context, constraints) {
          // Columns follow the board's own width.
          final width = constraints.maxWidth;
          final columns = width >= 768 ? 4 : (width >= 576 ? 3 : 2);
          const gap = 12.0;
          return Wrap(
            spacing: gap,
            runSpacing: gap,
            children: [
              for (final item in widget.items)
                SizedBox(
                  width: ((width - gap * (columns - 1)) / columns)
                      .floorToDouble(),
                  child: SoundPad(
                    key: _pads[item.slug],
                    item: item,
                    showKey: width >= 576,
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

/// One sound on its own page: a single large pad.
Widget soundPadDemo(SoundItem item) => Center(
  heightFactor: 1,
  child: ConstrainedBox(
    constraints: const BoxConstraints(maxWidth: 384),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: SoundPad(item: item, showVariant: true),
    ),
  ),
);
