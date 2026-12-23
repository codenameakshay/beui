import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../locale/beui_locale.dart';
import '../../overlay/beui_overlay.dart';
import '../../theme/beui_colors.dart';
import '../../tokens/icons.dart';
import '../../tokens/motion.dart';
import '../_anchored_panel.dart';
import '../_engine.dart';
import '../_input_modality.dart';
import '../_press_target.dart';
import '../checkbox.dart';
import '../micro/_micro_button.dart';
import '../tooltip.dart';
import 'icon_button.dart';
import 'types.dart';

/// The menu's shadow: the source's `MorphPopover` drop-shadow,
/// `drop-shadow(0 10px 18px rgba(0,0,0,0.14))`. A CSS drop-shadow blur is a
/// standard deviation (sigma 18); Flutter's `blurRadius` is (sigma - 0.5) / 0.57735.
const List<BoxShadow> _menuShadow = [
  BoxShadow(color: Color(0x24000000), offset: Offset(0, 10), blurRadius: 30.31),
];

/// Copy this day's hours to other days — the Flutter port of the scheduler's
/// `copy-menu.tsx`.
///
/// The source uses the library `MorphPopover`; this anchors an equivalent
/// day-picker panel on the shared [BeuiOverlay] (root overlay, Esc /
/// tap-outside dismiss), which opens upward where there is no room below. The
/// trigger is a
/// [SchedulerIconButton] whose glyph swaps Copy → Check for 1200ms after an
/// apply (source `setTimeout(…, 1200)`); the swap scales `0.5 → 1` with a fade.
/// The panel springs open on `SPRING_PANEL` ([beuiSpringPanel]) with a day
/// checklist plus "Every day" / "Apply" actions. Each day and each action is a
/// [BeuiPressTarget], so Tab reaches it and Enter or Space chooses it.
///
/// Reduced motion drops the glyph-swap scale and the panel scale/offset (opacity
/// only).
///
/// Internal to the scheduler — not part of the public surface.
class CopyMenu extends StatefulWidget {
  /// Creates a copy menu for [from] (excluded from the target list).
  const CopyMenu({
    required this.from,
    required this.names,
    required this.t,
    required this.onApply,
    super.key,
  });

  /// The source day — its row's day, excluded from the picker.
  final BeuiDayKey from;

  /// Weekday names, Monday first, in the app's language.
  final List<String> names;

  /// The scheduler's resolved strings.
  final BeuiTranslator t;

  /// Applies this day's hours to [targets].
  final ValueChanged<List<BeuiDayKey>> onApply;

  @override
  State<CopyMenu> createState() => _CopyMenuState();
}

class _CopyMenuState extends State<CopyMenu> {
  bool _open = false;
  bool _copied = false;
  final Set<BeuiDayKey> _picked = <BeuiDayKey>{};
  Timer? _copiedTimer;
  final GlobalKey _triggerKey = GlobalKey();
  final _panelFocus = FocusScopeNode();
  final _triggerFocus = FocusNode(debugLabel: 'copy menu trigger');

  List<BeuiDayKey> get _others =>
      BeuiDayKey.values.where((d) => d != widget.from).toList();

  @override
  void dispose() {
    _copiedTimer?.cancel();
    _panelFocus.dispose();
    _triggerFocus.dispose();
    super.dispose();
  }

  /// Set when the keyboard opens the menu, so focus moves into it once it is
  /// built. A pointer leaves focus where it was, as in the source.
  bool _focusOnOpen = false;

  void _openMenu() {
    if (_open) return;
    _focusOnOpen = BeuiInputModality.keyboard.value;
    setState(() => _open = true);
  }

  /// Closes the menu. Focus inside it goes back to the trigger.
  void _close() {
    if (!_open) return;
    final inside = _panelFocus.hasFocus;
    setState(() => _open = false);
    if (!inside) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !_open) _triggerFocus.requestFocus();
    });
  }

  KeyEventResult _onPanelKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent ||
        event.logicalKey != LogicalKeyboardKey.escape) {
      return KeyEventResult.ignored;
    }
    _close();
    return KeyEventResult.handled;
  }

  void _toggle(BeuiDayKey k) {
    setState(() {
      if (!_picked.add(k)) _picked.remove(k);
    });
  }

  void _apply(List<BeuiDayKey> targets) {
    if (targets.isEmpty) return;
    _close();
    widget.onApply(targets);
    if (!mounted) return;
    // Restart the 1200ms "copied" glyph: a second apply inside the window
    // extends it rather than being cut short by the first timer.
    _copiedTimer?.cancel();
    setState(() {
      _picked.clear();
      _copied = true;
    });
    _copiedTimer = Timer(const Duration(milliseconds: 1200), () {
      if (mounted) setState(() => _copied = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = BeuiColors.resolve(context);
    final reduce = MediaQuery.disableAnimationsOf(context);
    final t = widget.t;
    final fromName = widget.names[widget.from.index];

    return BeuiOverlay(
      open: _open,
      onDismiss: _close,
      trapFocus: false,
      barrierColor: const Color(0x00000000),
      enterDuration: const Duration(milliseconds: 220),
      exitDuration: const Duration(milliseconds: 140),
      overlayBuilder: (context, animation, link) =>
          _buildPanel(context, animation, link, colors, reduce),
      child: BeuiTooltip(
        key: _triggerKey,
        content: Text(t('copyTimes')),
        // The hint would lie over the menu it names.
        disabled: _open,
        child: SchedulerIconButton(
          label: t('copyDay', {'day': fromName}),
          expanded: _open,
          focusNode: _triggerFocus,
          onPressed: _open ? _close : _openMenu,
          // Source: both glyphs scale between 0.5 and 1 on SPRING_PRESS.
          icon: MicroSwitch(
            id: _copied,
            enter: reduce ? _swapFade : beuiSpringPress,
            exit: reduce ? _swapFade : beuiSpringPress,
            face: _copied ? _doneFace(reduce, colors) : _copyFace(reduce),
          ),
        ),
      ),
    );
  }

  static const _swapFade = CurvedMotion(
    Duration(milliseconds: 120),
    Curves.easeInOut,
  );

  static Widget _glyph(double p, bool reduce, Widget icon) => Opacity(
    opacity: p.clamp(0.0, 1.0),
    child: Transform.scale(scale: reduce ? 1 : 0.5 + 0.5 * p, child: icon),
  );

  Widget Function(double) _doneFace(bool reduce, BeuiColors colors) =>
      (p) =>
          _glyph(p, reduce, Icon(LucideIcons.check, color: colors.foreground));

  Widget Function(double) _copyFace(bool reduce) =>
      (p) => _glyph(p, reduce, const Icon(LucideIcons.copy));

  /// `w-52` (208px), grown with the text scale so the labels and the footer
  /// still fit on a line, and kept within the screen.
  static double _panelWidth(BuildContext context) {
    const base = 208.0;
    final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
    final screen = MediaQuery.sizeOf(context).width - 32;
    return math.max(base, math.min(base * scale, screen));
  }

  Widget _buildPanel(
    BuildContext context,
    Animation<double> animation,
    LayerLink link,
    BeuiColors colors,
    bool reduce,
  ) {
    final t = widget.t;
    final others = _others;
    if (_focusOnOpen) {
      _focusOnOpen = false;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !_open) return;
        _panelFocus.traversalDescendants.firstOrNull?.requestFocus();
      });
    }

    final panel = Material(
      type: MaterialType.transparency,
      child: Container(
        width: _panelWidth(context),
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: colors.popover,
          border: Border.all(color: colors.border),
          borderRadius: BorderRadius.circular(12),
          boxShadow: _menuShadow,
        ),
        child: SingleChildScrollView(
          physics: const ClampingScrollPhysics(),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                child: Text(
                  t('copyTo'),
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: colors.mutedForeground,
                  ),
                ),
              ),
              for (final d in others)
                _DayCheck(
                  label: widget.names[d.index],
                  checked: _picked.contains(d),
                  colors: colors,
                  onToggle: () => _toggle(d),
                ),
              const SizedBox(height: 4),
              Container(
                margin: const EdgeInsets.only(top: 8),
                padding: const EdgeInsets.only(top: 8),
                decoration: BoxDecoration(
                  border: Border(top: BorderSide(color: colors.border)),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: _FooterButton(
                        label: t('everyDay'),
                        colors: colors,
                        onTap: () => _apply(others),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _FooterButton(
                        label: t('apply'),
                        colors: colors,
                        primary: true,
                        enabled: _picked.isNotEmpty,
                        onTap: () => _apply(_picked.toList()),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );

    return BeuiAnchoredPanel(
      anchorKey: _triggerKey,
      right: Directionality.of(context) == TextDirection.ltr,
      gap: 6,
      builder: (context, spot) => AnimatedBuilder(
        animation: animation,
        child: Focus(
          onKeyEvent: _onPanelKey,
          child: FocusScope(node: _panelFocus, autofocus: true, child: panel),
        ),
        builder: (context, child) {
          final progress = animation.value.clamp(0.0, 1.0);
          if (reduce) return Opacity(opacity: progress, child: child);
          return Opacity(
            opacity: progress,
            child: SingleMotionBuilder(
              value: 1,
              from: 0,
              motion: beuiSpringPanel,
              child: child,
              builder: (context, s, inner) => Transform.translate(
                offset: Offset(0, (spot.above ? 6 : -6) * (1 - s)),
                child: Transform.scale(
                  scale: 0.96 + 0.04 * s,
                  alignment: AlignmentDirectional(1, spot.above ? 1 : -1),
                  child: inner,
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// One day row in the picker: a full-width round row (`rounded-full px-3
/// py-1.5`) with the day on the left and its checkbox on the right, and a
/// muted fill on hover or keyboard focus.
class _DayCheck extends StatelessWidget {
  const _DayCheck({
    required this.label,
    required this.checked,
    required this.colors,
    required this.onToggle,
  });

  final String label;
  final bool checked;
  final BeuiColors colors;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    return BeuiPressTarget(
      label: label,
      toggled: checked,
      ringRadius: 999,
      onActivate: (_) => onToggle(),
      builder: (context, state) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: state.hovered || state.focusVisible
              ? colors.muted
              : Colors.transparent,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Row(
          children: [
            Expanded(
              child: ExcludeSemantics(
                child: Text(
                  label,
                  style: TextStyle(fontSize: 14, color: colors.foreground),
                ),
              ),
            ),
            // The row is the control: the box is drawn, not focused, so Enter
            // and Space reach the row and not a box that would ignore them.
            ExcludeSemantics(
              child: ExcludeFocus(
                child: IgnorePointer(
                  child: BeuiCheckbox(
                    value: checked,
                    onChanged: (_) {},
                    style: const BeuiCheckboxStyle(size: 16, borderRadius: 5),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A footer button ("Every day" / "Apply"): round, `text-xs`, and a
/// [BeuiPressTarget], so it takes the keyboard and shows the focus ring.
class _FooterButton extends StatefulWidget {
  const _FooterButton({
    required this.label,
    required this.colors,
    required this.onTap,
    this.primary = false,
    this.enabled = true,
  });

  final String label;
  final BeuiColors colors;
  final VoidCallback onTap;
  final bool primary;
  final bool enabled;

  @override
  State<_FooterButton> createState() => _FooterButtonState();
}

class _FooterButtonState extends State<_FooterButton> {
  final FocusNode _focusNode = FocusNode(debugLabel: 'copy menu footer');

  @override
  void didUpdateWidget(_FooterButton old) {
    super.didUpdateWidget(old);
    // A disabled action must not take the next Enter. Focus goes back to the
    // menu's own scope, so the keyboard stays in the menu.
    if (old.enabled && !widget.enabled && _focusNode.hasFocus) {
      _focusNode.unfocus();
    }
  }

  @override
  void dispose() {
    _focusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = widget.colors;
    final label = widget.label;
    final primary = widget.primary;
    final enabled = widget.enabled;
    return BeuiPressTarget(
      label: label,
      enabled: enabled,
      focusNode: _focusNode,
      ringRadius: primary ? 999 : null,
      onActivate: (_) => widget.onTap(),
      builder: (context, state) {
        final Color bg;
        final Color fg;
        if (primary) {
          // `hover:opacity-90`, drawn as a blended fill rather than a layer.
          bg = state.hovered
              ? colors.primary.withValues(alpha: colors.primary.a * 0.9)
              : colors.primary;
          fg = colors.primaryForeground;
        } else {
          bg = state.hovered || state.focusVisible
              ? colors.muted
              : Colors.transparent;
          fg = state.hovered ? colors.foreground : colors.mutedForeground;
        }
        return AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          curve: Curves.ease,
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(999),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: fg,
            ),
          ),
        );
      },
    );
  }
}
