// What each GIF shows: one short scene per gallery entry, keyed by slug.
//
// A scene is a story of three to six seconds: rest, the thing the widget is
// for, and how it settles. Keep `width` as small as the widget allows, so it
// is easy to see in a README column.
//
// Adding a component to the gallery without a scene fails `scenes_test.dart`.
import 'package:beui/beui.dart';
import 'package:beui_example/demos/casino/crash_demo.dart';
import 'package:beui_example/demos/popover_demo.dart';
import 'package:beui_example/demos/prediction_market_demo.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'recorder.dart';

/// Gallery entries with nothing to see: one sound each, all of which are on the
/// Sound Kit board. The README links to them instead.
bool isSoundPad(String slug) => slug.endsWith('-sound');

/// Clicks the first [T].
Scene _tap<T extends Widget>({double width = 280, int then = 1600}) =>
    Scene((s) async {
      await s.wait(400);
      await s.tap(find.byType(T), then: then);
    }, width: width);

/// Clicks the first [T] on and then off again.
Scene _toggle<T extends Widget>({double width = 280, int hold = 1300}) =>
    Scene((s) async {
      await s.wait(400);
      await s.tap(find.byType(T), then: hold);
      await s.tap(find.byType(T), then: 900);
    }, width: width);

/// A sweep of the mouse across a chart, after it has drawn itself.
Scene _chart<T extends Widget>({
  double width = 720,
  int draw = 1600,
  double y = 0,
  double reach = 0.3,
}) => Scene((s) async {
  await s.wait(draw);
  final box = s.tester.getRect(find.byType(T).first);
  final at = Offset(box.center.dx, box.center.dy + y);
  await s.move(at - Offset(box.width * reach, 0), ms: 400);
  await s.wait(300);
  await s.move(at + Offset(box.width * reach, 20), ms: 1600);
  await s.wait(500);
}, width: width);

Finder _icon(IconData icon) => find.byIcon(icon);

/// Every recorded entry.
final Map<String, Scene> kScenes = {
  // Components -------------------------------------------------------------
  'arc-dock': Scene((s) async {
    await s.wait(400);
    await s.tap(find.bySemanticsLabel('Create'), then: 850);
    final capture = s.at(find.bySemanticsLabel('Capture'));
    await s.move(capture, ms: 320);
    await s.wait(280);
    await s.tap(capture, then: 950);
    final messages = s.at(find.bySemanticsLabel('Messages'));
    await s.move(messages, ms: 320);
    await s.tap(messages, then: 900);
  }, width: 420),
  'volvelle': Scene(
    (s) async {
      final wheel = find.byType(BeuiVolvelle);
      final center = s.at(wheel);
      final side = s.tester.getSize(wheel).width;
      final k = side / (234 * 2);
      // Open with a click and let the ring unfold.
      await s.wait(350);
      await s.tap(wheel, then: 650);
      // Sweep across Mail, Calendar, and Tasks, then back to Calendar.
      await s.move(center + const Offset(36, -108) * k, ms: 420);
      await s.wait(260);
      await s.move(center + Offset(112 * k, -42 * k), ms: 420);
      await s.wait(260);
      await s.move(center + Offset(102 * k, 58 * k), ms: 360);
      await s.wait(260);
      await s.move(center + Offset(112 * k, -42 * k), ms: 360);
      await s.wait(260);
      // Move past Calendar into its outer action band and choose an action.
      await s.move(center + Offset(175 * k, -78 * k), ms: 420);
      await s.wait(420);
      await s.down();
      await s.wait(80);
      await s.up();
      await s.wait(700);
    },
    width: 780,
    pad: 12,
  ),
  'bookshelf': Scene((s) async {
    await s.wait(700);
    await s.tap('Moby-Dick', then: 1100);
    await s.tap('Walden', then: 1100);
  }, width: 660),
  'wave-reveal': Scene((s) async {
    await s.wait(400);
    await s.tap(find.text('Upgrade'), then: 2600);
  }, width: 680),
  'before-after-slider': Scene((s) async {
    await s.wait(300);
    await s.drag(
      find.byType(BeuiBeforeAfterSlider),
      const Offset(-150, 0),
      ms: 700,
      then: 200,
    );
    await s.drag(
      s.at(find.byType(BeuiBeforeAfterSlider), const Offset(-150, 0)),
      const Offset(270, 0),
      ms: 900,
    );
  }, width: 560),
  'qr-code': Scene((s) async {
    await s.wait(300);
    await s.tap('Show code', then: 2400);
    await s.tap('Ripple', then: 2000);
  }, width: 680),
  'split-flap': Scene((s) => s.wait(4200), width: 440),
  'particle-morph': Scene((s) async {
    await s.wait(600);
    await s.tap('Heart', then: 1200);
    await s.tap('Bolt', then: 1200);
    await s.move(
      find.byType(BeuiParticleMorph),
      nudge: const Offset(-120, -20),
      ms: 200,
    );
    await s.move(
      find.byType(BeuiParticleMorph),
      nudge: const Offset(120, 20),
      ms: 700,
    );
    await s.leave();
    await s.wait(700);
  }, width: 560),
  'dropdown-menu': Scene(
    (s) async {
      await s.wait(300);
      await s.tap('Options', then: 500);
      await s.move('Billing');
      await s.move('Share');
      await s.wait(500);
      await s.move('Email');
      await s.wait(500);
      await s.key(LogicalKeyboardKey.escape, then: 100);
      await s.key(LogicalKeyboardKey.escape, then: 600);
    },
    width: 560,
    top: true,
  ),
  'timeline': Scene(
    (s) async {
      await s.wait(500);
      await s.drag(
        find.byType(BeuiTimeline),
        const Offset(-260, 0),
        then: 1200,
      );
      await s.drag(find.byType(BeuiTimeline), const Offset(180, 0), then: 900);
    },
    width: 720,
    heavy: true,
  ),
  'alert': Scene((s) async {
    await s.wait(500);
    await s.tap('Success', then: 800);
    await s.tap('Warning', then: 800);
    await s.tap('Error', then: 900);
  }, width: 520),
  'collapsible': _toggle<BeuiCollapsibleTrigger>(width: 440),
  'aspect-ratio': Scene(
    (s) async {
      await s.wait(400);
      await s.tap('1:1', then: 700);
      await s.tap('21:9', then: 700);
      await s.tap('4:3', then: 700);
    },
    width: 720,
    heavy: true,
  ),
  'arc-picker': Scene((s) async {
    await s.wait(400);
    await s.scroll(find.byType(BeuiArcPicker), const Offset(0, 160));
    await s.wait(700);
    await s.tap('Bottom', then: 1000);
  }, width: 680),
  'sortable-stack': Scene((s) async {
    await s.wait(400);
    await s.drag(
      find.byType(BeuiSortableListHandle).first,
      const Offset(0, 160),
      ms: 1000,
      then: 1000,
    );
  }, width: 520),
  'image-viewer': Scene(
    (s) async {
      await s.wait(300);
      await s.tap(find.byType(BeuiImageViewerThumbnail).at(1), then: 1200);
      await s.key(LogicalKeyboardKey.arrowRight, then: 1100);
      await s.key(LogicalKeyboardKey.escape, then: 900);
    },
    width: 720,
    heavy: true,
  ),
  'date-range-picker': Scene(
    (s) async {
      await s.wait(300);
      await s.tap(find.byType(BeuiDateRangePickerDropdown).last, then: 900);
      await s.tap(find.text('6').first, then: 300);
      await s.tap(find.text('13').first, then: 1100);
    },
    width: 640,
    top: true,
  ),
  'card': Scene((s) async {
    await s.wait(400);
    await s.tap('Invoice', then: 700);
    await s.tap(find.byType(BeuiSwitch).last, then: 800);
  }, width: 720),
  'color-picker': Scene(
    (s) async {
      await s.wait(300);
      await s.tap(find.byType(BeuiColorPickerTrigger), then: 700);
      await s.drag(
        find.byType(BeuiColorPickerArea),
        const Offset(60, 30),
        nudge: const Offset(-50, -30),
        ms: 700,
        then: 200,
      );
      await s.drag(
        find.byType(BeuiColorPickerHue),
        const Offset(90, 0),
        nudge: const Offset(-60, 0),
        ms: 800,
        then: 700,
      );
    },
    width: 540,
    top: true,
  ),
  'color-selector': Scene((s) async {
    await s.wait(300);
    final items = find.byType(BeuiColorSelectorItem);
    for (final i in [2, 4, 7]) {
      await s.tap(items.at(i), then: 700);
    }
  }, width: 520),
  'pagination': Scene((s) async {
    await s.wait(300);
    await s.tap('7', then: 700);
    await s.tap(_icon(LucideIcons.chevron_right), then: 700);
    await s.tap('1', then: 900);
  }, width: 440),
  'avatar-group': Scene((s) async {
    await s.wait(300);
    await s.move(find.byType(BeuiAvatarGroup), nudge: const Offset(-40, 0));
    await s.wait(500);
    await s.move(
      find.byType(BeuiAvatarGroup),
      nudge: const Offset(20, 0),
      ms: 700,
    );
    await s.tap('+4', then: 1200);
  }, width: 440),
  'breadcrumb': Scene((s) async {
    await s.wait(300);
    await s.move('Workspace');
    await s.wait(400);
    await s.tap('Workspace', then: 1200);
  }, width: 560),
  'tilt-card': Scene((s) async {
    await s.wait(300);
    await s.move('Tilt me', nudge: const Offset(-40, -20));
    await s.move('Tilt me', nudge: const Offset(150, 60), ms: 900);
    await s.move('Tilt me', nudge: const Offset(20, 20), ms: 600);
    await s.move('Pull me', nudge: const Offset(120, -10), ms: 700);
    await s.move('Pull me', nudge: const Offset(-10, 60), ms: 700);
    await s.wait(300);
  }, width: 660),
  'button': Scene(
    (s) async {
      await s.wait(700);
      await s.tap('Ripple', then: 500);
      await s.tap('Save changes', then: 2600);
    },
    width: 760,
    top: true,
  ),
  'expanding-arrow-button': Scene((s) async {
    await s.wait(300);
    await s.move('Book a demo');
    await s.wait(700);
    await s.move('Hold for vertical fill');
    await s.down();
    await s.wait(1300);
    await s.up();
    await s.drag(
      find.byType(BeuiSlideActionButton),
      const Offset(250, 0),
      nudge: const Offset(-120, 0),
      ms: 700,
      then: 900,
    );
  }, width: 640),
  'expandable-control': Scene((s) async {
    await s.wait(300);
    await s.tap(find.byType(BeuiExpandableButton), then: 1100);
    await s.tap('React', then: 1200);
  }, width: 320),
  'adaptive-stepper': Scene((s) async {
    await s.wait(300);
    await s.tap(find.byType(BeuiAdaptiveStepperIncrement), then: 900);
    await s.tap(find.byType(BeuiAdaptiveStepperDecrement), then: 600);
    await s.tap(find.byType(BeuiAdaptiveStepperDecrement), then: 900);
  }, width: 320),
  'marquee': Scene((s) async {
    await s.wait(1800);
    await s.move(find.byType(BeuiMarquee));
    await s.wait(700);
    await s.leave();
    await s.wait(1200);
  }, width: 440),
  'tabs': Scene((s) async {
    await s.wait(300);
    await s.tap('Activity', then: 500);
    await s.tap('Settings', then: 500);
    await s.tap('Week', then: 500);
    await s.tap('Stats', then: 600);
    await s.tap('Open', then: 700);
  }, width: 800),
  'switch': Scene((s) async {
    await s.wait(300);
    await s.tap(find.byType(BeuiSwitch).first, then: 700);
    await s.tap(find.byType(BeuiSwitch).at(1), then: 700);
    await s.tap(find.byType(BeuiSwitch).first, then: 700);
  }),
  'input': Scene((s) async {
    await s.wait(200);
    await s.type('ada@beui', into: find.byType(EditableText).first);
    await s.tap('Validate', then: 900);
    await s.tap(_icon(LucideIcons.eye), then: 700);
  }, width: 560),
  'select': Scene(
    (s) async {
      await s.wait(300);
      await s.tap('Next.js', then: 500);
      await s.tap('Astro', then: 700);
      await s.tap('Pick a framework', then: 600);
      await s.tap('Remix', then: 800);
    },
    width: 460,
    top: true,
  ),
  'combobox': Scene(
    (s) async {
      await s.wait(300);
      await s.tap(find.byType(BeuiComboboxTrigger), then: 600);
      await s.type('pl');
      await s.wait(500);
      await s.tap(find.text('Playground').last, then: 800);
    },
    width: 440,
    top: true,
  ),
  'multi-select': Scene(
    (s) async {
      await s.wait(300);
      await s.tap(find.byType(BeuiMultiSelect), then: 600);
      await s.tap(find.text('Research').last, then: 600);
      await s.tap(find.text('Product').last, then: 700);
      await s.tap(_icon(LucideIcons.x).first, then: 800);
    },
    width: 480,
    top: true,
  ),
  'checkbox': Scene((s) async {
    await s.wait(300);
    await s.tap(find.byType(BeuiCheckbox).at(1), then: 600);
    await s.tap(find.byType(BeuiCheckbox).at(0), then: 600);
    await s.tap(find.byType(BeuiCheckbox).at(2), then: 700);
  }, width: 360),
  'radio': Scene((s) async {
    await s.wait(300);
    await s.tap(find.textContaining('Team'), then: 700);
    await s.tap(find.text('Continue'), then: 1000);
    await s.tap(find.text('Pro'), then: 700);
    await s.tap(find.text('Continue'), then: 900);
  }, width: 560),
  'bottom-sheet': Scene((s) async {
    await s.wait(300);
    await s.tap('Open bottom sheet', then: 1100);
    await s.swipe(
      s.at('Quick actions', const Offset(110, -22)),
      const Offset(0, 260),
      ms: 440,
      then: 900,
    );
  }, width: 520),
  'pull-to-refresh': Scene((s) async {
    await s.wait(300);
    await s.swipe(
      'Motion review approved',
      const Offset(0, 190),
      ms: 800,
      then: 2300,
    );
  }, width: 560),
  'shared-layout-bg': Scene((s) async {
    await s.wait(300);
    for (final label in ['Inbox', 'Releases', 'Drafts', 'Billing']) {
      await s.move(label, ms: 300);
      await s.wait(350);
    }
  }, width: 600),
  'bounce-sidebar': Scene((s) async {
    await s.wait(300);
    await s.tap('Templates', then: 700);
    await s.tap('Overview', then: 700);
    await s.tap('Motion', then: 700);
  }, width: 360),
  'animated-sidebar': Scene((s) async {
    await s.wait(500);
    await s.tap(_icon(LucideIcons.panel_left).first, then: 900);
    await s.tap(_icon(LucideIcons.panel_left).first, then: 700);
    await s.tap(find.text('Companies').first, then: 900);
  }, width: 1000),
  'file-tree': Scene((s) async {
    await s.wait(300);
    await s.tap('components', then: 700);
    await s.tap('public', then: 700);
    await s.tap('package.json', then: 700);
  }, width: 460),
  'preview-rail': Scene(
    (s) async {
      await s.wait(300);
      final rail = s.tester.getRect(find.byType(BeuiPreviewRail).first);
      await s.move(rail.centerLeft + const Offset(16, -60));
      await s.wait(300);
      await s.move(rail.centerLeft + const Offset(16, 90), ms: 1600);
      await s.wait(700);
    },
    width: 640,
    top: true,
  ),
  'dock': Scene((s) async {
    await s.wait(300);
    for (final icon in [
      LucideIcons.mail,
      LucideIcons.list_music,
      LucideIcons.sparkles,
    ]) {
      await s.tap(_icon(icon), then: 500);
    }
    await s.move(_icon(LucideIcons.settings));
    await s.wait(800);
  }, width: 440),
  'tooltip': Scene((s) async {
    await s.wait(300);
    for (final label in ['Top', 'Right', 'Bottom', 'Left']) {
      await s.move(label, ms: 320);
      await s.wait(650);
    }
  }, width: 480),
  'context-menu': Scene(
    (s) async {
      await s.wait(300);
      await s.rightClick('Right click on me', then: 700);
      await s.move('Rename');
      await s.move('Download');
      await s.wait(300);
      await s.tap('Keep offline', then: 900);
    },
    width: 480,
    top: true,
  ),
  'popover': Scene(
    (s) async {
      await s.wait(300);
      await s.move('Hover me');
      await s.wait(1200);
      await s.tap('Edit profile', then: 1500);
      await s.key(LogicalKeyboardKey.escape, then: 700);
    },
    width: 560,
    builder: popoverDemo,
  ),
  'morphing-modal': Scene((s) async {
    await s.wait(300);
    await s.tap('Open wallet options', then: 1000);
    await s.tap(_icon(LucideIcons.scroll_text), then: 1500);
  }, width: 520),
  'center-morph-modal': Scene((s) async {
    await s.wait(300);
    await s.tap('Open modal', then: 1800);
    await s.key(LogicalKeyboardKey.escape, then: 900);
  }, width: 640),
  'text-animation': Scene(
    (s) async {
      await s.wait(2200);
      await s.tap('Next phrase', then: 1500);
    },
    width: 720,
    top: true,
  ),
  'number': Scene((s) async {
    await s.wait(500);
    await s.tap('Animate', then: 3000);
  }, width: 560),
  'animated-badge': Scene((s) => s.wait(5200), width: 380),
  'action-swap': Scene((s) async {
    await s.wait(300);
    await s.tap(find.text('Copy').first, then: 900);
    await s.tap('Send invite', then: 1100);
    await s.tap('Save', then: 1100);
  }, width: 560),
  'animated-toast-stack': Scene((s) async {
    await s.wait(300);
    await s.tap('Success', then: 700);
    await s.tap('Error', then: 700);
    await s.tap('Promise', then: 1600);
  }, width: 600),
  'theme-toggle': Scene((s) async {
    await s.wait(300);
    final toggles = find.byType(BeuiThemeToggle);
    await s.tap(toggles.at(1), then: 1100);
    await s.tap(toggles.at(3), then: 1300);
  }, width: 480),
  'bouncy-accordion': Scene((s) async {
    await s.wait(700);
    await s.tap('Launch Checklist', then: 1100);
    await s.tap('Ship Build', then: 1100);
  }, width: 660),
  'drawer': Scene((s) async {
    await s.wait(300);
    await s.tap('Open right', then: 1100);
    await s.tap('Close', then: 800);
    await s.tap('Open left', then: 1000);
  }, width: 640),
  'scroll-animation': Scene(
    (s) async {
      await s.wait(300);
      await s.scroll(
        find.byType(BeuiSmoothScroll).first,
        const Offset(0, 500),
        ms: 900,
      );
      await s.wait(700);
      await s.tap(_icon(LucideIcons.arrow_up).first, then: 1200);
    },
    width: 560,
    top: true,
  ),
  'range-slider': Scene(
    (s) async {
      await s.wait(300);
      await s.drag(
        find.byType(BeuiRangeSlider),
        const Offset(90, 0),
        ms: 600,
        then: 200,
      );
      await s.drag(
        find.byType(BeuiFluidSlider),
        const Offset(120, 0),
        nudge: const Offset(-40, 0),
        ms: 700,
        then: 200,
      );
      await s.drag(
        find.byType(BeuiWaveSlider),
        const Offset(140, 0),
        nudge: const Offset(-40, 0),
        ms: 900,
        then: 500,
      );
    },
    width: 760,
    top: true,
  ),
  'wheel-picker': Scene((s) async {
    await s.wait(300);
    final wheels = find.byType(BeuiWheelPicker);
    await s.swipe(wheels.at(0), const Offset(0, -90), ms: 320, then: 900);
    await s.swipe(wheels.at(2), const Offset(0, 110), ms: 320, then: 1100);
  }, width: 440),
  'table': Scene(
    (s) async {
      await s.wait(300);
      await s.tap('Name', then: 900);
      await s.tap(find.byType(BeuiCheckbox).at(2), then: 500);
      await s.scroll(
        s.at('Email', const Offset(0, 150)),
        const Offset(0, 700),
        ms: 900,
      );
      await s.wait(500);
    },
    width: 760,
    top: true,
  ),
  'shader-background': Scene(
    (s) async {
      await s.wait(1200);
      await s.tap('Voronoi', then: 1000);
      await s.tap('Metaballs', then: 1000);
    },
    width: 760,
    top: true,
  ),
  'cylinder-carousel': Scene((s) async {
    await s.wait(400);
    await s.drag(
      find.byType(BeuiCylinderCarousel),
      const Offset(-240, 0),
      ms: 700,
      then: 1300,
    );
    await s.tap('Convex', then: 1200);
  }, width: 720),
  'loader': Scene((s) => s.wait(3000), width: 720),

  // AI agents -------------------------------------------------------------
  'prompt-input': Scene((s) async {
    await s.wait(400);
    await s.tap(_icon(LucideIcons.plus), then: 900);
    await s.key(LogicalKeyboardKey.escape, then: 400);
    await s.tap(_icon(LucideIcons.arrow_up), then: 1600);
  }, width: 640),
  'message': Scene((s) async {
    await s.wait(300);
    await s.type(
      'Ship it on Friday',
      into: find.byType(EditableText),
      perLetter: 40,
    );
    await s.key(LogicalKeyboardKey.enter, then: 2200);
  }, width: 640),
  'message-bubble': Scene(
    (s) async {
      await s.wait(300);
      await s.type(
        'Add the changelog too',
        into: find.byType(EditableText),
        perLetter: 40,
      );
      await s.key(LogicalKeyboardKey.enter, then: 2200);
    },
    width: 640,
    top: true,
  ),
  'message-scroller': Scene((s) async {
    await s.wait(300);
    await s.scroll(
      find.byType(BeuiMessageScroller),
      const Offset(0, -420),
      ms: 800,
    );
    await s.wait(500);
    await s.type(
      'One more thing',
      into: find.byType(EditableText),
      perLetter: 40,
    );
    await s.key(LogicalKeyboardKey.enter, then: 1800);
  }, width: 640),
  'streaming-response': Scene((s) => s.wait(5600), width: 640, top: true),
  'image-generation': Scene((s) => s.wait(6400), width: 440),
  'citations': Scene(
    (s) async {
      await s.wait(3600);
      await s.tap(find.byType(BeuiCitation).first, then: 1400);
    },
    width: 620,
    top: true,
  ),
  'loading-states': Scene((s) => s.wait(5000), width: 560),
  'todo-list': Scene((s) => s.wait(6000), width: 560),
  'agent-activity': Scene((s) => s.wait(7000), width: 640, top: true),
  'tool-result': Scene((s) => s.wait(4600), width: 600, top: true),
  'code-block': Scene((s) => s.wait(5200), width: 700, top: true),
  'file-diff': Scene((s) => s.wait(4600), width: 640, top: true),
  'tool-approval': Scene(
    (s) async {
      await s.wait(900);
      await s.tap('Allow once', then: 2600);
    },
    width: 580,
    top: true,
  ),
  'approval-card': Scene(
    (s) async {
      await s.wait(1000);
      await s.tap('A broader collection', then: 1600);
      await s.tap('Accessibility', then: 1000);
    },
    width: 620,
    top: true,
  ),
  'ai-sidebar': Scene((s) async {
    await s.wait(500);
    await s.tap(_icon(LucideIcons.panel_left).first, then: 900);
    await s.tap(_icon(LucideIcons.panel_left).first, then: 900);
    await s.tap(find.text('Platform').first, then: 1000);
  }, width: 1000),
  'chat-app': Scene((s) async {
    await s.wait(1000);
    await s.tap('Allow once', then: 3400);
  }, width: 1060),
  'voice-orb': Scene((s) => s.wait(3600), width: 400, heavy: true),
  'voice-note': Scene((s) async {
    await s.wait(300);
    await s.tap(find.byType(BeuiVoiceNote), then: 2400);
  }, width: 420),
  'context-meter': Scene((s) async {
    await s.wait(300);
    await s.tap(find.byType(BeuiContextMeter), then: 1300);
    await s.key(LogicalKeyboardKey.escape, then: 400);
    await s.tap('Add message', then: 900);
  }, width: 460),
  'agent-theme': Scene(
    (s) async {
      await s.wait(1400);
      await s.tap('Approve', then: 1600);
    },
    width: 640,
    top: true,
  ),

  // Blocks ----------------------------------------------------------------
  'liquid-action-menu': Scene((s) async {
    await s.wait(300);
    await s.tap(_icon(LucideIcons.plus), then: 1500);
    await s.tap(_icon(LucideIcons.link_2), then: 1200);
  }, width: 640),
  'flight-seat-map': Scene(
    (s) async {
      await s.wait(1000);
      final map = s.tester.getRect(find.byType(BeuiFlightSeatMap));
      await s.tap(Offset(map.center.dx + 62, 330), then: 1400);
      await s.wait(700);
    },
    width: 640,
    top: true,
  ),
  'swipe-deck': Scene((s) async {
    await s.wait(300);
    await s.swipe('Lake Cabin', const Offset(260, -20), ms: 500, then: 700);
    await s.swipe('Studio Loft', const Offset(-260, -20), ms: 500, then: 700);
    await s.tap(_icon(LucideIcons.heart), then: 900);
  }, width: 680),
  'infinite-masonry': Scene(
    (s) async {
      await s.wait(500);
      await s.scroll(const Offset(400, 350), const Offset(0, 1500), ms: 2400);
      await s.wait(700);
    },
    width: 720,
    heavy: true,
    top: true,
  ),
  'notification-stack': Scene((s) async {
    await s.wait(500);
    await s.move(find.byType(BeuiNotificationStack));
    await s.wait(1200);
    await s.tap(find.byType(BeuiNotificationStack), then: 1300);
  }, width: 520),
  'project-folder': _hover<BeuiProjectFolder>(width: 460),
  'card-folder': Scene((s) async {
    await s.wait(300);
    await s.move(find.byType(BeuiCardFolder));
    await s.wait(900);
    await s.tap(find.byType(BeuiCardFolder), then: 1500);
  }, width: 560),
  'knockout-bracket': Scene(
    (s) async {
      await s.wait(1200);
      final wheel = s.tester.getRect(find.byType(BeuiKnockoutWheel));
      await s.move(wheel.center + const Offset(-170, -120));
      await s.wait(600);
      await s.move(wheel.center + const Offset(150, -150), ms: 1200);
      await s.wait(900);
    },
    width: 760,
    top: true,
  ),
  'availability-scheduler': Scene((s) async {
    await s.wait(900);
    await s.tap(find.byType(BeuiSwitch).at(5), then: 900);
    await s.tap(_icon(LucideIcons.plus).at(1), then: 1200);
  }, width: 760),
  'swap': Scene(
    (s) async {
      await s.wait(500);
      await s.tap(_icon(LucideIcons.arrow_down_up), then: 1000);
      await s.tap('SOL', then: 1300);
    },
    width: 560,
    top: true,
  ),
  'dynamic-island': Scene((s) async {
    await s.wait(300);
    await s.tap('Call', then: 1100);
    await s.tap('Timer', then: 1100);
    await s.tap('Music', then: 1200);
  }, width: 480),
  'command-palette': Scene((s) async {
    await s.wait(300);
    await s.tap('Open command palette', then: 800);
    await s.type('pro', perLetter: 160);
    await s.wait(500);
    await s.key(LogicalKeyboardKey.arrowDown, then: 600);
  }, width: 640),
  'morphing-search': Scene(
    (s) async {
      await s.wait(300);
      await s.tap('Find components', then: 900);
      await s.type('design', perLetter: 100);
      await s.wait(900);
    },
    width: 640,
    top: true,
  ),
  'morphing-search-chips': Scene((s) async {
    await s.wait(300);
    await s.tap(find.byType(BeuiMorphingSearchChips), then: 1500);
    await s.type('mo', perLetter: 160);
    await s.wait(900);
  }, width: 700),
  'expandable-action-bar': Scene((s) async {
    await s.wait(300);
    await s.move(_icon(LucideIcons.copy));
    await s.wait(500);
    await s.move(_icon(LucideIcons.archive), ms: 700);
    await s.wait(300);
    await s.leave();
    await s.wait(700);
    await s.tap('Expand', then: 1200);
  }, width: 660),
  'overflow-actions': Scene((s) async {
    await s.wait(300);
    await s.tap(_icon(LucideIcons.ellipsis), then: 1500);
    await s.tap(_icon(LucideIcons.x), then: 900);
  }, width: 560),
  'expandable-tabs': Scene((s) async {
    await s.wait(300);
    await s.tap(_icon(LucideIcons.rocket), then: 1100);
    await s.tap(_icon(LucideIcons.workflow), then: 1200);
  }, width: 560),
  'morphing-tabs': Scene((s) async {
    await s.wait(300);
    await s.tap('General', then: 900);
    await s.tap('Archive', then: 1000);
  }, width: 720),
  'swipeable-list': Scene((s) async {
    await s.wait(300);
    await s.swipe('Launch brief', const Offset(-150, 0), ms: 500, then: 900);
    await s.swipe('Client feedback', const Offset(280, 0), ms: 500, then: 1200);
  }, width: 560),
  'file-upload': Scene(
    (s) async {
      await s.wait(1200);
      await s.tap('Row', then: 1200);
      await s.tap(_icon(LucideIcons.rotate_ccw).first, then: 2200);
    },
    width: 620,
    top: true,
  ),
  'prediction-market': Scene(
    (s) async {
      await s.wait(500);
      await s.tap(find.textContaining('No').first, then: 900);
      await s.tap(find.textContaining('Yes').first, then: 900);
    },
    width: 520,
    builder: predictionMarketDemo,
  ),
  'card-dealer': Scene((s) async {
    await s.wait(300);
    await s.tap('Deal 3', then: 1100);
    await s.tap('Deal 3', then: 1100);
    await s.tap('Sort', then: 1100);
  }, width: 680),
  'prediction-market-card': Scene(
    (s) async {
      await s.wait(700);
      await s.tap('Update odds', then: 1200);
      await s.tap('Update odds', then: 1200);
    },
    width: 700,
    top: true,
  ),
  'wallet-card': Scene((s) async {
    await s.wait(400);
    await s.tap('Simulate balance change', then: 1200);
    await s.tap('Main Wallet', then: 1400);
  }, width: 520),
  'otp-input': Scene((s) async {
    await s.wait(300);
    await s.tap(find.byType(BeuiOtpInput), then: 200);
    await s.type('123456', perLetter: 200);
    await s.wait(1300);
  }, width: 400),
  'signup-form': Scene(
    (s) async {
      await s.wait(300);
      final fields = find.byType(EditableText);
      await s.type('Ada', into: fields.at(0));
      await s.type('ada@beui.dev', into: fields.at(1), perLetter: 40);
      await s.type('motion', into: fields.at(2));
      await s.wait(700);
    },
    width: 560,
    top: true,
  ),
  'bloom-menu': Scene((s) async {
    await s.wait(300);
    await s.tap('Create', then: 2000);
    await s.key(LogicalKeyboardKey.escape, then: 900);
  }, width: 520),
  'feedback-widget': Scene((s) async {
    await s.wait(300);
    await s.tap(_icon(LucideIcons.message_square), then: 1100);
    await s.type('Love the springs', perLetter: 60);
    await s.wait(700);
  }, width: 560),
  'not-found': Scene(
    (s) async {
      await s.wait(1500);
      await s.tap('magnetic', then: 900);
      await s.tap('stacked', then: 1200);
    },
    width: 640,
    top: true,
  ),

  // Casino ----------------------------------------------------------------
  'crash': Scene(
    (s) async {
      await s.wait(300);
      await s.tap('Start', then: 2300);
      await s.tap(find.textContaining('Cash out').last, then: 1600);
    },
    width: 700,
    builder: crashDemo,
    seed: 3,
  ),
  'slide-game': Scene((s) async {
    await s.wait(300);
    await s.tap('Slide', then: 5200);
  }, width: 760),
  'mines': Scene((s) async {
    await s.wait(300);
    await s.tap('Start', then: 500);
    final board = s.tester.getRect(find.byType(BeuiMines));
    for (final (x, y) in [(-1, 0), (1, 1), (0, -1)]) {
      await s.tap(
        Offset(board.center.dx + x * 84, board.center.dy + y * 84),
        then: 700,
      );
    }
    await s.tap(find.textContaining('Cash out'), then: 1400);
  }, width: 860),
  'plinko': Scene((s) async {
    await s.wait(300);
    for (var i = 0; i < 4; i++) {
      await s.tap(find.textContaining('Drop').last, then: 260);
    }
    await s.wait(3400);
  }, width: 1000),

  // Charts ----------------------------------------------------------------
  'dot-histogram': Scene((s) async {
    await s.wait(1400);
    final plot = s.tester.getRect(
      find
          .descendant(
            of: find.byType(BeuiDotHistogram),
            matching: find.byType(CustomPaint),
          )
          .first,
    );
    final start = Offset(plot.left + plot.width * 0.14, plot.bottom - 40);
    await s.drag(start, Offset(plot.width * 0.24, 0), ms: 650, then: 2200);
    await s.tap('Put back', then: 1700);
  }, width: 640),
  'line-chart': _chart<BeuiLineChart>(y: 30),
  'bar-chart': _chart<BeuiBarChartPlot>(),
  'sparkline': Scene((s) async {
    await s.wait(1400);
    await s.tap('Add sample', then: 900);
    final line = s.tester.getRect(find.byType(BeuiSparkline).last);
    await s.move(line.centerLeft + const Offset(120, 0));
    await s.move(line.centerRight - const Offset(160, 0), ms: 1600);
    await s.wait(500);
  }, width: 720),
  'sankey-chart': _chart<BeuiSankeyChart>(y: -60),
  'treemap': Scene((s) async {
    await s.wait(900);
    await s.move('NVDA');
    await s.wait(500);
    await s.tap('Q2', then: 1100);
    await s.tap('Q3', then: 1100);
  }, width: 720),
  'candlestick-chart': _chart<BeuiCandlestickPlot>(),
  'donut-chart': Scene((s) async {
    await s.wait(1300);
    await s.move('Business');
    await s.wait(500);
    await s.tap('Enterprise', then: 1200);
  }, width: 700),
  'volume-profile': _chart<BeuiVolumeProfilePlot>(reach: 0.12),
  'status-bar': _chart<BeuiStatusBarPlot>(),
  'composition-chart': _chart<BeuiCompositionChart>(),
  'funnel-chart': Scene(
    (s) async {
      await s.wait(1200);
      await s.move('10,800');
      await s.wait(500);
      await s.tap('Horizontal', then: 1500);
    },
    width: 740,
    top: true,
  ),
  'liquidity-heatmap': _chart<BeuiLiquidityPlot>(),
  'bump-chart': Scene(
    (s) async {
      await s.wait(1800);
      await s.tap('Shuffle rankings', then: 1600);
      await s.move(find.textContaining('Canvas').last);
      await s.wait(700);
    },
    width: 740,
    top: true,
  ),
  'order-book': Scene(
    (s) async {
      await s.wait(1200);
      await s.tap('Step', then: 700);
      await s.tap('Step', then: 700);
      await s.wait(1600);
    },
    width: 860,
    top: true,
  ),
  'heat-calendar': _chart<BeuiHeatCalendar>(width: 460),
  'returns-calendar': _chart<BeuiReturnsCalendar>(width: 700),
  'price-target-fan': _chart<BeuiPriceTargetFan>(),

  // Micro interactions ----------------------------------------------------
  'like-button': _toggle<BeuiLikeButton>(width: 200),
  'bookmark-button': _toggle<BeuiBookmarkButton>(width: 240),
  'upvote-button': _toggle<BeuiUpvoteButton>(width: 200),
  'copy-button': _tap<BeuiCopyButton>(width: 220, then: 2600),
  'text-morph': Scene((s) async {
    await s.wait(300);
    for (var i = 0; i < 3; i++) {
      await s.tap('Next word', then: 800);
    }
  }, width: 300),
  'follow-button': _toggle<BeuiFollowButton>(width: 240),
  'star-rating': Scene((s) async {
    await s.wait(300);
    final stars = s.tester.getRect(find.byType(BeuiStarRating));
    await s.move(stars.centerLeft + const Offset(12, 0));
    await s.move(stars.centerRight - const Offset(46, 0), ms: 700);
    await s.tap(stars.centerRight - const Offset(46, 0), then: 1300);
  }),
  'add-to-cart': Scene((s) async {
    await s.wait(300);
    await s.tap(find.byType(BeuiAddToCart), then: 1000);
    await s.tap(_icon(LucideIcons.plus), then: 500);
    await s.tap(_icon(LucideIcons.plus), then: 900);
  }, width: 300),
  'delete-button': Scene((s) async {
    await s.wait(300);
    await s.tap(find.byType(BeuiDeleteButton), then: 900);
    await s.tap(
      find.byType(BeuiDeleteButton),
      nudge: const Offset(16, 0),
      then: 2200,
    );
  }, width: 260),
  'download-button': _tap<BeuiDownloadButton>(width: 260, then: 3600),
  'send-button': _tap<BeuiSendButton>(width: 260, then: 2800),
  'refresh-button': _tap<BeuiRefreshButton>(width: 260, then: 2800),
  'message-status': Scene((s) async {
    await s.wait(700);
    for (var i = 0; i < 4; i++) {
      await s.tap(find.byType(BeuiMessageStatus), then: 700);
    }
  }, width: 240),
  'notification-bell': Scene((s) async {
    await s.wait(300);
    await s.tap('Add notification', then: 1000);
    await s.tap('Add notification', then: 1000);
  }, width: 340),
  'reaction-picker': Scene((s) async {
    await s.wait(300);
    await s.move(find.byType(BeuiReactionPicker));
    await s.wait(1000);
    await s.move(
      find.byType(BeuiReactionPicker),
      nudge: const Offset(30, -44),
      ms: 500,
    );
    await s.wait(400);
    await s.tap(s.at(find.byType(BeuiReactionPicker), const Offset(30, -44)));
    await s.wait(600);
  }, width: 320),
  'share-button': Scene((s) async {
    await s.wait(300);
    await s.tap(find.byType(BeuiShareButton), then: 1100);
    await s.tap(_icon(LucideIcons.link), then: 1300);
  }, width: 340),
  'mute-toggle': _toggle<BeuiMuteToggle>(width: 180, hold: 900),
  'lock-toggle': _toggle<BeuiLockToggle>(width: 240, hold: 1000),
  'poll-vote': Scene((s) async {
    await s.wait(300);
    await s.tap('Easing curves', then: 2200);
  }, width: 420),
  'status-icon': Scene((s) async {
    await s.wait(700);
    for (var i = 0; i < 4; i++) {
      await s.tap(find.byType(BeuiStatusIcon), then: 700);
    }
  }, width: 360),
  'confetti': Scene((s) async {
    await s.wait(300);
    await s.tap('Celebrate', then: 3000);
  }, width: 480),
  'click-burst': Scene((s) async {
    await s.wait(300);
    await s.tap(find.byType(BeuiClickBurst), then: 900);
    await s.tap(find.byType(BeuiClickBurst), then: 900);
  }, width: 220),
  'clap-button': Scene((s) async {
    await s.wait(300);
    for (var i = 0; i < 4; i++) {
      await s.tap(find.byType(BeuiClapButton), then: 200);
    }
    await s.wait(1200);
  }, width: 200),
  'password-reveal': Scene((s) async {
    await s.wait(300);
    final eye = s.tester
        .getRect(find.byType(BeuiPasswordReveal))
        .centerRight
        .translate(-20, 0);
    await s.tap(eye, then: 1300);
    await s.tap(eye, then: 1000);
  }, width: 340),
  'task-check': Scene((s) async {
    await s.wait(300);
    await s.tap(find.byType(BeuiTaskCheck).at(0), then: 700);
    await s.tap(find.byType(BeuiTaskCheck).at(1), then: 1000);
  }, width: 340),
  'resend-button': Scene((s) async {
    await s.wait(5400);
    await s.tap(find.byType(BeuiResendButton), then: 1600);
  }, width: 280),
  'pin-button': Scene((s) async {
    await s.wait(300);
    await s.tap(find.byType(BeuiPinButton).at(2), then: 1200);
    await s.tap(find.byType(BeuiPinButton).at(1), then: 1200);
  }, width: 360),
  'back-to-top': Scene((s) async {
    await s.wait(300);
    await s.scroll(const Offset(180, 130), const Offset(0, 420), ms: 900);
    await s.wait(700);
    await s.tap(find.byType(BeuiBackToTop), then: 1100);
  }, width: 360),

  // Sounds ----------------------------------------------------------------
  'sound-kit': Scene(
    (s) async {
      await s.wait(400);
      for (final name in ['Tap', 'Toggle', 'Success']) {
        await s.tap(name, then: 800, nudge: const Offset(0, -40));
      }
    },
    width: 760,
    top: true,
  ),
};

/// Rests the mouse on the first [T].
Scene _hover<T extends Widget>({double width = 480}) => Scene((s) async {
  await s.wait(400);
  await s.move(find.byType(T));
  await s.wait(1600);
  await s.leave();
  await s.wait(900);
}, width: width);
