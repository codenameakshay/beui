import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../locale/beui_locale.dart';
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
import '_status_icon.dart';
import '_syntax.dart';
import '_viewport_follow.dart';
import 'tooltip.dart';

/// English strings for [BeuiFileDiff]. Override per instance with `labels`.
///
/// Namespace `fileDiff`, the same keys as the source's `fileDiffMessages`.
const Map<String, String> beuiFileDiffMessages = {
  'applying': 'Applying changes',
  'applied': 'Changes applied',
  'changes': 'File changes',
  'copy': 'Copy diff',
  'copied': 'Copied',
};

/// A translated string. Order: per-instance `labels`, the app's provider, the
/// themed [BeuiAgentStrings], then the English default.
String _diffText(BeuiTranslator t, String key, String themed) =>
    t.labels?[key] ?? t.provided?[key] ?? themed;

/// The five-block change bar (source `DIFFSTAT_BLOCKS`).
const _diffStatBlocks = 5;

/// A streamed line settles quickly: lines can arrive many times a second
/// (source `LINE_IN`).
const _lineIn = CurvedMotion(Duration(milliseconds: 180), beuiEaseOut);

/// Whether this is a touch platform, where the copy control is always shown:
/// there is no hover to reveal it (source `[@media(hover:none)]`).
bool get _touchFirst =>
    defaultTargetPlatform == TargetPlatform.iOS ||
    defaultTargetPlatform == TargetPlatform.android;

// ---------------------------------------------------------------------------
// Public types
// ---------------------------------------------------------------------------

/// Lifecycle of a [BeuiFileDiff] surface (source `FileDiffStatus`).
enum BeuiFileDiffStatus {
  /// Diff rows are still arriving; the viewport follows the live edge.
  streaming,

  /// Stream finished — shows the applied checkmark and may auto-collapse.
  complete,
}

/// Kind of change for a [BeuiFileDiffLine] (source `FileDiffLineType`).
enum BeuiFileDiffLineType {
  /// Newly introduced line (`+`).
  added,

  /// Deleted line (`−`).
  removed,

  /// Unchanged context line.
  context,
}

/// How a [BeuiFileDiff] handles lines wider than its viewport.
enum BeuiFileDiffWrap {
  /// Soft-wrap long lines onto the next row. Nothing is hidden, but line
  /// numbers stop lining up with visual rows.
  wrap,

  /// Keep one line per row and scroll horizontally — the desktop default, and
  /// the only mode in which a wide line can be read exactly as written.
  scroll,

  /// Wrap when the viewport is narrower than
  /// [BeuiFileDiff.wrapBreakpoint], scroll otherwise.
  ///
  /// The default. A phone-width bubble has roughly 260 logical pixels left for
  /// code after the gutters, which is about 30 characters of 12px mono; that is
  /// where horizontal scrolling stops being a convenience and starts being the
  /// only way to see the change.
  adaptive,
}

/// One row of a [BeuiFileDiff] — the Flutter port of the source's `FileDiffLine`.
@immutable
class BeuiFileDiffLine {
  /// Creates a diff row descriptor.
  const BeuiFileDiffLine({
    required this.id,
    required this.content,
    this.type = BeuiFileDiffLineType.context,
    this.oldLine,
    this.newLine,
  });

  /// Stable identity within the list (keys enter/exit).
  final String id;

  /// Change kind. Defaults to [BeuiFileDiffLineType.context].
  final BeuiFileDiffLineType type;

  /// 1-based line number in the original file (left gutter).
  final int? oldLine;

  /// 1-based line number in the new file (right gutter).
  final int? newLine;

  /// Raw source text for this row (no leading `+`/`-` prefix required).
  final String content;

  /// Whether this row represents an actual change (not context).
  bool get isChange => type != BeuiFileDiffLineType.context;
}

/// A gap between two rendered rows — unchanged lines the consumer did not send.
///
/// Derived, not supplied: [BeuiFileDiff] infers a hunk boundary whenever two
/// consecutive rows' line numbers are discontinuous, which needs no change to
/// [BeuiFileDiffLine] at all.
@immutable
class BeuiFileDiffHunkGap {
  /// Creates a gap descriptor.
  const BeuiFileDiffHunkGap({
    required this.hiddenCount,
    required this.before,
    required this.after,
  });

  /// How many unchanged lines are missing between [before] and [after].
  final int hiddenCount;

  /// The last row rendered above the gap.
  final BeuiFileDiffLine before;

  /// The first row rendered below the gap.
  final BeuiFileDiffLine after;
}

// ---------------------------------------------------------------------------
// Motion tokens
// ---------------------------------------------------------------------------

const _spinPeriod = Duration(milliseconds: 900);
const _copyFeedback = Duration(milliseconds: 1600);

// Tailwind emerald / rose for change counts and gutters.
const _emerald600 = Color(0xFF009966);
const _emerald400 = Color(0xFF00D492);
const _rose600 = Color(0xFFEC003F);
const _rose400 = Color(0xFFFF637E);
const _emerald500 = Color(0xFF00BC7D);
const _rose500 = Color(0xFFFF2056);

// The source's `bg-emerald-500/10` and `bg-rose-500/10`, with a 2px edge: a
// tint alone melts into the panel.
const double _rowTintAlpha = 0.10;

// Unicode minus (source `−`), not ASCII hyphen.
const _minus = '−';

// ---------------------------------------------------------------------------
// BeuiFileDiff
// ---------------------------------------------------------------------------

/// A syntax-highlighted file change disclosure with progressive rows, dual
/// line numbers, live change counts, smooth following while streaming, and
/// optional collapse on complete — the Flutter port of beUI's agent
/// `file-diff`.
///
/// **Highlighting.** The source uses Shiki via `AgentCode`. This port uses the
/// shared lightweight tokeniser in `_syntax.dart`, the same one
/// [BeuiCodeBlock] uses. It previously carried its own forked copy, which had
/// drifted far enough to paint added lines in the *deletion* red.
///
/// **Wide lines.** One row per line with horizontal scroll by default. Wrapping
/// and adaptive wrapping are opt-in through [wrap]. The widget used to ellipsise instead, which
/// hid the end of exactly the lines a reviewer needs to see.
///
/// **Motion.** Chevron rotates on [beuiSpringSwap]; presses scale to 0.97 on
/// [beuiSpringPress]; the disclosure is the shared
/// [BeuiAgentDisclosureInternal] (220ms open / 140ms close, and a real
/// cross-fade under reduced motion rather than a hard cut). While
/// [BeuiFileDiffStatus.streaming] the viewport follows the live edge until the
/// reader scrolls away from it. Transitioning streaming → complete with
/// [collapseOnComplete] closes the panel; resuming streaming re-opens it.
///
/// **API mapping** (source → Flutter):
/// * `file` → [file] ([String]) / [fileWidget] ([Widget])
/// * `lines` → [lines]
/// * `status` → [status]
/// * `open` / `defaultOpen` / `onOpenChange` / `collapseOnComplete` → same
/// * `maxHeight` / `language` / `copyText` / `onCopy` → same
class BeuiFileDiff extends StatefulWidget {
  /// Creates a file-diff disclosure surface.
  ///
  /// Supply the header label through [file] (a path) or [fileWidget].
  const BeuiFileDiff({
    required this.lines,
    this.file,
    this.fileWidget,
    this.status = BeuiFileDiffStatus.streaming,
    this.open,
    this.defaultOpen = true,
    this.onOpenChange,
    this.collapseOnComplete = true,
    this.maxHeight = 220,
    this.language = BeuiCodeLanguage.typescript,
    this.wrap = BeuiFileDiffWrap.scroll,
    this.wrapBreakpoint = 480,
    this.copyText,
    this.copyable = true,
    this.onCopy,
    this.onExpandContext,
    this.emptyPlaceholder,
    this.labels,
    super.key,
  }) : assert(
         file != null || fileWidget != null,
         'BeuiFileDiff needs a header label: pass file (a path String) or '
         'fileWidget (a Widget).',
       );

  /// File path shown in the header, as plain text.
  ///
  /// Middle-truncated when it does not fit, so the basename — the part that
  /// identifies *which* file — always survives. End-ellipsis turned
  /// `src/components/button.tsx` into `src/compon…`.
  final String? file;

  /// File label shown in the header, as an arbitrary widget
  /// (source `file: ReactNode`). Wins over [file] when both are set, and is
  /// rendered verbatim — truncation is the caller's business.
  final Widget? fileWidget;

  /// Diff rows, top to bottom. Progressive streaming is achieved by growing
  /// this list over time (source preview slices visible rows).
  final List<BeuiFileDiffLine> lines;

  /// Streaming vs complete chrome (source `status`, default `streaming`).
  final BeuiFileDiffStatus status;

  /// Controlled open state. When non-null the disclosure is *controlled* —
  /// keep it in sync via [onOpenChange]. Leave null for uncontrolled.
  final bool? open;

  /// Initial open state in the uncontrolled case (ignored when [open] is set).
  final bool defaultOpen;

  /// Called with the new open state on every toggle / auto-collapse / re-open.
  final ValueChanged<bool>? onOpenChange;

  /// When true (default), auto-collapses on streaming → complete and re-opens
  /// when status returns to streaming (source `collapseOnComplete`).
  ///
  /// The copy control belongs to the disclosed body. Pass `false` to keep
  /// both the finished rows and their copy control visible after completion.
  final bool collapseOnComplete;

  /// Max viewport height in logical pixels (source `maxHeight`, default 220).
  final double maxHeight;

  /// Language for the lightweight highlighter (source `language`).
  final BeuiCodeLanguage language;

  /// How lines wider than the viewport are handled. Defaults to
  /// [BeuiFileDiffWrap.scroll], matching the source's single-line rows.
  ///
  /// Matches [BeuiCodeBlock.wrap] semantics: wrapping keeps everything on
  /// screen, scrolling keeps one line per row.
  final BeuiFileDiffWrap wrap;

  /// Viewport width below which [BeuiFileDiffWrap.adaptive] wraps, in logical
  /// pixels. Defaults to 480.
  final double wrapBreakpoint;

  /// Text written to the clipboard when the copy control is pressed.
  ///
  /// Defaults to the diff the widget already holds, serialised as a unified
  /// diff body (`+` / `-` / space prefixes, ASCII so it pastes into `git
  /// apply`). Supply this only to override that.
  final String? copyText;

  /// Whether the copy control is shown at all (default `true`). Still shown
  /// when [onCopy] is non-null even if this is false.
  final bool copyable;

  /// Optional override for the copy action. Prefer this when you need custom
  /// side-effects; otherwise [copyText] is written to the system clipboard.
  final FutureOr<void> Function()? onCopy;

  /// Called when the reader activates an "expand N hidden lines" separator.
  ///
  /// [BeuiFileDiff] can *detect* a context gap from discontinuous line numbers,
  /// but it cannot invent the lines that fill it — only the consumer has the
  /// file. Wire this up and grow [lines] in response to make gaps expandable;
  /// leave it null and gaps render as a static, honest marker instead of
  /// pretending the diff is contiguous.
  final void Function(BeuiFileDiffHunkGap gap)? onExpandContext;

  /// Shown in place of the row list when [lines] is empty and the diff is not
  /// streaming. Defaults to a muted "No changes in this file".
  final Widget? emptyPlaceholder;

  /// Per-instance overrides of the built-in strings, by key: `applying`,
  /// `applied`, `changes`, `copy` and `copied`. They win over the app's
  /// `BeuiLocaleProvider` and the themed `BeuiAgentStrings`.
  final Map<String, String>? labels;

  @override
  State<BeuiFileDiff> createState() => _BeuiFileDiffState();
}

class _BeuiFileDiffState extends State<BeuiFileDiff>
    with SingleTickerProviderStateMixin {
  late bool _internalOpen = widget.defaultOpen;
  late final BeuiLiveEdgeFollower _follow;
  late final AnimationController _spin;
  bool _copied = false;
  Timer? _copyTimer;

  /// Pointer over the diff body, which reveals the copy control.
  bool _bodyHovered = false;

  /// Lines already present when the diff mounted. They are simply shown; only
  /// lines that arrive later ease in.
  late final Set<String> _initialIds;

  /// Anchors for change-to-change navigation, keyed by line id.
  final Map<String, GlobalKey> _changeKeys = <String, GlobalKey>{};
  int _changeCursor = -1;

  // Whether this diff was seen streaming. One that arrives finished is history,
  // and is not announced.
  bool _streamed = false;

  bool get _isControlled => widget.open != null;
  bool get _currentOpen => widget.open ?? _internalOpen;
  bool get _streaming => widget.status == BeuiFileDiffStatus.streaming;
  bool get _canCopy => widget.copyable || widget.onCopy != null;
  bool get _isEmpty => widget.lines.isEmpty && !_streaming;

  int get _additions =>
      widget.lines.where((l) => l.type == BeuiFileDiffLineType.added).length;

  int get _deletions =>
      widget.lines.where((l) => l.type == BeuiFileDiffLineType.removed).length;

  List<BeuiFileDiffLine> get _changes =>
      widget.lines.where((l) => l.isChange).toList(growable: false);

  @override
  void initState() {
    super.initState();
    _initialIds = {for (final line in widget.lines) line.id};
    _streamed = _streaming;
    _follow = BeuiLiveEdgeFollower(
      onPinnedChanged: () {
        if (mounted) setState(() {});
      },
    )..attach();
    _spin = AnimationController(vsync: this, duration: _spinPeriod);
    if (_streaming) {
      _spin.repeat();
      _scheduleFollow();
    }
  }

  @override
  void didUpdateWidget(covariant BeuiFileDiff oldWidget) {
    super.didUpdateWidget(oldWidget);
    _streamed = _streamed || _streaming;

    // Auto open/collapse on status transitions (source useEffect).
    // Use oldWidget.status (Flutter's update edge) rather than a mirrored ref —
    // a local previous-status field can desync when GlobalKey reparents State.
    final prev = oldWidget.status;
    final next = widget.status;
    if (prev != BeuiFileDiffStatus.streaming &&
        next == BeuiFileDiffStatus.streaming) {
      _openFromWidgetUpdate(true);
    } else if (prev == BeuiFileDiffStatus.streaming &&
        next == BeuiFileDiffStatus.complete &&
        widget.collapseOnComplete) {
      _openFromWidgetUpdate(false);
    }

    if (_streaming != (oldWidget.status == BeuiFileDiffStatus.streaming)) {
      if (_streaming) {
        _spin.repeat();
      } else {
        _spin
          ..stop()
          ..value = 0;
      }
    }

    // On every update, as the source does: the last line may have grown, or the
    // caller may have added to the same list. At the end already, it does
    // nothing.
    _scheduleFollow();
    if (_changeCursor >= _changes.length) _changeCursor = -1;
  }

  @override
  void dispose() {
    _copyTimer?.cancel();
    _follow.dispose();
    _spin.dispose();
    super.dispose();
  }

  /// Auto open/collapse on a status transition, called from
  /// [didUpdateWidget]. That runs as part of the in-flight rebuild the parent
  /// already triggered, so mutating the field directly (no `setState`) is
  /// picked up by the imminent build; wrapping it in `setState` here would
  /// assert.
  void _openFromWidgetUpdate(bool next) {
    if (next == _currentOpen) return;
    if (!_isControlled) _internalOpen = next;
    // After the frame: the parent may be building now.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.onOpenChange?.call(next);
    });
  }

  /// User-driven open/collapse (tap, keyboard). Always outside a build, so it
  /// always needs `setState` to schedule one.
  void _setOpen(bool next) {
    if (next == _currentOpen) return;
    if (!_isControlled) setState(() => _internalOpen = next);
    widget.onOpenChange?.call(next);
  }

  void _toggle() => _setOpen(!_currentOpen);

  void _scheduleFollow() {
    if (!mounted) return;
    if (!_currentOpen || !_streaming) return;
    _follow.follow(context);
  }

  /// The clipboard payload: the caller's override, or the diff serialised as a
  /// unified diff body so consumers never have to re-derive what we already
  /// hold.
  String get _resolvedCopyText {
    final override = widget.copyText;
    if (override != null) return override;
    return widget.lines
        .map((line) {
          final prefix = switch (line.type) {
            BeuiFileDiffLineType.added => '+',
            // ASCII hyphen, not the U+2212 the header renders: this string is
            // meant to survive a paste into `git apply`.
            BeuiFileDiffLineType.removed => '-',
            BeuiFileDiffLineType.context => ' ',
          };
          return '$prefix${line.content}';
        })
        .join('\n');
  }

  /// Shows "Copied" only once the copy has worked: a throwing [BeuiFileDiff.onCopy]
  /// or a refused clipboard write leaves the control as it was.
  Future<void> _handleCopy() async {
    try {
      final custom = widget.onCopy;
      if (custom != null) {
        await custom();
      } else {
        await Clipboard.setData(ClipboardData(text: _resolvedCopyText));
      }
    } catch (_) {
      return;
    }
    if (!mounted) return;
    setState(() => _copied = true);
    _copyTimer?.cancel();
    _copyTimer = Timer(_copyFeedback, () {
      if (mounted) setState(() => _copied = false);
    });
  }

  /// Moves the viewport to the next / previous changed row.
  void _stepChange(int direction) {
    final changes = _changes;
    if (changes.isEmpty) return;
    if (!_currentOpen) _setOpen(true);
    final nextCursor = _changeCursor < 0
        ? (direction > 0 ? 0 : changes.length - 1)
        : (_changeCursor + direction) % changes.length;
    _changeCursor = nextCursor < 0 ? changes.length - 1 : nextCursor;
    final target = changes[_changeCursor];
    final reduce = MediaQuery.disableAnimationsOf(context);
    // Stepping is an explicit reader action; it should not be undone by the
    // stream yanking the viewport back a frame later, so it pins.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final anchor = _changeKeys[target.id]?.currentContext;
      if (anchor == null) return;
      unawaited(
        Scrollable.ensureVisible(
          anchor,
          alignment: 0.2,
          duration: reduce ? Duration.zero : const Duration(milliseconds: 220),
          curve: beuiEaseOut,
        ),
      );
    });
    setState(() {});
  }

  Widget _resolveFile(BeuiColors colors) {
    final style = TextStyle(
      fontFamily: 'monospace',
      fontFamilyFallback: const [
        'Menlo',
        'Monaco',
        'Consolas',
        'Courier New',
        'monospace',
      ],
      fontSize: 12,
      // Tailwind's default `tracking-normal`. Set explicitly: without it the
      // span inherits Material's bodySmall/bodyMedium letterSpacing (0.25),
      // which widens every mono line by 0.25px per character.
      letterSpacing: 0,
      color: colors.foreground.withValues(alpha: 0.8),
      height: 16 / 12, // text-xs default leading-4
    );

    if (widget.fileWidget != null) {
      return DefaultTextStyle(
        style: style,
        overflow: TextOverflow.ellipsis,
        maxLines: 1,
        child: widget.fileWidget!,
      );
    }
    final path = widget.file ?? '';
    return _MiddleTruncatedText(text: path, style: style);
  }

  /// The copy control, floating in the body's top-right corner (source
  /// `absolute top-1.5 right-1.5`). It shows on hover or keyboard focus, always
  /// on touch, and stays while "Copied" is up.
  Widget _copyControl(BeuiColors colors, BeuiTranslator t) {
    final agent = BeuiAgentTheme.of(context);
    return _DiffCopyControl(
      copied: _copied,
      copyLabel: _diffText(t, 'copy', agent.strings.copyDiff),
      copiedLabel: _diffText(t, 'copied', agent.strings.copied),
      copyIcon: agent.icons.copy,
      copiedIcon: agent.icons.copied,
      colors: colors,
      revealed: _bodyHovered || _touchFirst,
      onPressed: () => unawaited(_handleCopy()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = BeuiColors.resolve(context);
    final reduce = MediaQuery.disableAnimationsOf(context);
    final isLight = theme.brightness == Brightness.light;
    final palette = BeuiSyntaxPalette.of(theme.brightness);
    final addColor = isLight ? _emerald600 : _emerald400;
    final delColor = isLight ? _rose600 : _rose400;
    final t = BeuiTranslator.of(
      context,
      'fileDiff',
      beuiFileDiffMessages,
      widget.labels,
    );

    _follow.syncMetrics();

    // Prune anchors for rows that are gone, so a long-running stream does not
    // leak a GlobalKey per line it ever rendered.
    final changes = _changes;
    final liveChangeIds = {for (final c in changes) c.id};
    _changeKeys.removeWhere((id, _) => !liveChangeIds.contains(id));
    for (final change in changes) {
      _changeKeys.putIfAbsent(change.id, GlobalKey.new);
    }

    // Navigation earns its place only when the changes cannot all be on screen
    // at once — below that the reader can just look.
    final lineHeight = MediaQuery.textScalerOf(
      context,
    ).scale(_DiffLines.lineHeight);
    final contentHeight = widget.lines.length * lineHeight;
    final showChangeNav =
        changes.length > 1 && contentHeight > widget.maxHeight;

    final surface = Color.lerp(colors.background, colors.muted, 0.8)!;

    return Semantics(
      container: true,
      label: _diffText(t, 'changes', 'File changes'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          // Speaks the status only. A live header would read its counts again
          // for every line that streams in.
          BeuiAnnouncer(
            !_streamed
                ? ''
                : _streaming
                ? _diffText(t, 'applying', 'Applying changes')
                : _diffText(t, 'applied', 'Changes applied'),
          ),
          _Header(
            open: _currentOpen,
            streaming: _streaming,
            file: _resolveFile(colors),
            formatCount: (value) => t.formatNumber?.call(value) ?? '$value',
            applyingLabel: _diffText(t, 'applying', 'Applying changes'),
            appliedLabel: _diffText(t, 'applied', 'Changes applied'),
            additions: _additions,
            deletions: _deletions,
            addColor: addColor,
            delColor: delColor,
            colors: colors,
            reduce: reduce,
            spin: _spin,
            onToggle: _toggle,
            showChangeNav: showChangeNav,
            changeCount: changes.length,
            changeCursor: _changeCursor,
            onPreviousChange: () => _stepChange(-1),
            onNextChange: () => _stepChange(1),
          ),
          BeuiAgentDisclosureInternal(
            open: _currentOpen,
            reduce: reduce,
            child: Padding(
              padding: const EdgeInsetsDirectional.only(
                start: 24,
                top: 6,
              ), // pl-6 pt-1.5
              // `overflow-hidden rounded-xl`: the tinted rows clip to the
              // corner, not paint square over it.
              child: Container(
                clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(
                  color: surface,
                  borderRadius: BorderRadius.circular(12), // rounded-xl
                ),
                child: MouseRegion(
                  onEnter: (_) => setState(() => _bodyHovered = true),
                  onExit: (_) => setState(() => _bodyHovered = false),
                  child: Stack(
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (_isEmpty)
                            _EmptyDiff(
                              colors: colors,
                              placeholder: widget.emptyPlaceholder,
                            )
                          else
                            ConstrainedBox(
                              constraints: BoxConstraints(
                                maxHeight: widget.maxHeight,
                              ),
                              child: Stack(
                                children: [
                                  ScrollConfiguration(
                                    behavior: ScrollConfiguration.of(
                                      context,
                                    ).copyWith(scrollbars: false),
                                    child: SingleChildScrollView(
                                      controller: _follow.controller,
                                      // Code reads left to right in any
                                      // language.
                                      child: Directionality(
                                        textDirection: TextDirection.ltr,
                                        child: LayoutBuilder(
                                          builder: (context, viewport) {
                                            final shouldWrap = switch (widget
                                                .wrap) {
                                              BeuiFileDiffWrap.wrap => true,
                                              BeuiFileDiffWrap.scroll => false,
                                              BeuiFileDiffWrap.adaptive =>
                                                viewport.maxWidth.isFinite &&
                                                    viewport.maxWidth <
                                                        widget.wrapBreakpoint,
                                            };
                                            final rows = _DiffLines(
                                              lines: widget.lines,
                                              language: widget.language,
                                              palette: palette,
                                              colors: colors,
                                              addColor: addColor,
                                              delColor: delColor,
                                              wrap: shouldWrap,
                                              changeKeys: _changeKeys,
                                              initialIds: _initialIds,
                                              onExpandContext:
                                                  widget.onExpandContext,
                                            );
                                            if (shouldWrap) return rows;
                                            // Mirrors the code block: the row track is
                                            // at least as wide as the viewport, so the
                                            // change tints fill the whole row instead
                                            // of stopping at the end of the text.
                                            return SingleChildScrollView(
                                              scrollDirection: Axis.horizontal,
                                              child: ConstrainedBox(
                                                constraints: BoxConstraints(
                                                  minWidth: viewport.maxWidth,
                                                ),
                                                child: IntrinsicWidth(
                                                  child: rows,
                                                ),
                                              ),
                                            );
                                          },
                                        ),
                                      ),
                                    ),
                                  ),
                                  Positioned(
                                    left: 0,
                                    right: 0,
                                    bottom: 0,
                                    child: BeuiHiddenContentFooter(
                                      extentBelow: _follow.extentBelow,
                                      rowExtent: lineHeight,
                                      surface: surface,
                                    ),
                                  ),
                                  Positioned(
                                    right: 10,
                                    bottom: 8,
                                    child: BeuiJumpToLatest(
                                      visible: _streaming && _follow.pinned,
                                      onTap: () =>
                                          _follow.follow(context, force: true),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
                      if (_canCopy)
                        Positioned(
                          top: 6, // top-1.5
                          right: 6, // right-1.5
                          child: _copyControl(colors, t),
                        ),
                    ],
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

/// The diff's copy button: a labelled round button that presses to 0.95, swaps
/// its icon, and announces "Copied" through a live region once the copy has
/// worked. It is revealed by [revealed] (the pointer is over the body, or touch)
/// or by its own hover or keyboard focus, and it stays up while "Copied" is.
class _DiffCopyControl extends StatefulWidget {
  const _DiffCopyControl({
    required this.copied,
    required this.copyLabel,
    required this.copiedLabel,
    required this.copyIcon,
    required this.copiedIcon,
    required this.colors,
    required this.revealed,
    required this.onPressed,
  });

  final bool copied;
  final String copyLabel;
  final String copiedLabel;
  final IconData copyIcon;
  final IconData copiedIcon;
  final BeuiColors colors;
  final bool revealed;
  final VoidCallback onPressed;

  @override
  State<_DiffCopyControl> createState() => _DiffCopyControlState();
}

class _DiffCopyControlState extends State<_DiffCopyControl> {
  bool _hovered = false;
  bool _pressed = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final reduce = MediaQuery.disableAnimationsOf(context);
    final colors = widget.colors;
    final label = widget.copied ? widget.copiedLabel : widget.copyLabel;
    final visible = widget.copied || widget.revealed || _hovered || _focused;
    return MergeSemantics(
      child: BeuiTooltip(
        content: Text(label),
        child: BeuiMinHitTarget(
          child: Semantics(
            container: true,
            button: true,
            // Live only while the confirmation is up: the swap to "Copied" is
            // spoken once.
            liveRegion: widget.copied,
            label: label,
            child: MouseRegion(
              cursor: SystemMouseCursors.click,
              onEnter: (_) => setState(() => _hovered = true),
              onExit: (_) => setState(() {
                _hovered = false;
                _pressed = false;
              }),
              child: BeuiFocusableDetector(
                mouseCursor: SystemMouseCursors.click,
                onShowFocusHighlight: (v) {
                  if (mounted) setState(() => _focused = v);
                },
                actions: <Type, Action<Intent>>{
                  ActivateIntent: CallbackAction<ActivateIntent>(
                    onInvoke: (_) {
                      widget.onPressed();
                      return null;
                    },
                  ),
                },
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTapDown: (_) => setState(() => _pressed = true),
                  onTapUp: (_) => setState(() => _pressed = false),
                  onTapCancel: () => setState(() => _pressed = false),
                  onTap: widget.onPressed,
                  child: SingleMotionBuilder(
                    value: (_pressed && !reduce) ? 0.95 : 1.0,
                    motion: motionFor(
                      context,
                      beuiSpringPress,
                      isMovement: true,
                    ),
                    builder: (context, scale, child) =>
                        Transform.scale(scale: scale, child: child),
                    child: BeuiFocusRing(
                      focused: _focused,
                      borderRadius: BorderRadius.circular(999),
                      child: AnimatedOpacity(
                        duration: const Duration(milliseconds: 150),
                        opacity: visible ? 1 : 0,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: colors.background,
                            shape: BoxShape.circle,
                            border: Border.all(color: colors.border),
                          ),
                          child: SizedBox.square(
                            dimension: 28,
                            child: Center(
                              child: BeuiIconSwap(
                                id: widget.copied,
                                child: Icon(
                                  widget.copied
                                      ? widget.copiedIcon
                                      : widget.copyIcon,
                                  size: 14,
                                  color: _hovered
                                      ? colors.foreground
                                      : colors.mutedForeground,
                                ),
                              ),
                            ),
                          ),
                        ),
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

/// Five blocks split between additions and deletions, so the size and shape of
/// the change reads at a glance (source `DiffStat`). The counts beside it carry
/// the numbers, so this is decoration to assistive technology.
class _DiffStat extends StatelessWidget {
  const _DiffStat({required this.additions, required this.deletions});

  final int additions;
  final int deletions;

  @override
  Widget build(BuildContext context) {
    final total = additions + deletions;
    if (total == 0) return const SizedBox.shrink();
    final added = (additions / total * _diffStatBlocks).round();
    return ExcludeSemantics(
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < _diffStatBlocks; i++) ...[
            if (i > 0) const SizedBox(width: 2), // gap-0.5
            AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              width: 6, // size-1.5
              height: 6,
              decoration: BoxDecoration(
                color: i < added ? _emerald500 : _rose500,
                borderRadius: BorderRadius.circular(2), // rounded-[2px]
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Eases one streamed line in: opacity only, because a line that moves fights
/// the auto-scroll that follows the stream. Lines present at mount are not
/// wrapped in this, so they are simply shown.
class _LineFadeIn extends StatefulWidget {
  const _LineFadeIn({required this.child, super.key});

  final Widget child;

  @override
  State<_LineFadeIn> createState() => _LineFadeInState();
}

class _LineFadeInState extends State<_LineFadeIn>
    with SingleTickerProviderStateMixin {
  late final SingleMotionController _enter;

  /// Once in, the line drops its Opacity, which would hold a layer for as long
  /// as the diff is on screen.
  bool _landed = false;

  @override
  void initState() {
    super.initState();
    _enter = SingleMotionController(
      vsync: this,
      motion: _lineIn,
      initialValue: 0,
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _enter.animateTo(1).then((_) {
        if (mounted) setState(() => _landed = true);
      }, onError: (_) {});
    });
  }

  @override
  void dispose() {
    _enter.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_landed) return widget.child;
    return AnimatedBuilder(
      animation: _enter,
      builder: (context, child) =>
          Opacity(opacity: _enter.value.clamp(0.0, 1.0), child: child),
      child: widget.child,
    );
  }
}

/// Empty-state body — a finished diff that touched nothing.
class _EmptyDiff extends StatelessWidget {
  const _EmptyDiff({required this.colors, required this.placeholder});

  final BeuiColors colors;
  final Widget? placeholder;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 16),
      child: Align(
        alignment: AlignmentDirectional.centerStart,
        child: DefaultTextStyle.merge(
          style: TextStyle(
            fontSize: 12,
            height: 16 / 12,
            letterSpacing: 0,
            color: colors.mutedForeground,
          ),
          child: placeholder ?? const Text('No changes in this file'),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Middle truncation
// ---------------------------------------------------------------------------

/// Text that drops characters from the *middle* rather than the end.
///
/// Package-private for now: it is a genuinely reusable primitive, but the
/// public surface stays as small as the audit's findings require.
///
/// For a path, the tail is the part that identifies the file, so an
/// end-ellipsis destroys exactly the information the label exists to carry
/// (`src/components/button.tsx` → `src/compon…`). This keeps the basename whole
/// and eats into the directories instead
/// (`src/components/button.tsx` → `src/…/button.tsx`).
class _MiddleTruncatedText extends StatelessWidget {
  /// Creates a middle-truncating label.
  const _MiddleTruncatedText({required this.text, required this.style});

  /// The full string. Also the semantics label, so assistive technology hears
  /// the whole path however it is painted.
  final String text;

  /// Text style. Must be fully resolved — the measurement uses it directly.
  final TextStyle style;

  /// Replacement for the elided middle.
  static const String ellipsis = '…';

  /// The index the tail starts at: the last path separator, so the basename
  /// survives. Falls back to the last third of a separator-less string.
  int _tailStart() {
    final slash = text.lastIndexOf('/');
    if (slash >= 0 && slash < text.length - 1) return slash;
    return (text.length * 2 / 3).floor();
  }

  double _widthOf(String value, BuildContext context) {
    final painter = TextPainter(
      text: TextSpan(
        text: value,
        style: DefaultTextStyle.of(context).style.merge(style),
      ),
      maxLines: 1,
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
    )..layout();
    final width = painter.width;
    painter.dispose();
    return width;
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: text,
      child: ExcludeSemantics(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final maxWidth = constraints.maxWidth;
            if (!maxWidth.isFinite ||
                text.isEmpty ||
                _widthOf(text, context) <= maxWidth) {
              return Text(
                text,
                style: style,
                maxLines: 1,
                softWrap: false,
                overflow: TextOverflow.clip,
              );
            }

            final tail = text.substring(_tailStart());
            // Binary search the longest head that still fits alongside the
            // ellipsis and the whole tail. O(log n) layouts, and only when the
            // label actually overflows.
            var low = 0;
            var high = _tailStart();
            var best = 0;
            while (low <= high) {
              final mid = (low + high) ~/ 2;
              final candidate = '${text.substring(0, mid)}$ellipsis$tail';
              if (_widthOf(candidate, context) <= maxWidth) {
                best = mid;
                low = mid + 1;
              } else {
                high = mid - 1;
              }
            }

            // Never cut an emoji in half.
            if (best > 0 && (text.codeUnitAt(best - 1) & 0xFC00) == 0xD800) {
              best--;
            }
            final head = text.substring(0, best);
            return Text(
              '$head$ellipsis$tail',
              style: style,
              maxLines: 1,
              softWrap: false,
              // The tail itself can still be wider than the box on a very
              // narrow viewport; clip rather than re-ellipsise it.
              overflow: TextOverflow.clip,
            );
          },
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Header
// ---------------------------------------------------------------------------

class _Header extends StatefulWidget {
  const _Header({
    required this.open,
    required this.streaming,
    required this.file,
    required this.formatCount,
    required this.applyingLabel,
    required this.appliedLabel,
    required this.additions,
    required this.deletions,
    required this.addColor,
    required this.delColor,
    required this.colors,
    required this.reduce,
    required this.spin,
    required this.onToggle,
    required this.showChangeNav,
    required this.changeCount,
    required this.changeCursor,
    required this.onPreviousChange,
    required this.onNextChange,
  });

  final bool open;
  final bool streaming;
  final Widget file;
  final String Function(int value) formatCount;
  final String applyingLabel;
  final String appliedLabel;
  final int additions;
  final int deletions;
  final Color addColor;
  final Color delColor;
  final BeuiColors colors;
  final bool reduce;
  final AnimationController spin;
  final VoidCallback onToggle;
  final bool showChangeNav;
  final int changeCount;
  final int changeCursor;
  final VoidCallback onPreviousChange;
  final VoidCallback onNextChange;

  @override
  State<_Header> createState() => _HeaderState();
}

class _HeaderState extends State<_Header> {
  bool _focused = false;
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final colors = widget.colors;
    final chevronColor = (_hovered || _focused)
        ? colors.mutedForeground
        : colors.mutedForeground.withValues(alpha: 0.45);

    String count(int n, String what) => '$n $what${n == 1 ? '' : 's'}';
    final toggle = Semantics(
      button: true,
      expanded: widget.open,
      label:
          '${count(widget.additions, 'addition')}, '
          '${count(widget.deletions, 'deletion')}. '
          '${widget.open ? 'Collapse' : 'Expand'} file diff',
      child: BeuiFocusableDetector(
        onShowFocusHighlight: (v) {
          if (mounted) setState(() => _focused = v);
        },
        onShowHoverHighlight: (v) {
          if (mounted) setState(() => _hovered = v);
        },
        mouseCursor: SystemMouseCursors.click,
        actions: <Type, Action<Intent>>{
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              widget.onToggle();
              return null;
            },
          ),
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onToggle,
          // Ring painted outside layout, in the dedicated focusRing role: the
          // old in-decoration `colors.ring` border was a 1.3:1 hairline token
          // doing a focus indicator's job.
          child: BeuiFocusRing(
            focused: _focused,
            // A pill: the source header is `rounded-full`, and so is its ring.
            borderRadius: BorderRadius.circular(999),
            child: Container(
              constraints: const BoxConstraints(minHeight: 36), // min-h-9
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                children: [
                  ExcludeSemantics(
                    child: Icon(
                      BeuiAgentTheme.of(context).icons.file,
                      size: 16,
                      color: colors.mutedForeground,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(child: widget.file),
                  if (widget.additions > 0 || widget.deletions > 0) ...[
                    const SizedBox(width: 8),
                    if (widget.additions > 0)
                      Text(
                        semanticsLabel: '',
                        '+${widget.formatCount(widget.additions)}',
                        style: TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 12,
                          height: 16 / 12,
                          letterSpacing: 0, // tracking-normal
                          fontFeatures: const [FontFeature.tabularFigures()],
                          color: widget.addColor,
                        ),
                      ),
                    if (widget.additions > 0 && widget.deletions > 0)
                      const SizedBox(width: 8),
                    if (widget.deletions > 0)
                      Text(
                        semanticsLabel: '',
                        '$_minus${widget.formatCount(widget.deletions)}',
                        style: TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 12,
                          height: 16 / 12,
                          letterSpacing: 0, // tracking-normal
                          fontFeatures: const [FontFeature.tabularFigures()],
                          color: widget.delColor,
                        ),
                      ),
                    const SizedBox(width: 8),
                    _DiffStat(
                      additions: widget.additions,
                      deletions: widget.deletions,
                    ),
                  ],
                  const SizedBox(width: 8),
                  SizedBox(
                    width: 16,
                    height: 16,
                    child: Center(
                      // The status glyph swaps, a blur and scale, as one icon
                      // morphing from applying to applied.
                      child: BeuiIconSwap(
                        id: widget.streaming,
                        child: BeuiStreamingStatusIcon(
                          icon: widget.streaming
                              ? LucideIcons.loader_circle
                              : LucideIcons.check,
                          streaming: widget.streaming,
                          reduce: widget.reduce,
                          color: colors.mutedForeground.withValues(alpha: 0.6),
                          spin: widget.spin,
                          semanticLabel: widget.streaming
                              ? widget.applyingLabel
                              : widget.appliedLabel,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8), // gap-2
                  BeuiDisclosureChevron(
                    open: widget.open,
                    reduce: widget.reduce,
                    color: chevronColor,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );

    return Row(
      children: [
        Expanded(child: toggle),
        if (widget.showChangeNav) ...[
          _HeaderAction(
            icon: LucideIcons.chevron_up,
            label: widget.changeCursor < 0
                ? 'Go to last change of ${widget.changeCount}'
                : 'Previous change, ${widget.changeCursor + 1} of '
                      '${widget.changeCount}',
            colors: colors,
            onTap: widget.onPreviousChange,
          ),
          _HeaderAction(
            icon: LucideIcons.chevron_down,
            label: widget.changeCursor < 0
                ? 'Go to first change of ${widget.changeCount}'
                : 'Next change, ${widget.changeCursor + 1} of '
                      '${widget.changeCount}',
            colors: colors,
            onTap: widget.onNextChange,
          ),
        ],
      ],
    );
  }
}

/// A 28px icon control in the diff header, with the full interactive contract:
/// semantics, keyboard activation, a visible focus ring, a 44px hit target, a
/// click cursor, and the library's 0.97 press scale.
class _HeaderAction extends StatefulWidget {
  const _HeaderAction({
    required this.icon,
    required this.label,
    required this.colors,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final BeuiColors colors;
  final VoidCallback onTap;

  @override
  State<_HeaderAction> createState() => _HeaderActionState();
}

class _HeaderActionState extends State<_HeaderAction> {
  bool _hovered = false;
  bool _pressed = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final colors = widget.colors;
    final reduce = MediaQuery.disableAnimationsOf(context);

    // BeuiMinHitTarget sits outermost: every proxy between it and the pointer
    // is sized to the 28px paint, and a RenderBox refuses a hit outside its own
    // size, so slop nested any deeper is unreachable.
    return BeuiMinHitTarget(
      child: Semantics(
        container: true,
        button: true,
        label: widget.label,
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          onEnter: (_) => setState(() => _hovered = true),
          onExit: (_) => setState(() {
            _hovered = false;
            _pressed = false;
          }),
          child: BeuiFocusableDetector(
            mouseCursor: SystemMouseCursors.click,
            onShowFocusHighlight: (v) {
              if (mounted) setState(() => _focused = v);
            },
            actions: <Type, Action<Intent>>{
              ActivateIntent: CallbackAction<ActivateIntent>(
                onInvoke: (_) {
                  widget.onTap();
                  return null;
                },
              ),
            },
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapDown: (_) => setState(() => _pressed = true),
              onTapUp: (_) => setState(() => _pressed = false),
              onTapCancel: () => setState(() => _pressed = false),
              onTap: widget.onTap,
              child: SingleMotionBuilder(
                value: (_pressed && !reduce) ? 0.97 : 1.0,
                motion: motionFor(context, beuiSpringPress, isMovement: true),
                builder: (context, scale, child) =>
                    Transform.scale(scale: scale, child: child),
                child: BeuiFocusRing(
                  focused: _focused,
                  borderRadius: BorderRadius.circular(6),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 150),
                    width: 28,
                    height: 28,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: _hovered
                          ? colors.background.withValues(alpha: 0.7)
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Icon(
                      widget.icon,
                      size: 14,
                      color: _hovered
                          ? colors.foreground
                          : colors.mutedForeground,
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

// ---------------------------------------------------------------------------
// Diff lines
// ---------------------------------------------------------------------------

class _DiffLines extends StatelessWidget {
  const _DiffLines({
    required this.lines,
    required this.language,
    required this.palette,
    required this.colors,
    required this.addColor,
    required this.delColor,
    required this.wrap,
    required this.changeKeys,
    required this.onExpandContext,
    required this.initialIds,
  });

  /// Ids of the lines present at mount. Only the others ease in.
  final Set<String> initialIds;

  final List<BeuiFileDiffLine> lines;
  final BeuiCodeLanguage language;
  final BeuiSyntaxPalette palette;
  final BeuiColors colors;
  final Color addColor;
  final Color delColor;
  final bool wrap;
  final Map<String, GlobalKey> changeKeys;
  final void Function(BeuiFileDiffHunkGap gap)? onExpandContext;

  static const _gutterW = 36.0; // 2.25rem
  static const _markerW = 16.0; // 1rem

  /// One rendered row, matching the code block's `leading-5`.
  static const lineHeight = 20.0;
  static const _fontSize = 12.0;

  /// Unchanged lines missing between [a] and [b], or 0 when they are
  /// contiguous (or when there is not enough information to tell).
  static int gapBetween(BeuiFileDiffLine a, BeuiFileDiffLine b) {
    // Additions have no old-file number and deletions have no new-file one, so
    // compare on whichever axis both rows are anchored to.
    final aOld = a.oldLine;
    final bOld = b.oldLine;
    if (aOld != null && bOld != null) return math.max(0, bOld - aOld - 1);
    final aNew = a.newLine;
    final bNew = b.newLine;
    if (aNew != null && bNew != null) return math.max(0, bNew - aNew - 1);
    return 0;
  }

  @override
  Widget build(BuildContext context) {
    final baseStyle = TextStyle(
      fontFamily: 'monospace',
      fontFamilyFallback: const [
        'Menlo',
        'Monaco',
        'Consolas',
        'Courier New',
        'monospace',
      ],
      fontSize: _fontSize,
      // Tailwind `tracking-normal`; see _resolveFile for why this is explicit.
      letterSpacing: 0,
      height: lineHeight / _fontSize,
      color: palette.base,
    );
    final gutterStyle = baseStyle.copyWith(
      color: colors.mutedForeground.withValues(alpha: 0.4),
      fontFeatures: const [FontFeature.tabularFigures()],
    );

    final children = <Widget>[];
    for (var i = 0; i < lines.length; i++) {
      final line = lines[i];
      if (i > 0) {
        final hidden = gapBetween(lines[i - 1], line);
        if (hidden > 0) {
          children.add(
            _HunkSeparator(
              key: ValueKey<String>('gap-${lines[i - 1].id}-${line.id}'),
              gap: BeuiFileDiffHunkGap(
                hiddenCount: hidden,
                before: lines[i - 1],
                after: line,
              ),
              colors: colors,
              baseStyle: baseStyle,
              onExpand: onExpandContext,
            ),
          );
        }
      }
      final row = _DiffLineRow(
        key: ValueKey<String>(line.id),
        line: line,
        tokens: beuiHighlightLine(line.content, language, palette),
        baseStyle: baseStyle,
        gutterStyle: gutterStyle,
        addColor: addColor,
        delColor: delColor,
        wrap: wrap,
      );
      // A line that arrives after mount eases in. The first lines are shown.
      final shown = initialIds.contains(line.id)
          ? row
          : _LineFadeIn(key: ValueKey<String>(line.id), child: row);
      final anchor = changeKeys[line.id];
      children.add(
        anchor == null ? shown : KeyedSubtree(key: anchor, child: shown),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: children,
    );
  }
}

/// The `@@`-equivalent: unchanged lines the consumer did not send.
///
/// Static text when [onExpand] is null, a button when it is not.
class _HunkSeparator extends StatefulWidget {
  const _HunkSeparator({
    required this.gap,
    required this.colors,
    required this.baseStyle,
    required this.onExpand,
    super.key,
  });

  final BeuiFileDiffHunkGap gap;
  final BeuiColors colors;
  final TextStyle baseStyle;
  final void Function(BeuiFileDiffHunkGap gap)? onExpand;

  @override
  State<_HunkSeparator> createState() => _HunkSeparatorState();
}

class _HunkSeparatorState extends State<_HunkSeparator> {
  bool _hovered = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final colors = widget.colors;
    final count = widget.gap.hiddenCount;
    final expandable = widget.onExpand != null;
    // Pluralization is the theme's problem, not a `count == 1 ? …` here —
    // languages with more than two plural forms cannot be served by a ternary.
    final strings = BeuiAgentTheme.of(context).strings;
    final text = expandable
        ? strings.expandHiddenLines(count)
        : strings.hiddenLinesCollapsed(count);

    final body = DecoratedBox(
      decoration: BoxDecoration(
        color: _hovered && expandable
            ? colors.foreground.withValues(alpha: 0.05)
            : colors.foreground.withValues(alpha: 0.02),
        border: Border(
          top: BorderSide(color: colors.foreground.withValues(alpha: 0.06)),
          bottom: BorderSide(color: colors.foreground.withValues(alpha: 0.06)),
        ),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: _DiffLines.lineHeight),
        child: Row(
          children: [
            SizedBox(
              width: MediaQuery.textScalerOf(
                context,
              ).scale(_DiffLines._gutterW * 2 + _DiffLines._markerW),
              child: Text(
                '⋯',
                textAlign: TextAlign.center,
                style: widget.baseStyle.copyWith(
                  color: colors.mutedForeground.withValues(alpha: 0.75),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: Text(
                text,
                style: widget.baseStyle.copyWith(
                  color: colors.mutedForeground,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ],
        ),
      ),
    );

    if (!expandable) {
      return Semantics(label: strings.hiddenLinesCollapsed(count), child: body);
    }

    // The band paints 20px tall — half the 44px floor. The slop wrapper is
    // OUTERMOST because every box below it (Semantics, MouseRegion,
    // FocusableActionDetector) is sized to the paint and would reject an
    // out-of-bounds pointer before this widget ever saw it. Width already
    // clears the floor, so only the vertical overhang is doing work.
    //
    // The overhang is asymmetric in practice, and knowingly so: diff rows paint
    // their change tint through a hit-opaque box, and Flutter tests later
    // siblings first, so the row *below* claims the downward slop while the row
    // above yields the upward one. The reachable target is the 20px band plus
    // 12px above it — past WCAG 2.5.8 AA's 24px, short of the AAA 44px. Closing
    // the rest would mean growing the band's paint, which is a diff-rhythm and
    // source-fidelity change this fix is not licensed to make.
    return BeuiMinHitTarget(
      child: Semantics(
        button: true,
        label: text,
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          onEnter: (_) => setState(() => _hovered = true),
          onExit: (_) => setState(() => _hovered = false),
          child: BeuiFocusableDetector(
            mouseCursor: SystemMouseCursors.click,
            onShowFocusHighlight: (v) {
              if (mounted) setState(() => _focused = v);
            },
            actions: <Type, Action<Intent>>{
              ActivateIntent: CallbackAction<ActivateIntent>(
                onInvoke: (_) {
                  widget.onExpand!(widget.gap);
                  return null;
                },
              ),
            },
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => widget.onExpand!(widget.gap),
              child: BeuiFocusRing(focused: _focused, child: body),
            ),
          ),
        ),
      ),
    );
  }
}

class _DiffLineRow extends StatelessWidget {
  const _DiffLineRow({
    required this.line,
    required this.tokens,
    required this.baseStyle,
    required this.gutterStyle,
    required this.addColor,
    required this.delColor,
    required this.wrap,
    super.key,
  });

  final BeuiFileDiffLine line;
  final List<BeuiSyntaxToken> tokens;
  final TextStyle baseStyle;
  final TextStyle gutterStyle;
  final Color addColor;
  final Color delColor;
  final bool wrap;

  @override
  Widget build(BuildContext context) {
    final type = line.type;
    final bg = switch (type) {
      BeuiFileDiffLineType.added => _emerald500.withValues(
        alpha: _rowTintAlpha,
      ),
      BeuiFileDiffLineType.removed => _rose500.withValues(alpha: _rowTintAlpha),
      BeuiFileDiffLineType.context => null,
    };
    final marker = switch (type) {
      BeuiFileDiffLineType.added => '+',
      BeuiFileDiffLineType.removed => _minus,
      BeuiFileDiffLineType.context => '',
    };
    final markerColor = switch (type) {
      BeuiFileDiffLineType.added => addColor,
      BeuiFileDiffLineType.removed => delColor,
      BeuiFileDiffLineType.context => gutterStyle.color ?? Colors.transparent,
    };

    final spans = tokens.isEmpty
        ? <InlineSpan>[const TextSpan(text: ' ')]
        : [
            for (final t in tokens)
              TextSpan(
                text: t.text,
                style: TextStyle(color: t.color),
              ),
          ];

    final code = Text.rich(
      TextSpan(style: baseStyle, children: spans),
      softWrap: wrap,
      // Never `ellipsis`. Truncating the end of a changed line hides the part
      // that changed — the single P0 this component carried.
      overflow: wrap ? TextOverflow.visible : TextOverflow.clip,
    );

    final paddedCode = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6),
      child: code,
    );

    final scale = MediaQuery.textScalerOf(context).scale;
    final row = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: wrap ? MainAxisSize.max : MainAxisSize.min,
      children: [
        SizedBox(
          width: scale(_DiffLines._gutterW),
          child: Padding(
            padding: const EdgeInsets.only(right: 8),
            child: Text(
              line.oldLine?.toString() ?? '',
              // A long number may use the gap. It must not take a line.
              softWrap: false,
              overflow: TextOverflow.visible,
              textAlign: TextAlign.right,
              style: gutterStyle,
            ),
          ),
        ),
        SizedBox(
          width: scale(_DiffLines._gutterW),
          child: Padding(
            padding: const EdgeInsets.only(right: 8),
            child: Text(
              line.newLine?.toString() ?? '',
              softWrap: false,
              overflow: TextOverflow.visible,
              textAlign: TextAlign.right,
              style: gutterStyle,
            ),
          ),
        ),
        SizedBox(
          width: scale(_DiffLines._markerW),
          child: Text(
            marker,
            textAlign: TextAlign.center,
            style: baseStyle.copyWith(color: markerColor),
          ),
        ),
        if (wrap) Expanded(child: paddedCode) else paddedCode,
      ],
    );

    if (bg == null) return row;
    // The source's `shadow-[inset_2px_0_0_…]`: a full-strength leading edge
    // painted over the row. It costs no layout, so the text does not move.
    final edge = switch (type) {
      BeuiFileDiffLineType.added => _emerald500,
      BeuiFileDiffLineType.removed => _rose500,
      BeuiFileDiffLineType.context => null,
    };
    return ColoredBox(
      color: bg,
      child: Stack(
        children: [
          row,
          if (edge != null)
            Positioned.directional(
              textDirection: Directionality.of(context),
              start: 0,
              top: 0,
              bottom: 0,
              width: 2,
              child: ColoredBox(color: edge),
            ),
        ],
      ),
    );
  }
}
