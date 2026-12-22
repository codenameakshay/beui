import 'package:beui/beui.dart';
import 'package:beui_example/demos/sounds/sound_pad.dart';
import 'package:beui_example/explorer/catalog.dart';
import 'package:beui_example/explorer/catalog_sounds.dart';
import 'package:beui_example/explorer/explorer_app.dart';
import 'package:beui_example/explorer/shell.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

class _Sounds extends BeuiSoundOutput {
  final List<String> names = [];

  @override
  void play(BeuiSound sound, {required double volume, required double pitch}) =>
      names.add(sound.name);
}

void main() {
  late _Sounds output;
  setUp(() {
    final previous = BeuiSoundOutput.instance;
    BeuiSoundOutput.instance = output = _Sounds();
    addTearDown(() => BeuiSoundOutput.instance = previous);
  });

  Widget app(Widget child) => MaterialApp(
    theme: beuiGalleryTheme(BeuiColorTheme.defaultMono, Brightness.light),
    home: Scaffold(body: SingleChildScrollView(child: child)),
  );

  test('the board covers every sound once', () {
    expect(kSoundItems.expand((item) => item.sounds).toSet(), {
      ...BeuiSounds.values,
    });
    expect(kSounds.first.slug, 'sound-kit');
    expect(kSounds, hasLength(kSoundItems.length + 1));
    final slugs = kAllEntries.map((entry) => entry.slug);
    expect(slugs.toSet(), hasLength(slugs.length));
  });

  test('every section opens from its URL', () {
    for (final section in ExploreSection.values) {
      final route = explorerRouteFromUri(
        Uri.parse('https://example/?section=${section.slug}'),
      );
      expect((route as IndexRoute).section, section);
    }
  });

  testWidgets('a pad alternates its sounds from tap and keyboard', (
    tester,
  ) async {
    final toggle = kSoundItems.firstWhere((i) => i.slug == 'toggle-sound');
    await tester.pumpWidget(app(soundPadDemo(toggle)));
    await tester.pump(const Duration(milliseconds: 1));
    expect(find.text('Toggle (toggle on)'), findsOneWidget);
    await tester.tap(find.byType(SoundPad));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(SoundPad));
    await tester.pumpAndSettle();
    expect(output.names, ['Toggle on', 'Toggle off']);
    expect(find.text('Toggle (toggle off)'), findsOneWidget);
  });

  testWidgets('board keys play pads, but not while typing', (tester) async {
    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      app(
        Column(
          children: [
            const TextField(),
            SoundBoard(items: kSoundItems.take(12).toList()),
          ],
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 1));
    await tester.sendKeyEvent(LogicalKeyboardKey.digit1);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyW);
    expect(output.names, ['Tap', 'Notify']);
    await tester.tap(find.byType(TextField));
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.keyW);
    expect(output.names, hasLength(2));
    await tester.pumpAndSettle();
  });

  for (final width in [1180.0, 1179.0, 390.0]) {
    testWidgets('the shell fits at ${width.round()}px', (tester) async {
      tester.view.physicalSize = Size(width, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(const BeuiExplorerApp());
      await tester.pump();
      expect(tester.takeException(), isNull);
    });
  }
}
