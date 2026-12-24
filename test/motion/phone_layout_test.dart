// Defects first seen on a phone: a safe area, a narrow screen, a touch.
import 'dart:io';

import 'package:beui/beui.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support.dart';

void main() {
  testWidgets('a table keeps the safe area out of its rows', (tester) async {
    await tester.pumpWidget(
      beuiTestApp(
        MediaQuery(
          data: const MediaQueryData(padding: EdgeInsets.only(top: 59)),
          child: BeuiTable<String>(
            data: const ['Ava', 'Leo'],
            columns: [
              BeuiTableColumn(key: 'name', header: 'Name', value: (r) => r),
            ],
            getRowId: (r, _) => r,
            height: 320,
            rowHeight: 48,
          ),
        ),
        width: 320,
      ),
    );
    await tester.pumpAndSettle();
    final gap =
        tester.getCenter(find.text('Ava')).dy -
        tester.getCenter(find.text('Name')).dy;
    expect(gap, lessThan(60));
  });

  test('every list sets its padding, or it takes the safe area as its own', () {
    final lists = RegExp(r'\b(?:ListView|GridView)(?:\.\w+)?\(');
    final missing = <String>[];
    for (final file in Directory('lib/src').listSync(recursive: true)) {
      if (file is! File || !file.path.endsWith('.dart')) continue;
      final source = file.readAsStringSync();
      for (final match in lists.allMatches(source)) {
        final own = _ownArguments(source, match.end - 1);
        if (!own.contains('padding:')) {
          missing.add('${file.path}: ${match[0]}');
        }
      }
    }
    expect(missing, isEmpty);
  });

  testWidgets('a page number stays on one line, centered', (tester) async {
    await tester.pumpWidget(
      beuiTestApp(
        BeuiPagination(totalPages: 120, page: 6, onPageChange: (_) {}),
      ),
    );
    await tester.binding.setSurfaceSize(const Size(400, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpAndSettle();
    final number = tester.getRect(find.text('120'));
    // Its own height, before it is scaled to fit: two lines would double it.
    expect(
      tester.getSize(find.text('120')).height,
      tester.getSize(find.text('6')).height,
    );
    final cell = tester.getRect(find.bySemanticsLabel('Page 120'));
    expect(number.center.dx, closeTo(cell.center.dx, .5));
  });

  testWidgets('scramble text wider than its room is not cut', (tester) async {
    await tester.pumpWidget(
      beuiTestApp(
        const BeuiTextScramble('Inspecting the repository'),
        width: 80,
      ),
    );
    expect(
      tester.widget<Text>(find.text('Inspecting the repository')).overflow,
      TextOverflow.visible,
    );
  });

  testWidgets('a tooltip that repeats its control is said once', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(
      beuiTestApp(
        Column(
          children: [
            BeuiTooltip(
              content: const Text('Copy'),
              child: Semantics(
                button: true,
                label: 'Copy',
                child: const SizedBox(width: 40, height: 40),
              ),
            ),
            BeuiTooltip(
              content: const Text('Copies the link'),
              child: Semantics(
                button: true,
                label: 'Share',
                child: const SizedBox(width: 40, height: 40),
              ),
            ),
          ],
        ),
      ),
    );
    final copy = tester.getSemantics(find.bySemanticsLabel('Copy'));
    expect(copy.getSemanticsData().tooltip, isEmpty);
    final share = tester.getSemantics(find.bySemanticsLabel('Share'));
    expect(share.getSemanticsData().tooltip, 'Copies the link');
    semantics.dispose();
  });

  test(
    'every toggle says whether it is enabled, or iOS reads it as dimmed',
    () {
      final call = RegExp(r'\bSemantics\(');
      final missing = <String>[];
      for (final file in Directory('lib/src').listSync(recursive: true)) {
        if (file is! File || !file.path.endsWith('.dart')) continue;
        final source = file.readAsStringSync();
        for (final match in call.allMatches(source)) {
          final own = _ownArguments(source, match.end - 1);
          if (own.contains('toggled:') && !own.contains('enabled:')) {
            // The image viewer's zoom merges an IconButton, which says it.
            if (file.path.endsWith('image_viewer.dart')) continue;
            missing.add(file.path);
          }
        }
      }
      expect(missing, isEmpty);
    },
  );

  testWidgets('a wide Sankey chart stays inside its frame on a phone', (
    tester,
  ) async {
    await tester.pumpWidget(
      beuiTestApp(
        const BeuiSankeyChart(
          nodes: [
            BeuiSankeyNode(id: 'a', label: 'A'),
            BeuiSankeyNode(id: 'b', label: 'B'),
          ],
          links: [BeuiSankeyLink(source: 'a', target: 'b', value: 1)],
        ),
        width: 300,
      ),
    );
    await tester.pumpAndSettle();
    final scroller = tester.widget<SingleChildScrollView>(
      find.descendant(
        of: find.byType(BeuiSankeyChart),
        matching: find.byType(SingleChildScrollView),
      ),
    );
    expect(scroller.clipBehavior, isNot(Clip.none));
  });

  testWidgets('a cascading phrase in a tall line reports no overflow', (
    tester,
  ) async {
    await tester.pumpWidget(
      beuiTestApp(
        const BeuiReasoningText(
          phrases: ['Thinking', 'Searching'],
          interval: Duration(milliseconds: 600),
          style: TextStyle(fontSize: 16, height: 1.75),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 650));
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.takeException(), isNull);
  });

  testWidgets('an approved value keeps most of a narrow card', (tester) async {
    await tester.pumpWidget(
      beuiTestApp(
        BeuiToolApproval(
          tool: 'terminal.run',
          defaultOpen: true,
          parameters: const [
            BeuiToolApprovalParameter(
              id: 'command',
              label: 'Command',
              value: Text('bun test', key: ValueKey('value')),
            ),
          ],
          onApprove: () {},
          onDeny: () {},
        ),
        width: 220,
      ),
    );
    await tester.pumpAndSettle();
    final label = tester.getRect(find.text('Command'));
    final value = tester.getRect(find.byKey(const ValueKey('value')));
    // Under its label, so it has the whole line.
    expect(value.left, label.left);
    expect(value.top, greaterThanOrEqualTo(label.bottom));
  });

  testWidgets('the heat calendar shrinks its cells to fit', (tester) async {
    await tester.pumpWidget(
      beuiTestApp(
        BeuiHeatCalendar(weeks: 16, endDate: DateTime.utc(2026, 12, 24)),
        width: 280,
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(tester.getSize(find.byType(BeuiHeatCalendarGrid)).width, 280);
  });

  testWidgets('the heat calendar fits a dialog, and is not stretched', (
    tester,
  ) async {
    final calendar = BeuiHeatCalendar(
      weeks: 16,
      endDate: DateTime.utc(2026, 12, 24),
      child: const BeuiHeatCalendarGrid(),
    );
    // A dialog asks its content how wide it wants to be.
    await tester.pumpWidget(beuiTestApp(IntrinsicWidth(child: calendar)));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    final cell = find.byKey(const ValueKey('beui-heat-cell-0-0'));
    expect(tester.getSize(cell), const Size(16, 16));

    await tester.pumpWidget(beuiTestApp(calendar, width: 600));
    await tester.pumpAndSettle();
    expect(tester.getSize(cell), const Size(16, 16));
  });

  testWidgets('a curved-up arc picker centers its brackets on the label', (
    tester,
  ) async {
    await tester.pumpWidget(
      beuiTestApp(
        BeuiArcPicker(
          side: BeuiArcPickerSide.top,
          defaultValue: 'b',
          options: const [
            BeuiArcPickerOption(value: 'a', label: 'Noon'),
            BeuiArcPickerOption(value: 'b', label: 'Dusk'),
            BeuiArcPickerOption(value: 'c', label: 'Night'),
          ],
        ),
        width: 300,
      ),
    );
    await tester.pumpAndSettle();
    final label = tester.getCenter(find.text('Dusk')).dx;
    final open = tester.getCenter(find.text('[')).dx;
    final close = tester.getCenter(find.text(']')).dx;
    expect((open + close) / 2, closeTo(label, 1));
  });

  testWidgets('a hidden-path menu opened by touch stays on the screen', (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(400, 800)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      beuiTestApp(
        BeuiBreadcrumb(
          child: BeuiBreadcrumbList(
            maxItems: 3,
            children: [
              for (final name in ['A long workspace name', 'One', 'Two', 'Now'])
                BeuiBreadcrumbItem(
                  child: BeuiBreadcrumbLink(
                    onPressed: () {},
                    child: Text(name),
                  ),
                ),
            ],
          ),
        ),
        alignment: Alignment.topLeft,
      ),
    );
    await tester.tap(find.byIcon(LucideIcons.ellipsis));
    await tester.pumpAndSettle();
    final panel = tester.getRect(
      find
          .ancestor(of: find.text('One'), matching: find.byType(FocusScope))
          .first,
    );
    expect(panel.right, lessThanOrEqualTo(400));
  });

  testWidgets('open overflow actions keep their toggle in reach', (
    tester,
  ) async {
    await tester.pumpWidget(
      beuiTestApp(
        BeuiOverflowActions(
          primaryActions: const [
            BeuiOverflowActionItem(id: 'a', label: 'Preview'),
            BeuiOverflowActionItem(id: 'b', label: 'Pin'),
          ],
          overflowActions: const [
            BeuiOverflowActionItem(id: 'c', label: 'Branch'),
            BeuiOverflowActionItem(id: 'd', label: 'Schedule'),
            BeuiOverflowActionItem(id: 'e', label: 'Archive'),
          ],
          defaultExpanded: true,
        ),
        width: 280,
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    final room = tester.getRect(find.byType(BeuiOverflowActions));
    final toggle = tester.getRect(find.byIcon(LucideIcons.x));
    expect(toggle.right, lessThanOrEqualTo(room.right));
  });

  testWidgets('a bloom menu in a narrow column opens at its full width', (
    tester,
  ) async {
    await tester.pumpWidget(beuiTestApp(const BeuiBloomMenu(), width: 200));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Create').last);
    await tester.pumpAndSettle();
    final doc = tester.getRect(find.text('Doc').last);
    final clip = tester.getRect(
      find
          .ancestor(
            of: find.text('Doc').last,
            matching: find.byType(OverflowBox),
          )
          .first,
    );
    expect(clip.width, greaterThan(400));
    expect(doc.left, greaterThan(clip.left));
  });

  testWidgets("a morphing tab's close button is centered on a phone", (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    await tester.pumpWidget(
      beuiTestApp(
        BeuiMorphingTabs(
          items: const [
            BeuiMorphingTabsItem(id: 'a', label: 'One', content: Text('1')),
            BeuiMorphingTabsItem(id: 'b', label: 'Two', content: Text('2')),
          ],
          onClose: (_) {},
        ),
        width: 360,
      ),
    );
    await tester.pumpAndSettle();
    final label = tester.getCenter(find.text('One')).dy;
    final close = tester.getCenter(find.byIcon(LucideIcons.x).first).dy;
    debugDefaultTargetPlatformOverride = null;
    expect(close, closeTo(label, 5));
  });

  testWidgets('response sources take their own line on a narrow card', (
    tester,
  ) async {
    await tester.pumpWidget(
      beuiTestApp(
        BeuiStreamingResponse(
          status: BeuiStreamingResponseStatus.complete,
          copyText: 'Done',
          sources: const [
            BeuiCitationItem(id: 'a', title: Text('One')),
            BeuiCitationItem(id: 'b', title: Text('Two')),
            BeuiCitationItem(id: 'c', title: Text('Three')),
          ],
          child: const Text('Done'),
        ),
        width: 230,
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(tester.getSize(find.text('3 sources')).height, lessThan(24));
  });

  testWidgets('the last approval step submits inside a narrow card', (
    tester,
  ) async {
    await tester.pumpWidget(
      beuiTestApp(
        const BeuiApprovalCard(
          title: 'Ship it?',
          questions: [
            BeuiApprovalCardQuestion(
              id: 'q',
              title: 'How should this ship?',
              options: [BeuiApprovalCardOption(value: 'a', label: 'Now')],
            ),
          ],
        ),
        width: 190,
      ),
    );
    await tester.pump(const Duration(seconds: 1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('a short treemap tile reports no overflow', (tester) async {
    await tester.pumpWidget(
      beuiTestApp(
        const SizedBox(
          width: 90,
          height: 200,
          child: BeuiTreemap(
            data: [
              BeuiTreemapNode.leaf(id: 'a', label: 'Big', value: 80),
              BeuiTreemapNode.leaf(id: 'b', label: 'Small', value: 20),
            ],
            child: BeuiTreemapPlot(height: 165),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  test('no goo threshold is composed with its blur', () {
    // Impeller blurs at a low resolution. A threshold composed with the blur
    // runs on those large pixels, and draws a blocky edge that the test
    // renderer does not show. It has to be a layer of its own.
    final composed = RegExp(
      r'compose\(\s*outer:\s*(const )?(ColorFilter|_alpha)',
    );
    final found = [
      for (final file in Directory('lib/src').listSync(recursive: true))
        if (file is File &&
            file.path.endsWith('.dart') &&
            composed.hasMatch(file.readAsStringSync()))
          file.path,
    ];
    expect(found, isEmpty);
  });

  testWidgets('a custom table cell stays on one line', (tester) async {
    await tester.pumpWidget(
      beuiTestApp(
        BeuiTable<String>(
          data: const ['Leo Marsh'],
          columns: [
            BeuiTableColumn(key: 'name', header: 'Name', cell: Text.new),
            BeuiTableColumn(key: 'x', header: 'X', width: 230, value: (r) => r),
          ],
          getRowId: (r, _) => r,
          height: 200,
          rowHeight: 48,
        ),
        width: 300,
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.getSize(find.text('Leo Marsh').first).height, lessThan(24));
  });

  testWidgets("a code block's header fits a very narrow card", (tester) async {
    await tester.pumpWidget(
      beuiTestApp(
        const BeuiCodeBlock(code: 'const a = 1;', filename: 'checkout.ts'),
        width: 190,
      ),
    );
    await tester.pump(const Duration(seconds: 1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('the approval badge moves under the tool in a very narrow card', (
    tester,
  ) async {
    Future<({Rect tool, Rect badge})> at(
      double width,
      BeuiToolApprovalStatus status,
    ) async {
      await tester.pumpWidget(
        beuiTestApp(
          BeuiToolApproval(
            tool: 'terminal.run',
            status: status,
            onApprove: () {},
            onDeny: () {},
          ),
          width: width,
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final label = status == BeuiToolApprovalStatus.pending
          ? 'Approval required'
          : 'Approved';
      return (
        tool: tester.getRect(find.text('terminal.run')),
        badge: tester.getRect(find.text(label)),
      );
    }

    final wide = await at(560, BeuiToolApprovalStatus.pending);
    expect(wide.badge.left, greaterThan(wide.tool.right));
    final narrow = await at(340, BeuiToolApprovalStatus.pending);
    expect(narrow.badge.top, greaterThan(narrow.tool.bottom));
    expect(narrow.badge.height, wide.badge.height, reason: 'one line');
    // A shorter status does not send it back up.
    final next = await at(340, BeuiToolApprovalStatus.approved);
    expect(next.badge.top, greaterThan(next.tool.bottom));
  });

  testWidgets('moving the approval badge keeps the tool widget and the roll', (
    tester,
  ) async {
    Widget at(double width, BeuiToolApprovalStatus status) => beuiTestApp(
      BeuiToolApproval(
        toolWidget: const TextField(),
        status: status,
        onApprove: () {},
        onDeny: () {},
      ),
      width: width,
    );
    await tester.pumpWidget(at(560, BeuiToolApprovalStatus.pending));
    await tester.enterText(find.byType(TextField), 'kept');
    // The card narrows in the same frame as the status changes.
    await tester.pumpWidget(at(340, BeuiToolApprovalStatus.approved));
    await tester.pump(const Duration(milliseconds: 60));
    expect(find.text('kept'), findsOneWidget);
    expect(find.text('Approval required'), findsOneWidget, reason: 'leaving');
    expect(find.text('Approved'), findsOneWidget);
    expect(
      tester.getRect(find.text('Approved')).top,
      greaterThan(tester.getRect(find.byType(TextField)).bottom),
    );
    await tester.pumpAndSettle();
    expect(find.text('Approval required'), findsNothing);
  });
}

/// The arguments of the call whose bracket opens at [open], without those of
/// the calls inside it.
String _ownArguments(String source, int open) {
  var depth = 0;
  final own = StringBuffer();
  for (var i = open; i < source.length; i++) {
    if ('([{'.contains(source[i])) depth++;
    if (depth == 1) own.write(source[i]);
    if (')]}'.contains(source[i]) && --depth == 0) break;
  }
  return own.toString();
}
