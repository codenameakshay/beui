import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../locale/beui_locale.dart';
import '../theme/beui_agent_theme.dart';
import '../theme/beui_colors.dart';
import '../tokens/icons.dart';
import '../tokens/motion.dart';
import '_engine.dart';
import '_focus_ring.dart';
import '_focusable_detector.dart';
import '_hit_target.dart';
import '_icon_swap.dart';
import '_status_icon.dart';
import '_syntax.dart';
import '_viewport_follow.dart';
import 'action_swap.dart';
import 'tooltip.dart';

// `BeuiCodeLanguage` moved to `_syntax.dart` — the language enum belongs with
// the tokenizer, and keeping it here forced an import cycle once the shared
// highlighter landed. Re-exported so the public API is unchanged: consumers
// and the barrel still see it on this library.
export '_syntax.dart' show BeuiCodeLanguage;

/// English strings for [BeuiCodeBlock]. Override per instance with `labels`.
///
/// Namespace `codeBlock`, the same keys as the source's `codeBlockMessages`.
const Map<String, String> beuiCodeBlockMessages = {
  'writing': 'Writing',
  'ready': 'Ready',
  'copy': 'Copy code',
  'copied': 'Copied',
};

/// A translated string. Order: per-instance `labels`, the app's provider, the
/// themed [BeuiAgentStrings], then the English default.
String _codeText(BeuiTranslator t, String key, String themed) =>
    t.labels?[key] ?? t.provided?[key] ?? themed;

// ---------------------------------------------------------------------------
// Types
// ---------------------------------------------------------------------------

/// Lifecycle of a [BeuiCodeBlock] surface (source `CodeBlockStatus`).
enum BeuiCodeBlockStatus {
  /// Content is still being written; the viewport follows the live edge.
  streaming,

  /// Stream finished — shows the ready checkmark.
  complete,
}

/// How long the copied confirmation holds, in milliseconds (source `use-copy`).
const _copiedHold = Duration(milliseconds: 1600);

// ---------------------------------------------------------------------------
// BeuiCodeBlock
// ---------------------------------------------------------------------------

/// A syntax-highlighted code surface with stable streaming updates, line
/// numbers, focused lines, smooth following, and copy feedback — the Flutter
/// port of beUI's agent `CodeBlock`.
///
/// **Highlighting.** The source uses Shiki (`github-light/dark-high-contrast`).
/// This port uses the shared lightweight tokeniser in `_syntax.dart` (keywords,
/// strings, comments, numbers) so the package stays free of heavy highlighting
/// dependencies. Visual fidelity is reduced relative to Shiki; structure
/// (chrome, streaming follow, focus lines, copy feedback) matches the source.
///
/// **Motion.** The status icon swaps with a blur and scale ([BeuiIconSwap]); the
/// copy button presses to 0.95 on [beuiSpringPress] and swaps its icon too. The
/// status text rolls. While [BeuiCodeBlockStatus.streaming], the viewport follows
/// the live edge *until the reader scrolls away from it*, at which point
/// following stops and a "Jump to latest" pill appears. The loader spins while
/// writing.
///
/// **Copy.** The copied state shows only once the copy has worked: a throwing
/// [onCopy] or a refused clipboard write leaves the button as it was.
///
/// **Hidden content.** The viewport caps at [maxHeight] with scrollbars off, to
/// match the source. A bottom fade plus an "N more lines" count make the
/// remainder discoverable rather than silently clipped.
///
/// **API mapping** (source → Flutter):
/// * `code` → [code]
/// * `language` → [language] ([BeuiCodeLanguage])
/// * `filename` → [filename] ([String]) / [filenameWidget] ([Widget])
/// * `status` → [status]
/// * `showLineNumbers` / `highlightLines` / `maxHeight` / `wrap` / `copyable` → same
/// * `onCopy` → [onCopy]
/// * `labels` → [labels]
class BeuiCodeBlock extends StatefulWidget {
  /// Creates a code block surface.
  const BeuiCodeBlock({
    required this.code,
    this.language = BeuiCodeLanguage.typescript,
    this.filename,
    this.filenameWidget,
    this.status = BeuiCodeBlockStatus.complete,
    this.showLineNumbers = true,
    this.highlightLines = const [],
    this.maxHeight = 280,
    this.wrap = false,
    this.copyable = true,
    this.onCopy,
    this.emptyPlaceholder,
    this.labels,
    super.key,
  });

  /// Full source text rendered inside the block.
  final String code;

  /// Language label + highlighter (source `language`, default `typescript`).
  final BeuiCodeLanguage language;

  /// Optional filename shown in the chrome bar, as plain text. Pass a widget
  /// through [filenameWidget] instead.
  final String? filename;

  /// Optional filename shown in the chrome bar, as an arbitrary widget
  /// (source `filename?: ReactNode`). Wins over [filename] when both are set.
  final Widget? filenameWidget;

  /// Streaming vs complete chrome (source `status`, default `complete`).
  final BeuiCodeBlockStatus status;

  /// Whether to paint 1-based line numbers in a gutter (default `true`).
  final bool showLineNumbers;

  /// 1-based line numbers to highlight (source `highlightLines`).
  ///
  /// Rendered as a 10% tint and a 2px leading edge in full blue: the wash alone
  /// measured 1.08:1 against the code surface, which is not a cue.
  final List<int> highlightLines;

  /// Max viewport height in logical pixels (source `maxHeight`, default 280).
  final double maxHeight;

  /// Soft-wrap long lines instead of horizontal scroll (source `wrap`).
  final bool wrap;

  /// Show the copy button (source `copyable`, default `true`). Still shown when
  /// [onCopy] is non-null even if this is false — matching the source
  /// `copyable || onCopy` gate.
  final bool copyable;

  /// Optional override for the copy action. Defaults to clipboard write of
  /// [code]. The copied state shows once it has succeeded.
  final FutureOr<void> Function()? onCopy;

  /// Shown in place of the line list when [code] is empty and the block is not
  /// streaming. Defaults to a muted "No code to show".
  ///
  /// Without this an empty block rendered a single blank numbered line — a
  /// gutter `1` next to nothing, which reads as a bug rather than a state.
  final Widget? emptyPlaceholder;

  /// Per-instance overrides of the built-in strings, by key: `writing`,
  /// `ready`, `copy` and `copied`. They win over the app's `BeuiLocaleProvider`
  /// and the themed `BeuiAgentStrings`.
  final Map<String, String>? labels;

  @override
  State<BeuiCodeBlock> createState() => _BeuiCodeBlockState();
}

class _BeuiCodeBlockState extends State<BeuiCodeBlock>
    with SingleTickerProviderStateMixin {
  late final BeuiLiveEdgeFollower _follow;
  bool _copied = false;
  Timer? _copyTimer;
  late final AnimationController _spin;

  bool get _streaming => widget.status == BeuiCodeBlockStatus.streaming;
  bool get _showCopy => widget.copyable || widget.onCopy != null;

  /// True when there is nothing to render but the stream has finished.
  bool get _isEmpty => widget.code.isEmpty && !_streaming;

  @override
  void initState() {
    super.initState();
    _follow = BeuiLiveEdgeFollower(
      onPinnedChanged: () {
        if (mounted) setState(() {});
      },
    )..attach();
    _spin = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );
    if (_streaming) {
      _spin.repeat();
      _scheduleFollow();
    }
  }

  @override
  void didUpdateWidget(covariant BeuiCodeBlock oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_streaming != (oldWidget.status == BeuiCodeBlockStatus.streaming)) {
      if (_streaming) {
        _spin.repeat();
      } else {
        _spin
          ..stop()
          ..value = 0;
      }
    }
    if (_streaming &&
        (widget.code != oldWidget.code || widget.status != oldWidget.status)) {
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

  void _scheduleFollow() {
    if (!mounted) return;
    _follow.follow(context);
  }

  /// Runs the copy and shows the confirmation only once it has worked. A
  /// missing clipboard, a refused write or a throwing [BeuiCodeBlock.onCopy]
  /// leaves the button as it was rather than claiming a copy that never
  /// happened.
  Future<void> _handleCopy() async {
    try {
      final custom = widget.onCopy;
      if (custom != null) {
        await custom();
      } else {
        await Clipboard.setData(ClipboardData(text: widget.code));
      }
    } catch (_) {
      return;
    }
    if (!mounted) return;
    setState(() => _copied = true);
    _copyTimer?.cancel();
    _copyTimer = Timer(_copiedHold, () {
      if (mounted) setState(() => _copied = false);
    });
  }

  /// Resolves the chrome-bar filename across the typed pair and the deprecated
  /// untyped slot, newest API first.
  Widget? _resolveFilename() {
    if (widget.filenameWidget != null) return widget.filenameWidget;
    if (widget.filename != null) return Text(widget.filename!);
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = BeuiColors.resolve(context);
    final agent = BeuiAgentTheme.of(context);
    final reduce = MediaQuery.disableAnimationsOf(context);
    final palette = BeuiSyntaxPalette.of(theme.brightness);
    final highlight = widget.highlightLines.toSet();
    final t = BeuiTranslator.of(
      context,
      'codeBlock',
      beuiCodeBlockMessages,
      widget.labels,
    );
    final copyLabel = _codeText(t, 'copy', agent.strings.copyCode);
    final copiedLabel = _codeText(t, 'copied', agent.strings.copied);

    final lines = widget.code.split('\n');

    // Keep the hidden-content cue honest as the content grows.
    _follow.syncMetrics();

    // Status chrome colours: blue while writing, emerald when ready.
    const writingBlue = Color(0xFF155DFC); // blue-600
    const writingBlueDark = Color(0xFF51A2FF); // blue-400
    const readyGreen = Color(0xFF009966); // emerald-600
    const readyGreenDark = Color(0xFF00D492); // emerald-400
    final isLight = theme.brightness == Brightness.light;
    final statusColor = _streaming
        ? (isLight ? writingBlue : writingBlueDark)
        : (isLight ? readyGreen : readyGreenDark);

    final filename = _resolveFilename();
    final surface = Color.alphaBlend(
      colors.muted.withValues(alpha: 0.8),
      colors.background,
    );

    return Semantics(
      container: true,
      liveRegion: _streaming,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: colors.muted.withValues(alpha: 0.8),
          borderRadius: agent.shapes.card, // rounded-2xl
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            // ----- chrome bar -----
            ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 40),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Row(
                  children: [
                    // Everything before the status takes the free room, which
                    // keeps the status and the copy button at the end.
                    Expanded(
                      child: LayoutBuilder(
                        builder: (context, bar) => Row(
                          children: [
                            ExcludeSemantics(
                              child: Icon(
                                agent.icons.file,
                                size: 14,
                                color: colors.mutedForeground.withValues(
                                  alpha: 0.7,
                                ),
                              ),
                            ),
                            if (filename != null) ...[
                              const SizedBox(width: 10),
                              Flexible(
                                child: DefaultTextStyle(
                                  style: TextStyle(
                                    fontFamily: 'monospace',
                                    fontFamilyFallback: const [
                                      'Menlo',
                                      'Monaco',
                                      'Consolas',
                                      'Courier New',
                                    ],
                                    fontSize: 12,
                                    // Tailwind `tracking-normal`. Explicit because an
                                    // unset letterSpacing inherits Material's body
                                    // styles (0.25), widening every mono line.
                                    letterSpacing: 0,
                                    color: colors.foreground.withValues(
                                      alpha: 0.8,
                                    ),
                                    height:
                                        16 / 12, // text-xs default leading-4
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                  maxLines: 1,
                                  child: filename,
                                ),
                              ),
                            ],
                            const SizedBox(width: 10),
                            // Scales down rather than overflowing the bar at large
                            // text scales: the chrome is fixed-height.
                            ConstrainedBox(
                              // On a very narrow card it gives half the room to the name.
                              constraints: BoxConstraints(
                                maxWidth: math.min(
                                  96,
                                  math.max(0, bar.maxWidth - 34) / 2,
                                ),
                              ),
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: AlignmentDirectional.centerStart,
                                child: Text(
                                  widget.language.label.toUpperCase(),
                                  maxLines: 1,
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w500,
                                    letterSpacing:
                                        0.25, // tracking-wide (0.025em @ 11px)
                                    // Un-multiplied: which language a block is in is
                                    // information, and at 0.55 alpha it measured 2.3:1.
                                    color: colors.mutedForeground,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    BeuiIconSwap(
                      id: _streaming,
                      child: BeuiStreamingStatusIcon(
                        icon: _streaming
                            ? LucideIcons.loader_circle
                            : LucideIcons.check,
                        size: 12,
                        streaming: _streaming,
                        reduce: reduce,
                        color: statusColor,
                        spin: _spin,
                      ),
                    ),
                    const SizedBox(width: 4),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 96),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: AlignmentDirectional.centerEnd,
                        child: BeuiActionSwapText(
                          value: _streaming ? 'writing' : 'ready',
                          text: _streaming ? t('writing') : t('ready'),
                          variant: BeuiActionSwapVariant.roll,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w500,
                            letterSpacing: 0, // tracking-normal
                            color: statusColor,
                          ),
                        ),
                      ),
                    ),
                    if (_showCopy) ...[
                      const SizedBox(width: 10), // gap-2.5
                      _CopyControl(
                        copied: _copied,
                        copyLabel: copyLabel,
                        copiedLabel: copiedLabel,
                        copyIcon: agent.icons.copy,
                        copiedIcon: agent.icons.copied,
                        background: colors.background,
                        foreground: colors.foreground,
                        muted: colors.mutedForeground,
                        onPressed: () => unawaited(_handleCopy()),
                      ),
                    ],
                  ],
                ),
              ),
            ),

            // ----- code viewport -----
            DecoratedBox(
              decoration: BoxDecoration(
                border: Border(
                  top: BorderSide(
                    color: colors.foreground.withValues(alpha: 0.06),
                  ),
                ),
              ),
              child: ConstrainedBox(
                constraints: BoxConstraints(maxHeight: widget.maxHeight),
                child: _isEmpty
                    ? _EmptyCode(
                        colors: colors,
                        placeholder: widget.emptyPlaceholder,
                      )
                    : Stack(
                        children: [
                          ScrollConfiguration(
                            behavior: ScrollConfiguration.of(
                              context,
                            ).copyWith(scrollbars: false),
                            child: SingleChildScrollView(
                              controller: _follow.controller,
                              padding: const EdgeInsets.symmetric(vertical: 8),
                              // Horizontal scroll when not wrapping.
                              scrollDirection: Axis.vertical,
                              // Code reads left to right in any language.
                              child: Directionality(
                                textDirection: TextDirection.ltr,
                                child: widget.wrap
                                    ? _CodeLines(
                                        lines: lines,
                                        language: widget.language,
                                        palette: palette,
                                        colors: colors,
                                        showLineNumbers: widget.showLineNumbers,
                                        highlight: highlight,
                                        wrap: true,
                                      )
                                    // source `pre` is `min-w-max` inside the
                                    // scroller, so every line row is at least as
                                    // wide as the viewport and the highlight band
                                    // fills the whole row.
                                    : LayoutBuilder(
                                        builder: (context, viewport) =>
                                            SingleChildScrollView(
                                              scrollDirection: Axis.horizontal,
                                              child: ConstrainedBox(
                                                constraints: BoxConstraints(
                                                  minWidth: viewport.maxWidth,
                                                ),
                                                child: IntrinsicWidth(
                                                  child: _CodeLines(
                                                    lines: lines,
                                                    language: widget.language,
                                                    palette: palette,
                                                    colors: colors,
                                                    showLineNumbers:
                                                        widget.showLineNumbers,
                                                    highlight: highlight,
                                                    wrap: false,
                                                  ),
                                                ),
                                              ),
                                            ),
                                      ),
                              ),
                            ),
                          ),
                          // Hidden-content cue: the viewport turns scrollbars
                          // off for fidelity, so without this a long file reads
                          // as a short one that stops mid-statement.
                          Positioned(
                            left: 0,
                            right: 0,
                            bottom: 0,
                            child: BeuiHiddenContentFooter(
                              extentBelow: _follow.extentBelow,
                              rowExtent: MediaQuery.textScalerOf(
                                context,
                              ).scale(_CodeLines._lineHeight),
                              surface: surface,
                            ),
                          ),
                          // The reader owns the viewport: once they scroll off
                          // the live edge, following stops and this is how they
                          // opt back in.
                          Positioned(
                            right: 10,
                            bottom: 8,
                            child: BeuiJumpToLatest(
                              visible: _streaming && _follow.pinned,
                              onTap: () => _follow.follow(context, force: true),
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
  }
}

/// The copy button: a labelled button that presses to 0.95 on the library's
/// press spring, swaps its icon, and announces "Copied" through a live region
/// once the copy has worked. Keyboard and tooltip included.
class _CopyControl extends StatefulWidget {
  const _CopyControl({
    required this.copied,
    required this.copyLabel,
    required this.copiedLabel,
    required this.copyIcon,
    required this.copiedIcon,
    required this.background,
    required this.foreground,
    required this.muted,
    required this.onPressed,
  });

  final bool copied;
  final String copyLabel;
  final String copiedLabel;
  final IconData copyIcon;
  final IconData copiedIcon;
  final Color background;
  final Color foreground;
  final Color muted;
  final VoidCallback onPressed;

  @override
  State<_CopyControl> createState() => _CopyControlState();
}

class _CopyControlState extends State<_CopyControl> {
  bool _hovered = false;
  bool _pressed = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final reduce = MediaQuery.disableAnimationsOf(context);
    final label = widget.copied ? widget.copiedLabel : widget.copyLabel;
    return MergeSemantics(
      child: BeuiTooltip(
        content: Text(label),
        child: BeuiMinHitTarget(
          child: Semantics(
            container: true,
            button: true,
            // Live only while the confirmation is up, so the swap to "Copied" is
            // announced rather than just relabelling a silent node.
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
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 150),
                        width: 28,
                        height: 28,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: _hovered
                              ? widget.background.withValues(alpha: 0.7)
                              : Colors.transparent,
                          shape: BoxShape.circle,
                        ),
                        child: BeuiIconSwap(
                          id: widget.copied,
                          child: Icon(
                            widget.copied ? widget.copiedIcon : widget.copyIcon,
                            size: 14,
                            color: _hovered ? widget.foreground : widget.muted,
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

/// Empty-state body — a finished block with no code at all.
class _EmptyCode extends StatelessWidget {
  const _EmptyCode({required this.colors, required this.placeholder});

  final BeuiColors colors;
  final Widget? placeholder;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
      child: Align(
        alignment: AlignmentDirectional.centerStart,
        child: DefaultTextStyle.merge(
          style: TextStyle(
            fontSize: 12,
            height: 16 / 12,
            letterSpacing: 0,
            color: colors.mutedForeground,
          ),
          child: placeholder ?? const Text('No code to show'),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Line list
// ---------------------------------------------------------------------------

class _CodeLines extends StatelessWidget {
  const _CodeLines({
    required this.lines,
    required this.language,
    required this.palette,
    required this.colors,
    required this.showLineNumbers,
    required this.highlight,
    required this.wrap,
  });

  final List<String> lines;
  final BeuiCodeLanguage language;
  final BeuiSyntaxPalette palette;
  final BeuiColors colors;
  final bool showLineNumbers;
  final Set<int> highlight;
  final bool wrap;

  static const _gutterWidth = 44.0; // ~2.75rem

  /// One rendered row, `leading-5`. Read by the hidden-content footer to turn
  /// scroll extent into a line count.
  static const _lineHeight = 20.0;
  static const _fontSize = 12.0; // text-xs

  /// Blue-500 focus wash (source `highlightLines`).
  static const _highlightHue = Color(0xFF2B7FFF);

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
      // Tailwind `tracking-normal`; see the filename style for why.
      letterSpacing: 0,
      height: _lineHeight / _fontSize,
      color: palette.base,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < lines.length; i++)
          _CodeLineRow(
            lineNumber: i + 1,
            content: lines[i],
            tokens: beuiHighlightLine(lines[i], language, palette),
            showLineNumbers: showLineNumbers,
            highlighted: highlight.contains(i + 1),
            wrap: wrap,
            colors: colors,
            baseStyle: baseStyle,
            // The source's `bg-blue-500/10` tint, and a full-strength 2px edge
            // (`shadow-[inset_2px_0_0_var(--color-blue-500)]`). The edge is the
            // cue: a tint alone melts into the panel.
            highlightFill: _highlightHue.withValues(alpha: 0.10),
            highlightBar: _highlightHue,
          ),
      ],
    );
  }
}

class _CodeLineRow extends StatelessWidget {
  const _CodeLineRow({
    required this.lineNumber,
    required this.content,
    required this.tokens,
    required this.showLineNumbers,
    required this.highlighted,
    required this.wrap,
    required this.colors,
    required this.baseStyle,
    required this.highlightFill,
    required this.highlightBar,
  });

  final int lineNumber;
  final String content;
  final List<BeuiSyntaxToken> tokens;
  final bool showLineNumbers;
  final bool highlighted;
  final bool wrap;
  final BeuiColors colors;
  final TextStyle baseStyle;
  final Color highlightFill;
  final Color highlightBar;

  @override
  Widget build(BuildContext context) {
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
      overflow: wrap ? TextOverflow.visible : TextOverflow.clip,
    );

    final paddedCode = Padding(
      padding: EdgeInsets.only(left: showLineNumbers ? 4 : 16, right: 16),
      child: code,
    );

    final row = IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: wrap ? MainAxisSize.max : MainAxisSize.min,
        children: [
          if (showLineNumbers)
            SizedBox(
              width: MediaQuery.textScalerOf(
                context,
              ).scale(_CodeLines._gutterWidth),
              child: Padding(
                padding: const EdgeInsets.only(right: 12),
                child: Text(
                  '$lineNumber',
                  // A long number may use the gap. It must not take a line.
                  softWrap: false,
                  overflow: TextOverflow.visible,
                  textAlign: TextAlign.right,
                  style: baseStyle.copyWith(
                    // 0.75, not 0.35. The gutter is the cross-reference channel
                    // for "I changed line 19"; at 0.35 it measured 1.63:1 and
                    // could not be read at all.
                    color: colors.mutedForeground.withValues(alpha: 0.75),
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ),
          if (wrap) Expanded(child: paddedCode) else paddedCode,
        ],
      ),
    );

    if (!highlighted) return row;

    // Fill *and* a leading bar: colour alone at this alpha is not a cue, and a
    // 2px edge survives both low-contrast displays and colour blindness.
    // The edge is painted over the row, not drawn as a border, so the code does
    // not move. The source's inset shadow costs no layout either.
    return ColoredBox(
      color: highlightFill,
      child: Stack(
        children: [
          row,
          Positioned.directional(
            textDirection: Directionality.of(context),
            start: 0,
            top: 0,
            bottom: 0,
            width: 2,
            child: ColoredBox(color: highlightBar),
          ),
        ],
      ),
    );
  }
}
