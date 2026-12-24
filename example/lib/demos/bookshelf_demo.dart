import 'package:beui/beui.dart';
import 'package:flutter/material.dart';

/// Gallery route for [BeuiBookshelf], mirroring `bookshelf.preview.tsx`: ten
/// books, with Middlemarch open at first and a Sound switch.
Widget bookshelfDemo(BuildContext context) => const _BookshelfDemo();

const _books = <BeuiBookshelfBook>[
  BeuiBookshelfBook(
    id: 'walden',
    title: 'Walden',
    author: 'Henry David Thoreau',
    color: Color(0xFF5B6248),
    thickness: 38,
  ),
  BeuiBookshelfBook(
    id: 'meditations',
    title: 'Meditations',
    author: 'Marcus Aurelius',
    color: Color(0xFF2F3A4A),
    thickness: 34,
  ),
  BeuiBookshelfBook(
    id: 'art-of-war',
    title: 'The Art of War',
    author: 'Sun Tzu',
    color: Color(0xFFB5452F),
    thickness: 28,
  ),
  BeuiBookshelfBook(
    id: 'middlemarch',
    title: 'Middlemarch',
    author: 'George Eliot',
    color: Color(0xFFE3D7B8),
    thickness: 52,
  ),
  BeuiBookshelfBook(
    id: 'moby-dick',
    title: 'Moby-Dick',
    author: 'Herman Melville',
    color: Color(0xFF1F4E79),
    thickness: 48,
  ),
  BeuiBookshelfBook(
    id: 'frankenstein',
    title: 'Frankenstein',
    author: 'Mary Shelley',
    color: Color(0xFF3B3B3B),
    thickness: 36,
  ),
  BeuiBookshelfBook(
    id: 'the-prince',
    title: 'The Prince',
    author: 'Niccolò Machiavelli',
    color: Color(0xFFD9A93F),
    thickness: 30,
  ),
  BeuiBookshelfBook(
    id: 'leaves-of-grass',
    title: 'Leaves of Grass',
    author: 'Walt Whitman',
    color: Color(0xFF3F6B4F),
    thickness: 42,
  ),
  BeuiBookshelfBook(
    id: 'on-liberty',
    title: 'On Liberty',
    author: 'John Stuart Mill',
    color: Color(0xFF8A8174),
    thickness: 32,
  ),
  BeuiBookshelfBook(
    id: 'the-odyssey',
    title: 'The Odyssey',
    author: 'Homer',
    color: Color(0xFF7A3B2E),
    thickness: 46,
  ),
];

class _BookshelfDemo extends StatefulWidget {
  const _BookshelfDemo();

  @override
  State<_BookshelfDemo> createState() => _BookshelfDemoState();
}

class _BookshelfDemoState extends State<_BookshelfDemo> {
  bool _sound = true;

  @override
  Widget build(BuildContext context) {
    final colors = BeuiColors.resolve(context);
    final base = DefaultTextStyle.of(context).style;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 720),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              BeuiBookshelf(
                books: _books,
                defaultValue: 'middlemarch',
                sound: _sound,
              ),
              const SizedBox(height: 12),
              Text(
                'Click a book to pull it out. Arrow keys browse the shelf.',
                style: base.merge(
                  TextStyle(fontSize: 12, color: colors.mutedForeground),
                ),
              ),
              const SizedBox(height: 12),
              MergeSemantics(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    BeuiSwitch(
                      value: _sound,
                      onChanged: (value) => setState(() => _sound = value),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      'Sound',
                      style: base.merge(
                        TextStyle(fontSize: 14, color: colors.foreground),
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
}
