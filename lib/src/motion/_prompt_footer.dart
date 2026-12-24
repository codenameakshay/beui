part of 'prompt_input.dart';

// ---------------------------------------------------------------------------
// Footer: add menu, leading action and model menu on the left; send or stop
// on the right (source `mt-1 flex min-h-8 items-center gap-1`).
// ---------------------------------------------------------------------------

/// The strings the footer's own controls name themselves with. The composer
/// resolves them once, so every control reads the same translator.
class _FooterStrings {
  const _FooterStrings({
    required this.addToPrompt,
    required this.chooseModel,
    required this.send,
    required this.stop,
  });

  final String addToPrompt;
  final String chooseModel;
  final String send;
  final String stop;
}

class _Footer extends StatelessWidget {
  const _Footer({
    required this.colors,
    required this.reduce,
    required this.swapMotion,
    required this.enabled,
    required this.loading,
    required this.canSubmit,
    required this.stopPulse,
    required this.actions,
    required this.actionsOpen,
    required this.onActionsOpenChange,
    required this.onAction,
    required this.leadingAction,
    required this.models,
    required this.modelValue,
    required this.modelsOpen,
    required this.onModelsOpenChange,
    required this.onModelChange,
    required this.onSubmit,
    required this.onStop,
    required this.strings,
  });

  final BeuiColors colors;
  final bool reduce;
  final Motion swapMotion;
  final bool enabled;
  final bool loading;
  final bool canSubmit;
  final int stopPulse;
  final List<BeuiPromptAction> actions;
  final bool actionsOpen;
  final ValueChanged<bool> onActionsOpenChange;
  final ValueChanged<String> onAction;
  final Widget? leadingAction;
  final List<BeuiPromptModel> models;
  final String? modelValue;
  final bool modelsOpen;
  final ValueChanged<bool> onModelsOpenChange;
  final ValueChanged<String> onModelChange;
  final VoidCallback onSubmit;
  final VoidCallback? onStop;
  final _FooterStrings strings;

  @override
  Widget build(BuildContext context) {
    final agent = BeuiAgentTheme.of(context);
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: _footerMinH),
      child: Row(
        spacing: 4,
        children: [
          // The leading group takes the spare room, so send sits at the end
          // of the row rather than drifting inward.
          Expanded(
            child: Row(
              spacing: 4,
              children: [
                if (actions.isNotEmpty) _addMenu(agent),
                ?leadingAction,
                // Shrink-wrapped: the library's menu fills its loose
                // constraint and would centre the pill in the spare room.
                if (models.isNotEmpty)
                  Flexible(
                    child: Align(
                      alignment: AlignmentDirectional.centerStart,
                      widthFactor: 1,
                      heightFactor: 1,
                      child: _modelMenu(agent),
                    ),
                  ),
              ],
            ),
          ),
          _sendOrStop(agent),
        ],
      ),
    );
  }

  /// The add menu, held back while the agent works, as the source's is.
  Widget _addMenu(BeuiAgentTheme agent) {
    final live = enabled && !loading;
    return BeuiTooltip(
      content: Text(strings.addToPrompt),
      // A tooltip over an open menu only gets in its way.
      disabled: actionsOpen,
      child: BeuiDropdownMenu(
        open: actionsOpen,
        onOpenChange: onActionsOpenChange,
        enabled: live,
        side: BeuiMenuSide.top,
        align: BeuiMenuAlign.start,
        sideOffset: 8,
        width: 288,
        trigger: _TriggerSurface(
          label: strings.addToPrompt,
          open: actionsOpen,
          enabled: live,
          colors: colors,
          circle: true,
          builder: (lit) => _spun(
            degrees: actionsOpen ? 45 : 0,
            motion: swapMotion,
            reduce: reduce,
            child: Icon(
              agent.icons.add,
              size: 16,
              color: lit ? colors.foreground : colors.mutedForeground,
            ),
          ),
        ),
        items: [
          for (final action in actions)
            BeuiDropdownItem(
              label: action.label,
              description: action.description,
              leading: action.icon,
              enabled: action.enabled,
              onSelect: () => onAction(action.value),
            ),
        ],
      ),
    );
  }

  /// The model pill. Picking a model closes the menu.
  Widget _modelMenu(BeuiAgentTheme agent) {
    final live = enabled && !loading;
    BeuiPromptModel? current;
    for (final model in models) {
      if (model.value == modelValue) {
        current = model;
        break;
      }
    }
    final label = current?.label ?? strings.chooseModel;
    return BeuiDropdownMenu(
      open: modelsOpen,
      onOpenChange: onModelsOpenChange,
      enabled: live,
      side: BeuiMenuSide.top,
      align: BeuiMenuAlign.start,
      sideOffset: 8,
      width: 224,
      trigger: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 208),
        child: _TriggerSurface(
          label: label,
          open: modelsOpen,
          enabled: live,
          colors: colors,
          circle: false,
          builder: (lit) {
            final ink = lit ? colors.foreground : colors.mutedForeground;
            final icon = current?.icon;
            return Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (icon != null) ...[
                  SizedBox(
                    width: 16,
                    height: 16,
                    child: Center(
                      child: IconTheme(
                        data: IconThemeData(size: 14, color: ink),
                        child: icon,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                ],
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    softWrap: false,
                    style: TextStyle(
                      fontSize: 12,
                      letterSpacing: 0,
                      color: ink,
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                _spun(
                  degrees: modelsOpen ? 180 : 0,
                  motion: swapMotion,
                  reduce: reduce,
                  child: Icon(LucideIcons.chevron_down, size: 14, color: ink),
                ),
              ],
            );
          },
        ),
      ),
      items: [
        BeuiDropdownRadioGroup(
          value: modelValue ?? '',
          closeOnSelect: true,
          onValueChange: onModelChange,
          items: [
            for (final model in models)
              BeuiDropdownRadioItem(
                value: model.value,
                label: model.label,
                leading: model.icon,
                enabled: model.enabled,
              ),
          ],
        ),
      ],
    );
  }

  /// Send, or stop while loading. Nothing to send is a quiet gray chip, not a
  /// dimmed primary; the arc circles stop while the agent works.
  Widget _sendOrStop(BeuiAgentTheme agent) {
    final stoppable = onStop != null;
    final quiet = !loading && !canSubmit;
    final live = loading ? stoppable : canSubmit;
    // With nothing to stop, the control says it is busy rather than offering
    // a stop it cannot deliver.
    final label = loading
        ? (stoppable ? strings.stop : 'Generating')
        : strings.send;
    final Widget face = quiet
        ? _QuietSendChip(colors: colors, icon: agent.icons.send)
        : BeuiButton(
            variant: BeuiButtonVariant.primary,
            size: BeuiButtonSize.icon,
            // `size-8 rounded-full`: the arc circles it.
            borderRadius: BorderRadius.circular(16),
            onPressed: !live
                ? null
                : loading
                ? onStop
                : onSubmit,
            child: _SwapIcon(
              loading: loading,
              stoppable: stoppable,
              reduce: reduce,
              swapMotion: swapMotion,
              color: colors.primaryForeground,
              sendIcon: agent.icons.send,
              spinnerIcon: agent.icons.spinner,
            ),
          );

    return BeuiTooltip(
      content: Text(label),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          BeuiMinHitTarget(
            child: Semantics(
              button: true,
              enabled: live,
              label: label,
              child: _StopPulse(
                pulse: stopPulse,
                active: loading,
                reduce: reduce,
                // `transition-colors`: the chip lights up rather than cuts.
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 150),
                  child: KeyedSubtree(key: ValueKey(quiet), child: face),
                ),
              ),
            ),
          ),
          // The arc is 40px around a 32px button, so it must not be capped to
          // the button's size: OverflowBox gives it its own 40px box, centred
          // on the button, and the ring sits 4px outside the button's edge.
          Positioned.fill(
            child: IgnorePointer(
              child: Center(
                child: OverflowBox(
                  minWidth: 40,
                  maxWidth: 40,
                  minHeight: 40,
                  maxHeight: 40,
                  child: _WorkingArc(
                    active: loading,
                    reduce: reduce,
                    color: colors.primary,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Rotates [child] to [degrees] on [motion]. Reduced motion, or no motion,
/// sets the angle at once.
Widget _spun({
  required double degrees,
  required Motion motion,
  required bool reduce,
  required Widget child,
}) {
  if (reduce || motion is NoMotion) {
    return Transform.rotate(angle: degrees * math.pi / 180, child: child);
  }
  return SingleMotionBuilder(
    value: degrees,
    motion: motion,
    builder: (context, deg, child) =>
        Transform.rotate(angle: deg * math.pi / 180, child: child),
    child: child,
  );
}

/// A footer trigger: a round 32px button for the add menu, or a 32px pill for
/// the model. It is only the face. The dropdown menu around it takes focus and
/// the keys, so this one must not.
///
/// Its fill is 6% foreground while open or hovered; [builder] receives whether
/// the ink should be lit.
class _TriggerSurface extends StatefulWidget {
  const _TriggerSurface({
    required this.label,
    required this.open,
    required this.enabled,
    required this.colors,
    required this.circle,
    required this.builder,
  });

  final String label;
  final bool open;
  final bool enabled;
  final BeuiColors colors;
  final bool circle;
  final Widget Function(bool lit) builder;

  @override
  State<_TriggerSurface> createState() => _TriggerSurfaceState();
}

class _TriggerSurfaceState extends State<_TriggerSurface> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final lit = widget.open || (_hovered && widget.enabled);
    final fill = lit ? widget.colors.foreground.withValues(alpha: 0.06) : null;
    return Semantics(
      button: true,
      enabled: widget.enabled,
      expanded: widget.open,
      label: widget.label,
      excludeSemantics: true,
      child: MouseRegion(
        cursor: widget.enabled
            ? SystemMouseCursors.click
            : SystemMouseCursors.basic,
        onEnter: (_) {
          if (!_hovered) setState(() => _hovered = true);
        },
        onExit: (_) {
          if (_hovered) setState(() => _hovered = false);
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          curve: Curves.ease,
          // The circle is exactly `size-8`. The pill is `h-8` at normal text,
          // and grows with large text rather than clipping it.
          width: widget.circle ? 32 : null,
          height: widget.circle ? 32 : null,
          constraints: widget.circle
              ? null
              : const BoxConstraints(minHeight: 32),
          padding: EdgeInsets.symmetric(horizontal: widget.circle ? 0 : 12),
          // Only the circle centres its glyph. A centred pill would fill its
          // whole constraint instead of hugging its label.
          alignment: widget.circle ? Alignment.center : null,
          decoration: BoxDecoration(
            color: fill,
            shape: widget.circle ? BoxShape.circle : BoxShape.rectangle,
            borderRadius: widget.circle ? null : BorderRadius.circular(999),
          ),
          child: widget.builder(lit),
        ),
      ),
    );
  }
}

/// The nothing-to-send chip: 32px, 6% foreground, the arrow in muted ink.
class _QuietSendChip extends StatelessWidget {
  const _QuietSendChip({required this.colors, required this.icon});

  final BeuiColors colors;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: 32,
      child: DecoratedBox(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: colors.foreground.withValues(alpha: 0.06),
        ),
        child: Center(
          child: Icon(icon, size: 16, color: colors.mutedForeground),
        ),
      ),
    );
  }
}

/// A one-shot flash when [pulse] changes: the visible answer to "I pressed
/// Enter and nothing happened" while the agent is still answering.
///
/// Under reduced motion the scale is dropped and only the dip in opacity
/// remains.
class _StopPulse extends StatefulWidget {
  const _StopPulse({
    required this.pulse,
    required this.active,
    required this.reduce,
    required this.child,
  });

  final int pulse;
  final bool active;
  final bool reduce;
  final Widget child;

  @override
  State<_StopPulse> createState() => _StopPulseState();
}

class _StopPulseState extends State<_StopPulse>
    with SingleTickerProviderStateMixin {
  late final AnimationController _flash;

  @override
  void initState() {
    super.initState();
    // Constructed here, never lazily: a `late final` initialiser that only the
    // guarded paths touch ends up running inside dispose(), building a Ticker
    // on an element that is already unmounting.
    _flash = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 180),
    );
  }

  @override
  void didUpdateWidget(_StopPulse old) {
    super.didUpdateWidget(old);
    if (widget.pulse != old.pulse && widget.active) _flash.forward(from: 0);
  }

  @override
  void dispose() {
    _flash.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _flash,
      builder: (context, child) {
        if (_flash.value == 0) return child!;
        // One symmetric out-and-back across the flash.
        final t = math.sin(_flash.value * math.pi);
        Widget body = Opacity(opacity: 1 - 0.35 * t, child: child);
        if (!widget.reduce) {
          body = Transform.scale(scale: 1 + 0.12 * t, child: body);
        }
        return body;
      },
      child: widget.child,
    );
  }
}

/// The send arrow and the stop mark, swapped on [beuiSpringSwap].
///
/// Both marks are on screen while the spring is between its ends. The stop
/// mark arrives (opacity, 3px up-travel, 0.8 scale, 2px blur melting in) while
/// the arrow leaves the other way. At rest only the mark that is showing is
/// built, so no layer is left behind. Reduced motion snaps.
class _SwapIcon extends StatelessWidget {
  const _SwapIcon({
    required this.loading,
    required this.stoppable,
    required this.reduce,
    required this.swapMotion,
    required this.color,
    required this.sendIcon,
    required this.spinnerIcon,
  });

  final bool loading;
  final bool stoppable;
  final bool reduce;
  final Motion swapMotion;
  final Color color;
  final IconData sendIcon;
  final IconData spinnerIcon;

  @override
  Widget build(BuildContext context) {
    final send = Icon(sendIcon, size: 16, color: color);
    // Nothing to stop: say "busy", not "press me".
    final Widget stop = stoppable
        ? SizedBox.square(
            dimension: 12,
            child: CustomPaint(painter: _StopSquarePainter(color: color)),
          )
        : _BusySpinner(color: color, reduce: reduce, icon: spinnerIcon);

    if (reduce || swapMotion is NoMotion) {
      return loading ? stop : send;
    }

    return SingleMotionBuilder(
      value: loading ? 1.0 : 0.0,
      motion: swapMotion,
      builder: (context, p, _) => Stack(
        alignment: Alignment.center,
        children: [
          _swapPiece(
            send,
            opacity: 1 - p,
            dy: -3 * p,
            scale: 0.8 + 0.2 * (1 - p),
            blur: beuiBlurSigma(2) * p,
          ),
          _swapPiece(
            stop,
            opacity: p,
            dy: 3 * (1 - p),
            scale: 0.8 + 0.2 * p,
            blur: beuiBlurSigma(2) * (1 - p),
          ),
        ],
      ),
    );
  }

  /// One mark at [opacity]. Nothing is built when it is gone, and nothing is
  /// wrapped when it is at rest.
  Widget _swapPiece(
    Widget child, {
    required double opacity,
    required double dy,
    required double scale,
    required double blur,
  }) {
    final o = opacity.clamp(0.0, 1.0);
    if (o <= 0.001) return const SizedBox.shrink();
    var out = child;
    if (blur > 0.01) {
      out = ImageFiltered(
        imageFilter: ImageFilter.blur(sigmaX: blur, sigmaY: blur),
        child: out,
      );
    }
    if (dy.abs() > 0.01) {
      out = Transform.translate(offset: Offset(0, dy), child: out);
    }
    if ((scale - 1).abs() > 0.001) {
      out = Transform.scale(scale: scale, child: out);
    }
    if (o < 0.999) out = Opacity(opacity: o, child: out);
    return out;
  }
}

/// The busy mark shown while loading with no `onStop`: a rotating spinner,
/// static under reduced motion.
class _BusySpinner extends StatefulWidget {
  const _BusySpinner({
    required this.color,
    required this.reduce,
    required this.icon,
  });

  final Color color;
  final bool reduce;
  final IconData icon;

  @override
  State<_BusySpinner> createState() => _BusySpinnerState();
}

class _BusySpinnerState extends State<_BusySpinner>
    with SingleTickerProviderStateMixin {
  late final AnimationController _spin;

  @override
  void initState() {
    super.initState();
    _spin = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1000),
    );
    if (!widget.reduce) _spin.repeat();
  }

  @override
  void didUpdateWidget(_BusySpinner old) {
    super.didUpdateWidget(old);
    if (widget.reduce && _spin.isAnimating) {
      _spin
        ..stop()
        ..value = 0;
    } else if (!widget.reduce && !_spin.isAnimating) {
      _spin.repeat();
    }
  }

  @override
  void dispose() {
    _spin.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final glyph = Icon(widget.icon, size: 16, color: widget.color);
    if (widget.reduce) return glyph;
    return RepaintBoundary(
      child: RotationTransition(turns: _spin, child: glyph),
    );
  }
}

/// The stop mark: source `<Square className="size-3 fill-current" />`.
///
/// An [Icon] can only draw the icon font's stroked outline, which reads as a
/// hollow box against the white disc. Lucide authors `square` as an 18×18 rect
/// with `rx=2` in a 24-unit box, stroked 2 units wide; `fill-current` fills and
/// strokes the same path (spec §3: paint it, never bundle an asset).
class _StopSquarePainter extends CustomPainter {
  const _StopSquarePainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 24;
    final rect = RRect.fromRectAndRadius(
      Rect.fromLTWH(3 * s, 3 * s, 18 * s, 18 * s),
      Radius.circular(2 * s),
    );
    final paint = Paint()..color = color;
    canvas
      ..drawRRect(rect, paint)
      ..drawRRect(
        rect,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2 * s
          ..strokeJoin = StrokeJoin.round,
      );
  }

  @override
  bool shouldRepaint(_StopSquarePainter oldDelegate) =>
      oldDelegate.color != color;
}

/// The thin arc that circles the send button while the agent works. Source: a
/// 40px svg, a ring of radius 19 stroked 1.5, with a 30-unit dash that spins
/// once a second. It appears with a short ease and leaves on a faster fade.
class _WorkingArc extends StatefulWidget {
  const _WorkingArc({
    required this.active,
    required this.reduce,
    required this.color,
  });

  final bool active;
  final bool reduce;
  final Color color;

  @override
  State<_WorkingArc> createState() => _WorkingArcState();
}

class _WorkingArcState extends State<_WorkingArc>
    with TickerProviderStateMixin {
  late final AnimationController _appear;
  late final AnimationController _spin;

  @override
  void initState() {
    super.initState();
    _appear = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 200),
      reverseDuration: const Duration(milliseconds: 150),
    )..addStatusListener(_onAppearStatus);
    _spin = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1000),
    );
    if (widget.active) {
      _appear.forward();
      if (!widget.reduce) _spin.repeat();
    }
  }

  @override
  void didUpdateWidget(_WorkingArc old) {
    super.didUpdateWidget(old);
    if (widget.active != old.active) {
      if (widget.active) {
        _appear.forward();
        if (!widget.reduce) _spin.repeat();
      } else {
        _appear.reverse();
      }
    } else if (widget.reduce && _spin.isAnimating) {
      _spin.stop();
    } else if (!widget.reduce && widget.active && !_spin.isAnimating) {
      _spin.repeat();
    }
  }

  void _onAppearStatus(AnimationStatus status) {
    // Hidden: stop the spin, so nothing ticks for an arc nobody can see.
    if (status == AnimationStatus.dismissed) _spin.stop();
  }

  @override
  void dispose() {
    _appear.dispose();
    _spin.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: Listenable.merge([_appear, _spin]),
      builder: (context, _) {
        final t = beuiEaseOut.transform(_appear.value.clamp(0.0, 1.0));
        if (t <= 0) return const SizedBox.shrink();
        final angle = widget.reduce ? 0.0 : _spin.value * 2 * math.pi;
        Widget arc = SizedBox.square(
          dimension: 40,
          child: CustomPaint(
            painter: _WorkingArcPainter(color: widget.color, angle: angle),
          ),
        );
        if (!widget.reduce && t < 1) {
          arc = Transform.scale(scale: 0.9 + 0.1 * t, child: arc);
        }
        // Only while it is still appearing or leaving: a settled arc leaves no
        // compositing layer behind.
        if (t < 0.999) arc = Opacity(opacity: t, child: arc);
        return arc;
      },
    );
  }
}

/// The arc itself, drawn on a 40-unit box. The track is the full ring at 15%;
/// the dash is 30 units long, starting at 3 o'clock like the svg's circle.
class _WorkingArcPainter extends CustomPainter {
  const _WorkingArcPainter({required this.color, required this.angle});

  final Color color;
  final double angle;

  static const double _radius = 19;
  static const double _stroke = 1.5;
  static const double _dash = 30;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 40;
    final center = Offset(20 * s, 20 * s);
    final track = Paint()
      ..color = color.withValues(alpha: 0.15)
      ..style = PaintingStyle.stroke
      ..strokeWidth = _stroke * s;
    canvas.drawCircle(center, _radius * s, track);

    final dash = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = _stroke * s
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: _radius * s),
      angle,
      _dash / _radius,
      false,
      dash,
    );
  }

  @override
  bool shouldRepaint(_WorkingArcPainter old) =>
      old.color != color || old.angle != angle;
}
