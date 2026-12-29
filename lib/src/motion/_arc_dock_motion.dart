/// Motion state machine, OKLab palette and surface painter for [BeuiArcDock].
///
/// Package-internal. Not exported from `lib/beui.dart`.
///
/// Port of `components/motion/arc-dock/motion.ts`, `styles.ts`, and
/// `surface.tsx`. All springs step from one [Ticker] through
/// [BeuiSolvedSpring] and notify repaint listeners without calling `setState`.
library;

import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../theme/beui_colors.dart';
import '_arc_dock_geometry.dart';
import '_arc_dock_icons.dart';
import '_oklab.dart';
import '_solved_spring.dart';

/// A spring's period in seconds, as the time [BeuiSolvedSpring.to] takes.
double _period(double seconds) => (seconds * 5.2) / (2 * math.pi);

final double _kOpen = _period(0.56);
final double _kClose = _period(0.32);
const double _kRipple = 0.7;
final double _kFill = _period(0.5);
final double _kDrain = _period(0.34);
final double _kFollow = _period(0.3);
final double _kSpinTime = _period(0.7);
const double _kSpinDamp = 0.58;
final double _kNeedle = _period(0.45);
final double _kHighlightOpen = _period(0.34);
final double _kHighlightClose = _period(0.26);
final double _kPressDown = _period(0.3);
final double _kPressUp = _period(0.4);
final double _kHoldDown = _period(0.12);
final double _kHoldUp = _period(0.5);

/// Resolved colours for one brightness and theme from `styles.ts`.
@immutable
class ArcDockPalette {
  /// Resolves the Arc Dock palette from [colors].
  factory ArcDockPalette.from(BeuiColors colors) {
    final dark = colors.brightness == Brightness.dark;
    final primary = colors.primary;
    final background = colors.background;
    final card = colors.card;
    final foreground = colors.foreground;

    final base = dark
        ? beuiMixOklab(primary, 0.05, card)
        : beuiMixOklab(primary, 0.09, background);
    final rim = dark
        ? beuiMixOklab(primary, 0.16, card)
        : beuiMixOklab(primary, 0.21, background);
    final glint = dark
        ? beuiMixOklab(foreground, 0.22, card)
        : beuiMixOklab(background, 0.88, Colors.white);
    final glass = dark
        ? beuiMixOklab(primary, 0.23, card)
        : beuiMixOklab(primary, 0.06, glint);
    final ice = dark
        ? beuiMixOklab(primary, 0.67, card)
        : beuiMixOklab(primary, 0.40, background);
    final shadow = dark
        ? const Color.fromRGBO(0, 0, 0, 0.48)
        : beuiMixOklab(primary, 0.18, Colors.transparent);
    final glowCenter = beuiMixOklab(primary, 0.75, Colors.transparent);
    final plusTop = beuiMixOklab(primary, 0.77, Colors.white);

    return ArcDockPalette._(
      dark: dark,
      ink: colors.mutedForeground,
      inkOn: foreground,
      lit: primary,
      paper: background,
      focus: foreground,
      primaryForeground: colors.primaryForeground,
      border: colors.border,
      base: base,
      rim: rim,
      glint: glint,
      glass: glass,
      ice: ice,
      shadow: shadow,
      glowCenter: glowCenter,
      plusTop: plusTop,
      tileTop: dark ? rim : glint,
      tileMid: dark ? base : background,
      tileBottom: base,
    );
  }

  const ArcDockPalette._({
    required this.dark,
    required this.ink,
    required this.inkOn,
    required this.lit,
    required this.paper,
    required this.focus,
    required this.primaryForeground,
    required this.border,
    required this.base,
    required this.rim,
    required this.glint,
    required this.glass,
    required this.ice,
    required this.shadow,
    required this.glowCenter,
    required this.plusTop,
    required this.tileTop,
    required this.tileMid,
    required this.tileBottom,
  });

  /// Whether dark theme rules apply.
  final bool dark;

  /// Inactive icon colour (`--arc-ink`).
  final Color ink;

  /// Active/hovered icon colour (`--arc-ink-on`).
  final Color inkOn;

  /// Rising ink leading colour (`--arc-lit` / `--primary`).
  final Color lit;

  /// Interior paper colour (`--arc-paper`).
  final Color paper;

  /// Focus outline colour (`--arc-focus`).
  final Color focus;

  /// Plus glyph colour (`--primary-foreground`).
  final Color primaryForeground;

  /// Border token used for dark-mode inner tile rim.
  final Color border;

  /// Tray and tile base fill (`--arc-base`).
  final Color base;

  /// Tray rim stroke and dark tile top (`--arc-rim`).
  final Color rim;

  /// Highlight specular tint (`--arc-glint`).
  final Color glint;

  /// Glass tint on the cone rim (`--arc-glass`).
  final Color glass;

  /// Mid ice colour on the cone (`--arc-ice`).
  final Color ice;

  /// Drop/dent/sunk shadow tint (`--arc-shadow`).
  final Color shadow;

  /// Bright core of the tile's bottom glow (`--arc-glow`).
  final Color glowCenter;

  /// Top stop of the plus button gradient.
  final Color plusTop;

  /// Top stop of the tile background gradient.
  final Color tileTop;

  /// Middle stop of the tile background gradient.
  final Color tileMid;

  /// Bottom stop of the tile background gradient.
  final Color tileBottom;

  @override
  bool operator ==(Object other) =>
      other is ArcDockPalette &&
      dark == other.dark &&
      ink == other.ink &&
      inkOn == other.inkOn &&
      lit == other.lit &&
      paper == other.paper &&
      focus == other.focus &&
      primaryForeground == other.primaryForeground &&
      border == other.border &&
      base == other.base;

  @override
  int get hashCode => Object.hash(
    dark,
    ink,
    inkOn,
    lit,
    paper,
    focus,
    primaryForeground,
    border,
    base,
  );
}

// ---------------------------------------------------------------------------
// Per-icon spring state.
// ---------------------------------------------------------------------------

/// Spring state for one destination tile or tool rider.
class ArcDockIconState extends ChangeNotifier {
  /// Ink fill progress (`0..1`).
  final BeuiSolvedSpring fill = BeuiSolvedSpring(0);

  /// Touch/spin counter.
  final BeuiSolvedSpring turns = BeuiSolvedSpring(0);

  /// Cursor X relative to icon center in 24×24 icon units.
  final BeuiSolvedSpring x = BeuiSolvedSpring(0);

  /// Cursor Y relative to icon center in 24×24 icon units.
  final BeuiSolvedSpring y = BeuiSolvedSpring(0);

  /// Cursor proximity (`0..1`).
  final BeuiSolvedSpring near = BeuiSolvedSpring(0);

  /// Press depth (`0..1`, tabs only).
  final BeuiSolvedSpring held = BeuiSolvedSpring(0);

  /// Whether the icon is swinging from a touch rather than following cursor.
  bool spinning = false;

  /// Last pointer press offset relative to the tile center in tile units.
  Offset tip = Offset.zero;

  /// Current look vector for the puppet painter.
  ArcDockLook get look => ArcDockLook(x: x.x, y: y.x, near: near.x);

  /// Steps every spring owned by this icon. Returns true if still moving.
  bool step(double dt, {required bool snap}) {
    var busy = false;
    if (fill.step(dt, snap: snap)) busy = true;
    if (held.step(dt, snap: snap)) busy = true;
    if (turns.step(dt, snap: snap)) busy = true;
    if (x.step(dt, snap: snap)) busy = true;
    if (y.step(dt, snap: snap)) busy = true;
    if (near.step(dt, snap: snap)) busy = true;
    return busy;
  }

  /// Notifies repaint listeners.
  void notify() => notifyListeners();
}

// ---------------------------------------------------------------------------
// Machine driving the entire dock from a single ticker.
// ---------------------------------------------------------------------------

/// The Arc Dock motion controller, mirroring `machine()` in `motion.ts`.
class ArcDockMachine extends ChangeNotifier {
  /// Creates a machine starting in [initiallyOpen] state.
  ArcDockMachine({
    required TickerProvider vsync,
    required bool initiallyOpen,
    required int initialCurrent,
  }) : _open = initiallyOpen,
       sheets = List.generate(
         kArcDockTools.length,
         (_) => BeuiSolvedSpring(initiallyOpen ? 1 : 0),
       ),
       tabs = List.generate(kArcDockTabIds.length, (_) => ArcDockIconState()),
       tools = List.generate(kArcDockTools.length, (_) => ArcDockIconState()),
       angle = BeuiSolvedSpring(kArcDockTools[1].at),
       highlight = BeuiSolvedSpring(0),
       pressSpring = BeuiSolvedSpring(0) {
    _ticker = vsync.createTicker(_onTick);
    if (initialCurrent >= 0 && initialCurrent < tabs.length) {
      tabs[initialCurrent].fill.set(1);
    }
  }

  late final Ticker _ticker;

  /// The three sheet reveal springs.
  final List<BeuiSolvedSpring> sheets;

  /// The four destination tile states.
  final List<ArcDockIconState> tabs;

  /// The three tool rider states.
  final List<ArcDockIconState> tools;

  /// Angle of the highlight cone.
  final BeuiSolvedSpring angle;

  /// Reveal amount of the highlight cone.
  final BeuiSolvedSpring highlight;

  /// Press expansion of the cone's radial ice gradient.
  final BeuiSolvedSpring pressSpring;

  bool _open;
  bool _reduced = false;
  int _hot = -1;
  double _ripple = 1;
  Duration _lastElapsed = Duration.zero;
  bool _disposed = false;

  /// Whether the fan is logically open.
  bool get isOpen => _open;

  /// Angle turned by [sheet] in radians.
  double turned(BeuiSolvedSpring sheet) => sheet.x * (math.pi + kArcDockPast);

  /// How far the last sheet still has to turn; zero once tools have landed.
  double behind() => turned(sheets[2]) - (math.pi + kArcDockPast);

  /// Radii of the three sheets during the sweep.
  List<double> sheetOut() {
    final result = List<double>.filled(sheets.length, 0);
    for (var i = 0; i < sheets.length; i++) {
      final t = 1 - math.pow(1 - arcDockClamp(sheets[i].x / 0.5), 3).toDouble();
      result[i] = arcDockMix(kArcDockCollar - 8, kArcDockArc - 5 * (2 - i), t);
    }
    return result;
  }

  /// Current transform of tool rider [index] relative to the tools center.
  ({Offset offset, double lag, bool visible}) toolPose(int index) {
    final lag = behind();
    final out2 = arcDockMix(
      kArcDockCollar - 8,
      kArcDockArc,
      1 - math.pow(1 - arcDockClamp(sheets[2].x / 0.5), 3).toDouble(),
    );
    final radius = (kArcDockOrbit * out2) / kArcDockArc;
    final a = kArcDockTools[index].at - lag;
    return (
      offset: Offset(radius * math.cos(a), -radius * math.sin(a)),
      lag: lag,
      visible: a < math.pi + 0.5,
    );
  }

  /// Current rotation angle of the plus icon in radians.
  double get plusRotationRad => sheets[1].x * 135 * math.pi / 180;

  /// Current wave circle radius.
  double get waveRadius {
    final t = 1 - (1 - _ripple) * (1 - _ripple);
    return arcDockMix(kArcDockPlus - 6, kArcDockArc + 60, t);
  }

  /// Current wave circle opacity factor (`0..0.4`).
  double get waveOpacity {
    final power =
        math.min(1.0, _ripple * 9) * math.pow(1 - _ripple, 0.7).toDouble();
    return power * 0.4;
  }

  /// Current cone angle in radians.
  double get coneAngle => angle.x - behind();

  bool _sweep(double dt) {
    final was = sheets[2].x;
    var busy = false;
    var target = _open ? 1.0 : 0.0;
    final order = _open ? const [0, 1, 2] : const [2, 1, 0];
    for (final index in order) {
      final sheet = sheets[index];
      sheet.to(target, time: _open ? _kOpen : _kClose);
      if (sheet.step(dt, snap: _reduced)) busy = true;
      target = sheet.x;
    }
    _ripple = math.min(1.0, _ripple + dt / _kRipple);
    if (_open &&
        !_reduced &&
        was < kArcDockEdge &&
        sheets[2].x >= kArcDockEdge) {
      _ripple = 0;
    }
    final covered =
        _hot >= 0 &&
        _open &&
        turned(sheets[2]) >
            math.pi - kArcDockTools[_hot].at + kArcDockThird / 2;
    highlight.to(
      covered ? 1.0 : 0.0,
      time: covered ? _kHighlightOpen : _kHighlightClose,
    );
    return busy || _ripple < 1;
  }

  bool _stepAndNotify(double dt) {
    var busy = _sweep(dt);
    if (angle.step(dt, snap: _reduced)) busy = true;
    if (highlight.step(dt, snap: _reduced)) busy = true;
    if (pressSpring.step(dt, snap: _reduced)) busy = true;
    for (final tab in tabs) {
      if (tab.step(dt, snap: _reduced)) busy = true;
      tab.notify();
    }
    for (final tool in tools) {
      if (tool.step(dt, snap: _reduced)) busy = true;
      tool.notify();
    }
    notifyListeners();
    if (!busy && _ticker.isActive) {
      _ticker.stop();
    }
    return busy;
  }

  void _onTick(Duration elapsed) {
    if (_disposed) return;
    final rawDt = (elapsed - _lastElapsed).inMicroseconds / 1e6;
    _lastElapsed = elapsed;
    final dt = arcDockClamp(rawDt, 0, 0.034);
    _stepAndNotify(dt);
  }

  void _start() {
    if (_disposed || _ticker.isActive) return;
    _lastElapsed = Duration.zero;
    _ticker.start();
  }

  void _flush() {
    if (_disposed) return;
    if (_ticker.isActive) {
      _ticker.stop();
    }
    if (_stepAndNotify(0)) _start();
  }

  void _touchIcon(ArcDockIconState icon, {required bool isDiscover}) {
    icon.spinning = true;
    icon.turns.to(
      icon.turns.goal + (isDiscover ? 2 : 1),
      time: _kSpinTime,
      damp: _kSpinDamp,
    );
    _start();
  }

  /// Opens or closes the fan with optional reduced motion.
  void setOpen(bool to, {required bool reduced}) {
    _ripple = 1;
    _open = to;
    _reduced = reduced;
    if (_reduced) {
      for (final icon in [...tabs, ...tools]) {
        icon.near.set(0);
      }
      final needle = tabs[0].turns;
      needle.set(needle.goal.roundToDouble());
      _flush();
    } else {
      _start();
    }
  }

  /// Updates the reduced-motion flag without restarting the ripple.
  void setReduced(bool reduced) {
    if (_reduced == reduced) return;
    _reduced = reduced;
    if (_reduced) {
      for (final icon in [...tabs, ...tools]) {
        icon.near.set(0);
      }
      final needle = tabs[0].turns;
      needle.set(needle.goal.roundToDouble());
      _flush();
    }
  }

  /// Which tool sits under [dockLocal] right now, accounting for the sweep.
  ///
  /// When the last sheet has not reached the pointer yet, returns [landing].
  int toolAt(Offset dockLocal, int landing) {
    final x = dockLocal.dx - kArcDockBarWidth / 2;
    final y = kArcDockDrop - dockLocal.dy;
    final at = math.atan2(y, x) + behind();
    if (at < 0) return landing;
    return (2 - (at / kArcDockThird).floor()).clamp(0, 2);
  }

  /// Points at tool [index] (`-1` clears). When [fromKeys] is true and the fan
  /// has not finished opening, lands all sheets immediately.
  void point(int index, {bool fromKeys = false}) {
    if (index >= 0) {
      if (index != _hot && !fromKeys && !_reduced) {
        _touchIcon(tools[index], isDiscover: false);
      }
      final target = kArcDockTools[index].at;
      if (highlight.x < 0.02) angle.set(target);
      angle.to(target, time: _kFollow);
    }
    _hot = index;
    for (var i = 0; i < tools.length; i++) {
      final fill = i == index ? 1.0 : 0.0;
      tools[i].fill.to(fill, time: i == index ? _kFill : _kDrain);
    }
    if (fromKeys && sheets[2].x < 1) {
      for (final sheet in sheets) {
        sheet.set(1);
      }
      _flush();
    } else {
      _start();
    }
  }

  /// Aims all tab icons toward [dockLocal] (`null` resets proximity to zero).
  void look(Offset? dockLocal) {
    if (_reduced) return;
    for (var i = 0; i < tabs.length; i++) {
      final icon = tabs[i];
      final tileCenter = _tileCenter(i);
      const unit = 30.0 / 24.0;
      final x = dockLocal == null ? 0.0 : (dockLocal.dx - tileCenter.dx) / unit;
      final y = dockLocal == null ? 0.0 : (dockLocal.dy - tileCenter.dy) / unit;
      final distance = math.sqrt(x * x + y * y);
      final proximity = dockLocal == null
          ? 0.0
          : arcDockClamp(1.5 - distance / 74);
      icon.near.to(proximity, time: _kFollow);
      if (proximity > 0) {
        icon.x.to(x, time: _kFollow);
        icon.y.to(y, time: _kFollow);
      }
      if (i == 0) {
        final turns = icon.turns;
        if (turns.x == turns.goal && turns.v == 0) icon.spinning = false;
        void turnTo(double goal) => icon.spinning
            ? turns.to(goal, time: _kSpinTime, damp: _kSpinDamp)
            : turns.to(goal, time: _kNeedle);
        if (proximity < 0.15) {
          turnTo(turns.goal.roundToDouble());
        } else if (distance > 3.5) {
          final delta = math.atan2(x, -y) / math.pi - 0.25 - turns.goal;
          turnTo(turns.goal + delta - delta.roundToDouble());
        }
      }
    }
    _start();
  }

  /// Expands or relaxes the active tool's radial ice glow.
  void setPress(bool on) {
    pressSpring.to(on ? 1 : 0, time: on ? _kPressDown : _kPressUp);
    _start();
  }

  /// Presses or releases destination tile [index], optionally recording [tip].
  void hold(int index, {Offset? tip}) {
    final tab = tabs[index];
    if (tip != null) {
      tab.tip = tip;
    }
    tab.held.to(tip != null ? 1 : 0, time: tip != null ? _kHoldDown : _kHoldUp);
    _start();
  }

  /// Triggers a touch spin animation on destination tile [index].
  void touch(int index) {
    _touchIcon(tabs[index], isDiscover: index == 0);
  }

  /// Selects destination [index] (`-1` selects none), snapping if [snap].
  void choose(int index, {required bool snap}) {
    for (var i = 0; i < tabs.length; i++) {
      final fill = i == index ? 1.0 : 0.0;
      if (snap) {
        tabs[i].fill.set(fill);
      } else {
        tabs[i].fill.to(fill, time: fill > 0 ? _kFill : _kDrain);
      }
    }
    if (snap) {
      _flush();
    } else {
      _start();
    }
  }

  /// Resets all icon springs immediately when rebinding layout.
  void resetForLayout({
    required bool open,
    required int current,
    required bool reduced,
  }) {
    _open = open;
    _reduced = reduced;
    _hot = -1;
    _ripple = 1;
    for (final s in sheets) {
      s.set(open ? 1 : 0);
    }
    angle.set(kArcDockTools[1].at);
    highlight.set(0);
    pressSpring.set(0);
    for (var i = 0; i < tabs.length; i++) {
      final tab = tabs[i];
      tab.fill.set(i == current ? 1 : 0);
      tab.held.set(0);
      tab.turns.set(0);
      tab.x.set(0);
      tab.y.set(0);
      tab.near.set(0);
      tab.spinning = false;
      tab.tip = Offset.zero;
    }
    for (final tool in tools) {
      tool.fill.set(0);
      tool.held.set(0);
      tool.turns.set(0);
      tool.x.set(0);
      tool.y.set(0);
      tool.near.set(0);
      tool.spinning = false;
    }
    _flush();
  }

  /// Center of destination tile [index] in dock (`352 × 80`) coordinates.
  static Offset _tileCenter(int index) {
    final x = switch (index) {
      0 => kArcDockPad + kArcDockTile / 2,
      1 => kArcDockPad + kArcDockTile + kArcDockGap + kArcDockTile / 2,
      2 =>
        kArcDockBarWidth -
            kArcDockPad -
            kArcDockTile -
            kArcDockGap -
            kArcDockTile / 2,
      _ => kArcDockBarWidth - kArcDockPad - kArcDockTile / 2,
    };
    return Offset(x, kArcDockPad + kArcDockTile / 2);
  }

  @override
  void dispose() {
    _disposed = true;
    _ticker.dispose();
    for (final tab in tabs) {
      tab.dispose();
    }
    for (final tool in tools) {
      tool.dispose();
    }
    super.dispose();
  }
}

// ---------------------------------------------------------------------------
// Surface painter: port of `surface.tsx`.
// ---------------------------------------------------------------------------

/// Paints the layered dock body, sweeping sheets, tray reveal, ripple wave,
/// and active tool highlight cone.
class ArcDockSurfacePainter extends CustomPainter {
  /// Creates a surface painter driven by [machine].
  ArcDockSurfacePainter({required this.machine, required this.palette})
    : super(repaint: machine);

  /// Live animation machine.
  final ArcDockMachine machine;

  /// Resolved theme colours.
  final ArcDockPalette palette;

  static final Rect _topClip = const Rect.fromLTWH(
    -kArcDockBarWidth / 2,
    -kArcDockArc,
    kArcDockBarWidth,
    kArcDockArc - kArcDockDrop,
  );
  static final Rect _coneBounds = kArcDockConePath.getBounds();

  @override
  void paint(Canvas canvas, Size size) {
    final turn0 = machine.turned(machine.sheets[0]);
    final turn1 = machine.turned(machine.sheets[1]);
    final turn2 = machine.turned(machine.sheets[2]);
    final out = machine.sheetOut();
    final sheet0 = arcDockSweepPath(turn0, out[0]);
    final sheet1 = arcDockSweepPath(turn1, out[1]);
    final reveal = arcDockSweepPath(turn2, out[2] * 1.6);

    canvas.save();
    canvas.translate(kArcDockBarWidth / 2, kArcDockArc);

    // Outer drop-shadow matching `filter: drop-shadow(0 3px 3px var(--arc-shadow))`.
    final shadowPaint = Paint()
      ..color = palette.shadow
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3);
    canvas.save();
    canvas.translate(0, 3);
    canvas.drawPath(kArcDockClosedTray, shadowPaint);
    if (turn2 > 0) {
      canvas.save();
      canvas.clipPath(reveal);
      canvas.drawPath(kArcDockExpandedTray, shadowPaint);
      canvas.restore();
    }
    if (turn0 > 0 || turn1 > 0) {
      canvas.save();
      canvas.clipRect(_topClip);
      if (turn0 > 0) {
        canvas.drawPath(
          sheet0,
          Paint()
            ..color = palette.shadow.withValues(alpha: palette.shadow.a * 0.53)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3),
        );
      }
      if (turn1 > 0) {
        canvas.drawPath(sheet1, shadowPaint);
      }
      canvas.restore();
    }
    canvas.restore();

    // 1. Two sweeping sheets clipped to the top of the bar.
    if (turn0 > 0 || turn1 > 0) {
      canvas.save();
      canvas.clipRect(_topClip);
      _paintSheet(canvas, sheet0, opacity: 0.53);
      _paintSheet(canvas, sheet1, opacity: 1.0);
      canvas.restore();
    }

    // 2. Closed tray base and rim stroke.
    canvas.drawPath(
      kArcDockClosedTray,
      Paint()
        ..style = PaintingStyle.fill
        ..color = palette.base,
    );
    canvas.drawPath(
      kArcDockClosedTray,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = palette.rim,
    );

    // 3. Expanded tray revealed by the 3rd sheet.
    if (turn2 > 0) {
      canvas.save();
      canvas.clipPath(reveal);
      final trayShader =
          LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [palette.rim, palette.base, palette.base],
            stops: const [0.0, 0.125, 1.0],
          ).createShader(
            const Rect.fromLTRB(
              -kArcDockBarWidth / 2,
              -kArcDockArc,
              kArcDockBarWidth / 2,
              kArcDockBarHeight - kArcDockDrop,
            ),
          );
      canvas.drawPath(
        kArcDockExpandedTray,
        Paint()
          ..style = PaintingStyle.fill
          ..shader = trayShader,
      );
      canvas.drawPath(
        kArcDockExpandedTray,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1
          ..color = palette.rim,
      );
      canvas.restore();
    }

    // 4. Ripple wave and active tool cone clipped to the expanded outline.
    final waveOpacity = machine.waveOpacity;
    final amount = machine.highlight.x;
    if (waveOpacity > 0.001 || amount > 0.001) {
      canvas.save();
      canvas.clipPath(kArcDockExpandedTray);

      if (waveOpacity > 0.001) {
        final r = machine.waveRadius;
        final waveShader = RadialGradient(
          colors: [
            palette.lit.withValues(alpha: 0),
            palette.lit.withValues(alpha: 0.65),
            palette.glint,
            palette.glint.withValues(alpha: 0),
          ],
          stops: const [0.65, 0.94, 0.97, 1.0],
        ).createShader(Rect.fromCircle(center: Offset.zero, radius: r));
        canvas.saveLayer(
          Rect.fromCircle(center: Offset.zero, radius: r + 2),
          Paint()..color = Color.fromRGBO(255, 255, 255, waveOpacity),
        );
        canvas.drawCircle(Offset.zero, r, Paint()..shader = waveShader);
        canvas.restore();
      }

      if (amount > 0.001) {
        canvas.save();
        canvas.clipRect(_topClip);
        final scale =
            (kArcDockPlus - 8 + (kArcDockCone - kArcDockPlus + 8) * amount) /
            kArcDockCone;
        final angleRad = math.pi / 2 - machine.coneAngle;
        canvas.rotate(angleRad);
        canvas.scale(scale, scale);

        final iceShader = ui.Gradient.radial(
          const Offset(0.5, 0.96),
          1.05 + machine.pressSpring.x * 0.6,
          [palette.lit, palette.ice, palette.glass, palette.glint],
          const [0.0, 0.55, 0.93, 1.0],
          TileMode.clamp,
          _boxUnits(_coneBounds),
        );

        final lipShader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [palette.glint, palette.lit.withValues(alpha: 0.35)],
        ).createShader(_coneBounds);

        if (amount < 0.999) {
          canvas.saveLayer(
            _coneBounds.inflate(4),
            Paint()..color = Color.fromRGBO(255, 255, 255, amount.clamp(0, 1)),
          );
        }
        canvas.drawPath(
          kArcDockConePath,
          Paint()
            ..style = PaintingStyle.fill
            ..shader = iceShader,
        );
        canvas.drawPath(
          kArcDockConePath,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.3
            ..shader = lipShader,
        );
        if (amount < 0.999) {
          canvas.restore();
        }
        canvas.restore();
      }

      canvas.restore();
    }

    canvas.restore();
  }

  /// Stretches a gradient set out in a unit square over [box], as SVG does.
  static Float64List _boxUnits(Rect box) => Float64List.fromList([
    box.width, 0, 0, 0, //
    0, box.height, 0, 0, //
    0, 0, 1, 0, //
    box.left, box.top, 0, 1, //
  ]);

  void _paintSheet(Canvas canvas, Path path, {required double opacity}) {
    final bounds = path.getBounds();
    if (bounds.isEmpty) return;
    final sheetShader = ui.Gradient.linear(
      Offset.zero,
      const Offset(1, 0.4),
      [palette.base, palette.lit, palette.glint],
      const [0.0, 0.8, 1.0],
      TileMode.clamp,
      _boxUnits(bounds),
    );

    if (opacity < 0.999) {
      canvas.saveLayer(
        bounds.inflate(2),
        Paint()..color = Color.fromRGBO(255, 255, 255, opacity),
      );
    }
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.fill
        ..shader = sheetShader,
    );
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.8
        ..color = palette.glint,
    );
    if (opacity < 0.999) {
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(ArcDockSurfacePainter oldDelegate) =>
      machine != oldDelegate.machine || palette != oldDelegate.palette;
}

/// Paints an inset CSS-style box shadow inside a rounded rectangle or circle.
class ArcDockInsetShadowPainter extends CustomPainter {
  /// Creates an inset shadow painter.
  const ArcDockInsetShadowPainter({
    required this.borderRadius,
    required this.shadows,
  });

  /// Corner radius of the surface.
  final BorderRadius borderRadius;

  /// Shadows to paint inside the clip, in paint order.
  final List<({Offset offset, double blur, double spread, Color color})>
  shadows;

  @override
  void paint(Canvas canvas, Size size) {
    final outer = borderRadius.toRRect(Offset.zero & size);
    canvas.save();
    canvas.clipRRect(outer);
    final bounds = (Offset.zero & size).inflate(40);
    for (final s in shadows) {
      final inner = outer.shift(s.offset).deflate(s.spread);
      final hole = Path()
        ..fillType = PathFillType.evenOdd
        ..addRect(bounds)
        ..addRRect(inner);
      final paint = Paint()..color = s.color;
      if (s.blur > 0) {
        paint.maskFilter = MaskFilter.blur(BlurStyle.normal, s.blur * 0.5);
      }
      canvas.drawPath(hole, paint);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(ArcDockInsetShadowPainter oldDelegate) =>
      borderRadius != oldDelegate.borderRadius ||
      shadows != oldDelegate.shadows;
}
