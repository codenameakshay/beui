import 'package:beui/src/motion/micro/back_to_top.dart';
import 'package:flutter/widgets.dart';

/// Gallery route for [BeuiBackToTop]. Scroll the list; the ring fills, and a
/// press scrolls it back to the top.
Widget backToTopDemo(BuildContext context) =>
    const SizedBox(width: 260, height: 260, child: _BackToTopDemo());

class _BackToTopDemo extends StatefulWidget {
  const _BackToTopDemo();

  @override
  State<_BackToTopDemo> createState() => _BackToTopDemoState();
}

class _BackToTopDemoState extends State<_BackToTopDemo> {
  final ScrollController _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        Positioned.fill(
          child: ListView.separated(
            controller: _scroll,
            padding: const EdgeInsets.all(12),
            itemCount: 16,
            separatorBuilder: (_, _) => const SizedBox(height: 10),
            itemBuilder: (context, row) => Row(
              children: [
                Container(
                  width: 28,
                  height: 28,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: const Color(0x1A000000)),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Container(
                    height: 8,
                    width: 60.0 + (row * 37) % 40,
                    decoration: BoxDecoration(
                      color: const Color(0x1A000000),
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        Positioned(
          right: 12,
          bottom: 12,
          child: BeuiBackToTop(
            controller: _scroll,
            threshold: 120,
            sound: true,
          ),
        ),
      ],
    );
  }
}
