// Every stop a screen reader can land on needs a name. A focus detector around
// a control that has its own semantics node is the usual mistake: it leaves an
// extra, silent stop.
import 'dart:ui' show CheckedState, Tristate;

import 'package:beui/beui.dart';
import 'package:beui_example/explorer/catalog.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';

/// Focusable or pressable nodes with nothing to say.
List<String> _nameless(SemanticsNode root) {
  final found = <String>[];
  void visit(SemanticsNode node) {
    final data = node.getSemanticsData();
    if (!node.isMergedIntoParent &&
        (data.flagsCollection.isFocused != Tristate.none ||
            data.hasAction(SemanticsAction.tap) ||
            data.hasAction(SemanticsAction.longPress)) &&
        !data.flagsCollection.isTextField &&
        data.label.isEmpty &&
        data.value.isEmpty &&
        data.hint.isEmpty &&
        data.tooltip.isEmpty) {
      final kids = <String>[];
      void names(SemanticsNode n) {
        final d = n.getSemanticsData();
        if (d.label.isNotEmpty) {
          kids.add(d.label.replaceAll('\n', '/'));
        }
        n.visitChildren((c) {
          names(c);
          return true;
        });
      }

      names(node);
      final f = data.flagsCollection;
      final kind = f.isButton
          ? 'button'
          : f.isChecked != CheckedState.none
          ? 'checkbox'
          : f.isToggled != Tristate.none
          ? 'toggle'
          : 'plain';
      found.add(
        '$kind ${node.rect.width.round()}x${node.rect.height.round()} '
        'around ${kids.take(3).toList()}',
      );
    }
    node.visitChildren((child) {
      visit(child);
      return true;
    });
  }

  visit(root);
  return found;
}

void main() {
  testWidgets('no gallery demo has a nameless focus stop or tap target', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(760, 2000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final handle = tester.ensureSemantics();
    final bad = <String, List<String>>{};
    for (final entry in kAllEntries) {
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(
            fontFamily: 'Geist',
            extensions: [
              BeuiColors.of(BeuiColorTheme.defaultMono, Brightness.light),
            ],
          ),
          home: Scaffold(
            body: SingleChildScrollView(
              child: Center(child: Builder(builder: entry.builder)),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 16));
      while (tester.takeException() != null) {}
      final root = tester.binding.renderViews.first.owner?.semanticsOwner;
      final nameless = _nameless(root!.rootSemanticsNode!);
      if (nameless.isNotEmpty) bad[entry.slug] = nameless;
    }
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 2));
    while (tester.takeException() != null) {}
    handle.dispose();
    expect(
      bad.entries
          .map((e) => '${e.key}: ${e.value.toSet().join('; ')}')
          .join('\n'),
      isEmpty,
    );
  });
}
