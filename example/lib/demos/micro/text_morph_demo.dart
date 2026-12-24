import 'package:beui/beui.dart';
import 'package:flutter/material.dart';

/// Gallery route for [BeuiTextMorph]. Press the word for the next one.
Widget textMorphDemo(BuildContext context) => const _TextMorphDemo();

class _TextMorphDemo extends StatefulWidget {
  const _TextMorphDemo();

  @override
  State<_TextMorphDemo> createState() => _TextMorphDemoState();
}

class _TextMorphDemoState extends State<_TextMorphDemo> {
  // Pairs that share letters, so the morph has something to keep.
  static const _words = [
    'Plan',
    'Planning',
    'Planned',
    'Ship',
    'Shipping',
    'Shipped',
  ];
  int _index = 0;

  @override
  Widget build(BuildContext context) {
    final colors = BeuiColors.resolve(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        BeuiTextMorph(
          _words[_index],
          style: TextStyle(
            fontSize: 30,
            height: 36 / 30,
            letterSpacing: -0.75,
            fontWeight: FontWeight.w500,
            color: colors.foreground,
          ),
        ),
        const SizedBox(height: 16),
        BeuiButton(
          variant: BeuiButtonVariant.secondary,
          size: BeuiButtonSize.sm,
          onPressed: () =>
              setState(() => _index = (_index + 1) % _words.length),
          child: const Text('Next word'),
        ),
      ],
    );
  }
}
