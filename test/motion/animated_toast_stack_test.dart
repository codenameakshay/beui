import 'dart:async';
import 'dart:ui';

import 'package:beui/beui.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import '../support.dart';

Widget _wrap(Widget child, {bool reduce = false}) =>
    beuiTestApp(child, alignment: Alignment.bottomRight, reduce: reduce);

BeuiToast _toast(
  String id, {
  String? title,
  String? description,
  BeuiToastStatus status = BeuiToastStatus.neutral,
  BeuiToastAction? action,
  bool dismissible = true,
}) => BeuiToast(
  id: id,
  title: title ?? 'Toast $id',
  description: description,
  status: status,
  action: action,
  dismissible: dismissible,
);

final Finder _closeButton = find.byWidgetPredicate(
  (w) => w is Semantics && w.properties.label == 'Dismiss toast',
);

class _Sounds extends BeuiSoundOutput {
  final List<String> names = [];

  @override
  void play(BeuiSound sound, {required double volume, required double pitch}) =>
      names.add(sound.name);
}

void main() {
  group('BeuiToastController', () {
    test('show adds a toast and returns its id', () {
      final c = BeuiToastController();
      final id = c.show(title: 'Saved');
      expect(c.toasts, hasLength(1));
      expect(c.toasts.single.id, id);
      expect(c.toasts.single.title, 'Saved');
      c.dispose();
    });

    test('dismiss removes and clear empties', () {
      final c = BeuiToastController();
      final a = c.show(title: 'A');
      c.show(title: 'B');
      c.dismiss(a);
      expect(c.toasts.map((t) => t.title), ['B']);
      c.clear();
      expect(c.toasts, isEmpty);
      c.dispose();
    });

    test('limit drops the oldest toasts (source slice(-limit))', () {
      final c = BeuiToastController(limit: 2);
      c.show(title: 'A');
      c.show(title: 'B');
      c.show(title: 'C');
      expect(c.toasts.map((t) => t.title), ['B', 'C']);
      c.dispose();
    });

    test('update patches fields in place', () {
      final c = BeuiToastController();
      final id = c.show(title: 'Working', status: BeuiToastStatus.loading);
      c.update(id, title: 'Done', status: BeuiToastStatus.success);
      expect(c.toasts.single.title, 'Done');
      expect(c.toasts.single.status, BeuiToastStatus.success);
      c.dispose();
    });

    test('auto-dismisses after its duration (default 4000ms)', () {
      fakeAsync((async) {
        final c = BeuiToastController();
        c.show(title: 'Bye');
        async.elapse(const Duration(milliseconds: 3900));
        expect(c.toasts, hasLength(1));
        async.elapse(const Duration(milliseconds: 200));
        expect(c.toasts, isEmpty);
        c.dispose();
      });
    });

    test('Duration.zero means sticky (no auto-dismiss)', () {
      fakeAsync((async) {
        final c = BeuiToastController();
        c.show(title: 'Pinned', duration: Duration.zero);
        async.elapse(const Duration(seconds: 30));
        expect(c.toasts, hasLength(1));
        c.dispose();
      });
    });

    test('updating duration re-arms the timer (source resets createdAt)', () {
      fakeAsync((async) {
        final c = BeuiToastController(
          defaultDuration: const Duration(seconds: 2),
        );
        final id = c.show(title: 'Long job');
        async.elapse(const Duration(milliseconds: 1500));
        c.update(id, duration: const Duration(seconds: 2));
        async.elapse(const Duration(milliseconds: 1900));
        expect(c.toasts, hasLength(1), reason: 'timer restarted on update');
        async.elapse(const Duration(milliseconds: 200));
        expect(c.toasts, isEmpty);
        c.dispose();
      });
    });

    test('notifies listeners on show/update/dismiss', () {
      final c = BeuiToastController();
      var ticks = 0;
      c.addListener(() => ticks++);
      final id = c.show(title: 'A');
      c.update(id, title: 'B');
      c.dismiss(id);
      expect(ticks, 3);
      c.dispose();
    });

    test('pause holds the countdown and resume finishes it', () {
      fakeAsync((async) {
        final c = BeuiToastController();
        c.show(title: 'Read me');
        async.elapse(const Duration(seconds: 3));
        c.pause();
        async.elapse(const Duration(minutes: 1));
        expect(c.toasts, hasLength(1));
        c.show(title: 'Arrived while held');
        c.resume();
        async.elapse(const Duration(milliseconds: 1100));
        expect(c.toasts.single.title, 'Arrived while held');
        async.elapse(const Duration(seconds: 3));
        expect(c.toasts, isEmpty);
        c.dispose();
      });
    });

    test('loading never times out, and settling starts a full countdown', () {
      fakeAsync((async) {
        final c = BeuiToastController();
        final id = c.loading('Publishing');
        async.elapse(const Duration(minutes: 5));
        c.update(id, status: BeuiToastStatus.success);
        async.elapse(const Duration(milliseconds: 3900));
        expect(c.toasts, hasLength(1));
        async.elapse(const Duration(milliseconds: 200));
        expect(c.toasts, isEmpty);
        c.dispose();
      });
    });

    test('showing an existing id updates it in place, countdown kept', () {
      fakeAsync((async) {
        final c = BeuiToastController();
        final a = c.show(title: 'A');
        c.show(title: 'B', duration: Duration.zero);
        async.elapse(const Duration(seconds: 3));
        c.show(id: a, title: 'A2');
        expect(c.toasts.map((t) => t.title), ['A2', 'B']);
        async.elapse(const Duration(milliseconds: 1100));
        expect(c.toasts.map((t) => t.title), ['B']);
        c.dispose();
      });
    });

    test('promise turns loading into its result', () {
      fakeAsync((async) {
        final c = BeuiToastController();
        final work = Completer<String>();
        c.promise(
          work.future,
          loading: 'Publishing',
          success: (site) => 'Published to $site',
        );
        expect(c.toasts.single.status, BeuiToastStatus.loading);
        work.complete('beui.dev');
        async.flushMicrotasks();
        expect(c.toasts.single.title, 'Published to beui.dev');
        expect(c.toasts.single.status, BeuiToastStatus.success);

        c.clear();
        final fails = Completer<void>();
        c.promise(fails.future, loading: 'Saving', error: (e) => 'Failed: $e');
        fails.completeError('offline');
        async.flushMicrotasks();
        expect(c.toasts.single.title, 'Failed: offline');

        c.clear();
        final quiet = Completer<void>();
        c.promise(quiet.future, loading: 'Syncing');
        quiet.complete();
        async.flushMicrotasks();
        expect(c.toasts, isEmpty, reason: 'nothing to show for success');

        final late = Completer<void>();
        c.promise(late.future, loading: 'x', success: (_) => 'y');
        c.dispose();
        late.complete();
        async.flushMicrotasks(); // must not touch the disposed controller
      });
    });

    test('onAutoClose fires on timeout only', () {
      fakeAsync((async) {
        final closed = <String>[];
        final c = BeuiToastController();
        final a = c.show(title: 'A', onAutoClose: (t) => closed.add(t.title));
        c.show(title: 'B', onAutoClose: (t) => closed.add(t.title));
        c.dismiss(a);
        async.elapse(const Duration(seconds: 5));
        expect(closed, ['B']);
        c.dispose();
      });
    });
  });

  group('BeuiAnimatedToastStack', () {
    Rect rect(WidgetTester tester, String text) =>
        tester.getRect(find.text(text));
    Future<TestGesture> hover(WidgetTester tester, Finder finder) async {
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset.zero);
      addTearDown(mouse.removePointer);
      await mouse.moveTo(tester.getCenter(finder));
      await tester.pumpAndSettle();
      return mouse;
    }

    testWidgets('one line is a 36px pill; a description makes it a card', (
      tester,
    ) async {
      await tester.pumpWidget(
        _wrap(BeuiAnimatedToastStack(toasts: [_toast('a')])),
      );
      expect(tester.getSize(find.byType(BeuiAnimatedToastStack)).height, 36);
      expect(tester.getSize(find.byType(BeuiAnimatedToastStack)).width, 360);
      await tester.pumpWidget(
        _wrap(
          BeuiAnimatedToastStack(toasts: [_toast('b', description: 'More')]),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('More'), findsOneWidget);
      // py-2.5 (20) + two 18px lines + gap 2 + the 1px borders.
      expect(
        tester.getSize(find.byType(BeuiAnimatedToastStack)).height,
        closeTo(60, 0.5),
      );
    });

    testWidgets('closed shows only the newest; hover fans out maxVisible', (
      tester,
    ) async {
      final events = <String>[];
      await tester.pumpWidget(
        _wrap(
          BeuiAnimatedToastStack(
            toasts: [for (var i = 0; i < 4; i++) _toast('$i')],
            onPause: () => events.add('pause'),
            onResume: () => events.add('resume'),
          ),
        ),
      );
      expect(find.text('Toast 3'), findsOneWidget);
      expect(find.text('Toast 2'), findsNothing);

      final mouse = await hover(tester, find.text('Toast 3'));
      expect(find.text('Toast 0'), findsNothing);
      // Bottom stack: newest at the edge, older ones above, 8px apart.
      expect(
        rect(tester, 'Toast 3').top - rect(tester, 'Toast 2').top,
        closeTo(44, 0.5),
      );
      expect(
        rect(tester, 'Toast 2').top - rect(tester, 'Toast 1').top,
        closeTo(44, 0.5),
      );
      expect(events, ['pause']);

      // Crossing the gap must not fold the list.
      await mouse.moveTo(Offset.zero);
      await tester.pump(const Duration(milliseconds: 80));
      await mouse.moveTo(tester.getCenter(find.text('Toast 2')));
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('Toast 1'), findsOneWidget);

      await mouse.moveTo(Offset.zero);
      await tester.pump(const Duration(milliseconds: 130));
      await tester.pumpAndSettle();
      expect(find.text('Toast 2'), findsNothing);
      expect(events, ['pause', 'resume']);
    });

    testWidgets('a top stack hangs down from its edge', (tester) async {
      await tester.pumpWidget(
        _wrap(
          BeuiAnimatedToastStack(
            expand: true,
            position: BeuiToastPosition.topRight,
            toasts: [_toast('old'), _toast('new')],
          ),
        ),
      );
      expect(
        rect(tester, 'Toast old').top,
        greaterThan(rect(tester, 'Toast new').top),
      );
    });

    testWidgets('a touch tap opens the stack and a tap elsewhere closes it', (
      tester,
    ) async {
      await tester.pumpWidget(
        _wrap(BeuiAnimatedToastStack(toasts: [_toast('a'), _toast('b')])),
      );
      await tester.tap(find.text('Toast b'));
      await tester.pumpAndSettle();
      expect(find.text('Toast a'), findsOneWidget);
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();
      expect(find.text('Toast a'), findsNothing);
    });

    testWidgets('the hotkey opens the stack and Esc closes it', (tester) async {
      await tester.pumpWidget(
        _wrap(BeuiAnimatedToastStack(toasts: [_toast('a'), _toast('b')])),
      );
      await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyT);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
      await tester.pumpAndSettle();
      expect(find.text('Toast a'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.text('Toast a'), findsNothing);
    });

    testWidgets('the close button is opt-in and reports the toast', (
      tester,
    ) async {
      final dismissed = <String>[];
      BeuiToast? own;
      Widget stack({required bool close, bool dismissible = true}) => _wrap(
        BeuiAnimatedToastStack(
          closeButton: close,
          toasts: [
            BeuiToast(
              id: 'a',
              title: 'Toast a',
              dismissible: dismissible,
              onDismiss: (t) => own = t,
            ),
          ],
          onDismiss: dismissed.add,
        ),
      );
      await tester.pumpWidget(stack(close: false));
      expect(_closeButton, findsNothing);
      await tester.pumpWidget(stack(close: true, dismissible: false));
      expect(_closeButton, findsNothing);
      await tester.pumpWidget(stack(close: true));
      await tester.tap(_closeButton);
      expect(dismissed, ['a']);
      expect(own?.id, 'a');
      await tester.pumpAndSettle();
    });

    testWidgets('action and cancel close the toast unless kept open', (
      tester,
    ) async {
      final log = <String>[];
      BeuiToastAction action(String label, {bool keepOpen = false}) =>
          BeuiToastAction(
            label: label,
            keepOpen: keepOpen,
            onPressed: (t) => log.add('$label ${t.id}'),
          );
      Widget stack(BeuiToast toast) => _wrap(
        BeuiAnimatedToastStack(
          toasts: [toast],
          onDismiss: (id) => log.add('closed $id'),
        ),
      );
      await tester.pumpWidget(
        stack(
          BeuiToast(
            id: 'a',
            title: 'Delete?',
            action: action('Undo', keepOpen: true),
            cancel: action('Keep'),
          ),
        ),
      );
      await tester.tap(find.text('Undo'));
      expect(log, ['Undo a']);
      await tester.tap(find.text('Keep'));
      expect(log, ['Undo a', 'Keep a', 'closed a']);
      log.clear();
      await tester.pumpWidget(
        stack(BeuiToast(id: 'a', title: 'Moved', action: action('Undo'))),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Undo'));
      expect(log, ['Undo a', 'closed a']);
    });

    testWidgets('a removed toast animates out while the next comes forward', (
      tester,
    ) async {
      await tester.pumpWidget(
        _wrap(BeuiAnimatedToastStack(toasts: [_toast('a'), _toast('b')])),
      );
      await tester.pumpWidget(
        _wrap(BeuiAnimatedToastStack(toasts: [_toast('a')])),
      );
      await tester.pump(const Duration(milliseconds: 60));
      expect(find.text('Toast b'), findsOneWidget, reason: 'still leaving');
      expect(find.text('Toast a'), findsOneWidget);
      await tester.pumpAndSettle();
      expect(find.text('Toast b'), findsNothing);
      expect(find.text('Toast a'), findsOneWidget);
    });

    testWidgets('open rows glide closed and a leaving row stays put', (
      tester,
    ) async {
      Widget stack(List<String> ids) => _wrap(
        BeuiAnimatedToastStack(
          expand: true,
          toasts: [for (final id in ids) _toast(id)],
        ),
      );
      await tester.pumpWidget(stack(['a', 'b', 'c']));
      final a = rect(tester, 'Toast a').top, b = rect(tester, 'Toast b').top;
      await tester.pumpWidget(stack(['a', 'c']));
      await tester.pump(const Duration(milliseconds: 40));
      expect(rect(tester, 'Toast a').top, inExclusiveRange(a, a + 44));
      expect(rect(tester, 'Toast b').top, inInclusiveRange(b, b + 8));
      await tester.pumpAndSettle();
      expect(rect(tester, 'Toast a').top, closeTo(a + 44, 0.5));
      expect(find.text('Toast b'), findsNothing);
    });

    testWidgets('a status update swaps in place', (tester) async {
      Widget stack(BeuiToastStatus status, String title) => _wrap(
        BeuiAnimatedToastStack(
          toasts: [_toast('a', title: title, status: status)],
        ),
      );
      await tester.pumpWidget(stack(BeuiToastStatus.loading, 'Publishing'));
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpWidget(stack(BeuiToastStatus.success, 'Published'));
      await tester.pump(const Duration(milliseconds: 60));
      expect(find.text('Publishing'), findsOneWidget);
      expect(maxBlurSigma(tester), greaterThan(0));
      // The spinner is gone, so the tree can settle.
      await tester.pumpAndSettle();
      expect(find.text('Publishing'), findsNothing);
      expect(find.text('Published'), findsOneWidget);
    });

    for (final (name, by, dismisses) in [
      ('right past 48px', const Offset(90, 0), true),
      ('left past 48px', const Offset(-90, 0), true),
      ('toward the edge', const Offset(0, 90), true),
      ('away from the edge', const Offset(0, -90), false),
      ('a short way', const Offset(30, 0), false),
    ]) {
      testWidgets('swiping $name ${dismisses ? 'dismisses' : 'springs back'}', (
        tester,
      ) async {
        final dismissed = <String>[];
        await tester.pumpWidget(
          _wrap(
            Padding(
              padding: const EdgeInsets.all(120),
              child: BeuiAnimatedToastStack(
                toasts: [_toast('a')],
                onDismiss: dismissed.add,
              ),
            ),
          ),
        );
        final start = rect(tester, 'Toast a');
        await tester.timedDrag(
          find.text('Toast a'),
          by,
          const Duration(milliseconds: 600),
        );
        expect(dismissed, dismisses ? ['a'] : isEmpty);
        // The consumer kept it, so either way it comes back to rest.
        await tester.pumpAndSettle();
        expect(
          (rect(tester, 'Toast a').topLeft - start.topLeft).distance,
          lessThan(0.5),
        );
      });
    }

    testWidgets('reduced motion fades without moving, and still swipes', (
      tester,
    ) async {
      final dismissed = <String>[];
      Widget stack(List<BeuiToast> toasts) => _wrap(
        BeuiAnimatedToastStack(toasts: toasts, onDismiss: dismissed.add),
        reduce: true,
      );
      await tester.pumpWidget(stack([]));
      await tester.pumpWidget(stack([_toast('a')]));
      await tester.pump(const Duration(milliseconds: 20));
      final early = rect(tester, 'Toast a');
      expect(maxBlurSigma(tester), 0);
      await tester.pumpAndSettle();
      expect(rect(tester, 'Toast a'), early);
      await tester.drag(find.text('Toast a'), const Offset(140, 0));
      await tester.pumpAndSettle();
      expect(dismissed, ['a']);
    });

    testWidgets('announces every toast, shown or tucked behind', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        _wrap(
          BeuiAnimatedToastStack(
            toasts: [
              _toast('a', description: 'Hidden'),
              _toast('b'),
            ],
          ),
        ),
      );
      expect(
        tester.getSemantics(find.text('Toast b')),
        matchesSemantics(label: 'Toast b', isLiveRegion: true),
      );
      expect(find.bySemanticsLabel('Toast a. Hidden'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('sounds once per update, for arrivals and settled results', (
      tester,
    ) async {
      final output = _Sounds();
      final previous = BeuiSoundOutput.instance;
      BeuiSoundOutput.instance = output;
      addTearDown(() => BeuiSoundOutput.instance = previous);
      Widget stack(List<BeuiToast> toasts) =>
          _wrap(BeuiAnimatedToastStack(sound: true, toasts: toasts));
      final saved = _toast('a', status: BeuiToastStatus.success);
      await tester.pumpWidget(stack([saved]));
      expect(output.names, isEmpty, reason: 'already on screen');
      await tester.pumpWidget(
        stack([saved, _toast('b'), _toast('c', status: BeuiToastStatus.error)]),
      );
      expect(output.names, ['Error']);
      await tester.pumpWidget(
        stack([saved, _toast('b', status: BeuiToastStatus.loading)]),
      );
      expect(output.names, ['Error']);
      await tester.pumpWidget(
        stack([saved, _toast('b', status: BeuiToastStatus.success)]),
      );
      expect(output.names, ['Error', 'Success']);
      await tester.pumpAndSettle();
    });

    testWidgets('disposing mid-animation is clean', (tester) async {
      await tester.pumpWidget(_wrap(BeuiAnimatedToastStack(toasts: const [])));
      await tester.pumpWidget(
        _wrap(
          BeuiAnimatedToastStack(
            toasts: [_toast('a', status: BeuiToastStatus.loading)],
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 30));
      await tester.pumpWidget(const SizedBox());
      expect(tester.takeException(), isNull);
    });
  });

  group('BeuiToaster', () {
    Widget app(BeuiToastController c, {BeuiToaster Function(Widget)? wrap}) =>
        MaterialApp(
          theme: ThemeData(extensions: [BeuiColors.light()]),
          builder: (context, child) =>
              wrap?.call(child!) ??
              BeuiToaster(controller: c, closeButton: true, child: child!),
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () => showDialog<void>(
                context: context,
                builder: (_) => const Center(child: Text('dialog')),
              ),
              child: const Text('open'),
            ),
          ),
        );

    testWidgets('shows above a dialog, holds while read, then closes', (
      tester,
    ) async {
      final c = BeuiToastController();
      addTearDown(c.dispose);
      await tester.pumpWidget(app(c));
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      c.success('Saved');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(tester.takeException(), isNull);
      expect(find.text('Saved').hitTestable(), findsOneWidget);

      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset.zero);
      addTearDown(mouse.removePointer);
      await mouse.moveTo(tester.getCenter(find.text('Saved')));
      await tester.pump();
      await tester.pump(const Duration(seconds: 20));
      expect(c.toasts, hasLength(1));
      await mouse.moveTo(Offset.zero);
      await tester.pump(const Duration(milliseconds: 130));
      await tester.pump();
      await tester.pump(const Duration(seconds: 4));
      await tester.pumpAndSettle();
      expect(find.text('Saved'), findsNothing);
    });

    testWidgets('leaves the app under it interactive', (tester) async {
      final c = BeuiToastController();
      addTearDown(c.dispose);
      await tester.pumpWidget(app(c));
      c.show(title: 'Hi', duration: Duration.zero);
      await tester.pumpAndSettle();
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(find.text('dialog'), findsOneWidget);
    });

    testWidgets("a toast's own position gets its own stack", (tester) async {
      final c = BeuiToastController();
      addTearDown(c.dispose);
      await tester.pumpWidget(app(c));
      c
        ..show(title: 'Bottom', duration: Duration.zero)
        ..show(
          title: 'Top',
          duration: Duration.zero,
          position: BeuiToastPosition.topCenter,
        );
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(find.text('Top')).dy, lessThan(60));
      expect(tester.getTopLeft(find.text('Bottom')).dy, greaterThan(500));
    });

    testWidgets('the global beuiToast needs no controller', (tester) async {
      await tester.pumpWidget(
        app(beuiToast, wrap: (child) => BeuiToaster(child: child)),
      );
      beuiToast.message('Link copied');
      await tester.pumpAndSettle();
      expect(find.text('Link copied'), findsOneWidget);
      beuiToast.clear();
      await tester.pumpAndSettle();
    });
  });
}
