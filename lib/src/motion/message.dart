import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../locale/beui_locale.dart';
import '../theme/beui_agent_theme.dart';
import '../theme/beui_colors.dart';
import '../tokens/motion.dart';
import '_bubble_run_scope.dart';
import 'message_scroller.dart' show BeuiMessageScrollerAnchor;
import '_engine.dart';
import '_transcript.dart';

/// English strings for [BeuiMessage] and [BeuiMessageTyping]. Override per
/// instance with `labels`, or app-wide with [BeuiLocaleProvider].
///
/// Namespace `message`, the same keys as the source's `messageMessages`. The
/// row labels are the accessible names of a user and an assistant row; `typing`
/// is the screen-reader text for the typing dots. Order: a widget's own
/// `labels`, the app's provider, then these defaults.
const Map<String, String> beuiMessageMessages = {
  'user': 'user message',
  'assistant': 'assistant message',
  'typing': 'Responding',
};

/// Corner radius of a [BeuiMessageMarker]: half its one-line height (16px line
/// plus 8px padding), so a short marker reads as a pill and a wrapped one keeps
/// rounded corners (source `rounded-[12px]`).
const BorderRadius _markerRadius = BorderRadius.all(Radius.circular(12));

// ---------------------------------------------------------------------------
// Types
// ---------------------------------------------------------------------------

/// Who authored a [BeuiMessage] row (source `MessageFrom`).
enum BeuiMessageFrom {
  /// Human-authored message — aligns to the trailing (end) edge.
  user,

  /// Assistant / agent message — aligns to the leading (start) edge.
  assistant,
}

/// Vertical spacing between items in a [BeuiMessageGroup]
/// (source `MessageGroup` `spacing`).
enum BeuiMessageSpacing {
  /// Tight stack (source `compact` → `gap-1.5` = 6px).
  compact,

  /// Open stack (source `default` → `gap-4` = 16px).
  standard,
}

/// Alignment side shared with message-bubble (source `MessageSide`).
///
/// Declared here so [BeuiMessage] can publish a side without importing the
/// bubble file (avoids a circular dep). [BeuiMessageBubbleAlign] in
/// `message_bubble.dart` is a typedef alias of this enum.
enum BeuiMessageBubbleSide {
  /// Leading edge (assistant / LTR left).
  start,

  /// Trailing edge (user / LTR right).
  end,
}

// ---------------------------------------------------------------------------
// Component-local springs — mount-only trailing-edge pop-up
// (source `MESSAGE_POP_UP`: stiffness 480 · damping 32 · mass 0.62).
// ---------------------------------------------------------------------------

/// Message row entrance spring (source `MESSAGE_POP_UP`).
const _messagePopUp = SpringMotion(
  SpringDescription(mass: 0.62, stiffness: 480, damping: 32),
);

/// Typing-dot ease period (source `duration: 1.05` + `EASE_OUT`).
const Duration _typingPeriod = Duration(milliseconds: 1050);

/// Typing-dot stagger between dots (source `delay: index * 0.14`).
const Duration _typingStagger = Duration(milliseconds: 140);

// ---------------------------------------------------------------------------
// Inherited contexts (source MessageContext + MessageSideContext)
// ---------------------------------------------------------------------------

/// Ambient message side — `"start"` / `"end"` — consumed by
/// [BeuiMessageBubble] when its own align is omitted.
///
/// Set by [BeuiMessage] from [BeuiMessageFrom]. Exposed as a public
/// [InheritedWidget] so custom layouts can also seed bubble alignment without
/// wrapping a full message row.
class BeuiMessageSideScope extends InheritedWidget {
  /// Creates a side scope. Prefer wrapping with [BeuiMessage] in normal use.
  const BeuiMessageSideScope({
    required this.side,
    required super.child,
    super.key,
  });

  /// Alignment side for descendant bubbles (`start` or `end`).
  final BeuiMessageBubbleSide side;

  /// The nearest ambient side, or null if none is in the tree.
  static BeuiMessageBubbleSide? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<BeuiMessageSideScope>()?.side;

  @override
  bool updateShouldNotify(BeuiMessageSideScope oldWidget) =>
      side != oldWidget.side;
}

/// Ambient author of the surrounding [BeuiMessage] row.
class BeuiMessageScope extends InheritedWidget {
  /// Creates a message scope. Prefer wrapping with [BeuiMessage].
  const BeuiMessageScope({required this.from, required super.child, super.key});

  /// Who authored this message row.
  final BeuiMessageFrom from;

  /// The nearest ambient author, or null if none is in the tree.
  static BeuiMessageFrom? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<BeuiMessageScope>()?.from;

  /// The nearest ambient author; throws if missing.
  static BeuiMessageFrom of(BuildContext context) {
    final from = maybeOf(context);
    assert(from != null, 'BeuiMessageScope.of() called outside BeuiMessage');
    return from!;
  }

  @override
  bool updateShouldNotify(BeuiMessageScope oldWidget) => from != oldWidget.from;
}

// ---------------------------------------------------------------------------
// BeuiMessage — row
// ---------------------------------------------------------------------------

/// A single conversation row — the Flutter port of beUI's `Message`.
///
/// Layout: a full-width flex row that reverses for [BeuiMessageFrom.user]
/// (`flex-row-reverse`) so avatars sit on the trailing edge. Children are
/// typically [BeuiMessageAvatar] + [BeuiMessageContent] (which itself holds
/// header / bubble / footer).
///
/// **Motion.** When [animateIn] is true the row plays a **mount-only**
/// trailing-edge pop-up: opacity 0→1, translateY 8→0, scale 0.95→1 on the
/// bespoke `_messagePopUp` spring, origin bottom-right for user rows and
/// bottom-left for assistant rows. Subsequent rebuilds (streaming content
/// updates) do **not** re-fire the entrance — only the first mount does,
/// matching the source. Reduced motion keeps the opacity fade and drops the
/// translate/scale.
///
/// **API mapping** (source → Flutter):
/// * `from` → [from]
/// * `animateIn` → [animateIn]
/// * children compound slots → [children] of [BeuiMessageAvatar],
///   [BeuiMessageContent], …
/// * `MessageSideContext` → [BeuiMessageSideScope] (inherited)
///
/// Bubbles ([BeuiMessageBubble]) inherit alignment from this row when their
/// own `align` is omitted.
class BeuiMessage extends StatefulWidget {
  /// Creates a message row.
  const BeuiMessage({
    required this.from,
    required this.children,
    this.animateIn = false,
    this.semanticLabel,
    this.labels,
    super.key,
  });

  /// Who authored the row. Drives layout direction and ambient side.
  final BeuiMessageFrom from;

  /// Plays the trailing-edge pop-up once when this row mounts.
  ///
  /// Defaults to **false**, matching the source. Pass `true` to opt into the
  /// mount-only trailing-edge pop-up.
  ///
  /// The entrance is mount-only and keyed off widget identity, not off this
  /// flag: a row that stays mounted while its content streams pops exactly
  /// once. Give rows stable keys (`ValueKey(message.id)`) and appended rows
  /// animate while existing ones stay still. Reduced motion keeps the opacity
  /// fade and drops the translate/scale.
  final bool animateIn;

  /// Row slots — typically [BeuiMessageAvatar] + [BeuiMessageContent], laid
  /// out with an 8px gap (source `gap-2`).
  final List<Widget> children;

  /// Accessible label. Defaults to `"user message"` / `"assistant message"`.
  final String? semanticLabel;

  /// Overrides for the default row labels (keys `user` and `assistant`). Wins
  /// over the app's [BeuiLocaleProvider]. [semanticLabel] wins over both.
  final BeuiMessages? labels;

  @override
  State<BeuiMessage> createState() => _BeuiMessageState();
}

class _BeuiMessageState extends State<BeuiMessage> {
  /// 0 = entrance start, 1 = settled. Seeded to 0 when [BeuiMessage.animateIn]
  /// is true so the first frame paints the enter pose, then we flip to 1.
  late double _progress = widget.animateIn ? 0.0 : 1.0;

  /// Keeps the row's subtree (and so its bubbles' state) across the moment the
  /// entrance wrapper comes off at the end of the pop.
  final GlobalKey _rowKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    if (widget.animateIn) _scheduleEnter();
  }

  @override
  void didUpdateWidget(covariant BeuiMessage oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Switching the entrance off mid-flight settles the row rather than
    // leaving it half-scaled. Switching it *on* after mount stays ignored —
    // the entrance is mount-only by contract, and replaying it on a prop
    // change would re-fire on every streamed token.
    if (!widget.animateIn && oldWidget.animateIn && _progress < 1.0) {
      setState(() => _progress = 1.0);
    }
  }

  void _scheduleEnter() {
    // Post-frame so the first paint lands on the enter pose, then the spring
    // drives to settled — same "mount-only" contract as the source.
    SchedulerBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() => _progress = 1.0);
    });
  }

  @override
  Widget build(BuildContext context) {
    final reduce = MediaQuery.disableAnimationsOf(context);
    final side = widget.from == BeuiMessageFrom.user
        ? BeuiMessageBubbleSide.end
        : BeuiMessageBubbleSide.start;
    final t = BeuiTranslator.of(
      context,
      'message',
      beuiMessageMessages,
      widget.labels,
    );
    final label =
        widget.semanticLabel ??
        t(widget.from == BeuiMessageFrom.user ? 'user' : 'assistant');

    // Source: `flex w-full items-start gap-2` + `flex-row-reverse` for user.
    // Reverse the child list (not textDirection) so text stays LTR/ambient.
    final agent = BeuiAgentTheme.of(context);
    final ordered = widget.from == BeuiMessageFrom.user
        ? widget.children.reversed.toList(growable: false)
        : widget.children;
    final slots = <Widget>[];
    for (var i = 0; i < ordered.length; i++) {
      if (i > 0) slots.add(SizedBox(width: agent.layout.rowGap)); // gap-2
      slots.add(ordered[i]);
    }

    final row = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: slots,
    );

    // Drive entrance with a single progress value; translate + scale share the
    // spring, opacity rides the same curve (kept under reduced motion).
    final motion = motionFor(
      context,
      _messagePopUp,
      isMovement: true,
      reducedFallback: const CurvedMotion(
        Duration(milliseconds: 120),
        beuiEaseOut,
      ),
    );

    final body = SingleMotionBuilder(
      value: _progress,
      from: widget.animateIn ? 0.0 : 1.0,
      motion: motion,
      builder: (context, t, child) {
        final tt = t.clamp(0.0, 1.0);
        // Settled: the bare row. A transcript keeps many of these, so a settled
        // row holds no `Opacity` and no transform.
        if (tt >= 0.999) return child!;
        Widget out = child!;
        if (!reduce && widget.animateIn) {
          // translateY(8→0), scale(0.95→1)
          final dy = (1 - tt) * 8;
          final scale = 0.95 + 0.05 * tt;
          out = Transform.translate(
            offset: Offset(0, dy),
            child: Transform.scale(
              scale: scale,
              // The row grows out of its own corner — trailing for user
              // rows, leading for assistant rows — in either text direction.
              alignment: widget.from == BeuiMessageFrom.user
                  ? AlignmentDirectional.bottomEnd
                  : AlignmentDirectional.bottomStart,
              child: out,
            ),
          );
        }
        return Opacity(opacity: tt, child: out);
      },
      child: KeyedSubtree(key: _rowKey, child: row),
    );

    return Semantics(
      container: true,
      label: label,
      explicitChildNodes: true,
      child: BeuiMessageSideScope(
        side: side,
        child: BeuiMessageScope(from: widget.from, child: body),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// BeuiMessageGroup
// ---------------------------------------------------------------------------

/// A vertical stack of [BeuiMessage] rows (source `MessageGroup`).
///
/// Pure layout — no motion of its own. Spacing maps the source
/// `compact` / `default` gap tokens.
class BeuiMessageGroup extends StatelessWidget {
  /// Creates a message group.
  const BeuiMessageGroup({
    required this.children,
    this.spacing = BeuiMessageSpacing.compact,
    super.key,
  });

  /// Message rows (and optional [BeuiMessageMarker]s).
  final List<Widget> children;

  /// Vertical gap between rows.
  final BeuiMessageSpacing spacing;

  @override
  Widget build(BuildContext context) {
    final layout = BeuiAgentTheme.of(context).layout;
    final gap = switch (spacing) {
      BeuiMessageSpacing.compact => layout.groupedMessageSpacing, // gap-1.5
      BeuiMessageSpacing.standard => layout.turnSpacing, // gap-4
    };
    // A row that follows one from the same speaker is part of its run: its
    // bubble tightens the corner on the speaker's side, so the run reads as one
    // turn. A marker, or a row from the other speaker, breaks the run.
    // A row inside a scroller anchor counts as the row.
    Widget messageOf(Widget w) => w is BeuiMessageScrollerAnchor ? w.child : w;
    bool continuesRun(int i) {
      if (i == 0) return false;
      final row = messageOf(children[i]);
      final before = messageOf(children[i - 1]);
      return row is BeuiMessage &&
          before is BeuiMessage &&
          row.from == before.from;
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < children.length; i++) ...[
          if (i > 0) SizedBox(height: gap),
          BubbleRunScope(followsSame: continuesRun(i), child: children[i]),
        ],
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// BeuiMessageAvatar
// ---------------------------------------------------------------------------

/// Circular 28px avatar slot for a [BeuiMessage] row (source `MessageAvatar`).
///
/// Pass any [child] (icon, image, initials). When [placeholder] is true the
/// slot stays reserved but invisible so grouped rows remain aligned.
class BeuiMessageAvatar extends StatelessWidget {
  /// Creates a message avatar.
  const BeuiMessageAvatar({this.child, this.placeholder = false, super.key});

  /// Avatar content (icon, image, text). Ignored visually when [placeholder].
  final Widget? child;

  /// Keep an empty avatar slot so grouped messages remain aligned
  /// (source `placeholder`).
  final bool placeholder;

  @override
  Widget build(BuildContext context) {
    final colors = BeuiColors.resolve(context);
    final agent = BeuiAgentTheme.of(context);
    final size = agent.layout.avatarSize;
    final avatar = SizedBox(
      width: size, // size-7
      height: size,
      child: DecoratedBox(
        decoration: BoxDecoration(color: colors.muted, shape: BoxShape.circle),
        child: ClipOval(
          child: Center(
            child: DefaultTextStyle.merge(
              style: agent.typography.status.copyWith(
                fontWeight: FontWeight.w500,
                color: colors.mutedForeground,
                height: 1,
              ),
              child: IconTheme.merge(
                data: IconThemeData(
                  size: 14,
                  color: colors.mutedForeground,
                ), // 3.5
                child: child ?? const SizedBox.shrink(),
              ),
            ),
          ),
        ),
      ),
    );

    return Semantics(
      excludeSemantics: placeholder,
      child: Visibility(
        visible: !placeholder,
        maintainSize: true,
        maintainAnimation: true,
        maintainState: true,
        child: avatar,
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// BeuiMessageContent / Header / Footer
// ---------------------------------------------------------------------------

/// Main content column of a [BeuiMessage] (source `MessageContent`).
///
/// Aligns children to the end for user rows and the start for assistant rows
/// via the ambient [BeuiMessageScope].
class BeuiMessageContent extends StatelessWidget {
  /// Creates a message content column.
  const BeuiMessageContent({required this.children, super.key});

  /// Content slots — header, bubble(s), footer, etc.
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final from = BeuiMessageScope.maybeOf(context) ?? BeuiMessageFrom.assistant;
    final gap = BeuiAgentTheme.of(context).layout.groupedMessageSpacing;
    final align = from == BeuiMessageFrom.user
        ? CrossAxisAlignment.end
        : CrossAxisAlignment.start;

    return Flexible(
      child: Column(
        crossAxisAlignment: align,
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0) SizedBox(height: gap), // gap-1.5
            children[i],
          ],
        ],
      ),
    );
  }
}

/// Metadata row above the bubble (source `MessageHeader`) — name, timestamp.
class BeuiMessageHeader extends StatelessWidget {
  /// Creates a message header.
  const BeuiMessageHeader({required this.children, super.key});

  /// Header chips (name, status, time…).
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final colors = BeuiColors.resolve(context);
    final from = BeuiMessageScope.maybeOf(context) ?? BeuiMessageFrom.assistant;
    final agent = BeuiAgentTheme.of(context);
    // No inset (source drops `px-1`): the label lines up with the edge of the
    // bubble or text below it, whichever variant is used.
    return DefaultTextStyle.merge(
      // `height: 1` on 11px metadata leaves no room for a second line,
      // and a `Row` cannot make one — a long author name plus a timestamp
      // overflowed rather than wrapping. `Wrap` costs nothing in the common
      // single-line case and a hair of leading buys legible wrapped text.
      style: agent.typography.metadata.copyWith(
        color: colors.mutedForeground,
        height: 1.35,
      ),
      child: Wrap(
        spacing: 6, // gap-1.5
        runSpacing: 2,
        crossAxisAlignment: WrapCrossAlignment.center,
        alignment: from == BeuiMessageFrom.user
            ? WrapAlignment.end
            : WrapAlignment.start,
        children: children,
      ),
    );
  }
}

/// Metadata row below the bubble (source `MessageFooter`) — "Sent", actions.
class BeuiMessageFooter extends StatelessWidget {
  /// Creates a message footer.
  const BeuiMessageFooter({required this.children, super.key});

  /// Footer chips / actions.
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final colors = BeuiColors.resolve(context);
    final from = BeuiMessageScope.maybeOf(context) ?? BeuiMessageFrom.assistant;
    final agent = BeuiAgentTheme.of(context);
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 20), // min-h-5
      child: DefaultTextStyle.merge(
        // As in the header: wrap rather than overflow. No inset (source drops
        // `px-1`), so the footer lines up with the bubble edge.
        style: agent.typography.metadata.copyWith(
          color: colors.mutedForeground,
          height: 1.35,
        ),
        child: Wrap(
          spacing: 4, // gap-1
          runSpacing: 2,
          crossAxisAlignment: WrapCrossAlignment.center,
          alignment: from == BeuiMessageFrom.user
              ? WrapAlignment.end
              : WrapAlignment.start,
          children: children,
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// BeuiMessageMarker
// ---------------------------------------------------------------------------

/// Centered system/live marker chip between rows (source `MessageMarker`) —
/// "Today", "New messages", etc.
class BeuiMessageMarker extends StatelessWidget {
  /// Creates a message marker.
  const BeuiMessageMarker({required this.child, super.key});

  /// Marker content (usually a short [Text]).
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = BeuiColors.resolve(context);
    final agent = BeuiAgentTheme.of(context);
    // source: `mx-auto flex w-fit max-w-[88%] …` — shrink to fit, capped at
    // 88% of the row.
    return LayoutBuilder(
      builder: (context, constraints) {
        return Align(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: constraints.maxWidth.isFinite
                  ? constraints.maxWidth * 0.88
                  : double.infinity,
            ),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: colors.muted.withValues(alpha: 0.7), // bg-muted/70
                borderRadius: _markerRadius,
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10, // px-2.5
                  vertical: 4, // py-1
                ),
                child: DefaultTextStyle.merge(
                  style: agent.typography.status.copyWith(
                    height: 16 / 12, // leading-4
                    color: colors.mutedForeground,
                  ),
                  textAlign: TextAlign.center,
                  child: IconTheme.merge(
                    data: IconThemeData(
                      size: 14,
                      color: colors.mutedForeground,
                    ),
                    child: child,
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

// ---------------------------------------------------------------------------
// BeuiMessageTyping
// ---------------------------------------------------------------------------

/// Three bouncing dots indicating an in-progress response
/// (source `MessageTyping`).
///
/// Reduced motion freezes the dots at a calm mid-opacity (source
/// `{ opacity: 0.45 }`) with no vertical movement.
class BeuiMessageTyping extends StatefulWidget {
  /// Creates a typing indicator.
  const BeuiMessageTyping({this.label, this.announce, super.key});

  /// Screen-reader label (source `label`, default `"Responding"`). Wins over
  /// the app's [BeuiLocaleProvider] when given.
  final String? label;

  /// Whether this indicator is a live region.
  ///
  /// Null (the default) resolves to false when a [BeuiMessageScroller] is
  /// above it and true otherwise — the same rule as
  /// [BeuiStreamingResponse.announce]. Its label is a constant, so as a live
  /// region inside a transcript it announced nothing useful while adding one
  /// more region to the nest the audit found.
  final bool? announce;

  @override
  State<BeuiMessageTyping> createState() => _BeuiMessageTypingState();
}

class _BeuiMessageTypingState extends State<BeuiMessageTyping>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  bool _reduce = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: _typingPeriod);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // The ticker used to `repeat()` unconditionally: under reduced motion
    // the dots painted a static 0.45 opacity while the controller still drove
    // a rebuild every frame, so the one setting meant to *save* motion and
    // battery cost a permanent 60fps rebuild of every pending turn.
    final reduce = MediaQuery.disableAnimationsOf(context);
    _reduce = reduce;
    if (reduce) {
      if (_controller.isAnimating) _controller.stop();
    } else if (!_controller.isAnimating) {
      _controller.repeat();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduce = _reduce;
    final color =
        DefaultTextStyle.of(context).style.color ??
        BeuiColors.resolve(context).mutedForeground;

    final label =
        widget.label ??
        BeuiTranslator.of(context, 'message', beuiMessageMessages)('typing');

    return Semantics(
      label: label,
      liveRegion: widget.announce ?? !BeuiTranscriptScope.isPresent(context),
      child: SizedBox(
        height: 20, // h-5
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < 3; i++) ...[
              if (i > 0) const SizedBox(width: 4), // gap-1
              _TypingDot(
                index: i,
                controller: _controller,
                color: color,
                reduce: reduce,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _TypingDot extends StatelessWidget {
  const _TypingDot({
    required this.index,
    required this.controller,
    required this.color,
    required this.reduce,
  });

  final int index;
  final AnimationController controller;
  final Color color;
  final bool reduce;

  @override
  Widget build(BuildContext context) {
    if (reduce) {
      return Container(
        width: 4, // size-1
        height: 4,
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.45),
          shape: BoxShape.circle,
        ),
      );
    }

    // Staggered opacity [0.28, 0.85, 0.28] + y [0, -2, 0] over 1.05s EASE_OUT.
    final delay =
        index * _typingStagger.inMilliseconds / _typingPeriod.inMilliseconds;
    return AnimatedBuilder(
      animation: controller,
      builder: (context, child) {
        // Local phase in [0, 1) after delay wrap.
        var t = (controller.value - delay) % 1.0;
        if (t < 0) t += 1.0;
        // Triangle wave peaking at mid-cycle, eased lightly via beuiEaseOut
        // envelope approximation: rise 0→0.5, fall 0.5→1.
        final tri = t < 0.5 ? t * 2 : (1 - t) * 2;
        final eased = beuiEaseOut.transform(tri.clamp(0.0, 1.0));
        final opacity = 0.28 + 0.57 * eased;
        final dy = -2.0 * eased;
        return Transform.translate(
          offset: Offset(0, dy),
          child: Opacity(opacity: opacity, child: child),
        );
      },
      child: Container(
        width: 4,
        height: 4,
        decoration: BoxDecoration(color: color, shape: BoxShape.circle),
      ),
    );
  }
}
