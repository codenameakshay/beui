// The explorer catalog — the single source of truth for what the gallery shows.
//
// Mirrors the section/order of beui.dev's component explorer: Components
// ("motion"), AI Agents, Blocks, and Charts — each in the same order as the
// site's sidebar, wired to the Flutter demo builders.
import 'package:flutter/widgets.dart';

import '../demos/flight_seat_map_demo.dart';
import '../demos/bookshelf_demo.dart';
import '../demos/volvelle_demo.dart';
import '../demos/context_meter_demo.dart';
import '../demos/split_flap_demo.dart';
import '../demos/particle_morph_demo.dart';
import '../demos/liquid_action_menu_demo.dart';
import '../demos/swipe_deck_demo.dart';
import '../demos/wave_reveal_demo.dart';
import '../demos/before_after_slider_demo.dart';
import '../demos/qr_code_demo.dart';
import '../demos/action_rails_demo.dart';
import '../demos/action_swap_demo.dart';
import '../demos/adaptive_stepper_demo.dart';
import '../demos/agent_activity_demo.dart';
import '../demos/agent_theme_demo.dart';
import '../demos/ai_sidebar_demo.dart';
import '../demos/alert_demo.dart';
import '../demos/animated_badge_demo.dart';
import '../demos/animated_sidebar_demo.dart';
import '../demos/animated_toast_stack_demo.dart';
import '../demos/approval_card_demo.dart';
import '../demos/arc_dock_demo.dart';
import '../demos/arc_picker_demo.dart';
import '../demos/aspect_ratio_demo.dart';
import '../demos/avatar_group_demo.dart';
import '../demos/availability_scheduler_demo.dart';
import '../demos/bloom_menu_demo.dart';
import '../demos/bounce_sidebar_demo.dart';
import '../demos/bottom_sheet_demo.dart';
import '../demos/breadcrumb_demo.dart';
import '../demos/bouncy_accordion_demo.dart';
import '../demos/button_demo.dart';
import '../demos/card_demo.dart';
import '../demos/card_dealer_demo.dart';
import '../demos/card_folder_demo.dart';
import '../demos/casino/crash_balloon_demo.dart';
import '../demos/casino/crash_demo.dart';
import '../demos/casino/crash_tower_demo.dart';
import '../demos/casino/slide_demo.dart';
import '../demos/center_morph_modal_demo.dart';
import '../demos/chat_app_demo.dart';
import '../demos/checkbox_demo.dart';
import '../demos/citations_demo.dart';
import '../demos/code_block_demo.dart';
import '../demos/collapsible_demo.dart';
import '../demos/color_picker_demo.dart';
import '../demos/color_selector_demo.dart';
import '../demos/combobox_demo.dart';
import '../demos/command_palette_demo.dart';
import '../demos/context_menu_demo.dart';
import '../demos/cylinder_carousel_demo.dart';
import '../demos/date_range_picker_demo.dart';
import '../demos/dock_demo.dart';
import '../demos/drawer_demo.dart';
import '../demos/dropdown_menu_demo.dart';
import '../demos/dynamic_island_demo.dart';
import '../demos/expandable_control_demo.dart';
import '../demos/expandable_tabs_demo.dart';
import '../demos/expanding_arrow_button_demo.dart';
import '../demos/feedback_widget_demo.dart';
import '../demos/file_diff_demo.dart';
import '../demos/file_tree_demo.dart';
import '../demos/file_upload_demo.dart';
import '../demos/image_generation_demo.dart';
import '../demos/image_viewer_demo.dart';
import '../demos/infinite_masonry_demo.dart';
import '../demos/input_demo.dart';
import '../demos/knockout_bracket_demo.dart';
import '../demos/loader_demo.dart';
import '../demos/loading_states_demo.dart';
import '../demos/marquee_demo.dart';
import '../demos/message_bubble_demo.dart';
import '../demos/message_demo.dart';
import '../demos/message_scroller_demo.dart';
import '../demos/mines_demo.dart';
import '../demos/morphing_modal_demo.dart';
import '../demos/morphing_search_demo.dart';
import '../demos/morphing_search_chips_demo.dart';
import '../demos/morphing_tabs_demo.dart';
import '../demos/multi_select_demo.dart';
import '../demos/not_found_demo.dart';
import '../demos/notification_stack_demo.dart';
import '../demos/number_demo.dart';
import '../demos/otp_input_demo.dart';
import '../demos/pagination_demo.dart';
import '../demos/plinko_demo.dart';
import '../demos/popover_demo.dart';
import '../demos/popover_morph_demo.dart';
import '../demos/prediction_market_card_demo.dart';
import '../demos/prediction_market_demo.dart';
import '../demos/preview_rail_demo.dart';
import '../demos/project_folder_demo.dart';
import '../demos/prompt_input_demo.dart';
import '../demos/pull_to_refresh_demo.dart';
import '../demos/radio_demo.dart';
import '../demos/range_slider_demo.dart';
import '../demos/scroll_animation_demo.dart';
import '../demos/select_demo.dart';
import '../demos/shader_background_demo.dart';
import '../demos/shared_layout_bg_demo.dart';
import '../demos/signup_form_demo.dart';
import '../demos/sortable_stack_demo.dart';
import '../demos/streaming_response_demo.dart';
import '../demos/swap_demo.dart';
import '../demos/swipeable_list_demo.dart';
import '../demos/switch_demo.dart';
import '../demos/table_demo.dart';
import '../demos/tabs_demo.dart';
import '../demos/text_animation_demo.dart';
import '../demos/theme_toggle_demo.dart';
import '../demos/tilt_card_demo.dart';
import '../demos/timeline_demo.dart';
import '../demos/todo_list_demo.dart';
import '../demos/tool_approval_demo.dart';
import '../demos/tool_result_demo.dart';
import '../demos/tooltip_demo.dart';
import '../demos/voice_note_demo.dart';
import '../demos/voice_orb_demo.dart';
import '../demos/wallet_card_demo.dart';
import '../demos/wheel_picker_demo.dart';
import 'catalog_charts.dart';
import 'catalog_micro.dart';
import 'catalog_sounds.dart';

/// The top-level groups in the explorer, mirroring the site's sidebar.
enum ExploreSection {
  components('Components', 'motion', 'Motion primitives with composable APIs.'),
  agents(
    'AI Agents',
    'agents',
    'Conversational and agent-reasoning interfaces.',
  ),
  blocks('Blocks', 'blocks', 'Composed, product-ready motion patterns.'),
  charts(
    'Charts',
    'charts',
    'Animated data visualizations with spring motion.',
  ),
  casino('Casino', 'casino', 'Animated games with fair, server-ready rounds.'),
  microInteractions(
    'Micro Interactions',
    'micro-interactions',
    'Small controls with one well-made moment each.',
  ),
  sounds(
    'Sounds',
    'sounds',
    'Interface sounds, synthesized live. No audio files.',
  );

  const ExploreSection(this.title, this.slug, this.subtitle);

  /// Display title, such as "AI Agents".
  final String title;

  /// URL slug, matching the site's.
  final String slug;

  /// One-line subtitle shown under the index heading.
  final String subtitle;
}

/// One catalog entry — a component or block, its metadata, and its live demo.
@immutable
class ExploreEntry {
  const ExploreEntry({
    required this.title,
    required this.slug,
    required this.section,
    required this.blurb,
    required this.builder,
    this.isNew = false,
    this.sourceFile,
  });

  /// Display title, e.g. "Switch".
  final String title;

  /// Slug matching the source route, e.g. "switch".
  final String slug;

  /// Which group this belongs to.
  final ExploreSection section;

  /// A short, one-line functional description (card body + detail subtitle).
  final String blurb;

  /// Whether to show the teal "NEW" badge, matching the source.
  final bool isNew;

  /// Builds the live demo.
  final WidgetBuilder builder;

  /// Overrides the demo file path shown on the Code tab, for entries whose
  /// demo lives in a shared file rather than `<slug>_demo.dart`.
  final String? sourceFile;
}

/// Composes the gooey Popover and its Morph variant onto one page, mirroring the
/// source's single "Popover" entry that documents both.
Widget _popoverCombined(BuildContext context) =>
    _StackedDemos(builders: const [popoverDemo, popoverMorphDemo]);

Widget _predictionMarketCombined(BuildContext context) => _StackedDemos(
  builders: const [predictionMarketCardDemo, predictionMarketDemo],
);

Widget _crashCombined(BuildContext context) => const _StackedDemos(
  builders: [crashDemo, crashBalloonDemo, crashTowerDemo],
);

class _StackedDemos extends StatelessWidget {
  const _StackedDemos({required this.builders});
  final List<WidgetBuilder> builders;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final (i, builder) in builders.indexed) ...[
          if (i > 0) const SizedBox(height: 56),
          builder(context),
        ],
      ],
    );
  }
}

/// Components ("motion") — same order as beui.dev/components/motion (All).
const List<ExploreEntry> kComponents = [
  ExploreEntry(
    title: 'Arc Dock',
    slug: 'arc-dock',
    section: ExploreSection.components,
    isNew: true,
    blurb:
        'A four-button navigation bar with a raised center button that fans out three quick actions.',
    builder: arcDockDemo,
  ),
  ExploreEntry(
    title: 'Volvelle',
    slug: 'volvelle',
    section: ExploreSection.components,
    isNew: true,
    blurb:
        'A radial menu that opens from a button. Drag to a destination or move past it to reveal its actions.',
    builder: volvelleDemo,
  ),
  ExploreEntry(
    title: 'Bookshelf',
    slug: 'bookshelf',
    section: ExploreSection.components,
    isNew: true,
    blurb: 'Pull a book off the shelf and turn it to face you.',
    builder: bookshelfDemo,
  ),
  ExploreEntry(
    title: 'Wave Reveal',
    slug: 'wave-reveal',
    section: ExploreSection.components,
    isNew: true,
    blurb:
        'A colourful wave carries one screen into the next, bending it as it passes.',
    builder: waveRevealDemo,
  ),
  ExploreEntry(
    title: 'Before After Slider',
    slug: 'before-after-slider',
    section: ExploreSection.components,
    isNew: true,
    blurb: 'Compare two pictures with a divider that bends as you drag it.',
    builder: beforeAfterSliderDemo,
  ),
  ExploreEntry(
    title: 'QR Code',
    slug: 'qr-code',
    section: ExploreSection.components,
    isNew: true,
    blurb: 'A QR code that builds itself piece by piece, in four styles.',
    builder: qrCodeDemo,
  ),
  ExploreEntry(
    title: 'Split-Flap',
    slug: 'split-flap',
    section: ExploreSection.components,
    isNew: true,
    blurb:
        'An old departure board: every tile flips forward to its next letter.',
    builder: splitFlapDemo,
  ),
  ExploreEntry(
    title: 'Particle Morph',
    slug: 'particle-morph',
    section: ExploreSection.components,
    isNew: true,
    blurb:
        'A word or icon made of dots that fly into the next shape and scatter from the pointer.',
    builder: particleMorphDemo,
  ),
  ExploreEntry(
    title: 'Dropdown Menu',
    slug: 'dropdown-menu',
    section: ExploreSection.components,
    isNew: true,
    blurb:
        'A menu with submenus, checks, radio groups and full keyboard control.',
    builder: dropdownMenuDemo,
  ),
  ExploreEntry(
    title: 'Timeline',
    slug: 'timeline',
    section: ExploreSection.components,
    isNew: true,
    blurb: 'A draggable timeline of dated events around a focused card.',
    builder: timelineDemo,
  ),
  ExploreEntry(
    title: 'Animated Alert',
    slug: 'alert',
    section: ExploreSection.components,
    isNew: true,
    blurb: 'Composable feedback with smooth transitions.',
    builder: alertDemo,
  ),
  ExploreEntry(
    title: 'Animated Collapsible',
    slug: 'collapsible',
    section: ExploreSection.components,
    isNew: true,
    blurb: 'Expandable content with a smooth reveal.',
    builder: collapsibleDemo,
  ),
  ExploreEntry(
    title: 'Aspect Ratio',
    slug: 'aspect-ratio',
    section: ExploreSection.components,
    isNew: true,
    blurb: 'Responsive media with smooth aspect ratio transitions.',
    builder: aspectRatioDemo,
  ),
  ExploreEntry(
    title: 'Arc Picker',
    slug: 'arc-picker',
    section: ExploreSection.components,
    isNew: true,
    blurb:
        'Radial text picker with top, bottom, left or right curves and a growing selection bracket.',
    builder: arcPickerDemo,
  ),
  ExploreEntry(
    title: 'Sortable List',
    slug: 'sortable-stack',
    section: ExploreSection.components,
    isNew: true,
    blurb:
        'Composable sortable list with group, item, handle, content and undo.',
    builder: sortableStackDemo,
  ),
  ExploreEntry(
    title: 'Image Viewer',
    slug: 'image-viewer',
    section: ExploreSection.components,
    isNew: true,
    blurb:
        'Composable gallery viewer with lightbox, zoom, pan and keyboard navigation.',
    builder: imageViewerDemo,
  ),
  ExploreEntry(
    title: 'Date Range Picker',
    slug: 'date-range-picker',
    section: ExploreSection.components,
    isNew: true,
    blurb:
        'Composable date range picker with calendar, presets and keyboard navigation.',
    builder: dateRangePickerDemo,
  ),
  ExploreEntry(
    title: 'Card',
    slug: 'card',
    section: ExploreSection.components,
    isNew: true,
    blurb:
        'Composable card with header, title, description, action, content and footer.',
    builder: cardDemo,
  ),
  ExploreEntry(
    title: 'Color Picker',
    slug: 'color-picker',
    section: ExploreSection.components,
    isNew: true,
    blurb:
        'Composable color picker with area, hue, alpha, hex, channels and presets.',
    builder: colorPickerDemo,
  ),
  ExploreEntry(
    title: 'Animated Color Selector',
    slug: 'color-selector',
    section: ExploreSection.components,
    isNew: true,
    blurb: 'Color swatches with a spring-gliding selection ring.',
    builder: colorSelectorDemo,
  ),
  ExploreEntry(
    title: 'Animated Pagination',
    slug: 'pagination',
    section: ExploreSection.components,
    isNew: true,
    blurb: 'Spring-animated pagination with page ranges and jump controls.',
    builder: paginationDemo,
  ),
  ExploreEntry(
    title: 'Animated Avatar Group',
    slug: 'avatar-group',
    section: ExploreSection.components,
    isNew: true,
    blurb: 'Overlapping member avatars with an expandable overflow group.',
    builder: avatarGroupDemo,
  ),
  ExploreEntry(
    title: 'Animated Breadcrumb',
    slug: 'breadcrumb',
    section: ExploreSection.components,
    isNew: true,
    blurb:
        'Composable breadcrumb with path transitions and an overflow ellipsis.',
    builder: breadcrumbDemo,
  ),
  ExploreEntry(
    title: 'Tilt Card',
    slug: 'tilt-card',
    section: ExploreSection.components,
    blurb: '3D perspective tilt on hover with a cursor-tracked glare.',
    builder: tiltCardDemo,
  ),
  ExploreEntry(
    title: 'Button',
    slug: 'button',
    section: ExploreSection.components,
    blurb:
        'Spring-pressed Button plus Stateful, Magnetic and Metallic variants.',
    builder: buttonDemo,
  ),
  ExploreEntry(
    title: 'Animated CTA Buttons',
    slug: 'expanding-arrow-button',
    section: ExploreSection.components,
    blurb:
        'Call-to-action buttons with expanding, hold and slide interactions.',
    builder: expandingArrowButtonDemo,
  ),
  ExploreEntry(
    title: 'Expandable Control',
    slug: 'expandable-control',
    section: ExploreSection.components,
    isNew: true,
    blurb: 'Click-to-expand button and chip controls with spring layout.',
    builder: expandableControlDemo,
  ),
  ExploreEntry(
    title: 'Adaptive Stepper',
    slug: 'adaptive-stepper',
    section: ExploreSection.components,
    isNew: true,
    blurb:
        'Numeric stepper whose footprint adapts at min/max while the value rolls.',
    builder: adaptiveStepperDemo,
  ),
  ExploreEntry(
    title: 'Marquee',
    slug: 'marquee',
    section: ExploreSection.components,
    blurb: 'Infinite horizontal or vertical scroll with pause-on-hover.',
    builder: marqueeDemo,
  ),
  ExploreEntry(
    title: 'Tabs',
    slug: 'tabs',
    section: ExploreSection.components,
    blurb:
        'Pill, segment or underline tabs with a spring indicator and optional icons.',
    builder: tabsDemo,
  ),
  ExploreEntry(
    title: 'Switch',
    slug: 'switch',
    section: ExploreSection.components,
    blurb: 'Toggle with a spring-driven thumb and press feedback.',
    builder: switchDemo,
  ),
  ExploreEntry(
    title: 'Input',
    slug: 'input',
    section: ExploreSection.components,
    blurb:
        'Text field with icons, optional stable error row, error shake and a success check.',
    builder: inputDemo,
  ),
  ExploreEntry(
    title: 'Select',
    slug: 'select',
    section: ExploreSection.components,
    blurb:
        'Panel that bouncily unfolds from the trigger, plus a Morph variant.',
    builder: selectDemo,
  ),
  ExploreEntry(
    title: 'Combobox',
    slug: 'combobox',
    section: ExploreSection.components,
    isNew: true,
    blurb:
        'Searchable combobox with grouped filtering and keyboard navigation.',
    builder: comboboxDemo,
  ),
  ExploreEntry(
    title: 'Multi Select',
    slug: 'multi-select',
    section: ExploreSection.components,
    isNew: true,
    blurb:
        'Searchable multi-select with removable tokens and a morphing panel.',
    builder: multiSelectDemo,
  ),
  ExploreEntry(
    title: 'Checkbox',
    slug: 'checkbox',
    section: ExploreSection.components,
    blurb: 'Draw-on checkmark with spring press feedback and indeterminate.',
    builder: checkboxDemo,
  ),
  ExploreEntry(
    title: 'Radio Group',
    slug: 'radio',
    section: ExploreSection.components,
    blurb: 'Single-select with a gliding indicator dot and spring feedback.',
    builder: radioDemo,
  ),
  ExploreEntry(
    title: 'Bottom Sheet',
    slug: 'bottom-sheet',
    section: ExploreSection.components,
    blurb: 'Draggable sheet with snap points, inertia and a glass surface.',
    builder: bottomSheetDemo,
  ),
  ExploreEntry(
    title: 'Pull to Refresh',
    slug: 'pull-to-refresh',
    section: ExploreSection.components,
    blurb: 'Pull-to-refresh with drag resistance and async refresh handling.',
    builder: pullToRefreshDemo,
  ),
  ExploreEntry(
    title: 'Shared Layout Background',
    slug: 'shared-layout-bg',
    section: ExploreSection.components,
    blurb: 'A pill that glides between hovered items with a blur enter/exit.',
    builder: sharedLayoutDemo,
  ),
  ExploreEntry(
    title: 'Bounce Sidebar',
    slug: 'bounce-sidebar',
    section: ExploreSection.components,
    blurb: 'A vertical sidebar whose active dot springs along a curved path.',
    builder: bounceSidebarDemo,
  ),
  ExploreEntry(
    title: 'Animated Sidebar',
    slug: 'animated-sidebar',
    section: ExploreSection.components,
    blurb:
        'App sidebar that folds to an icon rail on desktop, sheet on mobile.',
    builder: animatedSidebarDemo,
  ),
  ExploreEntry(
    title: 'File Tree',
    slug: 'file-tree',
    section: ExploreSection.components,
    isNew: true,
    blurb:
        'Composable file and folder tree with springing branches and keyboard navigation.',
    builder: fileTreeDemo,
  ),
  ExploreEntry(
    title: 'Preview Rail',
    slug: 'preview-rail',
    section: ExploreSection.components,
    blurb:
        'Navigation rail of ticks that preview a destination — hover or tap.',
    builder: previewRailDemo,
  ),
  ExploreEntry(
    title: 'Dock',
    slug: 'dock',
    section: ExploreSection.components,
    blurb: 'macOS-style dock with grouped actions and a gliding active pill.',
    builder: dockDemo,
  ),
  ExploreEntry(
    title: 'Tooltip',
    slug: 'tooltip',
    section: ExploreSection.components,
    blurb:
        'Hover or focus tooltip with an optional arrow, alignment and spring spawn.',
    builder: tooltipDemo,
  ),
  ExploreEntry(
    title: 'Context Menu',
    slug: 'context-menu',
    section: ExploreSection.components,
    blurb:
        'Context-menu primitives with a pointer-origin clip morph and typeahead.',
    builder: contextMenuDemo,
  ),
  ExploreEntry(
    title: 'Popover',
    slug: 'popover',
    section: ExploreSection.components,
    blurb: 'Gooey popover that oozes from the trigger, plus a Morph variant.',
    builder: _popoverCombined,
  ),
  ExploreEntry(
    title: 'Morphing Modal',
    slug: 'morphing-modal',
    section: ExploreSection.components,
    blurb:
        'A panel that morphs its height between inner views, blur cross-fade.',
    builder: morphingModalDemo,
  ),
  ExploreEntry(
    title: 'Center Morph Modal',
    slug: 'center-morph-modal',
    section: ExploreSection.components,
    blurb:
        'A full-size surface that unfolds from its exact center and folds back.',
    builder: centerMorphModalDemo,
  ),
  ExploreEntry(
    title: 'Text Animation',
    slug: 'text-animation',
    section: ExploreSection.components,
    blurb:
        'Scramble, chromatic sweep, reveal, shimmer and letter-cascade swaps.',
    builder: textAnimationDemo,
  ),
  ExploreEntry(
    title: 'Number Animation',
    slug: 'number',
    section: ExploreSection.components,
    blurb: 'Digit swap, count-up values and rolling digit tickers.',
    builder: numberDemo,
  ),
  ExploreEntry(
    title: 'Animated Badge',
    slug: 'animated-badge',
    section: ExploreSection.components,
    blurb: 'Status badge with animated state icons and pulse feedback.',
    builder: animatedBadgeDemo,
  ),
  ExploreEntry(
    title: 'Action Swap',
    slug: 'action-swap',
    section: ExploreSection.components,
    blurb: 'Swap a button\'s text and icons with blur, roll or cascade motion.',
    builder: actionSwapDemo,
  ),
  ExploreEntry(
    title: 'Animated Toast Stack',
    slug: 'animated-toast-stack',
    section: ExploreSection.components,
    blurb: 'Stacked toasts with status morphs, swipe dismissal and actions.',
    builder: animatedToastStackDemo,
  ),
  ExploreEntry(
    title: 'Theme Toggle',
    slug: 'theme-toggle',
    section: ExploreSection.components,
    blurb: 'Theme toggle with a full-page clip-path reveal.',
    builder: themeToggleDemo,
  ),
  ExploreEntry(
    title: 'Bouncy Accordion',
    slug: 'bouncy-accordion',
    section: ExploreSection.components,
    blurb: 'Single-open accordion with a weighted spring layout.',
    builder: bouncyAccordionDemo,
  ),
  ExploreEntry(
    title: 'Drawer',
    slug: 'drawer',
    section: ExploreSection.components,
    blurb: 'Side panel that springs in with a backdrop blur and esc-to-close.',
    builder: drawerDemo,
  ),
  ExploreEntry(
    title: 'Scroll Animation',
    slug: 'scroll-animation',
    section: ExploreSection.components,
    blurb: 'A smooth-scroll provider and a reading-progress indicator.',
    builder: scrollAnimationDemo,
  ),
  ExploreEntry(
    title: 'Range Slider',
    slug: 'range-slider',
    section: ExploreSection.components,
    blurb: 'Inline, ticked bar, liquid fill, wave, bubble and ruler sliders.',
    builder: rangeSliderDemo,
  ),
  ExploreEntry(
    title: 'Wheel Picker',
    slug: 'wheel-picker',
    section: ExploreSection.components,
    blurb:
        'iOS-style 3D picker drum with momentum snap; composes into pickers.',
    builder: wheelPickerDemo,
  ),
  ExploreEntry(
    title: 'Table',
    slug: 'table',
    section: ExploreSection.components,
    blurb:
        'Virtualized table smooth at 10k+ rows: sort, select, resize, reorder, edit, async.',
    builder: tableDemo,
  ),
  ExploreEntry(
    title: 'Shader Background',
    slug: 'shader-background',
    section: ExploreSection.components,
    blurb: 'Canvas shader backgrounds (mesh, grain, warp, waves, voronoi…).',
    builder: shaderBackgroundDemo,
  ),
  ExploreEntry(
    title: 'Cylinder Carousel',
    slug: 'cylinder-carousel',
    section: ExploreSection.components,
    blurb:
        'Items line the inside of a cylinder; drag or scroll with springy snap.',
    builder: cylinderCarouselDemo,
  ),
  ExploreEntry(
    title: 'Loader',
    slug: 'loader',
    section: ExploreSection.components,
    blurb: 'Loading indicator with seventeen variants from one size prop.',
    builder: loaderDemo,
  ),
];

/// Blocks available in the gallery.
const List<ExploreEntry> kBlocks = [
  ExploreEntry(
    title: 'Liquid Action Menu',
    slug: 'liquid-action-menu',
    section: ExploreSection.blocks,
    isNew: true,
    blurb: 'Actions bud off a round button like drops of liquid.',
    builder: liquidActionMenuDemo,
  ),
  ExploreEntry(
    title: 'Flight Seat Map',
    slug: 'flight-seat-map',
    section: ExploreSection.blocks,
    isNew: true,
    blurb:
        "A 3D aircraft cabin where each passenger's head pops up over the seat they pick.",
    builder: flightSeatMapDemo,
  ),
  ExploreEntry(
    title: 'Swipe Deck',
    slug: 'swipe-deck',
    section: ExploreSection.blocks,
    isNew: true,
    blurb: 'A stack of cards to like or pass, by swipe, button or key.',
    builder: swipeDeckDemo,
  ),
  ExploreEntry(
    title: 'Infinite Masonry',
    slug: 'infinite-masonry',
    section: ExploreSection.blocks,
    isNew: true,
    blurb: 'Masonry grid that lazily appends tiles as you scroll.',
    builder: infiniteMasonryDemo,
  ),
  ExploreEntry(
    title: 'Notification Stack',
    slug: 'notification-stack',
    section: ExploreSection.blocks,
    isNew: true,
    blurb:
        'Collapsed notification stack that expands with layout-aware motion.',
    builder: notificationStackDemo,
  ),
  ExploreEntry(
    title: 'Project Folder',
    slug: 'project-folder',
    section: ExploreSection.blocks,
    isNew: true,
    blurb:
        'Folder that fans file previews on hover or focus, then morphs into an overlay.',
    builder: projectFolderDemo,
  ),
  ExploreEntry(
    title: 'Card Folder',
    slug: 'card-folder',
    section: ExploreSection.blocks,
    isNew: true,
    blurb: 'Landscape card tucked in a stitched purse pocket.',
    builder: cardFolderDemo,
  ),
  ExploreEntry(
    title: 'Fixtures',
    slug: 'knockout-bracket',
    section: ExploreSection.blocks,
    isNew: true,
    blurb:
        'Tournament fixtures: a paging knockout bracket and a wheel around the champion.',
    builder: knockoutBracketDemo,
  ),
  ExploreEntry(
    title: 'Availability Scheduler',
    slug: 'availability-scheduler',
    section: ExploreSection.blocks,
    isNew: true,
    blurb: 'Weekly availability grid with per-day time ranges.',
    builder: availabilitySchedulerDemo,
  ),
  ExploreEntry(
    title: 'Multi-chain Swap',
    slug: 'swap',
    section: ExploreSection.blocks,
    blurb: 'Token swap card with chain switching and an animated quote.',
    builder: swapDemo,
  ),
  ExploreEntry(
    title: 'Dynamic Island',
    slug: 'dynamic-island',
    section: ExploreSection.blocks,
    blurb: 'iOS-style island that morphs between compact and expanded views.',
    builder: dynamicIslandDemo,
  ),
  ExploreEntry(
    title: 'Command Palette',
    slug: 'command-palette',
    section: ExploreSection.blocks,
    blurb: '⌘K palette with fuzzy search and spring-animated results.',
    builder: commandPaletteDemo,
  ),
  ExploreEntry(
    title: 'Morphing Search',
    slug: 'morphing-search',
    section: ExploreSection.blocks,
    isNew: true,
    blurb:
        'Search field or icon that morphs into results, plus a chip search bar.',
    builder: morphingSearchDemo,
  ),
  ExploreEntry(
    title: 'Morphing Search Chips',
    slug: 'morphing-search-chips',
    section: ExploreSection.blocks,
    isNew: true,
    blurb:
        'Docked chip search bar that springs wider on focus and unfolds recents.',
    builder: morphingSearchChipsDemo,
  ),
  ExploreEntry(
    title: 'Expandable Action Bar',
    slug: 'expandable-action-bar',
    section: ExploreSection.blocks,
    blurb: 'Icon rail whose segments expand to reveal a label on hover.',
    builder: expandableActionBarDemo,
    sourceFile: 'example/lib/demos/action_rails_demo.dart',
  ),
  ExploreEntry(
    title: 'Overflow Actions',
    slug: 'overflow-actions',
    section: ExploreSection.blocks,
    blurb: 'Primary actions with an overflow that fans out from a ⋯ toggle.',
    builder: overflowActionsDemo,
    sourceFile: 'example/lib/demos/action_rails_demo.dart',
  ),
  ExploreEntry(
    title: 'Expandable Tabs',
    slug: 'expandable-tabs',
    section: ExploreSection.blocks,
    blurb: 'Icon tabs where the active tab expands to show its label.',
    builder: expandableTabsDemo,
  ),
  ExploreEntry(
    title: 'Morphing Tabs',
    slug: 'morphing-tabs',
    section: ExploreSection.blocks,
    isNew: true,
    blurb:
        'Reorderable tabs whose selected item grows into a shared content surface.',
    builder: morphingTabsDemo,
  ),
  ExploreEntry(
    title: 'Swipeable List',
    slug: 'swipeable-list',
    section: ExploreSection.blocks,
    blurb: 'List rows with spring-backed swipe-to-reveal actions.',
    builder: swipeableListDemo,
  ),
  ExploreEntry(
    title: 'File Upload',
    slug: 'file-upload',
    section: ExploreSection.blocks,
    blurb: 'Attachment workspace plus a progress queue with retry and removal.',
    builder: fileUploadDemo,
  ),
  ExploreEntry(
    title: 'Prediction Market',
    slug: 'prediction-market',
    section: ExploreSection.blocks,
    blurb: 'Listing cards with odds CTAs and bookmarks, plus a trade ticket.',
    builder: _predictionMarketCombined,
    sourceFile: 'example/lib/demos/prediction_market_demo.dart',
  ),
  ExploreEntry(
    title: 'Card Dealer',
    slug: 'card-dealer',
    section: ExploreSection.blocks,
    isNew: true,
    blurb: 'A card table with a deck, a fanned hand and a discard pile.',
    builder: cardDealerDemo,
    sourceFile: 'example/lib/demos/card_dealer_demo.dart',
  ),
  ExploreEntry(
    title: 'Prediction Market Card',
    slug: 'prediction-market-card',
    section: ExploreSection.blocks,
    isNew: true,
    blurb:
        'Compact listing whose odds pill shows percent at rest and Yes/No on hover.',
    builder: predictionMarketCardDemo,
    sourceFile: 'example/lib/demos/prediction_market_card_demo.dart',
  ),
  ExploreEntry(
    title: 'Wallet Card',
    slug: 'wallet-card',
    section: ExploreSection.blocks,
    isNew: true,
    blurb: 'Wallet card with an account switcher and morphing search.',
    builder: walletCardDemo,
  ),
  ExploreEntry(
    title: 'OTP Input',
    slug: 'otp-input',
    section: ExploreSection.blocks,
    blurb: 'One-time-code field with per-cell focus and a success check.',
    builder: otpInputDemo,
  ),
  ExploreEntry(
    title: 'Sign Up Form',
    slug: 'signup-form',
    section: ExploreSection.blocks,
    isNew: true,
    blurb:
        'Registration form with punish-late errors, a strength meter, and stateful submit.',
    builder: signupFormDemo,
  ),
  ExploreEntry(
    title: 'Bloom Menu',
    slug: 'bloom-menu',
    section: ExploreSection.blocks,
    isNew: true,
    blurb: 'Radial action menu that blooms open from a floating trigger.',
    builder: bloomMenuDemo,
  ),
  ExploreEntry(
    title: 'Feedback Widget',
    slug: 'feedback-widget',
    section: ExploreSection.blocks,
    isNew: true,
    blurb:
        'Feedback popover with sentiment, a required message and a success state.',
    builder: feedbackWidgetDemo,
  ),
  ExploreEntry(
    title: '404 / Not Found',
    slug: 'not-found',
    section: ExploreSection.blocks,
    blurb:
        'Five expressive 404 treatments: glitch, magnetic, spotlight and more.',
    builder: notFoundDemo,
  ),
];

/// AI Agents — source page clusters, then extras (19 entries).
const List<ExploreEntry> kAgents = [
  // Conversation (beui.dev/components/agents clusters).
  ExploreEntry(
    title: 'Prompt Input',
    slug: 'prompt-input',
    section: ExploreSection.agents,
    isNew: true,
    blurb:
        'Auto-growing composer with attachment chips, a keyboarded model picker and send/stop.',
    builder: promptInputDemo,
  ),
  ExploreEntry(
    title: 'Message',
    slug: 'message',
    section: ExploreSection.agents,
    isNew: true,
    blurb: 'Primitives for rows, grouped bubbles, avatars and live markers.',
    builder: messageDemo,
  ),
  ExploreEntry(
    title: 'Message Bubble',
    slug: 'message-bubble',
    section: ExploreSection.agents,
    isNew: true,
    blurb: 'Conversational surface with tones, alignment and grouped messages.',
    builder: messageBubbleDemo,
  ),
  ExploreEntry(
    title: 'Message Scroller',
    slug: 'message-scroller',
    section: ExploreSection.agents,
    isNew: true,
    blurb:
        'Conversation viewport that follows the live edge and jumps back with an unread count.',
    builder: messageScrollerDemo,
  ),
  // Response and evidence.
  ExploreEntry(
    title: 'Streaming Response',
    slug: 'streaming-response',
    section: ExploreSection.agents,
    isNew: true,
    blurb:
        'Response surface with a visible failed state and a stopped/continue path.',
    builder: streamingResponseDemo,
  ),
  ExploreEntry(
    title: 'Image Generation',
    slug: 'image-generation',
    section: ExploreSection.agents,
    isNew: true,
    blurb:
        'Generated-image surface with determinate progress, cancel and no layout shift.',
    builder: imageGenerationDemo,
  ),
  ExploreEntry(
    title: 'Citations',
    slug: 'citations',
    section: ExploreSection.agents,
    isNew: true,
    blurb: 'Inline markers paired with a collapsible reference collection.',
    builder: citationsDemo,
  ),
  // Progress and planning.
  ExploreEntry(
    title: 'Loading States',
    slug: 'loading-states',
    section: ExploreSection.agents,
    isNew: true,
    blurb: 'Shimmering reasoning text, progress and cycling phrases.',
    builder: loadingStatesDemo,
  ),
  ExploreEntry(
    title: 'Todo List',
    slug: 'todo-list',
    section: ExploreSection.agents,
    isNew: true,
    blurb: 'Collapsible task plan with morphing status marks and a count.',
    builder: todoListDemo,
  ),
  ExploreEntry(
    title: 'Agent Activity',
    slug: 'agent-activity',
    section: ExploreSection.agents,
    isNew: true,
    blurb:
        'A single stream for reasoning, searches, tool calls — including failed and cancelled runs.',
    builder: agentActivityDemo,
  ),
  // Tool and code.
  ExploreEntry(
    title: 'Tool Result',
    slug: 'tool-result',
    section: ExploreSection.agents,
    isNew: true,
    blurb: 'Execution disclosure for terminal output that collapses when done.',
    builder: toolResultDemo,
  ),
  ExploreEntry(
    title: 'Code Block',
    slug: 'code-block',
    section: ExploreSection.agents,
    isNew: true,
    blurb: 'Syntax-highlighted code with stable streaming and line numbers.',
    builder: codeBlockDemo,
  ),
  ExploreEntry(
    title: 'File Diff',
    slug: 'file-diff',
    section: ExploreSection.agents,
    isNew: true,
    blurb:
        'Change disclosure with wrap or scroll, hunk-gap markers and live counts.',
    builder: fileDiffDemo,
  ),
  // Human-in-the-loop.
  ExploreEntry(
    title: 'Tool Approval',
    slug: 'tool-approval',
    section: ExploreSection.agents,
    isNew: true,
    blurb:
        'Permission card: allow once, remember access, or deny — with a destructive tier.',
    builder: toolApprovalDemo,
  ),
  ExploreEntry(
    title: 'Approval Card',
    slug: 'approval-card',
    section: ExploreSection.agents,
    isNew: true,
    blurb:
        'Decision surface for approvals and single or multi-choice questions.',
    builder: approvalCardDemo,
  ),
  // Extras (AI Sidebar, Chat App, Voice Orb, Agent Theme).
  ExploreEntry(
    title: 'AI Sidebar',
    slug: 'ai-sidebar',
    section: ExploreSection.agents,
    isNew: true,
    blurb: 'Collapsible AI workspace sidebar with keyboard navigation.',
    builder: aiSidebarDemo,
  ),
  ExploreEntry(
    title: 'Chat App',
    slug: 'chat-app',
    section: ExploreSection.agents,
    isNew: true,
    blurb:
        'Complete agent workspace composing the conversation surfaces, with a responsive sidebar.',
    builder: chatAppDemo,
  ),
  ExploreEntry(
    title: 'Voice Orb',
    slug: 'voice-orb',
    section: ExploreSection.agents,
    isNew: true,
    blurb:
        'Breathing liquid voice visualization with custom pigments and a voice-reactive silhouette.',
    builder: voiceOrbDemo,
  ),
  ExploreEntry(
    title: 'Voice Note',
    slug: 'voice-note',
    section: ExploreSection.agents,
    isNew: true,
    blurb: 'A mic button that opens into a recording bar with a live waveform.',
    builder: voiceNoteDemo,
  ),
  ExploreEntry(
    title: 'Context Meter',
    slug: 'context-meter',
    section: ExploreSection.agents,
    isNew: true,
    blurb:
        "A pill with a ring that shows how full an AI chat's context window is, and opens into a breakdown.",
    builder: contextMeterDemo,
  ),
  ExploreEntry(
    title: 'Agent Theme',
    slug: 'agent-theme',
    section: ExploreSection.agents,
    isNew: true,
    blurb: 'Install BeuiAgentTheme once and restyle the real agent widgets.',
    builder: agentThemeDemo,
  ),
];

Widget _minesDemo(BuildContext context) => const MinesDemo();

Widget _plinkoDemo(BuildContext context) => const PlinkoDemo();

/// Casino games, in https://beui.dev/casino order.
const List<ExploreEntry> kCasino = [
  ExploreEntry(
    title: 'Crash',
    slug: 'crash',
    section: ExploreSection.casino,
    isNew: true,
    blurb:
        'A crash game in three designs: a paper plane, a balloon and a tower. Cash out before it ends.',
    builder: _crashCombined,
    sourceFile: 'example/lib/demos/casino/crash_demo.dart',
  ),
  ExploreEntry(
    title: 'Slide',
    slug: 'slide-game',
    section: ExploreSection.casino,
    isNew: true,
    blurb:
        'A reel of multiplier cards races past, slows and clicks into place. Reach the target to win.',
    builder: slideDemo,
    sourceFile: 'example/lib/demos/casino/slide_demo.dart',
  ),
  ExploreEntry(
    title: 'Mines',
    slug: 'mines',
    section: ExploreSection.casino,
    isNew: true,
    blurb: 'Mines board with source-matched payout readouts and cash-out flow.',
    builder: _minesDemo,
    sourceFile: 'example/lib/demos/mines_demo.dart',
  ),
  ExploreEntry(
    title: 'Plinko',
    slug: 'plinko',
    section: ExploreSection.casino,
    isNew: true,
    blurb:
        'Responsive Plinko board with animated balls, peg flashes and payouts.',
    builder: _plinkoDemo,
    sourceFile: 'example/lib/demos/plinko_demo.dart',
  ),
];

/// All entries across every section, in display order.
final List<ExploreEntry> kAllEntries = [
  ...kComponents,
  ...kAgents,
  ...kBlocks,
  ...kCharts,
  ...kCasino,
  ...kMicroInteractions,
  ...kSounds,
];

/// The entries for [section].
List<ExploreEntry> entriesFor(ExploreSection section) => switch (section) {
  ExploreSection.components => kComponents,
  ExploreSection.agents => kAgents,
  ExploreSection.blocks => kBlocks,
  ExploreSection.charts => kCharts,
  ExploreSection.casino => kCasino,
  ExploreSection.microInteractions => kMicroInteractions,
  ExploreSection.sounds => kSounds,
};
