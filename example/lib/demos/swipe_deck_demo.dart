// Until BeuiSwipeDeck is exported from beui.dart, the demo reaches into src.
// ignore: implementation_imports
import 'package:beui/src/motion/swipe_deck.dart';
import 'package:flutter/material.dart';

/// Gallery route for [BeuiSwipeDeck], mirroring `swipe-deck.preview.tsx`: four
/// stays to pass or like, with sound on.
///
/// The upstream preview loads four photographs. This repo ships no photos, so
/// each scene is painted in the same palette, and the caption sits on the same
/// dark-to-clear gradient over it.
Widget swipeDeckDemo(BuildContext context) => const Center(
  child: Padding(
    padding: EdgeInsets.symmetric(horizontal: 16, vertical: 24),
    child: BeuiSwipeDeck<_Stay>(
      items: _stays,
      sound: true,
      cardBuilder: _stayCard,
    ),
  ),
);

class _Stay implements BeuiSwipeDeckItem {
  const _Stay({
    required this.id,
    required this.label,
    required this.place,
    required this.price,
    required this.sky,
    required this.ground,
  });

  @override
  final String id;

  @override
  final String label;

  final String place;
  final String price;
  final List<Color> sky;
  final Color ground;
}

const _stays = <_Stay>[
  _Stay(
    id: 'lake-cabin',
    label: 'Lake Cabin',
    place: 'Lofoten, Norway',
    price: r'$180 night',
    sky: [Color(0xFFF6C58F), Color(0xFFE38A78)],
    ground: Color(0xFF2E4A5C),
  ),
  _Stay(
    id: 'studio-loft',
    label: 'Studio Loft',
    place: 'Lisbon, Portugal',
    price: r'$95 night',
    sky: [Color(0xFFBFE3F5), Color(0xFFF7F1E6)],
    ground: Color(0xFFB9A58A),
  ),
  _Stay(
    id: 'concrete-house',
    label: 'Concrete House',
    place: 'Valencia, Spain',
    price: r'$240 night',
    sky: [Color(0xFFD9DEE3), Color(0xFF9AA5AF)],
    ground: Color(0xFF5E6870),
  ),
  _Stay(
    id: 'valley-retreat',
    label: 'Valley Retreat',
    place: 'Dolomites, Italy',
    price: r'$160 night',
    sky: [Color(0xFF9FD4E6), Color(0xFFD8ECD0)],
    ground: Color(0xFF4F7A47),
  ),
];

Widget _stayCard(BuildContext context, _Stay stay) => Stack(
  fit: StackFit.expand,
  children: [
    CustomPaint(painter: _ScenePainter(stay)),
    Positioned(
      left: 0,
      right: 0,
      bottom: 0,
      child: DecoratedBox(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.bottomCenter,
            end: Alignment.topCenter,
            colors: [Color(0xB3000000), Color(0x00000000)],
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 40, 12, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                stay.label,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFFFFFFFF),
                ),
              ),
              Text(
                '${stay.place} · ${stay.price}',
                style: const TextStyle(
                  fontSize: 12,
                  color: Color(0xCCFFFFFF),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  ],
);

/// A sky, a far ridge and a near shore, enough to read as a place.
class _ScenePainter extends CustomPainter {
  const _ScenePainter(this.stay);

  final _Stay stay;

  @override
  void paint(Canvas canvas, Size size) {
    final sky = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: stay.sky,
      ).createShader(Offset.zero & size);
    canvas.drawRect(Offset.zero & size, sky);

    final ridge = Path()
      ..moveTo(0, size.height * 0.55)
      ..lineTo(size.width * 0.28, size.height * 0.36)
      ..lineTo(size.width * 0.5, size.height * 0.5)
      ..lineTo(size.width * 0.74, size.height * 0.3)
      ..lineTo(size.width, size.height * 0.52)
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(
      ridge,
      Paint()..color = stay.ground.withValues(alpha: 0.55),
    );

    final shore = Path()
      ..moveTo(0, size.height * 0.7)
      ..quadraticBezierTo(
        size.width * 0.5,
        size.height * 0.62,
        size.width,
        size.height * 0.72,
      )
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(shore, Paint()..color = stay.ground);
  }

  @override
  bool shouldRepaint(covariant _ScenePainter oldDelegate) =>
      oldDelegate.stay != stay;
}
