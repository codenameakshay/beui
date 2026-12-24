import 'package:flutter/widgets.dart';

import '../../locale/beui_locale.dart';
import '../../sound/sound_provider.dart';
import '../../sound/sounds.dart';
import '../../theme/beui_colors.dart';
import '../../tokens/motion.dart';
import '../_engine.dart';
import '../text_morph.dart';
import '_micro_button.dart';

/// English strings for [BeuiBookmarkButton]. Override per instance with `labels`, or
/// app-wide with `BeuiLocaleProvider` under the `BookmarkButton` namespace.
const beuiBookmarkButtonMessages = <String, String>{
  'save': 'Save',
  'saved': 'Saved',
  'saveName': 'Save {name}',
};

/// The ribbon falls into the outline on a light spring, a physical drop rather
/// than a fade. It lifts back out on an accelerating curve.
const _dropMotion = SpringMotion(
  SpringDescription(mass: 0.7, stiffness: 520, damping: 26),
);
const _liftMotion = CurvedMotion(Duration(milliseconds: 200), beuiEaseIn);
const _checkDraw = CurvedMotion(Duration(milliseconds: 220), beuiEaseOut);
const _checkUndraw = CurvedMotion(Duration(milliseconds: 100), beuiEaseOut);

/// A save toggle. Saving drops a filled ribbon into the bookmark from above;
/// it lands on a little spring and a check cuts into it while the label rolls
/// to Saved. Unsaving lifts the ribbon back out the top.
class BeuiBookmarkButton extends StatefulWidget {
  /// Creates a save toggle.
  const BeuiBookmarkButton({
    this.saved,
    this.defaultSaved = false,
    this.onSavedChange,
    this.showLabel = true,
    this.name,
    this.labels,
    this.sound = false,
    this.disabled = false,
    super.key,
  });

  /// Whether the item is saved. Null when uncontrolled.
  final bool? saved;

  /// Whether it starts saved when uncontrolled. Default: false.
  final bool defaultSaved;

  /// Called with the new state when the button is pressed.
  final ValueChanged<bool>? onSavedChange;

  /// Shows "Save" or "Saved" next to the icon. Icon only when false.
  final bool showLabel;

  /// What is being saved, for the accessible name ("Save {name}").
  final String? name;

  /// Overrides for built-in strings, keyed as in `BookmarkButton`.
  final Map<String, String>? labels;

  /// Plays a soft drop on save and a tap on unsave. Off by default.
  final bool sound;

  /// Blocks input and dims the button. Default: false.
  final bool disabled;

  @override
  State<BeuiBookmarkButton> createState() => _BeuiBookmarkButtonState();
}

class _BeuiBookmarkButtonState extends State<BeuiBookmarkButton> {
  late bool _internal = widget.defaultSaved;
  bool _hovered = false;

  bool get _saved => widget.saved ?? _internal;

  void _toggle() {
    final next = !_saved;
    if (next) {
      beuiPlaySound(context, BeuiSounds.drop, enabled: widget.sound);
    } else {
      beuiPlaySound(
        context,
        BeuiSounds.tap,
        enabled: widget.sound,
        pitch: 0.85,
      );
    }
    if (widget.saved == null) setState(() => _internal = next);
    widget.onSavedChange?.call(next);
  }

  @override
  Widget build(BuildContext context) {
    final t = BeuiTranslator.of(
      context,
      'BookmarkButton',
      beuiBookmarkButtonMessages,
      widget.labels,
    );
    final reduce = MediaQuery.disableAnimationsOf(context);
    final colors = BeuiColors.resolve(context);
    final saved = _saved;
    final name = widget.name;
    final ink = saved
        ? colors.primary
        : (_hovered ? colors.foreground : colors.mutedForeground);
    final inherited = DefaultTextStyle.of(context).style;

    // The ribbon is 24 units tall and clipped to its box, so a drop starts
    // hidden above the icon. Under reduced motion it only fades.
    final ribbon = MicroTween(
      target: saved ? 1 : 0,
      motion: reduce ? microFade : (saved ? _dropMotion : _liftMotion),
      builder: (context, value) {
        final offset = reduce ? 0.0 : (value - 1) * 16;
        final opacity = reduce ? value.clamp(0.0, 1.0) : 1.0;
        return SizedBox.square(
          dimension: 16,
          child: ClipRect(
            child: Stack(
              children: [
                // The outline, then the ribbon that drops into it.
                MicroGlyph(
                  paths: [microRibbon],
                  strokeColor: ink,
                  strokeWidth: 2,
                ),
                Transform.translate(
                  offset: Offset(0, offset),
                  child: Opacity(
                    opacity: opacity,
                    child: Stack(
                      children: [
                        MicroGlyph(
                          paths: [microRibbon],
                          fillColor: ink,
                          strokeColor: ink,
                          strokeWidth: 2,
                        ),
                        MicroTween(
                          target: saved ? 1 : 0,
                          delay: saved && !reduce
                              ? const Duration(milliseconds: 160)
                              : Duration.zero,
                          motion: saved ? _checkDraw : _checkUndraw,
                          reduce: reduce,
                          builder: (context, draw) => MicroGlyph(
                            paths: [microBookmarkCheck],
                            strokeColor: colors.background,
                            strokeWidth: 2,
                            progress: [draw],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );

    return MicroPressable(
      label: name == null ? t('save') : t('saveName', {'name': name}),
      toggled: saved,
      enabled: !widget.disabled,
      borderRadius: BorderRadius.circular(999),
      onHoverChanged: (value) => setState(() => _hovered = value),
      onActivate: _toggle,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        curve: Curves.ease,
        height: 32,
        // No alignment: an aligned container takes the full width of a loose
        // parent. Height is tight, so the row centres itself vertically.
        padding: const EdgeInsets.symmetric(horizontal: 8),
        decoration: BoxDecoration(
          color: saved
              ? colors.primary.withValues(alpha: 0.1)
              : (_hovered ? colors.muted.withValues(alpha: 0.6) : null),
          border: Border.all(
            color: saved
                ? colors.primary.withValues(alpha: 0.3)
                : colors.border,
          ),
          borderRadius: BorderRadius.circular(999),
        ),
        child: AnimatedDefaultTextStyle(
          duration: const Duration(milliseconds: 200),
          curve: Curves.ease,
          style: inherited.copyWith(
            fontSize: 14,
            fontWeight: FontWeight.w500,
            color: ink,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              ribbon,
              if (widget.showLabel)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: BeuiTextMorph(saved ? t('saved') : t('save')),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
