import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/beui_agent_theme.dart';
import '../theme/beui_colors.dart';
import '../tokens/motion.dart';
import '_engine.dart';

// ---------------------------------------------------------------------------
// BeuiChatApp
// ---------------------------------------------------------------------------

/// A complete agent conversation workspace shell — the Flutter port of
/// beUI's `chat-app`.
///
/// Source `ChatApp` is a thin `AnimatedSidebarProvider` wrapper with a
/// rounded bordered surface and a CSS `--sidebar-width` token. This port is a
/// reusable high-level layout that composes:
///
/// * optional [sidebar] (typically [BeuiAiSidebar] or a nav column)
/// * optional [header] (title, status, sidebar trigger)
/// * required [body] (typically [BeuiMessageScroller] with messages)
/// * optional [prompt] (typically [BeuiPromptInput])
///
/// The shell owns chrome only — border, radius, column flex, and the optional
/// sidebar column. Conversation content, streaming, tools, and input state
/// stay with the consumer (see the gallery demo for a full agent turn).
///
/// ## Narrow windows
///
/// Below [sidebarBreakpoint] the sidebar leaves the flow, matching the source
/// shell's 600px minimum docked width. Below the breakpoint the sidebar either
/// hides (the default) or slides in over the transcript when [sidebarOpen] is
/// true, dismissible through [onSidebarDismiss].
///
/// ```dart
/// BeuiChatApp(
///   sidebar: BeuiAiSidebar(...),
///   sidebarOpen: _drawerOpen,
///   onSidebarDismiss: () => setState(() => _drawerOpen = false),
///   header: Text('Checkout release'),
///   body: BeuiMessageScroller(child: BeuiMessageGroup(...)),
///   prompt: BeuiPromptInput(onSubmit: ...),
/// )
/// ```
class BeuiChatApp extends StatelessWidget {
  /// Creates an agent workspace shell.
  const BeuiChatApp({
    required this.body,
    this.sidebar,
    this.header,
    this.prompt,
    this.sidebarWidth = kBeuiChatAppSidebarWidth,
    this.sidebarBreakpoint = kBeuiChatAppSidebarBreakpoint,
    this.sidebarOpen,
    this.onSidebarDismiss,
    this.borderRadius,
    this.showBorder = true,
    this.backgroundColor,
    this.avoidKeyboardInset = true,
    this.semanticLabel = 'Agent workspace',
    super.key,
  }) : assert(sidebarWidth > 0),
       assert(sidebarBreakpoint >= 0);

  /// Source default sidebar width — `17rem` ≈ 272 logical px.
  static const double kBeuiChatAppSidebarWidth = 272;

  /// Width below which the sidebar collapses out of the flow.
  ///
  /// Source `MIN_DOCKED_WIDTH` is 600px, independent of the viewport's mobile
  /// breakpoint. A 752px documentation stage still shows its docked sidebar.
  static const double kBeuiChatAppSidebarBreakpoint = 600;

  /// Main conversation region (source `AnimatedSidebarInset` body).
  ///
  /// Typically a [BeuiMessageScroller] wrapping a [BeuiMessageGroup]. Takes
  /// all remaining vertical space between [header] and [prompt].
  final Widget body;

  /// Optional left rail (source `AnimatedSidebar` panel).
  ///
  /// Pass a [BeuiAiSidebar], a custom nav column, or any widget. When null the
  /// shell is a single-column chat surface.
  final Widget? sidebar;

  /// Optional top chrome above [body] (title, status chip, triggers).
  final Widget? header;

  /// Optional composer pinned under [body] (source prompt footer).
  final Widget? prompt;

  /// Width of [sidebar] when present (source `--sidebar-width`, default
  /// [kBeuiChatAppSidebarWidth]).
  final double sidebarWidth;

  /// Shell width below which [sidebar] leaves the flow (default
  /// [kBeuiChatAppSidebarBreakpoint]). Pass 0 to keep the sidebar inline at
  /// every size — the pre-UX-pass behaviour.
  final double sidebarBreakpoint;

  /// Whether the collapsed sidebar is shown as an overlay drawer.
  ///
  /// Only consulted below [sidebarBreakpoint]; above it the sidebar is always
  /// inline. Null (the default) means "hidden when collapsed", so a shell that
  /// never wires a trigger degrades to a single conversation column instead of
  /// crushing it.
  final bool? sidebarOpen;

  /// Called when the reader dismisses the overlay sidebar — scrim tap or Esc.
  final VoidCallback? onSidebarDismiss;

  /// Corner radius of the outer shell. Null uses [BeuiAgentShapes.cardRadius]
  /// (source `rounded-2xl` = 16).
  final double? borderRadius;

  /// Whether to paint the hairline outer border (source `border border-border`).
  final bool showBorder;

  /// Shell fill. Defaults to [BeuiColors.background].
  final Color? backgroundColor;

  /// Lifts [prompt] clear of the soft keyboard (default true).
  ///
  /// The shell pins the composer to its own bottom edge, so outside a resizing
  /// `Scaffold` the keyboard covered the thing the reader was typing into. The
  /// inset is consumed here and removed from the subtree, so a nested
  /// `MediaQuery` consumer cannot apply it a second time.
  final bool avoidKeyboardInset;

  /// Accessible label for the workspace region.
  final String semanticLabel;

  @override
  Widget build(BuildContext context) {
    final colors = BeuiColors.resolve(context);
    final agent = BeuiAgentTheme.of(context);
    final bg = backgroundColor ?? colors.background;
    final radius = borderRadius ?? agent.shapes.cardRadius;
    // The rail's divider is on its *trailing* edge, which is the right in
    // LTR and the left in RTL.
    final borderSide = BorderSide(
      color: colors.border,
      width: agent.structure.borderWidth,
    );

    final keyboardInset = avoidKeyboardInset
        ? MediaQuery.viewInsetsOf(context).bottom
        : 0.0;

    Widget composer(Widget child) {
      // Wrapped even without a keyboard. A composer that moved in the tree as
      // the keyboard opened would lose its text and focus, and close it again.
      if (!avoidKeyboardInset) return child;
      // Consume the inset here and strip it below, so a nested consumer (a
      // `BeuiPromptInput` in a `Scaffold`, say) cannot double-apply it.
      return MediaQuery.removeViewInsets(
        context: context,
        removeBottom: true,
        child: Padding(
          padding: EdgeInsets.only(bottom: keyboardInset),
          child: child,
        ),
      );
    }

    final mainColumn = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (header != null) ...[
          header!,
          Divider(
            height: 1,
            thickness: agent.structure.borderWidth,
            color: colors.border,
          ),
        ],
        Expanded(child: body),
        if (prompt != null) ...[
          Divider(
            height: 1,
            thickness: agent.structure.borderWidth,
            color: colors.border,
          ),
          composer(prompt!),
        ],
      ],
    );

    final rail = sidebar == null
        ? null
        : DecoratedBox(
            decoration: BoxDecoration(
              border: BorderDirectional(end: borderSide),
            ),
            child: sidebar,
          );

    final shell = LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final collapsed =
            rail != null && width.isFinite && width < sidebarBreakpoint;

        // The conversation is always the first child, so it keeps its scroll
        // position and draft as the window crosses the breakpoint. Collapsed,
        // it gets the whole shell, and the rail becomes an overlay drawer over
        // it when asked for.
        final docked = rail != null && !collapsed;
        final open = sidebarOpen ?? false;
        return Stack(
          fit: StackFit.expand,
          children: [
            PositionedDirectional(
              start: docked ? sidebarWidth : 0,
              end: 0,
              top: 0,
              bottom: 0,
              child: mainColumn,
            ),
            if (docked)
              PositionedDirectional(
                start: 0,
                top: 0,
                bottom: 0,
                child: SizedBox(width: sidebarWidth, child: rail),
              )
            else if (rail != null && sidebarOpen != null)
              _SidebarDrawer(
                open: open,
                width: sidebarWidth > width ? width * 0.86 : sidebarWidth,
                scrimColor: colors.foreground.withValues(alpha: 0.32),
                onDismiss: onSidebarDismiss,
                child: ColoredBox(color: colors.background, child: rail),
              ),
          ],
        );
      },
    );

    return Semantics(
      container: true,
      label: semanticLabel,
      explicitChildNodes: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(radius),
          border: showBorder
              ? Border.all(
                  color: colors.border,
                  width: agent.structure.borderWidth,
                )
              : null,
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(radius),
          child: shell,
        ),
      ),
    );
  }
}

/// The collapsed sidebar, as a scrimmed drawer inside the shell.
///
/// Deliberately *not* routed through the root overlay: the shell is a bordered,
/// clipped surface that is frequently embedded inside a page, and a drawer that
/// escaped it would cover unrelated UI.
class _SidebarDrawer extends StatefulWidget {
  const _SidebarDrawer({
    required this.open,
    required this.width,
    required this.scrimColor,
    required this.onDismiss,
    required this.child,
  });

  final bool open;
  final double width;
  final Color scrimColor;
  final VoidCallback? onDismiss;
  final Widget child;

  @override
  State<_SidebarDrawer> createState() => _SidebarDrawerState();
}

class _SidebarDrawerState extends State<_SidebarDrawer> {
  // Holds focus while the drawer covers the conversation.
  final FocusScopeNode _scope = FocusScopeNode(debugLabel: 'BeuiChatApp rail');
  FocusNode? _opener;

  @override
  void initState() {
    super.initState();
    if (widget.open) _takeFocus();
  }

  @override
  void didUpdateWidget(_SidebarDrawer old) {
    super.didUpdateWidget(old);
    if (widget.open == old.open) return;
    if (widget.open) {
      _takeFocus();
    } else {
      final opener = _opener;
      _opener = null;
      if (!_scope.hasFocus) return;
      if (opener?.context != null) {
        opener!.requestFocus();
      } else {
        _scope.unfocus();
      }
    }
  }

  @override
  void dispose() {
    _scope.dispose();
    super.dispose();
  }

  void _takeFocus() {
    final primary = FocusManager.instance.primaryFocus;
    _opener = primary is FocusScopeNode ? null : primary;
    // The panel is built a frame into its entrance.
    WidgetsBinding.instance.addPostFrameCallback((_) => _claim(3));
  }

  void _claim(int tries) {
    if (!mounted || !widget.open || _scope.hasFocus) return;
    if (_scope.context != null) {
      _scope.requestFocus();
    } else if (tries > 0) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _claim(tries - 1));
    }
  }

  @override
  Widget build(BuildContext context) {
    final _SidebarDrawer(:open, :width, :scrimColor, :onDismiss, :child) =
        widget;
    final reduce = MediaQuery.disableAnimationsOf(context);
    // Scrim opacity always transitions (`motionFor` never drops a
    // non-movement channel) — that makes it the single safe source for both
    // the scrim fade and the drawer's visibility gate below, so nothing
    // re-derives the open/close target a second time.
    final scrimMotion = motionFor(
      context,
      const CurvedMotion(Duration(milliseconds: 160), beuiEaseOut),
      isMovement: false,
    );
    // Panel travel is movement, so reduced motion drops it. `NoMotion` would
    // freeze at whichever value it was seeded with rather than reaching the
    // target (see `_no_motion_semantics_test.dart`), so the drop is applied
    // in the builder below instead of trusted to the motion.
    final panelMotion = motionFor(
      context,
      open
          ? const CurvedMotion(Duration(milliseconds: 220), beuiEaseOut)
          : const CurvedMotion(Duration(milliseconds: 140), beuiEaseOut),
      isMovement: true,
    );

    final panel = FocusScope(
      node: _scope,
      includeSemantics: false,
      onKeyEvent: (_, event) {
        if (event is! KeyDownEvent ||
            event.logicalKey != LogicalKeyboardKey.escape ||
            onDismiss == null) {
          return KeyEventResult.ignored;
        }
        onDismiss();
        return KeyEventResult.handled;
      },
      child: child,
    );

    return SingleMotionBuilder(
      value: open ? 1.0 : 0.0,
      motion: scrimMotion,
      builder: (context, t, stackChild) {
        final v = t.clamp(0.0, 1.0);
        if (v <= 0.001) return const SizedBox.shrink();
        return Positioned.fill(
          child: Stack(
            children: [
              Positioned.fill(
                child: Semantics(
                  button: true,
                  label: 'Close navigation',
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: onDismiss,
                    child: ColoredBox(
                      color: scrimColor.withValues(alpha: scrimColor.a * v),
                    ),
                  ),
                ),
              ),
              SingleMotionBuilder(
                value: open ? 1.0 : 0.0,
                motion: panelMotion,
                builder: (context, panelT, panelChild) {
                  final s = reduce
                      ? (open ? 1.0 : 0.0)
                      : panelT.clamp(0.0, 1.0);
                  return PositionedDirectional(
                    top: 0,
                    bottom: 0,
                    start: -width * (1 - s),
                    width: width,
                    child: panelChild!,
                  );
                },
                child: stackChild,
              ),
            ],
          ),
        );
      },
      child: panel,
    );
  }
}
