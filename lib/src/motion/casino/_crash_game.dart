// The props and state every Crash game shares: the sound toggle, the Auto
// target (controlled or not), the round callbacks and the crash point source.
// Each design (plane, balloon, tower) is this widget with its own stage
// painter. Public designs forward their props here.

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../locale/beui_locale.dart';
import '_crash_parts.dart';
import 'crash_controller.dart';

/// A Crash game around one design's stage. Designs forward their props here.
class BeuiCrashGame extends StatefulWidget {
  /// Creates a crash game that paints its stage with [config].
  const BeuiCrashGame({
    required this.config,
    this.autoCashOut,
    this.controlled,
    this.defaultAutoCashOut,
    this.onAutoCashOutChange,
    this.getCrashPoint,
    this.live = false,
    this.crashAt,
    this.onStart,
    this.onCashOut,
    this.onCrash,
    this.sound,
    this.defaultSound = false,
    this.onSoundChange,
    this.semanticLabel,
    this.labels,
    this.random,
    this.houseEdge = 0,
    super.key,
  });

  /// The stage painter and the ticket miniature.
  final BeuiCrashShellConfig config;

  /// The Auto cash-out target, or null for off. Used when [controlled].
  final double? autoCashOut;

  /// Whether [autoCashOut] controls the target. Defaults to true when
  /// [autoCashOut] is not null. Pass true to make null mean "no target" rather
  /// than "uncontrolled".
  final bool? controlled;

  /// The initial auto target when uncontrolled. Null is off.
  final double? defaultAutoCashOut;

  /// Called when the Auto menu changes between rounds.
  final ValueChanged<double?>? onAutoCashOutChange;

  /// Decides each round's crash point; may return a future. Null uses the
  /// built-in fair crash point, drawn from [random].
  final FutureOr<double> Function()? getCrashPoint;

  /// Whether rounds are server-decided: their crash point arrives through
  /// [crashAt] while flying.
  final bool live;

  /// The live reveal for the round [onStart] reported, or null.
  final BeuiCrashReveal? crashAt;

  /// Called when a round starts, with the round's number.
  final ValueChanged<int>? onStart;

  /// Called when a cash out stands.
  final ValueChanged<double>? onCashOut;

  /// Called when the round crashes, with the crash point and the cash-out
  /// multiplier or null.
  final void Function(double crashPoint, double? cashedOut)? onCrash;

  /// Whether sounds play (controlled). Null uses the internal state.
  final bool? sound;

  /// The initial sound state when uncontrolled.
  final bool defaultSound;

  /// Called when the sound button is pressed.
  final ValueChanged<bool>? onSoundChange;

  /// The game's accessible name. Default "Crash".
  final String? semanticLabel;

  /// Per-instance strings.
  final BeuiMessages? labels;

  /// Random source for the fair crash point; pass a seeded one in tests.
  final math.Random? random;

  /// House edge of the fair crash point, 0 to 1.
  final double houseEdge;

  @override
  State<BeuiCrashGame> createState() => _BeuiCrashGameState();
}

class _BeuiCrashGameState extends State<BeuiCrashGame> {
  late bool _internalSound;
  late double? _internalAuto;

  @override
  void initState() {
    super.initState();
    _internalSound = widget.defaultSound;
    _internalAuto = widget.defaultAutoCashOut;
  }

  /// Whether the Auto target is controlled by the parent.
  bool get _controlled => widget.controlled ?? widget.autoCashOut != null;

  @override
  Widget build(BuildContext context) {
    final label =
        widget.semanticLabel ??
        BeuiTranslator.of(context, 'crash', beuiCrashMessages, widget.labels)(
          'region',
        );
    return BeuiCrashShell(
      config: widget.config,
      sound: widget.sound ?? _internalSound,
      onSoundChanged: (value) {
        if (widget.sound == null) setState(() => _internalSound = value);
        widget.onSoundChange?.call(value);
      },
      semanticLabel: label,
      labels: widget.labels,
      live: widget.live,
      autoCashOut: _controlled ? widget.autoCashOut : _internalAuto,
      onAutoChanged: (value) {
        if (!_controlled) setState(() => _internalAuto = value);
        widget.onAutoCashOutChange?.call(value);
      },
      onStart: widget.onStart,
      onCashOut: widget.onCashOut,
      onCrash: widget.onCrash,
      getCrashPoint: widget.getCrashPoint,
      reveal: widget.crashAt,
      random: widget.random,
      houseEdge: widget.houseEdge,
    );
  }
}
