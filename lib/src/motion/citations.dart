import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../locale/beui_locale.dart';
import '../theme/beui_agent_theme.dart';
import '../theme/beui_colors.dart';
import '../tokens/icons.dart';
import '../tokens/motion.dart';
import '_chevron.dart';
import '_disclosure.dart';
import '_engine.dart';
import '_focus_ring.dart';
import '_focusable_detector.dart';
import '_hit_target.dart';
import '_layout_glide.dart';

/// English strings for [BeuiCitations] and its markers. Override per list with
/// `labels`, or app-wide with [BeuiLocaleProvider].
///
/// Namespace `citations`, the same keys as the source's `citationsMessages`.
/// `{index}` fills the marker's name. Order: per-instance `labels` (from the
/// list a marker belongs to, for markers), the app's provider, then these
/// English defaults.
const Map<String, String> beuiCitationsMessages = {
  'title': 'Sources',
  'viewCitation': 'View citation {index}',
};

// ---------------------------------------------------------------------------
// Motion tokens (local curves mirroring the source's per-transition timings)
// ---------------------------------------------------------------------------

/// Item enter opacity: 180ms EASE_OUT (source `CitationList` opacity transition).
const _itemOpacityMotion = CurvedMotion(
  Duration(milliseconds: 180),
  beuiEaseOut,
);

// ---------------------------------------------------------------------------
// Public types
// ---------------------------------------------------------------------------

/// One citation / source reference — the Flutter port of the source's
/// `CitationItem`.
///
/// A data descriptor, not a widget. Pass a list of these to [BeuiCitations]
/// or [BeuiCitationList].
@immutable
class BeuiCitationItem {
  /// Creates a citation descriptor.
  const BeuiCitationItem({
    required this.id,
    required this.title,
    this.domain,
    this.url,
    this.icon,
    this.onTap,
  });

  /// Stable identity within the list (keys enter animations + anchor targets).
  final String id;

  /// Primary label. Accepts any widget (source `ReactNode`); demos typically
  /// pass a [Text].
  final Widget title;

  /// Optional secondary label (usually a domain). Accepts any widget.
  final Widget? domain;

  /// Optional source URL. Used for the favicon resolve path and as a hint for
  /// consumers.
  ///
  /// **A URL on its own does not make the row interactive.** The package never
  /// opens URLs itself, so a row whose only "action" is a `url` has nothing to
  /// do when activated; it used to advertise a click cursor, a link glyph and
  /// button semantics anyway, and then do nothing. Wire up [onTap] (or
  /// [BeuiCitations.onCitationTap]) — e.g. to `url_launcher` — to make the row
  /// live.
  final String? url;

  /// Optional decorative icon shown instead of the URL favicon.
  ///
  /// When non-null, no favicon image is requested. The icon is excluded from
  /// semantics just like the favicon it replaces.
  final Widget? icon;

  /// Called when the citation row is activated.
  final VoidCallback? onTap;
}

// ---------------------------------------------------------------------------
// Favicon helper (source `getFaviconUrl`)
// ---------------------------------------------------------------------------

/// Resolve a website URL to its conventional root favicon location
/// (`/favicon.ico` on the same origin). Returns null when [value] is not a
/// valid absolute URL.
String? beuiFaviconUrl(String value) {
  try {
    final uri = Uri.parse(value);
    if (!uri.hasScheme || uri.host.isEmpty) return null;
    // Origin + /favicon.ico (source `new URL("/favicon.ico", value)`).
    return Uri(
      scheme: uri.scheme,
      userInfo: uri.userInfo,
      host: uri.host,
      port: uri.hasPort ? uri.port : null,
      path: '/favicon.ico',
    ).toString();
  } on FormatException {
    return null;
  }
}

// ---------------------------------------------------------------------------
// Anchor registry — Flutter stand-in for HTML `#id` hash links
// ---------------------------------------------------------------------------

/// Document-wide citation anchors keyed by `idPrefix` + citation id.
///
/// Mirrors the source's `href="#prefix-id"` links: [BeuiCitation] markers can
/// live anywhere in the tree (e.g. inside prose above the panel) and still
/// open / scroll to the matching row registered by [BeuiCitations] or
/// [BeuiCitationList].
///
/// It also carries the **row order**, which is what makes the inline marker's
/// number trustworthy: the badge is derived from the registry rather than
/// hand-numbered at the call site, so a marker can no longer read `[2]` while
/// pointing at row 3.
///
/// Storage is process-global (`static`), keyed by `idPrefix`; entries live
/// until the owning [BeuiCitations]/[BeuiCitationList] calls `dispose`, which
/// unregisters its prefix.
class _CitationAnchors {
  static final Map<String, Map<String, GlobalKey>> _keys =
      <String, Map<String, GlobalKey>>{};
  static final Map<String, void Function(String citationId)> _openers =
      <String, void Function(String citationId)>{};
  static final Map<String, List<String>> _order = <String, List<String>>{};
  static final Map<String, _CitationRevision> _revisions =
      <String, _CitationRevision>{};
  static final Map<String, BeuiMessages?> _labels = <String, BeuiMessages?>{};

  /// The strings the list under [prefix] was given, for its markers to use.
  static BeuiMessages? labelsFor(String prefix) => _labels[prefix];

  static void setLabels(String prefix, BeuiMessages? labels) {
    if (mapEquals(_labels[prefix], labels)) return;
    if (labels == null) {
      _labels.remove(prefix);
    } else {
      _labels[prefix] = labels;
    }
    // Markers usually build before the list below them, so tell them.
    _bumpAfterFrame(prefix);
  }

  /// The citation a marker last led to under [prefix], lit in its list.
  static String? highlightedFor(String prefix) =>
      _revisions[prefix]?.highlighted;

  static GlobalKey keyFor(String prefix, String citationId) {
    final bucket = _keys.putIfAbsent(prefix, () => <String, GlobalKey>{});
    return bucket.putIfAbsent(citationId, GlobalKey.new);
  }

  static void prune(String prefix, Set<String> liveIds) {
    final bucket = _keys[prefix];
    if (bucket == null) return;
    bucket.removeWhere((id, _) => !liveIds.contains(id));
    if (bucket.isEmpty) _keys.remove(prefix);
  }

  static void setOpener(
    String prefix,
    void Function(String citationId)? opener,
  ) {
    if (opener == null) {
      _openers.remove(prefix);
    } else {
      _openers[prefix] = opener;
    }
  }

  /// Publishes the rendered row order for [prefix].
  ///
  /// Called from the list's `build`, so the notification is deferred to after
  /// the frame — markers elsewhere in the tree rebuild on the next frame rather
  /// than being marked dirty during layout.
  static void setOrder(String prefix, List<String> ids) {
    final existing = _order[prefix];
    if (existing != null && listEquals(existing, ids)) return;
    _order[prefix] = List<String>.unmodifiable(ids);
    _bumpAfterFrame(prefix);
  }

  static void _bumpAfterFrame(String prefix) {
    final revision = _revisions[prefix];
    if (revision == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      // Still registered? A list can be torn down in the same frame.
      if (_revisions[prefix] == revision) revision.bump();
    });
  }

  /// A [Listenable] that fires whenever [prefix]'s row order changes.
  static Listenable revisionFor(String prefix) =>
      _revisions.putIfAbsent(prefix, _CitationRevision.new);

  /// The 1-based position of [citationId], or null when the list has not
  /// rendered (or no longer contains) that row.
  static int? positionOf(String prefix, String citationId) {
    final order = _order[prefix];
    if (order == null) return null;
    final index = order.indexOf(citationId);
    return index < 0 ? null : index + 1;
  }

  static void clearPrefix(String prefix) {
    _keys.remove(prefix);
    _openers.remove(prefix);
    _order.remove(prefix);
  }

  /// Drops what a list lent its markers when the list goes away: its strings,
  /// and the lit row, so a later list under [prefix] starts with nothing lit.
  static void release(String prefix) {
    _revisions[prefix]?.highlighted = null;
    setLabels(prefix, null);
  }

  /// Forgets [prefix] once no marker, list or panel uses it. Every response
  /// has a prefix of its own, so these would pile up for the whole session.
  static void dropIfIdle(String prefix) {
    if (_openers.containsKey(prefix)) return;
    if (!(_revisions[prefix]?.idle ?? true)) return;
    _keys.remove(prefix);
    _order.remove(prefix);
    _labels.remove(prefix);
    _revisions.remove(prefix);
  }

  /// Lights the row for [citationId] under [prefix], opens the host panel if
  /// one is folded, and brings the row into view.
  ///
  /// Upstream does this through the page's URL hash. Flutter has no hash, so the
  /// registry is the link: it already knows every row by id, so the marker
  /// reaches its row directly, wherever the marker sits in the tree.
  static bool scrollTo(
    String prefix,
    String citationId, {
    bool reduce = false,
  }) {
    _openers[prefix]?.call(citationId);
    _revisionFor(prefix).highlight(citationId);
    // Measure after the frame that opens the panel has built the row. Measuring
    // now would read the folded panel, where the row may not exist yet, or sits
    // where it will not be once the panel is open.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _revealRow(prefix, citationId, reduce: reduce, attemptsLeft: 3);
    });
    WidgetsBinding.instance.scheduleFrame();
    return true;
  }

  /// Scrolls [citationId]'s row into view by the least it takes: nothing when it
  /// is already visible, its top to the top edge when it is above, its bottom to
  /// the bottom edge when it is below.
  ///
  /// A folded panel builds its rows one frame after it opens, so a row that is
  /// not there yet is looked for again on the next frames, up to [attemptsLeft].
  static void _revealRow(
    String prefix,
    String citationId, {
    required bool reduce,
    required int attemptsLeft,
  }) {
    final ctx = _keys[prefix]?[citationId]?.currentContext;
    // A row can have a context before it has a size: a folded panel can keep
    // its rows mounted but unlaid-out. Treat that as not there yet, rather than
    // reading geometry that does not exist.
    final box = ctx?.findRenderObject();
    final laidOut = box is RenderBox && box.hasSize;
    if (ctx == null || !laidOut) {
      if (attemptsLeft <= 0) return;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _revealRow(
          prefix,
          citationId,
          reduce: reduce,
          attemptsLeft: attemptsLeft - 1,
        );
      });
      return;
    }
    final policy = _minimalScrollPolicy(ctx);
    if (policy == null) return;
    Scrollable.ensureVisible(
      ctx,
      alignmentPolicy: policy,
      duration: reduce ? Duration.zero : const Duration(milliseconds: 280),
      curve: beuiEaseOut,
    );
  }

  /// Which edge a row must move to in order to show, or null when it is already
  /// fully visible in its scroll view.
  static ScrollPositionAlignmentPolicy? _minimalScrollPolicy(
    BuildContext context,
  ) {
    final row = context.findRenderObject();
    final viewport = Scrollable.maybeOf(context)?.context.findRenderObject();
    if (row is! RenderBox || viewport is! RenderBox) return null;
    if (!row.hasSize || !viewport.hasSize) return null;
    final top = row.localToGlobal(Offset.zero, ancestor: viewport).dy;
    final bottom = top + row.size.height;
    if (top < 0) return ScrollPositionAlignmentPolicy.keepVisibleAtStart;
    if (bottom > viewport.size.height) {
      return ScrollPositionAlignmentPolicy.keepVisibleAtEnd;
    }
    return null;
  }

  static _CitationRevision _revisionFor(String prefix) =>
      _revisions.putIfAbsent(prefix, _CitationRevision.new);
}

/// Notifier for one prefix: its row order, and which row a marker lit. A named
/// subclass purely because `notifyListeners` is protected on [ChangeNotifier].
class _CitationRevision extends ChangeNotifier {
  void bump() => notifyListeners();

  bool get idle => !hasListeners;

  /// The citation a marker last led to, lit until another marker is followed.
  String? highlighted;

  void highlight(String? id) {
    if (highlighted == id) return;
    highlighted = id;
    notifyListeners();
  }
}

// ---------------------------------------------------------------------------
// BeuiCitation — inline superscript marker
// ---------------------------------------------------------------------------

/// Inline citation marker that jumps to the matching reference in a
/// [BeuiCitationList] / [BeuiCitations] (source `Citation`).
///
/// Style: muted mini badge, slightly raised (`-translate-y-0.5`). Tap scrolls
/// to the row registered under [idPrefix] + [citationId], or fires
/// [onPressed] when provided.
///
/// **The number is derived, not declared.** The badge shows the row's actual
/// position in the matching list, so appending or filtering sources can no
/// longer leave a `[2]` in the prose pointing at row 3. [index] remains as an
/// override for the frames before the list has rendered, and disagreeing with
/// the registry trips a debug assert.
///
/// The painted badge stays 16px wide (source fidelity) but carries a 44px hit
/// target, and its focus ring is painted outside layout so focusing a marker
/// no longer reflows the paragraph around it.
class BeuiCitation extends StatefulWidget {
  /// Creates an inline citation marker.
  const BeuiCitation({
    required this.citationId,
    required this.idPrefix,
    this.index,
    this.label,
    this.onPressed,
    super.key,
  });

  /// Must match a [BeuiCitationItem.id] in the related list.
  final String citationId;

  /// Optional 1-based display index.
  ///
  /// Only used until the matching list has rendered and published its order;
  /// after that the registry's position wins. Passing a value that disagrees
  /// with the rendered order is a bug and asserts in debug builds.
  final int? index;

  /// Accessible name override. When null, uses the derived row number, or the
  /// explicit [index] as a fallback before the related list registers its
  /// order. Without either, the fallback is `View citation`.
  final String? label;

  /// Must match the related [BeuiCitations.idPrefix] / [BeuiCitationList.idPrefix].
  final String idPrefix;

  /// Optional override. When null, the marker scrolls to the matching row via
  /// the document-wide citation anchor registry.
  final VoidCallback? onPressed;

  @override
  State<BeuiCitation> createState() => _BeuiCitationState();
}

class _BeuiCitationState extends State<BeuiCitation> {
  bool _hovered = false;
  bool _focused = false;
  bool _hasFocus = false;
  Listenable? _revision;

  @override
  void initState() {
    super.initState();
    _subscribe();
  }

  @override
  void didUpdateWidget(BeuiCitation old) {
    super.didUpdateWidget(old);
    if (old.idPrefix != widget.idPrefix) {
      _revision?.removeListener(_onRegistryChanged);
      _subscribe();
    }
  }

  @override
  void dispose() {
    _revision?.removeListener(_onRegistryChanged);
    _CitationAnchors.dropIfIdle(widget.idPrefix);
    super.dispose();
  }

  void _subscribe() {
    _revision = _CitationAnchors.revisionFor(widget.idPrefix)
      ..addListener(_onRegistryChanged);
  }

  void _onRegistryChanged() {
    if (mounted) setState(() {});
  }

  void _activate() {
    if (widget.onPressed != null) {
      widget.onPressed!();
      return;
    }
    final reduce = MediaQuery.disableAnimationsOf(context);
    _CitationAnchors.scrollTo(
      widget.idPrefix,
      widget.citationId,
      reduce: reduce,
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = BeuiColors.resolve(context);
    final fg = (_hovered || _focused)
        ? colors.foreground
        : colors.mutedForeground;

    final registered = _CitationAnchors.positionOf(
      widget.idPrefix,
      widget.citationId,
    );
    assert(
      registered == null || widget.index == null || registered == widget.index,
      'BeuiCitation(citationId: "${widget.citationId}") was given '
      'index: ${widget.index}, but it is row $registered of the list under '
      'idPrefix "${widget.idPrefix}". Drop the explicit index and let the '
      'marker derive it, or fix the number at the call site.',
    );
    final display = registered ?? widget.index;
    final t = BeuiTranslator.of(
      context,
      'citations',
      beuiCitationsMessages,
      _CitationAnchors.labelsFor(widget.idPrefix),
    );

    // Outermost. Inside a WidgetSpan the paragraph hands each inline child the
    // pointer position unfiltered, so the slop is reachable — but only if
    // nothing sized to the 16px badge sits above it.
    return BeuiMinHitTarget(
      child: MouseRegion(
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        cursor: SystemMouseCursors.click,
        child: BeuiFocusableDetector(
          includeFocusSemantics: false,
          mouseCursor: SystemMouseCursors.click,
          onShowFocusHighlight: (v) => setState(() => _focused = v),
          onFocusChange: (v) => setState(() => _hasFocus = v),
          actions: <Type, Action<Intent>>{
            ActivateIntent: CallbackAction<ActivateIntent>(
              onInvoke: (_) {
                _activate();
                return null;
              },
            ),
          },
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: _activate,
            excludeFromSemantics: true,
            child: Semantics(
              container: true,
              button: true,
              focusable: true,
              focused: _hasFocus,
              excludeSemantics: true,
              onTap: _activate,
              label:
                  widget.label ??
                  (display == null
                      // Without a number the name is the bare phrase.
                      ? t('viewCitation', {'index': ''}).trim()
                      : t('viewCitation', {'index': display})),
              child: Transform.translate(
                // -translate-y-0.5 (2 logical px)
                offset: const Offset(0, -2),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 2), // mx-0.5
                  // The ring is a foreground overlay, so focusing costs no
                  // layout — the old in-decoration 2px border insetting the
                  // badge reflowed the whole paragraph.
                  child: BeuiFocusRing(
                    focused: _focused,
                    borderRadius: BorderRadius.circular(999),
                    child: Container(
                      constraints: const BoxConstraints(
                        minWidth: 16,
                      ), // min-w-4
                      padding: const EdgeInsets.symmetric(
                        horizontal: 4, // px-1
                        vertical: 2, // py-0.5
                      ),
                      decoration: BoxDecoration(
                        // A foreground tint, not muted: muted is the bubble
                        // colour, so a muted marker would vanish inside one.
                        color: colors.foreground.withValues(
                          alpha: _hovered ? 0.12 : 0.07,
                        ), // bg-foreground/[0.07], hover /[0.12]
                        borderRadius: BorderRadius.circular(
                          999,
                        ), // rounded-full
                      ),
                      // NOTE: no `alignment:` on the Container — that inserts an
                      // unbounded Align, which inside a WidgetSpan grabs the whole
                      // paragraph width and forces a line break. A shrink-wrapping
                      // Align (width/heightFactor 1) still honours `minWidth: 16`.
                      child: Align(
                        widthFactor: 1,
                        heightFactor: 1,
                        child: Text(
                          display?.toString() ?? '·',
                          style: TextStyle(
                            fontSize: 11, // text-[11px]
                            fontWeight: FontWeight.w500, // font-medium
                            height: 1,
                            // Tailwind tracking is `normal`; pin it so an ambient
                            // Material text theme cannot widen the badge.
                            letterSpacing: 0,
                            color: fg,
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

// ---------------------------------------------------------------------------
// BeuiCitationFavicon
// ---------------------------------------------------------------------------

/// Leading favicon for a citation row / stack, falling back to a globe glyph
/// when the URL is missing or the image fails (source `CitationFavicon`).
class BeuiCitationFavicon extends StatefulWidget {
  /// Creates a citation favicon.
  const BeuiCitationFavicon({
    this.url,
    this.icon,
    this.size = 20,
    this.imageSize = 16,
    this.decoration,
    super.key,
  });

  /// Source page URL — favicon is resolved via [beuiFaviconUrl].
  final String? url;

  /// Optional decorative icon drawn instead of acquiring a URL favicon.
  ///
  /// The exact widget is placed in the favicon slot and excluded from
  /// semantics. When null, [url] keeps the existing image/fallback behavior.
  final Widget? icon;

  /// Outer slot size (source `size-5` = 20, stack uses `size-6` = 24).
  final double size;

  /// Favicon image size (source `size-4` = 16).
  final double imageSize;

  /// Optional outer decoration (stack wraps with a ring + background).
  final BoxDecoration? decoration;

  @override
  State<BeuiCitationFavicon> createState() => _BeuiCitationFaviconState();
}

class _BeuiCitationFaviconState extends State<BeuiCitationFavicon> {
  String? _failedUrl;
  int _faviconGeneration = 0;

  @override
  void didUpdateWidget(BeuiCitationFavicon old) {
    super.didUpdateWidget(old);
    if (old.url != widget.url) _failedUrl = null;
    if (old.url != widget.url || old.icon != widget.icon) {
      _faviconGeneration++;
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = BeuiColors.resolve(context);
    final favicon = widget.icon == null && widget.url != null
        ? beuiFaviconUrl(widget.url!)
        : null;
    final showImage = favicon != null && _failedUrl != favicon;
    final generation = _faviconGeneration;

    Widget child;
    if (widget.icon != null) {
      child = IconTheme.merge(
        data: IconThemeData(
          size: widget.imageSize * 0.875,
          color: colors.mutedForeground,
        ),
        child: widget.icon!,
      );
    } else if (showImage) {
      child = Image.network(
        favicon,
        width: widget.imageSize,
        height: widget.imageSize,
        fit: BoxFit.contain,
        gaplessPlayback: true,
        errorBuilder: (_, _, _) {
          // Schedule state write after this frame to avoid setState during build.
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted &&
                generation == _faviconGeneration &&
                _failedUrl != favicon) {
              setState(() => _failedUrl = favicon);
            }
          });
          return Icon(
            LucideIcons.earth,
            size: widget.imageSize * 0.875, // size-3.5 relative to 16
            color: colors.mutedForeground,
          );
        },
        frameBuilder: (context, child, frame, wasSynchronouslyLoaded) {
          if (wasSynchronouslyLoaded || frame != null) {
            return ClipRRect(
              borderRadius: BorderRadius.circular(2), // rounded-sm
              child: child,
            );
          }
          return Icon(
            LucideIcons.earth,
            size: widget.imageSize * 0.875,
            color: colors.mutedForeground,
          );
        },
      );
    } else {
      child = Icon(
        LucideIcons.earth,
        size: widget.imageSize * 0.875,
        color: colors.mutedForeground,
      );
    }

    return ExcludeSemantics(
      child: Container(
        width: widget.size,
        height: widget.size,
        decoration: widget.decoration,
        alignment: Alignment.center,
        child: child,
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// BeuiCitationStack
// ---------------------------------------------------------------------------

/// Overlapping favicon stack used as a compact source summary (source
/// `CitationStack`). Defaults to the first 3 items.
class BeuiCitationStack extends StatelessWidget {
  /// Creates a citation favicon stack.
  const BeuiCitationStack({required this.citations, this.limit = 3, super.key});

  /// Source items (only the first [limit] are shown).
  final List<BeuiCitationItem> citations;

  /// Max favicons to render (source default `3`).
  final int limit;

  @override
  Widget build(BuildContext context) {
    final colors = BeuiColors.resolve(context);
    final shown = citations.take(limit).toList(growable: false);
    if (shown.isEmpty) return const SizedBox.shrink();

    // flex -space-x-1.5 → 6px overlap; each chip is 24×24 (size-6).
    const chip = 24.0;
    const overlap = 6.0;
    final width = chip + (shown.length - 1) * (chip - overlap);

    return ExcludeSemantics(
      child: SizedBox(
        width: width,
        height: chip,
        child: Stack(
          children: [
            for (var i = 0; i < shown.length; i++)
              Positioned(
                left: i * (chip - overlap),
                child: BeuiCitationFavicon(
                  url: shown[i].url,
                  icon: shown[i].icon,
                  size: chip,
                  imageSize: 16,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: colors.background,
                    border: Border.all(color: colors.background, width: 2),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// BeuiCitationList
// ---------------------------------------------------------------------------

/// Progressively rendered citation rows with enter opacity + y spring (source
/// `CitationList`). New items animate in as the list grows.
class BeuiCitationList extends StatefulWidget {
  /// Creates a citation list.
  const BeuiCitationList({
    required this.citations,
    this.idPrefix,
    this.onCitationTap,
    super.key,
  });

  /// Rows to render, top to bottom.
  final List<BeuiCitationItem> citations;

  /// Anchor prefix shared with [BeuiCitation] markers. Auto-generated when
  /// null (source `useId()` fallback).
  final String? idPrefix;

  /// Called with the citation when a row is activated.
  ///
  /// The list-level counterpart of [BeuiCitationItem.onTap]: supply either (or
  /// both) to make rows interactive. With neither, rows render as static
  /// reference entries rather than advertising an action they cannot perform.
  final ValueChanged<BeuiCitationItem>? onCitationTap;

  @override
  State<BeuiCitationList> createState() => _BeuiCitationListState();
}

class _BeuiCitationListState extends State<BeuiCitationList> {
  late String _resolvedPrefix =
      widget.idPrefix ?? 'citation-list-${identityHashCode(this)}';

  /// The prefix's registry, which tells this list when a marker lights a row.
  Listenable? _revision;

  @override
  void initState() {
    super.initState();
    _subscribe();
  }

  void _subscribe() {
    _revision = _CitationAnchors.revisionFor(_resolvedPrefix)
      ..addListener(_onRegistryChanged);
  }

  void _onRegistryChanged() {
    if (mounted) setState(() {});
  }

  @override
  void didUpdateWidget(BeuiCitationList old) {
    super.didUpdateWidget(old);
    final previous = _resolvedPrefix;
    if (widget.idPrefix != null && widget.idPrefix != _resolvedPrefix) {
      // Drop anchors registered under the previous auto/old prefix.
      if (old.idPrefix == null || old.idPrefix != widget.idPrefix) {
        _CitationAnchors.clearPrefix(_resolvedPrefix);
      }
      _resolvedPrefix = widget.idPrefix!;
    }
    if (previous != _resolvedPrefix) {
      _revision?.removeListener(_onRegistryChanged);
      _subscribe();
    }
    final ids = widget.citations.map((c) => c.id).toSet();
    _CitationAnchors.prune(_resolvedPrefix, ids);
  }

  @override
  void dispose() {
    _revision?.removeListener(_onRegistryChanged);
    // Only clear when we own a unique auto-generated prefix; shared prefixes
    // (e.g. nested under BeuiCitations) stay registered for the parent.
    if (widget.idPrefix == null) {
      _CitationAnchors.clearPrefix(_resolvedPrefix);
    } else {
      final ids = widget.citations.map((c) => c.id).toSet();
      _CitationAnchors.prune(_resolvedPrefix, ids);
    }
    _CitationAnchors.dropIfIdle(_resolvedPrefix);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduce = MediaQuery.disableAnimationsOf(context);
    final ids = widget.citations.map((c) => c.id).toSet();
    _CitationAnchors.prune(_resolvedPrefix, ids);
    // Publish the rendered order so inline markers can number themselves.
    _CitationAnchors.setOrder(
      _resolvedPrefix,
      widget.citations.map((c) => c.id).toList(growable: false),
    );

    final lit = _CitationAnchors.highlightedFor(_resolvedPrefix);

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < widget.citations.length; i++) ...[
          if (i > 0) const SizedBox(height: 2), // gap-0.5
          // Source `layout="position"`: rows slide to their new places.
          BeuiLayoutGlide(
            key: ValueKey<String>(widget.citations[i].id),
            child: _CitationEnter(
              reduce: reduce,
              child: KeyedSubtree(
                key: _CitationAnchors.keyFor(
                  _resolvedPrefix,
                  widget.citations[i].id,
                ),
                child: _CitationRow(
                  citation: widget.citations[i],
                  index: i + 1,
                  highlighted: widget.citations[i].id == lit,
                  onCitationTap: widget.onCitationTap,
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// BeuiCitations — collapsible sources panel
// ---------------------------------------------------------------------------

/// Collapsible, progressively rendered reference collection for grounded agent
/// responses — the Flutter port of beUI's `citations`.
///
/// Header shows a book glyph, title, count badge, and spring-rotated chevron.
/// Body is an `AgentDisclosure`-style clip/fade reveal containing a
/// [BeuiCitationList]. Controlled when [open] is non-null; otherwise internal
/// state seeded by [defaultOpen].
///
/// Pair with [BeuiCitation] inline markers sharing the same [idPrefix] so taps
/// expand the panel and scroll to the matching row.
class BeuiCitations extends StatefulWidget {
  /// Creates a collapsible citations panel.
  const BeuiCitations({
    required this.citations,
    this.title,
    this.open,
    this.defaultOpen = false,
    this.onOpenChange,
    this.onCitationTap,
    this.idPrefix,
    this.emptyPlaceholder,
    this.labels,
    super.key,
  });

  /// Source rows.
  final List<BeuiCitationItem> citations;

  /// Header label. Defaults to `"Sources"`. Accepts any widget.
  final Widget? title;

  /// Controlled open state. When non-null the panel is *controlled* — keep it
  /// in sync via [onOpenChange]. Leave null for the uncontrolled pattern.
  final bool? open;

  /// Initial open state in the uncontrolled case (ignored when [open] is
  /// supplied). Source default is `false`.
  final bool defaultOpen;

  /// Called with the new open state on every toggle.
  final ValueChanged<bool>? onOpenChange;

  /// Called with the citation when a row is activated.
  ///
  /// This is the missing half of the row contract. The package deliberately
  /// does not open URLs — it has no opinion about `url_launcher`, in-app
  /// browsers, or your routing — so a row is interactive **only** when an
  /// activation path exists: this callback, or the item's own
  /// [BeuiCitationItem.onTap]. Rows with neither render as static reference
  /// entries: no click cursor, no link glyph, no button semantics, and nothing
  /// that promises an action the widget cannot perform.
  ///
  /// ```dart
  /// BeuiCitations(
  ///   citations: sources,
  ///   onCitationTap: (c) => launchUrlString(c.url!),
  /// )
  /// ```
  final ValueChanged<BeuiCitationItem>? onCitationTap;

  /// Anchor prefix shared with [BeuiCitation] markers. Auto-generated when
  /// null.
  final String? idPrefix;

  /// Shown in the body when [citations] is empty. Defaults to a muted
  /// "No sources for this answer".
  ///
  /// A grounded answer with nothing behind it is a real state, and it used to
  /// render as `Sources 0` over an empty box.
  final Widget? emptyPlaceholder;

  /// Per-instance strings, keyed as [beuiCitationsMessages]. `title` names the
  /// header; `viewCitation` is the name of this list's markers. They win over the
  /// app's provider and the English defaults.
  final BeuiMessages? labels;

  @override
  State<BeuiCitations> createState() => _BeuiCitationsState();
}

class _BeuiCitationsState extends State<BeuiCitations> {
  late bool _internalOpen = widget.defaultOpen;
  late String _resolvedPrefix =
      widget.idPrefix ?? 'citation-${identityHashCode(this)}';

  bool get _isControlled => widget.open != null;
  bool get _currentOpen => widget.open ?? _internalOpen;

  @override
  void initState() {
    super.initState();
    _CitationAnchors.setOpener(_resolvedPrefix, _ensureOpen);
  }

  @override
  void didUpdateWidget(BeuiCitations old) {
    super.didUpdateWidget(old);
    if (widget.idPrefix != null && widget.idPrefix != _resolvedPrefix) {
      _CitationAnchors.setOpener(_resolvedPrefix, null);
      _resolvedPrefix = widget.idPrefix!;
      _CitationAnchors.setOpener(_resolvedPrefix, _ensureOpen);
    }
  }

  @override
  void dispose() {
    _CitationAnchors.setOpener(_resolvedPrefix, null);
    _CitationAnchors.release(_resolvedPrefix);
    if (widget.idPrefix == null) {
      _CitationAnchors.clearPrefix(_resolvedPrefix);
    }
    _CitationAnchors.dropIfIdle(_resolvedPrefix);
    super.dispose();
  }

  void _setOpen(bool next) {
    if (next == _currentOpen) return;
    if (!_isControlled) setState(() => _internalOpen = next);
    widget.onOpenChange?.call(next);
  }

  void _toggle() => _setOpen(!_currentOpen);

  void _ensureOpen(String _) {
    if (!_currentOpen) _setOpen(true);
  }

  @override
  Widget build(BuildContext context) {
    final reduce = MediaQuery.disableAnimationsOf(context);
    final colors = BeuiColors.resolve(context);
    // Publish even while the disclosure is empty. The nested list is absent in
    // that state, so it cannot clear a previously published row order itself.
    _CitationAnchors.setOrder(
      _resolvedPrefix,
      widget.citations.map((citation) => citation.id).toList(growable: false),
    );
    _CitationAnchors.setLabels(_resolvedPrefix, widget.labels);
    final t = BeuiTranslator.of(
      context,
      'citations',
      beuiCitationsMessages,
      widget.labels,
    );

    // Advisory, not fatal: a URL-only row is a legitimate (and now correctly
    // *static*) configuration, so this guides rather than crashes.
    assert(() {
      final hasUrls = widget.citations.any((c) => c.url != null);
      final hasHandler =
          widget.onCitationTap != null ||
          widget.citations.any((c) => c.onTap != null);
      if (hasUrls && !hasHandler) {
        debugPrint(
          'BeuiCitations: ${widget.citations.length} citation(s) carry a url '
          'but no activation path, so their rows render as static reference '
          'entries. Pass onCitationTap (or BeuiCitationItem.onTap) — e.g. to '
          'url_launcher — to make them interactive.',
        );
      }
      return true;
    }());

    return Semantics(
      container: true,
      // The header is a button of its own, not part of the panel's name.
      explicitChildNodes: true,
      label: t('title'),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _CitationsHeader(
            open: _currentOpen,
            title: widget.title ?? Text(t('title')),
            titleText: t('title'),
            count: widget.citations.length,
            colors: colors,
            reduce: reduce,
            onToggle: _toggle,
          ),
          BeuiAgentDisclosureInternal(
            open: _currentOpen,
            reduce: reduce,
            child: Padding(
              padding: const EdgeInsets.only(top: 4), // mt-1
              child: widget.citations.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 8,
                      ),
                      child: DefaultTextStyle.merge(
                        style: TextStyle(
                          fontSize: 13,
                          height: 18 / 13,
                          letterSpacing: 0,
                          color: colors.mutedForeground,
                        ),
                        child:
                            widget.emptyPlaceholder ??
                            const Text('No sources for this answer'),
                      ),
                    )
                  : BeuiCitationList(
                      citations: widget.citations,
                      idPrefix: _resolvedPrefix,
                      onCitationTap: widget.onCitationTap,
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Header
// ---------------------------------------------------------------------------

class _CitationsHeader extends StatefulWidget {
  const _CitationsHeader({
    required this.open,
    required this.title,
    required this.titleText,
    required this.count,
    required this.colors,
    required this.reduce,
    required this.onToggle,
  });

  final bool open;
  final Widget title;

  /// The title as text, for the accessible name.
  final String titleText;
  final int count;
  final BeuiColors colors;
  final bool reduce;
  final VoidCallback onToggle;

  @override
  State<_CitationsHeader> createState() => _CitationsHeaderState();
}

class _CitationsHeaderState extends State<_CitationsHeader> {
  bool _hovered = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final colors = widget.colors;
    final fg = (_hovered || _focused)
        ? colors.foreground
        : colors.mutedForeground;

    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      cursor: SystemMouseCursors.click,
      child: BeuiFocusableDetector(
        mouseCursor: SystemMouseCursors.click,
        onShowFocusHighlight: (v) => setState(() => _focused = v),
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
          child: Semantics(
            button: true,
            expanded: widget.open,
            label: '${widget.titleText}, ${widget.count}',
            child: BeuiFocusRing(
              focused: _focused,
              borderRadius: BorderRadius.circular(999),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 32), // min-h-8
                child: Padding(
                  // -ml-1 px-1
                  padding: const EdgeInsetsDirectional.only(end: 4),
                  child: ExcludeSemantics(
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          BeuiAgentTheme.of(context).icons.citations,
                          size: 16,
                          color: fg,
                        ),
                        const SizedBox(width: 8), // gap-2
                        Flexible(
                          child: DefaultTextStyle.merge(
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w500,
                              letterSpacing: 0,
                              color: fg,
                            ),
                            child: widget.title,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6, // px-1.5
                            vertical: 2, // py-0.5
                          ),
                          decoration: BoxDecoration(
                            // bg-foreground/[0.06]
                            color: colors.foreground.withValues(alpha: 0.06),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            '${widget.count}',
                            style: TextStyle(
                              fontSize: 11, // text-[11px]
                              fontWeight: FontWeight.w500, // font-medium
                              height: 1.2,
                              letterSpacing: 0,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                              color: fg,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        BeuiDisclosureChevron(
                          open: widget.open,
                          reduce: widget.reduce,
                          color: colors.mutedForeground.withValues(alpha: 0.6),
                        ),
                      ],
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
// Citation row
// ---------------------------------------------------------------------------

class _CitationRow extends StatefulWidget {
  const _CitationRow({
    required this.citation,
    required this.index,
    required this.highlighted,
    required this.onCitationTap,
  });

  final BeuiCitationItem citation;
  final int index;

  /// Whether a marker just led here. A lit row stays lit until another marker
  /// is followed (source `highlighted`).
  final bool highlighted;
  final ValueChanged<BeuiCitationItem>? onCitationTap;

  @override
  State<_CitationRow> createState() => _CitationRowState();
}

class _CitationRowState extends State<_CitationRow> {
  bool _hovered = false;
  bool _focused = false;

  /// A row is interactive when there is somewhere for a tap to *go*.
  ///
  /// A bare `url` no longer counts: the package does not open URLs, so a
  /// url-only row used to advertise a click cursor, a link glyph and button
  /// semantics and then silently do nothing on activation.
  bool get _interactive =>
      widget.citation.onTap != null || widget.onCitationTap != null;

  void _activate() {
    widget.citation.onTap?.call();
    widget.onCitationTap?.call(widget.citation);
  }

  @override
  Widget build(BuildContext context) {
    final colors = BeuiColors.resolve(context);
    final pointed = _hovered || _focused;
    final titleColor = pointed
        ? colors.foreground
        : colors.foreground.withValues(alpha: 0.8);
    // 0.7 at rest (was 0.4 → 1.79:1). The external-link glyph is one of the two
    // things that tell a reader this source can be verified.
    final linkColor = pointed
        ? colors.mutedForeground
        : colors.mutedForeground.withValues(alpha: 0.7);

    final content = Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: 6,
        vertical: 4,
      ), // px-1.5 py-1
      child: Row(
        children: [
          BeuiCitationFavicon(
            url: widget.citation.url,
            icon: widget.citation.icon,
          ),
          const SizedBox(width: 8), // gap-2
          Expanded(
            child: Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8, // gap-x-2
              runSpacing: 2, // gap-y-0.5
              children: [
                DefaultTextStyle.merge(
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                    height: 20 / 14,
                    letterSpacing: 0,
                    color: titleColor,
                  ),
                  overflow: TextOverflow.ellipsis,
                  maxLines: 1,
                  child: widget.citation.title,
                ),
                if (widget.citation.domain != null)
                  DefaultTextStyle.merge(
                    style: TextStyle(
                      fontSize: 12,
                      height: 16 / 12,
                      letterSpacing: 0,
                      // Un-multiplied. The domain is how a reader judges
                      // whether to trust the source; at 0.6 alpha it measured
                      // 2.55:1 and was the least legible thing in the row.
                      color: colors.mutedForeground,
                    ),
                    overflow: TextOverflow.ellipsis,
                    maxLines: 1,
                    child: widget.citation.domain!,
                  ),
              ],
            ),
          ),
          const SizedBox(width: 8), // gap-2
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 20, // size-5
                height: 20,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: colors.foreground.withValues(alpha: 0.05),
                  borderRadius: BorderRadius.circular(999), // rounded-full
                ),
                child: Text(
                  '${widget.index}',
                  style: TextStyle(
                    fontSize: 11, // text-[11px]
                    fontWeight: FontWeight.w500, // font-medium
                    height: 1,
                    letterSpacing: 0,
                    fontFeatures: const [FontFeature.tabularFigures()],
                    color: colors.mutedForeground,
                  ),
                ),
              ),
              // The link glyph is a promise that activating the row goes
              // somewhere, so it only appears when it can be kept.
              if (widget.citation.url != null && _interactive) ...[
                const SizedBox(width: 6), // gap-1.5
                Icon(
                  BeuiAgentTheme.of(context).icons.externalLink,
                  size: 14, // size-3.5
                  color: linkColor,
                ),
              ],
            ],
          ),
        ],
      ),
    );

    // The lit row and the hover share one surface: /[0.07] when lit, /[0.04]
    // under the pointer otherwise (source `rounded-lg`, `duration-200`).
    final surface = AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      curve: beuiEaseOut,
      decoration: BoxDecoration(
        color: widget.highlighted
            ? colors.foreground.withValues(alpha: 0.07)
            : (_hovered
                  ? colors.foreground.withValues(alpha: 0.04)
                  : Colors.transparent),
        borderRadius: BorderRadius.circular(8),
      ),
      child: content,
    );

    if (!_interactive) {
      return Semantics(
        container: true,
        label: 'Citation ${widget.index}',
        child: surface,
      );
    }

    return Semantics(
      container: true,
      button: true,
      label: 'Citation ${widget.index}',
      child: MouseRegion(
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        cursor: SystemMouseCursors.click,
        child: BeuiFocusableDetector(
          mouseCursor: SystemMouseCursors.click,
          onShowFocusHighlight: (v) => setState(() => _focused = v),
          actions: <Type, Action<Intent>>{
            ActivateIntent: CallbackAction<ActivateIntent>(
              onInvoke: (_) {
                _activate();
                return null;
              },
            ),
          },
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: _activate,
            child: BeuiFocusRing(
              focused: _focused,
              borderRadius: BorderRadius.circular(8),
              child: surface,
            ),
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Enter animation (opacity 180ms EASE_OUT + y SPRING_LAYOUT)
// ---------------------------------------------------------------------------

class _CitationEnter extends StatefulWidget {
  const _CitationEnter({required this.reduce, required this.child});

  final bool reduce;
  final Widget child;

  @override
  State<_CitationEnter> createState() => _CitationEnterState();
}

class _CitationEnterState extends State<_CitationEnter> {
  double _opacity = 0;
  double _y = 1; // 1 = enter offset, 0 = settled

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        setState(() {
          _opacity = 1;
          _y = 0;
        });
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    // The channel split, not an all-or-nothing switch. Reduced motion drops the
    // 6px rise and keeps the fade: rows arriving out of nowhere with no
    // transition at all is exactly what the project rule forbids, and
    // `preview_rail` has done this correctly all along.
    final fade = SingleMotionBuilder(
      value: _opacity,
      from: 0,
      motion: motionFor(context, _itemOpacityMotion, isMovement: false),
      // Bare once it is in: an Opacity left at 1 holds a layer on every row.
      // The row's GlobalKey keeps its state as the wrapper goes.
      builder: (context, o, child) =>
          o >= 1 ? child! : Opacity(opacity: o.clamp(0.0, 1.0), child: child),
      child: widget.child,
    );

    if (widget.reduce) return fade;

    return SingleMotionBuilder(
      value: _y,
      from: 1,
      motion: motionFor(context, beuiSpringLayout, isMovement: true),
      builder: (context, y, child) => Transform.translate(
        // Source enter y: 6 → 0
        offset: Offset(0, 6 * y),
        child: child,
      ),
      child: fade,
    );
  }
}
