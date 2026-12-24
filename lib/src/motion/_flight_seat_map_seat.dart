part of 'flight_seat_map.dart';

/// One seat: a cushion on the floor, a seatback that stands up, and the head
/// of whoever sits there. Geometry is the source's, in logical pixels.

const Color _white = Color(0xFFFFFFFF);
const Color _black = Color(0xFF000000);
const Color _screenOff = Color(0xFF16181D);
const Color _screenBlank = Color(0xFF0A0C10);

/// Hair and skin, cycled per seat so the cabin looks lived in.
const List<Color> _hairColours = [
  Color(0xFF2F2A26),
  Color(0xFF5B4030),
  Color(0xFFA7804F),
  Color(0xFF8F8F8F),
  Color(0xFF1F1F1F),
  Color(0xFF6E3B2A),
];
const List<Color> _skinTones = [
  Color(0xFFE3B48F),
  Color(0xFFC68D64),
  Color(0xFF8D5A3B),
  Color(0xFFF0C9A8),
  Color(0xFF5F3A26),
];

/// CSS `rounded-full` on a w×h box: each corner is an ellipse of w/2 by h/2.
BorderRadius _pill(double w, double h) =>
    BorderRadius.all(Radius.elliptical(w / 2, h / 2));

/// Box-shadow blur as a Flutter `blurRadius`, from the CSS blur in px: CSS
/// box-shadow blur is two standard deviations, Flutter's blurRadius maps to one.
double _boxBlur(double cssPx) => (cssPx / 2 - 0.5) / 0.57735;

enum _SeatState { available, taken, mine, other }

/// The seat as the source draws it: a 58×52 box whose children may overflow
/// it, since the seatback stands above the box.
class _SeatVisual extends StatelessWidget {
  const _SeatVisual({
    required this.seat,
    required this.pal,
    required this.state,
    required this.holder,
    required this.risen,
    required this.introDelay,
    required this.reduce,
    required this.focusVisible,
  });

  final _Seat seat;
  final _Palette pal;
  final _SeatState state;

  /// Initials of the passenger in this seat, or null.
  final String? holder;

  /// True once the intro has started: the seatbacks stand up.
  final bool risen;

  /// Seconds before this seat's back rises in the intro, or null outside it.
  final double? introDelay;
  final bool reduce;
  final bool focusVisible;

  @override
  Widget build(BuildContext context) {
    final fabric = switch (state) {
      _SeatState.taken => pal.taken,
      _SeatState.mine => pal.primary,
      _ => pal.fabric(seat.type),
    };
    final mine = state == _SeatState.mine;
    // Your own seat reclines a little.
    final upright = mine ? -102.0 : -90.0;
    final delay = introDelay == null
        ? Duration.zero
        : Duration(microseconds: (introDelay! * 1e6).round());
    final motion = introDelay != null ? beuiSpringPanel : beuiSpringSwap;

    return SizedBox(
      width: _seatW,
      height: _seatD,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          // Soft shadow the seat casts on the floor.
          Positioned(
            left: 2,
            right: 2,
            top: 6,
            bottom: -3,
            child: CustomPaint(
              painter: _SoftBoxPainter(
                color: const Color(0x4D000000),
                sigma: beuiBlurSigma(3),
                radius: 10,
              ),
            ),
          ),
          // Cushion, on the floor, with its stitched seam.
          Positioned(
            left: 5,
            right: 5,
            top: 3,
            bottom: 2,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      _mix(fabric, 0.78, _white),
                      fabric,
                      _mix(fabric, 0.82, _black),
                    ],
                    stops: const [0, 0.6, 1],
                  ),
                ),
                child: Stack(
                  children: [
                    Positioned(
                      left: 4,
                      right: 4,
                      top: 47 * 0.38,
                      height: 1,
                      child: const ColoredBox(color: Color(0x26000000)),
                    ),
                    Positioned(
                      left: 4,
                      right: 4,
                      top: 2,
                      height: 1,
                      child: const ColoredBox(color: Color(0x66FFFFFF)),
                    ),
                  ],
                ),
              ),
            ),
          ),
          // A ring spreads across the floor when a passenger lands in the seat.
          if (mine && !reduce)
            Positioned.fill(
              child: IgnorePointer(
                child: _SeatRing(key: ValueKey(holder), color: pal.primary),
              ),
            ),
          // Armrests, raised off the floor.
          Positioned(
            left: 0,
            top: 6,
            bottom: 1,
            width: 6,
            child: Transform(
              transform: Matrix4.translationValues(0, 0, 10),
              child: _Armrest(pal: pal),
            ),
          ),
          Positioned(
            right: 0,
            top: 6,
            bottom: 1,
            width: 6,
            child: Transform(
              transform: Matrix4.translationValues(0, 0, 10),
              child: _Armrest(pal: pal),
            ),
          ),
          // Seatback, standing at the cushion's rear edge, with the head behind.
          Positioned(
            left: 1,
            right: 1,
            bottom: 0,
            height: _backH + _peek,
            child: MicroTween(
              target: risen ? upright : 0,
              motion: motion,
              delay: delay,
              reduce: reduce,
              builder: (context, angle) => Transform(
                alignment: Alignment.bottomCenter,
                transform: Matrix4.rotationX(angle * math.pi / 180),
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    if (state == _SeatState.taken)
                      Positioned(
                        left: (_seatW - 2) / 2 - (_head + 6) / 2,
                        top: 0,
                        width: _head + 6,
                        height: _head,
                        child: _StrangerHead(seed: _hash(seat.id)),
                      ),
                    Positioned(
                      left: (_seatW - 2) / 2 - _head / 2,
                      top: 0,
                      width: _head,
                      height: _head,
                      child: _HolderBadge(
                        initials: holder,
                        mine: mine,
                        pal: pal,
                        reduce: reduce,
                      ),
                    ),
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      height: _backH,
                      child: _Shell(
                        fabric: fabric,
                        premium: seat.type == BeuiSeatType.premium,
                        lit: mine,
                        pal: pal,
                        focusVisible: focusVisible,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// A ring that spreads from the seat's floor: opacity .9 to 0 and scale .7 to
/// 1.9 over 0.7s on `EASE_OUT`, played once when it mounts.
class _SeatRing extends StatelessWidget {
  const _SeatRing({required this.color, super.key});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: 1),
      duration: const Duration(milliseconds: 700),
      curve: beuiEaseOut,
      builder: (context, t, _) => Transform.scale(
        scale: 0.7 + 1.2 * t,
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: color.withValues(alpha: color.a * 0.9 * (1 - t)),
              width: 2,
            ),
          ),
        ),
      ),
    );
  }
}

/// A blurred box, for `filter: blur()` on a plain shape. It blurs as it paints,
/// so it needs no layer.
class _SoftBoxPainter extends CustomPainter {
  const _SoftBoxPainter({
    required this.color,
    required this.sigma,
    required this.radius,
  });

  final Color color;
  final double sigma;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final corner = math.min(radius, size.shortestSide / 2);
    canvas.drawRRect(
      RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(corner)),
      Paint()
        ..color = color
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, sigma),
    );
  }

  @override
  bool shouldRepaint(_SoftBoxPainter old) =>
      old.color != color || old.sigma != sigma || old.radius != radius;
}

/// A raised armrest: a padded top with a darker cap at the front.
class _Armrest extends StatelessWidget {
  const _Armrest({required this.pal});

  final _Palette pal;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: _pill(6, 45),
        gradient: LinearGradient(
          colors: [
            _mix(pal.foreground, 0.34, pal.background),
            _mix(pal.foreground, 0.52, pal.background),
            _mix(pal.foreground, 0.30, pal.background),
          ],
          stops: const [0, 0.5, 1],
        ),
        boxShadow: const [
          BoxShadow(
            color: Color(0x4D000000),
            blurRadius: 1.732,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: _pill(6, 45),
        child: const Stack(
          children: [
            Positioned(
              left: 0,
              right: 0,
              top: 0,
              height: 9,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: Color(0x59000000),
                  borderRadius: BorderRadius.all(Radius.elliptical(3, 4.5)),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The seatback's shell: the moulded backrest, the screen, the tray table and
/// the seat pocket, plus the focus ring and the glow of your own seat.
class _Shell extends StatelessWidget {
  const _Shell({
    required this.fabric,
    required this.premium,
    required this.lit,
    required this.pal,
    required this.focusVisible,
  });

  final Color fabric;
  final bool premium;
  final bool lit;
  final _Palette pal;
  final bool focusVisible;

  static const _radius = BorderRadius.only(
    topLeft: Radius.circular(14),
    topRight: Radius.circular(14),
    bottomLeft: Radius.circular(4),
    bottomRight: Radius.circular(4),
  );

  @override
  Widget build(BuildContext context) {
    return Stack(
      clipBehavior: Clip.none,
      children: [
        AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          decoration: BoxDecoration(
            borderRadius: _radius,
            boxShadow: lit
                ? [
                    BoxShadow(
                      color: pal.primary.withValues(alpha: 0.5),
                      blurRadius: _boxBlur(20),
                    ),
                  ]
                : const [],
          ),
          child: CustomPaint(
            size: const Size(_seatW - 2, _backH),
            painter: _SeatBackPainter(
              fabric: fabric,
              plastic: _mix(fabric, 0.38, pal.background),
              primary: pal.primary,
              premium: premium,
              lit: lit,
            ),
          ),
        ),
        if (focusVisible)
          // Two pixels of background, then a two-pixel ring outside the seatback.
          Positioned(
            left: -4,
            top: -4,
            right: -4,
            bottom: -4,
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: const BorderRadius.only(
                    topLeft: Radius.circular(18),
                    topRight: Radius.circular(18),
                    bottomLeft: Radius.circular(8),
                    bottomRight: Radius.circular(8),
                  ),
                  border: Border.all(color: pal.focusRing, width: 2),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// Paints the seatback's SVG, element for element, in the source's own
/// coordinates: a 56 by 46 box.
class _SeatBackPainter extends CustomPainter {
  _SeatBackPainter({
    required this.fabric,
    required this.plastic,
    required this.primary,
    required this.premium,
    required this.lit,
  });

  final Color fabric;
  final Color plastic;
  final Color primary;
  final bool premium;
  final bool lit;

  static const double _w = _seatW - 2;
  static const double _h = _backH;
  static const double _mid = _w / 2;

  // The source's path data, filled in for the seatback's
  // dimensions and parsed once for every seat.
  static final Path _backrest = beuiSvgPath(
    'M3.5 $_h L2 13 C2 4.5 7.5 1 15 1 L${_w - 15} 1 '
    'C${_w - 7.5} 1 ${_w - 2} 4.5 ${_w - 2} 13 L${_w - 3.5} $_h Z',
  );
  static final Path _shell = beuiSvgPath(
    'M6 $_h L5 18 C5 14.5 7.5 13 11 13 L${_w - 11} 13 '
    'C${_w - 7.5} 13 ${_w - 5} 14.5 ${_w - 5} 18 L${_w - 6} $_h Z',
  );
  static final Path _headrest = beuiSvgPath(
    'M${_mid - 19} 4.5 C${_mid - 19} 2.8 ${_mid - 17.5} 2 ${_mid - 15} 2 '
    'L${_mid + 15} 2 C${_mid + 17.5} 2 ${_mid + 19} 2.8 ${_mid + 19} 4.5 '
    'L${_mid + 19} 9.5 C${_mid + 19} 11.5 ${_mid + 17.5} 12 ${_mid + 15.5} 11.5 '
    'L${_mid + 12} 10.5 L${_mid - 12} 10.5 L${_mid - 15.5} 11.5 '
    'C${_mid - 17.5} 12 ${_mid - 19} 11.5 ${_mid - 19} 9.5 Z',
  );
  static final Path _sheen = beuiSvgPath(
    'M4.5 12 C4.5 5.5 9 3 15 3 L${_w - 15} 3 C${_w - 9} 3 ${_w - 4.5} 5.5 ${_w - 4.5} 12',
  );
  static final Path _shellLip = beuiSvgPath(
    'M5.5 16.5 C5.5 14.5 8 13.5 11 13.5 L${_w - 11} 13.5 '
    'C${_w - 8} 13.5 ${_w - 5.5} 14.5 ${_w - 5.5} 16.5',
  );
  static final Path _glare = beuiSvgPath(
    'M${_mid - 6} 27.2 L${_mid + 1.5} 17.8 L${_mid + 4.5} 17.8 L${_mid - 3} 27.2 Z',
  );
  static final Path _pocketFront = beuiSvgPath(
    'M${_mid - 15} ${_h - 4.5} Q$_mid ${_h - 2.5} ${_mid + 15} ${_h - 4.5}',
  );
  static final Path _pocketBack = beuiSvgPath(
    'M${_mid - 15} ${_h - 3.5} Q$_mid ${_h - 1.5} ${_mid + 15} ${_h - 3.5}',
  );

  Shader _vertical(Rect bounds, List<Color> colors, List<double> stops) =>
      LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: colors,
        stops: stops,
      ).createShader(bounds);

  Shader _sides(Rect bounds) => LinearGradient(
    colors: const [
      Color(0x4D000000),
      Color(0x00000000),
      Color(0x00000000),
      Color(0x4D000000),
    ],
    stops: const [0, 0.14, 0.86, 1],
  ).createShader(bounds);

  @override
  void paint(Canvas canvas, Size size) {
    final whiteFill = Paint()..style = PaintingStyle.fill;
    Paint fill(Color c) => Paint()
      ..style = PaintingStyle.fill
      ..color = c;
    Paint stroke(Color c, double width) => Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = width
      ..color = c;

    // Upholstered backrest: the fabric gradient, then its side shading.
    final backPath = _backrest;
    final backBounds = backPath.getBounds();
    canvas.drawPath(
      backPath,
      whiteFill
        ..shader = _vertical(
          backBounds,
          [_mix(fabric, 0.75, _white), fabric, _mix(fabric, 0.62, _black)],
          const [0, 0.3, 1],
        ),
    );
    canvas.drawPath(backPath, whiteFill..shader = _sides(backBounds));
    whiteFill.shader = null;

    // Light catching the top of the backrest.
    canvas.drawPath(_sheen, stroke(_white.withValues(alpha: 0.4), 1));

    // Headrest, its stitched edge and its cover.
    canvas.drawPath(_headrest, fill(_mix(fabric, 0.88, _white)));
    canvas.drawPath(_headrest, stroke(_black.withValues(alpha: 0.18), 0.75));
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(_mid - 11, 3.4, 22, 6),
        const Radius.circular(2),
      ),
      fill(_white.withValues(alpha: premium ? 0.92 : 0.55)),
    );

    // Moulded shell with a lip along its top.
    final shellPath = _shell;
    final shellBounds = shellPath.getBounds();
    canvas.drawPath(
      shellPath,
      whiteFill
        ..shader = _vertical(
          shellBounds,
          [_mix(plastic, 0.86, _white), _mix(plastic, 0.78, _black)],
          const [0, 1],
        ),
    );
    canvas.drawPath(shellPath, whiteFill..shader = _sides(shellBounds));
    whiteFill.shader = null;
    canvas.drawPath(_shellLip, stroke(_white.withValues(alpha: 0.3), 1));

    // Screen in its bezel: dark with a glare, or lit for the seat you picked.
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(_mid - 10.5, 16, 21, 13),
        const Radius.circular(2.4),
      ),
      fill(_screenOff),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(_mid - 10.5, 16, 21, 13),
        const Radius.circular(2.4),
      ),
      stroke(_black.withValues(alpha: 0.35), 0.75),
    );
    if (lit) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(_mid - 9, 17.4, 18, 10.2),
          const Radius.circular(1.4),
        ),
        fill(primary),
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(_mid - 9, 17.4, 18, 4),
          const Radius.circular(1.4),
        ),
        fill(_white.withValues(alpha: 0.25)),
      );
    } else {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(_mid - 9, 17.4, 18, 10.2),
          const Radius.circular(1.4),
        ),
        fill(_screenBlank),
      );
      canvas.drawPath(_glare, fill(_white.withValues(alpha: 0.09)));
    }

    // Stowed tray table and its latch.
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(_mid - 16, 31, 32, 8.5),
        const Radius.circular(2),
      ),
      fill(_black.withValues(alpha: 0.07)),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(_mid - 16, 31, 32, 8.5),
        const Radius.circular(2),
      ),
      stroke(_black.withValues(alpha: 0.24), 0.75),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(_mid - 3.5, 30, 7, 2.6),
        const Radius.circular(1),
      ),
      fill(_black.withValues(alpha: 0.5)),
    );

    // Seat pocket.
    canvas.drawPath(_pocketFront, stroke(_black.withValues(alpha: 0.28), 0.9));
    canvas.drawPath(_pocketBack, stroke(_white.withValues(alpha: 0.18), 0.75));
  }

  @override
  bool shouldRepaint(_SeatBackPainter old) =>
      old.fabric != fabric ||
      old.plastic != plastic ||
      old.primary != primary ||
      old.premium != premium ||
      old.lit != lit;
}

/// A traveller already seated, seen from behind: hair and a little of each
/// ear.
class _StrangerHead extends StatelessWidget {
  const _StrangerHead({required this.seed});

  final int seed;

  @override
  Widget build(BuildContext context) {
    final hair = _hairColours[seed % _hairColours.length];
    final skin = _skinTones[(seed >> 3) % _skinTones.length];
    // CSS `rounded-[46%_46%_42%_42%]` on the 25px-square inner box.
    const box = _head;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned(
          left: 0,
          top: _head * 0.44,
          width: 7,
          height: 7,
          child: DecoratedBox(
            decoration: BoxDecoration(color: skin, shape: BoxShape.circle),
          ),
        ),
        Positioned(
          right: 0,
          top: _head * 0.44,
          width: 7,
          height: 7,
          child: DecoratedBox(
            decoration: BoxDecoration(color: skin, shape: BoxShape.circle),
          ),
        ),
        Positioned(
          left: 3,
          right: 3,
          top: 0,
          bottom: 0,
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.only(
                topLeft: Radius.elliptical(box * 0.46, box * 0.46),
                topRight: Radius.elliptical(box * 0.46, box * 0.46),
                bottomLeft: Radius.elliptical(box * 0.42, box * 0.42),
                bottomRight: Radius.elliptical(box * 0.42, box * 0.42),
              ),
              gradient: RadialGradient(
                center: const Alignment(0, -0.44),
                radius: 0.876,
                colors: [
                  _mix(hair, 0.72, _white),
                  hair,
                  _mix(hair, 0.8, _black),
                ],
                stops: const [0, 0.62, 1],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// The passenger's initials over the seat, rising in on `SPRING_SWAP` and
/// dropping out on `EASE_OUT`. A seat with nobody in it shows nothing.
class _HolderBadge extends StatelessWidget {
  const _HolderBadge({
    required this.initials,
    required this.mine,
    required this.pal,
    required this.reduce,
  });

  final String? initials;
  final bool mine;
  final _Palette pal;
  final bool reduce;

  static const _exit = CurvedMotion(Duration(milliseconds: 160), beuiEaseOut);
  static const _reduced = CurvedMotion(
    Duration(milliseconds: 150),
    beuiEaseOut,
  );

  Widget _face(double progress, {required bool leaving}) {
    final text = initials;
    if (text == null) return const SizedBox.square(dimension: _head);
    // Faded by its colours: an Opacity would put the head in its own layer.
    final shown = reduce ? progress.clamp(0.0, 1.0) : 1.0;
    Color fade(Color color) => color.withValues(alpha: color.a * shown);
    final badge = Container(
      width: _head,
      height: _head,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: fade(mine ? pal.background : pal.primary),
        boxShadow: mine
            ? [BoxShadow(color: fade(pal.primary), spreadRadius: 2)]
            : const [],
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 9,
          fontWeight: FontWeight.w700,
          height: 1,
          color: fade(mine ? pal.primary : pal.primaryForeground),
        ),
      ),
    );
    if (reduce) return badge;
    return Transform.translate(
      offset: Offset(0, (1 - progress) * (_head + 4)),
      child: badge,
    );
  }

  @override
  Widget build(BuildContext context) {
    return MicroSwitch(
      id: initials ?? '',
      enter: reduce ? _reduced : beuiSpringSwap,
      exit: reduce ? _reduced : _exit,
      face: (p) => _face(p, leaving: false),
      leave: (p) => _face(p, leaving: true),
    );
  }
}

/// The in-view probe: fires once when [amount] of the stage is inside the
/// viewport. It reads geometry in paint, never in build.
class _InViewProbe extends SingleChildRenderObjectWidget {
  const _InViewProbe({
    required this.amount,
    required this.enabled,
    required this.screen,
    required this.scrollable,
    required this.onInView,
    required super.child,
  });

  final double amount;
  final bool enabled;
  final Size screen;
  final BuildContext? scrollable;
  final VoidCallback onInView;

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderInViewProbe(
    amount: amount,
    enabled: enabled,
    screen: screen,
    scrollable: scrollable,
    onInView: onInView,
  );

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderInViewProbe renderObject,
  ) {
    renderObject
      ..amount = amount
      ..enabled = enabled
      ..screen = screen
      ..scrollable = scrollable
      ..onInView = onInView;
  }
}

class _RenderInViewProbe extends RenderProxyBox {
  _RenderInViewProbe({
    required this.amount,
    required this.enabled,
    required this.screen,
    required this.scrollable,
    required this.onInView,
  });

  double amount;
  bool enabled;
  Size screen;
  BuildContext? scrollable;
  VoidCallback onInView;
  bool _fired = false;

  @override
  void paint(PaintingContext context, Offset offset) {
    super.paint(context, offset);
    if (!enabled || _fired || !attached || !hasSize) return;
    final box = localToGlobal(Offset.zero) & size;
    if (box.isEmpty) return;
    var viewport = Offset.zero & screen;
    final viewportBox = scrollable?.findRenderObject();
    if (viewportBox is RenderBox &&
        viewportBox.attached &&
        viewportBox.hasSize) {
      viewport = viewportBox.localToGlobal(Offset.zero) & viewportBox.size;
    }
    final visible = box.intersect(viewport);
    if (visible.isEmpty) return;
    final fraction =
        (visible.width * visible.height) / (box.width * box.height);
    if (fraction >= amount) {
      _fired = true;
      SchedulerBinding.instance.addPostFrameCallback((_) => onInView());
    }
  }
}

/// Lays its child out flat at [planeSize] and paints it through [matrix], which
/// maps the child's coordinates into this box's: the floor's tilt and fit, its
/// place in the stage, and the camera, all in one.
///
/// Hit testing cannot use a `RenderTransform` here. It inverts the matrix with
/// z taken as zero, and a tilted plane has depth, so taps on the far rows would
/// land on the wrong seats. This box solves the mapping exactly instead.
class _PerspectivePlane extends SingleChildRenderObjectWidget {
  const _PerspectivePlane({
    required this.matrix,
    required this.planeSize,
    required super.child,
  });

  final Matrix4 matrix;
  final Size planeSize;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderPerspectivePlane(matrix: matrix, planeSize: planeSize);

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderPerspectivePlane renderObject,
  ) {
    renderObject
      ..matrix = matrix
      ..planeSize = planeSize;
  }
}

class _RenderPerspectivePlane extends RenderProxyBox {
  _RenderPerspectivePlane({required this._matrix, required this._planeSize});

  Matrix4 _matrix;
  Size _planeSize;

  set matrix(Matrix4 value) {
    _matrix = value;
    markNeedsPaint();
  }

  set planeSize(Size value) {
    if (value == _planeSize) return;
    _planeSize = value;
    markNeedsLayout();
  }

  @override
  void performLayout() {
    size = constraints.biggest;
    child?.layout(BoxConstraints.tight(_planeSize));
  }

  @override
  void applyPaintTransform(RenderBox child, Matrix4 transform) {
    transform.multiply(_matrix);
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final painted = child;
    if (painted == null) return;
    context.pushTransform(
      needsCompositing,
      offset,
      _matrix,
      (context, offset) => context.paintChild(painted, offset),
    );
  }

  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) {
    if (!size.contains(position)) return false;
    final local = _planePoint(position);
    if (local == null) return false;
    return child?.hitTest(result, position: local) ?? false;
  }

  /// The plane point (z = 0) that [point] shows, from the projection
  /// `(X, Y) / W` of `M · (u, v, 0, 1)`: two linear equations in u and v.
  Offset? _planePoint(Offset point) {
    final m = _matrix;
    final a = point.dx * m.entry(3, 0) - m.entry(0, 0);
    final b = point.dx * m.entry(3, 1) - m.entry(0, 1);
    final e = -(point.dx * m.entry(3, 3) - m.entry(0, 3));
    final c = point.dy * m.entry(3, 0) - m.entry(1, 0);
    final d = point.dy * m.entry(3, 1) - m.entry(1, 1);
    final f = -(point.dy * m.entry(3, 3) - m.entry(1, 3));
    final det = a * d - b * c;
    if (det.abs() < 1e-12) return null;
    return Offset((e * d - b * f) / det, (a * f - e * c) / det);
  }
}
