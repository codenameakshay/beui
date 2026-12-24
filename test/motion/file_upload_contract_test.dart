import 'package:beui/beui.dart';
import 'package:beui/src/motion/_dashed_border.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support.dart';

const _items = [
  BeuiFileUploadItem(
    id: 'a',
    name: 'design-spec.pdf',
    size: 2411724,
    status: BeuiFileUploadStatus.uploading,
    progress: 40,
  ),
  BeuiFileUploadItem(
    id: 'b',
    name: 'logo.png',
    size: 51200,
    status: BeuiFileUploadStatus.success,
  ),
  BeuiFileUploadItem(
    id: 'c',
    name: 'backup.zip',
    size: 900,
    status: BeuiFileUploadStatus.error,
    error: 'Network lost',
  ),
];

/// Steps 16ms frames, as the rules ask: one long pump would skip the motion.
Future<void> _run(WidgetTester tester, int ms) async {
  for (var t = 0; t < ms; t += 16) {
    await tester.pump(const Duration(milliseconds: 16));
  }
}

/// The semantics label of the widget that has keyboard focus, if any.
String? _focusedLabel() {
  final context = FocusManager.instance.primaryFocus?.context;
  if (context == null) return null;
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

/// Live regions that really reach the semantics tree, with their labels.
List<String> _spoken() => find.semantics
    .byPredicate((node) => node.flagsCollection.isLiveRegion)
    .evaluate()
    .map((node) => node.label)
    .toList();

/// The fill width of the progress track whose label is [name].
double _fillFraction(WidgetTester tester, String name) {
  final track = find.bySemanticsLabel('$name upload progress');
  final fill = find.descendant(
    of: track,
    matching: find.byType(FractionallySizedBox),
  );
  return tester.widget<FractionallySizedBox>(fill.first).widthFactor!;
}

Widget _list({
  List<BeuiFileUploadItem>? value,
  List<BeuiFileUploadItem> defaultValue = const [],
  VoidCallback? onBrowse,
  ValueChanged<BeuiFileUploadItem>? onRemove,
  ValueChanged<BeuiFileUploadItem>? onRetry,
  ValueChanged<BeuiFileUploadItem>? onCancel,
  Map<String, String>? labels,
  String? browseLabel,
  String? title,
  String? description,
  bool dragAndDrop = false,
  int? maxFiles,
  int? maxFileSize,
  bool disabled = false,
  ValueChanged<List<BeuiFileUploadItem>>? onRejected,
  BeuiFileUploadVariant variant = BeuiFileUploadVariant.standard,
}) => BeuiFileUpload(
  value: value,
  defaultValue: defaultValue,
  onBrowse: onBrowse ?? () {},
  onRemove: onRemove,
  onRetry: onRetry,
  onCancel: onCancel,
  labels: labels,
  browseLabel: browseLabel,
  title: title,
  description: description,
  dragAndDrop: dragAndDrop,
  maxFiles: maxFiles,
  maxFileSize: maxFileSize,
  disabled: disabled,
  variant: variant,
  onRejected: onRejected == null ? null : (items) => onRejected(items),
);

void main() {
  group('messages and labels', () {
    test('the key set is the source fileUploadMessages', () {
      expect(beuiFileUploadMessages.keys.toSet(), {
        'title',
        'description',
        'browse',
        'input',
        'limitTitle',
        'limitDescription',
        'queued',
        'uploading',
        'success',
        'error',
        'retry',
        'remove',
        'progress',
      });
    });

    testWidgets('the default copy is the source copy', (tester) async {
      await tester.pumpWidget(beuiTestApp(_list()));
      await tester.pumpAndSettle();
      expect(find.text('Drop files here'), findsOneWidget);
      expect(find.text('Add files to the upload queue'), findsOneWidget);
      expect(find.text('Browse'), findsOneWidget);
      expect(find.bySemanticsLabel('Upload files'), findsOneWidget);
    });

    testWidgets('the row copy and status labels are the source copy', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(beuiTestApp(_list(value: _items)));
      await _run(tester, 400);
      expect(find.bySemanticsLabel('Uploading'), findsOneWidget);
      expect(find.bySemanticsLabel('Uploaded'), findsOneWidget);
      expect(find.bySemanticsLabel('Failed'), findsOneWidget);
      expect(find.bySemanticsLabel('Retry backup.zip'), findsOneWidget);
      expect(find.bySemanticsLabel('Remove logo.png'), findsOneWidget);
      expect(
        find.bySemanticsLabel('design-spec.pdf upload progress'),
        findsOneWidget,
      );
      handle.dispose();
    });

    testWidgets('labels override each string, including the per-file ones', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        beuiTestApp(
          _list(
            value: _items,
            labels: const {
              'title': 'Déposer ici',
              'description': 'Ajouter à la file',
              'browse': 'Parcourir',
              'input': 'Importer',
              'success': 'Terminé',
              'error': 'Échec',
              'retry': 'Réessayer {name}',
              'remove': 'Retirer {name}',
              'progress': 'Avancement de {name}',
            },
          ),
        ),
      );
      await _run(tester, 400);
      expect(find.text('Déposer ici'), findsOneWidget);
      expect(find.text('Ajouter à la file'), findsOneWidget);
      expect(find.text('Parcourir'), findsOneWidget);
      expect(find.bySemanticsLabel('Importer'), findsOneWidget);
      expect(find.bySemanticsLabel('Terminé'), findsOneWidget);
      expect(find.bySemanticsLabel('Échec'), findsOneWidget);
      expect(find.bySemanticsLabel('Réessayer backup.zip'), findsOneWidget);
      expect(find.bySemanticsLabel('Retirer logo.png'), findsOneWidget);
      expect(
        find.bySemanticsLabel('Avancement de design-spec.pdf'),
        findsOneWidget,
      );
      handle.dispose();
    });

    testWidgets('labels win over the app provider, the provider over the '
        'English default', (tester) async {
      await tester.pumpWidget(
        beuiTestApp(
          BeuiLocaleProvider(
            messages: const {
              'fileUpload': {'browse': 'Provider browse', 'title': 'Provider'},
            },
            child: Builder(
              builder: (_) => _list(labels: const {'browse': 'Label browse'}),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Label browse'), findsOneWidget);
      expect(find.text('Provider'), findsOneWidget);
    });

    testWidgets('the size goes through the app number formatter', (
      tester,
    ) async {
      await tester.pumpWidget(
        beuiTestApp(
          BeuiLocaleProvider(
            formatNumber: (n) => '<${n.round()}>',
            child: Builder(builder: (_) => _list(value: _items)),
          ),
        ),
      );
      await _run(tester, 400);
      expect(find.text('ZIP · <900> B · Network lost'), findsOneWidget);
      expect(find.text('PNG · <50> KB'), findsOneWidget);
    });

    testWidgets('the error note is part of the muted line, not a label of '
        'its own', (tester) async {
      await tester.pumpWidget(beuiTestApp(_list(value: _items)));
      await _run(tester, 400);
      expect(find.text('ZIP · 900 B · Network lost'), findsOneWidget);
    });

    testWidgets('dragAndDrop keeps the earlier byline for the defaults', (
      tester,
    ) async {
      await tester.pumpWidget(beuiTestApp(_list(dragAndDrop: true)));
      await tester.pumpAndSettle();
      expect(find.text('Or browse to add them to the queue'), findsOneWidget);
      expect(find.text('Drop files here'), findsOneWidget);
    });

    testWidgets('the limit swaps the copy and counts through the formatter', (
      tester,
    ) async {
      await tester.pumpWidget(
        beuiTestApp(
          BeuiLocaleProvider(
            formatNumber: (n) => '<${n.round()}>',
            child: Builder(builder: (_) => _list(value: _items, maxFiles: 3)),
          ),
        ),
      );
      // Rows spin while uploading, so pumpAndSettle would never return.
      await _run(tester, 400);
      expect(find.text('Upload limit reached'), findsOneWidget);
      expect(find.text('<3> of <3> files added'), findsOneWidget);
    });

    testWidgets('a controlled value going back to null restarts the '
        'uncontrolled list, and the rows leave', (tester) async {
      await tester.pumpWidget(beuiTestApp(_list(value: _items)));
      await _run(tester, 400);
      expect(find.text('logo.png'), findsOneWidget);

      await tester.pumpWidget(beuiTestApp(_list()));
      await _run(tester, 400);
      expect(find.text('logo.png'), findsNothing);
      expect(find.text('backup.zip'), findsNothing);
    });
  });

  group('dropzone', () {
    testWidgets('a pointer tap opens the picker, and a disabled one does not', (
      tester,
    ) async {
      var browsed = 0;
      await tester.pumpWidget(beuiTestApp(_list(onBrowse: () => browsed++)));
      await tester.tap(find.text('Drop files here'));
      expect(browsed, 1);

      await tester.pumpWidget(
        beuiTestApp(_list(onBrowse: () => browsed++, disabled: true)),
      );
      await tester.tap(find.text('Drop files here'), warnIfMissed: false);
      expect(browsed, 1);
    });

    testWidgets('the dashed frame is border-border at rest', (tester) async {
      await tester.pumpWidget(beuiTestApp(_list()));
      await tester.pumpAndSettle();
      final painter = _dashedPainter(tester);
      expect(painter.color, BeuiColors.light().border);
      expect(painter.radius, 16);
    });

    testWidgets('the centered variant has a 16px frame and a circle glyph', (
      tester,
    ) async {
      await tester.pumpWidget(
        beuiTestApp(_list(variant: BeuiFileUploadVariant.centered)),
      );
      await tester.pumpAndSettle();
      expect(find.text('Drop files here'), findsOneWidget);
      expect(find.byIcon(LucideIcons.cloud_upload), findsOneWidget);
      final glyph = tester.widget<Container>(
        find
            .ancestor(
              of: find.byIcon(LucideIcons.cloud_upload),
              matching: find.byType(Container),
            )
            .first,
      );
      final box = glyph.decoration! as BoxDecoration;
      expect(box.shape, BoxShape.circle);
      expect(tester.getSize(find.byIcon(LucideIcons.cloud_upload)).width, 28);
    });

    testWidgets('keyboard: Tab reaches the dropzone, and Enter opens the '
        'picker', (tester) async {
      var browsed = 0;
      await tester.pumpWidget(beuiTestApp(_list(onBrowse: () => browsed++)));
      await tester.pumpAndSettle();
      await _tabTo(tester, 'Upload files');
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      expect(browsed, 1);
      await _tabTo(tester, 'Upload files');
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      expect(browsed, 2);
    });
  });

  group('rows, pointer and keyboard', () {
    testWidgets('retry by pointer and by keyboard both call onRetry', (
      tester,
    ) async {
      final retried = <String>[];
      await tester.pumpWidget(
        beuiTestApp(
          _list(value: _items, onRetry: (item) => retried.add(item.id)),
        ),
      );
      await _run(tester, 400);
      await tester.tap(find.bySemanticsLabel('Retry backup.zip'));
      await tester.pump();
      expect(retried, ['c']);

      await _tabTo(tester, 'Retry backup.zip');
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      expect(retried, ['c', 'c']);
    });

    testWidgets('remove by pointer and by keyboard both drop the row', (
      tester,
    ) async {
      final removed = <String>[];
      await tester.pumpWidget(
        beuiTestApp(
          _list(defaultValue: _items, onRemove: (item) => removed.add(item.id)),
        ),
      );
      await _run(tester, 400);
      await tester.tap(find.bySemanticsLabel('Remove logo.png'));
      await tester.pump();
      expect(removed, ['b']);
      await _run(tester, 400);
      expect(find.text('logo.png'), findsNothing);

      await _tabTo(tester, 'Remove backup.zip');
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await _run(tester, 400);
      expect(removed, ['b', 'c']);
      expect(find.text('backup.zip'), findsNothing);
    });

    testWidgets('cancel by pointer and by keyboard calls onCancel, not '
        'onRemove, while uploading', (tester) async {
      final cancelled = <String>[];
      final removed = <String>[];
      await tester.pumpWidget(
        beuiTestApp(
          _list(
            value: _items,
            onCancel: (item) => cancelled.add(item.id),
            onRemove: (item) => removed.add(item.id),
          ),
        ),
      );
      await _run(tester, 400);
      await tester.tap(
        find.bySemanticsLabel('Cancel upload of design-spec.pdf'),
      );
      await tester.pump();
      await _tabTo(tester, 'Cancel upload of design-spec.pdf');
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      expect(cancelled, ['a', 'a']);
      expect(removed, isEmpty);
    });

    testWidgets('hovering remove shows its tooltip after the delay', (
      tester,
    ) async {
      await tester.pumpWidget(beuiTestApp(_list(value: _items)));
      await _run(tester, 400);
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset.zero);
      addTearDown(mouse.removePointer);
      await mouse.moveTo(
        tester.getCenter(find.bySemanticsLabel('Remove logo.png')),
      );
      await _run(tester, 400);
      expect(find.text('Remove logo.png'), findsOneWidget);
    });
  });

  group('states, live regions and motion', () {
    testWidgets('the progress bar follows progress and turns success on '
        'finish', (tester) async {
      final handle = tester.ensureSemantics();
      final colors = BeuiColors.light();
      await tester.pumpWidget(beuiTestApp(_list(value: _items)));
      await _run(tester, 600);
      expect(_fillFraction(tester, 'design-spec.pdf'), closeTo(0.4, 0.01));
      expect(
        find.byWidgetPredicate(
          (w) =>
              w is DecoratedBox &&
              (w.decoration as BoxDecoration).color == colors.primary,
        ),
        findsWidgets,
      );
      expect(
        find.byWidgetPredicate(
          (w) =>
              w is DecoratedBox &&
              (w.decoration as BoxDecoration).color == colors.success,
        ),
        findsOneWidget,
      );
      handle.dispose();
    });

    testWidgets('reduced motion snaps the progress fill at once', (
      tester,
    ) async {
      Widget app(double p) => beuiTestApp(
        _list(
          value: [
            BeuiFileUploadItem(
              id: 'a',
              name: 'a.bin',
              size: 1024,
              status: BeuiFileUploadStatus.uploading,
              progress: p,
            ),
          ],
        ),
        reduce: true,
      );
      await tester.pumpWidget(app(40));
      await _run(tester, 400);
      await tester.pumpWidget(app(80));
      await tester.pump(const Duration(milliseconds: 16));
      expect(_fillFraction(tester, 'a.bin'), closeTo(0.8, 0.01));
    });

    testWidgets('a rejected oversized file is announced as a live message', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      final rejected = <BeuiFileUploadItem>[];
      final queued = <BeuiFileUploadItem>[];
      await tester.pumpWidget(
        beuiTestApp(
          BeuiFileUpload(
            defaultValue: const [
              BeuiFileUploadItem(
                id: 'big',
                name: 'big.bin',
                size: 5 * 1024 * 1024,
              ),
            ],
            maxFileSize: 1024 * 1024,
            onRejected: rejected.addAll,
            onBrowse: () {},
            onValueChange: queued.addAll,
          ),
        ),
      );
      await _run(tester, 400);
      expect(rejected.map((item) => item.name), ['big.bin']);
      expect(_spoken(), contains('"big.bin" is larger than the 1.0 MB limit'));
      handle.dispose();
    });

    testWidgets('a row removed while another uploads keeps the other going', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        beuiTestApp(_list(defaultValue: _items, onRemove: (_) {})),
      );
      await _run(tester, 300);
      await tester.tap(find.bySemanticsLabel('Remove logo.png'));
      await _run(tester, 300);
      expect(find.text('logo.png'), findsNothing);
      expect(_fillFraction(tester, 'design-spec.pdf'), closeTo(0.4, 0.01));
      handle.dispose();
    });

    testWidgets('disposal mid-progress is clean', (tester) async {
      await tester.pumpWidget(beuiTestApp(_list(value: _items)));
      await _run(tester, 100);
      await tester.pumpWidget(const SizedBox());
      await _run(tester, 1000);
      expect(tester.takeException(), isNull);
    });

    testWidgets('disposal mid-exit is clean', (tester) async {
      await tester.pumpWidget(
        beuiTestApp(_list(defaultValue: _items, onRemove: (_) {})),
      );
      await _run(tester, 300);
      await tester.tap(find.bySemanticsLabel('Remove logo.png'));
      await _run(tester, 60);
      await tester.pumpWidget(const SizedBox());
      await _run(tester, 600);
      expect(tester.takeException(), isNull);
    });

    testWidgets('text scale 2 at 360px lays out without overflow', (
      tester,
    ) async {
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
      await _run(tester, 400);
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
      await _run(tester, 400);
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets('the drop zone answers a hover, and a row button a press', (
    tester,
  ) async {
    await tester.pumpWidget(
      beuiTestApp(_list(value: _items, onRetry: (_) {}), width: 400),
    );
    await _run(tester, 400);
    final colors = BeuiColors.light();
    Color dashes() => tester
        .widgetList<CustomPaint>(find.byType(CustomPaint))
        .map((paint) => paint.foregroundPainter)
        .whereType<BeuiDashedFramePainter>()
        .first
        .color;
    expect(dashes(), colors.border);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    addTearDown(mouse.removePointer);
    await mouse.moveTo(tester.getCenter(find.text('Drop files here')));
    await _run(tester, 200);
    expect(dashes(), colors.foreground.withValues(alpha: 0.4));

    final icon = find.byIcon(LucideIcons.rotate_ccw);
    double scale() => tester
        .widgetList<Transform>(
          find.ancestor(of: icon, matching: find.byType(Transform)),
        )
        .map((t) => t.transform.entry(0, 0))
        .reduce((a, b) => a * b);
    expect(scale(), 1);
    final finger = await tester.startGesture(tester.getCenter(icon));
    await _run(tester, 200);
    expect(scale(), 0.95);
    await finger.up();
    await _run(tester, 200);
    expect(find.byType(BeuiFileUpload), findsOneWidget);
  });
}

BeuiDashedFramePainter _dashedPainter(WidgetTester tester) {
  final paint = tester.widget<CustomPaint>(
    find.byWidgetPredicate(
      (w) => w is CustomPaint && w.foregroundPainter is BeuiDashedFramePainter,
    ),
  );
  return paint.foregroundPainter! as BeuiDashedFramePainter;
}
