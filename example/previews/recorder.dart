// Records a gallery demo as a GIF plus a fingerprint of every frame.
//
// Time, randomness and pictures are all under the recorder's control: frames
// are pumped on `flutter_test`'s fake clock, `beuiRandom` is seeded, and photos
// come from `previews/images`. So two recordings of an unchanged widget, on one
// machine, have the same fingerprints, and any difference is a real change.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:beui/beui.dart';
import 'package:beui_example/explorer/catalog.dart';
import 'package:beui_example/explorer/explorer_app.dart';
import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fixture_http.dart';

/// One frame. GIF delays are whole hundredths of a second, so 25 fps is exact.
const Duration kFrame = Duration(milliseconds: 40);

/// Every GIF has this many pixels, whatever the scene's logical size.
const ui.Size kOutput = ui.Size(720, 540);

/// The date and time every recording starts at.
final DateTime kNow = DateTime(2026, 1, 15, 10);

/// What to show of one gallery entry, and what to do to it.
class Scene {
  const Scene(
    this.act, {
    this.width = 480,
    this.inner,
    this.focus,
    this.builder,
    this.top = false,
    this.pad = 24,
    this.heavy = false,
    this.seed = 7,
  });

  /// Plays the demo. Frames are recorded as it goes.
  final Future<void> Function(Stage stage) act;

  /// Logical width of the picture. Its height is always three quarters of it,
  /// so a smaller width is a closer look.
  final double width;

  /// Width given to the demo. Defaults to [width] less the padding.
  final double? inner;

  /// Scrolls this part of the demo to the middle before recording.
  final Finder Function()? focus;

  /// Replaces the gallery's demo, for one that needs a different frame.
  final WidgetBuilder? builder;

  /// Starts at the top of a tall demo. Otherwise it is centered.
  final bool top;

  /// Space around the demo.
  final double pad;

  /// For photos and shaders, which GIF stores badly: a smaller picture and
  /// fewer frames. Every frame is still compared.
  final bool heavy;

  /// Seeds everything random. Change it to pick a round worth watching.
  final int seed;
}

/// Drives one recording: a pointer, a keyboard and a clock.
class Stage {
  Stage._(this.tester, this._sink, this._ratio);

  final WidgetTester tester;
  final IOSink? _sink;
  final double _ratio;
  final List<String> _prints = [];
  final ValueNotifier<_Pointer> _pointer = ValueNotifier(
    const _Pointer(Offset.zero, visible: false, down: false),
  );
  final GlobalKey _boundary = GlobalKey();
  TestGesture? _mouse;

  Offset _at(Object target, [Offset nudge = Offset.zero]) => switch (target) {
    Offset() => target + nudge,
    Finder() => tester.getCenter(target.first) + nudge,
    Type() => tester.getCenter(find.byType(target).first) + nudge,
    String() => tester.getCenter(find.text(target).first) + nudge,
    IconData() => tester.getCenter(find.byIcon(target).first) + nudge,
    _ => throw ArgumentError.value(target, 'target'),
  };

  /// Where [target] is: an [Offset], a [Finder], a widget [Type], some text or
  /// an icon.
  Offset at(Object target, [Offset nudge = Offset.zero]) => _at(target, nudge);

  /// Records for [ms] milliseconds.
  Future<void> wait(int ms) async {
    for (var t = 0; t < ms; t += kFrame.inMilliseconds) {
      await _frame();
    }
  }

  /// Moves the mouse to [target] over [ms], hovering whatever it crosses.
  Future<void> move(
    Object target, {
    int ms = 360,
    Offset nudge = Offset.zero,
  }) async {
    final to = _at(target, nudge);
    final mouse = _mouse ??= await _enter(to);
    final from = _pointer.value.at;
    final steps = (ms / kFrame.inMilliseconds).ceil();
    for (var i = 1; i <= steps; i++) {
      final at = Offset.lerp(from, to, Curves.easeInOut.transform(i / steps))!;
      await mouse.moveTo(at);
      _pointer.value = _Pointer(at, visible: true, down: _pointer.value.down);
      await _frame();
    }
  }

  Future<TestGesture> _enter(Offset to) async {
    final start = Offset(
      tester.view.physicalSize.width * 0.92,
      tester.view.physicalSize.height * 0.96,
    );
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: start);
    _pointer.value = _Pointer(start, visible: true, down: false);
    return mouse;
  }

  /// Presses the button where the mouse is.
  Future<void> down() async {
    await _mouse!.down(_pointer.value.at);
    _pointer.value = _Pointer(_pointer.value.at, visible: true, down: true);
    await _frame();
  }

  /// Lets go of the button.
  Future<void> up() async {
    await _mouse!.up();
    _pointer.value = _Pointer(_pointer.value.at, visible: true, down: false);
    await _frame();
  }

  /// Moves to [target], clicks, then records for [then] milliseconds.
  Future<void> tap(
    Object target, {
    int then = 700,
    Offset nudge = Offset.zero,
  }) async {
    await move(target, nudge: nudge);
    await down();
    await wait(80);
    await up();
    await wait(then);
  }

  /// Moves to [target], clicks the right button, then records for [then].
  Future<void> rightClick(Object target, {int then = 700}) async {
    await move(target);
    await tester.tapAt(
      _pointer.value.at,
      buttons: kSecondaryButton,
      kind: PointerDeviceKind.mouse,
    );
    await wait(then);
  }

  /// Drags from [target] by [by] over [ms], then records for [then].
  Future<void> drag(
    Object target,
    Offset by, {
    int ms = 600,
    int then = 600,
    Offset nudge = Offset.zero,
  }) async {
    await move(target, nudge: nudge);
    final from = _pointer.value.at;
    await down();
    await move(from + by, ms: ms);
    await up();
    await wait(then);
  }

  /// Drags with a finger, for what only answers touch.
  Future<void> swipe(
    Object target,
    Offset by, {
    int ms = 400,
    int then = 700,
    bool release = true,
  }) async {
    final from = _at(target);
    await leave();
    final finger = await tester.startGesture(from);
    final steps = (ms / kFrame.inMilliseconds).ceil();
    for (var i = 1; i <= steps; i++) {
      final at = from + by * Curves.easeInOut.transform(i / steps);
      await finger.moveTo(at);
      _pointer.value = _Pointer(at, visible: true, down: true, touch: true);
      await _frame();
    }
    await finger.up();
    _pointer.value = _Pointer(from + by, visible: false, down: false);
    await wait(then);
  }

  /// Turns the mouse wheel by [by] over [ms].
  Future<void> scroll(Object target, Offset by, {int ms = 800}) async {
    await move(target);
    final steps = (ms / kFrame.inMilliseconds).ceil();
    for (var i = 0; i < steps; i++) {
      await tester.sendEventToBinding(
        PointerScrollEvent(
          position: _pointer.value.at,
          scrollDelta: by / steps.toDouble(),
        ),
      );
      await _frame();
    }
  }

  /// Takes the mouse away.
  Future<void> leave() async {
    final mouse = _mouse;
    _mouse = null;
    if (mouse == null) return;
    await mouse.moveTo(const Offset(-50, -50));
    await mouse.removePointer();
    _pointer.value = _Pointer(_pointer.value.at, visible: false, down: false);
  }

  /// Types [text] a letter at a time into the field that has the focus, or into
  /// [into] after clicking it.
  Future<void> type(String text, {Object? into, int perLetter = 80}) async {
    if (into != null) await tap(into, then: 160);
    final start = tester.testTextInput.editingState?['text'] as String? ?? '';
    for (var i = 1; i <= text.length; i++) {
      final value = start + text.substring(0, i);
      tester.testTextInput.updateEditingValue(
        TextEditingValue(
          text: value,
          selection: TextSelection.collapsed(offset: value.length),
        ),
      );
      await wait(perLetter);
    }
  }

  /// Presses and releases [key].
  Future<void> key(LogicalKeyboardKey key, {int then = 400}) async {
    await tester.sendKeyEvent(key);
    await wait(then);
  }

  Future<void> _settleLoads() async {
    // Pictures decode in real time. Waiting for them here keeps the frame they
    // appear on the same in every recording.
    for (var i = 0; i < 200; i++) {
      if (PaintingBinding.instance.imageCache.pendingImageCount == 0) return;
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 5)),
      );
      await tester.pump();
    }
  }

  Future<void> _frame() async {
    await tester.pump(kFrame);
    await _settleLoads();
    final boundary =
        _boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    await tester.runAsync(() async {
      final image = await boundary.toImage(pixelRatio: _ratio);
      final data = await image.toByteData();
      image.dispose();
      final bytes = data!.buffer.asUint8List();
      _prints.add(fingerprint(bytes));
      final sink = _sink;
      if (sink != null) {
        sink.add(bytes);
        await sink.flush();
      }
    });
  }
}

/// Two hashes of a frame. The shifts bring the high bits down: multiplying only
/// carries upward, so without them two changes to high bits cancel out.
String fingerprint(Uint8List bytes) {
  var a = 0x811c9dc5;
  var b = 0x1000193;
  for (final word in bytes.buffer.asUint32List()) {
    a = ((a ^ word) * 0x01000193) & 0xffffffff;
    a ^= a >> 15;
    b = ((b + word) * 0x85ebca6b) & 0xffffffff;
    b ^= b >> 13;
  }
  return a.toRadixString(16).padLeft(8, '0') +
      b.toRadixString(16).padLeft(8, '0');
}

@immutable
class _Pointer {
  const _Pointer(
    this.at, {
    required this.visible,
    required this.down,
    this.touch = false,
  });
  final Offset at;
  final bool visible;
  final bool down;
  final bool touch;
}

class _PointerPainter extends CustomPainter {
  _PointerPainter(this.pointer, this.scale) : super(repaint: pointer);
  final ValueListenable<_Pointer> pointer;
  final double scale;

  @override
  void paint(Canvas canvas, Size size) {
    final p = pointer.value;
    if (!p.visible) return;
    if (p.touch) {
      canvas
        ..drawCircle(p.at, 13 * scale, Paint()..color = const Color(0x99828290))
        ..drawCircle(p.at, 13 * scale, _line(const Color(0xDDFFFFFF)));
      return;
    }
    if (p.down) {
      canvas.drawCircle(p.at, 10 * scale, _line(const Color(0xDDFFFFFF)));
    }
    final arrow = Path()
      ..moveTo(0, 0)
      ..lineTo(0, 15)
      ..lineTo(3.6, 11.6)
      ..lineTo(6, 17)
      ..lineTo(8.6, 15.9)
      ..lineTo(6.2, 10.6)
      ..lineTo(11, 10.4)
      ..close();
    canvas
      ..save()
      ..translate(p.at.dx, p.at.dy)
      ..scale(scale)
      ..drawPath(arrow, _line(const Color(0xFFFFFFFF), 2.6))
      ..drawPath(arrow, Paint()..color = const Color(0xFF000000))
      ..restore();
  }

  Paint _line(Color color, [double width = 1.5]) => Paint()
    ..style = PaintingStyle.stroke
    ..strokeJoin = StrokeJoin.round
    ..strokeWidth = width
    ..color = color;

  @override
  bool shouldRepaint(_PointerPainter old) => false;
}

class _Silent extends BeuiSoundOutput {
  const _Silent();
  @override
  void play(BeuiSound sound, {required double volume, required double pitch}) {}
}

class _NoScrollbars extends MaterialScrollBehavior {
  const _NoScrollbars();
  @override
  Widget buildScrollbar(
    BuildContext context,
    Widget child,
    ScrollableDetails details,
  ) => child;
}

/// Records [entry] as [scene] says, into [out].
Future<void> record(
  WidgetTester tester,
  ExploreEntry entry,
  Scene scene,
  Directory out, {
  bool gif = true,
}) async {
  HttpOverrides.global = FixtureHttpOverrides();
  BeuiSoundOutput.instance = const _Silent();
  debugDisableShadows = false;
  debugDefaultTargetPlatformOverride = TargetPlatform.macOS;

  // Drag and drop asks for a native window. There is none here.
  // Its plugin reports that, which is not what a recording checks.
  const engine = MethodChannel('dev.irondash.engine_context');
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
    engine,
    (call) => Completer<Object?>().future,
  );

  final size = Size(scene.width, scene.width * 0.75);
  tester.view
    ..physicalSize = size
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  Process? ffmpeg;
  final file = File('${out.path}/${entry.slug}.gif');
  if (gif) {
    ffmpeg = await tester.runAsync(
      () => Process.start('ffmpeg', [
        ...['-v', 'error', '-y', '-f', 'rawvideo', '-pix_fmt', 'rgba'],
        ...['-s', '${kOutput.width.toInt()}x${kOutput.height.toInt()}'],
        ...['-r', '25', '-i', '-', '-filter_complex'],
        '${scene.heavy ? 'fps=12.5,scale=480:-1,' : ''}'
            'split[a][b];[a]palettegen=max_colors=160:stats_mode=full[p];'
            '[b][p]paletteuse=dither=bayer:bayer_scale=4:diff_mode=rectangle',
        file.path,
      ]),
    );
    unawaited(ffmpeg!.stdout.drain<void>());
    unawaited(ffmpeg.stderr.transform(utf8.decoder).forEach(stderr.write));
  }

  final stage = Stage._(tester, ffmpeg?.stdin, kOutput.width / size.width);
  final started = clock.now();
  try {
    await runZoned(
      () => withClock(
        Clock(
          () => kNow.add(tester.binding.clock.now().difference(_epoch(tester))),
        ),
        () => _play(tester, entry, scene, stage, size),
      ),
      zoneValues: {#beuiRandomSeed: scene.seed},
    );
  } finally {
    debugDisableShadows = true;
    debugDefaultTargetPlatformOverride = null;
    if (ffmpeg != null) {
      final code = await tester.runAsync(() async {
        await ffmpeg!.stdin.close();
        return ffmpeg!.exitCode;
      });
      expect(code, 0, reason: 'ffmpeg could not write ${file.path}');
    }
    _epochs.remove(tester);
  }
  assert(!clock.now().isBefore(started));
  expect(stage._prints, isNotEmpty, reason: 'The scene records nothing');

  File('${out.path}/${entry.slug}.json').writeAsStringSync(
    jsonEncode({
      'slug': entry.slug,
      'title': entry.title,
      'section': entry.section.title,
      'frames': stage._prints,
    }),
  );
}

final Map<WidgetTester, DateTime> _epochs = {};
DateTime _epoch(WidgetTester tester) =>
    _epochs[tester] ??= tester.binding.clock.now();

Future<void> _play(
  WidgetTester tester,
  ExploreEntry entry,
  Scene scene,
  Stage stage,
  Size size,
) async {
  final gallery = beuiGalleryTheme(BeuiColorTheme.defaultMono, Brightness.dark);
  const symbols = ['Preview Symbols', 'Preview Blocks'];
  final theme = gallery.copyWith(
    textTheme: gallery.textTheme.apply(fontFamilyFallback: symbols),
    primaryTextTheme: gallery.primaryTextTheme.apply(
      fontFamilyFallback: symbols,
    ),
  );
  final inner = scene.inner ?? size.width - scene.pad * 2;
  await tester.pumpWidget(
    RepaintBoundary(
      key: stage._boundary,
      child: CustomPaint(
        foregroundPainter: _PointerPainter(stage._pointer, size.width / 480),
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: theme,
          scrollBehavior: const _NoScrollbars(),
          home: Scaffold(
            body: SingleChildScrollView(
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: size.height),
                child: Align(
                  alignment: scene.top ? Alignment.topCenter : Alignment.center,
                  heightFactor: 1,
                  child: Padding(
                    padding: EdgeInsets.symmetric(vertical: scene.pad),
                    child: SizedBox(
                      width: inner,
                      child: Center(
                        heightFactor: 1,
                        child: Builder(builder: scene.builder ?? entry.builder),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  // Shaders and pictures load in real time. Let them, before the first frame.
  for (var i = 0; i < 6; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 15)),
    );
    await tester.pump();
  }
  await stage._settleLoads();
  final focus = scene.focus;
  if (focus != null) {
    await Scrollable.ensureVisible(
      tester.element(focus().first),
      alignment: 0.5,
    );
    await tester.pump();
  }

  await scene.act(stage);
  await stage.leave();
  expect(tester.takeException(), isNull);

  // Unmount, and let what is still counting down finish.
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump(const Duration(seconds: 30));
}
