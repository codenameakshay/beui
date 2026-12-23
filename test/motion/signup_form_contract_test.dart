import 'dart:async';

import 'package:beui/beui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support.dart';

/// Steps 16ms frames, as the rules ask: one long pump would skip the motion.
Future<void> _run(WidgetTester tester, int ms) async {
  for (var t = 0; t < ms; t += 16) {
    await tester.pump(const Duration(milliseconds: 16));
  }
}

/// Live regions that really reach the semantics tree, with their labels.
List<String> _spoken() => find.semantics
    .byPredicate((node) => node.flagsCollection.isLiveRegion)
    .evaluate()
    .map((node) => node.label)
    .toList();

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

/// Tab until [label] has focus. The caller decides what the key does there.
Future<void> _tabTo(WidgetTester tester, String label) async {
  for (var i = 0; i < 40 && _focusedLabel() != label; i++) {
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
  }
  expect(_focusedLabel(), label);
}

/// The text the submit button shows. Its label is split into per-character
/// Text widgets while it animates, so join them in order.
String _buttonText(WidgetTester tester) => tester
    .widgetList<Text>(
      find.descendant(
        of: find.byType(BeuiStatefulButton),
        matching: find.byType(Text),
      ),
    )
    .map((text) => text.data ?? "")
    .join();

/// Whether keyboard focus is inside the submit button.
bool _focusInSubmit() {
  final context = FocusManager.instance.primaryFocus?.context;
  return context?.findAncestorWidgetOfExactType<BeuiStatefulButton>() != null;
}

/// Tab until the submit button has focus.
Future<void> _tabToSubmit(WidgetTester tester) async {
  for (var i = 0; i < 40 && !_focusInSubmit(); i++) {
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
  }
  expect(_focusInSubmit(), isTrue);
}

Finder _field(String key) => find.descendant(
  of: find.byKey(ValueKey(key)),
  matching: find.byType(EditableText),
);

Future<void> _pumpForm(
  WidgetTester tester, {
  BeuiSignUpValues? values,
  BeuiSignUpValues defaultValues = const BeuiSignUpValues(),
  BeuiSignUpStatus? status,
  String? errorMessage,
  String? title,
  String? description,
  String? submitLabel,
  Map<String, String>? labels,
  Future<void> Function(BeuiSignUpValues)? onSubmit,
  ValueChanged<BeuiSignUpValues>? onValuesChange,
  bool reduce = false,
}) async {
  // Tall enough that the submit button sits on screen, so a tap reaches it.
  tester.view.physicalSize = const Size(600, 1400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    beuiTestApp(
      SingleChildScrollView(
        child: BeuiSignUpForm(
          values: values,
          defaultValues: defaultValues,
          status: status,
          errorMessage: errorMessage,
          title: title,
          description: description,
          submitLabel: submitLabel,
          labels: labels,
          onSubmit: onSubmit,
          onValuesChange: onValuesChange,
        ),
      ),
      reduce: reduce,
    ),
  );
  await tester.pump();
}

void main() {
  testWidgets('every string comes from the messages map and labels win', (
    tester,
  ) async {
    await _pumpForm(tester);
    expect(find.text('Create your account'), findsOneWidget);
    expect(find.text('Start building in under a minute.'), findsOneWidget);
    await _run(tester, 800);
    expect(_buttonText(tester), 'Create account');
    expect(find.text('Ada Lovelace'), findsOneWidget);
    expect(find.text('At least 8 characters'), findsOneWidget);
    expect(find.text('Re-enter your password'), findsOneWidget);
    expect(
      find.text('I agree to the Terms and Privacy Policy'),
      findsOneWidget,
    );

    await _pumpForm(
      tester,
      submitLabel: 'Sign up now',
      labels: {'title': 'Join us', 'passwordPlaceholder': 'Min {count}'},
    );
    expect(find.text('Join us'), findsOneWidget);
    await _run(tester, 800);
    expect(_buttonText(tester), 'Sign up now');
    expect(find.text('Min 8'), findsOneWidget);
    expect(find.text('Create your account'), findsNothing);
  });

  testWidgets('an empty title hides the heading and keeps the description', (
    tester,
  ) async {
    await _pumpForm(tester, title: '');
    expect(find.text('Create your account'), findsNothing);
    expect(find.text('Start building in under a minute.'), findsOneWidget);

    await _pumpForm(tester, title: '', description: '');
    expect(find.text('Start building in under a minute.'), findsNothing);
  });

  testWidgets('submitting empty shows every error and speaks it', (
    tester,
  ) async {
    var submitted = 0;
    await _pumpForm(tester, onSubmit: (_) async => submitted++);
    await tester.tap(find.byType(BeuiStatefulButton));
    await _run(tester, 400);

    expect(find.text('Enter your name.'), findsOneWidget);
    expect(find.text('Enter your email.'), findsOneWidget);
    expect(find.text('Choose a password.'), findsOneWidget);
    expect(find.text('Confirm your password.'), findsOneWidget);
    expect(find.text('Accept the terms to continue.'), findsOneWidget);
    expect(_spoken(), contains('Enter your name.'));
    expect(_spoken(), contains('Accept the terms to continue.'));
    expect(submitted, 0);
  });

  testWidgets('bad values read their own messages, then clear once fixed', (
    tester,
  ) async {
    await _pumpForm(tester);
    await tester.enterText(_field('email'), 'not-an-email');
    await tester.enterText(_field('password'), 'short');
    await tester.enterText(_field('confirmPassword'), 'other');
    await tester.pump();
    await tester.tap(find.byType(BeuiStatefulButton));
    await _run(tester, 300);
    expect(
      find.text("That doesn't look like an email address."),
      findsOneWidget,
    );
    expect(find.text('Use at least 8 characters.'), findsOneWidget);
    expect(find.text("Passwords don't match."), findsOneWidget);
  });

  testWidgets('keyboard only: tab to each field, type, check the terms, '
      'then submit with Enter', (tester) async {
    final submitted = <BeuiSignUpValues>[];
    await _pumpForm(tester, onSubmit: (v) async => submitted.add(v));

    await _tabTo(tester, 'Name');
    await tester.enterText(_field('name'), 'Ada Lovelace');
    await tester.pump();
    await _tabTo(tester, 'Email');
    await tester.enterText(_field('email'), 'ada@example.com');
    await tester.pump();
    await _tabTo(tester, 'Password');
    await tester.enterText(_field('password'), 'analytical-engine');
    await tester.pump();
    await _tabTo(tester, 'Confirm password');
    await tester.enterText(_field('confirmPassword'), 'analytical-engine');
    await tester.pump();

    // The terms checkbox takes Space.
    await _tabTo(tester, 'I agree to the Terms and Privacy Policy');
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pump();

    await _tabToSubmit(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await _run(tester, 200);

    expect(submitted, hasLength(1));
    expect(submitted.single.name, 'Ada Lovelace');
    expect(submitted.single.email, 'ada@example.com');
    expect(submitted.single.terms, isTrue);
  });

  testWidgets('a submit that fails shows Try again, one that succeeds '
      'shows Account created', (tester) async {
    await _pumpForm(
      tester,
      values: const BeuiSignUpValues(
        name: 'Ada',
        email: 'ada@example.com',
        password: 'analytical-engine',
        confirmPassword: 'analytical-engine',
        terms: true,
      ),
      onSubmit: (_) async => throw StateError('network'),
    );
    await tester.tap(find.byType(BeuiStatefulButton));
    await _run(tester, 400);
    await _run(tester, 800);
    expect(_buttonText(tester), 'Try again');

    await _pumpForm(
      tester,
      values: const BeuiSignUpValues(
        name: 'Ada',
        email: 'ada@example.com',
        password: 'analytical-engine',
        confirmPassword: 'analytical-engine',
        terms: true,
      ),
      onSubmit: (_) async {},
    );
    await tester.tap(find.byType(BeuiStatefulButton));
    await _run(tester, 400);
    await _run(tester, 800);
    expect(_buttonText(tester), 'Account created');
  });

  testWidgets('while submitting the button says so and the values stay put', (
    tester,
  ) async {
    final pending = Completer<void>();
    await _pumpForm(
      tester,
      values: const BeuiSignUpValues(
        name: 'Ada',
        email: 'ada@example.com',
        password: 'analytical-engine',
        confirmPassword: 'analytical-engine',
        terms: true,
      ),
      onSubmit: (_) => pending.future,
    );
    await tester.tap(find.byType(BeuiStatefulButton));
    await _run(tester, 200);
    await _run(tester, 800);
    expect(_buttonText(tester), 'Creating account');
    expect(find.text('Ada'), findsOneWidget);

    pending.complete();
    await _run(tester, 400);
    await _run(tester, 800);
    expect(_buttonText(tester), 'Account created');
  });

  testWidgets('a tap on the reveal button shows the password and renames it', (
    tester,
  ) async {
    await _pumpForm(tester);
    final reveal = find.descendant(
      of: find.byTooltip('Show password'),
      matching: find.byType(IconButton),
    );
    expect(reveal, findsOneWidget);
    await tester.tap(reveal);
    await tester.pump();
    expect(find.byTooltip('Hide password'), findsOneWidget);
    expect(find.byTooltip('Show password'), findsNothing);
  });

  testWidgets('the strength line reads its level from the messages', (
    tester,
  ) async {
    await _pumpForm(tester);
    await tester.enterText(_field('password'), 'abc');
    await _run(tester, 300);
    expect(find.text('Password strength: Too short'), findsOneWidget);

    await tester.enterText(_field('password'), 'Abcdefgh1234!xyz');
    await _run(tester, 300);
    expect(find.text('Password strength: Strong'), findsOneWidget);

    await _pumpForm(tester, labels: {'strengthStrong': 'Excellent'});
    await tester.enterText(_field('password'), 'Abcdefgh1234!xyz');
    await _run(tester, 300);
    expect(find.text('Password strength: Excellent'), findsOneWidget);
  });

  testWidgets('a controlled value going back to null starts the form again', (
    tester,
  ) async {
    await _pumpForm(tester, values: const BeuiSignUpValues(name: 'Ada'));
    expect(find.text('Ada'), findsOneWidget);

    await _pumpForm(tester);
    await tester.pump();
    expect(find.text('Ada'), findsNothing);
  });

  testWidgets('reduced motion, text scale 2 at 360px and RTL all build', (
    tester,
  ) async {
    await _pumpForm(tester, reduce: true);
    await tester.enterText(_field('password'), 'abc');
    await tester.pump();
    expect(tester.takeException(), isNull);

    // A short submit label, so this checks the form's own rows at 2x. The long
    // default label overflows the shared button; see the known-issue test.
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(
          size: Size(360, 640),
          textScaler: TextScaler.linear(2),
        ),
        child: beuiTestApp(
          const SingleChildScrollView(child: BeuiSignUpForm(submitLabel: 'Go')),
          width: 360,
        ),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(
      beuiTestApp(
        const Directionality(
          textDirection: TextDirection.rtl,
          child: SingleChildScrollView(child: BeuiSignUpForm()),
        ),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  // KNOWN ISSUE, not fixed here: the shared BeuiStatefulButton (lib/src/motion/
  // button/) does not wrap its label, so "Create account" overflows a 360px
  // width at text scale 2. This pins the current overflow so the report stays
  // true; when the button wraps, this test fails and should be deleted.
  testWidgets('KNOWN ISSUE: the default submit label overflows at 360px, text '
      'scale 2 (shared button)', (tester) async {
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(
          size: Size(360, 640),
          textScaler: TextScaler.linear(2),
        ),
        child: beuiTestApp(
          const SingleChildScrollView(child: BeuiSignUpForm()),
          width: 360,
        ),
      ),
    );
    await tester.pump();
    final error = tester.takeException();
    expect(error, isNotNull);
    expect(error.toString(), contains('overflowed'));
  });

  testWidgets('disposing while the strength bar animates does not throw', (
    tester,
  ) async {
    await _pumpForm(tester);
    await tester.enterText(_field('password'), 'Abcdefgh1234!xyz');
    await _run(tester, 48);
    await tester.pumpWidget(const SizedBox());
    await _run(tester, 300);
    expect(tester.takeException(), isNull);
  });
}
