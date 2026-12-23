// Regressions found by removing files twice, with a screen reader, and by
// adding images to an open gallery.
import 'package:beui/beui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support.dart';

SemanticsData _button(String label) => find.semantics
    .byPredicate(
      (node) =>
          !node.isMergedIntoParent &&
          node.getSemanticsData().flagsCollection.isButton &&
          node.getSemanticsData().label.split('\n').first == label,
    )
    .evaluate()
    .single
    .getSemanticsData();

BeuiImageViewerImage _image(String id) => BeuiImageViewerImage(
  id: id,
  alt: 'Image $id',
  width: 100,
  height: 100,
  content: const ColoredBox(color: Colors.red),
);

void main() {
  testWidgets('file upload: a double press removes once', (tester) async {
    final removed = <String>[];
    await tester.pumpWidget(
      beuiTestApp(
        width: 500,
        BeuiFileUpload(
          onRemove: (item) => removed.add(item.id),
          defaultValue: const [
            BeuiFileUploadItem(id: 'a', name: 'a.png', size: 10),
          ],
        ),
      ),
    );
    await pumpFrames(tester, 20);
    await tester.tap(find.byIcon(LucideIcons.x));
    await tester.pump(const Duration(milliseconds: 40));
    await tester.tap(find.byIcon(LucideIcons.x), warnIfMissed: false);
    await pumpFrames(tester, 30);
    expect(removed, ['a']);
    expect(find.text('a.png'), findsNothing);
  });

  testWidgets('attachment upload: a press on a leaving row removes nothing', (
    tester,
  ) async {
    final removed = <String>[];
    await tester.pumpWidget(
      beuiTestApp(
        width: 500,
        BeuiAttachmentUpload(
          onRemove: (item) => removed.add(item.id),
          defaultValue: const [
            BeuiAttachmentUploadItem(
              id: 'a',
              name: 'a.pdf',
              kind: BeuiAttachmentKind.file,
              size: 10,
            ),
          ],
        ),
      ),
    );
    await pumpFrames(tester, 20);
    final remove = find.bySemanticsLabel(RegExp('^Remove a.pdf'));
    final at = tester.getCenter(remove.first);
    await tester.tapAt(at);
    for (var i = 0; i < 80; i++) {
      await tester.pump(const Duration(milliseconds: 20));
      if (removed.isNotEmpty && find.text('a.pdf').evaluate().isNotEmpty) {
        await tester.tapAt(at);
      }
    }
    await tester.pump(const Duration(seconds: 2));
    expect(removed, ['a']);
  });

  testWidgets('each drop zone and row button is one node', (tester) async {
    final handle = tester.ensureSemantics();
    Future<void> check(Widget child, List<String> names) async {
      await tester.pumpWidget(
        beuiTestApp(width: 500, SingleChildScrollView(child: child)),
      );
      await pumpFrames(tester, 20);
      for (final name in names) {
        final data = _button(name);
        expect(data.hasAction(SemanticsAction.tap), isTrue, reason: name);
        expect(data.hasAction(SemanticsAction.focus), isTrue, reason: name);
      }
    }

    await check(
      BeuiFileUpload(
        defaultValue: const [
          BeuiFileUploadItem(id: 'a', name: 'a.png', size: 10),
        ],
      ),
      [beuiFileUploadMessages['input']!, 'Remove a.png'],
    );
    await check(
      BeuiAttachmentUpload(
        onAudioToggle: (_) {},
        defaultValue: const [
          BeuiAttachmentUploadItem(
            id: 'b',
            name: 'b.mp3',
            kind: BeuiAttachmentKind.audio,
            currentTime: Duration.zero,
            duration: Duration(seconds: 9),
          ),
        ],
      ),
      [
        beuiAttachmentUploadMessages['input']!,
        beuiAttachmentUploadMessages['play']!.replaceAll('{name}', 'b.mp3'),
      ],
    );
    handle.dispose();
  });

  testWidgets('image viewer: its buttons are one named node each', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      beuiTestApp(
        width: 500,
        BeuiImageViewer(
          defaultValue: 'a',
          images: [_image('a'), _image('b'), _image('c')],
        ),
      ),
    );
    await pumpFrames(tester, 40);
    for (final key in ['close', 'next', 'zoomIn']) {
      final name = beuiImageViewerMessages[key]!;
      expect(_button(name).hasAction(SemanticsAction.tap), isTrue);
    }
    await tester.sendKeyDownEvent(LogicalKeyboardKey.arrowRight);
    await tester.sendKeyRepeatEvent(LogicalKeyboardKey.arrowRight);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.arrowRight);
    await pumpFrames(tester, 40);
    expect(find.text('Image c'), findsOneWidget);
    handle.dispose();
  });

  testWidgets('image viewer: adding an image keeps focus on a thumbnail', (
    tester,
  ) async {
    Widget at(List<String> ids) => beuiTestApp(
      width: 500,
      BeuiImageViewer(images: [for (final id in ids) _image(id)]),
    );
    await tester.pumpWidget(at(['a', 'b']));
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    final node = FocusManager.instance.primaryFocus;
    expect(node?.debugLabel, 'Image thumbnail');
    await tester.pumpWidget(at(['a', 'b', 'c']));
    await tester.pump();
    expect(FocusManager.instance.primaryFocus, same(node));
  });

  testWidgets('image viewer: opens in a very short window', (tester) async {
    tester.view.physicalSize = const Size(500, 150);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      beuiTestApp(BeuiImageViewer(defaultValue: 'a', images: [_image('a')])),
    );
    await pumpFrames(tester, 20);
    final errors = <Object>[];
    Object? error;
    while ((error = tester.takeException()) != null) {
      errors.add(error!);
    }
    expect(errors.where((e) => '$e'.contains('BoxConstraints')), isEmpty);
  });
}
