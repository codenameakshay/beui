import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../locale/beui_locale.dart';
import '../overlay/beui_overlay.dart';
import '../theme/beui_agent_theme.dart';
import '../theme/beui_colors.dart';
import '../theme/beui_text_theme.dart';
import '../tokens/icons.dart';
import '../tokens/motion.dart';
import '_announcer.dart';
import '_clip_resize_frame.dart';
import '_engine.dart';
import '_focus_ring.dart';
import '_focusable_detector.dart';
import '_hit_target.dart';
import 'button/base.dart';
import 'menu/_menu_highlight.dart';
import 'menu/dropdown_menu.dart';
import 'tooltip.dart';

part '_prompt_commands.dart';
part '_prompt_footer.dart';

// ---------------------------------------------------------------------------
// Public types
// ---------------------------------------------------------------------------

/// One model option in a [BeuiPromptInput] picker.
///
/// Mirrors the source's `PromptModel` (`value` / `label` / optional `icon`).
@immutable
class BeuiPromptModel {
  /// Creates a model option.
  const BeuiPromptModel({
    required this.value,
    required this.label,
    this.icon,
    this.enabled = true,
  });

  /// Stable value committed via [BeuiPromptInput.onModelChange].
  final String value;

  /// Visible label in the trigger and list.
  final String label;

  /// Optional leading glyph (framework-native widget).
  final Widget? icon;

  /// Whether the option can be chosen.
  final bool enabled;
}

/// One entry in the [BeuiPromptInput] actions popover (attach image, skill…).
///
/// Mirrors the source's `PromptAction`.
@immutable
class BeuiPromptAction {
  /// Creates an action entry.
  const BeuiPromptAction({
    required this.value,
    required this.label,
    this.description,
    this.icon,
    this.enabled = true,
  });

  /// Stable value committed via [BeuiPromptInput.onAction].
  final String value;

  /// Primary label.
  final String label;

  /// Optional secondary description under [label].
  final String? description;

  /// Optional leading glyph.
  final Widget? icon;

  /// Whether the action can be chosen.
  final bool enabled;
}

/// One slash command in a [BeuiPromptInput] list.
///
/// Mirrors the source's `PromptCommand`. Typing `/` at the start of a word
/// lists the commands whose [value] or [label] contains what follows it;
/// picking one writes `/value ` into the prompt.
@immutable
class BeuiPromptCommand {
  /// Creates a slash command.
  const BeuiPromptCommand({
    required this.value,
    required this.label,
    this.description,
    this.icon,
  });

  /// What follows the slash. Typing `/value` finds it, and picking it writes
  /// `/value ` into the prompt. Reported through [BeuiPromptInput.onCommand].
  final String value;

  /// Name shown in the list. Also matched while typing.
  final String label;

  /// Muted text beside the label.
  final String? description;

  /// Optional leading glyph. Framework-native, so it can come from any icon set.
  final Widget? icon;
}

/// Delivery state of one composer attachment.
enum BeuiPromptAttachmentStatus {
  /// Uploaded and ready to send.
  ready,

  /// In flight. The chip shows a determinate bar when
  /// [BeuiPromptAttachment.progress] is set, an indeterminate sweep otherwise.
  uploading,

  /// Upload failed. The chip offers retry when
  /// [BeuiPromptInput.onAttachmentRetry] is wired.
  failed,
}

/// One attachment riding along with the prompt, shown as a chip above the
/// field.
///
/// The package ships no file picker (spec §7): the consumer picks files with
/// whatever plugin fits their platform, uploads them, and reflects progress by
/// passing new instances through [BeuiPromptInput.attachments].
@immutable
class BeuiPromptAttachment {
  /// Creates an attachment chip.
  const BeuiPromptAttachment({
    required this.id,
    required this.name,
    this.thumbnail,
    this.icon,
    this.status = BeuiPromptAttachmentStatus.ready,
    this.progress,
    this.error,
  }) : assert(
         progress == null || (progress >= 0 && progress <= 1),
         'progress is a 0-1 fraction.',
       );

  /// Stable identity. Drives the chip's enter/exit animation, so it must not
  /// change as the attachment moves between statuses.
  final String id;

  /// File name shown on the chip.
  final String name;

  /// Optional image preview, rendered as the chip's 20px leading square.
  /// Takes precedence over [icon].
  final ImageProvider? thumbnail;

  /// Optional leading glyph for non-image attachments. Falls back to a generic
  /// file mark.
  final Widget? icon;

  /// Delivery state.
  final BeuiPromptAttachmentStatus status;

  /// Upload progress as a 0-1 fraction, when known.
  final double? progress;

  /// Failure note, surfaced on the chip and read by screen readers.
  final String? error;
}

/// Everything a submit carries: the trimmed prompt, the selected model, and
/// any attachments.
///
/// Delivered through [BeuiPromptInput.onSubmitFull]. The older
/// [BeuiPromptInput.onSubmit] still fires with just text + model, so existing
/// call sites keep working.
@immutable
class BeuiPromptSubmission {
  /// Creates a submission record.
  const BeuiPromptSubmission({
    required this.text,
    this.model,
    this.attachments = const [],
  });

  /// The trimmed prompt. May be empty when [attachments] is not.
  final String text;

  /// The model selected at submit time, if the picker is in use.
  final String? model;

  /// The attachments as they stood at submit time.
  final List<BeuiPromptAttachment> attachments;
}

/// Why a submit attempt did not go through.
///
/// Reported via [BeuiPromptInput.onSubmitBlocked] so a host can add its own
/// handling (queue the message, flash a hint) instead of the press vanishing.
enum BeuiPromptBlockedReason {
  /// Enter pressed while the agent is still generating.
  loading,

  /// Enter pressed with no text and no attachments.
  empty,
}

// ---------------------------------------------------------------------------
// Constants — layout mirrors the source's Tailwind tokens
// ---------------------------------------------------------------------------

/// Source `leading-6` line height used by the auto-grow min/max clamp.
const double _lineHeight = 24;

/// Space above the field's first line (source `pt-1.5`).
const double _fieldTopPad = 6;

/// From the bottom of a one-line prompt's text to the bottom of the box: the
/// empty part of its second row, the gap, the buttons, the padding, the border.
const double _belowCursor = 18 + 4 + 32 + 8 + 1;

/// Source `text-sm` for the composer.
const double _fontSize = 14;

/// Source footer `min-h-8` / icon buttons `size-8`.
const double _footerMinH = 32;

/// English strings for [BeuiPromptInput]. Override per instance with `labels`.
///
/// Namespace `promptInput`, the same keys as the source's `promptInputMessages`.
/// Order: per-instance `labels`, the app's provider, the themed
/// [BeuiAgentStrings] where the component has one, then these English defaults.
const Map<String, String> beuiPromptInputMessages = {
  'placeholder': 'Ask the agent to do something…',
  'label': 'Prompt',
  'addToPrompt': 'Add to prompt',
  'chooseModel': 'Choose model',
  'send': 'Send prompt',
  'stop': 'Stop generating',
  'commands': 'Commands',
};

/// One string. A key the caller or the app overrides wins; otherwise the themed
/// value is used when there is one, and the English default when there is not.
String _promptText(BeuiTranslator t, String key, [String? themed]) {
  final overridden =
      (t.labels?.containsKey(key) ?? false) ||
      (t.provided?.containsKey(key) ?? false);
  if (themed != null && !overridden) return themed;
  return t(key);
}

/// The composer's corner: source `rounded-3xl` (24px). A themed card radius
/// that has been changed from its default still wins, so the shapes knob keeps
/// working.
BorderRadius _composerRadius(BeuiAgentTheme agent) {
  const defaultCard = BorderRadius.all(Radius.circular(16));
  return agent.shapes.card == defaultCard
      ? const BorderRadius.all(Radius.circular(24))
      : agent.shapes.card;
}

// ---------------------------------------------------------------------------
// BeuiPromptInput
// ---------------------------------------------------------------------------

/// An auto-growing agent composer with prompt actions, model selection,
/// keyboard submission, and animated send/stop states — the Flutter port of
/// beUI's `prompt-input`.
///
/// **Composer**: a multi-line field that grows between [minRows] and [maxRows]
/// (source defaults 2…8). Enter submits; Shift+Enter inserts a newline.
///
/// **Slash commands**: typing `/` at the start of a word opens the list of
/// [commands] above the composer. Arrow keys move the highlight, Enter or Tab
/// picks it, and Escape closes the list for that slash. Picking writes
/// `/value ` over the typed word and calls [onCommand].
///
/// **Actions**: a ghost + button opens the library's dropdown menu of
/// [actions] above it; the plus turns into a cross while the menu is open.
/// Choosing an action calls [onAction] and closes the menu.
///
/// **Model**: when [models] is non-empty a pill shows the current model, and
/// its chevron turns as the menu opens. Selection is controlled (`model` +
/// [onModelChange]) or uncontrolled ([defaultModel]).
///
/// **Attachments**: pass [attachments] to render a chip rail above the field,
/// with per-chip remove, upload progress and a retry on failure. Submissions
/// carry them through [onSubmitFull].
///
/// **Send / stop**: the trailing primary icon button shows ↑ when idle and a
/// filled square while [loading] — or a spinner while loading with no [onStop],
/// since a stop control that cannot stop anything is a lie. The swap springs on
/// [beuiSpringSwap] (opacity + y + scale) and now plays a real exit as well as
/// an entrance. Idle submit requires text or an attachment.
///
/// **Keyboard**: Enter submits, Shift+Enter inserts a newline, and Enter that
/// cannot submit (mid-stream, or on an empty composer) inserts a newline and
/// reports through [onSubmitBlocked] rather than vanishing. The `+` menu is
/// fully navigable — Enter/Space/Down to open, Up/Down to move, Home/End for
/// the ends, Esc to close with focus returning to the trigger.
///
/// **Controlled + uncontrolled** for both text (`value` / [defaultValue] /
/// [onValueChange]) and model. Uncontrolled submit clears the field after
/// [onSubmit], matching the source.
///
/// Reduced motion drops the plus rotation, the send/stop movement, and
/// snap-swaps icons (opacity-only).
class BeuiPromptInput extends StatefulWidget {
  /// Creates a prompt input.
  const BeuiPromptInput({
    this.value,
    this.defaultValue = '',
    this.onValueChange,
    this.models = const [],
    this.model,
    this.defaultModel,
    this.onModelChange,
    this.actions = const [],
    this.onAction,
    this.commands = const [],
    this.onCommand,
    this.onSubmit,
    this.onSubmitFull,
    this.onSubmitBlocked,
    this.attachments = const [],
    this.onAttachmentRemoved,
    this.onAttachmentRetry,
    this.loading = false,
    this.onStop,
    this.minRows = 2,
    this.maxRows = 8,
    this.leadingAction,
    this.enabled = true,
    this.placeholder,
    this.semanticLabel,
    this.focusNode,
    this.controller,
    this.autofocus = false,
    this.surfaceColor,
    this.bordered = true,
    this.labels,
    super.key,
  }) : assert(minRows >= 1),
       assert(maxRows >= minRows),
       assert(
         value == null || controller == null,
         'Provide either value (controlled) or controller, not both.',
       );

  /// Controlled text. When null the field owns its state (seeded from
  /// [defaultValue] or [controller]).
  final String? value;

  /// Uncontrolled initial text.
  final String defaultValue;

  /// Called on every text edit.
  final ValueChanged<String>? onValueChange;

  /// Models offered by the picker. Empty hides the picker.
  final List<BeuiPromptModel> models;

  /// Controlled selected model value.
  final String? model;

  /// Uncontrolled initial model (falls back to `models.first.value`).
  final String? defaultModel;

  /// Called when the selected model changes.
  final ValueChanged<String>? onModelChange;

  /// Actions offered by the + popover. Empty hides the + button.
  final List<BeuiPromptAction> actions;

  /// Called with an action's [BeuiPromptAction.value] when chosen.
  final ValueChanged<String>? onAction;

  /// Slash commands. Typing `/` at the start of a word lists them above the
  /// input. Hidden when empty.
  final List<BeuiPromptCommand> commands;

  /// Called with the command's [BeuiPromptCommand.value] when a slash command
  /// is picked, after the prompt has been updated.
  final ValueChanged<String>? onCommand;

  /// Called with the trimmed prompt and optional current model on submit.
  ///
  /// Kept for source parity and backward compatibility; it carries no
  /// attachments. Use [onSubmitFull] when the composer accepts attachments —
  /// both fire, in that order.
  final void Function(String value, String? model)? onSubmit;

  /// Called on submit with the full record: text, model and [attachments].
  final ValueChanged<BeuiPromptSubmission>? onSubmitFull;

  /// Called when a submit attempt was refused, with the reason.
  ///
  /// A blocked Enter (during generation, or on an empty composer) inserts a
  /// newline so the user can keep drafting, flashes the stop button while
  /// streaming, and reports here.
  final ValueChanged<BeuiPromptBlockedReason>? onSubmitBlocked;

  /// Attachments riding along with the prompt, shown as a chip rail above the
  /// field. Empty (the default) renders no rail at all.
  ///
  /// The list is owned by the consumer: handle [onAttachmentRemoved] and
  /// [onAttachmentRetry] and pass a new list back down.
  final List<BeuiPromptAttachment> attachments;

  /// Called with the attachment whose × was activated.
  final ValueChanged<BeuiPromptAttachment>? onAttachmentRemoved;

  /// Called with a failed attachment whose retry was activated. When null,
  /// failed chips show no retry affordance.
  final ValueChanged<BeuiPromptAttachment>? onAttachmentRetry;

  /// When true the send button becomes a stop control.
  final bool loading;

  /// Invoked when the stop button is pressed while [loading].
  final VoidCallback? onStop;

  /// Minimum textarea rows (source default 2).
  final int minRows;

  /// Maximum textarea rows before scrolling (source default 8).
  final int maxRows;

  /// Optional widget inserted after the actions button (source `leadingAction`).
  final Widget? leadingAction;

  /// Whether the composer accepts input.
  final bool enabled;

  /// Placeholder when empty. Defaults to
  /// [BeuiAgentStrings.promptPlaceholder].
  final String? placeholder;

  /// Accessibility label for the text field (source `aria-label`). Defaults to
  /// [BeuiAgentStrings.promptSemanticLabel].
  final String? semanticLabel;

  /// Optional external focus node.
  final FocusNode? focusNode;

  /// Optional external controller (uncontrolled text path).
  final TextEditingController? controller;

  /// Autofocus the field on mount.
  final bool autofocus;

  /// Overrides the composer fill. Defaults to `BeuiColors.background` (source
  /// `bg-background`). Embedded composers use the source's `bg-muted`.
  final Color? surfaceColor;

  /// Draws the resting + focus-within border (source `border border-border/80
  /// focus-within:border-foreground/25`). Pass false for the source's
  /// `border-0 focus-within:border-transparent` embedded variant.
  final bool bordered;

  /// Overrides any built-in string, keyed as [beuiPromptInputMessages]. A
  /// [placeholder] or [semanticLabel] given directly still wins over it.
  final Map<String, String>? labels;

  @override
  State<BeuiPromptInput> createState() => _BeuiPromptInputState();
}

class _BeuiPromptInputState extends State<BeuiPromptInput> {
  late TextEditingController _controller;
  late FocusNode _focusNode;
  bool _ownsController = false;
  bool _ownsFocus = false;

  String? _internalModel;
  bool _actionsOpen = false;
  bool _modelsOpen = false;
  bool _focused = false;

  // Slash commands. Escape closes the list for the slash it was opened by.
  int _dismissedAt = -1;
  // The highlighted row, by id, stamped with the query it was placed under.
  String? _cursorId;
  String? _cursorQuery;
  // Whether the highlight glides (a pointer moved it) or jumps (the keyboard).
  bool _glide = false;
  // The last list shown, kept while its panel leaves.
  _SlashState? _commandsView;
  // One tap group for the list and the field, so a press on the list keeps
  // focus in the field.
  final Object _tapGroup = Object();
  // The text as of the last edit, to see whether a slash was just typed.
  String _lastText = '';

  // The caller's own handler on a focus node it passed in. It runs first, and
  // goes back on the node when the composer lets go of it.
  FocusOnKeyEventCallback? _callerKeys;
  // Enter was taken on the way down, so its repeats must not type newlines.
  bool _enterTaken = false;
  // Escape already closed the list through the overlay, before the key
  // reached the field. The field still has to keep it from what is around.
  bool _escapeTaken = false;

  /// Bumped each time Enter is swallowed mid-stream, to flash the stop button.
  int _stopPulse = 0;

  // Auto-grow measurement cache — see [_composerHeight].
  String? _measuredText;
  double? _measuredWidth;
  TextStyle? _measuredStyle;
  TextScaler? _measuredScaler;
  int? _measuredMaxRows;
  double _measuredHeight = 0;

  String get _text => widget.value ?? _controller.text;

  String? get _modelValue {
    if (widget.model != null) return widget.model;
    if (_internalModel != null) return _internalModel;
    if (widget.models.isEmpty) return null;
    return widget.defaultModel ?? widget.models.first.value;
  }

  /// An attachment-only message is a real message — an image with no caption
  /// is the commonest one — so the send button lights up for either.
  bool get _hasPayload =>
      _text.trim().isNotEmpty || widget.attachments.isNotEmpty;

  bool get _canSubmit => _hasPayload && widget.enabled && !widget.loading;

  @override
  void initState() {
    super.initState();
    if (widget.controller != null) {
      _controller = widget.controller!;
    } else {
      _ownsController = true;
      _controller = TextEditingController(
        text: widget.value ?? widget.defaultValue,
      );
    }
    if (widget.focusNode != null) {
      _focusNode = widget.focusNode!;
    } else {
      _ownsFocus = true;
      _focusNode = FocusNode(debugLabel: 'BeuiPromptInput');
    }
    _attachFocus();
    _lastText = _controller.text;
    _controller.addListener(_onTextTick);
    _internalModel =
        widget.defaultModel ??
        (widget.models.isNotEmpty ? widget.models.first.value : null);
  }

  @override
  void didUpdateWidget(BeuiPromptInput oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.controller != oldWidget.controller) {
      _controller.removeListener(_onTextTick);
      if (_ownsController) _controller.dispose();
      if (widget.controller != null) {
        _ownsController = false;
        _controller = widget.controller!;
      } else {
        _ownsController = true;
        _controller = TextEditingController(
          text: widget.value ?? widget.defaultValue,
        );
      }
      _controller.addListener(_onTextTick);
      _lastText = _controller.text;
    } else if (widget.value != null) {
      // Compared with the field, not with the last value: a parent that caps
      // an edit passes the same value again.
      _showValue();
    } else if (oldWidget.value != null && widget.controller == null) {
      // Controlled back to null: the field starts again from its default.
      _controller.text = widget.defaultValue;
    }

    // A controlled model going back to null hands the picker back to its own
    // state, which starts again from the default rather than a stale pick.
    if (oldWidget.model != null && widget.model == null) {
      _internalModel =
          widget.defaultModel ??
          (widget.models.isNotEmpty ? widget.models.first.value : null);
    }

    if (widget.focusNode != oldWidget.focusNode) {
      _detachFocus();
      if (_ownsFocus) _focusNode.dispose();
      if (widget.focusNode != null) {
        _ownsFocus = false;
        _focusNode = widget.focusNode!;
      } else {
        _ownsFocus = true;
        _focusNode = FocusNode(debugLabel: 'BeuiPromptInput');
      }
      _attachFocus();
      _focused = _focusNode.hasFocus;
    }
  }

  @override
  void dispose() {
    _controller.removeListener(_onTextTick);
    _detachFocus();
    if (_ownsController) _controller.dispose();
    if (_ownsFocus) _focusNode.dispose();
    super.dispose();
  }

  void _attachFocus() {
    _callerKeys = _focusNode.onKeyEvent;
    _focusNode
      ..addListener(_onFocusChange)
      ..onKeyEvent = _onFieldKey;
  }

  void _detachFocus() {
    _focusNode
      ..removeListener(_onFocusChange)
      ..onKeyEvent = _callerKeys;
    _callerKeys = null;
  }

  /// Puts the controlled value back in the field when the two differ.
  void _showValue() {
    final value = widget.value;
    if (value == null || value == _controller.text) return;
    _controller.value = TextEditingValue(
      text: value,
      selection: TextSelection.collapsed(offset: value.length),
    );
  }

  /// Reports an edit. A parent that has not taken it by the next frame keeps
  /// its own text in the field, as a controlled textarea does.
  void _report(String text) {
    widget.onValueChange?.call(text);
    if (widget.value == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _showValue();
    });
  }

  void _onFocusChange() {
    final next = _focusNode.hasFocus;
    if (next != _focused) setState(() => _focused = next);
  }

  void _onTextTick() {
    if (!mounted) return;
    final text = _controller.text;
    final selection = _controller.selection;
    final caret = selection.isValid ? selection.start : text.length;
    // A slash typed again reopens the list that Escape closed.
    if (text.length > _lastText.length &&
        caret > 0 &&
        caret <= text.length &&
        text[caret - 1] == '/') {
      _dismissedAt = -1;
    }
    _lastText = text;
    // A highlight whose row has left the list, or whose query has moved on,
    // is dropped rather than left to revive when the row comes back.
    if (_cursorId != null) {
      final slash = _resolveSlash();
      if (slash.query != _cursorQuery ||
          slash.matches.every((command) => command.value != _cursorId)) {
        _cursorId = null;
        _cursorQuery = null;
      }
    }
    // Rebuilds for the caret too, so the list follows a caller who moves the
    // selection, not only one who edits the text.
    setState(() {});
  }

  void _setModel(String next) {
    if (widget.model == null) setState(() => _internalModel = next);
    widget.onModelChange?.call(next);
  }

  void _submit() {
    final prompt = _text.trim();
    if (!_canSubmit) return;
    widget.onSubmit?.call(prompt, _modelValue);
    widget.onSubmitFull?.call(
      BeuiPromptSubmission(
        text: prompt,
        model: _modelValue,
        attachments: List.unmodifiable(widget.attachments),
      ),
    );
    // Uncontrolled: clear after submit (source behaviour).
    if (widget.value == null) {
      _controller.clear();
      widget.onValueChange?.call('');
    }
    _focusNode.requestFocus();
  }

  KeyEventResult _onFieldKey(FocusNode node, KeyEvent event) {
    final caller = _callerKeys?.call(node, event) ?? KeyEventResult.ignored;
    if (caller != KeyEventResult.ignored) return caller;
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    if (event is KeyDownEvent) _enterTaken = false;
    final escapeTaken = _escapeTaken;
    _escapeTaken = false;
    final key = event.logicalKey;
    final isEnter =
        key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter;
    final shift = HardwareKeyboard.instance.isShiftPressed;
    if (key == LogicalKeyboardKey.escape && escapeTaken) {
      return KeyEventResult.handled;
    }
    if (isEnter && _enterTaken) return KeyEventResult.handled;
    // Nothing is captured while an IME composition is active.
    final composing = _controller.value.composing;
    final isComposing = composing.isValid && !composing.isCollapsed;

    if (!isComposing && widget.enabled) {
      final slash = _resolveSlash();
      if (slash.open) {
        // Repeats count too, so holding an arrow key keeps moving.
        if (key == LogicalKeyboardKey.arrowDown) {
          _stepCommand(1);
          return KeyEventResult.handled;
        }
        if (key == LogicalKeyboardKey.arrowUp) {
          _stepCommand(-1);
          return KeyEventResult.handled;
        }
        if ((isEnter && !shift) || key == LogicalKeyboardKey.tab) {
          final active = slash.active;
          if (active != null) _pickCommand(active);
          _enterTaken = isEnter;
          return KeyEventResult.handled;
        }
        if (key == LogicalKeyboardKey.escape) {
          _dismissCommands();
          return KeyEventResult.handled;
        }
      }
    }

    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    if (!isEnter) return KeyEventResult.ignored;
    // Shift+Enter → newline (let the field handle it).
    if (shift) return KeyEventResult.ignored;
    if (isComposing) return KeyEventResult.ignored;
    if (!widget.enabled) return KeyEventResult.ignored;

    // Blocked sends return `ignored` rather than swallowing the keystroke, so
    // Enter on an empty or mid-stream composer becomes the newline the user
    // can keep drafting with instead of doing nothing at all.
    if (widget.loading) {
      // Plus a visible answer to "why didn't that send?": draw the eye to the
      // control that can actually act right now.
      setState(() => _stopPulse++);
      widget.onSubmitBlocked?.call(BeuiPromptBlockedReason.loading);
      return KeyEventResult.ignored;
    }
    if (!_hasPayload) {
      widget.onSubmitBlocked?.call(BeuiPromptBlockedReason.empty);
      return KeyEventResult.ignored;
    }
    _enterTaken = true;
    _submit();
    return KeyEventResult.handled;
  }

  /// The composer's font size and line-height multiplier, resolved once from
  /// [BeuiAgentTheme.typography.assistantBody] with the source's `text-sm
  /// leading-6` fallback — every composer style and metric derives from this.
  ({double fontSize, double height}) _composerMetrics(BeuiAgentTheme agent) {
    final body = agent.typography.assistantBody;
    return (
      fontSize: body.fontSize ?? _fontSize,
      height: body.height ?? _lineHeight / _fontSize,
    );
  }

  /// Composer text style — source `text-sm leading-6` with default tracking.
  ///
  /// [TextLeadingDistribution.even] is CSS's line-box model: the extra leading
  /// splits evenly above and below the glyphs.
  TextStyle _composerStyle(BeuiColors colors, BeuiAgentTheme agent) {
    final m = _composerMetrics(agent);
    return TextStyle(
      fontSize: m.fontSize,
      height: m.height,
      leadingDistribution: TextLeadingDistribution.even,
      // An unset letterSpacing inherits the host theme's body style (0.25–0.5
      // under Material) and widens the line by ~0.5px per character.
      letterSpacing: 0,
      color: colors.foreground,
    );
  }

  /// The style the field draws with: [_composerStyle] over the theme's own
  /// input style, which is where the font family comes from.
  TextStyle _drawnStyle(BuildContext context, TextStyle style) {
    final theme = Theme.of(context);
    final base = theme.useMaterial3
        ? theme.textTheme.bodyLarge
        : theme.textTheme.titleMedium;
    return base?.merge(style) ?? style;
  }

  StrutStyle _composerStrut(BeuiAgentTheme agent) {
    final m = _composerMetrics(agent);
    return StrutStyle(
      fontSize: m.fontSize,
      height: m.height,
      leadingDistribution: TextLeadingDistribution.even,
      // The empty field reports its baseline from this. Without it the
      // placeholder sits lower than the text that replaces it.
      forceStrutHeight: true,
    );
  }

  /// The source's `resizeTextarea`: measure the wrapped text in a mirror of the
  /// field's content box, then clamp its height to [minRows]…[maxRows].
  ///
  /// This runs in `build`, so laying out the *entire* prompt on every keystroke
  /// would jank on every character after pasting a long document. Two guards
  /// keep it cheap:
  ///
  ///  * The result is memoised on everything it depends on (text, available
  ///    width, drawn style and text scale), so a rebuild that changes
  ///    none of them — a focus change, a hover, an animation tick — reuses it.
  ///  * The painter is capped at [maxRows] lines. Past that the height is
  ///    clamped anyway, so laying out the remaining thousands of lines only to
  ///    throw the number away is pure waste; `maxLines` makes it stop.
  double _composerHeight(BuildContext context, double maxWidth) {
    final agent = BeuiAgentTheme.of(context);
    final metrics = _composerMetrics(agent);
    final scaler = MediaQuery.textScalerOf(context);
    final lineHeight = scaler.scale(metrics.fontSize) * metrics.height;
    final style = _drawnStyle(
      context,
      _composerStyle(BeuiColors.resolve(context), agent),
    );
    // The field's content box is inset by the source's `px-2`, and an editable
    // keeps room for its 2px caret and a 1px gap at the end of the line.
    final textWidth = maxWidth.isFinite ? maxWidth - 16 - 3 : double.infinity;
    final text = _controller.text;

    final cacheHit =
        _measuredText == text &&
        _measuredWidth == textWidth &&
        _measuredStyle == style &&
        _measuredScaler == scaler &&
        _measuredMaxRows == widget.maxRows;

    if (!cacheHit) {
      var height = lineHeight;
      if (textWidth.isFinite && textWidth > 0) {
        final painter = TextPainter(
          // The source appends a zero-width space so a trailing newline counts.
          text: TextSpan(text: '$text​', style: style),
          textScaler: scaler,
          strutStyle: _composerStrut(agent),
          textDirection: Directionality.of(context),
          maxLines: widget.maxRows,
        )..layout(maxWidth: textWidth);
        // Not rows times [lineHeight]: the engine rounds each line, so at some
        // text scales that falls short and a prompt that fits would scroll.
        height = painter.height;
        painter.dispose();
      }
      _measuredText = text;
      _measuredWidth = textWidth;
      _measuredStyle = style;
      _measuredScaler = scaler;
      _measuredMaxRows = widget.maxRows;
      _measuredHeight = height;
    }

    // The source's height holds only the lines, so its `pt-1.5` pushes the last
    // one 6px out of the box and cuts the tails off its letters. Room for it is
    // added once the lines fill the box; a shorter prompt is the source's size.
    return math.max(
      _measuredHeight + _fieldTopPad,
      widget.minRows * lineHeight,
    );
  }

  // ---------------------------------------------------------------------------
  // Slash commands
  // ---------------------------------------------------------------------------

  /// What the slash list shows for the text and caret as they are right now.
  /// Read from the controller, so a caller that edits the text or selection
  /// through it is followed.
  _SlashState _resolveSlash() {
    if (!widget.enabled || widget.commands.isEmpty) return _SlashState.none;
    final text = _controller.text;
    final selection = _controller.selection;
    final caret = selection.isValid
        ? math.min(selection.start, text.length)
        : text.length;
    final slash = _slashPattern.firstMatch(text.substring(0, caret));
    if (slash == null) return _SlashState.none;
    final typed = slash.group(1)!;
    final query = typed.toLowerCase();
    final slashAt = caret - typed.length - 1;
    final matches = [
      for (final command in widget.commands)
        if (command.value.toLowerCase().contains(query) ||
            command.label.toLowerCase().contains(query))
          command,
    ];
    var index = -1;
    if (_cursorId != null && _cursorQuery == query) {
      index = matches.indexWhere((command) => command.value == _cursorId);
    }
    return _SlashState(
      slashAt: slashAt,
      caret: caret,
      query: query,
      matches: matches,
      open: matches.isNotEmpty && slashAt != _dismissedAt,
      activeIndex: index < 0 ? 0 : index,
    );
  }

  /// A pointer moved onto [command]: the highlight glides there.
  void _hoverCommand(BeuiPromptCommand command) {
    final slash = _resolveSlash();
    if (!slash.open || slash.active?.value == command.value) return;
    setState(() {
      _glide = true;
      _cursorId = command.value;
      _cursorQuery = slash.query;
    });
  }

  /// An arrow key moved the highlight one row. It jumps, and stops at the ends.
  void _stepCommand(int direction) {
    final slash = _resolveSlash();
    if (!slash.open) return;
    final last = slash.matches.length - 1;
    final next = math.min(math.max(slash.activeIndex + direction, 0), last);
    setState(() {
      _glide = false;
      _cursorId = slash.matches[next].value;
      _cursorQuery = slash.query;
    });
  }

  /// Writes `/value ` over the typed word, keeps the text after the caret, and
  /// puts the caret after the space.
  void _pickCommand(BeuiPromptCommand command) {
    final slash = _resolveSlash();
    if (slash.slashAt < 0) return;
    final text = _controller.text;
    final inserted = '/${command.value} ';
    final next =
        text.substring(0, slash.slashAt) +
        inserted +
        text.substring(slash.caret);
    final nextCaret = slash.slashAt + inserted.length;
    _controller.value = TextEditingValue(
      text: next,
      selection: TextSelection.collapsed(offset: nextCaret),
    );
    setState(() {
      _cursorId = null;
      _cursorQuery = null;
      _glide = false;
    });
    _report(next);
    widget.onCommand?.call(command.value);
    _focusNode.requestFocus();
  }

  /// Escape: closes the list for this slash. Another slash reopens it.
  void _dismissCommands() {
    final slash = _resolveSlash();
    if (slash.slashAt < 0) return;
    setState(() => _dismissedAt = slash.slashAt);
  }

  /// Escape, heard by the overlay before the key reaches the field.
  void _dismissFromOverlay() {
    _escapeTaken = _focusNode.hasPrimaryFocus;
    _dismissCommands();
  }

  // ---------------------------------------------------------------------------
  // Build
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final colors = BeuiColors.resolve(context);
    final agent = BeuiAgentTheme.of(context);
    final reduce = MediaQuery.disableAnimationsOf(context);
    final swapMotion = motionFor(context, beuiSpringSwap, isMovement: true);
    final t = BeuiTranslator.of(
      context,
      'promptInput',
      beuiPromptInputMessages,
      widget.labels,
    );

    final slash = _resolveSlash();
    // The panel keeps the last list it showed while it leaves, so it does not
    // collapse to nothing during its exit.
    if (slash.open) _commandsView = slash;
    final view = slash.open ? slash : (_commandsView ?? _SlashState.none);
    final active = slash.active;
    final announcement = active == null ? '' : _announce(active);

    final borderColor = _focused
        ? colors.foreground.withValues(alpha: 0.25)
        : colors.border.withValues(alpha: colors.border.a * 0.8);

    final composer = Opacity(
      opacity: widget.enabled ? 1 : 0.6,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        curve: Curves.ease,
        decoration: BoxDecoration(
          color: widget.surfaceColor ?? colors.background,
          // `border-0` in the source removes the box entirely — a transparent
          // 1px border would still inset the child and make the shell 2px
          // taller than the site's.
          border: widget.bordered
              ? Border.all(
                  color: borderColor,
                  width: agent.structure.borderWidth,
                )
              : null,
          borderRadius: _composerRadius(agent),
        ),
        padding: const EdgeInsets.all(8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (widget.attachments.isNotEmpty)
              _AttachmentRail(
                colors: colors,
                attachments: widget.attachments,
                enabled: widget.enabled,
                reduce: reduce,
                onRemove: widget.onAttachmentRemoved,
                onRetry: widget.onAttachmentRetry,
              ),
            // Names the composer without nesting a second edit box inside the
            // first — MergeSemantics folds the field's own textField node
            // into this one instead of declaring a sibling that duplicates
            // it, so a screen reader announces the composer once.
            MergeSemantics(
              child: Semantics(
                label:
                    widget.semanticLabel ??
                    _promptText(t, 'label', agent.strings.promptSemanticLabel),
                child: DefaultTextHeightBehavior(
                  // CSS puts half of `leading-6`'s extra leading above the first
                  // line; Flutter's paragraph default leaves the first ascent at
                  // the font's natural value, parking the text ~4px high.
                  textHeightBehavior: const TextHeightBehavior(
                    leadingDistribution: TextLeadingDistribution.even,
                  ),
                  child: LayoutBuilder(
                    builder: (context, constraints) => SizedBox(
                      // The source sizes the textarea's *border box* to
                      // `clamp(scrollHeight, minRows*24, maxRows*24)` off an
                      // invisible mirror div, so the `pt-1.5` lives inside that
                      // height. Flutter's minLines/maxLines would always add the
                      // padding on top; this does so only when it is needed.
                      height: _composerHeight(context, constraints.maxWidth),
                      child: TextField(
                        controller: _controller,
                        focusNode: _focusNode,
                        groupId: _tapGroup,
                        enabled: widget.enabled,
                        autofocus: widget.autofocus,
                        expands: true,
                        maxLines: null,
                        minLines: null,
                        textAlignVertical: TextAlignVertical.top,
                        keyboardType: TextInputType.multiline,
                        textInputAction: TextInputAction.newline,
                        style: _composerStyle(colors, agent),
                        strutStyle: _composerStrut(agent),
                        cursorColor: colors.foreground,
                        // Flutter keeps the text cursor clear of the keyboard.
                        // The buttons under it have to be, too.
                        scrollPadding: const EdgeInsets.fromLTRB(
                          20,
                          20,
                          20,
                          _belowCursor + 20,
                        ),
                        decoration: InputDecoration(
                          isDense: true,
                          // Desktop's compact density would move the text up
                          // and let its last line out of the box.
                          visualDensity: VisualDensity.standard,
                          border: InputBorder.none,
                          // A placeholder that wraps must not push up the text
                          // that replaced it.
                          maintainHintSize: false,
                          // source `px-2 pt-1.5`
                          contentPadding: const EdgeInsets.fromLTRB(
                            8,
                            _fieldTopPad,
                            8,
                            0,
                          ),
                          hintText:
                              widget.placeholder ??
                              _promptText(
                                t,
                                'placeholder',
                                agent.strings.promptPlaceholder,
                              ),
                          hintStyle: _composerStyle(colors, agent).copyWith(
                            // Full-strength `mutedForeground` (5.9:1) keeps the
                            // composer's only label above the AA floor.
                            color: colors.mutedForeground,
                          ),
                        ),
                        onChanged: (v) {
                          _report(v);
                          if (widget.value == null) setState(() {});
                        },
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 4),
            _Footer(
              colors: colors,
              reduce: reduce,
              swapMotion: swapMotion,
              enabled: widget.enabled,
              loading: widget.loading,
              canSubmit: _canSubmit,
              stopPulse: _stopPulse,
              actions: widget.actions,
              actionsOpen: _actionsOpen,
              onActionsOpenChange: (v) => setState(() => _actionsOpen = v),
              onAction: (v) {
                widget.onAction?.call(v);
                if (!mounted) return;
                setState(() => _actionsOpen = false);
              },
              leadingAction: widget.leadingAction,
              models: widget.models,
              modelValue: _modelValue,
              modelsOpen: _modelsOpen,
              onModelsOpenChange: (v) => setState(() => _modelsOpen = v),
              onModelChange: _setModel,
              onSubmit: _submit,
              onStop: widget.onStop,
              strings: _FooterStrings(
                addToPrompt: t('addToPrompt'),
                chooseModel: t('chooseModel'),
                send: t('send'),
                stop: _promptText(t, 'stop', agent.strings.stopGenerating),
              ),
            ),
          ],
        ),
      ),
    );

    // The composer is the anchor. The list floats above it through the
    // overlay, so it never takes layout room from the composer.
    return LayoutBuilder(
      builder: (context, constraints) => BeuiOverlay(
        open: slash.open,
        barrier: false,
        trapFocus: false,
        onDismiss: _dismissFromOverlay,
        enterDuration: const Duration(milliseconds: 180),
        exitDuration: const Duration(milliseconds: 120),
        overlayBuilder: (context, animation, link) => _CommandsOverlay(
          animation: animation,
          link: link,
          width: constraints.hasBoundedWidth ? constraints.maxWidth : null,
          reduce: reduce,
          borderWidth: agent.structure.borderWidth,
          commands: view.matches,
          activeValue: view.active?.value,
          glide: _glide,
          label: t('commands'),
          announcement: announcement,
          tapGroup: _tapGroup,
          onPick: _pickCommand,
          onHover: _hoverCommand,
        ),
        child: composer,
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Attachment rail
// ---------------------------------------------------------------------------

/// Chip height: 28px, so a 20px thumbnail clears its 4px inset on both sides,
/// and taller when large text needs it.
double _chipHeight(BuildContext context) =>
    math.max(28, MediaQuery.textScalerOf(context).scale(12) * 1.5 + 8);

/// The horizontal chip rail above the field.
///
/// The composer had no attachment surface at all: no model, no chips, no
/// per-attachment remove, and `onSubmit` could not carry a file even if the
/// host had one. Attaching was an `onAction('image')` intent that went nowhere.
///
/// The rail scrolls horizontally rather than wrapping, so a composer with eight
/// attachments stays the height the user sized it to.
class _AttachmentRail extends StatelessWidget {
  const _AttachmentRail({
    required this.colors,
    required this.attachments,
    required this.enabled,
    required this.reduce,
    required this.onRemove,
    required this.onRetry,
  });

  final BeuiColors colors;
  final List<BeuiPromptAttachment> attachments;
  final bool enabled;
  final bool reduce;
  final ValueChanged<BeuiPromptAttachment>? onRemove;
  final ValueChanged<BeuiPromptAttachment>? onRetry;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: SizedBox(
        height: _chipHeight(context),
        child: Semantics(
          container: true,
          explicitChildNodes: true,
          label: 'Attachments',
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: EdgeInsets.zero,
            itemCount: attachments.length,
            separatorBuilder: (_, _) => const SizedBox(width: 6),
            itemBuilder: (context, i) {
              final a = attachments[i];
              return _AttachmentChip(
                key: ValueKey(a.id),
                colors: colors,
                attachment: a,
                enabled: enabled,
                reduce: reduce,
                onRemove: onRemove == null ? null : () => onRemove!(a),
                onRetry:
                    onRetry == null ||
                        a.status != BeuiPromptAttachmentStatus.failed
                    ? null
                    : () => onRetry!(a),
              );
            },
          ),
        ),
      ),
    );
  }
}

/// One attachment chip: leading thumbnail or glyph, truncated name, and a
/// remove ×, with an upload wash while in flight and a retry when failed.
class _AttachmentChip extends StatelessWidget {
  const _AttachmentChip({
    required this.colors,
    required this.attachment,
    required this.enabled,
    required this.reduce,
    required this.onRemove,
    required this.onRetry,
    super.key,
  });

  final BeuiColors colors;
  final BeuiPromptAttachment attachment;
  final bool enabled;
  final bool reduce;
  final VoidCallback? onRemove;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final a = attachment;
    final icons = BeuiAgentTheme.of(context).icons;
    final failed = a.status == BeuiPromptAttachmentStatus.failed;
    final uploading = a.status == BeuiPromptAttachmentStatus.uploading;

    final Widget leading;
    if (a.thumbnail != null) {
      leading = ClipRRect(
        borderRadius: BorderRadius.circular(5),
        child: Image(
          image: a.thumbnail!,
          width: 20,
          height: 20,
          fit: BoxFit.cover,
        ),
      );
    } else {
      leading = SizedBox(
        width: 20,
        height: 20,
        child: Center(
          child: IconTheme.merge(
            data: IconThemeData(
              size: 14,
              color: failed ? colors.destructive : colors.mutedForeground,
            ),
            child: a.icon ?? Icon(failed ? icons.warning : icons.file),
          ),
        ),
      );
    }

    Widget body = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const SizedBox(width: 4),
        leading,
        const SizedBox(width: 6),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 132),
          child: Text(
            a.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            softWrap: false,
            style: TextStyle(
              fontSize: 12,
              letterSpacing: 0,
              color: failed ? colors.destructive : colors.foreground,
            ),
          ),
        ),
        const SizedBox(width: 2),
        if (failed && onRetry != null)
          _ChipAction(
            colors: colors,
            icon: icons.retry,
            label: 'Retry ${a.name}',
            tint: colors.destructive,
            onPressed: enabled ? onRetry : null,
          ),
        if (onRemove != null)
          _ChipAction(
            colors: colors,
            icon: icons.close,
            label: 'Remove ${a.name}',
            onPressed: enabled ? onRemove : null,
          ),
        const SizedBox(width: 2),
      ],
    );

    // The upload wash rides *behind* the content so the name stays readable
    // throughout, rather than the chip swapping out for a progress bar.
    if (uploading) {
      body = Stack(
        children: [
          Positioned.fill(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: _UploadWash(
                  progress: a.progress,
                  reduce: reduce,
                  color: colors.foreground.withValues(alpha: 0.08),
                ),
              ),
            ),
          ),
          body,
        ],
      );
    }

    return Semantics(
      container: true,
      // Without this the chip node merges its descendants and swallows the
      // remove/retry buttons, leaving the rail navigable but not operable.
      explicitChildNodes: true,
      label: a.name,
      // Status and any failure reason travel with the chip, so the rail is
      // navigable without sight of the wash or the tint.
      value: switch (a.status) {
        BeuiPromptAttachmentStatus.ready => 'Attached',
        BeuiPromptAttachmentStatus.uploading =>
          a.progress == null
              ? 'Uploading'
              : 'Uploading, ${(a.progress! * 100).round()}%',
        BeuiPromptAttachmentStatus.failed => a.error ?? 'Upload failed',
      },
      liveRegion: failed,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: failed
              ? colors.destructive.withValues(alpha: 0.1)
              : colors.muted,
          border: Border.all(
            color: failed
                ? colors.destructive.withValues(alpha: 0.4)
                : colors.border,
          ),
          borderRadius: BorderRadius.circular(8),
        ),
        child: SizedBox(height: _chipHeight(context), child: body),
      ),
    );
  }
}

/// The in-flight wash: a determinate fill when [progress] is known, an
/// indeterminate sweep when it is not.
///
/// Under reduced motion the sweep is dropped (a determinate fill still updates,
/// because that is information rather than decoration).
class _UploadWash extends StatefulWidget {
  const _UploadWash({
    required this.progress,
    required this.reduce,
    required this.color,
  });

  final double? progress;
  final bool reduce;
  final Color color;

  @override
  State<_UploadWash> createState() => _UploadWashState();
}

class _UploadWashState extends State<_UploadWash>
    with SingleTickerProviderStateMixin {
  late final AnimationController _sweep;

  @override
  void initState() {
    super.initState();
    _sweep = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    );
    _syncSweep();
  }

  @override
  void didUpdateWidget(_UploadWash old) {
    super.didUpdateWidget(old);
    _syncSweep();
  }

  /// Runs only while there is no progress to show.
  void _syncSweep() {
    final sweeping = widget.progress == null && !widget.reduce;
    if (sweeping == _sweep.isAnimating) return;
    if (sweeping) {
      _sweep.repeat();
    } else {
      _sweep.stop();
    }
  }

  @override
  void dispose() {
    _sweep.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final progress = widget.progress;
    if (progress != null) {
      return SingleMotionBuilder(
        value: progress.clamp(0.0, 1.0),
        motion: const CurvedMotion(Duration(milliseconds: 280), beuiEaseOut),
        active: !widget.reduce,
        builder: (context, t, _) => FractionallySizedBox(
          widthFactor: t.clamp(0.0, 1.0),
          heightFactor: 1,
          child: ColoredBox(color: widget.color),
        ),
      );
    }
    if (widget.reduce) {
      return FractionallySizedBox(
        widthFactor: 1,
        heightFactor: 1,
        child: ColoredBox(color: widget.color),
      );
    }
    return AnimatedBuilder(
      animation: _sweep,
      builder: (context, _) {
        // 0 → 1 → 0, so the fill breathes rather than snapping back.
        final t = 1 - (1 - 2 * _sweep.value).abs();
        return FractionallySizedBox(
          widthFactor: 0.15 + 0.85 * t,
          heightFactor: 1,
          child: ColoredBox(color: widget.color),
        );
      },
    );
  }
}

/// A chip's trailing control (remove, retry) with the full contract: button
/// semantics, keyboard activation, a focus ring and 44px of hit slop over a
/// 20px glyph.
class _ChipAction extends StatefulWidget {
  const _ChipAction({
    required this.colors,
    required this.icon,
    required this.label,
    required this.onPressed,
    this.tint,
  });

  final BeuiColors colors;
  final IconData icon;
  final String label;
  final VoidCallback? onPressed;
  final Color? tint;

  @override
  State<_ChipAction> createState() => _ChipActionState();
}

class _ChipActionState extends State<_ChipAction> {
  bool _hovered = false;
  bool _focusVisible = false;

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onPressed != null;
    final base = widget.tint ?? widget.colors.mutedForeground;
    return BeuiMinHitTarget(
      child: Semantics(
        button: true,
        enabled: enabled,
        label: widget.label,
        onTap: widget.onPressed,
        child: BeuiFocusableDetector(
          enabled: enabled,
          mouseCursor: enabled
              ? SystemMouseCursors.click
              : SystemMouseCursors.basic,
          shortcuts: const <ShortcutActivator, Intent>{
            SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
            SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
          },
          actions: <Type, Action<Intent>>{
            ActivateIntent: CallbackAction<ActivateIntent>(
              onInvoke: (_) {
                widget.onPressed?.call();
                return null;
              },
            ),
          },
          onShowFocusHighlight: (v) => setState(() => _focusVisible = v),
          onShowHoverHighlight: (v) => setState(() => _hovered = v),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: widget.onPressed,
            child: BeuiFocusRing(
              focused: _focusVisible,
              borderRadius: BorderRadius.circular(6),
              child: SizedBox(
                width: 20,
                height: 20,
                child: Center(
                  child: Icon(
                    widget.icon,
                    size: 12,
                    color: _hovered && enabled
                        ? (widget.tint ?? widget.colors.foreground)
                        : base,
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
