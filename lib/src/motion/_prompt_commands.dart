part of 'prompt_input.dart';

// ---------------------------------------------------------------------------
// Slash commands: the list above the composer (source `prompt-input.tsx`
// commands block, `use-row-cursor.ts`, `menu-item-highlight.tsx`).
// ---------------------------------------------------------------------------

/// One row of the slash list. Every row is this tall: `py-1.5` around a
/// `text-sm` line. The highlight and the row slots are all this tall too.
const double _commandRowHeight = 32;

/// `max-h-60`: the list scrolls past this height.
const double _commandListMaxHeight = 240;

/// Rows fade in as the filter brings them back (source `ROW_MOVE` opacity).
const Duration _commandRowFade = Duration(milliseconds: 160);

/// Rows that leave the filter fade out faster (source `ROW_OUT`).
const Duration _commandRowLeave = Duration(milliseconds: 100);

/// The word before the caret, when it starts with `/` at the start of the text
/// or after a space. A slash inside a word or a URL matches nothing.
final RegExp _slashPattern = RegExp(r'(?:^|\s)/([\w-]*)$');

/// What a screen reader hears as the highlight moves.
String _announce(BeuiPromptCommand command) {
  final description = command.description;
  return description == null
      ? '${command.label}, /${command.value}'
      : '${command.label}, /${command.value}, $description';
}

/// What the slash list shows for the text and caret as they are right now.
@immutable
class _SlashState {
  const _SlashState({
    required this.slashAt,
    required this.caret,
    required this.query,
    required this.matches,
    required this.open,
    required this.activeIndex,
  });

  /// No slash before the caret: nothing matches, nothing is open.
  static const none = _SlashState(
    slashAt: -1,
    caret: -1,
    query: '',
    matches: <BeuiPromptCommand>[],
    open: false,
    activeIndex: 0,
  );

  /// Index of the `/` that opened the list, or -1 when there is none.
  final int slashAt;

  /// The caret offset the slash was read at.
  final int caret;

  /// The lower-cased word after the slash.
  final String query;

  /// The commands the query matches, in the order they were given.
  final List<BeuiPromptCommand> matches;

  /// Whether the list is showing: a match exists and Escape has not closed it
  /// for this slash.
  final bool open;

  /// The highlighted row. Resolved by id and query, never by a stale index.
  final int activeIndex;

  /// The row Enter and Tab pick, or null when the list is closed.
  BeuiPromptCommand? get active => open ? matches[activeIndex] : null;
}

/// The list's panel, placed above the composer. It rises 6px at 0.98 scale on
/// enter and drops 4px as it leaves. Reduced motion keeps the fade only.
class _CommandsOverlay extends StatelessWidget {
  const _CommandsOverlay({
    required this.animation,
    required this.link,
    required this.width,
    required this.reduce,
    required this.borderWidth,
    required this.commands,
    required this.activeValue,
    required this.glide,
    required this.label,
    required this.announcement,
    required this.tapGroup,
    required this.onPick,
    required this.onHover,
  });

  final Animation<double> animation;
  final LayerLink link;
  final double? width;
  final bool reduce;
  final double borderWidth;
  final List<BeuiPromptCommand> commands;
  final String? activeValue;
  final bool glide;
  final String label;
  final String announcement;
  final Object tapGroup;
  final ValueChanged<BeuiPromptCommand> onPick;
  final ValueChanged<BeuiPromptCommand> onHover;

  @override
  Widget build(BuildContext context) {
    // Anchored at its bottom to the composer's top edge, 8px clear of it, and
    // as wide as the composer.
    return CompositedTransformFollower(
      link: link,
      showWhenUnlinked: false,
      targetAnchor: Alignment.topLeft,
      followerAnchor: Alignment.bottomLeft,
      offset: const Offset(0, -8),
      child: SizedBox(
        width: width ?? 320,
        child: AnimatedBuilder(
          animation: animation,
          child: BeuiClipResizeFrame(
            fromTop: true,
            radius: 16,
            borderWidth: borderWidth,
            child: Padding(
              padding: const EdgeInsets.all(8),
              // Rows are a fixed 32px, so their text does not take the app's
              // text scale. A larger line would run into the next row.
              child: MediaQuery.withNoTextScaling(
                child: _CommandList(
                  commands: commands,
                  activeValue: activeValue,
                  glide: glide,
                  reduce: reduce,
                  label: label,
                  announcement: announcement,
                  tapGroup: tapGroup,
                  onPick: onPick,
                  onHover: onHover,
                ),
              ),
            ),
          ),
          builder: (context, child) {
            final t = beuiEaseOut.transform(animation.value.clamp(0.0, 1.0));
            final leaving = animation.status == AnimationStatus.reverse;
            var out = child!;
            if (!reduce) {
              final scale = 0.98 + 0.02 * t;
              final dy = (leaving ? 4.0 : 6.0) * (1 - t);
              if (scale < 1) {
                out = Transform.scale(
                  scale: scale,
                  alignment: Alignment.bottomLeft,
                  child: out,
                );
              }
              if (dy > 0.01) {
                out = Transform.translate(offset: Offset(0, dy), child: out);
              }
            }
            // Only while it is still fading: a finished entrance leaves no
            // compositing layer behind.
            if (t < 0.999) out = Opacity(opacity: t, child: out);
            return out;
          },
        ),
      ),
    );
  }
}

/// A row of the list, with the id it was rendered under and whether it is on
/// its way out. Rows stay in the list while they leave, so they can fade.
class _ShownCommand {
  const _ShownCommand(this.command, {this.leaving = false});

  final BeuiPromptCommand command;
  final bool leaving;
}

/// The listbox: rows in a scrolling stack, one highlight, and the announcer.
///
/// Rows are keyed by value, so a row that stays in the filter keeps its state.
/// When one leaves it stays on screen for [_commandRowLeave] while it fades,
/// then goes. The rows slide to their slots on [beuiSpringLayout]; reduced
/// motion moves them at once and keeps the fades.
class _CommandList extends StatefulWidget {
  const _CommandList({
    required this.commands,
    required this.activeValue,
    required this.glide,
    required this.reduce,
    required this.label,
    required this.announcement,
    required this.tapGroup,
    required this.onPick,
    required this.onHover,
  });

  final List<BeuiPromptCommand> commands;
  final String? activeValue;
  final bool glide;
  final bool reduce;
  final String label;
  final String announcement;
  final Object tapGroup;
  final ValueChanged<BeuiPromptCommand> onPick;
  final ValueChanged<BeuiPromptCommand> onHover;

  @override
  State<_CommandList> createState() => _CommandListState();
}

class _CommandListState extends State<_CommandList> {
  final ScrollController _scroll = ScrollController();
  late List<_ShownCommand> _shown;
  Timer? _leaving;

  @override
  void initState() {
    super.initState();
    _shown = _merge(const [], widget.commands);
  }

  @override
  void didUpdateWidget(_CommandList old) {
    super.didUpdateWidget(old);
    _shown = _merge(_shown, widget.commands);
    if (_leaving == null && _shown.any((shown) => shown.leaving)) {
      _leaving = Timer(_commandRowLeave, () {
        _leaving = null;
        if (!mounted) return;
        setState(() {
          _shown = [
            for (final shown in _shown)
              if (!shown.leaving) shown,
          ];
        });
      });
    }
    if (old.activeValue != widget.activeValue) _keepActiveInView();
  }

  @override
  void dispose() {
    _leaving?.cancel();
    _scroll.dispose();
    super.dispose();
  }

  /// Merges the rows on screen with the filter's new matches, keeping the rows
  /// that are leaving in their old place so they can fade where they were.
  static List<_ShownCommand> _merge(
    List<_ShownCommand> previous,
    List<BeuiPromptCommand> incoming,
  ) {
    final incomingValues = {for (final c in incoming) c.value};
    final previousAt = {
      for (var i = 0; i < previous.length; i++) previous[i].command.value: i,
    };
    final out = <_ShownCommand>[];
    var next = 0;

    void leaveUntil(int until) {
      for (; next < until; next++) {
        final old = previous[next];
        if (!incomingValues.contains(old.command.value)) {
          out.add(_ShownCommand(old.command, leaving: true));
        }
      }
    }

    for (final command in incoming) {
      final at = previousAt[command.value];
      if (at != null) {
        leaveUntil(at);
        if (at >= next) next = at + 1;
      }
      out.add(_ShownCommand(command));
    }
    leaveUntil(previous.length);
    return out;
  }

  /// Scrolls the highlighted row into view, as the arrow keys move it.
  void _keepActiveInView() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      final index = _shown.indexWhere(
        (shown) => !shown.leaving && shown.command.value == widget.activeValue,
      );
      if (index < 0) return;
      final position = _scroll.position;
      final top = index * _commandRowHeight;
      final bottom = top + _commandRowHeight;
      if (top < position.pixels) {
        _scroll.jumpTo(top);
      } else if (bottom > position.pixels + position.viewportDimension) {
        _scroll.jumpTo(bottom - position.viewportDimension);
      }
    });
  }

  Widget _slot(int index) {
    final shown = _shown[index];
    final row = _CommandRow(
      command: shown.command,
      leaving: shown.leaving,
      active: !shown.leaving && shown.command.value == widget.activeValue,
      onPick: widget.onPick,
      onHover: widget.onHover,
    );
    final top = index * _commandRowHeight;
    if (widget.reduce) {
      return Transform.translate(offset: Offset(0, top), child: row);
    }
    return SingleMotionBuilder(
      value: top,
      motion: motionFor(context, beuiSpringLayout, isMovement: true),
      builder: (context, y, child) =>
          Transform.translate(offset: Offset(0, y), child: child),
      child: row,
    );
  }

  @override
  Widget build(BuildContext context) {
    final rows = _shown.length * _commandRowHeight;
    final highlighted = _shown.indexWhere(
      (shown) => !shown.leaving && shown.command.value == widget.activeValue,
    );
    return TapRegion(
      // One group with the field: a press on the list does not take focus
      // from the composer.
      groupId: widget.tapGroup,
      child: Semantics(
        container: true,
        explicitChildNodes: true,
        label: widget.label,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            BeuiAnnouncer(widget.announcement),
            LayoutBuilder(
              builder: (context, constraints) {
                final width = constraints.maxWidth;
                return SizedBox(
                  height: math.min(rows, _commandListMaxHeight),
                  child: SingleChildScrollView(
                    controller: _scroll,
                    child: SizedBox(
                      width: width,
                      height: rows,
                      child: Stack(
                        children: [
                          BeuiMenuHighlight(
                            rect: highlighted < 0
                                ? null
                                : Rect.fromLTWH(
                                    0,
                                    highlighted * _commandRowHeight,
                                    width,
                                    _commandRowHeight,
                                  ),
                            glide: widget.glide,
                            reduce: widget.reduce,
                          ),
                          for (var i = 0; i < _shown.length; i++)
                            Positioned(
                              key: ValueKey(_shown[i].command.value),
                              left: 0,
                              right: 0,
                              top: 0,
                              height: _commandRowHeight,
                              child: _slot(i),
                            ),
                        ],
                      ),
                    ),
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

/// One command row: optional icon, label, a muted description that truncates,
/// and the `/value` at the end. It fades in and out on its own.
class _CommandRow extends StatelessWidget {
  const _CommandRow({
    required this.command,
    required this.leaving,
    required this.active,
    required this.onPick,
    required this.onHover,
  });

  final BeuiPromptCommand command;
  final bool leaving;
  final bool active;
  final ValueChanged<BeuiPromptCommand> onPick;
  final ValueChanged<BeuiPromptCommand> onHover;

  @override
  Widget build(BuildContext context) {
    final colors = BeuiColors.resolve(context);
    final icon = command.icon;
    final description = command.description;
    final value = Text(
      '/${command.value}',
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      softWrap: false,
      style: TextStyle(
        fontFamily: const BeuiTextTheme().monoFamily,
        fontFamilyFallback: const BeuiTextTheme().monoFamilyFallback,
        fontSize: 12,
        letterSpacing: 0,
        color: colors.mutedForeground.withValues(alpha: 0.7),
      ),
    );
    final row = SizedBox(
      height: _commandRowHeight,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Row(
          children: [
            if (icon != null) ...[
              ExcludeSemantics(
                child: IconTheme(
                  data: IconThemeData(size: 16, color: colors.mutedForeground),
                  child: icon,
                ),
              ),
              const SizedBox(width: 10),
            ],
            // One line of label and description, truncated at the end. It is
            // the row's only flexible child, so the value sits at the far end.
            // Two flexible siblings would split the room and leave a gap, and an
            // unbounded label overflows the row.
            Expanded(
              child: Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: command.label,
                      style: TextStyle(
                        fontSize: 14,
                        letterSpacing: 0,
                        color: colors.foreground,
                      ),
                    ),
                    if (description != null) ...[
                      const WidgetSpan(
                        alignment: PlaceholderAlignment.middle,
                        child: SizedBox(width: 10),
                      ),
                      TextSpan(
                        text: description,
                        style: TextStyle(
                          fontSize: 12,
                          letterSpacing: 0,
                          color: colors.mutedForeground,
                        ),
                      ),
                    ],
                  ],
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                softWrap: false,
              ),
            ),
            const SizedBox(width: 10),
            value,
          ],
        ),
      ),
    );

    final tappable = Semantics(
      button: true,
      selected: active,
      enabled: !leaving,
      excludeSemantics: true,
      label: _announce(command),
      onTap: leaving ? null : () => onPick(command),
      child: MouseRegion(
        onHover: leaving
            ? null
            : (_) {
                if (!active) onHover(command);
              },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: leaving ? null : () => onPick(command),
          child: row,
        ),
      ),
    );

    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: leaving ? 0 : 1),
      duration: leaving ? _commandRowLeave : _commandRowFade,
      curve: beuiEaseOut,
      child: tappable,
      builder: (context, opacity, child) => opacity >= 1
          ? child!
          : Opacity(opacity: opacity.clamp(0.0, 1.0), child: child),
    );
  }
}
