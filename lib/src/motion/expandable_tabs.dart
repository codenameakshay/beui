import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import '../locale/beui_locale.dart';
import '../theme/beui_colors.dart';
import '../tokens/motion.dart';
import '_engine.dart';
import '_press_target.dart';

/// English strings for [BeuiExpandableTabs]. Override per instance with
/// `labels`, or app-wide with `BeuiLocaleProvider`.
///
/// Namespace `expandableTabs`, the same keys as the source's
/// `expandableTabsMessages`. `label` names the bar for screen readers.
const Map<String, String> beuiExpandableTabsMessages = {
  'label': 'Navigation tabs',
};

/// One tab of a [BeuiExpandableTabs] bar (source `ExpandableTabsItem`).
@immutable
class BeuiExpandableTabsItem {
  /// Creates a tab. Provide [icon] or [customIcon].
  const BeuiExpandableTabsItem({
    required this.id,
    required this.label,
    required this.content,
    this.icon,
    this.customIcon,
  }) : assert(
         icon != null || customIcon != null,
         'Provide an icon glyph or a custom icon widget.',
       );

  /// Stable identity.
  final String id;

  /// Label shown inside the active tab; also the accessible name.
  final String label;

  /// Panel shown above the bar when this tab is active.
  final Widget content;

  /// Tab glyph.
  final IconData? icon;

  /// Custom tab glyph (overrides [icon]).
  final Widget? customIcon;
}

// DynamicIsland-style real width/height motion, tuned tighter so the bar
// feels controlled instead of elastic (source SHELL_SPRING {0.58, 0.06}).
// Framer decay-envelope conversion: ζ = 0.94, ω₀ ≈ 14.53 → k ≈ 211.1,
// c ≈ 27.32.
const _shellSpring = SpringMotion(
  SpringDescription(mass: 1, stiffness: 211.1, damping: 27.32),
);

// Position-only tab layout motion (source TAB_CHANGE_SPRING {0.46, 0.04}):
// ζ = 0.96, ω₀ ≈ 18.43 → k ≈ 339.7, c ≈ 35.39.
const _tabSpring = SpringMotion(
  SpringDescription(mass: 1, stiffness: 339.7, damping: 35.39),
);

// Label unfurl (source LABEL_OPEN {0.38, 0.03}): ζ = 0.97, ω₀ ≈ 22.49 →
// k ≈ 505.8, c ≈ 43.63. LABEL_CLOSE is a 160ms EASE_OUT tween.
const _labelOpenSpring = SpringMotion(
  SpringDescription(mass: 1, stiffness: 505.8, damping: 43.63),
);
const _labelClose = CurvedMotion(Duration(milliseconds: 160), beuiEaseOut);

// Panel swap (source CONTENT_SPRING {0.46, 0.08}): ζ = 0.92, ω₀ ≈ 18.34 →
// k ≈ 336.4, c ≈ 33.75.
const _contentSpring = SpringMotion(
  SpringDescription(mass: 1, stiffness: 336.4, damping: 33.75),
);

// Fixed bar geometry (source constants): a static bottom reserve keeps the
// open height right on the first frame.
const _barH = 52.0;
const _tabW = 32.0;
const _tabH = 36.0; // h-9
const _barX = 16.0; // px-2 both sides
const _barGap = 4.0;
const _rootBorder = 2.0;
const _iconW = 16.0;
const _activeLeftPad = 10.0;
const _activeRightPad = 16.0;
const _labelGap = 7.0;
const _panelDockGap = 4.0;

/// The tab label — source `text-sm font-medium` at tracking-normal. Resolved
/// from the ambient text style so it measures and paints in the host font, and
/// pinned to `letterSpacing: 0` so it does not inherit Material's 0.25 body
/// tracking (which both widens the glyphs and desyncs them from the measured
/// pill width).
TextStyle _labelStyle(BuildContext context) => DefaultTextStyle.of(
  context,
).style.copyWith(fontSize: 14, fontWeight: FontWeight.w500, letterSpacing: 0);

/// An icon tab bar whose active tab expands into a labeled pill while the
/// shell springs open around the tab's panel — the Flutter port of beUI's
/// `ExpandableTabs`.
///
/// Behaves like an open menu: outside taps and Escape close it. `value`
/// follows the controlled + uncontrolled convention (`null` = closed).
/// Reduced motion snaps sizes and swaps panels with fades.
class BeuiExpandableTabs extends StatefulWidget {
  /// Creates an expandable tab bar.
  const BeuiExpandableTabs({
    required this.items,
    this.value = _unset,
    this.defaultValue,
    this.onValueChange,
    this.labels,
    super.key,
  });

  static const String _unset = '\u0000beui-uncontrolled';

  /// The tabs.
  final List<BeuiExpandableTabsItem> items;

  /// Active tab id (`null` = closed); omit for uncontrolled.
  final String? value;

  /// Initial tab when uncontrolled.
  final String? defaultValue;

  /// Fires with the id the bar wants active (`null` to close).
  final ValueChanged<String?>? onValueChange;

  /// Overrides any built-in string (see [beuiExpandableTabsMessages]).
  final BeuiMessages? labels;

  bool get _controlled => value != _unset;

  @override
  State<BeuiExpandableTabs> createState() => _BeuiExpandableTabsState();
}

class _BeuiExpandableTabsState extends State<BeuiExpandableTabs> {
  late String? _internal = widget.defaultValue;
  final GlobalKey _sizerKey = GlobalKey();
  Size? _panelSize;

  String? get _activeId => widget._controlled ? widget.value : _internal;

  BeuiExpandableTabsItem? get _active =>
      widget.items.where((i) => i.id == _activeId).firstOrNull;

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
    if (event is KeyDownEvent &&
        event.logicalKey == LogicalKeyboardKey.escape &&
        _active != null) {
      _setActive(null);
      return true;
    }
    return false;
  }

  void _setActive(String? id) {
    if (!widget._controlled) setState(() => _internal = id);
    widget.onValueChange?.call(id);
  }

  void _scheduleMeasure() {
    SchedulerBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final box = _sizerKey.currentContext?.findRenderObject() as RenderBox?;
      if (box == null || !box.hasSize) return;
      if (box.size != _panelSize) setState(() => _panelSize = box.size);
    });
  }

  final Map<(String, TextStyle, TextScaler), double> _labelWidthCache = {};

  double _labelWidth(BuildContext context, String label) {
    final style = _labelStyle(context);
    final textScaler = MediaQuery.textScalerOf(context);
    final key = (label, style, textScaler);
    final cached = _labelWidthCache[key];
    if (cached != null) return cached;
    final painter = TextPainter(
      text: TextSpan(text: label, style: style),
      textDirection: Directionality.of(context),
      textScaler: textScaler,
    )..layout();
    final width = painter.width.ceilToDouble();
    painter.dispose();
    return _labelWidthCache[key] = width;
  }

  @override
  Widget build(BuildContext context) {
    final colors = BeuiColors.resolve(context);
    final reduce = MediaQuery.disableAnimationsOf(context);
    final t = BeuiTranslator.of(
      context,
      'expandableTabs',
      beuiExpandableTabsMessages,
      widget.labels,
    );
    final items = widget.items;
    final active = _active;
    _scheduleMeasure();

    final closedSize = Size(
      items.length * _tabW +
          math.max(0, items.length - 1) * _barGap +
          _barX +
          _rootBorder,
      _barH + _rootBorder,
    );
    // The row width the tabs can need (targets, not animated values). The shell
    // opens at least this wide, so a narrow panel does not push a tab out.
    double naturalBarWidth() {
      var sum = _barX + math.max(0, items.length - 1) * _barGap;
      for (final item in items) {
        final expanded = active?.id == item.id;
        sum += expanded
            ? math.max(
                _tabW,
                _activeLeftPad +
                    _iconW +
                    _labelGap +
                    _labelWidth(context, item.label) +
                    _activeRightPad,
              )
            : _tabW;
      }
      return sum;
    }

    final openSize = _panelSize == null
        ? closedSize
        : Size(
            math.max(
              math.max(_panelSize!.width, naturalBarWidth()) + _rootBorder,
              closedSize.width,
            ),
            math.max(_panelSize!.height + _rootBorder, closedSize.height),
          );
    final targetSize = active != null ? openSize : closedSize;

    // Hidden sizer stacks every panel in one cell — the open size is the max
    // across panels (source's invisible grid), so it's stable per bar.
    final sizer = Offstage(
      child: KeyedSubtree(
        key: _sizerKey,
        child: Padding(
          padding: const EdgeInsets.only(
            left: 8,
            right: 8,
            top: 8,
            bottom: _barH + _panelDockGap,
          ),
          child: Stack(
            clipBehavior: Clip.none,
            children: [for (final item in items) item.content],
          ),
        ),
      ),
    );

    // A tab that is still closing may be wider than its target, so the bar has
    // no maximum: the shell clips what sticks out.
    Widget barFor(double width) => ConstrainedBox(
      constraints: BoxConstraints(
        minWidth: math.max(width, naturalBarWidth()),
        minHeight: _barH,
        maxHeight: _barH,
      ),
      child: Padding(
        padding: const EdgeInsets.all(8), // p-2
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            for (final item in items)
              _Tab(
                item: item,
                open: active != null,
                isActive: item.id == active?.id,
                labelWidth: _labelWidth(context, item.label),
                reduce: reduce,
                colors: colors,
                onTap: () => _setActive(item.id == active?.id ? null : item.id),
              ),
          ],
        ),
      ),
    );

    final panel = Positioned(
      left: 0,
      right: 0,
      top: 0,
      bottom: _barH + _panelDockGap,
      child: ClipRect(
        child: OverflowBox(
          minWidth: 0,
          maxWidth: double.infinity,
          minHeight: 0,
          maxHeight: double.infinity,
          alignment: Alignment.topCenter,
          child: Padding(
            padding: const EdgeInsets.only(left: 8, right: 8, top: 8),
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 600), // > spring settle
              reverseDuration: const Duration(milliseconds: 80),
              switchInCurve: Curves.linear,
              switchOutCurve: Curves.linear,
              transitionBuilder: (child, animation) => _PanelTransition(
                animation: animation,
                reduce: reduce,
                child: child,
              ),
              layoutBuilder: (current, previous) => Stack(
                clipBehavior: Clip.none,
                alignment: Alignment.topCenter,
                children: [
                  for (final p in previous) Positioned(top: 0, child: p),
                  ?current,
                ],
              ),
              child: active != null
                  ? KeyedSubtree(
                      key: ValueKey('panel-${active.id}'),
                      child: active.content,
                    )
                  : const SizedBox(key: ValueKey('panel-none')),
            ),
          ),
        ),
      ),
    );

    return TapRegion(
      onTapOutside: (_) {
        if (active != null) _setActive(null);
      },
      child: Semantics(
        container: true,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            sizer,
            MotionBuilder<Size>(
              // No `from`: a first-frame-active tab renders open instantly
              // (source `initial={false}`).
              value: targetSize,
              converter: const SizeMotionConverter(),
              motion: reduce ? const NoMotion() : _shellSpring,
              builder: (context, size, _) {
                final s = reduce ? targetSize : size;
                return Container(
                  width: s.width,
                  height: s.height,
                  clipBehavior: Clip.antiAlias,
                  decoration: BoxDecoration(
                    color: colors.card,
                    border: Border.all(color: colors.border),
                    borderRadius: BorderRadius.circular(26),
                  ),
                  child: Stack(
                    children: [
                      panel,
                      Positioned(
                        left: 0,
                        bottom: 0,
                        child: Semantics(
                          container: true,
                          explicitChildNodes: true,
                          label: t('label'),
                          child: barFor(s.width - _rootBorder),
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _Tab extends StatelessWidget {
  const _Tab({
    required this.item,
    required this.open,
    required this.isActive,
    required this.labelWidth,
    required this.reduce,
    required this.colors,
    required this.onTap,
  });

  final BeuiExpandableTabsItem item;
  final bool open;
  final bool isActive;
  final double labelWidth;
  final bool reduce;
  final BeuiColors colors;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final expanded = open && isActive;
    final activeWidth = math.max(
      _tabW,
      _activeLeftPad + _iconW + _labelGap + labelWidth + _activeRightPad,
    );
    return BeuiPressTarget(
      label: item.label,
      selected: isActive,
      ringRadius: 18,
      onActivate: (_) => onTap(),
      builder: (context, state) {
        final color = isActive || state.hovered
            ? colors.foreground
            : colors.mutedForeground;
        final icon = SizedBox(
          width: _iconW,
          height: _iconW,
          child: IconTheme.merge(
            data: IconThemeData(size: _iconW, color: color),
            child: item.customIcon ?? Icon(item.icon),
          ),
        );
        return SingleMotionBuilder(
          value: expanded ? activeWidth : _tabW,
          motion: _tabSpring,
          active: !reduce,
          builder: (context, width, child) => Container(
            width: width.clamp(_tabW * 0.8, activeWidth * 1.2),
            height: _tabH,
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: isActive
                  ? colors.foreground.withValues(alpha: 0.1) // bg-fg/10 pill
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(18),
            ),
            child: child,
          ),
          child: Align(
            alignment: expanded ? Alignment.centerLeft : Alignment.center,
            child: Padding(
              padding: EdgeInsets.only(left: expanded ? _activeLeftPad : 0),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  icon,
                  // Label unfurl: width 0→measured, 3px blur out (source
                  // label animate; open spring / 160ms EASE_OUT close).
                  SingleMotionBuilder(
                    value: expanded ? 1.0 : 0.0,
                    motion: expanded ? _labelOpenSpring : _labelClose,
                    active: !reduce,
                    builder: (context, raw, child) {
                      final t = raw.clamp(0.0, 1.0);
                      if (raw <= 0.001) return const SizedBox.shrink();
                      Widget body = Opacity(opacity: t, child: child);
                      if (!reduce) {
                        final sigma = (1 - t) * beuiBlurSigma(3);
                        if (sigma > 0.05) {
                          body = ImageFiltered(
                            imageFilter: ImageFilter.blur(
                              sigmaX: sigma,
                              sigmaY: sigma,
                              tileMode: TileMode.decal,
                            ),
                            child: body,
                          );
                        }
                      }
                      return ClipRect(
                        child: Align(
                          alignment: Alignment.centerLeft,
                          widthFactor: math.max(0.0, raw),
                          child: Padding(
                            padding: const EdgeInsets.only(left: _labelGap),
                            child: body,
                          ),
                        ),
                      );
                    },
                    child: Text(
                      item.label,
                      maxLines: 1,
                      softWrap: false,
                      style: _labelStyle(context).copyWith(color: color),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Panel swap: enters from above (y -8, scale 0.98, 4px blur) on the content
/// spring; exits in 80ms EASE_OUT before the shrinking shell clips it.
class _PanelTransition extends StatelessWidget {
  const _PanelTransition({
    required this.animation,
    required this.reduce,
    required this.child,
  });

  final Animation<double> animation;
  final bool reduce;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (reduce) return FadeTransition(opacity: animation, child: child);
    return AnimatedBuilder(
      animation: animation,
      builder: (context, _) {
        final exiting = animation.status == AnimationStatus.reverse;
        if (exiting) {
          final t = beuiEaseOut.transform(animation.value);
          final sigma = (1 - t) * beuiBlurSigma(4);
          Widget body = child;
          if (sigma > 0.05) {
            body = ImageFiltered(
              imageFilter: ImageFilter.blur(
                sigmaX: sigma,
                sigmaY: sigma,
                tileMode: TileMode.decal,
              ),
              child: body,
            );
          }
          return Opacity(
            opacity: animation.value.clamp(0.0, 1.0),
            child: Transform.translate(
              offset: Offset(0, -6 * (1 - t)),
              child: Transform.scale(
                scale: 0.98 + 0.02 * t,
                alignment: Alignment.topCenter,
                child: body,
              ),
            ),
          );
        }
        return SingleMotionBuilder(
          value: 1.0,
          from: 0.0,
          motion: _contentSpring,
          builder: (context, t, inner) {
            final clamped = t.clamp(0.0, 1.0);
            final sigma = (1 - clamped) * beuiBlurSigma(4);
            Widget body = inner!;
            if (sigma > 0.05) {
              body = ImageFiltered(
                imageFilter: ImageFilter.blur(
                  sigmaX: sigma,
                  sigmaY: sigma,
                  tileMode: TileMode.decal,
                ),
                child: body,
              );
            }
            return Opacity(
              opacity: clamped,
              child: Transform.translate(
                offset: Offset(0, -8 * (1 - t)),
                child: Transform.scale(
                  scale: 0.98 + 0.02 * t,
                  alignment: Alignment.topCenter,
                  child: body,
                ),
              ),
            );
          },
          child: child,
        );
      },
    );
  }
}
