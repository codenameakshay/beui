import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../locale/beui_locale.dart';
import '../../sound/sound_provider.dart';
import '../../sound/sounds.dart';
import '../../theme/beui_colors.dart';
import '../../tokens/icons.dart';
import '../../tokens/motion.dart';
import '../_announcer.dart';
import '../_engine.dart';
import '../text_morph.dart';
import '_micro_button.dart';

/// English strings for [BeuiCopyButton]. Override per instance with `labels`, or
/// app-wide with `BeuiLocaleProvider` under the `CopyButton` namespace.
const beuiCopyButtonMessages = <String, String>{
  'copy': 'Copy',
  'copied': 'Copied',
};

/// The check's stroke draws a beat after the icon starts to appear.
const _checkDraw = CurvedMotion(Duration(milliseconds: 280), beuiEaseOut);

/// Copies text and confirms it: the button tints, the copy icon blurs away as
/// a check scales in and draws its stroke, and with a label the word rolls to
/// Copied. It settles back after [timeout].
///
/// [value] is the text, or a function that returns it at click time.
class BeuiCopyButton extends StatefulWidget {
  /// Creates a copy button. [value] is a `String` or a `String Function()`.
  const BeuiCopyButton({
    required this.value,
    this.onCopy,
    this.timeout = const Duration(milliseconds: 1600),
    this.showLabel = false,
    this.labels,
    this.sound = false,
    this.disabled = false,
    super.key,
  }) : assert(
         value is String || value is String Function(),
         'value must be a String or a String Function()',
       );

  /// Text to copy, or a function that returns it at click time.
  final Object value;

  /// Called with the copied text once it has reached the clipboard.
  final ValueChanged<String>? onCopy;

  /// How long the copied state holds.
  final Duration timeout;

  /// Shows "Copy" or "Copied" next to the icon.
  final bool showLabel;

  /// Overrides for built-in strings, keyed as in `CopyButton`.
  final Map<String, String>? labels;

  /// Plays two quick ticks once the text is copied. Off by default.
  final bool sound;

  /// Blocks input and dims the button. Default: false.
  final bool disabled;

  @override
  State<BeuiCopyButton> createState() => _BeuiCopyButtonState();
}

class _BeuiCopyButtonState extends State<BeuiCopyButton> {
  bool _copied = false;
  Timer? _timer;

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _onPressed() {
    _copy();
  }

  Future<void> _copy() async {
    final value = widget.value;
    final text = value is String ? value : (value as String Function())();
    try {
      await Clipboard.setData(ClipboardData(text: text));
    } catch (_) {
      // Nothing reached the clipboard, so nothing is confirmed.
      return;
    }
    if (!mounted) return;
    beuiPlaySound(context, BeuiSounds.copy, enabled: widget.sound);
    setState(() => _copied = true);
    widget.onCopy?.call(text);
    _timer?.cancel();
    _timer = Timer(widget.timeout, () {
      if (mounted) setState(() => _copied = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = BeuiTranslator.of(
      context,
      'CopyButton',
      beuiCopyButtonMessages,
      widget.labels,
    );
    final reduce = MediaQuery.disableAnimationsOf(context);
    final colors = BeuiColors.resolve(context);
    final copied = _copied;
    final ink = copied ? colors.primary : colors.mutedForeground;
    final inherited = DefaultTextStyle.of(context).style;

    final icon = SizedBox.square(
      dimension: 16,
      child: MicroSwitch(
        id: copied,
        face: (progress) {
          final swapped = copied
              ? MicroTween(
                  from: 0,
                  target: 1,
                  animateOnMount: true,
                  delay: const Duration(milliseconds: 60),
                  motion: _checkDraw,
                  reduce: reduce,
                  builder: (context, draw) => MicroGlyph(
                    paths: [microCheck],
                    strokeColor: ink,
                    strokeWidth: 2.5,
                    progress: [draw],
                  ),
                )
              : Icon(LucideIcons.copy, size: 16, color: ink);
          return _iconSwap(progress, reduce, swapped);
        },
      ),
    );

    final pill = AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      curve: Curves.ease,
      height: 32,
      // No alignment: it would stretch to a loose parent's full width.
      padding: const EdgeInsets.symmetric(horizontal: 8),
      decoration: BoxDecoration(
        color: copied
            ? colors.primary.withValues(alpha: 0.1)
            : (_hovered ? colors.muted.withValues(alpha: 0.6) : null),
        border: Border.all(
          color: copied ? colors.primary.withValues(alpha: 0.3) : colors.border,
        ),
        borderRadius: BorderRadius.circular(999),
      ),
      child: AnimatedDefaultTextStyle(
        duration: const Duration(milliseconds: 200),
        curve: Curves.ease,
        style: inherited.copyWith(
          fontSize: 14,
          fontWeight: FontWeight.w500,
          color: copied ? colors.primary : (_hovered ? colors.foreground : ink),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            icon,
            if (widget.showLabel)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: BeuiTextMorph(copied ? t('copied') : t('copy')),
              ),
          ],
        ),
      ),
    );

    return Stack(
      clipBehavior: Clip.none,
      children: [
        MicroPressable(
          // Icon-only, the name stays "Copy" and the change is announced by the
          // live region below. With a label, the visible word is the name.
          label: widget.showLabel && copied ? t('copied') : t('copy'),
          enabled: !widget.disabled,
          borderRadius: BorderRadius.circular(999),
          pressScale: 0.95,
          onHoverChanged: (value) => setState(() => _hovered = value),
          onActivate: _onPressed,
          child: pill,
        ),
        // Outside the button, so the announcement never joins its name.
        Positioned(
          left: 0,
          top: 0,
          width: 0,
          height: 0,
          child: BeuiAnnouncer(copied ? t('copied') : ''),
        ),
      ],
    );
  }

  bool _hovered = false;
}

/// The icon swap: in from a little smaller and blurred, out the same way, so
/// the change reads as one gesture in both directions.
Widget _iconSwap(double progress, bool reduce, Widget child) {
  final p = progress.clamp(0.0, 1.0);
  final scale = reduce ? 1.0 : 0.5 + 0.5 * p;
  // Always wrapped, with a zero blur once settled: a wrapper that comes and
  // goes would remount the icon, and with it any check that is drawing.
  final swapped = ImageFiltered(
    imageFilter: microBlur(reduce ? 0 : 4 * (1 - p)),
    child: Transform.scale(scale: scale, child: child),
  );
  return Opacity(
    opacity: p,
    child: Center(child: swapped),
  );
}
