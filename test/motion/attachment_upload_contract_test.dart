import 'package:beui/beui.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support.dart';

/// A 1×1 transparent PNG, so an image row has a real [ImageProvider].
final _pixel = MemoryImage(
  Uint8List.fromList(const [
    137, 80, 78, 71, 13, 10, 26, 10, 0, 0, 0, 13, 73, 72, 68, 82, 0, 0, 0, //
    1, 0, 0, 0, 1, 8, 6, 0, 0, 0, 31, 21, 196, 137, 0, 0, 0, 11, 73, 68, //
    65, 84, 120, 156, 99, 96, 0, 2, 0, 0, 5, 0, 1, 122, 94, 171, 63, 0, 0, //
    0, 0, 73, 69, 78, 68, 174, 66, 96, 130,
  ]),
);

const _items = [
  BeuiAttachmentUploadItem(
    id: 'brief',
    name: 'launch-brief.pdf',
    size: 2411724,
    status: BeuiAttachmentStatus.failed,
    error: 'Upload failed',
  ),
  BeuiAttachmentUploadItem(
    id: 'docs',
    name: 'beui.dev',
    kind: BeuiAttachmentKind.link,
    href: 'https://beui.dev',
  ),
  BeuiAttachmentUploadItem(
    id: 'voice-note',
    name: 'launch-note.m4a',
    kind: BeuiAttachmentKind.audio,
    currentTime: Duration(seconds: 12),
    duration: Duration(seconds: 48),
  ),
];

BeuiAttachmentUploadItem _candidate(String id, {int size = 1024}) =>
    BeuiAttachmentUploadItem(id: id, name: '$id.pdf', size: size);

/// Steps 16ms frames, as the rules ask: one long pump would skip the motion.
Future<void> _run(WidgetTester tester, int ms) async {
  for (var t = 0; t < ms; t += 16) {
    await tester.pump(const Duration(milliseconds: 16));
  }
}

/// Long enough for the add pipeline: 900ms upload, then the 1000ms hold.
const _settleAdd = 2400;

/// The semantics label of the widget that has keyboard focus, if any.
String? _focusedLabel() {
  final context = FocusManager.instance.primaryFocus?.context;
  if (context == null) return null;
  // The nearest Semantics is FocusableActionDetector's own, which has no
  // label. The control's labelled wrapper is further up the chain.
  String? label;
  context.visitAncestorElements((element) {
    final widget = element.widget;
    if (widget is Semantics && widget.properties.label != null) {
      label = widget.properties.label;
      return false;
    }
    return true;
  });
  return label;
}

/// Tab until [label] has focus. The caller decides what Enter does there.
Future<void> _tabTo(WidgetTester tester, String label) async {
  for (var i = 0; i < 40 && _focusedLabel() != label; i++) {
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
  }
  expect(_focusedLabel(), label);
}

/// Live regions that really reach the semantics tree.
List<String> _spoken() => find.semantics
    .byPredicate((node) => node.flagsCollection.isLiveRegion)
    .evaluate()
    .map((node) => node.label)
    .toList();

Widget _list({
  List<BeuiAttachmentUploadItem>? value,
  List<BeuiAttachmentUploadItem> defaultValue = const [],
  BeuiAttachmentUploadController? controller,
  VoidCallback? onBrowse,
  ValueChanged<BeuiAttachmentUploadItem>? onRetry,
  ValueChanged<BeuiAttachmentUploadItem>? onRemove,
  ValueChanged<BeuiAttachmentUploadItem>? onOpenLink,
  ValueChanged<BeuiAttachmentUploadItem>? onAudioToggle,
  ValueChanged<BeuiAttachmentUploadItem>? onCancel,
  Map<String, String>? labels,
  String? title,
  String? description,
  String? attachmentsLabel,
  int maxFiles = 12,
  int? maxFileSize,
  bool dragging = false,
  void Function(List<BeuiAttachmentUploadItem>, BeuiAttachmentRejectReason)?
  onAttachmentsRejected,
}) => BeuiAttachmentUpload(
  value: value,
  defaultValue: defaultValue,
  controller: controller,
  onBrowse: onBrowse ?? () {},
  onRetry: onRetry,
  onRemove: onRemove,
  onOpenLink: onOpenLink,
  onAudioToggle: onAudioToggle,
  onCancel: onCancel,
  labels: labels,
  title: title,
  description: description,
  attachmentsLabel: attachmentsLabel,
  maxFiles: maxFiles,
  maxFileSize: maxFileSize ?? 500 * 1024 * 1024,
  dragging: dragging,
  onAttachmentsRejected: onAttachmentsRejected,
);

void main() {
  group('messages and labels', () {
    test('the key set is the source attachmentUploadMessages', () {
      expect(beuiAttachmentUploadMessages.keys.toSet(), {
        'title',
        'description',
        'attachments',
        'input',
        'limitTitle',
        'limitDescription',
        'uploading',
        'uploadComplete',
        'uploadCompleteFor',
        'removingAttachment',
        'removing',
        'uploadFailed',
        'uploadFailedFor',
        'retryUpload',
        'retry',
        'removeAttachment',
        'remove',
        'clickToPreview',
        'preview',
        'previewOf',
        'closePreview',
        'play',
        'pause',
        'open',
        'web',
      });
    });

    testWidgets('the default copy is the source copy', (tester) async {
      await tester.pumpWidget(beuiTestApp(_list(value: _items)));
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Drag and drop or browse files'), findsOneWidget);
      expect(find.text('Maximum 500 MB file size'), findsOneWidget);
      expect(find.text('Attachments'), findsOneWidget);
      expect(find.bySemanticsLabel('Upload attachments'), findsOneWidget);
      expect(find.bySemanticsLabel('Remove launch-note.m4a'), findsOneWidget);
    });

    testWidgets('labels override the strings, including the row names', (
      tester,
    ) async {
      await tester.pumpWidget(
        beuiTestApp(
          _list(
            value: _items,
            onOpenLink: (_) {},
            labels: const {
              'title': 'Glisser ici',
              'attachments': 'Pièces jointes',
              'remove': 'Retirer {name}',
              'open': 'Ouvrir {name}',
              'play': 'Lire {name}',
              'web': 'Lien',
            },
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Glisser ici'), findsOneWidget);
      expect(find.text('Pièces jointes'), findsOneWidget);
      expect(find.bySemanticsLabel('Retirer launch-note.m4a'), findsOneWidget);
      expect(find.bySemanticsLabel('Ouvrir beui.dev'), findsOneWidget);
      expect(find.bySemanticsLabel('Lire launch-note.m4a'), findsOneWidget);
      expect(find.text('Lien'), findsOneWidget);
    });

    testWidgets('labels win over the app provider, and the provider over the '
        'English default', (tester) async {
      await tester.pumpWidget(
        beuiTestApp(
          BeuiLocaleProvider(
            messages: const {
              'attachmentUpload': {
                'title': 'Provider title',
                'attachments': 'Provider attachments',
              },
            },
            child: Builder(
              builder: (_) =>
                  _list(value: _items, labels: const {'title': 'Label title'}),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Label title'), findsOneWidget);
      expect(find.text('Provider attachments'), findsOneWidget);
    });

    testWidgets('the count goes through the app number formatter', (
      tester,
    ) async {
      await tester.pumpWidget(
        beuiTestApp(
          BeuiLocaleProvider(
            formatNumber: (n) => '<${n.round()}>',
            child: Builder(
              builder: (_) =>
                  _list(value: [_candidate('a'), _candidate('b')], maxFiles: 2),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('<2> of <2> attachments added'), findsOneWidget);
      expect(find.text('Attachment limit reached'), findsOneWidget);
    });

    testWidgets('the size goes through the app number formatter', (
      tester,
    ) async {
      await tester.pumpWidget(
        beuiTestApp(
          BeuiLocaleProvider(
            formatNumber: (n) => '<${n.round()}>',
            child: Builder(builder: (_) => _list(maxFileSize: 5 * 1024 * 1024)),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Maximum <5> MB file size'), findsOneWidget);
    });

    testWidgets('a controlled list going back to null hands back the '
        'uncontrolled list and the rows leave', (tester) async {
      await tester.pumpWidget(beuiTestApp(_list(value: _items)));
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('launch-brief.pdf'), findsOneWidget);

      await tester.pumpWidget(beuiTestApp(_list()));
      await _run(tester, 600);
      expect(find.text('launch-brief.pdf'), findsNothing);
      expect(find.text('beui.dev'), findsNothing);
      expect(find.text('Attachments'), findsNothing);
    });
  });

  group('dropzone and rows, pointer', () {
    testWidgets('the dropzone opens the picker by pointer', (tester) async {
      var browsed = 0;
      await tester.pumpWidget(beuiTestApp(_list(onBrowse: () => browsed++)));
      await tester.tap(find.text('Drag and drop or browse files'));
      expect(browsed, 1);
    });

    testWidgets('retry, open a link and play an audio row by pointer', (
      tester,
    ) async {
      final retried = <String>[];
      final opened = <String>[];
      final toggled = <String>[];
      await tester.pumpWidget(
        beuiTestApp(
          _list(
            value: _items,
            onRetry: (item) => retried.add(item.id),
            onOpenLink: (item) => opened.add(item.id),
            onAudioToggle: (item) => toggled.add(item.id),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(find.bySemanticsLabel('Retry launch-brief.pdf'));
      await tester.tap(find.bySemanticsLabel('Open beui.dev'));
      await tester.tap(find.bySemanticsLabel('Play launch-note.m4a'));
      await tester.pump();
      expect(retried, ['brief']);
      expect(opened, ['docs']);
      expect(toggled, ['voice-note']);
    });

    testWidgets(
      'remove by pointer reports after the spinner and drops the row',
      (tester) async {
        final removed = <String>[];
        await tester.pumpWidget(
          beuiTestApp(
            _list(value: _items, onRemove: (item) => removed.add(item.id)),
          ),
        );
        await tester.pump(const Duration(milliseconds: 400));
        await tester.tap(find.bySemanticsLabel('Remove launch-note.m4a'));
        await tester.pump();
        expect(
          find.bySemanticsLabel('Removing launch-note.m4a'),
          findsOneWidget,
        );
        expect(removed, isEmpty);
        await _run(tester, 500);
        expect(removed, ['voice-note']);
        expect(find.text('launch-note.m4a'), findsNothing);
      },
    );

    testWidgets('cancel by pointer stops an in-flight upload', (tester) async {
      final cancelled = <String>[];
      final controller = BeuiAttachmentUploadController();
      await tester.pumpWidget(
        beuiTestApp(
          _list(
            controller: controller,
            onCancel: (item) => cancelled.add(item.id),
          ),
        ),
      );
      controller.add([_candidate('render')]);
      await _run(tester, 100);
      await tester.tap(find.bySemanticsLabel('Cancel upload of render.pdf'));
      await tester.pump();
      expect(cancelled, ['render']);
      await _run(tester, _settleAdd);
      expect(
        find.bySemanticsLabel('Upload complete for render.pdf'),
        findsNothing,
      );
      expect(find.bySemanticsLabel('Remove render.pdf'), findsNothing);
    });
  });

  group('dropzone and rows, keyboard', () {
    testWidgets('Tab reaches retry and Enter retries', (tester) async {
      final retried = <String>[];
      await tester.pumpWidget(
        beuiTestApp(
          _list(value: _items, onRetry: (item) => retried.add(item.id)),
        ),
      );
      await tester.pump(const Duration(milliseconds: 400));
      await _tabTo(tester, 'Retry launch-brief.pdf');
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      expect(retried, ['brief']);
    });

    testWidgets('Tab reaches remove and Space removes', (tester) async {
      final removed = <String>[];
      await tester.pumpWidget(
        beuiTestApp(_list(value: _items, onRemove: (i) => removed.add(i.id))),
      );
      await tester.pump(const Duration(milliseconds: 400));
      await _tabTo(tester, 'Remove launch-note.m4a');
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await _run(tester, 500);
      expect(removed, ['voice-note']);
    });

    testWidgets('Tab reaches the dropzone and Enter opens the picker', (
      tester,
    ) async {
      var browsed = 0;
      await tester.pumpWidget(beuiTestApp(_list(onBrowse: () => browsed++)));
      await _tabTo(tester, 'Upload attachments');
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      expect(browsed, 1);
    });

    testWidgets('Tab reaches the link and Enter opens it', (tester) async {
      final opened = <String>[];
      await tester.pumpWidget(
        beuiTestApp(_list(value: _items, onOpenLink: (i) => opened.add(i.id))),
      );
      await tester.pump(const Duration(milliseconds: 400));
      await _tabTo(tester, 'Open beui.dev');
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      expect(opened, ['docs']);
    });
  });

  group('lifecycle', () {
    testWidgets('adding shows the upload wash, then the check, then remove', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      final controller = BeuiAttachmentUploadController();
      await tester.pumpWidget(beuiTestApp(_list(controller: controller)));
      controller.add([_candidate('a')]);
      // A new row starts at opacity 0 and zero height, and Flutter drops a
      // subtree with no room from semantics. Let the spring open it first.
      await _run(tester, 400);
      expect(find.bySemanticsLabel('Uploading a.pdf'), findsOneWidget);
      expect(find.bySemanticsLabel('Remove a.pdf'), findsNothing);
      expect(_spoken(), isEmpty);

      await _run(tester, 1000);
      expect(
        find.bySemanticsLabel('Upload complete for a.pdf'),
        findsOneWidget,
      );
      expect(_spoken(), contains('Upload complete for a.pdf'));

      await _run(tester, _settleAdd);
      expect(find.bySemanticsLabel('Remove a.pdf'), findsOneWidget);
      expect(_spoken(), isEmpty);
      handle.dispose();
    });

    testWidgets('a failed row without retry announces its failure', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(beuiTestApp(_list(value: _items)));
      await tester.pump(const Duration(milliseconds: 400));
      expect(_spoken(), contains('Upload failed for launch-brief.pdf'));
      handle.dispose();
    });

    testWidgets('removing a row while another uploads keeps the other going', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      final controller = BeuiAttachmentUploadController();
      await tester.pumpWidget(beuiTestApp(_list(controller: controller)));
      controller.add([_candidate('a')]);
      await _run(tester, _settleAdd);
      controller.add([_candidate('b')]);
      await _run(tester, 400);

      await tester.tap(find.bySemanticsLabel('Remove a.pdf'));
      await tester.pump();
      expect(_spoken(), contains('Removing a.pdf'));

      // Still in flight: b's 900ms upload runs on while a leaves.
      await _run(tester, 300);
      expect(find.bySemanticsLabel('Uploading b.pdf'), findsOneWidget);

      // 420ms pending spinner, then the row's 200ms exit. b completes at 900ms.
      await _run(tester, 900);
      expect(find.text('a.pdf'), findsNothing);
      expect(
        find.bySemanticsLabel('Upload complete for b.pdf'),
        findsOneWidget,
      );
      handle.dispose();
    });

    testWidgets('reduced motion finishes the lifecycle at 140ms, not 900ms', (
      tester,
    ) async {
      final controller = BeuiAttachmentUploadController();
      await tester.pumpWidget(
        beuiTestApp(_list(controller: controller), reduce: true),
      );
      controller.add([_candidate('a')]);
      await _run(tester, 200);
      expect(
        find.bySemanticsLabel('Upload complete for a.pdf'),
        findsOneWidget,
      );
    });

    testWidgets(
      'rejected candidates are reported as too large and over the cap',
      (tester) async {
        final events = <String>[];
        final controller = BeuiAttachmentUploadController();
        await tester.pumpWidget(
          beuiTestApp(
            _list(
              controller: controller,
              maxFiles: 2,
              maxFileSize: 1000,
              value: [_candidate('old')],
              onAttachmentsRejected: (items, reason) => events.add(
                '${reason.name}:${items.map((e) => e.name).join(',')}',
              ),
            ),
          ),
        );
        controller.add([
          _candidate('big', size: 5000),
          _candidate('y'),
          _candidate('z'),
        ]);
        await tester.pump();
        expect(events, ['tooLarge:big.pdf', 'maxFiles:y.pdf,z.pdf']);
      },
    );

    testWidgets('disposal mid-upload stops every timer without errors', (
      tester,
    ) async {
      final controller = BeuiAttachmentUploadController();
      await tester.pumpWidget(beuiTestApp(_list(controller: controller)));
      controller.add([_candidate('a')]);
      await _run(tester, 300);
      await tester.pumpWidget(const SizedBox());
      await _run(tester, 3000);
      expect(tester.takeException(), isNull);
    });
  });

  group('image preview', () {
    const shot = BeuiAttachmentUploadItem(
      id: 'shot',
      name: 'shot.png',
      kind: BeuiAttachmentKind.image,
      size: 51200,
    );

    Widget preview() => beuiTestApp(
      BeuiAttachmentUpload(
        defaultValue: [
          BeuiAttachmentUploadItem(
            id: shot.id,
            name: shot.name,
            kind: BeuiAttachmentKind.image,
            size: shot.size,
            preview: _pixel,
          ),
        ],
        onBrowse: () {},
      ),
    );

    testWidgets('opens from the thumbnail and closes by its close button', (
      tester,
    ) async {
      await tester.pumpWidget(preview());
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(find.bySemanticsLabel('Preview shot.png'));
      await _run(tester, 400);
      expect(find.bySemanticsLabel('Preview of shot.png'), findsOneWidget);

      await tester.tap(find.bySemanticsLabel('Close image preview').last);
      await _run(tester, 400);
      expect(find.bySemanticsLabel('Preview of shot.png'), findsNothing);
    });

    testWidgets('closes on Escape and returns focus to the thumbnail', (
      tester,
    ) async {
      await tester.pumpWidget(preview());
      await tester.pump(const Duration(milliseconds: 400));
      await _tabTo(tester, 'Preview shot.png');
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await _run(tester, 400);
      expect(find.bySemanticsLabel('Preview of shot.png'), findsOneWidget);

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await _run(tester, 400);
      expect(find.bySemanticsLabel('Preview of shot.png'), findsNothing);
      expect(_focusedLabel(), 'Preview shot.png');
    });

    testWidgets('closes on a tap of the scrim', (tester) async {
      await tester.pumpWidget(preview());
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(find.bySemanticsLabel('Preview shot.png'));
      await _run(tester, 400);
      await tester.tapAt(const Offset(4, 4));
      await _run(tester, 400);
      expect(find.bySemanticsLabel('Preview of shot.png'), findsNothing);
    });

    testWidgets('the scrim has the close label for screen readers', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(preview());
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(find.bySemanticsLabel('Preview shot.png'));
      await _run(tester, 400);
      expect(find.semantics.byLabel('Close image preview'), findsWidgets);
      handle.dispose();
    });

    testWidgets('disposal while the preview is opening is clean', (
      tester,
    ) async {
      await tester.pumpWidget(preview());
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(find.bySemanticsLabel('Preview shot.png'));
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pumpWidget(const SizedBox());
      await _run(tester, 400);
      expect(tester.takeException(), isNull);
    });

    testWidgets('hovering the thumbnail shows the source preview card', (
      tester,
    ) async {
      await tester.pumpWidget(preview());
      await tester.pump(const Duration(milliseconds: 400));
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset.zero);
      addTearDown(mouse.removePointer);
      await mouse.moveTo(
        tester.getCenter(find.bySemanticsLabel('Preview shot.png')),
      );
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('Click to preview'), findsNothing);
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('Click to preview'), findsOneWidget);
      await mouse.moveTo(const Offset(1, 1));
      await tester.pump();
      expect(find.text('Click to preview'), findsNothing);
    });
  });

  group('layout and styling', () {
    testWidgets('text scale 2 at 360px lays out without overflow', (
      tester,
    ) async {
      // A page scrolls: the list is taller than the test surface at 2x.
      await tester.pumpWidget(
        beuiTestApp(
          SingleChildScrollView(
            child: Builder(
              builder: (context) => MediaQuery(
                data: MediaQuery.of(
                  context,
                ).copyWith(textScaler: const TextScaler.linear(2)),
                child: _list(value: _items),
              ),
            ),
          ),
          width: 360,
        ),
      );
      await tester.pump(const Duration(milliseconds: 400));
      expect(tester.takeException(), isNull);
    });

    testWidgets('RTL lays out without overflow', (tester) async {
      await tester.pumpWidget(
        beuiTestApp(
          SingleChildScrollView(
            child: Directionality(
              textDirection: TextDirection.rtl,
              child: _list(value: _items),
            ),
          ),
          width: 360,
        ),
      );
      await tester.pump(const Duration(milliseconds: 400));
      expect(tester.takeException(), isNull);
    });

    testWidgets('the dropzone glyph takes bg-primary while a drag hovers', (
      tester,
    ) async {
      final colors = BeuiColors.light();
      await tester.pumpWidget(beuiTestApp(_list(dragging: true)));
      await _run(tester, 400);
      expect(
        find.byWidgetPredicate(
          (w) =>
              w is Container &&
              w.decoration is BoxDecoration &&
              (w.decoration! as BoxDecoration).color == colors.primary,
        ),
        findsOneWidget,
      );
    });

    testWidgets('played audio bars and the play button use bg-primary', (
      tester,
    ) async {
      final colors = BeuiColors.light();
      await tester.pumpWidget(beuiTestApp(_list(value: _items)));
      await tester.pump(const Duration(milliseconds: 400));
      // Quarter-way through: the first bars are lit, and the play disc is
      // filled. Both take bg-primary.
      expect(
        find.byWidgetPredicate(
          (w) =>
              w is Container &&
              w.decoration is BoxDecoration &&
              (w.decoration! as BoxDecoration).color == colors.primary,
        ),
        findsWidgets,
      );
    });
  });

  testWidgets('a one-line row is centred on its action', (tester) async {
    await tester.pumpWidget(
      beuiTestApp(
        const BeuiAttachmentUpload(
          value: [
            BeuiAttachmentUploadItem(
              id: 'a',
              name: 'brief.pdf',
              kind: BeuiAttachmentKind.file,
            ),
          ],
        ),
        width: 400,
      ),
    );
    await tester.pump(const Duration(seconds: 1));
    expect(
      tester.getCenter(find.text('brief.pdf')).dy,
      moreOrLessEquals(
        tester.getCenter(find.byIcon(LucideIcons.x)).dy,
        epsilon: 0.6,
      ),
    );
  });
}
