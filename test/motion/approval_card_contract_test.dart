import 'package:beui/beui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support.dart';

/// The child at 2x text scale, as a user with large type would see it.
Widget _scaled2(Widget child) => Builder(
  builder: (context) => MediaQuery(
    data: MediaQuery.of(
      context,
    ).copyWith(textScaler: const TextScaler.linear(2)),
    child: child,
  ),
);

/// Presses Tab until [done] holds.
Future<void> _tabUntil(WidgetTester tester, bool Function() done) async {
  for (var i = 0; i < 30; i++) {
    if (done()) return;
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
  }
  fail('Tab never reached the field');
}

/// Presses Tab until the nearest focus of [target] is the primary focus.
Future<void> _tabTo(WidgetTester tester, Finder target) async {
  for (var i = 0; i < 30; i++) {
    if (_reached(tester, target)) return;
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
  }
  fail('Tab never reached the target');
}

/// Whether the primary focus belongs to [target]: its nearest focus is the
/// focus, or the focus sits inside it (a checkbox whose focus wraps its box).
bool _reached(WidgetTester tester, Finder target) {
  final primary = FocusManager.instance.primaryFocus;
  if (primary == null) return false;
  final element = tester.element(target.first);
  if (Focus.maybeOf(element) == primary) return true;
  final context = primary.context;
  if (context == null) return false;
  var inside = false;
  context.visitAncestorElements((ancestor) {
    if (ancestor == element) {
      inside = true;
      return false;
    }
    return true;
  });
  return inside;
}

const _scope = BeuiApprovalCardQuestion(
  id: 'scope',
  title: 'Scope?',
  autoAdvance: false,
  options: [
    BeuiApprovalCardOption(value: 'a', label: 'Narrow'),
    BeuiApprovalCardOption(value: 'b', label: 'Wide'),
  ],
);

const _checks = BeuiApprovalCardQuestion(
  id: 'checks',
  title: 'Checks?',
  multiple: true,
  options: [
    BeuiApprovalCardOption(value: 'x', label: 'Lint'),
    BeuiApprovalCardOption(value: 'y', label: 'Tests'),
  ],
);

const _note = BeuiApprovalCardQuestion(
  id: 'note',
  title: 'Note?',
  allowCustom: true,
);

/// A two-step card whose step a test drives from outside.
class _Stepped extends StatelessWidget {
  const _Stepped({
    required this.step,
    this.onStepChange,
    this.status = BeuiApprovalCardStatus.pending,
    this.labels,
    this.questions = const [_scope, _checks],
  });

  final int step;
  final ValueChanged<int>? onStepChange;
  final BeuiApprovalCardStatus status;
  final Map<String, String>? labels;
  final List<BeuiApprovalCardQuestion> questions;

  @override
  Widget build(BuildContext context) => BeuiApprovalCard(
    questions: questions,
    step: step,
    onStepChange: onStepChange,
    status: status,
    labels: labels,
  );
}

void main() {
  group('BeuiApprovalCard contract', () {
    testWidgets('labels override the question and simple-path strings', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        beuiTestApp(
          BeuiApprovalCard(
            questions: const [
              BeuiApprovalCardQuestion(
                id: 'q',
                title: 'Frage?',
                allowCustom: true,
                autoAdvance: false,
                options: [BeuiApprovalCardOption(value: 'a', label: 'Ja')],
              ),
              BeuiApprovalCardQuestion(id: 'r', title: 'Noch eine?'),
            ],
            labels: const {
              'title': 'Titel',
              'stepCount': '{current} von {total}',
              'questionProgress': 'Frage {current} von {total}',
              'previousQuestion': 'Zurück',
              'nextQuestion': 'Weiter',
              'submit': 'Senden',
              'customPlaceholder': 'Andere Antwort…',
              'dismiss': 'Schließen',
              'inputRequired': 'Antwort nötig',
            },
            onDismiss: () {},
          ),
          width: 400,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('1 von 2'), findsOneWidget);
      expect(find.text('Andere Antwort…'), findsOneWidget);
      expect(find.text('Antwort nötig'), findsNothing);
      expect(find.semantics.byLabel('Frage 1 von 2').evaluate().length, 1);
      expect(find.semantics.byLabel('Zurück').evaluate().length, 1);
      expect(find.semantics.byLabel('Weiter').evaluate().length, 1);
      expect(find.semantics.byLabel('Schließen').evaluate().length, 1);

      await tester.tap(find.text('Ja'));
      await tester.pump();
      await tester.tap(find.bySemanticsLabel('Weiter'));
      await tester.pumpAndSettle();
      expect(find.text('2 von 2'), findsOneWidget);
      expect(find.semantics.byLabel('Senden').evaluate().length, 1);
      handle.dispose();
    });

    testWidgets('every status key names the status in the simple path', (
      tester,
    ) async {
      const labels = {
        'submitting': 'Wird gesendet',
        'approved': 'Genehmigt',
        'rejected': 'Abgelehnt',
        'changesRequested': 'Änderungen erbeten',
        'answered': 'Antwort gesendet',
      };
      const expected = {
        BeuiApprovalCardStatus.submitting: 'Wird gesendet',
        BeuiApprovalCardStatus.approved: 'Genehmigt',
        BeuiApprovalCardStatus.rejected: 'Abgelehnt',
        BeuiApprovalCardStatus.changesRequested: 'Änderungen erbeten',
        BeuiApprovalCardStatus.answered: 'Antwort gesendet',
      };
      for (final entry in expected.entries) {
        await tester.pumpWidget(
          beuiTestApp(
            BeuiApprovalCard(
              status: entry.key,
              labels: labels,
              onApprove: () {},
            ),
            width: 400,
          ),
        );
        await tester.pump(const Duration(milliseconds: 400));
        expect(find.text(entry.value), findsWidgets, reason: '${entry.key}');
      }
    });

    testWidgets('the step counter goes through the number formatter', (
      tester,
    ) async {
      await tester.pumpWidget(
        BeuiLocaleProvider(
          formatNumber: (n) => 'N$n',
          child: beuiTestApp(
            _Stepped(step: 0, labels: const {'stepCount': '{current}/{total}'}),
            width: 400,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('N1/N2'), findsOneWidget);
    });

    testWidgets('a controlled step stays with the parent until it moves', (
      tester,
    ) async {
      final requested = <int>[];
      await tester.pumpWidget(
        beuiTestApp(_Stepped(step: 0, onStepChange: requested.add), width: 400),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Narrow'));
      await tester.pump();
      await tester.tap(find.bySemanticsLabel('Next question'));
      await tester.pumpAndSettle();
      expect(requested, [1]);
      expect(find.text('Scope?'), findsOneWidget, reason: 'still step one');

      await tester.pumpWidget(
        beuiTestApp(_Stepped(step: 1, onStepChange: requested.add), width: 400),
      );
      await tester.pumpAndSettle();
      expect(find.text('Checks?'), findsOneWidget);
      expect(requested, [1], reason: 'moving the step asks nothing more');
    });

    testWidgets('an uncontrolled card moves its own step', (tester) async {
      await tester.pumpWidget(
        beuiTestApp(
          BeuiApprovalCard(
            questions: const [_scope, _checks],
            onApprove: () {},
          ),
          width: 400,
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Wide'));
      await tester.pump();
      await tester.tap(find.bySemanticsLabel('Next question'));
      await tester.pumpAndSettle();
      expect(find.text('Checks?'), findsOneWidget);
      expect(find.text('2/2'), findsOneWidget);
    });

    testWidgets('two checkboxes ticked in one frame are both kept', (
      tester,
    ) async {
      List<BeuiApprovalCardAnswer>? last;
      await tester.pumpWidget(
        beuiTestApp(
          BeuiApprovalCard(
            questions: const [_checks],
            onAnswersChange: (answers) => last = [answers.values.single],
            onSubmit: (_) {},
          ),
          width: 400,
        ),
      );
      await tester.pumpAndSettle();
      // No frame between the two taps: the second must build on the first.
      await tester.tap(find.text('Lint'));
      await tester.tap(find.text('Tests'));
      await tester.pump();
      expect(last!.single.selected, ['x', 'y']);
    });

    testWidgets('a controlled answer map is shown and asks for changes', (
      tester,
    ) async {
      BeuiApprovalCardAnswers? seen;
      await tester.pumpWidget(
        beuiTestApp(
          BeuiApprovalCard(
            questions: const [_scope],
            answers: const {
              'scope': BeuiApprovalCardAnswer(selected: ['b']),
            },
            onAnswersChange: (answers) => seen = answers,
          ),
          width: 400,
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Narrow'));
      await tester.pump();
      expect(seen!['scope']!.selected, ['a']);
    });

    testWidgets('auto-advance does nothing once the question has changed', (
      tester,
    ) async {
      final requested = <int>[];
      const auto = BeuiApprovalCardQuestion(
        id: 'scope',
        title: 'Scope?',
        options: [BeuiApprovalCardOption(value: 'a', label: 'Narrow')],
      );
      await tester.pumpWidget(
        beuiTestApp(
          _Stepped(
            step: 0,
            onStepChange: requested.add,
            questions: const [auto, _checks],
          ),
          width: 400,
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Narrow'));
      await tester.pump();
      // The parent moves the card on before the 240ms timer fires.
      await tester.pumpWidget(
        beuiTestApp(
          _Stepped(
            step: 1,
            onStepChange: requested.add,
            questions: const [auto, _checks],
          ),
          width: 400,
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));
      expect(requested, isEmpty, reason: 'the timer must not move it again');
      expect(find.text('Checks?'), findsOneWidget);
    });

    testWidgets(
      'auto-advance does nothing once the card is no longer pending',
      (tester) async {
        final requested = <int>[];
        const auto = BeuiApprovalCardQuestion(
          id: 'scope',
          title: 'Scope?',
          options: [BeuiApprovalCardOption(value: 'a', label: 'Narrow')],
        );
        await tester.pumpWidget(
          beuiTestApp(
            _Stepped(
              step: 0,
              onStepChange: requested.add,
              questions: const [auto, _checks],
            ),
            width: 400,
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Narrow'));
        await tester.pump();
        await tester.pumpWidget(
          beuiTestApp(
            _Stepped(
              step: 0,
              onStepChange: requested.add,
              questions: const [auto, _checks],
              status: BeuiApprovalCardStatus.submitting,
            ),
            width: 400,
          ),
        );
        await tester.pump(const Duration(milliseconds: 300));
        expect(requested, isEmpty);
      },
    );

    testWidgets('disposing while an auto-advance waits does not throw', (
      tester,
    ) async {
      await tester.pumpWidget(
        beuiTestApp(_Stepped(step: 0, onStepChange: (_) {}), width: 400),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Narrow'));
      await tester.pump();
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 400));
      expect(tester.takeException(), isNull);
    });

    testWidgets('disposing part-way through a slide does not throw', (
      tester,
    ) async {
      await tester.pumpWidget(
        beuiTestApp(
          BeuiApprovalCard(
            questions: const [_scope, _checks],
            defaultAnswers: const {
              'scope': BeuiApprovalCardAnswer(selected: ['a']),
            },
            onApprove: () {},
          ),
          width: 400,
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('Next question'));
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 400));
      expect(tester.takeException(), isNull);
    });

    testWidgets(
      'reduced motion: the step swaps at once and the dots do not scale',
      (tester) async {
        await tester.pumpWidget(
          beuiTestApp(
            _Stepped(step: 0, onStepChange: (_) {}),
            width: 400,
            reduce: true,
          ),
        );
        await tester.pumpAndSettle();
        await tester.pumpWidget(
          beuiTestApp(
            _Stepped(step: 1, onStepChange: (_) {}),
            width: 400,
            reduce: true,
          ),
        );
        await tester.pump(const Duration(milliseconds: 16));
        expect(find.text('Checks?'), findsOneWidget);

        // The progress dots are the only scaled `Container`s in the card. Their
        // scale wrapper is the one to check; rotations and the swap's icons are not.
        final scaled = tester
            .widgetList<Transform>(find.byType(Transform))
            .where((t) => t.child is Container && t.transform.storage[0] < 1);
        expect(scaled, isEmpty, reason: 'reduced motion drops the dot scale');
      },
    );

    testWidgets('the whole question flow runs by keyboard', (tester) async {
      final handle = tester.ensureSemantics();
      BeuiApprovalCardAnswers? submitted;
      await tester.pumpWidget(
        beuiTestApp(
          BeuiApprovalCard(
            questions: const [_checks, _note],
            onSubmit: (answers) => submitted = answers,
          ),
          width: 400,
        ),
      );
      await tester.pumpAndSettle();

      // Step one: tick a box by Space, then move on with the next arrow.
      await _tabTo(tester, find.byType(BeuiCheckbox).first);
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pump();
      await _tabTo(tester, find.byIcon(LucideIcons.arrow_right).first);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(find.text('Note?'), findsOneWidget);

      // Step two: reach the field by Tab, type the note, then submit by Enter.
      await _tabUntil(
        tester,
        () => tester
            .state<EditableTextState>(find.byType(EditableText))
            .widget
            .focusNode
            .hasFocus,
      );
      await tester.enterText(find.byType(TextField), 'Fertig');
      await tester.pump();
      await _tabTo(tester, find.text('Submit response'));
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();

      expect(submitted!['checks']!.selected, ['x']);
      expect(submitted!['note']!.custom, 'Fertig');
      handle.dispose();
    });

    testWidgets('text at 2x scale fits a 360px card without overflow', (
      tester,
    ) async {
      await tester.pumpWidget(
        beuiTestApp(
          _scaled2(
            SingleChildScrollView(
              child: BeuiApprovalCard(
                questions: const [_scope, _checks],
                onSubmit: (_) {},
              ),
            ),
          ),
          width: 360,
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets('one question has no back arrow and no dots', (tester) async {
    BeuiApprovalCardQuestion question(String id) => BeuiApprovalCardQuestion(
      id: id,
      title: 'Which $id?',
      options: const [BeuiApprovalCardOption(value: 'a', label: 'A')],
    );
    Widget card(List<BeuiApprovalCardQuestion> questions) =>
        beuiTestApp(BeuiApprovalCard(questions: questions), width: 360);
    await tester.pumpWidget(card([question('one')]));
    expect(find.byIcon(LucideIcons.arrow_left), findsNothing);
    expect(find.semantics.byLabel('Question 1 of 1').evaluate(), isEmpty);
    await tester.pumpWidget(card([question('one'), question('two')]));
    expect(find.byIcon(LucideIcons.arrow_left), findsOneWidget);
    expect(find.semantics.byLabel('Question 1 of 2').evaluate(), isNotEmpty);
  });
}
