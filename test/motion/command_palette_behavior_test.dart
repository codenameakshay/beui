// The palette's search ranking, highlight, controlled use and accessibility.
import 'package:beui/beui.dart';
import 'package:beui/src/motion/_command_search.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

BeuiCommandItem _item(
  String id,
  String label,
  List<String> picked, {
  String? group,
  List<String> keywords = const [],
}) => BeuiCommandItem(
  id: id,
  label: label,
  group: group,
  keywords: keywords,
  onSelect: () => picked.add(id),
);

List<BeuiCommandItem> _commands(List<String> picked) => [
  _item('sort', 'Sortable list', picked, group: 'Lists'),
  _item('table', 'Table', picked, group: 'Data'),
  _item('tabs', 'Tabs', picked, group: 'Navigation'),
  _item('theme', 'Toggle theme', picked, group: 'Settings'),
];

/// A palette its owner opens and closes.
class _Owner extends StatefulWidget {
  const _Owner({required this.items, this.refuse = false, super.key});

  final List<BeuiCommandItem> items;
  final bool refuse;

  @override
  State<_Owner> createState() => _OwnerState();
}

class _OwnerState extends State<_Owner> {
  bool open = false;
  final asked = <bool>[];

  void show(bool value) => setState(() => open = value);

  @override
  Widget build(BuildContext context) => BeuiCommandPalette(
    items: widget.items,
    open: open,
    onOpenChange: (value) {
      asked.add(value);
      if (!widget.refuse) setState(() => open = value);
    },
  );
}

Widget _app(Widget child, {double textScale = 1}) => MaterialApp(
  theme: ThemeData.light().copyWith(extensions: [BeuiColors.light()]),
  builder: (context, child) => MediaQuery(
    data: MediaQuery.of(
      context,
    ).copyWith(textScaler: TextScaler.linear(textScale)),
    child: child!,
  ),
  home: Scaffold(body: child),
);

final _highlight = find.byKey(const ValueKey('beui-command-palette-highlight'));

Finder _row(String id) => find.byKey(ValueKey('beui-command-row-$id'));

Future<_OwnerState> _open(
  WidgetTester tester,
  List<BeuiCommandItem> items, {
  bool refuse = false,
}) async {
  final key = GlobalKey<_OwnerState>();
  await tester.pumpWidget(_app(_Owner(key: key, items: items, refuse: refuse)));
  key.currentState!.show(true);
  await tester.pumpAndSettle();
  return key.currentState!;
}

void main() {
  group('search', () {
    List<String> search(String query, List<BeuiCommandItem> items) => [
      for (final item in beuiSearchCommands(
        items,
        query,
        label: (item) => item.label,
        group: (item) => item.group,
        keywords: (item) => item.keywords,
      ))
        item.id,
    ];

    test('matches word starts, never the middle of a word', () {
      expect(search('tab', _commands([])), ['table', 'tabs']);
    });

    test('an exact name ranks first, and ties keep their order', () {
      final items = [
        _item('a', 'Tabs settings', []),
        _item('b', 'Tabs', []),
        _item('c', 'Tabs layout', []),
      ];
      expect(search('tabs', items), ['b', 'a', 'c']);
    });

    test('a description only matches when nothing else does', () {
      final items = [
        _item('swap', 'Swap', []),
        _item('x', 'Exchange', [], keywords: ['lets people swap one for two']),
      ];
      expect(search('swap', items), ['swap']);
      expect(search('people', items), ['x']);
    });

    test('ignores case, accents and camel case, and needs every word', () {
      final items = [_item('a', 'Café OtpInput', [])];
      expect(search('cafe otp', items), ['a']);
      expect(search('cafe nothing', items), isEmpty);
      expect(search('  ', items), ['a']);
    });
  });

  testWidgets('typing puts the highlight back on the first match', (
    tester,
  ) async {
    final picked = <String>[];
    await _open(tester, _commands(picked));
    for (var i = 0; i < 2; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    }
    await tester.pumpAndSettle();
    expect(tester.getCenter(_highlight).dy, tester.getCenter(_row('tabs')).dy);

    // Tabs is still listed, but Table is now first and is the aim.
    await tester.enterText(find.byType(TextField), 'tab');
    await tester.pump();
    // At once: it does not fly across the filtered list.
    expect(tester.getCenter(_highlight).dy, tester.getCenter(_row('table')).dy);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(picked, ['table']);
  });

  testWidgets('an owner that reopens it gets a clean search', (tester) async {
    final owner = await _open(tester, _commands([]));
    await tester.enterText(find.byType(TextField), 'theme');
    await tester.pumpAndSettle();
    owner.show(false);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('Table'), findsNothing, reason: 'no refill while closing');
    await tester.pumpAndSettle();

    owner.show(true);
    await tester.pumpAndSettle();
    expect(find.text('Table'), findsOneWidget);
    expect(tester.getCenter(_highlight).dy, tester.getCenter(_row('sort')).dy);
    expect(tester.takeException(), isNull);
  });

  testWidgets('an owner that refuses a close keeps it open', (tester) async {
    final owner = await _open(tester, _commands([]), refuse: true);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(owner.asked, [false]);
    expect(find.text('Table'), findsOneWidget);
  });

  testWidgets('Enter that commits a composition picks nothing', (tester) async {
    final picked = <String>[];
    await _open(tester, _commands(picked));
    tester.testTextInput.updateEditingValue(
      const TextEditingValue(
        text: 'ta',
        selection: TextSelection.collapsed(offset: 2),
        composing: TextRange(start: 0, end: 2),
      ),
    );
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(picked, isEmpty);
    expect(find.text('Table'), findsOneWidget);
  });

  testWidgets('a screen reader can pick a row and hears an empty result', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    final picked = <String>[];
    final owner = await _open(tester, _commands(picked));
    await tester.enterText(find.byType(TextField), 'zzzz');
    await tester.pumpAndSettle();
    expect(
      find.semantics.byPredicate(
        (node) =>
            node.flagsCollection.isLiveRegion &&
            node.label == 'No results found.',
      ),
      findsOne,
    );
    await tester.enterText(find.byType(TextField), '');
    await tester.pumpAndSettle();
    tester.semantics.tap(find.semantics.byLabel('Toggle theme'));
    await tester.pumpAndSettle();
    expect(picked, ['theme']);
    expect(owner.open, isFalse);
    handle.dispose();
  });

  testWidgets(
    'fits a small screen at twice the text size, on touch and desktop',
    (tester) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final key = GlobalKey<_OwnerState>();
      await tester.pumpWidget(
        _app(_Owner(key: key, items: _commands([])), textScale: 2),
      );
      key.currentState!.show(true);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      // The row is as tall as its text needs.
      expect(
        tester.getSize(_row('sort')).height,
        greaterThanOrEqualTo(tester.getSize(find.text('Table')).height),
      );
    },
    variant: TargetPlatformVariant({
      TargetPlatform.android,
      TargetPlatform.macOS,
    }),
  );

  testWidgets(
    'key hints show for keyboards only',
    (tester) async {
      await _open(tester, _commands([]));
      final touch =
          Theme.of(tester.element(find.byType(TextField))).platform ==
          TargetPlatform.iOS;
      expect(find.text('Esc'), touch ? findsNothing : findsOneWidget);
      expect(
        tester.widget<TextField>(find.byType(TextField)).style!.fontSize,
        touch ? 16 : 14,
      );
    },
    variant: TargetPlatformVariant({TargetPlatform.iOS, TargetPlatform.macOS}),
  );
}
