import 'dart:async';
import 'dart:math' as math;

import 'package:clock/clock.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../locale/beui_locale.dart';
import '../../sound/sound_provider.dart';
import '../../sound/sounds.dart';
import '../../theme/beui_colors.dart';
import '../../tokens/icons.dart';
import '../../tokens/motion.dart';
import '../_engine.dart';
import '../_svg_path.dart';
import '_micro_button.dart';

/// English strings for [BeuiDeleteButton]. Override per instance with `labels`, or
/// app-wide with `BeuiLocaleProvider` under the `DeleteButton` namespace.
const beuiDeleteButtonMessages = <String, String>{
  'delete': 'Delete',
  'confirm': 'Confirm delete',
  'cancel': 'Cancel',
  'deleting': 'Deleting',
  'deleted': 'Deleted',
};

/// Without a promise, the spinner still shows long enough to read.
const _deletingMs = 900;

/// Deleted holds for a beat before the bin comes back.
const _deletedMs = 1500;

const _checkDraw = CurvedMotion(Duration(milliseconds: 300), beuiEaseOut);

/// Lucide `check`, drawn at the source's heavier stroke.
final Path _tick = beuiSvgPath('M20 6 9 17l-5-5');

enum _DeletePhase { idle, confirm, deleting, deleted }

/// A delete that asks first. The bin opens into a cross and a tick; the tick
/// turns into a spinner while the delete runs, then a drawn check with Deleted,
/// before the bin comes back. The cross, Escape or moving focus away cancels.
///
/// [onDelete] runs when the delete is confirmed. Return a future to keep the
/// spinner up until it settles; if it throws, the button goes back to the bin.
class BeuiDeleteButton extends StatefulWidget {
  /// Creates a delete button.
  const BeuiDeleteButton({
    this.onDelete,
    this.disabled = false,
    this.labels,
    this.sound = false,
    super.key,
  });

  /// Runs when the delete is confirmed.
  final Future<void> Function()? onDelete;

  /// Disables the bin and dims the control. Default: false.
  final bool disabled;

  /// Overrides for built-in strings, keyed as in `DeleteButton`.
  final Map<String, String>? labels;

  /// Plays a tap to arm, a close on cancel and a crumple once deleted. Off by
  /// default.
  final bool sound;

  @override
  State<BeuiDeleteButton> createState() => _BeuiDeleteButtonState();
}

class _BeuiDeleteButtonState extends State<BeuiDeleteButton> {
  _DeletePhase _phase = _DeletePhase.idle;
  bool _binHover = false;
  bool _cancelHover = false;
  final List<Timer> _timers = [];
  final FocusNode _pill = FocusNode();
  final FocusNode _bin = FocusNode();
  final FocusNode _cancel = FocusNode();

  @override
  void dispose() {
    for (final timer in _timers) {
      timer.cancel();
    }
    _pill.dispose();
    _bin.dispose();
    _cancel.dispose();
    super.dispose();
  }

  void _go(_DeletePhase next) {
    // Focus moves with the step only when it is already in the pill, so a
    // click from code never pulls focus across the page.
    final carry = _pill.hasFocus;
    setState(() => _phase = next);
    if (!carry) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (next == _DeletePhase.confirm) _cancel.requestFocus();
      if (next == _DeletePhase.idle) _bin.requestFocus();
    });
  }

  void _cancelConfirm() {
    beuiPlaySound(context, BeuiSounds.close, enabled: widget.sound);
    _go(_DeletePhase.idle);
  }

  Future<void> _confirm() async {
    // One delete per question, however fast the tick is pressed.
    if (_phase != _DeletePhase.confirm || widget.disabled) return;
    // Keep focus in the pill while the spinner and check show.
    if (_pill.hasFocus) _pill.requestFocus();
    setState(() => _phase = _DeletePhase.deleting);
    final started = clock.now();
    try {
      await widget.onDelete?.call();
    } catch (_) {
      if (mounted) _go(_DeletePhase.idle);
      return;
    }
    if (!mounted) return;
    final elapsed = clock.now().difference(started).inMilliseconds;
    final wait = math.max(0, _deletingMs - elapsed);
    _timers.add(
      Timer(Duration(milliseconds: wait), () {
        if (!mounted) return;
        beuiPlaySound(context, BeuiSounds.delete, enabled: widget.sound);
        setState(() => _phase = _DeletePhase.deleted);
        _timers.add(
          Timer(const Duration(milliseconds: _deletedMs), () {
            if (mounted) setState(() => _phase = _DeletePhase.idle);
          }),
        );
      }),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = BeuiTranslator.of(
      context,
      'DeleteButton',
      beuiDeleteButtonMessages,
      widget.labels,
    );
    final reduce = MediaQuery.disableAnimationsOf(context);
    final colors = BeuiColors.resolve(context);
    final phase = _phase;
    final disabled = widget.disabled;
    final inherited = DefaultTextStyle.of(context).style;

    // Faces blur 3px in and out, as they scale.
    Widget blurred(double p, Widget child) => ImageFiltered(
      imageFilter: microBlur(reduce ? 0 : 3 * (1 - p)),
      child: child,
    );

    Widget binFace(double progress) {
      final p = progress.clamp(0.0, 1.0);
      return Opacity(
        opacity: p,
        child: Transform.scale(
          scale: reduce ? 1 : 0.8 + 0.2 * p,
          child: blurred(
            p,
            SizedBox.square(
              dimension: 36,
              child: MicroPressable(
                label: t('delete'),
                enabled: !disabled,
                dim: false,
                focusNode: _bin,
                pressScale: 0.9,
                borderRadius: BorderRadius.circular(999),
                onHoverChanged: (value) => setState(() => _binHover = value),
                onActivate: () {
                  beuiPlaySound(context, BeuiSounds.tap, enabled: widget.sound);
                  _go(_DeletePhase.confirm);
                },
                child: Center(
                  child: Icon(
                    LucideIcons.trash,
                    size: 16,
                    color: _binHover
                        ? colors.destructive
                        : colors.mutedForeground,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    // The pair opens out from the centre, where the bin was.
    Widget roundButton({
      required double progress,
      required double offset,
      required Widget child,
    }) {
      final p = progress.clamp(0.0, 1.0);
      return Opacity(
        opacity: p,
        child: Transform.translate(
          offset: Offset(reduce ? 0 : offset * (1 - p), 0),
          child: Transform.scale(
            scale: reduce ? 1 : 0.6 + 0.4 * p,
            child: child,
          ),
        ),
      );
    }

    Widget confirmFace(double progress) {
      return SizedBox(
        height: 36,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 4,
            children: [
              roundButton(
                progress: progress,
                offset: 10,
                child: SizedBox.square(
                  dimension: 28,
                  child: MicroPressable(
                    label: t('cancel'),
                    focusNode: _cancel,
                    pressScale: 1,
                    borderRadius: BorderRadius.circular(999),
                    onHoverChanged: (value) =>
                        setState(() => _cancelHover = value),
                    onActivate: _cancelConfirm,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: _cancelHover
                            ? colors.muted
                            : const Color(0x00000000),
                      ),
                      child: Center(
                        child: Icon(
                          LucideIcons.x,
                          size: 16,
                          color: _cancelHover
                              ? colors.foreground
                              : colors.mutedForeground,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              roundButton(
                progress: progress,
                offset: -10,
                child: SizedBox.square(
                  dimension: 28,
                  child: MicroPressable(
                    label: t('confirm'),
                    enabled: !disabled,
                    dim: false,
                    pressScale: 1,
                    borderRadius: BorderRadius.circular(999),
                    onActivate: () => _confirm(),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: colors.destructive,
                      ),
                      child: Center(
                        child: MicroGlyph(
                          paths: [_tick],
                          strokeColor: const Color(0xFFFFFFFF),
                          strokeWidth: 2.5,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    Widget deletingFace(double progress) {
      final p = progress.clamp(0.0, 1.0);
      return Opacity(
        opacity: p,
        child: Transform.scale(
          scale: reduce ? 1 : 0.8 + 0.2 * p,
          child: blurred(
            p,
            Semantics(
              label: t('deleting'),
              liveRegion: true,
              child: SizedBox.square(
                dimension: 36,
                child: Center(
                  child: MicroSpinner(
                    color: colors.destructive,
                    size: 16,
                    spin: !reduce,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    Widget deletedFace(double progress) {
      final p = progress.clamp(0.0, 1.0);
      return Opacity(
        opacity: p,
        child: Transform.scale(
          scale: reduce ? 1 : 0.8 + 0.2 * p,
          child: blurred(
            p,
            Semantics(
              label: t('deleted'),
              liveRegion: true,
              child: SizedBox(
                height: 36,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 0, 14, 0),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      MicroTween(
                        from: 0,
                        target: 1,
                        animateOnMount: true,
                        delay: const Duration(milliseconds: 80),
                        motion: _checkDraw,
                        reduce: reduce,
                        builder: (context, draw) => MicroGlyph(
                          paths: [microCheck],
                          strokeColor: colors.foreground,
                          strokeWidth: 2.5,
                          progress: [draw],
                        ),
                      ),
                      const SizedBox(width: 6),
                      ExcludeSemantics(
                        child: Text(
                          t('deleted'),
                          style: inherited.copyWith(
                            fontSize: 14,
                            fontWeight: FontWeight.w500,
                            color: colors.mutedForeground,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    final face = MicroSwitch(
      id: phase,
      face: (progress) => switch (phase) {
        _DeletePhase.idle => binFace(progress),
        _DeletePhase.confirm => confirmFace(progress),
        _DeletePhase.deleting => deletingFace(progress),
        _DeletePhase.deleted => deletedFace(progress),
      },
    );

    // A press anywhere else cancels, as the blur it causes does on the web.
    return TapRegion(
      onTapOutside: (_) {
        if (_phase == _DeletePhase.confirm) _go(_DeletePhase.idle);
      },
      child: Focus(
        focusNode: _pill,
        includeSemantics: false,
        canRequestFocus: true,
        skipTraversal: true,
        onFocusChange: (hasFocus) {
          // Moving focus out of the pill while it asks cancels the delete.
          if (!hasFocus && _phase == _DeletePhase.confirm && mounted) {
            _go(_DeletePhase.idle);
          }
        },
        onKeyEvent: (node, event) {
          if (event is KeyDownEvent &&
              event.logicalKey == LogicalKeyboardKey.escape &&
              _phase == _DeletePhase.confirm) {
            _cancelConfirm();
            return KeyEventResult.handled;
          }
          return KeyEventResult.ignored;
        },
        child: Opacity(
          opacity: disabled ? 0.5 : 1,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: colors.background,
              border: Border.all(color: colors.border),
              borderRadius: BorderRadius.circular(999),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(999),
              child: SizedBox(
                height: 36,
                child: MicroMorphWidth(reduce: reduce, child: face),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
