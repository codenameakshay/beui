import 'package:beui/beui.dart';
import 'package:flutter/widgets.dart';

/// Gallery route for [BeuiBackToTop]. Scroll the list; the ring fills, and a
/// press scrolls it back to the top.
Widget backToTopDemo(BuildContext context) => const Center(
  widthFactor: 1,
  heightFactor: 1,
  child: SizedBox(width: 260, height: 260, child: _BackToTopDemo()),
);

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
    final colors = BeuiColors.resolve(context);
    Widget bar(double share, Color color) => FractionallySizedBox(
      widthFactor: share,
      alignment: Alignment.centerLeft,
      child: Container(
        height: 8,
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(4),
        ),
      ),
    );
    return Stack(
      children: [
        Positioned.fill(
          child: Container(
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              border: Border.all(color: colors.border),
              borderRadius: BorderRadius.circular(16),
            ),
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
                      border: Border.all(color: colors.border),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        bar(0.6 + (row * 37 % 40) / 100, colors.muted),
                        const SizedBox(height: 6),
                        bar(1 / 3, colors.muted.withValues(alpha: 0.6)),
                      ],
                    ),
                  ),
                ],
              ),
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
