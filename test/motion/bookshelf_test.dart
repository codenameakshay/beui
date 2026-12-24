import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:beui/beui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support.dart';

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

class _Sounds extends BeuiSoundOutput {
  final List<BeuiSound> played = [];

  @override
  void play(BeuiSound sound, {required double volume, required double pitch}) =>
      played.add(sound);
}

Widget _shelf({
  List<BeuiBookshelfBook> books = _books,
  String? value,
  String? defaultValue,
  ValueChanged<String?>? onValueChange,
  double height = 300,
  bool sound = false,
  bool reduce = false,
  double width = 480,
  bool dark = false,
  Map<String, String>? labels,
}) => beuiTestApp(
  reduce: reduce,
  width: width,
  dark: dark,
  BeuiBookshelf(
    books: books,
    value: value,
    defaultValue: defaultValue,
    onValueChange: onValueChange,
    height: height,
    sound: sound,
    labels: labels,
  ),
);

/// Pumps in 16ms steps, the way a real frame clock does.
Future<void> _run(WidgetTester tester, int ms) async {
  for (var t = 0; t < ms; t += 16) {
    await tester.pump(const Duration(milliseconds: 16));
  }
}

ui.Tristate _toggled(WidgetTester tester, String label) =>
    find.semantics.byLabel(label).evaluate().single.flagsCollection.isToggled;

const _walden = 'Walden by Henry David Thoreau';
const _meditations = 'Meditations by Marcus Aurelius';
const _middlemarch = 'Middlemarch by George Eliot';
const _odyssey = 'The Odyssey by Homer';

/// Where a book's button sits on screen. The semantics rect is relative to its
/// parent, so the widget is measured instead.
double _leftOf(WidgetTester tester, String label) => tester
    .getTopLeft(
      find.byWidgetPredicate(
        (w) => w is Semantics && w.properties.label == label,
      ),
    )
    .dx;

void main() {
  testWidgets('each book is a named toggle that reports whether it is open', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(_shelf(defaultValue: 'middlemarch'));
    await _run(tester, 800);

    expect(find.semantics.byLabel('Bookshelf'), findsOneWidget);
    expect(_toggled(tester, _walden), ui.Tristate.isFalse);
    expect(_toggled(tester, _middlemarch), ui.Tristate.isTrue);
    final node = find.semantics.byLabel(_walden).evaluate().single;
    expect(node.flagsCollection.isButton, isTrue);
    expect(find.semantics.byLabel('Walden'), findsNothing);
    handle.dispose();
  });

  testWidgets('a tap pulls a book out, and a second tap puts it back', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    final changes = <String?>[];
    await tester.pumpWidget(_shelf(onValueChange: changes.add));
    await _run(tester, 800);

    tester.semantics.tap(find.semantics.byLabel(_walden));
    await _run(tester, 800);
    expect(_toggled(tester, _walden), ui.Tristate.isTrue);

    tester.semantics.tap(find.semantics.byLabel(_walden));
    await _run(tester, 800);
    expect(_toggled(tester, _walden), ui.Tristate.isFalse);
    expect(changes, ['walden', null]);
    handle.dispose();
  });

  testWidgets('a controlled shelf opens only when its value changes', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    final changes = <String?>[];
    await tester.pumpWidget(
      _shelf(value: 'walden', onValueChange: changes.add),
    );
    await _run(tester, 800);
    expect(_toggled(tester, _walden), ui.Tristate.isTrue);

    tester.semantics.tap(find.semantics.byLabel(_meditations));
    await _run(tester, 800);
    expect(changes, ['meditations']);
    // The parent did not take the change, so the shelf stays as it was.
    expect(_toggled(tester, _walden), ui.Tristate.isTrue);
    expect(_toggled(tester, _meditations), ui.Tristate.isFalse);
    handle.dispose();
  });

  testWidgets('a parent can open a book and close it again with null', (
    tester,
  ) async {
    String? open;
    late StateSetter set;
    await tester.pumpWidget(
      StatefulBuilder(
        builder: (context, setState) {
          set = setState;
          return _shelf(
            value: open,
            onValueChange: (id) => setState(() => open = id),
          );
        },
      ),
    );
    final handle = tester.ensureSemantics();
    await _run(tester, 200);
    tester.semantics.tap(find.semantics.byLabel(_walden));
    await _run(tester, 800);
    expect(_toggled(tester, _walden), ui.Tristate.isTrue);
    set(() => open = null);
    await _run(tester, 800);
    expect(_toggled(tester, _walden), ui.Tristate.isFalse);
    handle.dispose();
  });

  testWidgets('sound plays a pull, a push and one pull on a switch', (
    tester,
  ) async {
    final output = _Sounds();
    final before = BeuiSoundOutput.instance;
    BeuiSoundOutput.instance = output;
    addTearDown(() => BeuiSoundOutput.instance = before);
    await tester.pumpWidget(_shelf(sound: true));
    final handle = tester.ensureSemantics();
    await _run(tester, 200);
    for (final name in [_walden, _meditations, _meditations]) {
      tester.semantics.tap(find.semantics.byLabel(name));
      await _run(tester, 800);
    }
    expect(output.played.map((s) => s.name), [
      'Book pull',
      'Book pull',
      'Book push',
    ]);
    for (final sound in output.played) {
      final wav = sound.render(seed: 1);
      final samples = Int16List.sublistView(wav, 44, wav.length);
      final peak = samples.fold(0, (m, s) => math.max(m, s.abs()));
      expect(peak, inInclusiveRange(1500, 32000), reason: sound.name);
      expect(
        samples.skip(samples.length - 200).every((s) => s.abs() < 40),
        isTrue,
        reason: sound.name,
      );
    }
    handle.dispose();
  });

  testWidgets('keyboard: Tab, Enter opens, arrows move and keep one open, '
      'Escape closes', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(_shelf());
    await _run(tester, 800);

    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await _run(tester, 100);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await _run(tester, 800);
    expect(_toggled(tester, _walden), ui.Tristate.isTrue);

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await _run(tester, 800);
    // Browsing with a book open keeps one open: the next one is pulled out.
    expect(_toggled(tester, _meditations), ui.Tristate.isTrue);
    expect(_toggled(tester, _walden), ui.Tristate.isFalse);

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await _run(tester, 800);
    expect(_toggled(tester, _meditations), ui.Tristate.isFalse);
    handle.dispose();
  });

  testWidgets('keyboard: Space opens a book, and Home and End go to the ends', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(_shelf());
    await _run(tester, 800);

    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await _run(tester, 100);
    await tester.sendKeyEvent(LogicalKeyboardKey.end);
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await _run(tester, 800);
    expect(_toggled(tester, _odyssey), ui.Tristate.isTrue);

    // Home browses to the first book, which takes over the open slot.
    await tester.sendKeyEvent(LogicalKeyboardKey.home);
    await _run(tester, 800);
    expect(_toggled(tester, _walden), ui.Tristate.isTrue);

    // Enter on the open book puts it back.
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await _run(tester, 800);
    expect(_toggled(tester, _walden), ui.Tristate.isFalse);
    handle.dispose();
  });

  testWidgets('reduced motion opens a book in one frame', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(_shelf(reduce: true));
    await tester.pump();

    tester.semantics.tap(find.semantics.byLabel(_walden));
    await tester.pump();
    expect(_toggled(tester, _walden), ui.Tristate.isTrue);
    // Only the opacity fades run; nothing moves, and they finish quickly.
    await _run(tester, 400);
    expect(tester.hasRunningAnimations, isFalse);
    handle.dispose();
  });

  testWidgets('disposing while a book is mid turn is clean', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(_shelf());
    await _run(tester, 800);
    tester.semantics.tap(find.semantics.byLabel(_walden));
    await _run(tester, 120);

    await tester.pumpWidget(const SizedBox());
    await _run(tester, 400);
    expect(tester.takeException(), isNull);
    handle.dispose();
  });

  testWidgets('changing the value and the books mid animation is safe', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(_shelf());
    await _run(tester, 800);
    tester.semantics.tap(find.semantics.byLabel(_walden));
    await _run(tester, 100);

    await tester.pumpWidget(
      _shelf(books: _books.sublist(0, 5), height: 240, defaultValue: null),
    );
    await _run(tester, 100);
    await tester.pumpWidget(
      _shelf(books: _books.sublist(0, 5), height: 240, value: 'moby-dick'),
    );
    await _run(tester, 800);
    expect(tester.takeException(), isNull);
    expect(_toggled(tester, _walden), ui.Tristate.isFalse);
    handle.dispose();
  });

  testWidgets('a horizontal drag pans an overflowing shelf, and a vertical one '
      'scrolls the page', (tester) async {
    final handle = tester.ensureSemantics();
    final scroll = ScrollController();
    addTearDown(scroll.dispose);
    await tester.pumpWidget(
      beuiTestApp(
        width: 300,
        ListView(
          controller: scroll,
          children: const [
            SizedBox(height: 80),
            BeuiBookshelf(books: _books, defaultValue: 'middlemarch'),
            SizedBox(height: 1200),
          ],
        ),
      ),
    );
    await _run(tester, 800);

    final before = _leftOf(tester, _middlemarch);
    await tester.drag(find.byType(BeuiBookshelf), const Offset(-70, 0));
    await _run(tester, 800);
    final after = _leftOf(tester, _middlemarch);
    expect(after, lessThan(before));
    expect(scroll.offset, 0);

    await tester.drag(find.byType(BeuiBookshelf), const Offset(0, -120));
    await _run(tester, 800);
    expect(scroll.offset, greaterThan(0));
    handle.dispose();
  });

  testWidgets('a shelf that fits fills the width and hugs its height', (
    tester,
  ) async {
    await tester.pumpWidget(_shelf(books: _books.sublist(0, 3), width: 400));
    await _run(tester, 800);
    final size = tester.getSize(find.byType(BeuiBookshelf));
    expect(size.width, 400);
    // The height is the book plus 32px of room above and below it.
    expect(size.height, 300 + 64);
  });

  testWidgets('works at 360px, at text scale 2, right to left and in dark', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      beuiTestApp(
        width: 360,
        dark: true,
        Directionality(
          textDirection: TextDirection.rtl,
          child: Builder(
            builder: (context) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: const TextScaler.linear(2)),
              child: const BeuiBookshelf(
                books: _books,
                defaultValue: 'the-odyssey',
              ),
            ),
          ),
        ),
      ),
    );
    await _run(tester, 800);
    expect(tester.takeException(), isNull);
    expect(_toggled(tester, _odyssey), ui.Tristate.isTrue);
    handle.dispose();
  });

  testWidgets('labels replace the built-in strings', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      _shelf(
        books: _books.sublist(0, 1),
        labels: const {
          'label': 'Étagère',
          'bookWithAuthor': '{title}, par {author}',
        },
      ),
    );
    await _run(tester, 800);
    expect(find.semantics.byLabel('Étagère'), findsOneWidget);
    expect(
      find.semantics.byLabel('Walden, par Henry David Thoreau'),
      findsOneWidget,
    );
    handle.dispose();
  });
}
