import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../layout/measure_size.dart';
import '../locale/beui_locale.dart';
import '../theme/beui_agent_status_colors.dart';
import '../theme/beui_agent_strings.dart';
import '../theme/beui_agent_theme.dart';
import '../theme/beui_colors.dart';
import '../tokens/icons.dart';
import '../tokens/motion.dart';
import '_clip_resize_frame.dart';
import '_engine.dart';
import '_focus_ring.dart';
import '_focusable_detector.dart';
import '_hit_target.dart';
import '_icon_swap.dart';
import 'action_swap.dart';
import 'button/base.dart';
import 'checkbox.dart';
import 'input.dart';
import 'radio.dart';
import 'tool_approval.dart' show beuiAgentPressScale;
import 'tooltip.dart';

/// English strings for [BeuiApprovalCard]. Override per instance with `labels`.
///
/// Namespace `approvalCard`, the same keys as the source's
/// `approvalCardMessages`. `{current}` and `{total}` fill the step texts.
/// Order: per-instance `labels`, the app's provider, the themed
/// [BeuiAgentStrings], then these English defaults.
const Map<String, String> beuiApprovalCardMessages = {
  'title': 'Approval required',
  'approve': 'Approve',
  'submit': 'Submit response',
  'requestChanges': 'Request changes',
  'reject': 'Reject',
  'dismiss': 'Dismiss',
  'previousQuestion': 'Previous question',
  'nextQuestion': 'Next question',
  'customPlaceholder': 'Add another response…',
  'questionProgress': 'Question {current} of {total}',
  'stepCount': '{current}/{total}',
  'inputRequired': 'Input required',
  'submitting': 'Submitting',
  'approved': 'Approved',
  'rejected': 'Rejected',
  'changesRequested': 'Changes requested',
  'answered': 'Response submitted',
};

/// A translated string. A key the caller or the app overrides is filled from
/// the messages (so `{current}` and `{total}` take the number formatter);
/// otherwise the themed [BeuiAgentStrings] value is used, so a theme works.
String _text(
  BeuiTranslator t,
  String key,
  String themed, [
  Map<String, Object>? values,
]) {
  final overridden =
      (t.labels?.containsKey(key) ?? false) ||
      (t.provided?.containsKey(key) ?? false);
  return overridden ? t(key, values) : themed;
}

// ---------------------------------------------------------------------------
// Public types
// ---------------------------------------------------------------------------

/// Lifecycle of a [BeuiApprovalCard] — the Flutter port of the source's
/// `ApprovalCardStatus`.
enum BeuiApprovalCardStatus {
  /// Waiting for user input.
  pending,

  /// Submit / approve in flight.
  submitting,

  /// Simple-approval path accepted.
  approved,

  /// Simple-approval path declined.
  rejected,

  /// Simple-approval path asked for revision.
  changesRequested,

  /// Multi-question path finished submitting answers.
  answered,
}

/// One selectable choice on a [BeuiApprovalCardQuestion] — the Flutter port of
/// the source's `ApprovalCardOption`.
@immutable
class BeuiApprovalCardOption {
  /// Creates a choice option.
  const BeuiApprovalCardOption({
    required this.value,
    required this.label,
    this.description,
    this.enabled = true,
  });

  /// Stable value written into [BeuiApprovalCardAnswer.selected].
  final String value;

  /// Human-readable label.
  final String label;

  /// Supporting copy displayed below the choice label.
  final String? description;

  /// Whether the option can be chosen. Source `disabled` inverted.
  final bool enabled;
}

/// One step in a multi-question [BeuiApprovalCard] — the Flutter port of the
/// source's `ApprovalCardQuestion`.
@immutable
class BeuiApprovalCardQuestion {
  /// Creates a question step.
  const BeuiApprovalCardQuestion({
    required this.id,
    required this.title,
    this.description,
    this.options,
    this.multiple = false,
    this.autoAdvance = true,
    this.allowCustom = false,
    this.customPlaceholder,
  });

  /// Stable identity; keys the answer map and title roll animation.
  final String id;

  /// Primary question label (rolls via [BeuiActionSwapText]).
  final String title;

  /// Optional supporting copy under the title.
  final String? description;

  /// Selectable choices. Null / empty + [allowCustom] yields a freeform step.
  final List<BeuiApprovalCardOption>? options;

  /// When true, options are multi-select checkboxes; otherwise single radio.
  final bool multiple;

  /// On single-select, auto-advance to the next step after 240ms (source
  /// default). Ignored for multi-select and the last step.
  final bool autoAdvance;

  /// Show a freeform custom-response field under the options.
  final bool allowCustom;

  /// Placeholder for the custom field. Defaults to `"Add another response…"`.
  final String? customPlaceholder;
}

/// Answer payload for one [BeuiApprovalCardQuestion] — the Flutter port of the
/// source's `ApprovalCardAnswer`.
@immutable
class BeuiApprovalCardAnswer {
  /// Creates an answer.
  const BeuiApprovalCardAnswer({this.selected = const [], this.custom = ''});

  /// Empty answer used when a step has not been touched.
  static const empty = BeuiApprovalCardAnswer();

  /// Selected option values (0–1 for single, many for multi).
  final List<String> selected;

  /// Freeform custom response (source `custom`).
  final String custom;

  /// Whether the user has provided a selection or non-blank custom text.
  bool get isAnswered => selected.isNotEmpty || custom.trim().isNotEmpty;

  /// Returns a copy with the given fields replaced.
  BeuiApprovalCardAnswer copyWith({List<String>? selected, String? custom}) {
    return BeuiApprovalCardAnswer(
      selected: selected ?? this.selected,
      custom: custom ?? this.custom,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is BeuiApprovalCardAnswer &&
          listEquals(selected, other.selected) &&
          custom == other.custom;

  @override
  int get hashCode => Object.hash(Object.hashAll(selected), custom);
}

/// Map of question id → answer — the Flutter port of `ApprovalCardAnswers`.
typedef BeuiApprovalCardAnswers = Map<String, BeuiApprovalCardAnswer>;

// ---------------------------------------------------------------------------
// Status helpers / palette
// ---------------------------------------------------------------------------

String _statusLabel(
  BeuiApprovalCardStatus status,
  BeuiTranslator t,
  BeuiAgentStrings strings,
) {
  return switch (status) {
    BeuiApprovalCardStatus.submitting => _text(
      t,
      'submitting',
      strings.statusSubmitting,
    ),
    BeuiApprovalCardStatus.approved => _text(
      t,
      'approved',
      strings.statusApproved,
    ),
    BeuiApprovalCardStatus.rejected => _text(
      t,
      'rejected',
      strings.statusRejected,
    ),
    BeuiApprovalCardStatus.changesRequested => _text(
      t,
      'changesRequested',
      strings.statusChangesRequested,
    ),
    BeuiApprovalCardStatus.answered => _text(
      t,
      'answered',
      strings.statusResponseSubmitted,
    ),
    BeuiApprovalCardStatus.pending => _text(
      t,
      'inputRequired',
      strings.statusInputRequired,
    ),
  };
}

/// Maps a card status onto the themeable status role.
///
/// `rejected` lands on [BeuiAgentStatus.denied] rather than `failed`: nothing
/// broke, a person said no. The two roles ship the same default palette, but
/// keeping them distinct means a consumer can tint "a human refused this"
/// differently from "this blew up" without forking the widget.
BeuiAgentStatus _statusRole(BeuiApprovalCardStatus status) => switch (status) {
  BeuiApprovalCardStatus.pending => BeuiAgentStatus.pending,
  BeuiApprovalCardStatus.changesRequested => BeuiAgentStatus.pending,
  BeuiApprovalCardStatus.submitting => BeuiAgentStatus.running,
  BeuiApprovalCardStatus.approved => BeuiAgentStatus.success,
  BeuiApprovalCardStatus.answered => BeuiAgentStatus.success,
  BeuiApprovalCardStatus.rejected => BeuiAgentStatus.denied,
};

// ---------------------------------------------------------------------------
// Motion tokens
// ---------------------------------------------------------------------------

// A step's question enters over 0.2s and the old one leaves over 0.12s, so the
// next question is never kept waiting (source QUESTION_VARIANTS).
const _stepEnterDuration = Duration(milliseconds: 200);
const _stepExitDuration = Duration(milliseconds: 120);
const _autoAdvanceDelay = Duration(milliseconds: 240);
const _spinPeriod = Duration(milliseconds: 900);

// ---------------------------------------------------------------------------
// BeuiApprovalCard
// ---------------------------------------------------------------------------

/// A human-in-the-loop decision surface for approvals, single or
/// multiple-choice questions, custom responses, and multi-step review flows —
/// the Flutter port of beUI's `approval-card`.
///
/// Two modes:
/// * **Simple approval** (no [questions]): Approve / Request changes / Reject
///   actions with an optional [child] summary block.
/// * **Question flow** ([questions] non-empty): stepped single/multi-select +
///   optional freeform custom answers, progress dots, auto-advance on
///   single-select, and a final Submit.
///
/// Controlled + uncontrolled for both answers and step (source parity): pass
/// [answers]/[step] to drive them, or seed [defaultAnswers]/[defaultStep]
/// and let the card hold state. [status] is always controlled by the consumer
/// (the card does not invent a status after submit).
///
/// Reduced motion drops movement (disclosure y-offset, step slide, progress-dot
/// scale, spinner rotation, compact-to-expanded height) while keeping opacity /
/// colour transitions.
///
/// **Compact-to-expanded.** Pass [expandedChild] to reveal a full editor (or
/// any detailed body) on demand. [compactChild] (falling back to [child]) is
/// the collapsed summary. Expansion is controlled when [expanded] is non-null,
/// otherwise seeded from [defaultExpanded]. The height transition uses
/// [beuiSpringLayout] and is interruptible; reduced motion snaps. Existing
/// call sites that omit [expandedChild] are unchanged.
class BeuiApprovalCard extends StatefulWidget {
  /// Creates an approval card.
  const BeuiApprovalCard({
    this.title,
    this.description,
    this.child,
    this.questions = const [],
    this.status = BeuiApprovalCardStatus.pending,
    this.answers,
    this.defaultAnswers = const {},
    this.onAnswersChange,
    this.step,
    this.defaultStep = 0,
    this.onStepChange,
    this.onSubmit,
    this.onApprove,
    this.onReject,
    this.onRequestChanges,
    this.onDismiss,
    this.approveLabel,
    this.submitLabel,
    this.rejectLabel,
    this.requestChangesLabel,
    this.result,
    this.expanded,
    this.defaultExpanded = false,
    this.onExpandedChanged,
    this.headerAction,
    this.compactChild,
    this.expandedChild,
    this.showExpandToggle = true,
    this.labels,
    super.key,
  }) : assert(
         expandedChild == null || compactChild != null || child != null,
         'BeuiApprovalCard was given an expandedChild with nothing to collapse '
         'to: pass compactChild (or child) as the summary. Without one the '
         'card renders an expand affordance over a legitimately blank body.',
       );

  /// Header title when not in a question step (or when the step has no title).
  /// Defaults to [BeuiAgentStrings.approvalCardTitle].
  final String? title;

  /// Supporting copy for the simple-approval path.
  final String? description;

  /// Optional summary / metadata block under the description (simple path).
  final Widget? child;

  /// Multi-step questions. Non-empty enables question mode.
  final List<BeuiApprovalCardQuestion> questions;

  /// Current lifecycle status. Defaults to [BeuiApprovalCardStatus.pending].
  final BeuiApprovalCardStatus status;

  /// Controlled answers map (question id → answer).
  final BeuiApprovalCardAnswers? answers;

  /// Uncontrolled seed for answers when [answers] is null.
  final BeuiApprovalCardAnswers defaultAnswers;

  /// Called whenever answers change (both controlled and uncontrolled).
  final ValueChanged<BeuiApprovalCardAnswers>? onAnswersChange;

  /// Controlled step index into [questions].
  final int? step;

  /// Uncontrolled seed for the step when [step] is null.
  final int defaultStep;

  /// Called when the active step changes.
  final ValueChanged<int>? onStepChange;

  /// Called when the user submits the last question's answers.
  final ValueChanged<BeuiApprovalCardAnswers>? onSubmit;

  /// Simple-approval Accept action.
  final VoidCallback? onApprove;

  /// Simple-approval Reject action. When null the Reject button is hidden.
  final VoidCallback? onReject;

  /// Simple-approval Request-changes action. When null the button is hidden.
  final VoidCallback? onRequestChanges;

  /// Optional dismiss control (X) in the header.
  final VoidCallback? onDismiss;

  /// Label on the primary Approve button.
  ///
  /// Null falls through to [BeuiAgentStrings.approve]. Precedence throughout
  /// this widget is: per-instance label → theme string → built-in default.
  final String? approveLabel;

  /// Label on the final Submit button of a question flow.
  /// Null falls through to [BeuiAgentStrings.submitResponse].
  final String? submitLabel;

  /// Label on the Reject action. Null falls through to
  /// [BeuiAgentStrings.reject].
  ///
  /// **Reject, not Deny.** This card renders a *review verdict* — the user has
  /// read submitted work and turned it down. `BeuiToolApproval` renders a
  /// *permission refusal* and says "Deny". The audit found the two words
  /// used interchangeably across siblings; they are kept distinct on purpose.
  final String? rejectLabel;

  /// Label on the Request-changes action. Null falls through to
  /// [BeuiAgentStrings.requestChanges].
  final String? requestChangesLabel;

  /// Collapsed result copy shown when the card is no longer interactive.
  /// Falls back to the status label when null.
  final Widget? result;

  /// Controlled compact-to-expanded state. Null → uncontrolled.
  /// Ignored when [expandedChild] is null.
  final bool? expanded;

  /// Uncontrolled seed when [expanded] is null. Defaults to collapsed.
  ///
  /// **The cluster's disclosure policy.** Across the transcript the rule
  /// is: *a surface that is still asking or still running opens; a detail view
  /// the user can request stays shut.* The audit found `defaultOpen` set
  /// true/true/false/false across four sibling components with no stated
  /// reason, so each one now says why.
  ///
  /// Here the answer is collapsed, because [expandedChild] is by definition
  /// the *optional* depth behind a summary the user has already been given —
  /// unlike [BeuiToolApproval]'s parameters, which are the evidence for the
  /// decision being asked for and therefore open by default.
  final bool defaultExpanded;

  /// Called whenever compact/expanded changes.
  final ValueChanged<bool>? onExpandedChanged;

  /// Optional trailing header control (for example an edit glyph). Rendered
  /// before the dismiss button; it never toggles expansion, even when the rest
  /// of the header row does — see [showExpandToggle].
  final Widget? headerAction;

  /// Whether the header participates in expand/collapse.
  ///
  /// **The invariant.** The header row is a trigger *if and only if*
  /// `expandedChild != null && showExpandToggle`. When either is false the
  /// header is completely inert: no button semantics, no tap target, no
  /// keyboard stop, and [headerAction] behaves exactly as it does today. A
  /// card built with only [child] and a [headerAction] must never grow a
  /// second, invisible control underneath that action — so this is pinned by
  /// a test, not just by documentation.
  ///
  /// When it *is* a trigger, the whole row is the target (every sibling
  /// component already works this way; only the 20×20 chevron used to),
  /// [headerAction] and the dismiss button stay independently tappable, and
  /// the chevron remains as the visual affordance.
  final bool showExpandToggle;

  /// Compact summary shown when collapsed. Defaults to [child]. Ignored when
  /// [expandedChild] is null.
  final Widget? compactChild;

  /// Detailed body shown when expanded. When null, the card does not offer
  /// compact-to-expanded composition and behaves as it did before this API.
  final Widget? expandedChild;

  /// Per-instance strings, keyed as [beuiApprovalCardMessages]. They win over
  /// the app's provider and the themed [BeuiAgentStrings]. The dedicated
  /// parameters above (such as [approveLabel]) still win over this map.
  final Map<String, String>? labels;

  @override
  State<BeuiApprovalCard> createState() => _BeuiApprovalCardState();
}

class _BeuiApprovalCardState extends State<BeuiApprovalCard>
    with SingleTickerProviderStateMixin {
  late BeuiApprovalCardAnswers _internalAnswers;
  late int _internalStep;
  late bool _internalExpanded;
  Timer? _autoAdvanceTimer;
  late final AnimationController _spin;

  // The step the card last showed, and which way it went to get there: 1 is
  // forward, -1 back. The question that enters slides from that side.
  late int _lastStep;
  int _direction = 1;

  // Answers set since the last build. A second answer in the same frame is
  // merged into these, so it cannot drop the first.
  BeuiApprovalCardAnswers? _pendingAnswers;

  bool get _controlledAnswers => widget.answers != null;
  bool get _controlledStep => widget.step != null;
  bool get _controlledExpanded => widget.expanded != null;

  BeuiApprovalCardAnswers get _currentAnswers =>
      widget.answers ?? _internalAnswers;

  int get _currentStep {
    final raw = widget.step ?? _internalStep;
    final max = widget.questions.isEmpty ? 0 : widget.questions.length - 1;
    return raw.clamp(0, max);
  }

  bool get _expanded => widget.expanded ?? _internalExpanded;
  bool get _expandable => widget.expandedChild != null;

  /// The header-trigger invariant, in one place: the header is a trigger only when there
  /// is something to expand *and* the caller left the toggle on.
  bool get _headerIsTrigger => _expandable && widget.showExpandToggle;

  bool get _questionMode => widget.questions.isNotEmpty;
  bool get _pending => widget.status == BeuiApprovalCardStatus.pending;
  bool get _busy => widget.status == BeuiApprovalCardStatus.submitting;
  bool get _interactive => _pending || _busy;

  BeuiApprovalCardQuestion? get _question =>
      _questionMode ? widget.questions[_currentStep] : null;

  BeuiApprovalCardAnswer get _currentAnswer {
    final q = _question;
    if (q == null) return BeuiApprovalCardAnswer.empty;
    return _currentAnswers[q.id] ?? BeuiApprovalCardAnswer.empty;
  }

  @override
  void initState() {
    super.initState();
    _internalAnswers = Map<String, BeuiApprovalCardAnswer>.from(
      widget.defaultAnswers,
    );
    _internalStep = widget.defaultStep;
    _lastStep = _currentStep;
    _internalExpanded = widget.defaultExpanded;
    _spin = AnimationController(vsync: this, duration: _spinPeriod);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // MediaQuery isn't available in initState; this also re-syncs whenever
    // the ambient reduced-motion setting changes.
    _syncSpin();
  }

  @override
  void didUpdateWidget(BeuiApprovalCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.status != widget.status) _syncSpin();
    // A controlled step that moved on the parent's side slides like any other.
    if (_currentStep != _lastStep) {
      _direction = _currentStep < _lastStep ? -1 : 1;
      _lastStep = _currentStep;
    }
  }

  @override
  void dispose() {
    _clearAutoAdvance();
    _spin.dispose();
    super.dispose();
  }

  void _syncSpin() {
    final reduce = MediaQuery.disableAnimationsOf(context);
    if (_busy && !reduce) {
      if (!_spin.isAnimating) _spin.repeat();
    } else if (_spin.isAnimating || _spin.value != 0) {
      _spin
        ..stop()
        ..value = 0;
    }
  }

  void _clearAutoAdvance() {
    _autoAdvanceTimer?.cancel();
    _autoAdvanceTimer = null;
  }

  void _setAnswers(BeuiApprovalCardAnswers next) {
    if (!_controlledAnswers) setState(() => _internalAnswers = next);
    widget.onAnswersChange?.call(next);
  }

  void _setStep(int next) {
    _clearAutoAdvance();
    _direction = next < _currentStep ? -1 : 1;
    _lastStep = next;
    if (!_controlledStep) setState(() => _internalStep = next);
    widget.onStepChange?.call(next);
  }

  void _setExpanded(bool next) {
    if (_expanded == next) return;
    if (!_controlledExpanded) setState(() => _internalExpanded = next);
    widget.onExpandedChanged?.call(next);
  }

  /// The newest answer to the current question, including any set earlier in
  /// this frame. Read at the moment a change happens.
  BeuiApprovalCardAnswer _latestAnswer(BeuiApprovalCardQuestion q) {
    return (_pendingAnswers ?? _currentAnswers)[q.id] ??
        BeuiApprovalCardAnswer.empty;
  }

  void _updateAnswer(BeuiApprovalCardQuestion q, BeuiApprovalCardAnswer next) {
    final merged = {...(_pendingAnswers ?? _currentAnswers), q.id: next};
    _pendingAnswers = merged;
    _setAnswers(merged);
  }

  void _continueQuestion() {
    if (_currentStep < widget.questions.length - 1) {
      _setStep(_currentStep + 1);
      return;
    }
    widget.onSubmit?.call(_pendingAnswers ?? _currentAnswers);
  }

  void _queueAutoAdvance() {
    final q = _question;
    if (q == null ||
        q.multiple ||
        !q.autoAdvance ||
        _currentStep >= widget.questions.length - 1 ||
        _busy) {
      return;
    }
    _clearAutoAdvance();
    final queuedFor = q.id;
    _autoAdvanceTimer = Timer(_autoAdvanceDelay, () {
      _autoAdvanceTimer = null;
      // Read the card as it is now, not as it was when the answer was given:
      // the question may have changed, or the card may no longer be waiting
      // for an answer. Either way this does nothing.
      if (!mounted || !_pending || _question?.id != queuedFor) return;
      if (_currentStep >= widget.questions.length - 1) return;
      _setStep(_currentStep + 1);
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = BeuiColors.resolve(context);
    final agent = BeuiAgentTheme.of(context);
    final reduce = MediaQuery.disableAnimationsOf(context);
    final t = BeuiTranslator.of(
      context,
      'approvalCard',
      beuiApprovalCardMessages,
      widget.labels,
    );
    // Every answer set before this build is in the map it reads now.
    _pendingAnswers = null;

    final strings = agent.strings;
    final statusColors = agent.statusColorsFor(theme.brightness);

    final question = _question;
    // `approvalCardTitle` shipped in the strings role and nothing read it,
    // because the widget default beat it to the fallback slot.
    final displayTitle =
        question?.title ??
        widget.title ??
        _text(t, 'title', strings.approvalCardTitle);
    final titleKey = question?.id ?? widget.status.name;
    final statusLabel = _statusLabel(widget.status, t, strings);
    final answer = _currentAnswer;

    final iconColor = _resolveIconColor(colors, statusColors);
    final statusIcon = _buildStatusIcon(iconColor, reduce, agent);

    Widget? simpleBodyChild = widget.child;
    if (_expandable) {
      simpleBodyChild = _ExpandableBody(
        expanded: _expanded,
        reduce: reduce,
        compact: widget.compactChild ?? widget.child ?? const SizedBox.shrink(),
        expandedChild: widget.expandedChild!,
      );
    }

    return Semantics(
      container: true,
      // The old gate was `_busy`, which switched the live region off at
      // exactly the moment the outcome arrived — "Rejected" and "Changes
      // requested" were never announced. Hold it through the terminal
      // transition instead; the label below carries the outcome.
      liveRegion: !_pending,
      expanded: _expandable ? _expanded : null,
      // The header trigger names itself by what it does, so the title is said
      // here.
      label: _headerIsTrigger ? '$displayTitle, $statusLabel' : null,
      child: _CardShell(
        colors: colors,
        child: Padding(
          padding: agent.layout.cardPadding,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 20,
                height: 20,
                child: Center(
                  // Keyed as upstream: the spinner, the ask and the settled
                  // mark each swap in rather than cut.
                  child: BeuiIconSwap(
                    id: _busy
                        ? 'busy'
                        : _interactive
                        ? 'ask'
                        : widget.status.name,
                    child: statusIcon,
                  ),
                ),
              ),
              SizedBox(width: agent.layout.rowGap + 4), // gap-3
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _HeaderRow(
                      titleKey: titleKey,
                      displayTitle: displayTitle,
                      colors: colors,
                      questionMode: _questionMode,
                      interactive: _interactive,
                      currentStep: _currentStep,
                      questionCount: widget.questions.length,
                      status: widget.status,
                      statusLabel: statusLabel,
                      statusColors: statusColors,
                      strings: strings,
                      translator: t,
                      onDismiss: widget.onDismiss,
                      headerAction: widget.headerAction,
                      expanded: _expanded,
                      // Null here means "inert header" — the only switch
                      // that turns the row into a control.
                      onToggleExpanded: _headerIsTrigger
                          ? () => _setExpanded(!_expanded)
                          : null,
                    ),
                    _FormPresence(
                      interactive: _interactive,
                      // The double-fire fix. The form leaves the tree on the
                      // very frame the decision lands, so a fast second tap
                      // on Approve finds nothing to press. Only its fade-out
                      // is still painted, and that is inert.
                      form: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (_questionMode && question != null)
                            _QuestionBody(
                              question: question,
                              answer: answer,
                              busy: _busy,
                              reduce: reduce,
                              colors: colors,
                              direction: _direction,
                              translator: t,
                              // Each question answers for itself. The one that
                              // is leaving can still be pressed, and must not
                              // answer the next one.
                              latestAnswer: () => _latestAnswer(question),
                              onChange: (next) => _updateAnswer(question, next),
                              onSingleSelect: () {
                                if (_question?.id == question.id) {
                                  _queueAutoAdvance();
                                }
                              },
                            )
                          else
                            _SimpleBody(
                              description: widget.description,
                              colors: colors,
                              child: simpleBodyChild,
                            ),
                          SizedBox(height: agent.layout.sectionSpacing),
                          if (_questionMode)
                            _QuestionNav(
                              currentStep: _currentStep,
                              questionCount: widget.questions.length,
                              questionIds: widget.questions
                                  .map((q) => q.id)
                                  .toList(),
                              busy: _busy,
                              answered: answer.isAnswered,
                              reduce: reduce,
                              colors: colors,
                              submitLabel:
                                  widget.submitLabel ??
                                  _text(t, 'submit', strings.submitResponse),
                              translator: t,
                              onPrev: () => _setStep(_currentStep - 1),
                              onContinue: _continueQuestion,
                              spin: _spin,
                            )
                          else
                            _SimpleActions(
                              busy: _busy,
                              colors: colors,
                              statusColors: statusColors,
                              approveLabel:
                                  widget.approveLabel ??
                                  _text(t, 'approve', strings.approve),
                              requestChangesLabel:
                                  widget.requestChangesLabel ??
                                  _text(
                                    t,
                                    'requestChanges',
                                    strings.requestChanges,
                                  ),
                              rejectLabel:
                                  widget.rejectLabel ??
                                  _text(t, 'reject', strings.reject),
                              onApprove: widget.onApprove,
                              onRequestChanges: widget.onRequestChanges,
                              onReject: widget.onReject,
                            ),
                        ],
                      ),
                      result: Padding(
                        padding: const EdgeInsets.only(top: 4), // mt-1
                        child: DefaultTextStyle.merge(
                          style: agent.typography.description.copyWith(
                            color: colors.mutedForeground,
                          ),
                          child: widget.result ?? Text(statusLabel),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Color _resolveIconColor(BeuiColors colors, BeuiAgentStatusColors status) {
    if (_interactive) return colors.mutedForeground;
    return status.palette(_statusRole(widget.status)).foreground;
  }

  Widget _buildStatusIcon(Color color, bool reduce, BeuiAgentTheme agent) {
    final size = agent.layout.iconSize;
    if (_busy) {
      return _SpinIcon(controller: _spin, color: color, reduce: reduce);
    }
    if (_interactive) {
      return Icon(
        _questionMode
            ? agent.icons.pendingQuestion
            : agent.icons.pendingApproval,
        size: size,
        color: color,
      );
    }
    if (widget.status == BeuiApprovalCardStatus.rejected) {
      return Icon(agent.icons.rejected, size: size, color: color);
    }
    return Icon(agent.icons.approved, size: size, color: color);
  }
}

// ---------------------------------------------------------------------------
// Header
// ---------------------------------------------------------------------------

class _HeaderRow extends StatelessWidget {
  const _HeaderRow({
    required this.titleKey,
    required this.displayTitle,
    required this.colors,
    required this.questionMode,
    required this.interactive,
    required this.currentStep,
    required this.questionCount,
    required this.status,
    required this.statusLabel,
    required this.statusColors,
    required this.strings,
    required this.translator,
    required this.onDismiss,
    this.headerAction,
    this.expanded = false,
    this.onToggleExpanded,
  });

  final String titleKey;
  final String displayTitle;
  final BeuiColors colors;
  final bool questionMode;
  final bool interactive;
  final int currentStep;
  final int questionCount;
  final BeuiApprovalCardStatus status;
  final String statusLabel;
  final BeuiAgentStatusColors statusColors;
  final BeuiAgentStrings strings;
  final BeuiTranslator translator;
  final VoidCallback? onDismiss;
  final Widget? headerAction;
  final bool expanded;

  /// Non-null exactly when the header is a trigger — see
  /// [BeuiApprovalCard.showExpandToggle] for the invariant.
  final VoidCallback? onToggleExpanded;

  @override
  Widget build(BuildContext context) {
    final agent = BeuiAgentTheme.of(context);
    final isTrigger = onToggleExpanded != null;
    final dismissLabel = _text(translator, 'dismiss', strings.dismiss);

    // The trigger spans title + status + chevron. `headerAction` and the
    // dismiss button sit *outside* it: they are their own controls with their
    // own semantics, and nesting them inside a button would both break their
    // labels and make the header announce as a control containing controls.
    final Widget triggerArea = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          // `.merge` (not a replacing DefaultTextStyle) so the heading keeps the
          // ambient font family; the swap reads this style rather than being
          // handed a bare TextStyle that would reset the face to the default.
          child: DefaultTextStyle.merge(
            style: agent.typography.title.copyWith(color: colors.foreground),
            child: BeuiActionSwapText(
              value: titleKey,
              text: displayTitle,
              variant: BeuiActionSwapVariant.roll,
            ),
          ),
        ),
        SizedBox(width: agent.layout.rowGap + 4),
        // A question flow shows its step counter, and only when there is more
        // than one step (source: `multipleQuestions ? counter : null`); the
        // status badge is for the simple path.
        if (questionMode && interactive) ...[
          if (questionCount > 1)
            Text(
              _text(
                translator,
                'stepCount',
                strings.stepCounter(currentStep + 1, questionCount),
                {'current': currentStep + 1, 'total': questionCount},
              ),
              style: agent.typography.status.copyWith(
                height: 16 / 12,
                fontFeatures: const [FontFeature.tabularFigures()],
                color: colors.mutedForeground.withValues(alpha: 0.65),
              ),
            ),
        ] else
          _StatusBadge(
            label: statusLabel,
            status: status,
            palette: statusColors.palette(_statusRole(status)),
          ),
        if (isTrigger) ...[
          SizedBox(width: agent.layout.actionSpacing),
          _ExpandChevron(expanded: expanded, colors: colors),
        ],
      ],
    );

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: isTrigger
              ? _HeaderTrigger(
                  expanded: expanded,
                  onToggle: onToggleExpanded!,
                  label: expanded ? strings.hideDetails : strings.showDetails,
                  colors: colors,
                  child: triggerArea,
                )
              // The invariant's other half: with no expandedChild (or the toggle turned
              // off) the header is plain content — no Semantics(button), no
              // Focus stop, no hit target.
              : triggerArea,
        ),
        if (headerAction != null) ...[
          SizedBox(width: agent.layout.actionSpacing + 4),
          headerAction!,
        ],
        if (onDismiss != null) ...[
          SizedBox(width: agent.layout.rowGap + 4),
          BeuiMinHitTarget(
            child: MergeSemantics(
              child: BeuiTooltip(
                content: ExcludeSemantics(child: Text(dismissLabel)),
                semanticLabel: dismissLabel,
                child: _DismissButton(
                  onDismiss: onDismiss!,
                  colors: colors,
                  label: dismissLabel,
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

/// Makes the header row a real control: button semantics, Enter/Space, a
/// visible non-shifting focus ring, and a 44px hit target over the same
/// visual.
class _HeaderTrigger extends StatefulWidget {
  const _HeaderTrigger({
    required this.expanded,
    required this.onToggle,
    required this.label,
    required this.colors,
    required this.child,
  });

  final bool expanded;
  final VoidCallback onToggle;
  final String label;
  final BeuiColors colors;
  final Widget child;

  @override
  State<_HeaderTrigger> createState() => _HeaderTriggerState();
}

class _HeaderTriggerState extends State<_HeaderTrigger> {
  bool _focusVisible = false;

  @override
  Widget build(BuildContext context) {
    final agent = BeuiAgentTheme.of(context);
    return Semantics(
      button: true,
      label: widget.label,
      expanded: widget.expanded,
      child: BeuiFocusableDetector(
        mouseCursor: SystemMouseCursors.click,
        onShowFocusHighlight: (v) => setState(() => _focusVisible = v),
        shortcuts: const <ShortcutActivator, Intent>{
          SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
          SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
        },
        actions: <Type, Action<Intent>>{
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              widget.onToggle();
              return null;
            },
          ),
        },
        child: BeuiFocusRing(
          focused: _focusVisible,
          borderRadius: agent.shapes.chip,
          child: BeuiMinHitTarget(
            child: GestureDetector(
              // Kept from the old 20×20 chevron control so existing call sites
              // and tests that target the toggle keep working.
              key: const ValueKey<String>('beui-approval-expand'),
              behavior: HitTestBehavior.opaque,
              onTap: widget.onToggle,
              // The row is the control, so the *row* has to clear the
              // touch floor. `BeuiMinHitTarget` widens hit testing but cannot
              // grow the semantics rect an accessibility audit measures, and a
              // title's line box is only ~20px tall — so the minimum height is
              // real, and the content stays top-aligned inside it.
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48),
                child: Align(
                  alignment: AlignmentDirectional.topStart,
                  child: ExcludeSemantics(child: widget.child),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _StatusBadge extends StatelessWidget {
  const _StatusBadge({
    required this.label,
    required this.status,
    required this.palette,
  });

  final String label;
  final BeuiApprovalCardStatus status;
  final BeuiAgentStatusPalette palette;

  @override
  Widget build(BuildContext context) {
    final agent = BeuiAgentTheme.of(context);
    return AnimatedContainer(
      duration: const Duration(milliseconds: 150),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: palette.background,
        borderRadius: agent.shapes.pill,
        border: Border.all(
          color: palette.border,
          width: agent.structure.borderWidth,
        ),
      ),
      // The label rolls as the status moves on (source ActionSwapRollText).
      child: BeuiActionSwapText(
        value: status.name,
        text: label,
        variant: BeuiActionSwapVariant.roll,
        style: agent.typography.metadata.copyWith(
          height: 20 / 14,
          fontWeight: FontWeight.w500,
          color: palette.foreground,
        ),
      ),
    );
  }
}

class _DismissButton extends StatefulWidget {
  const _DismissButton({
    required this.onDismiss,
    required this.colors,
    required this.label,
  });

  final VoidCallback onDismiss;
  final BeuiColors colors;

  /// The accessible name and the tooltip text.
  final String label;

  @override
  State<_DismissButton> createState() => _DismissButtonState();
}

class _DismissButtonState extends State<_DismissButton> {
  bool _hovered = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final color = _hovered
        ? widget.colors.foreground
        : widget.colors.mutedForeground;
    return Semantics(
      button: true,
      label: widget.label,
      child: BeuiFocusableDetector(
        mouseCursor: SystemMouseCursors.click,
        onShowHoverHighlight: (v) => setState(() => _hovered = v),
        onShowFocusHighlight: (v) => setState(() => _focused = v),
        shortcuts: const <ShortcutActivator, Intent>{
          SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
          SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
        },
        actions: <Type, Action<Intent>>{
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              widget.onDismiss();
              return null;
            },
          ),
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onDismiss,
          child: BeuiFocusRing(
            focused: _focused,
            borderRadius: BeuiAgentTheme.of(context).shapes.pill,
            child: SizedBox(
              width: 20,
              height: 20,
              child: Icon(
                BeuiAgentTheme.of(context).icons.close,
                size: BeuiAgentTheme.of(context).layout.iconSize,
                color: color,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Bodies
// ---------------------------------------------------------------------------

class _SimpleBody extends StatelessWidget {
  const _SimpleBody({
    required this.description,
    required this.child,
    required this.colors,
  });

  final String? description;
  final Widget? child;
  final BeuiColors colors;

  @override
  Widget build(BuildContext context) {
    final agent = BeuiAgentTheme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (description != null)
          Padding(
            padding: const EdgeInsets.only(top: 4), // mt-1
            child: Text(
              description!,
              style: agent.typography.description.copyWith(
                color: colors.mutedForeground,
              ),
            ),
          ),
        if (child != null)
          Padding(
            padding: EdgeInsets.only(top: agent.layout.rowGap + 4), // mt-3
            child: child,
          ),
      ],
    );
  }
}

class _QuestionBody extends StatefulWidget {
  const _QuestionBody({
    required this.question,
    required this.answer,
    required this.busy,
    required this.reduce,
    required this.colors,
    required this.direction,
    required this.translator,
    required this.latestAnswer,
    required this.onChange,
    required this.onSingleSelect,
  });

  final BeuiApprovalCardQuestion question;
  final BeuiApprovalCardAnswer answer;
  final bool busy;
  final bool reduce;
  final BeuiColors colors;

  /// 1 when the step moved forward, -1 when it moved back. The question that
  /// enters slides in from that side.
  final int direction;
  final BeuiTranslator translator;

  /// The newest answer to the shown question; see [_QuestionOptions].
  final BeuiApprovalCardAnswer Function() latestAnswer;
  final ValueChanged<BeuiApprovalCardAnswer> onChange;
  final VoidCallback onSingleSelect;

  @override
  State<_QuestionBody> createState() => _QuestionBodyState();
}

enum _QuestionPhase { settled, exiting, entering }

class _QuestionBodyState extends State<_QuestionBody>
    with SingleTickerProviderStateMixin {
  late _QuestionBody _shown;
  _QuestionPhase _phase = _QuestionPhase.settled;
  late final AnimationController _transition;

  @override
  void initState() {
    super.initState();
    _shown = widget;
    _transition = AnimationController(
      vsync: this,
      duration: _stepEnterDuration,
      value: 1,
    )..addStatusListener(_onTransition);
  }

  void _onTransition(AnimationStatus status) {
    if (status != AnimationStatus.completed || !mounted) return;
    if (_phase == _QuestionPhase.exiting) {
      setState(() {
        _shown = widget;
        _phase = _QuestionPhase.entering;
      });
      _transition
        ..duration = _stepEnterDuration
        ..forward(from: 0);
    } else if (_phase == _QuestionPhase.entering) {
      setState(() => _phase = _QuestionPhase.settled);
    }
  }

  @override
  void didUpdateWidget(_QuestionBody oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.reduce) {
      _phase = _QuestionPhase.settled;
      _shown = widget;
      _transition.stop();
    } else if (widget.question.id == _shown.question.id) {
      _shown = widget;
    } else if (_phase != _QuestionPhase.exiting) {
      _phase = _QuestionPhase.exiting;
      _transition
        ..duration = _stepExitDuration
        ..forward(from: 0);
    }
  }

  @override
  void dispose() {
    _transition.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final shown = _shown;
    final question = shown.question;
    final content = KeyedSubtree(
      key: ValueKey<String>(question.id),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (question.description != null)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                question.description!,
                style: BeuiAgentTheme.of(context).typography.description
                    .copyWith(color: shown.colors.mutedForeground),
              ),
            ),
          _QuestionOptions(
            question: question,
            answer: shown.answer,
            disabled: shown.busy,
            colors: shown.colors,
            translator: widget.translator,
            latestAnswer: shown.latestAnswer,
            onChange: shown.onChange,
            onSingleSelect: shown.onSingleSelect,
          ),
        ],
      ),
    );
    // The same subtree in every phase, so the options keep their state (a
    // half-typed answer, focus) when the step settles.
    return AnimatedBuilder(
      animation: _transition,
      child: content,
      builder: (context, child) {
        if (_phase == _QuestionPhase.settled) return child!;
        final t = beuiEaseOut.transform(_transition.value);
        // Source QUESTION_VARIANTS: the entering question moves 10px from its
        // side, the leaving one 8px to the other, on 0.2s and 0.12s.
        final dir = widget.direction;
        final (opacity, x) = switch (_phase) {
          _QuestionPhase.settled => (1.0, 0.0),
          _QuestionPhase.exiting => (1 - t, -8 * dir * t),
          _QuestionPhase.entering => (t, 10 * dir * (1 - t)),
        };
        return Opacity(
          opacity: opacity.clamp(0.0, 1.0),
          child: Transform.translate(offset: Offset(x, 0), child: child),
        );
      },
    );
  }
}

class _QuestionOptions extends StatelessWidget {
  const _QuestionOptions({
    required this.question,
    required this.answer,
    required this.disabled,
    required this.colors,
    required this.translator,
    required this.latestAnswer,
    required this.onChange,
    required this.onSingleSelect,
  });

  final BeuiApprovalCardQuestion question;
  final BeuiApprovalCardAnswer answer;
  final bool disabled;
  final BeuiColors colors;
  final BeuiTranslator translator;

  /// The newest answer to this question, read when a change happens.
  final BeuiApprovalCardAnswer Function() latestAnswer;
  final ValueChanged<BeuiApprovalCardAnswer> onChange;
  final VoidCallback onSingleSelect;

  @override
  Widget build(BuildContext context) {
    final options = question.options ?? const <BeuiApprovalCardOption>[];
    final hasOptions = options.isNotEmpty;
    final custom = answer.custom;

    return Padding(
      padding: const EdgeInsets.only(top: 12), // mt-3
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (hasOptions)
            question.multiple
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (var i = 0; i < options.length; i++) ...[
                        if (i > 0) const SizedBox(height: 2), // gap-0.5
                        _OptionRow(
                          child: _ApprovalCheckboxOption(
                            value: answer.selected.contains(options[i].value),
                            enabled: !disabled && options[i].enabled,
                            label: options[i].label,
                            description: options[i].description,
                            onChanged: (checked) {
                              // Read the newest answer, not the one this frame
                              // was built with: a second tick in the same frame
                              // must keep the first.
                              final base = latestAnswer();
                              final next = List<String>.from(base.selected);
                              if (checked) {
                                if (!next.contains(options[i].value)) {
                                  next.add(options[i].value);
                                }
                              } else {
                                next.remove(options[i].value);
                              }
                              onChange(base.copyWith(selected: next));
                            },
                          ),
                        ),
                      ],
                    ],
                  )
                // Source gives every radio row the same `min-h-9 rounded-lg
                // px-1.5 py-1` box the checkbox rows get. `BeuiRadioGroup`
                // takes `List<BeuiRadioItem>` so the rows cannot be wrapped
                // individually; reproduce the source's rhythm with the group's
                // own insets — 8px above/below each 20px ring plus the
                // `gap-0.5` between rows gives the source's 38px row pitch.
                : Padding(
                    padding: EdgeInsets.symmetric(
                      horizontal: 6, // px-1.5
                      vertical: options.any((o) => o.description != null)
                          ? 4
                          : 8,
                    ),
                    child: BeuiRadioGroup<String>(
                      items: [
                        for (final o in options)
                          if (o.description != null)
                            _DescribedRadioItem(
                              value: o.value,
                              label: o.label,
                              description: o.description!,
                              enabled: !disabled && o.enabled,
                              onSelected: () {
                                onChange(
                                  BeuiApprovalCardAnswer(
                                    selected: [o.value],
                                    custom: '',
                                  ),
                                );
                                onSingleSelect();
                              },
                            )
                          else
                            BeuiRadioItem<String>(
                              value: o.value,
                              label: o.label,
                              enabled: !disabled && o.enabled,
                            ),
                      ],
                      // Empty string keeps the group controlled with no match
                      // (source `value={answer.selected[0] ?? ""}`).
                      value: answer.selected.isEmpty
                          ? ''
                          : answer.selected.first,
                      onChanged: (value) {
                        onChange(
                          BeuiApprovalCardAnswer(selected: [value], custom: ''),
                        );
                        onSingleSelect();
                      },
                      spacing: options.any((o) => o.description != null)
                          ? 10
                          : 18,
                    ),
                  ),
          if (question.allowCustom)
            Padding(
              // mt-1.5 on the wrapper, plus the wrapper's own `p-0.5` (2px)
              // gutter around the 40px field — the source passes
              // `className={cn("p-0.5", …)}`, so the slot is 44px tall.
              padding: EdgeInsets.fromLTRB(2, hasOptions ? 8 : 2, 2, 2),
              child: BeuiInput(
                value: custom,
                enabled: !disabled,
                placeholder:
                    question.customPlaceholder ??
                    _text(
                      translator,
                      'customPlaceholder',
                      BeuiAgentTheme.of(
                        context,
                      ).strings.customAnswerPlaceholder,
                    ),
                onChanged: (value) {
                  onChange(
                    BeuiApprovalCardAnswer(
                      selected: question.multiple
                          ? latestAnswer().selected
                          : const [],
                      custom: value,
                    ),
                  );
                },
                // Upstream's round field (`h-10 rounded-full border
                // border-border bg-transparent`): a full border, no fill, and
                // no change of fill on focus.
                style: BeuiInputStyle(
                  height: 40, // h-10
                  borderRadius: 999, // rounded-full
                  borderWidth: 1, // border
                  textStyle: const TextStyle(fontSize: 14, height: 20 / 14),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 16,
                  ), // px-4
                  placeholderColor: colors.mutedForeground.withValues(
                    alpha: colors.mutedForeground.a * 0.6,
                  ),
                  backgroundColor: Colors.transparent,
                  focusedBackgroundColor: Colors.transparent,
                  borderColor: colors.border,
                  focusedBorderColor: colors.border,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _DescribedRadioItem extends BeuiRadioItem<String> {
  const _DescribedRadioItem({
    required super.value,
    required super.label,
    required this.description,
    required super.enabled,
    required this.onSelected,
  });

  final String description;
  final VoidCallback onSelected;

  @override
  State<BeuiRadioItem<String>> createState() => _DescribedRadioItemState();
}

class _DescribedRadioItemState extends State<BeuiRadioItem<String>> {
  @override
  Widget build(BuildContext context) {
    final item = widget as _DescribedRadioItem;
    return MergeSemantics(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          BeuiRadioItem<String>(value: item.value, enabled: item.enabled),
          const SizedBox(width: 12),
          Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: item.enabled ? item.onSelected : null,
              child: Opacity(
                opacity: item.enabled ? 1 : 0.6,
                child: _OptionCopy(
                  label: item.label!,
                  description: item.description,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ApprovalCheckboxOption extends StatelessWidget {
  const _ApprovalCheckboxOption({
    required this.value,
    required this.enabled,
    required this.label,
    required this.description,
    required this.onChanged,
  });
  final bool value;
  final bool enabled;
  final String label;
  final String? description;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    if (description == null) {
      return BeuiCheckbox(
        value: value,
        enabled: enabled,
        label: label,
        onChanged: onChanged,
      );
    }
    return MergeSemantics(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          BeuiCheckbox(value: value, enabled: enabled, onChanged: onChanged),
          const SizedBox(width: 12),
          Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: enabled ? () => onChanged(!value) : null,
              child: Opacity(
                opacity: enabled ? 1 : 0.6,
                child: _OptionCopy(label: label, description: description!),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _OptionCopy extends StatelessWidget {
  const _OptionCopy({required this.label, required this.description});
  final String label;
  final String description;

  @override
  Widget build(BuildContext context) {
    final colors = BeuiColors.resolve(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 14,
            height: 16 / 14,
            color: colors.foreground,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          description,
          style: TextStyle(
            fontSize: 12,
            height: 16 / 12,
            color: colors.mutedForeground,
          ),
        ),
      ],
    );
  }
}

/// Soft padding around checkbox / radio rows (source `min-h-9 rounded-lg
/// px-1.5 py-1`).
class _OptionRow extends StatelessWidget {
  const _OptionRow({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 36),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        child: Align(alignment: AlignmentDirectional.centerStart, child: child),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Navigation / actions
// ---------------------------------------------------------------------------

/// Keeps a button apart from the card's title. A card with only one control
/// would otherwise read as one big button.
Widget _ownNode(Widget button) =>
    MergeSemantics(child: Semantics(container: true, child: button));

class _QuestionNav extends StatelessWidget {
  const _QuestionNav({
    required this.currentStep,
    required this.questionCount,
    required this.questionIds,
    required this.busy,
    required this.answered,
    required this.reduce,
    required this.colors,
    required this.submitLabel,
    required this.onPrev,
    required this.onContinue,
    required this.spin,
    required this.translator,
  });

  final int currentStep;
  final int questionCount;
  final List<String> questionIds;
  final bool busy;
  final bool answered;
  final bool reduce;
  final BeuiColors colors;
  final String submitLabel;
  final VoidCallback onPrev;
  final VoidCallback onContinue;
  final AnimationController spin;
  final BeuiTranslator translator;

  @override
  Widget build(BuildContext context) {
    final isLast = currentStep == questionCount - 1;
    final strings = BeuiAgentTheme.of(context).strings;
    final previousLabel = _text(
      translator,
      'previousQuestion',
      strings.previousQuestion,
    );
    final nextLabel = _text(translator, 'nextQuestion', strings.nextQuestion);
    final progressLabel = _text(
      translator,
      'questionProgress',
      strings.questionProgress(currentStep + 1, questionCount),
      {'current': currentStep + 1, 'total': questionCount},
    );

    // The icon-only buttons take their accessible name here. A button with its
    // own text (Submit) is not wrapped, so its name is announced once.
    final previous = MergeSemantics(
      child: BeuiTooltip(
        content: ExcludeSemantics(child: Text(previousLabel)),
        semanticLabel: previousLabel,
        child: Semantics(
          label: previousLabel,
          child: BeuiButton(
            variant: BeuiButtonVariant.ghost,
            size: BeuiButtonSize.icon,
            // Source: `className="rounded-full"` on the nav buttons, overriding
            // the icon size's default `rounded-lg`.
            borderRadius: BeuiAgentTheme.of(context).shapes.pill,
            onPressed: busy || currentStep == 0 ? null : onPrev,
            child: const Icon(LucideIcons.arrow_left, size: 16),
          ),
        ),
      ),
    );

    final continueButton = BeuiButton(
      size: isLast ? BeuiButtonSize.sm : BeuiButtonSize.icon,
      borderRadius: BeuiAgentTheme.of(context).shapes.pill, // rounded-full
      onPressed: busy || !answered ? null : onContinue,
      child: busy
          ? _SpinIcon(
              controller: spin,
              color: colors.primaryForeground,
              reduce: reduce,
            )
          : isLast
          ? Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Gives way on a narrow card rather than pushing past its edge.
                Flexible(
                  child: Text(
                    submitLabel,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(width: 6),
                const Icon(LucideIcons.arrow_right, size: 14),
              ],
            )
          : const Icon(LucideIcons.arrow_right, size: 16),
    );

    return Row(
      children: [
        // One question has nowhere to step to (source `multipleQuestions`).
        if (questionCount > 1) ...[
          previous,
          const SizedBox(width: 12),
          _ProgressDots(
            current: currentStep,
            ids: questionIds,
            colors: colors,
            reduce: reduce,
            label: progressLabel,
          ),
        ],
        // Every step names its button explicitly (upstream's aria-label). The
        // last step has no tooltip: its own text already says what it does.
        Expanded(
          child: Align(
            alignment: AlignmentDirectional.centerEnd,
            heightFactor: 1,
            child: isLast
                // Its text is its name, except while the spinner takes its place.
                ? _ownNode(
                    Semantics(
                      label: busy ? submitLabel : null,
                      child: continueButton,
                    ),
                  )
                : MergeSemantics(
                    child: BeuiTooltip(
                      content: ExcludeSemantics(child: Text(nextLabel)),
                      semanticLabel: nextLabel,
                      child: Semantics(label: nextLabel, child: continueButton),
                    ),
                  ),
          ),
        ),
      ],
    );
  }
}

class _SimpleActions extends StatelessWidget {
  const _SimpleActions({
    required this.busy,
    required this.colors,
    required this.statusColors,
    required this.approveLabel,
    required this.requestChangesLabel,
    required this.rejectLabel,
    required this.onApprove,
    required this.onRequestChanges,
    required this.onReject,
  });

  final bool busy;
  final BeuiColors colors;
  final BeuiAgentStatusColors statusColors;
  final String approveLabel;
  final String requestChangesLabel;
  final String rejectLabel;
  final VoidCallback? onApprove;
  final VoidCallback? onRequestChanges;
  final VoidCallback? onReject;

  @override
  Widget build(BuildContext context) {
    final agent = BeuiAgentTheme.of(context);
    return Wrap(
      // The 44px hit targets overhang their visuals, so the gap has to
      // clear the overhang or a tap near the edge of Approve lands on Request
      // changes.
      spacing: agent.layout.actionSpacing + 4,
      runSpacing: agent.layout.actionSpacing,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        BeuiMinHitTarget(
          child: _ownNode(
            BeuiButton(
              size: BeuiButtonSize.sm,
              pressScale: beuiAgentPressScale,
              onPressed: busy ? null : onApprove,
              child: Text(approveLabel),
            ),
          ),
        ),
        if (onRequestChanges != null)
          BeuiMinHitTarget(
            child: BeuiButton(
              variant: BeuiButtonVariant.secondary,
              size: BeuiButtonSize.sm,
              pressScale: beuiAgentPressScale,
              onPressed: busy ? null : onRequestChanges,
              child: Text(requestChangesLabel),
            ),
          ),
        if (onReject != null)
          _RejectButton(
            busy: busy,
            colors: colors,
            statusColors: statusColors,
            label: rejectLabel,
            onReject: onReject!,
          ),
      ],
    );
  }
}

/// Ghost reject with muted → rose hover text (source
/// `hover:text-rose-600 dark:hover:text-rose-400`).
class _RejectButton extends StatefulWidget {
  const _RejectButton({
    required this.busy,
    required this.colors,
    required this.statusColors,
    required this.label,
    required this.onReject,
  });

  final bool busy;
  final BeuiColors colors;
  final BeuiAgentStatusColors statusColors;
  final String label;
  final VoidCallback onReject;

  @override
  State<_RejectButton> createState() => _RejectButtonState();
}

class _RejectButtonState extends State<_RejectButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final rose = widget.statusColors.denied.foreground;
    final color = _hovered ? rose : widget.colors.mutedForeground;
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: BeuiMinHitTarget(
        child: BeuiButton(
          variant: BeuiButtonVariant.ghost,
          size: BeuiButtonSize.sm,
          pressScale: beuiAgentPressScale,
          onPressed: widget.busy ? null : widget.onReject,
          child: Text(widget.label, style: TextStyle(color: color)),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Progress dots (SPRING_SWAP scale + opacity)
// ---------------------------------------------------------------------------

class _ProgressDots extends StatelessWidget {
  const _ProgressDots({
    required this.current,
    required this.ids,
    required this.colors,
    required this.reduce,
    required this.label,
  });

  final int current;
  final List<String> ids;
  final BeuiColors colors;
  final bool reduce;

  /// "Question 2 of 5", already translated.
  final String label;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      // A container, so the step is a node of its own: without it the dots'
      // label had no node and a screen reader never announced the step.
      container: true,
      label: label,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < ids.length; i++) ...[
            if (i > 0) const SizedBox(width: 6), // gap-1.5
            _ProgressDot(
              key: ValueKey(ids[i]),
              active: i == current,
              filled: i <= current,
              color: colors.foreground,
              reduce: reduce,
            ),
          ],
        ],
      ),
    );
  }
}

class _ProgressDot extends StatelessWidget {
  const _ProgressDot({
    required this.active,
    required this.filled,
    required this.color,
    required this.reduce,
    super.key,
  });

  final bool active;
  final bool filled;
  final Color color;
  final bool reduce;

  @override
  Widget build(BuildContext context) {
    final scale = active ? 1.0 : 0.75;
    final opacity = filled ? 1.0 : 0.35;

    Widget dot = Container(
      width: 6, // size-1.5
      height: 6,
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
    );

    // Reduced motion drops the scale (`scale: reduce || active ? 1 : 0.75`)
    // and keeps the opacity, which is not movement.
    if (reduce) {
      return Opacity(opacity: opacity, child: dot);
    }

    // Scale (dx) + opacity (dy) on independent SPRING_SWAP channels via one
    // Offset-valued builder, rather than nesting two scalar builders.
    return MotionBuilder<Offset>(
      value: Offset(scale, opacity),
      motion: beuiSpringSwap,
      converter: const OffsetMotionConverter(),
      builder: (context, value, child) => Opacity(
        opacity: value.dy.clamp(0.0, 1.0),
        child: Transform.scale(scale: value.dx, child: child),
      ),
      child: dot,
    );
  }
}

// ---------------------------------------------------------------------------
// Spin icon
// ---------------------------------------------------------------------------

class _SpinIcon extends StatelessWidget {
  const _SpinIcon({
    required this.controller,
    required this.color,
    required this.reduce,
  });

  final AnimationController controller;
  final Color color;
  final bool reduce;

  @override
  Widget build(BuildContext context) {
    final icon = Icon(
      BeuiAgentTheme.of(context).icons.spinner,
      size: BeuiAgentTheme.of(context).layout.iconSize,
      color: color,
    );
    if (reduce) return icon;
    return RotationTransition(turns: controller, child: icon);
  }
}

// ---------------------------------------------------------------------------
// Compact-to-expanded body
// ---------------------------------------------------------------------------

/// The chevron affordance. Purely visual now — the header row around it owns
/// the interaction (see [_HeaderTrigger]), so this must contribute no
/// semantics of its own or the row would announce twice.
class _ExpandChevron extends StatelessWidget {
  const _ExpandChevron({required this.expanded, required this.colors});

  final bool expanded;
  final BeuiColors colors;

  @override
  Widget build(BuildContext context) {
    final agent = BeuiAgentTheme.of(context);
    final reduce = MediaQuery.disableAnimationsOf(context);
    final target = expanded ? 1.0 : 0.0;
    return SizedBox(
      width: 20,
      height: 20,
      child: SingleMotionBuilder(
        value: target,
        motion: motionFor(context, beuiSpringSwap, isMovement: true),
        builder: (context, t, child) {
          // NoMotion *holds* whatever value it was first given, so reading
          // `t` under reduced motion freezes the chevron at its mount angle and
          // it never turns again. Snap to the target instead — the state still
          // reads, only the travel is dropped.
          return Transform.rotate(
            angle: (reduce ? target : t) * math.pi,
            child: child,
          );
        },
        child: Icon(
          agent.icons.expand,
          size: agent.layout.iconSize,
          color: colors.mutedForeground,
        ),
      ),
    );
  }
}

class _ExpandableBody extends StatefulWidget {
  const _ExpandableBody({
    required this.expanded,
    required this.reduce,
    required this.compact,
    required this.expandedChild,
  });

  final bool expanded;
  final bool reduce;
  final Widget compact;
  final Widget expandedChild;

  @override
  State<_ExpandableBody> createState() => _ExpandableBodyState();
}

/// Cross-fades a compact summary into a detailed body, springing the height.
///
/// **Each child is built exactly once.** The previous implementation
/// rendered `compact` and `expandedChild` twice each: once inside two
/// `Offstage` subtrees purely to measure them, and again inside the animation
/// builder. For inert content that was merely wasteful; for anything stateful
/// it was a correctness bug. A `BeuiInput` in `expandedChild` became *two*
/// `EditableText`s with two `FocusNode`s and two independent buffers, so the
/// text the user could see was not necessarily the text the card would submit
/// — and the agent-theme demo does exactly this.
///
/// The fix is to measure the live subtree instead of a copy. Both children are
/// mounted once, in the animated stack; each is wrapped in a [_MeasureSize] so
/// it reports its own natural height. Two details make that work:
///
/// * While a height is being imposed, each child sits in an [OverflowBox] with
///   an unbounded max height, so it lays out at its *natural* size and the
///   measurement is not the clamped height we just imposed.
/// * At the rest poses the inactive child is `Offstage`, which still lays the
///   child out (so it keeps reporting its height) while contributing
///   `constraints.smallest` to the parent — which is what lets the unmeasured
///   first frame size itself to the active child rather than to the larger of
///   the two.
class _ExpandableBodyState extends State<_ExpandableBody> {
  double _compactH = 0;
  double _expandedH = 0;

  // It reports after the frame, so setState
  // here is safe (and is what the previous implementation did).
  void _onCompactSize(Size size) {
    if ((_compactH - size.height).abs() < 0.5) return;
    setState(() => _compactH = size.height);
  }

  void _onExpandedSize(Size size) {
    if ((_expandedH - size.height).abs() < 0.5) return;
    setState(() => _expandedH = size.height);
  }

  /// One frame of the cross-fade.
  ///
  /// [height] null means "size to the active child" — used before either child
  /// has reported a height, and under reduced motion where there is no height
  /// animation to drive.
  Widget _frame({
    required double tt,
    required double? height,
    required Widget compact,
    required Widget expanded,
  }) {
    // Opacity 0 is still onstage; Offstage at the rest poses so finders,
    // focus, and screen readers only ever see the active body.
    final compactHidden = tt >= 0.999;
    final expandedHidden = tt <= 0.001;

    Widget slot({
      required Widget child,
      required double opacity,
      required bool hidden,
      required bool inert,
    }) {
      Widget content = ExcludeSemantics(
        excluding: inert,
        child: IgnorePointer(
          ignoring: inert,
          child: Opacity(opacity: opacity.clamp(0.0, 1.0), child: child),
        ),
      );
      if (height != null) {
        content = OverflowBox(
          alignment: Alignment.topCenter,
          minHeight: 0,
          maxHeight: double.infinity,
          child: content,
        );
      }
      return Offstage(offstage: hidden, child: content);
    }

    final stack = Stack(
      alignment: Alignment.topCenter,
      children: [
        slot(
          child: compact,
          opacity: 1 - tt,
          hidden: compactHidden,
          inert: compactHidden || tt > 0.5,
        ),
        slot(
          child: expanded,
          opacity: tt,
          hidden: expandedHidden,
          inert: expandedHidden || tt < 0.5,
        ),
      ],
    );

    if (height == null) return stack;
    return SizedBox(
      height: height,
      width: double.infinity,
      child: ClipRect(child: stack),
    );
  }

  @override
  Widget build(BuildContext context) {
    // Built once per build, used once — this is the whole fix.
    final compact = BeuiMeasureSize(
      onChanged: _onCompactSize,
      child: widget.compact,
    );
    final expanded = BeuiMeasureSize(
      onChanged: _onExpandedSize,
      child: widget.expandedChild,
    );

    final target = widget.expanded ? 1.0 : 0.0;

    if (widget.reduce) {
      // Movement is dropped, but both children stay mounted so the swap does
      // not destroy focus, scroll offsets, or a half-typed answer.
      return _frame(
        tt: target,
        height: null,
        compact: compact,
        expanded: expanded,
      );
    }

    final measured = _compactH > 0 || _expandedH > 0;
    if (!measured) {
      return _frame(
        tt: target,
        height: null,
        compact: compact,
        expanded: expanded,
      );
    }

    final fromH = _compactH > 0
        ? _compactH
        : (_expandedH > 0 ? _expandedH : 0.0);
    final toH = _expandedH > 0 ? _expandedH : (_compactH > 0 ? _compactH : 0.0);

    return SingleMotionBuilder(
      value: target,
      // The shared layout spring, so reversing mid-flight continues from the
      // current height instead of restarting.
      motion: motionFor(context, beuiSpringLayout, isMovement: true),
      builder: (context, t, _) {
        final tt = t.clamp(0.0, 1.0);
        return _frame(
          tt: tt,
          height: fromH + (toH - fromH) * tt,
          compact: compact,
          expanded: expanded,
        );
      },
    );
  }
}

// ---------------------------------------------------------------------------
// Card shell and form presence
// ---------------------------------------------------------------------------

/// The card's shell: a clip-resize frame, so its bottom edge glides when the
/// content grows or shrinks (source `ClipResizeFrame`). Glass brings its own
/// fill and blur; otherwise the frame's surface is the page background.
class _CardShell extends StatelessWidget {
  const _CardShell({required this.colors, required this.child});

  final BeuiColors colors;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final agent = BeuiAgentTheme.of(context);
    final glass = agent.structure.useGlassSurfaces;
    return BeuiClipResizeFrame(
      radius: agent.shapes.cardRadius,
      borderWidth: agent.structure.borderWidth,
      // A solid surface behind glass would hide its fill and blur.
      surface: glass ? const Color(0x00000000) : null,
      child: glass ? agent.decorateCard(colors: colors, child: child) : child,
    );
  }
}

/// The form under the card's status line, and what replaces it once the card
/// settles.
///
/// On a decision the form leaves the layout at once and fades out over 0.14s,
/// while the result fades in after a 60ms beat over 0.2s (source
/// `AnimatePresence mode="popLayout"`). The card's own glide covers the height
/// change. Both fades are opacity, so reduced motion keeps them.
class _FormPresence extends StatefulWidget {
  const _FormPresence({
    required this.interactive,
    required this.form,
    required this.result,
  });

  final bool interactive;
  final Widget form;
  final Widget result;

  @override
  State<_FormPresence> createState() => _FormPresenceState();
}

class _FormPresenceState extends State<_FormPresence>
    with TickerProviderStateMixin {
  static const _formExit = Duration(milliseconds: 140);

  // The result's fade runs on one clock: a 60ms beat, then 200ms of fade.
  static const _resultSpan = Duration(milliseconds: 260);
  static const _resultBeat = 60 / 260;

  // 0 → 1 while the old form fades out; 1 when there is nothing to fade.
  late final AnimationController _exit;
  // 0 → 1 across the beat and the fade-in of the result.
  late final AnimationController _result;

  // The form that is leaving, painted over the layout until its fade ends.
  Widget? _ghost;

  @override
  void initState() {
    super.initState();
    _exit = AnimationController(vsync: this, duration: _formExit, value: 1)
      ..addStatusListener((status) {
        if (status == AnimationStatus.completed && mounted && _ghost != null) {
          setState(() => _ghost = null);
        }
      });
    _result = AnimationController(vsync: this, duration: _resultSpan, value: 1);
  }

  @override
  void didUpdateWidget(_FormPresence oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.interactive && !widget.interactive) {
      _ghost = oldWidget.form;
      _exit.forward(from: 0);
      _result.forward(from: 0);
    } else if (!oldWidget.interactive && widget.interactive) {
      _ghost = null;
      _exit.value = 1;
    }
  }

  @override
  void dispose() {
    _exit.dispose();
    _result.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final children = <Widget>[
      if (widget.interactive)
        widget.form
      else
        AnimatedBuilder(
          animation: _result,
          child: widget.result,
          builder: (context, child) {
            final fade = ((_result.value - _resultBeat) / (1 - _resultBeat))
                .clamp(0.0, 1.0);
            if (fade >= 1) return child!;
            return Opacity(opacity: beuiEaseOut.transform(fade), child: child);
          },
        ),
    ];

    final ghost = _ghost;
    if (ghost != null) {
      children.add(
        Positioned(
          left: 0,
          right: 0,
          top: 0,
          child: IgnorePointer(
            child: ExcludeSemantics(
              child: AnimatedBuilder(
                animation: _exit,
                // It has gone as far as the keyboard is concerned.
                child: ExcludeFocus(child: ghost),
                builder: (context, child) => Opacity(
                  opacity: (1 - _exit.value).clamp(0.0, 1.0),
                  child: child,
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Stack(
      alignment: AlignmentDirectional.topStart,
      clipBehavior: Clip.none,
      children: children,
    );
  }
}

// ---------------------------------------------------------------------------
// Utils
// ---------------------------------------------------------------------------
