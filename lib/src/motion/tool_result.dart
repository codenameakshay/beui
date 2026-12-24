import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import '../locale/beui_locale.dart';
import '../theme/beui_agent_status_colors.dart';
import '../theme/beui_agent_strings.dart';
import '../theme/beui_agent_theme.dart';
import '../theme/beui_colors.dart';
import '../tokens/icons.dart';
import '../tokens/motion.dart';
import '_announcer.dart';
import '_chevron.dart';
import '_disclosure.dart';
import '_engine.dart';
import '_focus_ring.dart';
import '_focusable_detector.dart';
import '_hit_target.dart';
import '_icon_swap.dart';
import '_input_modality.dart';
import '_syntax.dart';
import '_viewport_follow.dart';
import 'action_swap.dart';
import 'tooltip.dart';

/// English strings for [BeuiToolResult]. Override per instance with `labels`.
///
/// Namespace `toolResult`, the same keys as the source's `toolResultMessages`.
const Map<String, String> beuiToolResultMessages = {
  'running': 'Running',
  'success': 'Completed',
  'error': 'Failed',
  'cancelled': 'Cancelled',
  'copy': 'Copy result',
  'copied': 'Copied',
  'retry': 'Run again',
};

/// A translated string. Order: per-instance `labels`, the app's provider, the
/// themed [BeuiAgentStrings], then the English default.
String _resultText(BeuiTranslator t, String key, String themed) =>
    t.labels?[key] ?? t.provided?[key] ?? themed;

/// How far an action button shrinks while pressed (source `scale: 0.95`).
const double _actionPressScale = 0.95;

// ---------------------------------------------------------------------------
// Types
// ---------------------------------------------------------------------------

/// Lifecycle of a [BeuiToolResult] surface (source `ToolResultStatus`).
enum BeuiToolResultStatus {
  /// Tool is still executing; the viewport follows the live edge.
  running,

  /// Finished successfully.
  success,

  /// Finished with an error.
  error,

  /// Aborted / denied.
  cancelled,
}

/// Visual kind of a [BeuiToolResult] — picks the default leading icon
/// (source `ToolResultKind`).
enum BeuiToolResultKind {
  /// Shell / CLI output (square-terminal glyph).
  terminal,

  /// HTTP / API request-response (braces glyph).
  request,

  /// Generic tool (wrench glyph).
  custom,
}

// ---------------------------------------------------------------------------
// Motion tokens
// ---------------------------------------------------------------------------

/// Spinner period for the `running` glyph.
const _spinPeriod = Duration(milliseconds: 900);

/// Hover-in for the action-button chip. Its exit is [_hoverOut] — deliberately
/// shorter, per the repo rule that exits beat entrances.
const _hoverIn = Duration(milliseconds: 150);

/// Hover-out for the action-button chip.
const _hoverOut = Duration(milliseconds: 110);

/// How long the "Copied" confirmation is held.
const _copiedHold = Duration(milliseconds: 1600);

/// Width below which the seven-element header wraps onto two lines.
const double _twoLineBreakpoint = 400;

/// The output line box, in logical pixels — `text-xs` (12px) on `leading-5`
/// (20px). Used to translate a scroll extent into a line count.
const double _outputLineHeight = 20;

/// Inner padding of the output viewport (source `p-3`).
///
/// There is no 12px role on [BeuiAgentLayout] — `cardPadding` is the 16px
/// `p-4` card role, and this is a nested panel — so the source value stands.
const EdgeInsets _outputPadding = EdgeInsets.all(12);

/// Height of the bottom fade over a capped, overflowing viewport.
const double _fadeExtent = 24;

// ---------------------------------------------------------------------------
// Helpers
// ---------------------------------------------------------------------------

/// Maps a tool-result lifecycle onto the shared agent status tier, so one
/// [BeuiAgentTheme] override retints every agent surface at once.
///
/// `cancelled` maps to [BeuiAgentStatus.neutral] rather than
/// [BeuiAgentStatus.denied]: a cancelled run is not a refusal, it simply did
/// not finish — see [BeuiAgentStrings.statusCancelled].
BeuiAgentStatus _agentStatus(BeuiToolResultStatus status) => switch (status) {
  BeuiToolResultStatus.running => BeuiAgentStatus.running,
  BeuiToolResultStatus.success => BeuiAgentStatus.success,
  BeuiToolResultStatus.error => BeuiAgentStatus.failed,
  BeuiToolResultStatus.cancelled => BeuiAgentStatus.neutral,
};

String _statusLabel(BeuiToolResultStatus status, BeuiAgentStrings strings) =>
    switch (status) {
      BeuiToolResultStatus.running => strings.statusRunning,
      BeuiToolResultStatus.success => strings.statusCompleted,
      BeuiToolResultStatus.error => strings.statusFailed,
      BeuiToolResultStatus.cancelled => strings.statusCancelled,
    };

IconData _kindIcon(BeuiToolResultKind kind, BeuiAgentIcons icons) =>
    switch (kind) {
      BeuiToolResultKind.terminal => icons.terminal,
      BeuiToolResultKind.request => icons.request,
      BeuiToolResultKind.custom => icons.tool,
    };

IconData _statusIcon(BeuiToolResultStatus status, BeuiAgentIcons icons) =>
    switch (status) {
      BeuiToolResultStatus.running => icons.spinner,
      BeuiToolResultStatus.success => LucideIcons.circle_check,
      BeuiToolResultStatus.error => LucideIcons.circle_x,
      BeuiToolResultStatus.cancelled => LucideIcons.ban,
    };

// ---------------------------------------------------------------------------
// BeuiToolResultOutput
// ---------------------------------------------------------------------------

/// Syntax-tinted terminal / request body text for use inside [BeuiToolResult]
/// — the Flutter port of beUI's `ToolResultOutput` (backed by `AgentCode`).
///
/// Highlighting comes from the shared tokenizer in `_syntax.dart`
/// ([beuiHighlightLine]) against [BeuiSyntaxPalette] — the Shiki
/// `github-*-high-contrast` themes the source builds its highlighter with. It
/// is a deliberately **reduced** port: a small scanner, not a lexer.
///
/// The body text is painted at full [BeuiColors.foreground] — never
/// alpha-multiplied, since it is the one thing on the card the reader
/// actually came for.
class BeuiToolResultOutput extends StatelessWidget {
  /// Creates a soft-wrapped mono output block.
  const BeuiToolResultOutput({
    required this.code,
    this.language = BeuiCodeLanguage.bash,
    super.key,
  });

  /// Source text to render.
  final String code;

  /// Language for the lightweight highlighter (source default `bash`).
  final BeuiCodeLanguage language;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = BeuiColors.resolve(context);
    final agent = BeuiAgentTheme.of(context);
    final palette = BeuiSyntaxPalette.of(theme.brightness);
    final lines = code.split('\n');

    return DefaultTextStyle(
      // Source `AgentCode`: `font-mono text-xs leading-5` — a 20px line box at
      // 12px, not a relative leading. The family/size come from the theme's
      // mono role so a consumer can restyle every code surface at once.
      style: agent.typography.mono.copyWith(
        height: _outputLineHeight / (agent.typography.mono.fontSize ?? 12),
        color: colors.foreground,
      ),
      child: SelectionArea(
        child: Text.rich(
          TextSpan(
            children: [
              for (var i = 0; i < lines.length; i++) ...[
                ...beuiHighlightLine(lines[i], language, palette).map(
                  (t) => TextSpan(
                    text: t.text,
                    style: TextStyle(color: t.color),
                  ),
                ),
                if (i < lines.length - 1) const TextSpan(text: '\n'),
              ],
            ],
          ),
          softWrap: true,
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// BeuiToolResult
// ---------------------------------------------------------------------------

/// A lightweight execution disclosure for terminal output / request responses
/// that collapses into a compact completed state — the Flutter port of beUI's
/// `tool-result`.
///
/// **Layout.** A header row (kind icon · title · meta · slug · status · chevron)
/// toggles a disclosure panel. The body is a capped, scrollable viewport that
/// follows the live edge while [status] is [BeuiToolResultStatus.running].
///
/// Under [_twoLineBreakpoint] (400px) the header **wraps onto two lines** —
/// title and status on the first, metadata and tool slug on the second. Seven
/// elements in one row collapsed badly on a phone bubble.
///
/// **Actions stay reachable.** Copy result / Run again render *outside* the
/// collapsible panel by default, so a completed-and-collapsed result can still
/// be copied or re-run. Set [keepActionsVisibleWhenCollapsed] to false for the
/// old behaviour, where the actions live inside the panel and disappear with it.
///
/// **Open state.** Controlled when [open] is non-null (drive via [onOpenChange]);
/// otherwise internal state seeded by [defaultOpen].
///
/// **`defaultOpen` policy.** The rule across the agent family
/// is: *a surface that is still asking or still running opens; a historical
/// record collapses.* A tool result is a live process while it runs, so
/// entering `running` force-opens the panel; on completion it becomes a
/// record, so leaving `running` collapses it when [collapseOnComplete] is true.
/// [defaultOpen] therefore defaults to `true` — the common case is a result
/// mounted while it is still streaming. Mounting a finished result into a
/// scrollback should pass `defaultOpen: false`.
///
/// **Concurrent tool calls.** There is no separate
/// "tool group" component, and there should not be: several tools running at
/// once is a [Column] of [BeuiToolResult]s inside one message, each with its
/// own [status], [tool], and body. They collapse and expand independently, and
/// each announces its own outcome.
///
/// ```dart
/// BeuiMessageContent(
///   children: [
///     for (final call in message.toolCalls)
///       BeuiToolResult(
///         key: ValueKey(call.id),
///         tool: call.tool,
///         title: call.title,
///         status: call.status,          // each has its own lifecycle
///         collapseOnComplete: true,     // finished calls fold away
///         copyText: call.output,
///         child: BeuiToolResultOutput(code: call.output),
///       ),
///   ],
/// )
/// ```
///
/// Give each one a stable [Key] so a call finishing out of order does not
/// hand its state to a sibling.
///
/// **Motion.** Chevron rotates on [beuiSpringSwap]; status / title / meta / tool
/// labels roll via [BeuiActionSwapText]; action buttons press-scale to
/// [beuiAgentPressScale] on [beuiSpringPress]; the disclosure opens in 220ms /
/// closes in 140ms [beuiEaseOut] via [BeuiAgentDisclosureInternal]. Every exit
/// is shorter than its entrance. Reduced motion drops movement (scale,
/// translate, spin, chevron rotate) while keeping opacity / colour.
///
/// **API mapping** (source → Flutter):
/// * `tool` / `title` / `meta` → [tool] / [title] / [meta] (or the `…Widget`
///   siblings)
/// * `status` / `kind` / `icon` → [status] / [kind] / [icon]
/// * `open` / `defaultOpen` / `onOpenChange` → same
/// * `collapseOnComplete` / `maxHeight` / `copyText` / `onCopy` / `onRetry` → same
/// * `children` → [child]
class BeuiToolResult extends StatefulWidget {
  /// Creates a tool-result disclosure.
  ///
  /// Exactly one of [tool] / [toolWidget] and one of [title] / [titleWidget]
  /// must be supplied.
  const BeuiToolResult({
    required this.child,
    this.tool,
    this.toolWidget,
    this.title,
    this.titleWidget,
    this.meta,
    this.metaWidget,
    this.status = BeuiToolResultStatus.running,
    this.kind = BeuiToolResultKind.custom,
    this.icon,
    this.open,
    this.defaultOpen = true,
    this.onOpenChange,
    this.collapseOnComplete = true,
    this.keepActionsVisibleWhenCollapsed = true,
    this.maxHeight = 220,
    this.hiddenLineCount,
    this.copyText,
    this.onCopy,
    this.onRetry,
    this.copyLabel,
    this.copiedLabel,
    this.runAgainLabel,
    this.labels,
    super.key,
  }) : assert(
         tool == null || toolWidget == null,
         'Pass either tool or toolWidget, not both.',
       ),
       assert(
         tool != null || toolWidget != null,
         'Pass one of tool or toolWidget.',
       ),
       assert(
         title == null || titleWidget == null,
         'Pass either title or titleWidget, not both.',
       ),
       assert(
         title != null || titleWidget != null,
         'Pass one of title or titleWidget.',
       ),
       assert(
         meta == null || metaWidget == null,
         'Pass either meta or metaWidget, not both.',
       );

  /// Body content — typically [BeuiToolResultOutput] or custom widgets.
  final Widget child;

  /// Tool slug shown mono beside the title (e.g. `terminal.run`).
  ///
  /// This is the string that says *what ran*, so it is painted at full
  /// [BeuiColors.mutedForeground] rather than alpha-multiplied down to a
  /// decoration. For a non-text slug use [toolWidget].
  final String? tool;

  /// Widget form of [tool], for callers that need more than a string.
  final Widget? toolWidget;

  /// Primary header label.
  final String? title;

  /// Widget form of [title].
  final Widget? titleWidget;

  /// Compact trailing metadata next to the title (e.g. `"2.9s"`, `"429"`).
  final String? meta;

  /// Widget form of [meta].
  final Widget? metaWidget;

  /// Execution lifecycle (source `status`, default `running`).
  final BeuiToolResultStatus status;

  /// Kind icon when [icon] is null (source `kind`, default `custom`).
  final BeuiToolResultKind kind;

  /// Optional leading icon override (source `icon`). Defaults to a kind glyph.
  final Widget? icon;

  /// Controlled open state. When non-null, the widget does not hold internal
  /// open state (source `open`).
  final bool? open;

  /// Initial open state when uncontrolled (source `defaultOpen`, default true).
  /// See the `defaultOpen` policy note on [BeuiToolResult].
  final bool defaultOpen;

  /// Fired whenever open toggles (source `onOpenChange`).
  final ValueChanged<bool>? onOpenChange;

  /// Collapse the panel when status leaves `running` (source
  /// `collapseOnComplete`, default true).
  final bool collapseOnComplete;

  /// Keep Copy result / Run again mounted outside the collapsible panel, so
  /// they survive [collapseOnComplete] (default true) instead of vanishing
  /// with the panel at the exact moment the reader wants them. Pass false to
  /// nest the actions inside the panel instead.
  final bool keepActionsVisibleWhenCollapsed;

  /// Max viewport height in logical pixels (source `maxHeight`, default 220).
  final double maxHeight;

  /// Number of output lines hidden below the fold, for callers that already
  /// know it (a paginated log, a truncated server response).
  ///
  /// Null (the default) derives the count from the output text — the [code] of
  /// a [BeuiToolResultOutput] child, else [copyText] — against the measured
  /// viewport. Either way the cue only appears while the content actually
  /// overflows.
  final int? hiddenLineCount;

  /// Text written to the clipboard by the copy action (source `copyText`).
  final String? copyText;

  /// Optional override for the copy action (source `onCopy`). When null and
  /// [copyText] is set, the default is a clipboard write of [copyText].
  final FutureOr<void> Function()? onCopy;

  /// Optional retry handler — shows a "Run again" action (source `onRetry`).
  final VoidCallback? onRetry;

  /// Per-instance override for the copy action label. Falls back to
  /// [BeuiAgentStrings.copyResult].
  final String? copyLabel;

  /// Per-instance override for the copied confirmation. Falls back to
  /// [BeuiAgentStrings.copied].
  final String? copiedLabel;

  /// Per-instance override for the retry action label. Falls back to
  /// [BeuiAgentStrings.runAgain].
  final String? runAgainLabel;

  /// Per-instance overrides of the built-in strings, by key: `running`,
  /// `success`, `error`, `cancelled`, `copy`, `copied` and `retry`. The
  /// explicit [copyLabel], [copiedLabel] and [runAgainLabel] still win over
  /// them. They win over the app's `BeuiLocaleProvider` and the themed
  /// `BeuiAgentStrings`.
  final Map<String, String>? labels;

  @override
  State<BeuiToolResult> createState() => _BeuiToolResultState();
}

class _BeuiToolResultState extends State<BeuiToolResult>
    with BeuiInputModalityAware, SingleTickerProviderStateMixin {
  /// Shares the code block's and the diff's follower: scrolling away from the
  /// bottom pins the viewport and raises the same "jump to latest" pill,
  /// rather than yanking a reader who has scrolled up back down on every
  /// streamed chunk.
  late final BeuiLiveEdgeFollower _follow;

  /// Keeps the scroll view's element (and therefore its [ScrollPosition])
  /// alive across the overflow fade mounting and unmounting around it.
  final GlobalKey _viewportKey = GlobalKey();

  late bool _internalOpen;
  bool _copied = false;
  bool _copyHovered = false;
  bool _retryHovered = false;
  bool _copyPressed = false;
  bool _retryPressed = false;
  bool _copyFocused = false;
  bool _retryFocused = false;
  Timer? _copyTimer;

  /// Keyboard focus on the header toggle, for the pill's focus ring.
  bool _headerFocused = false;
  late BeuiToolResultStatus _previousStatus;
  late final AnimationController _spin;

  /// Whether the capped viewport has content below the fold.
  bool _overflowing = false;

  /// Lines still hidden below the fold, or null when nothing is.
  int? _hiddenLines;

  // What the live region says: the run and its status, each time the status
  // moves. A result that arrives finished is history, and is not announced.
  String _said = '';
  bool _statusMoved = false;

  bool get _running => widget.status == BeuiToolResultStatus.running;
  bool get _currentOpen => widget.open ?? _internalOpen;
  bool get _canCopy =>
      (widget.copyText?.isNotEmpty ?? false) || widget.onCopy != null;
  bool get _hasActions => _canCopy || widget.onRetry != null;

  /// The output text, when the widget can see it — the source of the hidden
  /// line count.
  String? get _outputText {
    final child = widget.child;
    if (child is BeuiToolResultOutput) return child.code;
    return widget.copyText;
  }

  @override
  void initState() {
    super.initState();
    _internalOpen = widget.defaultOpen;
    _previousStatus = widget.status;
    _statusMoved = _running;
    _follow = BeuiLiveEdgeFollower(
      onPinnedChanged: () {
        if (mounted) setState(() {});
      },
    )..attach();
    _spin = AnimationController(vsync: this, duration: _spinPeriod);
    if (_running) {
      _spin.repeat();
      _scheduleFollow();
    }
  }

  @override
  void didUpdateWidget(covariant BeuiToolResult oldWidget) {
    super.didUpdateWidget(oldWidget);

    // Status transitions drive open/collapse (source useEffect on status), per
    // the `defaultOpen` policy documented on the widget.
    if (widget.status != _previousStatus) {
      if (_previousStatus != BeuiToolResultStatus.running &&
          widget.status == BeuiToolResultStatus.running) {
        _follows(true);
      }
      if (_previousStatus == BeuiToolResultStatus.running &&
          widget.status != BeuiToolResultStatus.running &&
          widget.collapseOnComplete) {
        _follows(false);
      }
      _statusMoved = true;
      _previousStatus = widget.status;
    }

    final wasRunning = oldWidget.status == BeuiToolResultStatus.running;
    if (_running != wasRunning) {
      if (_running) {
        _spin.repeat();
      } else {
        _spin
          ..stop()
          ..value = 0;
      }
    }
    if (_running &&
        _currentOpen &&
        (widget.child != oldWidget.child ||
            widget.status != oldWidget.status)) {
      _scheduleFollow();
    }
  }

  @override
  void dispose() {
    _copyTimer?.cancel();
    _follow.dispose();
    _spin.dispose();
    super.dispose();
  }

  /// Opens or folds with the status. The caller hears of it after the frame, as
  /// it may be building now, and only when something changed.
  void _follows(bool next) {
    if (next == _currentOpen) return;
    if (widget.open == null) _internalOpen = next;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.onOpenChange?.call(next);
    });
  }

  void _setOpen(bool next) {
    if (widget.open == null && _internalOpen != next) {
      setState(() => _internalOpen = next);
    }
    widget.onOpenChange?.call(next);
  }

  void _toggle() => _setOpen(!_currentOpen);

  /// Follows the live edge, unless the reader has pinned the viewport by
  /// scrolling away. Only a *running* tool with an open panel follows at all —
  /// a settled result has no live edge to chase.
  void _scheduleFollow() {
    if (!_currentOpen || !_running) return;
    _follow.follow(context);
  }

  /// Recomputes the overflow cue. Converges after one extra frame — it only
  /// calls [setState] when a value actually changed, so scheduling it from
  /// every build cannot loop.
  void _syncOverflow() {
    if (!mounted) return;
    var overflowing = false;
    int? hidden;

    if (_follow.controller.hasClients) {
      final pos = _follow.controller.position;
      final remaining = pos.maxScrollExtent - pos.pixels;
      // Below the fold by more than half a pixel — anything less is rounding.
      overflowing = remaining > 0.5;
      if (overflowing) hidden = _hiddenLinesFor(pos);
    }

    if (overflowing != _overflowing || hidden != _hiddenLines) {
      setState(() {
        _overflowing = overflowing;
        _hiddenLines = hidden;
      });
    }
  }

  /// Lines below the fold, derived from the output text when it is available
  /// and from the scroll extent otherwise.
  ///
  /// Soft-wrapped lines count once, so this is an approximation for very long
  /// lines — a deliberate one: it matches what the reader would count.
  int? _hiddenLinesFor(ScrollMetrics pos) {
    final explicit = widget.hiddenLineCount;
    if (explicit != null) return explicit > 0 ? explicit : null;

    final lineHeight = _outputLineHeight;
    final text = _outputText;
    if (text != null) {
      final total = text.split('\n').length;
      final viewport =
          pos.viewportDimension - _outputPadding.top - _outputPadding.bottom;
      final shown = math.max(1, (viewport / lineHeight).floor());
      final scrolledPast = (pos.pixels / lineHeight).floor();
      final hidden = total - shown - scrolledPast;
      return hidden > 0 ? hidden : null;
    }

    final hidden = ((pos.maxScrollExtent - pos.pixels) / lineHeight).ceil();
    return hidden > 0 ? hidden : null;
  }

  Future<void> _handleCopy() async {
    try {
      final custom = widget.onCopy;
      if (custom != null) {
        await custom();
      } else if (widget.copyText != null) {
        await Clipboard.setData(ClipboardData(text: widget.copyText!));
      }
    } catch (_) {
      // A refused copy shows no confirmation: nothing was copied.
      return;
    }
    if (!mounted) return;
    // The copy confirmation was visual only. Flipping `_copied` swaps the
    // button's semantic label *and* turns it into a live region for the length
    // of the confirmation, so the label change is announced. The revert is not
    // announced, because `liveRegion` goes back to false with it.
    setState(() => _copied = true);
    _copyTimer?.cancel();
    _copyTimer = Timer(_copiedHold, () {
      if (mounted) setState(() => _copied = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = BeuiColors.resolve(context);
    final agent = BeuiAgentTheme.of(context);
    final strings = agent.strings;
    final reduce = MediaQuery.disableAnimationsOf(context);

    // Every status colour comes from the themeable role set. The
    // light-mode foregrounds there are the 700 tier, which clears 4.5:1.
    final statusPalette = agent
        .statusColorsFor(theme.brightness)
        .palette(_agentStatus(widget.status));
    final statusColor = statusPalette.foreground;
    final t = BeuiTranslator.of(
      context,
      'toolResult',
      beuiToolResultMessages,
      widget.labels,
    );
    final statusLabel = _resultText(
      t,
      widget.status.name,
      _statusLabel(widget.status, strings),
    );

    if (_statusMoved) {
      _statusMoved = false;
      _said = [?widget.title, statusLabel].join(', ');
    }

    SchedulerBinding.instance.addPostFrameCallback((_) => _syncOverflow());

    return DefaultTextStyle.merge(
      style: agent.typography.assistantBody,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final narrow =
              constraints.hasBoundedWidth &&
              constraints.maxWidth < _twoLineBreakpoint;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              BeuiAnnouncer(_said),
              _buildHeader(
                context,
                colors: colors,
                agent: agent,
                reduce: reduce,
                narrow: narrow,
                statusColor: statusColor,
                statusLabel: statusLabel,
              ),
              BeuiAgentDisclosureInternal(
                open: _currentOpen,
                reduce: reduce,
                child: _buildPanel(
                  context,
                  colors: colors,
                  agent: agent,
                  strings: strings,
                  reduce: reduce,
                ),
              ),
              if (widget.keepActionsVisibleWhenCollapsed && _hasActions)
                Padding(
                  padding: EdgeInsetsDirectional.only(
                    start: agent.layout.iconSize + agent.layout.rowGap,
                    top: 2,
                  ),
                  child: _buildActions(
                    context,
                    colors: colors,
                    agent: agent,
                    strings: strings,
                    reduce: reduce,
                  ),
                ),
            ],
          );
        },
      ),
    );
  }

  // -------------------------------------------------------------------------
  // Header
  // -------------------------------------------------------------------------

  Widget _buildHeader(
    BuildContext context, {
    required BeuiColors colors,
    required BeuiAgentTheme agent,
    required bool reduce,
    required bool narrow,
    required Color statusColor,
    required String statusLabel,
  }) {
    final gap = agent.layout.rowGap;

    final leading = SizedBox(
      width: agent.layout.iconSize,
      height: agent.layout.iconSize,
      child: Center(
        child:
            widget.icon ??
            Icon(
              _kindIcon(widget.kind, agent.icons),
              size: agent.layout.iconSize,
              color: colors.mutedForeground,
            ),
      ),
    );

    final title = _titleLabel(colors, agent);
    final meta = _metaLabel(colors, agent);
    final tool = _toolLabel(colors, agent);

    final status = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        BeuiIconSwap(
          id: widget.status,
          child: _StatusGlyph(
            status: widget.status,
            color: statusColor,
            reduce: reduce,
            spin: _spin,
          ),
        ),
        const SizedBox(width: 4),
        BeuiActionSwapText(
          value: widget.status.name,
          text: statusLabel,
          variant: BeuiActionSwapVariant.roll,
          style: agent.typography.metadata.copyWith(
            fontWeight: FontWeight.w500,
            color: statusColor,
          ),
        ),
      ],
    );

    final chevron = BeuiDisclosureChevron(
      open: _currentOpen,
      reduce: reduce,
      color: colors.mutedForeground,
    );

    final Widget content;
    if (narrow) {
      // Seven elements do not fit under 400px. Title + status lead; the
      // metadata and the slug drop to a second line, indented under the title.
      content = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              leading,
              SizedBox(width: gap),
              Expanded(child: title),
              SizedBox(width: gap),
              status,
              SizedBox(width: gap),
              chevron,
            ],
          ),
          if (meta != null || tool != null)
            Padding(
              padding: EdgeInsetsDirectional.only(
                start: agent.layout.iconSize + gap,
                top: 2,
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  ?meta,
                  if (meta != null && tool != null) SizedBox(width: gap),
                  if (tool != null) Flexible(child: tool),
                ],
              ),
            ),
        ],
      );
    } else {
      content = Row(
        children: [
          leading,
          SizedBox(width: gap),
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Flexible(child: title),
                if (meta != null) ...[SizedBox(width: gap), meta],
                SizedBox(width: gap),
                if (tool != null) Flexible(child: tool),
              ],
            ),
          ),
          SizedBox(width: gap),
          status,
          SizedBox(width: gap),
          chevron,
        ],
      );
    }

    // One merged node carrying the label, the button role, the expanded state
    // and the tap action. It is not live: its meta line can be a running clock.
    // The announcer above speaks the outcome.
    return MergeSemantics(
      child: Semantics(
        button: true,
        expanded: _currentOpen,
        child: BeuiMinHitTarget(
          minSize: kMinInteractiveDimension,
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              onTap: _toggle,
              // A pill, as the source header is `rounded-full`.
              borderRadius: BorderRadius.circular(999),
              // The ring shows for keyboard focus only, like `focus-visible`.
              onFocusChange: (focused) =>
                  setState(() => _headerFocused = focused && focusFromKeyboard),
              child: ConstrainedBox(
                // The whole header is the toggle, and it is a real
                // 48px-tall target rather than 36px plus hit slop, so the
                // semantics rect passes the tap-target guidelines too.
                constraints: const BoxConstraints(
                  minHeight: kMinInteractiveDimension,
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: BeuiFocusRing(
                    focused: _headerFocused,
                    borderRadius: BorderRadius.circular(999),
                    child: content,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// A swap-animated label: [text] wins over [custom] when both are given
  /// (matching each caller's own field-pair contract), styled with [style].
  Widget? _swapLabel(String? text, Widget? custom, TextStyle style) {
    if (text != null) {
      return BeuiActionSwapText(
        value: text,
        text: text,
        variant: BeuiActionSwapVariant.roll,
        style: style,
      );
    }
    if (custom == null) return null;
    return DefaultTextStyle.merge(style: style, child: custom);
  }

  Widget _titleLabel(BeuiColors colors, BeuiAgentTheme agent) {
    // 14 / w500 — the assistant body role plus medium weight. Full foreground:
    // the title is the primary string on the header.
    final style = agent.typography.assistantBody.copyWith(
      fontWeight: FontWeight.w500,
      color: colors.foreground,
    );
    // A widget always provides one of title / titleWidget.
    return _swapLabel(widget.title, widget.titleWidget, style)!;
  }

  Widget? _metaLabel(BeuiColors colors, BeuiAgentTheme agent) {
    // Un-multiplied mutedForeground. It was `@0.6`.
    final style = agent.typography.status.copyWith(
      color: colors.mutedForeground,
    );
    return _swapLabel(widget.meta, widget.metaWidget, style);
  }

  Widget? _toolLabel(BeuiColors colors, BeuiAgentTheme agent) {
    // The slug identifies *what ran*, so it gets the mono role at
    // full mutedForeground rather than 11px at `@0.55` (2.29:1).
    final style = agent.typography.mono.copyWith(color: colors.mutedForeground);
    return _swapLabel(widget.tool, widget.toolWidget, style);
  }

  // -------------------------------------------------------------------------
  // Panel
  // -------------------------------------------------------------------------

  Widget _buildPanel(
    BuildContext context, {
    required BeuiColors colors,
    required BeuiAgentTheme agent,
    required BeuiAgentStrings strings,
    required bool reduce,
  }) {
    Widget viewport = ConstrainedBox(
      constraints: BoxConstraints(maxHeight: widget.maxHeight),
      child: ScrollConfiguration(
        behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
        child: NotificationListener<ScrollNotification>(
          onNotification: (_) {
            _syncOverflow();
            return false;
          },
          child: SingleChildScrollView(
            // The ShaderMask below is mounted and unmounted as the
            // viewport starts and stops overflowing, which *re-parents* this
            // scroll view. Without a stable identity Flutter rebuilds the
            // element, and with it a fresh ScrollPosition at offset 0 — which
            // silently cancelled every follow animation the moment the fade
            // appeared. A GlobalKey moves the element instead of recreating it.
            key: _viewportKey,
            controller: _follow.controller,
            padding: _outputPadding,
            child: widget.child,
          ),
        ),
      ),
    );

    // A bottom fade over content that continues below the fold. Ported
    // from `agent_activity.dart`'s mask. Only mounted while the viewport
    // actually overflows, so it costs a saveLayer only when it earns one —
    // never over a fully visible, syntax-highlighted body.
    if (_overflowing) {
      viewport = ShaderMask(
        blendMode: BlendMode.dstIn,
        shaderCallback: (rect) {
          final h = rect.height <= 0 ? 1.0 : rect.height;
          final stop = (1 - _fadeExtent / h).clamp(0.5, 1.0);
          return LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: const [
              Color(0xFF000000),
              Color(0xFF000000),
              Color(0x00000000),
            ],
            stops: [0.0, stop, 1.0],
          ).createShader(rect);
        },
        child: viewport,
      );
    }

    // The way back to the live edge, stacked *outside* the ShaderMask so
    // the pill is not itself faded out by the overflow wash.
    viewport = Stack(
      children: [
        viewport,
        Positioned(
          right: 10,
          bottom: 8,
          child: BeuiJumpToLatest(
            visible: _running && _currentOpen && _follow.pinned,
            onTap: () => _follow.follow(context, force: true),
          ),
        ),
      ],
    );

    final hidden = _hiddenLines;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.muted.withValues(alpha: 0.8),
        borderRadius: agent.shapes.nested,
        // `structure.borderWidth` was dead in this cluster. One hairline
        // gives the nested panel the same edge treatment as its siblings.
        border: Border.all(
          color: colors.border,
          width: agent.structure.borderWidth,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          viewport,
          // Say how much is hidden. A fade alone reads as a styling
          // choice; a count reads as content.
          if (_overflowing && hidden != null)
            Padding(
              padding: EdgeInsets.fromLTRB(
                _outputPadding.left,
                0,
                _outputPadding.right,
                6,
              ),
              child: Text(
                // The same copy the code block and the diff use for the
                // same fact, through the same field.
                strings.hiddenLines(hidden),
                style: agent.typography.metadata.copyWith(
                  color: colors.mutedForeground,
                ),
              ),
            ),
          if (!widget.keepActionsVisibleWhenCollapsed && _hasActions)
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 0, 8, 6),
              child: _buildActions(
                context,
                colors: colors,
                agent: agent,
                strings: strings,
                reduce: reduce,
              ),
            ),
        ],
      ),
    );
  }

  // -------------------------------------------------------------------------
  // Actions
  // -------------------------------------------------------------------------

  Widget _buildActions(
    BuildContext context, {
    required BeuiColors colors,
    required BeuiAgentTheme agent,
    required BeuiAgentStrings strings,
    required bool reduce,
  }) {
    final t = BeuiTranslator.of(
      context,
      'toolResult',
      beuiToolResultMessages,
      widget.labels,
    );
    // The explicit per-instance labels win, then the messages map.
    final copiedLabel =
        widget.copiedLabel ?? _resultText(t, 'copied', strings.copied);
    final copyLabel =
        widget.copyLabel ?? _resultText(t, 'copy', strings.copyResult);
    final retryLabel =
        widget.runAgainLabel ?? _resultText(t, 'retry', strings.runAgain);

    return Row(
      children: [
        if (_canCopy)
          _ActionButton(
            label: _copied ? copiedLabel : copyLabel,
            // Announce the confirmation, not the idle label.
            liveRegion: _copied,
            pressed: _copyPressed,
            focused: _copyFocused,
            onFocus: (f) => setState(() => _copyFocused = f),
            hovered: _copyHovered,
            reduce: reduce,
            colors: colors,
            agent: agent,
            onHover: (h) => setState(() => _copyHovered = h),
            onPressed: (p) => setState(() => _copyPressed = p),
            onTap: _handleCopy,
            child: BeuiIconSwap(
              id: _copied,
              child: Icon(
                _copied ? agent.icons.copied : agent.icons.copy,
                size: 14,
                color: _copyHovered
                    ? colors.foreground
                    : colors.mutedForeground,
              ),
            ),
          ),
        // Real spacing between the buttons, so the 48px slop of one does
        // not overhang the other and steal its taps.
        if (_canCopy && widget.onRetry != null)
          SizedBox(width: agent.layout.actionSpacing),
        if (widget.onRetry != null)
          _ActionButton(
            label: retryLabel,
            pressed: _retryPressed,
            focused: _retryFocused,
            onFocus: (f) => setState(() => _retryFocused = f),
            hovered: _retryHovered,
            reduce: reduce,
            colors: colors,
            agent: agent,
            onHover: (h) => setState(() => _retryHovered = h),
            onPressed: (p) => setState(() => _retryPressed = p),
            onTap: widget.onRetry!,
            child: Icon(
              agent.icons.retry,
              size: 14,
              color: _retryHovered ? colors.foreground : colors.mutedForeground,
            ),
          ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Sub-widgets
// ---------------------------------------------------------------------------

class _StatusGlyph extends StatelessWidget {
  const _StatusGlyph({
    required this.status,
    required this.color,
    required this.reduce,
    required this.spin,
  });

  final BeuiToolResultStatus status;
  final Color color;
  final bool reduce;
  final AnimationController spin;

  @override
  Widget build(BuildContext context) {
    final icon = Icon(
      _statusIcon(status, BeuiAgentTheme.of(context).icons),
      size: 12,
      color: color,
    );
    if (status == BeuiToolResultStatus.running && !reduce) {
      return RotationTransition(turns: spin, child: icon);
    }
    return icon;
  }
}

/// A 48px icon action with a 28px painted chip.
///
/// The visual is unchanged from the source; the *box* is a full tap target so
/// the semantics rect clears the platform guidelines. Hit slop alone
/// would not — `BeuiMinHitTarget` widens hit testing, not the semantics node —
/// so the target is real and the chip is centred inside it.
class _ActionButton extends StatelessWidget {
  const _ActionButton({
    required this.label,
    this.liveRegion = false,
    required this.pressed,
    required this.hovered,
    required this.reduce,
    required this.colors,
    required this.agent,
    required this.onHover,
    required this.onPressed,
    required this.onTap,
    required this.child,
    this.focused = false,
    this.onFocus,
  });

  final String label;

  /// Announce [label] when it changes — used to voice "Copied".
  final bool liveRegion;
  final bool pressed;
  final bool hovered;
  final bool reduce;
  final BeuiColors colors;
  final BeuiAgentTheme agent;
  final ValueChanged<bool> onHover;
  final ValueChanged<bool> onPressed;
  final VoidCallback onTap;
  final Widget child;

  /// Keyboard focus, for the ring. Set by the parent from [onFocus].
  final bool focused;

  /// Reports keyboard focus (the focus-visible highlight).
  final ValueChanged<bool>? onFocus;

  @override
  Widget build(BuildContext context) {
    final pressTarget = (pressed && !reduce) ? _actionPressScale : 1.0;

    final chip = SingleMotionBuilder(
      value: pressTarget,
      motion: motionFor(context, beuiSpringPress, isMovement: true),
      builder: (context, scale, child) =>
          Transform.scale(scale: scale, child: child),
      child: AnimatedContainer(
        // Exit shorter than entrance.
        duration: hovered ? _hoverIn : _hoverOut,
        width: 28,
        height: 28,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          // A foreground tint, not muted: the output panel is already muted,
          // so a muted hover would not show on it.
          color: hovered
              ? colors.foreground.withValues(alpha: 0.06)
              : Colors.transparent,
          shape: BoxShape.circle,
        ),
        child: child,
      ),
    );

    // The tooltip merges what it holds into one node: name, role and action.
    return BeuiMinHitTarget(
      minSize: kMinInteractiveDimension,
      child: MergeSemantics(
        child: BeuiTooltip(
          content: Text(label),
          child: Semantics(
            button: true,
            label: label,
            liveRegion: liveRegion,
            child: MouseRegion(
              cursor: SystemMouseCursors.click,
              onEnter: (_) => onHover(true),
              onExit: (_) {
                onHover(false);
                onPressed(false);
              },
              child: BeuiFocusableDetector(
                mouseCursor: SystemMouseCursors.click,
                onShowFocusHighlight: onFocus,
                // Enter and Space press it, as a button does.
                actions: <Type, Action<Intent>>{
                  ActivateIntent: CallbackAction<ActivateIntent>(
                    onInvoke: (_) {
                      onTap();
                      return null;
                    },
                  ),
                },
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTapDown: (_) => onPressed(true),
                  onTapUp: (_) => onPressed(false),
                  onTapCancel: () => onPressed(false),
                  onTap: onTap,
                  child: SizedBox.square(
                    dimension: kMinInteractiveDimension,
                    child: Center(
                      child: BeuiFocusRing(
                        focused: focused,
                        borderRadius: BorderRadius.circular(999),
                        child: chip,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
