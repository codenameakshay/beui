// The small animated parts every casino game's card shares: the recent-rounds
// strip, the state label over a readout and the sound toggle. Ported from
// GameHistory, GameEyebrow and SoundToggle in components/motion/casino/game-parts.tsx.

import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';

import '../../theme/beui_colors.dart';
import '../../tokens/icons.dart';
import '../../tokens/motion.dart';
import '../_engine.dart';
import '../_svg_path.dart';
import '../action_swap.dart';
import '../button/base.dart';
import '../tooltip.dart';
import '_game_parts.dart';

const Duration _fade = Duration(milliseconds: 150);

/// The primary colour as text: 75% primary mixed with black in light, 80% mixed
/// with white in dark, in OKLab. The source's `PRIMARY_TEXT`.
Color beuiCasinoPrimaryText(BeuiColors colors, Brightness brightness) =>
    brightness == Brightness.dark
    ? _mixOklab(colors.primary, 0.8, white: true)
    : _mixOklab(colors.primary, 0.75, white: false);

/// CSS `color-mix(in oklab, color amount, black|white)`.
Color _mixOklab(Color color, double amount, {required bool white}) {
  double toLinear(double c) =>
      c <= 0.04045 ? c / 12.92 : math.pow((c + 0.055) / 1.055, 2.4).toDouble();
  double toSrgb(double c) => c <= 0.0031308
      ? c * 12.92
      : 1.055 * math.pow(c, 1 / 2.4).toDouble() - 0.055;
  double cbrt(double c) => math.pow(math.max(0, c), 1 / 3).toDouble();
  final r = toLinear(color.r), g = toLinear(color.g), b = toLinear(color.b);
  final l = cbrt(0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b);
  final m = cbrt(0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b);
  final s = cbrt(0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b);
  // Black is (0, 0, 0) and white (1, 0, 0) in OKLab, so only lightness is added.
  final lightness =
      amount * (0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s) +
      (white ? 1 - amount : 0);
  final aa = amount * (1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s);
  final bb = amount * (0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s);
  double cube(double c) => c * c * c;
  final l2 = cube(lightness + 0.3963377774 * aa + 0.2158037573 * bb);
  final m2 = cube(lightness - 0.1055613458 * aa - 0.0638541728 * bb);
  final s2 = cube(lightness - 0.0894841775 * aa - 1.2914855480 * bb);
  double channel(double c) => toSrgb(c.clamp(0.0, 1.0)).clamp(0.0, 1.0);
  return Color.from(
    alpha: 1,
    red: channel(4.0767416621 * l2 - 3.3077115913 * m2 + 0.2309699292 * s2),
    green: channel(-1.2684380046 * l2 + 2.6097574011 * m2 - 0.3413193965 * s2),
    blue: channel(-0.0041960863 * l2 - 0.7034186147 * m2 + 1.7076147010 * s2),
  );
}

/// The recent rounds, newest first, sliding in from the left and coloured by
/// heat. A new round grows in while the older ones move over to make room.
class BeuiCasinoHistory extends StatelessWidget {
  /// Creates the strip.
  const BeuiCasinoHistory({
    required this.history,
    required this.reduce,
    required this.label,
    required this.emptyLabel,
    required this.colors,
    required this.brightness,
    this.markJackpot = false,
    super.key,
  });

  /// Newest first.
  final List<({int id, double value})> history;

  /// Whether motion is reduced: a new round only fades in.
  final bool reduce;

  /// Accessible name.
  final String label;

  /// Shown before the first round.
  final String emptyLabel;

  /// The palette.
  final BeuiColors colors;

  /// Light or dark.
  final Brightness brightness;

  /// Whether results of 100× and up get their own rose tier.
  final bool markJackpot;

  static const double _gap = 6;
  static const double _padX = 8;

  @override
  Widget build(BuildContext context) {
    // One node: the name, then every result in order.
    return Semantics(
      container: true,
      label: label,
      value: history.isEmpty
          ? emptyLabel
          : history.map((e) => beuiCasinoFormatMultiplier(e.value)).join(', '),
      child: ExcludeSemantics(
        child: ShaderMask(
          blendMode: BlendMode.dstIn,
          shaderCallback: (rect) => LinearGradient(
            begin: AlignmentDirectional.centerStart,
            end: AlignmentDirectional.centerEnd,
            colors: const [Colors.black, Colors.black, Colors.transparent],
            stops: const [0, 0.85, 1],
          ).createShader(rect, textDirection: Directionality.of(context)),
          child: ClipRect(
            child: Stack(
              alignment: AlignmentDirectional.centerStart,
              children: [
                AnimatedOpacity(
                  opacity: history.isEmpty ? 1 : 0,
                  duration: casinoExitDuration,
                  curve: beuiEaseOut,
                  child: Text(
                    emptyLabel,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      color: colors.mutedForeground,
                    ),
                  ),
                ),
                if (history.isNotEmpty) _pills(context),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _pills(BuildContext context) {
    final newest = history.first;
    final style = DefaultTextStyle.of(context).style.merge(_pillStyle(newest));
    // How far the older pills travel: the new pill and its gap.
    final painter = TextPainter(
      text: TextSpan(
        text: beuiCasinoFormatMultiplier(newest.value),
        style: style,
      ),
      textDirection: TextDirection.ltr,
      textScaler: MediaQuery.textScalerOf(context),
    )..layout();
    final travel = painter.width + _padX * 2 + _gap;
    painter.dispose();
    final sign = Directionality.of(context) == TextDirection.rtl ? -1.0 : 1.0;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      physics: const NeverScrollableScrollPhysics(),
      // Each round restarts the one spring that the new pill and the shift share.
      child: SingleMotionBuilder(
        key: ValueKey(newest.id),
        from: 0,
        value: 1,
        motion: reduce ? const CurvedMotion(_fade) : beuiSpringLayout,
        builder: (context, p, _) => Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final (index, entry) in history.indexed)
              Padding(
                key: ValueKey(entry.id),
                padding: const EdgeInsetsDirectional.only(end: _gap),
                child: index == 0
                    ? Opacity(
                        opacity: p.clamp(0.0, 1.0),
                        child: Transform.translate(
                          offset: Offset(reduce ? 0 : -8 * (1 - p) * sign, 0),
                          child: Transform.scale(
                            scale: reduce ? 1 : 0.9 + 0.1 * p,
                            child: _pill(entry),
                          ),
                        ),
                      )
                    : Transform.translate(
                        offset: Offset(
                          reduce ? 0 : -travel * (1 - p) * sign,
                          0,
                        ),
                        child: _pill(entry),
                      ),
              ),
          ],
        ),
      ),
    );
  }

  bool _isJackpot(double value) => markJackpot && value >= 100;

  TextStyle _pillStyle(({int id, double value}) entry) => TextStyle(
    fontSize: 12,
    height: 16 / 12,
    fontWeight: FontWeight.w500,
    color: _isJackpot(entry.value)
        ? beuiCasinoJackpotText(brightness)
        : beuiCasinoHeatPillText(
            beuiCasinoHeat(entry.value),
            brightness,
            colors.mutedForeground,
          ),
    fontFeatures: const [FontFeature.tabularFigures()],
  );

  Widget _pill(({int id, double value}) entry) => DecoratedBox(
    decoration: BoxDecoration(
      color: _isJackpot(entry.value)
          ? casinoJackpotFill
          : beuiCasinoHeatPillFill(beuiCasinoHeat(entry.value)),
      borderRadius: BorderRadius.circular(999),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: _padX, vertical: 2),
      child: Text(
        beuiCasinoFormatMultiplier(entry.value),
        style: _pillStyle(entry),
      ),
    ),
  );
}

/// What a [BeuiCasinoEyebrow] says about the round.
enum BeuiCasinoEyebrowState {
  /// No mark.
  idle,

  /// A live dot.
  live,

  /// A check, in the primary colour.
  won,

  /// A cross, in rose.
  lost,
}

/// The small uppercase state label over a readout, with a live dot while a round
/// plays and a check or cross once it ends.
class BeuiCasinoEyebrow extends StatelessWidget {
  /// Creates the label.
  const BeuiCasinoEyebrow({
    required this.label,
    required this.state,
    required this.reduce,
    required this.colors,
    required this.brightness,
    super.key,
  });

  /// The text, in sentence case. It is shown in capitals and spoken as written.
  final String label;

  /// The mark beside the label, and its tint.
  final BeuiCasinoEyebrowState state;

  /// Whether motion is reduced: the mark only fades in.
  final bool reduce;

  /// The palette.
  final BeuiColors colors;

  /// Light or dark.
  final Brightness brightness;

  @override
  Widget build(BuildContext context) {
    final color = switch (state) {
      BeuiCasinoEyebrowState.lost => beuiCasinoJackpotText(brightness),
      BeuiCasinoEyebrowState.won => beuiCasinoPrimaryText(colors, brightness),
      _ => colors.mutedForeground,
    };
    return SizedBox(
      height: 16,
      child: TweenAnimationBuilder<Color?>(
        tween: ColorTween(end: color),
        duration: _fade,
        curve: beuiEaseOut,
        builder: (context, tint, _) => Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (state != BeuiCasinoEyebrowState.idle)
              Padding(
                padding: const EdgeInsetsDirectional.only(end: 6),
                child: SingleMotionBuilder(
                  key: ValueKey(state),
                  from: 0,
                  value: 1,
                  motion: SpringMotion(casinoSwapSpring),
                  builder: (context, p, mark) {
                    final opacity = p.clamp(0.0, 1.0);
                    if (reduce) return Opacity(opacity: opacity, child: mark);
                    final sigma = beuiBlurSigma(4) * (1 - opacity);
                    return Opacity(
                      opacity: opacity,
                      child: ImageFiltered(
                        enabled: sigma > 0.01,
                        imageFilter: ImageFilter.blur(
                          sigmaX: sigma,
                          sigmaY: sigma,
                          tileMode: TileMode.decal,
                        ),
                        child: Transform.scale(
                          scale: 0.25 + 0.75 * p,
                          child: mark,
                        ),
                      ),
                    );
                  },
                  child: CustomPaint(
                    size: const Size.square(14),
                    painter: _MarkPainter(
                      state,
                      state == BeuiCasinoEyebrowState.live
                          ? colors.primary
                          : tint ?? color,
                    ),
                  ),
                ),
              ),
            Flexible(
              child: Text(
                label.toUpperCase(),
                semanticsLabel: label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11,
                  height: 16 / 11,
                  fontWeight: FontWeight.w500,
                  letterSpacing: 0.88,
                  color: tint,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The live dot, or Lucide's check or cross at the source's stroke of 3.
class _MarkPainter extends CustomPainter {
  const _MarkPainter(this.state, this.color);

  final BeuiCasinoEyebrowState state;
  final Color color;

  static final Path _check = beuiSvgPath('M20 6 9 17l-5-5');
  static final Path _cross = beuiSvgPath('M18 6 6 18M6 6l12 12');

  @override
  void paint(Canvas canvas, Size size) {
    if (state == BeuiCasinoEyebrowState.live) {
      canvas.drawCircle(size.center(Offset.zero), 3, Paint()..color = color);
      return;
    }
    canvas
      ..save()
      ..scale(size.width / 24, size.height / 24)
      ..drawPath(
        state == BeuiCasinoEyebrowState.won ? _check : _cross,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..color = color,
      )
      ..restore();
  }

  @override
  bool shouldRepaint(_MarkPainter old) =>
      old.state != state || old.color != color;
}

/// The sound toggle: a quiet 32px icon button in a game card's header.
class BeuiCasinoSoundToggle extends StatelessWidget {
  /// Creates the toggle.
  const BeuiCasinoSoundToggle({
    required this.on,
    required this.label,
    required this.onToggle,
    super.key,
  });

  /// Whether sound is on.
  final bool on;

  /// The name and tooltip.
  final String label;

  /// Called on press.
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final colors = BeuiColors.resolve(context);
    return Semantics(
      container: true,
      button: true,
      enabled: true,
      toggled: on,
      label: label,
      onTap: onToggle,
      excludeSemantics: true,
      child: BeuiTooltip(
        content: Text(label),
        child: BeuiButton(
          variant: BeuiButtonVariant.ghost,
          size: BeuiButtonSize.icon,
          pressScale: 0.96,
          borderRadius: BorderRadius.circular(999),
          onPressed: onToggle,
          child: IconTheme.merge(
            data: IconThemeData(color: on ? colors.foreground : null),
            child: BeuiActionSwapIcon(
              value: on ? 'on' : 'off',
              icon: on ? LucideIcons.volume_2 : LucideIcons.volume_x,
              variant: BeuiActionSwapVariant.cascade,
            ),
          ),
        ),
      ),
    );
  }
}

/// How far down a result ticket its tear line sits: 104px, and further when the
/// text above it is larger.
double beuiCasinoTicketTear(BuildContext context) =>
    104 * math.max(1, MediaQuery.textScalerOf(context).scale(16) / 16);

/// The outline of a result ticket: a card with 16px corners and a half-circle
/// notch cut from each side at the [tear] line.
class BeuiCasinoTicketClipper extends CustomClipper<Path> {
  /// Creates the clipper.
  const BeuiCasinoTicketClipper(this.tear);

  /// How far down the tear line sits. See [beuiCasinoTicketTear].
  final double tear;

  @override
  Path getClip(Size size) => Path.combine(
    PathOperation.difference,
    Path()..addRRect(
      RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(16)),
    ),
    Path()
      ..addOval(Rect.fromCircle(center: Offset(0, tear), radius: 9))
      ..addOval(Rect.fromCircle(center: Offset(size.width, tear), radius: 9)),
  );

  @override
  bool shouldReclip(BeuiCasinoTicketClipper oldClipper) =>
      oldClipper.tear != tear;
}

/// A result ticket's shadow, which follows its notches. The source's
/// `drop-shadow(0 1px 1px / 0.12) drop-shadow(0 12px 16px / 0.3)`: a
/// drop-shadow takes the standard deviation, where a box-shadow takes twice it.
class BeuiCasinoTicketShadow extends CustomPainter {
  /// Creates the painter. Paint it behind the clipped ticket.
  const BeuiCasinoTicketShadow(this.tear);

  /// How far down the tear line sits. See [beuiCasinoTicketTear].
  final double tear;

  @override
  void paint(Canvas canvas, Size size) {
    final outline = BeuiCasinoTicketClipper(tear).getClip(size);
    for (final (dy, alpha, sigma) in const [
      (1.0, 0.12, 1.0),
      (12.0, 0.3, 16.0),
    ]) {
      canvas.drawPath(
        outline.shift(Offset(0, dy)),
        Paint()
          ..color = Colors.black.withValues(alpha: alpha)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, sigma),
      );
    }
  }

  @override
  bool shouldRepaint(BeuiCasinoTicketShadow oldDelegate) =>
      oldDelegate.tear != tear;
}
