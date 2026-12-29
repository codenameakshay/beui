<div align="center">

# beUI

**Motion components for Flutter** — a one-to-one port of [beUI](https://beui.dev) (`starc007/ui-components`).

Spring-physics UI primitives, composed blocks, AI-agent surfaces and animated charts, built on the [`motor`](https://pub.dev/packages/motor) motion engine so the original's *exact* spring feel carries over — not just its look.

[![Live gallery](https://img.shields.io/badge/demo-live%20gallery-14b8a6?style=flat-square)](https://codenameakshay.github.io/beui/)
[![Flutter](https://img.shields.io/badge/Flutter-%3E%3D3.44.2-02569B?style=flat-square&logo=flutter)](https://flutter.dev)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue.svg?style=flat-square)](LICENSE)

<br/>

<img src="https://raw.githubusercontent.com/codenameakshay/beui/main/.github/screenshots/01-components-dark.png" alt="beUI component explorer" width="880" />

</div>

---

## What this is

beUI is a Flutter widget library that ports the [beUI](https://beui.dev) React motion library. Version **4.1.0** covers four families — expressive **[Components](https://beui.dev/components/motion)** (motion primitives with composable APIs), product-ready **[Blocks](https://beui.dev/components/blocks)**, **[AI Agents](https://beui.dev/components/agents)** (conversational and agent-reasoning surfaces), and **[Charts](https://beui.dev/charts)** (animated data visualizations).

The port's defining goal is **motion fidelity**. Framer Motion springs are parameterized by `stiffness`, `damping`, and `mass` — the exact same physical parameters as Flutter's `SpringDescription` — so the source's spring tokens carry over unchanged (trajectories validated within tolerance, not pixel-matched to Framer). Components don't approximate the feel with `Curves.elasticOut`; they use the real physics through [`motor`](https://pub.dev/packages/motor).

- 🎬 **Spring-accurate motion** — eight spring tokens + three easings ported verbatim from the source, including snap and scroll springs for reduced motion and scroll-linked effects.
- 🎨 **Themeable** — `BeuiColors` for palette, `BeuiAgentTheme` for AI-agent typography/shape/layout/icons, and `ThemeData.fontFamily` for the typeface.
- ♿ **Reduced-motion aware** — one resolver drops *movement* while keeping opacity/color feedback (not a blanket duration-zeroing).
- 🧩 **Native APIs** — controlled/uncontrolled `value` + `onChanged` pairs, framework-native `IconData`/`Widget` icon props, variants as Dart enums.
- 🪟 **One overlay foundation** — every floating surface (tooltip, drawer, sheet, modal, command palette) builds on a shared `BeuiOverlay`.

> **Status:** 4.1.0. This release brings beUI level with beui.dev again: four new widgets and fixes to existing ones. It requires Flutter 3.44.2 or later. Coming from 3.x, some defaults changed, so read the [changelog](CHANGELOG.md) before you upgrade.

## See every widget

Each preview is a real recording of the widget. **Click one to use it live**: it opens that widget in the [web gallery](https://codenameakshay.github.io/beui/), with nothing to install.

<!-- gallery:start -->
<!-- Written by `dart tool/previews.dart readme`. Do not edit. -->

<details open>
<summary><b>Components</b> (65): Motion primitives with composable APIs.</summary>
<br/>
<table>
<tr>
<td width="33%"><a href="https://codenameakshay.github.io/beui/?slug=arc-dock"><img src="https://raw.githubusercontent.com/codenameakshay/beui/previews/v4.1.0/arc-dock.gif" alt="Arc Dock" width="270" loading="lazy" /><br/><sub><b>Arc Dock</b></sub></a></td>
<td width="33%"><a href="https://codenameakshay.github.io/beui/?slug=volvelle"><img src="https://raw.githubusercontent.com/codenameakshay/beui/previews/v4.1.0/volvelle.gif" alt="Volvelle" width="270" loading="lazy" /><br/><sub><b>Volvelle</b></sub></a></td>
<td width="33%"><a href="https://codenameakshay.github.io/beui/?slug=bookshelf"><img src="https://raw.githubusercontent.com/codenameakshay/beui/previews/v4.1.0/bookshelf.gif" alt="Bookshelf" width="270" loading="lazy" /><br/><sub><b>Bookshelf</b></sub></a></td>
</tr>
<tr>
<td width="33%"><a href="https://codenameakshay.github.io/beui/?slug=wave-reveal"><img src="https://raw.githubusercontent.com/codenameakshay/beui/previews/v4.1.0/wave-reveal.gif" alt="Wave Reveal" width="270" loading="lazy" /><br/><sub><b>Wave Reveal</b></sub></a></td>
<td width="33%"><a href="https://codenameakshay.github.io/beui/?slug=before-after-slider"><img src="https://raw.githubusercontent.com/codenameakshay/beui/previews/v4.1.0/before-after-slider.gif" alt="Before After Slider" width="270" loading="lazy" /><br/><sub><b>Before After Slider</b></sub></a></td>
<td width="33%"><a href="https://codenameakshay.github.io/beui/?slug=qr-code"><img src="https://raw.githubusercontent.com/codenameakshay/beui/previews/v4.1.0/qr-code.gif" alt="QR Code" width="270" loading="lazy" /><br/><sub><b>QR Code</b></sub></a></td>
</tr>
<tr>
<td width="33%"><a href="https://codenameakshay.github.io/beui/?slug=split-flap"><img src="https://raw.githubusercontent.com/codenameakshay/beui/previews/v4.1.0/split-flap.gif" alt="Split-Flap" width="270" loading="lazy" /><br/><sub><b>Split-Flap</b></sub></a></td>
<td width="33%"><a href="https://codenameakshay.github.io/beui/?slug=particle-morph"><img src="https://raw.githubusercontent.com/codenameakshay/beui/previews/v4.1.0/particle-morph.gif" alt="Particle Morph" width="270" loading="lazy" /><br/><sub><b>Particle Morph</b></sub></a></td>
<td width="33%"><a href="https://codenameakshay.github.io/beui/?slug=dropdown-menu"><img src="https://raw.githubusercontent.com/codenameakshay/beui/previews/v4.1.0/dropdown-menu.gif" alt="Dropdown Menu" width="270" loading="lazy" /><br/><sub><b>Dropdown Menu</b></sub></a></td>
</tr>
<tr>
<td width="33%"><a href="https://codenameakshay.github.io/beui/?slug=timeline"><img src="https://raw.githubusercontent.com/codenameakshay/beui/previews/v4.1.0/timeline.gif" alt="Timeline" width="270" loading="lazy" /><br/><sub><b>Timeline</b></sub></a></td>
<td width="33%"><a href="https://codenameakshay.github.io/beui/?slug=alert"><img src="https://raw.githubusercontent.com/codenameakshay/beui/previews/v4.1.0/alert.gif" alt="Animated Alert" width="270" loading="lazy" /><br/><sub><b>Animated Alert</b></sub></a></td>
<td width="33%"><a href="https://codenameakshay.github.io/beui/?slug=collapsible"><img src="https://raw.githubusercontent.com/codenameakshay/beui/previews/v4.1.0/collapsible.gif" alt="Animated Collapsible" width="270" loading="lazy" /><br/><sub><b>Animated Collapsible</b></sub></a></td>
</tr>
<tr>
<td width="33%"><a href="https://codenameakshay.github.io/beui/?slug=aspect-ratio"><img src="https://raw.githubusercontent.com/codenameakshay/beui/previews/v4.1.0/aspect-ratio.gif" alt="Aspect Ratio" width="270" loading="lazy" /><br/><sub><b>Aspect Ratio</b></sub></a></td>
<td width="33%"><a href="https://codenameakshay.github.io/beui/?slug=arc-picker"><img src="https://raw.githubusercontent.com/codenameakshay/beui/previews/v4.1.0/arc-picker.gif" alt="Arc Picker" width="270" loading="lazy" /><br/><sub><b>Arc Picker</b></sub></a></td>
<td width="33%"><a href="https://codenameakshay.github.io/beui/?slug=sortable-stack"><img src="https://raw.githubusercontent.com/codenameakshay/beui/previews/v4.1.0/sortable-stack.gif" alt="Sortable List" width="270" loading="lazy" /><br/><sub><b>Sortable List</b></sub></a></td>
</tr>
<tr>
<td width="33%"><a href="https://codenameakshay.github.io/beui/?slug=image-viewer"><img src="https://raw.githubusercontent.com/codenameakshay/beui/previews/v4.1.0/image-viewer.gif" alt="Image Viewer" width="270" loading="lazy" /><br/><sub><b>Image Viewer</b></sub></a></td>
<td width="33%"><a href="https://codenameakshay.github.io/beui/?slug=date-range-picker"><img src="https://raw.githubusercontent.com/codenameakshay/beui/previews/v4.1.0/date-range-picker.gif" alt="Date Range Picker" width="270" loading="lazy" /><br/><sub><b>Date Range Picker</b></sub></a></td>
<td width="33%"><a href="https://codenameakshay.github.io/beui/?slug=card"><img src="https://raw.githubusercontent.com/codenameakshay/beui/previews/v4.1.0/card.gif" alt="Card" width="270" loading="lazy" /><br/><sub><b>Card</b></sub></a></td>
</tr>
<tr>
<td width="33%"><a href="https://codenameakshay.github.io/beui/?slug=color-picker"><img src="https://raw.githubusercontent.com/codenameakshay/beui/previews/v4.1.0/color-picker.gif" alt="Color Picker" width="270" loading="lazy" /><br/><sub><b>Color Picker</b></sub></a></td>
<td width="33%"><a href="https://codenameakshay.github.io/beui/?slug=color-selector"><img src="https://raw.githubusercontent.com/codenameakshay/beui/previews/v4.1.0/color-selector.gif" alt="Animated Color Selector" width="270" loading="lazy" /><br/><sub><b>Animated Color Selector</b></sub></a></td>
<td width="33%"><a href="https://codenameakshay.github.io/beui/?slug=pagination"><img src="https://raw.githubusercontent.com/codenameakshay/beui/previews/v4.1.0/pagination.gif" alt="Animated Pagination" width="270" loading="lazy" /><br/><sub><b>Animated Pagination</b></sub></a></td>
</tr>
<tr>
<td width="33%"><a href="https://codenameakshay.github.io/beui/?slug=avatar-group"><img src="https://raw.githubusercontent.com/codenameakshay/beui/previews/v4.1.0/avatar-group.gif" alt="Animated Avatar Group" width="270" loading="lazy" /><br/><sub><b>Animated Avatar Group</b></sub></a></td>
<td width="33%"><a href="https://codenameakshay.github.io/beui/?slug=breadcrumb"><img src="https://raw.githubusercontent.com/codenameakshay/beui/previews/v4.1.0/breadcrumb.gif" alt="Animated Breadcrumb" width="270" loading="lazy" /><br/><sub><b>Animated Breadcrumb</b></sub></a></td>
<td width="33%"><a href="https://codenameakshay.github.io/beui/?slug=tilt-card"><img src="https://raw.githubusercontent.com/codenameakshay/beui/previews/v4.1.0/tilt-card.gif" alt="Tilt Card" width="270" loading="lazy" /><br/><sub><b>Tilt Card</b></sub></a></td>
</tr>
<tr>
<td width="33%"><a href="https://codenameakshay.github.io/beui/?slug=button"><img src="https://raw.githubusercontent.com/codenameakshay/beui/previews/v4.1.0/button.gif" alt="Button" width="270" loading="lazy" /><br/><sub><b>Button</b></sub></a></td>
<td width="33%"><a href="https://codenameakshay.github.io/beui/?slug=expanding-arrow-button"><img src="https://raw.githubusercontent.com/codenameakshay/beui/previews/v4.1.0/expanding-arrow-button.gif" alt="Animated CTA Buttons" width="270" loading="lazy" /><br/><sub><b>Animated CTA Buttons</b></sub></a></td>
<td width="33%"><a href="https://codenameakshay.github.io/beui/?slug=expandable-control"><img src="https://raw.githubusercontent.com/codenameakshay/beui/previews/v4.1.0/expandable-control.gif" alt="Expandable Control" width="270" loading="lazy" /><br/><sub><b>Expandable Control</b></sub></a></td>
</tr>
<tr>
<td width="33%"><a href="https://codenameakshay.github.io/beui/?slug=adaptive-stepper"><img src="https://raw.githubusercontent.com/codenameakshay/beui/previews/v4.1.0/adaptive-stepper.gif" alt="Adaptive Stepper" width="270" loading="lazy" /><br/><sub><b>Adaptive Stepper</b></sub></a></td>
<td width="33%"><a href="https://codenameakshay.github.io/beui/?slug=marquee"><img src="https://raw.githubusercontent.com/codenameakshay/beui/previews/v4.1.0/marquee.gif" alt="Marquee" width="270" loading="lazy" /><br/><sub><b>Marquee</b></sub></a></td>
<td width="33%"><a href="https://codenameakshay.github.io/beui/?slug=tabs"><img src="https://raw.githubusercontent.com/codenameakshay/beui/previews/v4.1.0/tabs.gif" alt="Tabs" width="270" loading="lazy" /><br/><sub><b>Tabs</b></sub></a></td>
</tr>
<tr>
<td width="33%"><a href="https://codenameakshay.github.io/beui/?slug=switch"><img src="https://raw.githubusercontent.com/codenameakshay/beui/previews/v4.1.0/switch.gif" alt="Switch" width="270" loading="lazy" /><br/><sub><b>Switch</b></sub></a></td>
<td width="33%"><a href="https://codenameakshay.github.io/beui/?slug=input"><img src="https://raw.githubusercontent.com/codenameakshay/beui/previews/v4.1.0/input.gif" alt="Input" width="270" loading="lazy" /><br/><sub><b>Input</b></sub></a></td>
<td width="33%"><a href="https://codenameakshay.github.io/beui/?slug=select"><img src="https://raw.githubusercontent.com/codenameakshay/beui/previews/v4.1.0/select.gif" alt="Select" width="270" loading="lazy" /><br/><sub><b>Select</b></sub></a></td>
</tr>
<tr>
<td width="33%"><a href="https://codenameakshay.github.io/beui/?slug=combobox"><img src="https://raw.githubusercontent.com/codenameakshay/beui/previews/v4.1.0/combobox.gif" alt="Combobox" width="270" loading="lazy" /><br/><sub><b>Combobox</b></sub></a></td>
<td width="33%"><a href="https://codenameakshay.github.io/beui/?slug=multi-select"><img src="https://raw.githubusercontent.com/codenameakshay/beui/previews/v4.1.0/multi-select.gif" alt="Multi Select" width="270" loading="lazy" /><br/><sub><b>Multi Select</b></sub></a></td>
<td width="33%"><a href="https://codenameakshay.github.io/beui/?slug=checkbox"><img src="https://raw.githubusercontent.com/codenameakshay/beui/previews/v4.1.0/checkbox.gif" alt="Checkbox" width="270" loading="lazy" /><br/><sub><b>Checkbox</b></sub></a></td>
</tr>
<tr>
<td width="33%"><a href="https://codenameakshay.github.io/beui/?slug=radio"><img src="https://raw.githubusercontent.com/codenameakshay/beui/previews/v4.1.0/radio.gif" alt="Radio Group" width="270" loading="lazy" /><br/><sub><b>Radio Group</b></sub></a></td>
<td width="33%"><a href="https://codenameakshay.github.io/beui/?slug=bottom-sheet"><img src="https://raw.githubusercontent.com/codenameakshay/beui/previews/v4.1.0/bottom-sheet.gif" alt="Bottom Sheet" width="270" loading="lazy" /><br/><sub><b>Bottom Sheet</b></sub></a></td>
<td width="33%"><a href="https://codenameakshay.github.io/beui/?slug=pull-to-refresh"><img src="https://raw.githubusercontent.com/codenameakshay/beui/previews/v4.1.0/pull-to-refresh.gif" alt="Pull to Refresh" width="270" loading="lazy" /><br/><sub><b>Pull to Refresh</b></sub></a></td>
</tr>
<tr>
<td width="33%"><a href="https://codenameakshay.github.io/beui/?slug=shared-layout-bg"><img src="https://raw.githubusercontent.com/codenameakshay/beui/previews/v4.1.0/shared-layout-bg.gif" alt="Shared Layout Background" width="270" loading="lazy" /><br/><sub><b>Shared Layout Background</b></sub></a></td>
<td width="33%"><a href="https://codenameakshay.github.io/beui/?slug=bounce-sidebar"><img src="https://raw.githubusercontent.com/codenameakshay/beui/previews/v4.1.0/bounce-sidebar.gif" alt="Bounce Sidebar" width="270" loading="lazy" /><br/><sub><b>Bounce Sidebar</b></sub></a></td>
<td width="33%"><a href="https://codenameakshay.github.io/beui/?slug=animated-sidebar"><img src="https://raw.githubusercontent.com/codenameakshay/beui/previews/v4.1.0/animated-sidebar.gif" alt="Animated Sidebar" width="270" loading="lazy" /><br/><sub><b>Animated Sidebar</b></sub></a></td>
</tr>
<tr>
<td width="33%"><a href="https://codenameakshay.github.io/beui/?slug=file-tree"><img src="https://raw.githubusercontent.com/codenameakshay/beui/previews/v4.1.0/file-tree.gif" alt="File Tree" width="270" loading="lazy" /><br/><sub><b>File Tree</b></sub></a></td>
<td width="33%"><a href="https://codenameakshay.github.io/beui/?slug=preview-rail"><img src="https://raw.githubusercontent.com/codenameakshay/beui/previews/v4.1.0/preview-rail.gif" alt="Preview Rail" width="270" loading="lazy" /><br/><sub><b>Preview Rail</b></sub></a></td>
<td width="33%"><a href="https://codenameakshay.github.io/beui/?slug=dock"><img src="https://raw.githubusercontent.com/codenameakshay/beui/previews/v4.1.0/dock.gif" alt="Dock" width="270" loading="lazy" /><br/><sub><b>Dock</b></sub></a></td>
</tr>
<tr>
<td width="33%"><a href="https://codenameakshay.github.io/beui/?slug=tooltip"><img src="https://raw.githubusercontent.com/codenameakshay/beui/previews/v4.1.0/tooltip.gif" alt="Tooltip" width="270" loading="lazy" /><br/><sub><b>Tooltip</b></sub></a></td>
<td width="33%"><a href="https://codenameakshay.github.io/beui/?slug=context-menu"><img src="https://raw.githubusercontent.com/codenameakshay/beui/previews/v4.1.0/context-menu.gif" alt="Context Menu" width="270" loading="lazy" /><br/><sub><b>Context Menu</b></sub></a></td>
<td width="33%"><a href="https://codenameakshay.github.io/beui/?slug=popover"><img src="https://raw.githubusercontent.com/codenameakshay/beui/previews/v4.1.0/popover.gif" alt="Popover" width="270" loading="lazy" /><br/><sub><b>Popover</b></sub></a></td>
</tr>
<tr>
<td width="33%"><a href="https://codenameakshay.github.io/beui/?slug=morphing-modal"><img src="https://raw.githubusercontent.com/codenameakshay/beui/previews/v4.1.0/morphing-modal.gif" alt="Morphing Modal" width="270" loading="lazy" /><br/><sub><b>Morphing Modal</b></sub></a></td>
<td width="33%"><a href="https://codenameakshay.github.io/beui/?slug=center-morph-modal"><img src="https://raw.githubusercontent.com/codenameakshay/beui/previews/v4.1.0/center-morph-modal.gif" alt="Center Morph Modal" width="270" loading="lazy" /><br/><sub><b>Center Morph Modal</b></sub></a></td>
<td width="33%"><a href="https://codenameakshay.github.io/beui/?slug=text-animation"><img src="https://raw.githubusercontent.com/codenameakshay/beui/previews/v4.1.0/text-animation.gif" alt="Text Animation" width="270" loading="lazy" /><br/><sub><b>Text Animation</b></sub></a></td>
</tr>
<tr>
<td width="33%"><a href="https://codenameakshay.github.io/beui/?slug=number"><img src="https://raw.githubusercontent.com/codenameakshay/beui/previews/v4.1.0/number.gif" alt="Number Animation" width="270" loading="lazy" /><br/><sub><b>Number Animation</b></sub></a></td>
<td width="33%"><a href="https://codenameakshay.github.io/beui/?slug=animated-badge"><img src="https://raw.githubusercontent.com/codenameakshay/beui/previews/v4.1.0/animated-badge.gif" alt="Animated Badge" width="270" loading="lazy" /><br/><sub><b>Animated Badge</b></sub></a></td>
<td width="33%"><a href="https://codenameakshay.github.io/beui/?slug=action-swap"><img src="https://raw.githubusercontent.com/codenameakshay/beui/previews/v4.1.0/action-swap.gif" alt="Action Swap" width="270" loading="lazy" /><br/><sub><b>Action Swap</b></sub></a></td>
</tr>
<tr>
<td width="33%"><a href="https://codenameakshay.github.io/beui/?slug=animated-toast-stack"><img src="https://raw.githubusercontent.com/codenameakshay/beui/previews/v4.1.0/animated-toast-stack.gif" alt="Animated Toast Stack" width="270" loading="lazy" /><br/><sub><b>Animated Toast Stack</b></sub></a></td>
<td width="33%"><a href="https://codenameakshay.github.io/beui/?slug=theme-toggle"><img src="https://raw.githubusercontent.com/codenameakshay/beui/previews/v4.1.0/theme-toggle.gif" alt="Theme Toggle" width="270" loading="lazy" /><br/><sub><b>Theme Toggle</b></sub></a></td>
<td width="33%"><a href="https://codenameakshay.github.io/beui/?slug=bouncy-accordion"><img src="https://raw.githubusercontent.com/codenameakshay/beui/previews/v4.1.0/bouncy-accordion.gif" alt="Bouncy Accordion" width="270" loading="lazy" /><br/><sub><b>Bouncy Accordion</b></sub></a></td>
</tr>
<tr>
<td width="33%"><a href="https://codenameakshay.github.io/beui/?slug=drawer"><img src="https://raw.githubusercontent.com/codenameakshay/beui/previews/v4.1.0/drawer.gif" alt="Drawer" width="270" loading="lazy" /><br/><sub><b>Drawer</b></sub></a></td>
<td width="33%"><a href="https://codenameakshay.github.io/beui/?slug=scroll-animation"><img src="https://raw.githubusercontent.com/codenameakshay/beui/previews/v4.1.0/scroll-animation.gif" alt="Scroll Animation" width="270" loading="lazy" /><br/><sub><b>Scroll Animation</b></sub></a></td>
<td width="33%"><a href="https://codenameakshay.github.io/beui/?slug=range-slider"><img src="https://raw.githubusercontent.com/codenameakshay/beui/previews/v4.1.0/range-slider.gif" alt="Range Slider" width="270" loading="lazy" /><br/><sub><b>Range Slider</b></sub></a></td>
</tr>
<tr>
<td width="33%"><a href="https://codenameakshay.github.io/beui/?slug=wheel-picker"><img src="https://raw.githubusercontent.com/codenameakshay/beui/previews/v4.1.0/wheel-picker.gif" alt="Wheel Picker" width="270" loading="lazy" /><br/><sub><b>Wheel Picker</b></sub></a></td>
<td width="33%"><a href="https://codenameakshay.github.io/beui/?slug=table"><img src="https://raw.githubusercontent.com/codenameakshay/beui/previews/v4.1.0/table.gif" alt="Table" width="270" loading="lazy" /><br/><sub><b>Table</b></sub></a></td>
<td width="33%"><a href="https://codenameakshay.github.io/beui/?slug=shader-background"><img src="https://raw.githubusercontent.com/codenameakshay/beui/previews/v4.1.0/shader-background.gif" alt="Shader Background" width="270" loading="lazy" /><br/><sub><b>Shader Background</b></sub></a></td>
</tr>
<tr>
<td width="33%"><a href="https://codenameakshay.github.io/beui/?slug=cylinder-carousel"><img src="https://raw.githubusercontent.com/codenameakshay/beui/previews/v4.1.0/cylinder-carousel.gif" alt="Cylinder Carousel" width="270" loading="lazy" /><br/><sub><b>Cylinder Carousel</b></sub></a></td>
<td width="33%"><a href="https://codenameakshay.github.io/beui/?slug=loader"><img src="https://raw.githubusercontent.com/codenameakshay/beui/previews/v4.1.0/loader.gif" alt="Loader" width="270" loading="lazy" /><br/><sub><b>Loader</b></sub></a></td>
</tr>
</table>
</details>

<details>
<summary><b>AI Agents</b> (21): Conversational and agent-reasoning interfaces.</summary>
<br/>
<table>
<tr>
<td width="33%"><a href="https://codenameakshay.github.io/beui/?slug=prompt-input"><img src="https://raw.githubusercontent.com/codenameakshay/beui/previews/v4.1.0/prompt-input.gif" alt="Prompt Input" width="270" loading="lazy" /><br/><sub><b>Prompt Input</b></sub></a></td>
<td width="33%"><a href="https://codenameakshay.github.io/beui/?slug=message"><img src="https://raw.githubusercontent.com/codenameakshay/beui/previews/v4.1.0/message.gif" alt="Message" width="270" loading="lazy" /><br/><sub><b>Message</b></sub></a></td>
<td width="33%"><a href="https://codenameakshay.github.io/beui/?slug=message-bubble"><img src="https://raw.githubusercontent.com/codenameakshay/beui/previews/v4.1.0/message-bubble.gif" alt="Message Bubble" width="270" loading="lazy" /><br/><sub><b>Message Bubble</b></sub></a></td>
</tr>
<tr>
<td width="33%"><a href="https://codenameakshay.github.io/beui/?slug=message-scroller"><img src="https://raw.githubusercontent.com/codenameakshay/beui/previews/v4.1.0/message-scroller.gif" alt="Message Scroller" width="270" loading="lazy" /><br/><sub><b>Message Scroller</b></sub></a></td>
<td width="33%"><a href="https://codenameakshay.github.io/beui/?slug=streaming-response"><img src="https://raw.githubusercontent.com/codenameakshay/beui/previews/v4.1.0/streaming-response.gif" alt="Streaming Response" width="270" loading="lazy" /><br/><sub><b>Streaming Response</b></sub></a></td>
<td width="33%"><a href="https://codenameakshay.github.io/beui/?slug=image-generation"><img src="https://raw.githubusercontent.com/codenameakshay/beui/previews/v4.1.0/image-generation.gif" alt="Image Generation" width="270" loading="lazy" /><br/><sub><b>Image Generation</b></sub></a></td>
</tr>
<tr>
<td width="33%"><a href="https://codenameakshay.github.io/beui/?slug=citations"><img src="https://raw.githubusercontent.com/codenameakshay/beui/previews/v4.1.0/citations.gif" alt="Citations" width="270" loading="lazy" /><br/><sub><b>Citations</b></sub></a></td>
<td width="33%"><a href="https://codenameakshay.github.io/beui/?slug=loading-states"><img src="https://raw.githubusercontent.com/codenameakshay/beui/previews/v4.1.0/loading-states.gif" alt="Loading States" width="270" loading="lazy" /><br/><sub><b>Loading States</b></sub></a></td>
<td width="33%"><a href="https://codenameakshay.github.io/beui/?slug=todo-list"><img src="https://raw.githubusercontent.com/codenameakshay/beui/previews/v4.1.0/todo-list.gif" alt="Todo List" width="270" loading="lazy" /><br/><sub><b>Todo List</b></sub></a></td>
</tr>
<tr>
<td width="33%"><a href="https://codenameakshay.github.io/beui/?slug=agent-activity"><img src="https://raw.githubusercontent.com/codenameakshay/beui/previews/v4.1.0/agent-activity.gif" alt="Agent Activity" width="270" loading="lazy" /><br/><sub><b>Agent Activity</b></sub></a></td>
<td width="33%"><a href="https://codenameakshay.github.io/beui/?slug=tool-result"><img src="https://raw.githubusercontent.com/codenameakshay/beui/previews/v4.1.0/tool-result.gif" alt="Tool Result" width="270" loading="lazy" /><br/><sub><b>Tool Result</b></sub></a></td>
<td width="33%"><a href="https://codenameakshay.github.io/beui/?slug=code-block"><img src="https://raw.githubusercontent.com/codenameakshay/beui/previews/v4.1.0/code-block.gif" alt="Code Block" width="270" loading="lazy" /><br/><sub><b>Code Block</b></sub></a></td>
</tr>
<tr>
<td width="33%"><a href="https://codenameakshay.github.io/beui/?slug=file-diff"><img src="https://raw.githubusercontent.com/codenameakshay/beui/previews/v4.1.0/file-diff.gif" alt="File Diff" width="270" loading="lazy" /><br/><sub><b>File Diff</b></sub></a></td>
<td width="33%"><a href="https://codenameakshay.github.io/beui/?slug=tool-approval"><img src="https://raw.githubusercontent.com/codenameakshay/beui/previews/v4.1.0/tool-approval.gif" alt="Tool Approval" width="270" loading="lazy" /><br/><sub><b>Tool Approval</b></sub></a></td>
<td width="33%"><a href="https://codenameakshay.github.io/beui/?slug=approval-card"><img src="https://raw.githubusercontent.com/codenameakshay/beui/previews/v4.1.0/approval-card.gif" alt="Approval Card" width="270" loading="lazy" /><br/><sub><b>Approval Card</b></sub></a></td>
</tr>
<tr>
<td width="33%"><a href="https://codenameakshay.github.io/beui/?slug=ai-sidebar"><img src="https://raw.githubusercontent.com/codenameakshay/beui/previews/v4.1.0/ai-sidebar.gif" alt="AI Sidebar" width="270" loading="lazy" /><br/><sub><b>AI Sidebar</b></sub></a></td>
<td width="33%"><a href="https://codenameakshay.github.io/beui/?slug=chat-app"><img src="https://raw.githubusercontent.com/codenameakshay/beui/previews/v4.1.0/chat-app.gif" alt="Chat App" width="270" loading="lazy" /><br/><sub><b>Chat App</b></sub></a></td>
<td width="33%"><a href="https://codenameakshay.github.io/beui/?slug=voice-orb"><img src="https://raw.githubusercontent.com/codenameakshay/beui/previews/v4.1.0/voice-orb.gif" alt="Voice Orb" width="270" loading="lazy" /><br/><sub><b>Voice Orb</b></sub></a></td>
</tr>
<tr>
<td width="33%"><a href="https://codenameakshay.github.io/beui/?slug=voice-note"><img src="https://raw.githubusercontent.com/codenameakshay/beui/previews/v4.1.0/voice-note.gif" alt="Voice Note" width="270" loading="lazy" /><br/><sub><b>Voice Note</b></sub></a></td>
<td width="33%"><a href="https://codenameakshay.github.io/beui/?slug=context-meter"><img src="https://raw.githubusercontent.com/codenameakshay/beui/previews/v4.1.0/context-meter.gif" alt="Context Meter" width="270" loading="lazy" /><br/><sub><b>Context Meter</b></sub></a></td>
<td width="33%"><a href="https://codenameakshay.github.io/beui/?slug=agent-theme"><img src="https://raw.githubusercontent.com/codenameakshay/beui/previews/v4.1.0/agent-theme.gif" alt="Agent Theme" width="270" loading="lazy" /><br/><sub><b>Agent Theme</b></sub></a></td>
</tr>
</table>
</details>

<details>
<summary><b>Blocks</b> (29): Composed, product-ready motion patterns.</summary>
<br/>
<table>
<tr>
<td width="33%"><a href="https://codenameakshay.github.io/beui/?slug=liquid-action-menu"><img src="https://raw.githubusercontent.com/codenameakshay/beui/previews/v4.1.0/liquid-action-menu.gif" alt="Liquid Action Menu" width="270" loading="lazy" /><br/><sub><b>Liquid Action Menu</b></sub></a></td>
<td width="33%"><a href="https://codenameakshay.github.io/beui/?slug=flight-seat-map"><img src="https://raw.githubusercontent.com/codenameakshay/beui/previews/v4.1.0/flight-seat-map.gif" alt="Flight Seat Map" width="270" loading="lazy" /><br/><sub><b>Flight Seat Map</b></sub></a></td>
<td width="33%"><a href="https://codenameakshay.github.io/beui/?slug=swipe-deck"><img src="https://raw.githubusercontent.com/codenameakshay/beui/previews/v4.1.0/swipe-deck.gif" alt="Swipe Deck" width="270" loading="lazy" /><br/><sub><b>Swipe Deck</b></sub></a></td>
</tr>
<tr>
<td width="33%"><a href="https://codenameakshay.github.io/beui/?slug=infinite-masonry"><img src="https://raw.githubusercontent.com/codenameakshay/beui/previews/v4.1.0/infinite-masonry.gif" alt="Infinite Masonry" width="270" loading="lazy" /><br/><sub><b>Infinite Masonry</b></sub></a></td>
<td width="33%"><a href="https://codenameakshay.github.io/beui/?slug=notification-stack"><img src="https://raw.githubusercontent.com/codenameakshay/beui/previews/v4.1.0/notification-stack.gif" alt="Notification Stack" width="270" loading="lazy" /><br/><sub><b>Notification Stack</b></sub></a></td>
<td width="33%"><a href="https://codenameakshay.github.io/beui/?slug=project-folder"><img src="https://raw.githubusercontent.com/codenameakshay/beui/previews/v4.1.0/project-folder.gif" alt="Project Folder" width="270" loading="lazy" /><br/><sub><b>Project Folder</b></sub></a></td>
</tr>
<tr>
<td width="33%"><a href="https://codenameakshay.github.io/beui/?slug=card-folder"><img src="https://raw.githubusercontent.com/codenameakshay/beui/previews/v4.1.0/card-folder.gif" alt="Card Folder" width="270" loading="lazy" /><br/><sub><b>Card Folder</b></sub></a></td>
<td width="33%"><a href="https://codenameakshay.github.io/beui/?slug=knockout-bracket"><img src="https://raw.githubusercontent.com/codenameakshay/beui/previews/v4.1.0/knockout-bracket.gif" alt="Fixtures" width="270" loading="lazy" /><br/><sub><b>Fixtures</b></sub></a></td>
<td width="33%"><a href="https://codenameakshay.github.io/beui/?slug=availability-scheduler"><img src="https://raw.githubusercontent.com/codenameakshay/beui/previews/v4.1.0/availability-scheduler.gif" alt="Availability Scheduler" width="270" loading="lazy" /><br/><sub><b>Availability Scheduler</b></sub></a></td>
</tr>
<tr>
<td width="33%"><a href="https://codenameakshay.github.io/beui/?slug=swap"><img src="https://raw.githubusercontent.com/codenameakshay/beui/previews/v4.1.0/swap.gif" alt="Multi-chain Swap" width="270" loading="lazy" /><br/><sub><b>Multi-chain Swap</b></sub></a></td>
<td width="33%"><a href="https://codenameakshay.github.io/beui/?slug=dynamic-island"><img src="https://raw.githubusercontent.com/codenameakshay/beui/previews/v4.1.0/dynamic-island.gif" alt="Dynamic Island" width="270" loading="lazy" /><br/><sub><b>Dynamic Island</b></sub></a></td>
<td width="33%"><a href="https://codenameakshay.github.io/beui/?slug=command-palette"><img src="https://raw.githubusercontent.com/codenameakshay/beui/previews/v4.1.0/command-palette.gif" alt="Command Palette" width="270" loading="lazy" /><br/><sub><b>Command Palette</b></sub></a></td>
</tr>
<tr>
<td width="33%"><a href="https://codenameakshay.github.io/beui/?slug=morphing-search"><img src="https://raw.githubusercontent.com/codenameakshay/beui/previews/v4.1.0/morphing-search.gif" alt="Morphing Search" width="270" loading="lazy" /><br/><sub><b>Morphing Search</b></sub></a></td>
<td width="33%"><a href="https://codenameakshay.github.io/beui/?slug=morphing-search-chips"><img src="https://raw.githubusercontent.com/codenameakshay/beui/previews/v4.1.0/morphing-search-chips.gif" alt="Morphing Search Chips" width="270" loading="lazy" /><br/><sub><b>Morphing Search Chips</b></sub></a></td>
<td width="33%"><a href="https://codenameakshay.github.io/beui/?slug=expandable-action-bar"><img src="https://raw.githubusercontent.com/codenameakshay/beui/previews/v4.1.0/expandable-action-bar.gif" alt="Expandable Action Bar" width="270" loading="lazy" /><br/><sub><b>Expandable Action Bar</b></sub></a></td>
</tr>
<tr>
<td width="33%"><a href="https://codenameakshay.github.io/beui/?slug=overflow-actions"><img src="https://raw.githubusercontent.com/codenameakshay/beui/previews/v4.1.0/overflow-actions.gif" alt="Overflow Actions" width="270" loading="lazy" /><br/><sub><b>Overflow Actions</b></sub></a></td>
<td width="33%"><a href="https://codenameakshay.github.io/beui/?slug=expandable-tabs"><img src="https://raw.githubusercontent.com/codenameakshay/beui/previews/v4.1.0/expandable-tabs.gif" alt="Expandable Tabs" width="270" loading="lazy" /><br/><sub><b>Expandable Tabs</b></sub></a></td>
<td width="33%"><a href="https://codenameakshay.github.io/beui/?slug=morphing-tabs"><img src="https://raw.githubusercontent.com/codenameakshay/beui/previews/v4.1.0/morphing-tabs.gif" alt="Morphing Tabs" width="270" loading="lazy" /><br/><sub><b>Morphing Tabs</b></sub></a></td>
</tr>
<tr>
<td width="33%"><a href="https://codenameakshay.github.io/beui/?slug=swipeable-list"><img src="https://raw.githubusercontent.com/codenameakshay/beui/previews/v4.1.0/swipeable-list.gif" alt="Swipeable List" width="270" loading="lazy" /><br/><sub><b>Swipeable List</b></sub></a></td>
<td width="33%"><a href="https://codenameakshay.github.io/beui/?slug=file-upload"><img src="https://raw.githubusercontent.com/codenameakshay/beui/previews/v4.1.0/file-upload.gif" alt="File Upload" width="270" loading="lazy" /><br/><sub><b>File Upload</b></sub></a></td>
<td width="33%"><a href="https://codenameakshay.github.io/beui/?slug=prediction-market"><img src="https://raw.githubusercontent.com/codenameakshay/beui/previews/v4.1.0/prediction-market.gif" alt="Prediction Market" width="270" loading="lazy" /><br/><sub><b>Prediction Market</b></sub></a></td>
</tr>
<tr>
<td width="33%"><a href="https://codenameakshay.github.io/beui/?slug=card-dealer"><img src="https://raw.githubusercontent.com/codenameakshay/beui/previews/v4.1.0/card-dealer.gif" alt="Card Dealer" width="270" loading="lazy" /><br/><sub><b>Card Dealer</b></sub></a></td>
<td width="33%"><a href="https://codenameakshay.github.io/beui/?slug=prediction-market-card"><img src="https://raw.githubusercontent.com/codenameakshay/beui/previews/v4.1.0/prediction-market-card.gif" alt="Prediction Market Card" width="270" loading="lazy" /><br/><sub><b>Prediction Market Card</b></sub></a></td>
<td width="33%"><a href="https://codenameakshay.github.io/beui/?slug=wallet-card"><img src="https://raw.githubusercontent.com/codenameakshay/beui/previews/v4.1.0/wallet-card.gif" alt="Wallet Card" width="270" loading="lazy" /><br/><sub><b>Wallet Card</b></sub></a></td>
</tr>
<tr>
<td width="33%"><a href="https://codenameakshay.github.io/beui/?slug=otp-input"><img src="https://raw.githubusercontent.com/codenameakshay/beui/previews/v4.1.0/otp-input.gif" alt="OTP Input" width="270" loading="lazy" /><br/><sub><b>OTP Input</b></sub></a></td>
<td width="33%"><a href="https://codenameakshay.github.io/beui/?slug=signup-form"><img src="https://raw.githubusercontent.com/codenameakshay/beui/previews/v4.1.0/signup-form.gif" alt="Sign Up Form" width="270" loading="lazy" /><br/><sub><b>Sign Up Form</b></sub></a></td>
<td width="33%"><a href="https://codenameakshay.github.io/beui/?slug=bloom-menu"><img src="https://raw.githubusercontent.com/codenameakshay/beui/previews/v4.1.0/bloom-menu.gif" alt="Bloom Menu" width="270" loading="lazy" /><br/><sub><b>Bloom Menu</b></sub></a></td>
</tr>
<tr>
<td width="33%"><a href="https://codenameakshay.github.io/beui/?slug=feedback-widget"><img src="https://raw.githubusercontent.com/codenameakshay/beui/previews/v4.1.0/feedback-widget.gif" alt="Feedback Widget" width="270" loading="lazy" /><br/><sub><b>Feedback Widget</b></sub></a></td>
<td width="33%"><a href="https://codenameakshay.github.io/beui/?slug=not-found"><img src="https://raw.githubusercontent.com/codenameakshay/beui/previews/v4.1.0/not-found.gif" alt="404 / Not Found" width="270" loading="lazy" /><br/><sub><b>404 / Not Found</b></sub></a></td>
</tr>
</table>
</details>

<details>
<summary><b>Charts</b> (18): Animated data visualizations with spring motion.</summary>
<br/>
<table>
<tr>
<td width="33%"><a href="https://codenameakshay.github.io/beui/?slug=dot-histogram"><img src="https://raw.githubusercontent.com/codenameakshay/beui/previews/v4.1.0/dot-histogram.gif" alt="Dot Histogram" width="270" loading="lazy" /><br/><sub><b>Dot Histogram</b></sub></a></td>
<td width="33%"><a href="https://codenameakshay.github.io/beui/?slug=line-chart"><img src="https://raw.githubusercontent.com/codenameakshay/beui/previews/v4.1.0/line-chart.gif" alt="Line Chart" width="270" loading="lazy" /><br/><sub><b>Line Chart</b></sub></a></td>
<td width="33%"><a href="https://codenameakshay.github.io/beui/?slug=bar-chart"><img src="https://raw.githubusercontent.com/codenameakshay/beui/previews/v4.1.0/bar-chart.gif" alt="Bar Chart" width="270" loading="lazy" /><br/><sub><b>Bar Chart</b></sub></a></td>
</tr>
<tr>
<td width="33%"><a href="https://codenameakshay.github.io/beui/?slug=sparkline"><img src="https://raw.githubusercontent.com/codenameakshay/beui/previews/v4.1.0/sparkline.gif" alt="Sparkline" width="270" loading="lazy" /><br/><sub><b>Sparkline</b></sub></a></td>
<td width="33%"><a href="https://codenameakshay.github.io/beui/?slug=sankey-chart"><img src="https://raw.githubusercontent.com/codenameakshay/beui/previews/v4.1.0/sankey-chart.gif" alt="Sankey Chart" width="270" loading="lazy" /><br/><sub><b>Sankey Chart</b></sub></a></td>
<td width="33%"><a href="https://codenameakshay.github.io/beui/?slug=treemap"><img src="https://raw.githubusercontent.com/codenameakshay/beui/previews/v4.1.0/treemap.gif" alt="Treemap" width="270" loading="lazy" /><br/><sub><b>Treemap</b></sub></a></td>
</tr>
<tr>
<td width="33%"><a href="https://codenameakshay.github.io/beui/?slug=candlestick-chart"><img src="https://raw.githubusercontent.com/codenameakshay/beui/previews/v4.1.0/candlestick-chart.gif" alt="Candlestick Chart" width="270" loading="lazy" /><br/><sub><b>Candlestick Chart</b></sub></a></td>
<td width="33%"><a href="https://codenameakshay.github.io/beui/?slug=donut-chart"><img src="https://raw.githubusercontent.com/codenameakshay/beui/previews/v4.1.0/donut-chart.gif" alt="Donut Chart" width="270" loading="lazy" /><br/><sub><b>Donut Chart</b></sub></a></td>
<td width="33%"><a href="https://codenameakshay.github.io/beui/?slug=volume-profile"><img src="https://raw.githubusercontent.com/codenameakshay/beui/previews/v4.1.0/volume-profile.gif" alt="Volume Profile" width="270" loading="lazy" /><br/><sub><b>Volume Profile</b></sub></a></td>
</tr>
<tr>
<td width="33%"><a href="https://codenameakshay.github.io/beui/?slug=status-bar"><img src="https://raw.githubusercontent.com/codenameakshay/beui/previews/v4.1.0/status-bar.gif" alt="Status Bar" width="270" loading="lazy" /><br/><sub><b>Status Bar</b></sub></a></td>
<td width="33%"><a href="https://codenameakshay.github.io/beui/?slug=composition-chart"><img src="https://raw.githubusercontent.com/codenameakshay/beui/previews/v4.1.0/composition-chart.gif" alt="Composition Chart" width="270" loading="lazy" /><br/><sub><b>Composition Chart</b></sub></a></td>
<td width="33%"><a href="https://codenameakshay.github.io/beui/?slug=funnel-chart"><img src="https://raw.githubusercontent.com/codenameakshay/beui/previews/v4.1.0/funnel-chart.gif" alt="Funnel Chart" width="270" loading="lazy" /><br/><sub><b>Funnel Chart</b></sub></a></td>
</tr>
<tr>
<td width="33%"><a href="https://codenameakshay.github.io/beui/?slug=liquidity-heatmap"><img src="https://raw.githubusercontent.com/codenameakshay/beui/previews/v4.1.0/liquidity-heatmap.gif" alt="Liquidity Heatmap" width="270" loading="lazy" /><br/><sub><b>Liquidity Heatmap</b></sub></a></td>
<td width="33%"><a href="https://codenameakshay.github.io/beui/?slug=bump-chart"><img src="https://raw.githubusercontent.com/codenameakshay/beui/previews/v4.1.0/bump-chart.gif" alt="Bump Chart" width="270" loading="lazy" /><br/><sub><b>Bump Chart</b></sub></a></td>
<td width="33%"><a href="https://codenameakshay.github.io/beui/?slug=order-book"><img src="https://raw.githubusercontent.com/codenameakshay/beui/previews/v4.1.0/order-book.gif" alt="Order Book" width="270" loading="lazy" /><br/><sub><b>Order Book</b></sub></a></td>
</tr>
<tr>
<td width="33%"><a href="https://codenameakshay.github.io/beui/?slug=heat-calendar"><img src="https://raw.githubusercontent.com/codenameakshay/beui/previews/v4.1.0/heat-calendar.gif" alt="Heat Calendar" width="270" loading="lazy" /><br/><sub><b>Heat Calendar</b></sub></a></td>
<td width="33%"><a href="https://codenameakshay.github.io/beui/?slug=returns-calendar"><img src="https://raw.githubusercontent.com/codenameakshay/beui/previews/v4.1.0/returns-calendar.gif" alt="Returns Calendar" width="270" loading="lazy" /><br/><sub><b>Returns Calendar</b></sub></a></td>
<td width="33%"><a href="https://codenameakshay.github.io/beui/?slug=price-target-fan"><img src="https://raw.githubusercontent.com/codenameakshay/beui/previews/v4.1.0/price-target-fan.gif" alt="Price Target Fan" width="270" loading="lazy" /><br/><sub><b>Price Target Fan</b></sub></a></td>
</tr>
</table>
</details>

<details>
<summary><b>Casino</b> (4): Animated games with fair, server-ready rounds.</summary>
<br/>
<table>
<tr>
<td width="33%"><a href="https://codenameakshay.github.io/beui/?slug=crash"><img src="https://raw.githubusercontent.com/codenameakshay/beui/previews/v4.1.0/crash.gif" alt="Crash" width="270" loading="lazy" /><br/><sub><b>Crash</b></sub></a></td>
<td width="33%"><a href="https://codenameakshay.github.io/beui/?slug=slide-game"><img src="https://raw.githubusercontent.com/codenameakshay/beui/previews/v4.1.0/slide-game.gif" alt="Slide" width="270" loading="lazy" /><br/><sub><b>Slide</b></sub></a></td>
<td width="33%"><a href="https://codenameakshay.github.io/beui/?slug=mines"><img src="https://raw.githubusercontent.com/codenameakshay/beui/previews/v4.1.0/mines.gif" alt="Mines" width="270" loading="lazy" /><br/><sub><b>Mines</b></sub></a></td>
</tr>
<tr>
<td width="33%"><a href="https://codenameakshay.github.io/beui/?slug=plinko"><img src="https://raw.githubusercontent.com/codenameakshay/beui/previews/v4.1.0/plinko.gif" alt="Plinko" width="270" loading="lazy" /><br/><sub><b>Plinko</b></sub></a></td>
</tr>
</table>
</details>

<details>
<summary><b>Micro Interactions</b> (28): Small controls with one well-made moment each.</summary>
<br/>
<table>
<tr>
<td width="33%"><a href="https://codenameakshay.github.io/beui/?slug=like-button"><img src="https://raw.githubusercontent.com/codenameakshay/beui/previews/v4.1.0/like-button.gif" alt="Like Button" width="270" loading="lazy" /><br/><sub><b>Like Button</b></sub></a></td>
<td width="33%"><a href="https://codenameakshay.github.io/beui/?slug=bookmark-button"><img src="https://raw.githubusercontent.com/codenameakshay/beui/previews/v4.1.0/bookmark-button.gif" alt="Bookmark Button" width="270" loading="lazy" /><br/><sub><b>Bookmark Button</b></sub></a></td>
<td width="33%"><a href="https://codenameakshay.github.io/beui/?slug=upvote-button"><img src="https://raw.githubusercontent.com/codenameakshay/beui/previews/v4.1.0/upvote-button.gif" alt="Upvote Button" width="270" loading="lazy" /><br/><sub><b>Upvote Button</b></sub></a></td>
</tr>
<tr>
<td width="33%"><a href="https://codenameakshay.github.io/beui/?slug=copy-button"><img src="https://raw.githubusercontent.com/codenameakshay/beui/previews/v4.1.0/copy-button.gif" alt="Copy Button" width="270" loading="lazy" /><br/><sub><b>Copy Button</b></sub></a></td>
<td width="33%"><a href="https://codenameakshay.github.io/beui/?slug=text-morph"><img src="https://raw.githubusercontent.com/codenameakshay/beui/previews/v4.1.0/text-morph.gif" alt="Text Morph" width="270" loading="lazy" /><br/><sub><b>Text Morph</b></sub></a></td>
<td width="33%"><a href="https://codenameakshay.github.io/beui/?slug=follow-button"><img src="https://raw.githubusercontent.com/codenameakshay/beui/previews/v4.1.0/follow-button.gif" alt="Follow Button" width="270" loading="lazy" /><br/><sub><b>Follow Button</b></sub></a></td>
</tr>
<tr>
<td width="33%"><a href="https://codenameakshay.github.io/beui/?slug=star-rating"><img src="https://raw.githubusercontent.com/codenameakshay/beui/previews/v4.1.0/star-rating.gif" alt="Star Rating" width="270" loading="lazy" /><br/><sub><b>Star Rating</b></sub></a></td>
<td width="33%"><a href="https://codenameakshay.github.io/beui/?slug=add-to-cart"><img src="https://raw.githubusercontent.com/codenameakshay/beui/previews/v4.1.0/add-to-cart.gif" alt="Add to Cart" width="270" loading="lazy" /><br/><sub><b>Add to Cart</b></sub></a></td>
<td width="33%"><a href="https://codenameakshay.github.io/beui/?slug=delete-button"><img src="https://raw.githubusercontent.com/codenameakshay/beui/previews/v4.1.0/delete-button.gif" alt="Delete Button" width="270" loading="lazy" /><br/><sub><b>Delete Button</b></sub></a></td>
</tr>
<tr>
<td width="33%"><a href="https://codenameakshay.github.io/beui/?slug=download-button"><img src="https://raw.githubusercontent.com/codenameakshay/beui/previews/v4.1.0/download-button.gif" alt="Download Button" width="270" loading="lazy" /><br/><sub><b>Download Button</b></sub></a></td>
<td width="33%"><a href="https://codenameakshay.github.io/beui/?slug=send-button"><img src="https://raw.githubusercontent.com/codenameakshay/beui/previews/v4.1.0/send-button.gif" alt="Send Button" width="270" loading="lazy" /><br/><sub><b>Send Button</b></sub></a></td>
<td width="33%"><a href="https://codenameakshay.github.io/beui/?slug=refresh-button"><img src="https://raw.githubusercontent.com/codenameakshay/beui/previews/v4.1.0/refresh-button.gif" alt="Refresh Button" width="270" loading="lazy" /><br/><sub><b>Refresh Button</b></sub></a></td>
</tr>
<tr>
<td width="33%"><a href="https://codenameakshay.github.io/beui/?slug=message-status"><img src="https://raw.githubusercontent.com/codenameakshay/beui/previews/v4.1.0/message-status.gif" alt="Message Status" width="270" loading="lazy" /><br/><sub><b>Message Status</b></sub></a></td>
<td width="33%"><a href="https://codenameakshay.github.io/beui/?slug=notification-bell"><img src="https://raw.githubusercontent.com/codenameakshay/beui/previews/v4.1.0/notification-bell.gif" alt="Notification Bell" width="270" loading="lazy" /><br/><sub><b>Notification Bell</b></sub></a></td>
<td width="33%"><a href="https://codenameakshay.github.io/beui/?slug=reaction-picker"><img src="https://raw.githubusercontent.com/codenameakshay/beui/previews/v4.1.0/reaction-picker.gif" alt="Reaction Picker" width="270" loading="lazy" /><br/><sub><b>Reaction Picker</b></sub></a></td>
</tr>
<tr>
<td width="33%"><a href="https://codenameakshay.github.io/beui/?slug=share-button"><img src="https://raw.githubusercontent.com/codenameakshay/beui/previews/v4.1.0/share-button.gif" alt="Share Button" width="270" loading="lazy" /><br/><sub><b>Share Button</b></sub></a></td>
<td width="33%"><a href="https://codenameakshay.github.io/beui/?slug=mute-toggle"><img src="https://raw.githubusercontent.com/codenameakshay/beui/previews/v4.1.0/mute-toggle.gif" alt="Mute Toggle" width="270" loading="lazy" /><br/><sub><b>Mute Toggle</b></sub></a></td>
<td width="33%"><a href="https://codenameakshay.github.io/beui/?slug=lock-toggle"><img src="https://raw.githubusercontent.com/codenameakshay/beui/previews/v4.1.0/lock-toggle.gif" alt="Lock Toggle" width="270" loading="lazy" /><br/><sub><b>Lock Toggle</b></sub></a></td>
</tr>
<tr>
<td width="33%"><a href="https://codenameakshay.github.io/beui/?slug=poll-vote"><img src="https://raw.githubusercontent.com/codenameakshay/beui/previews/v4.1.0/poll-vote.gif" alt="Poll Vote" width="270" loading="lazy" /><br/><sub><b>Poll Vote</b></sub></a></td>
<td width="33%"><a href="https://codenameakshay.github.io/beui/?slug=status-icon"><img src="https://raw.githubusercontent.com/codenameakshay/beui/previews/v4.1.0/status-icon.gif" alt="Status Icon" width="270" loading="lazy" /><br/><sub><b>Status Icon</b></sub></a></td>
<td width="33%"><a href="https://codenameakshay.github.io/beui/?slug=confetti"><img src="https://raw.githubusercontent.com/codenameakshay/beui/previews/v4.1.0/confetti.gif" alt="Confetti" width="270" loading="lazy" /><br/><sub><b>Confetti</b></sub></a></td>
</tr>
<tr>
<td width="33%"><a href="https://codenameakshay.github.io/beui/?slug=click-burst"><img src="https://raw.githubusercontent.com/codenameakshay/beui/previews/v4.1.0/click-burst.gif" alt="Click Burst" width="270" loading="lazy" /><br/><sub><b>Click Burst</b></sub></a></td>
<td width="33%"><a href="https://codenameakshay.github.io/beui/?slug=clap-button"><img src="https://raw.githubusercontent.com/codenameakshay/beui/previews/v4.1.0/clap-button.gif" alt="Clap Button" width="270" loading="lazy" /><br/><sub><b>Clap Button</b></sub></a></td>
<td width="33%"><a href="https://codenameakshay.github.io/beui/?slug=password-reveal"><img src="https://raw.githubusercontent.com/codenameakshay/beui/previews/v4.1.0/password-reveal.gif" alt="Password Reveal" width="270" loading="lazy" /><br/><sub><b>Password Reveal</b></sub></a></td>
</tr>
<tr>
<td width="33%"><a href="https://codenameakshay.github.io/beui/?slug=task-check"><img src="https://raw.githubusercontent.com/codenameakshay/beui/previews/v4.1.0/task-check.gif" alt="Task Check" width="270" loading="lazy" /><br/><sub><b>Task Check</b></sub></a></td>
<td width="33%"><a href="https://codenameakshay.github.io/beui/?slug=resend-button"><img src="https://raw.githubusercontent.com/codenameakshay/beui/previews/v4.1.0/resend-button.gif" alt="Resend Button" width="270" loading="lazy" /><br/><sub><b>Resend Button</b></sub></a></td>
<td width="33%"><a href="https://codenameakshay.github.io/beui/?slug=pin-button"><img src="https://raw.githubusercontent.com/codenameakshay/beui/previews/v4.1.0/pin-button.gif" alt="Pin Button" width="270" loading="lazy" /><br/><sub><b>Pin Button</b></sub></a></td>
</tr>
<tr>
<td width="33%"><a href="https://codenameakshay.github.io/beui/?slug=back-to-top"><img src="https://raw.githubusercontent.com/codenameakshay/beui/previews/v4.1.0/back-to-top.gif" alt="Back To Top" width="270" loading="lazy" /><br/><sub><b>Back To Top</b></sub></a></td>
</tr>
</table>
</details>

<details>
<summary><b>Sounds</b> (49): Interface sounds, synthesized live. No audio files.</summary>
<br/>
<table>
<tr>
<td width="33%"><a href="https://codenameakshay.github.io/beui/?slug=sound-kit"><img src="https://raw.githubusercontent.com/codenameakshay/beui/previews/v4.1.0/sound-kit.gif" alt="Sound Kit" width="270" loading="lazy" /><br/><sub><b>Sound Kit</b></sub></a></td>
</tr>
</table>
<p>Hear one: <a href="https://codenameakshay.github.io/beui/?slug=tap-sound">Tap Sound</a>, <a href="https://codenameakshay.github.io/beui/?slug=press-sound">Press Sound</a>, <a href="https://codenameakshay.github.io/beui/?slug=type-sound">Type Sound</a>, <a href="https://codenameakshay.github.io/beui/?slug=select-sound">Select Sound</a>, <a href="https://codenameakshay.github.io/beui/?slug=toggle-sound">Toggle Sound</a>, <a href="https://codenameakshay.github.io/beui/?slug=open-sound">Open Sound</a>, <a href="https://codenameakshay.github.io/beui/?slug=close-sound">Close Sound</a>, <a href="https://codenameakshay.github.io/beui/?slug=navigate-sound">Navigate Sound</a>, <a href="https://codenameakshay.github.io/beui/?slug=success-sound">Success Sound</a>, <a href="https://codenameakshay.github.io/beui/?slug=error-sound">Error Sound</a>, <a href="https://codenameakshay.github.io/beui/?slug=warning-sound">Warning Sound</a>, <a href="https://codenameakshay.github.io/beui/?slug=notify-sound">Notify Sound</a>, <a href="https://codenameakshay.github.io/beui/?slug=copy-sound">Copy Sound</a>, <a href="https://codenameakshay.github.io/beui/?slug=delete-sound">Delete Sound</a>, <a href="https://codenameakshay.github.io/beui/?slug=drop-sound">Drop Sound</a>, <a href="https://codenameakshay.github.io/beui/?slug=tick-sound">Tick Sound</a>, <a href="https://codenameakshay.github.io/beui/?slug=bell-sound">Bell Sound</a>, <a href="https://codenameakshay.github.io/beui/?slug=bubble-sound">Bubble Sound</a>, <a href="https://codenameakshay.github.io/beui/?slug=burst-sound">Burst Sound</a>, <a href="https://codenameakshay.github.io/beui/?slug=buzz-sound">Buzz Sound</a>, <a href="https://codenameakshay.github.io/beui/?slug=camera-sound">Camera Sound</a>, <a href="https://codenameakshay.github.io/beui/?slug=check-sound">Check Sound</a>, <a href="https://codenameakshay.github.io/beui/?slug=chime-sound">Chime Sound</a>, <a href="https://codenameakshay.github.io/beui/?slug=coin-sound">Coin Sound</a>, <a href="https://codenameakshay.github.io/beui/?slug=collapse-sound">Collapse Sound</a>, <a href="https://codenameakshay.github.io/beui/?slug=connect-sound">Connect Sound</a>, <a href="https://codenameakshay.github.io/beui/?slug=disconnect-sound">Disconnect Sound</a>, <a href="https://codenameakshay.github.io/beui/?slug=dismiss-sound">Dismiss Sound</a>, <a href="https://codenameakshay.github.io/beui/?slug=dock-sound">Dock Sound</a>, <a href="https://codenameakshay.github.io/beui/?slug=expand-sound">Expand Sound</a>, <a href="https://codenameakshay.github.io/beui/?slug=heart-sound">Heart Sound</a>, <a href="https://codenameakshay.github.io/beui/?slug=lift-sound">Lift Sound</a>, <a href="https://codenameakshay.github.io/beui/?slug=lock-sound">Lock Sound</a>, <a href="https://codenameakshay.github.io/beui/?slug=ping-sound">Ping Sound</a>, <a href="https://codenameakshay.github.io/beui/?slug=pop-sound">Pop Sound</a>, <a href="https://codenameakshay.github.io/beui/?slug=receive-sound">Receive Sound</a>, <a href="https://codenameakshay.github.io/beui/?slug=refresh-sound">Refresh Sound</a>, <a href="https://codenameakshay.github.io/beui/?slug=reveal-sound">Reveal Sound</a>, <a href="https://codenameakshay.github.io/beui/?slug=send-sound">Send Sound</a>, <a href="https://codenameakshay.github.io/beui/?slug=shutter-sound">Shutter Sound</a>, <a href="https://codenameakshay.github.io/beui/?slug=snap-sound">Snap Sound</a>, <a href="https://codenameakshay.github.io/beui/?slug=star-sound">Star Sound</a>, <a href="https://codenameakshay.github.io/beui/?slug=swipe-sound">Swipe Sound</a>, <a href="https://codenameakshay.github.io/beui/?slug=switch-sound">Switch Sound</a>, <a href="https://codenameakshay.github.io/beui/?slug=timer-sound">Timer Sound</a>, <a href="https://codenameakshay.github.io/beui/?slug=trash-sound">Trash Sound</a>, <a href="https://codenameakshay.github.io/beui/?slug=unlock-sound">Unlock Sound</a>, <a href="https://codenameakshay.github.io/beui/?slug=whisper-sound">Whisper Sound</a>.</p>
</details>
<!-- gallery:end -->

## What's new in 4.1.0

- **Components:** Arc Dock, Volvelle and Particle Morph.
- **Charts:** Dot Histogram.
- **Forms:** Radio Group can be required or invalid, and Select stays on the screen.
- **Accessibility:** a clear keyboard outline on Range Slider and Inline Slider, and data tables that screen readers can read in Line and Bar charts.

## Added in 4.0.0

- **Components:** Dropdown Menu, Text Morph, Before After Slider, QR Code, Split Flap, Wave Reveal and 27 micro interactions, from a like button to confetti.
- **Blocks:** Bookshelf, Swipe Deck, Liquid Action Menu, Flight Seat Map, Crash in three designs, and Slide.
- **Agents:** Voice Note and Context Meter.
- **Translations:** give `BeuiLocaleProvider` your strings once, or pass `labels` to one widget. The English defaults are public maps, such as `beuiPaginationMessages`.
- **Sounds:** optional and off by default. Pass `sound: true` to a widget that has them, and mute them app-wide with `BeuiSoundProvider`.
- **Accessibility:** more controls work from the keyboard, focus rings show for the keyboard only, and screen readers get a name for every control.

## Added in 3.1.0

### Using the 3.1.0 APIs

- Avatar Group takes `List<BeuiAvatarGroupMember>` with stable `id` values, names and optional image URLs. `max` defaults to 4. Use `expanded` / `onExpandedChange` for controlled expansion or `defaultExpanded` for internal state.
- Pagination uses one-based `page` / `onPageChange` or `defaultPage`, with `siblings`, `boundaries` and `jump` controls. `beuiPaginationRange` returns typed page and ellipsis entries. `getHref` supplies destinations; `linkBuilder` supplies the actual link widget. The consumer owns navigation.
- `BeuiAdaptiveStepperValue.builder` receives the clamped numeric value and builds decorative content. Use the parent stepper's `formatValueText` for spoken text. The builder's content does not receive pointer input, focus or semantics.
- `BeuiNumberTicker.decimals` defaults to 0. `formatNumber` receives the rounded numeric value and takes precedence over the legacy integer `format` callback. The legacy callback ignores `decimals`.
- `BeuiTextShimmer.child(widget)` and `BeuiThinkingShimmer.child(widget)` mask arbitrary painted content, not only text.
- Card Dealer takes caller-owned `cards` implementing `BeuiCardDealerCard`, with stable IDs, a `zone` and a label. Supply `renderFace`; update the card list after `onCardSelect` to move cards between deck, hand and pile.
- Mines also exports the UI-independent `MinesRound`, result types and multiplier helpers. Plinko accepts custom `slots` and reports the landing slot and value through `onLand`.
- Line and Bar charts expose series, plot, tooltip and legend APIs. Line adds line/area variants, interpolation, `domain` and `status`; Bar adds `layout`, `orientation` and `sort`. Sparkline sample inspection is opt-in with `interactive: true`; `showDelta` is also opt-in.
- `BeuiSelectVariant.compact` provides the borderless 32px trigger used by Prompt Input's model picker.
- Tooltip's `externalAnchor` and `anchorLink` must be supplied together. `BeuiTooltip.composed` accepts `BeuiTooltipTrigger` and `BeuiTooltipContent` slots.

```dart
BeuiPagination(totalPages: 20, defaultPage: 1, jump: 5);
BeuiAdaptiveStepper(
  formatValueText: (value) => '${value.toInt()} items',
  children: [
    const BeuiAdaptiveStepperDecrement(),
    BeuiAdaptiveStepperValue(
      builder: (context, value) => Text('${value.toInt()} items'),
    ),
    const BeuiAdaptiveStepperIncrement(),
  ],
);
BeuiNumberTicker(value: 12.34, decimals: 2);
BeuiTextShimmer.child(const Text.rich(TextSpan(text: 'Working')));
BeuiLineChart(
  categories: const ['Mon', 'Tue'],
  series: const [
    BeuiLineChartSeries(
      id: 'visits', name: 'Visits', color: '#14b8a6', values: [10, 15],
    ),
  ],
);
BeuiSparkline(data: const [10, 15, 12], label: 'Visits', interactive: true);
```

### File acquisition and upload ownership

`BeuiFileUpload` and `BeuiAttachmentUpload` include a platform file picker and desktop/web drop target. `onBrowse` replaces only the picker action. `enableDrop: false` disables the built-in drop target. `accept` is a picker hint, not drop validation; `multiple` controls picker selection.

Use `onFilesAdded` to receive accepted items and their `BeuiUploadFile` descriptors. Each descriptor has `name`, `size`, optional `mimeType`, `readAsBytes()` and `openRead()`. Reads are lazy and repeatable. Retain the descriptor yourself if you need it after the widget is disposed. `onAcquisitionError` reports picker/drop failures, not errors thrown by your callbacks. Attachment Upload also has `onFilesRejected` with a rejection reason.

These widgets do not send files to a server. Provide your own transport and update the controlled `value` list through `onValueChange` to report progress, completion or failure. Attachment previews are bounded; they are not a replacement for validating the complete file.

The package now directly depends on `file_selector`, `super_drag_and_drop` and `web`, in addition to its existing dependencies. Native plugin build requirements apply even if your app does not display an upload widget. See [pubspec.yaml](pubspec.yaml) for exact constraints and the [changelog](CHANGELOG.md) for compatibility notes. Dart 3.12.2 or a compatible later 3.x SDK and Flutter 3.44.2 or later are required.

## Live gallery

The [`example/`](example) app is a beui.dev-style component explorer — sidebar, card grid, per-component detail pages with live Preview / Usage / Code tabs, and a Motion Guides page. It's deployed to GitHub Pages on every push to `main`:

### 👉 **[codenameakshay.github.io/beui](https://codenameakshay.github.io/beui/)**

<table>
  <tr>
    <td width="50%"><img src="https://raw.githubusercontent.com/codenameakshay/beui/main/.github/screenshots/05-blocks-dark.png" alt="Blocks index" /><br/><sub><b>Blocks</b> — composed, product-ready motion patterns</sub></td>
    <td width="50%"><img src="https://raw.githubusercontent.com/codenameakshay/beui/main/.github/screenshots/07-agents-dark.png" alt="AI Agents index" /><br/><sub><b>AI Agents</b> — conversational and agent-reasoning surfaces</sub></td>
  </tr>
  <tr>
    <td width="50%"><img src="https://raw.githubusercontent.com/codenameakshay/beui/main/.github/screenshots/02-detail-dark.png" alt="Component detail page" /><br/><sub><b>Detail page</b> — live Preview / Usage / Code tabs</sub></td>
    <td width="50%"><img src="https://raw.githubusercontent.com/codenameakshay/beui/main/.github/screenshots/03-motion-guides.png" alt="Motion guides" /><br/><sub><b>Motion Guides</b> — when to move, which token, how to fall back</sub></td>
  </tr>
  <tr>
    <td width="50%"><img src="https://raw.githubusercontent.com/codenameakshay/beui/main/.github/screenshots/04-components-light.png" alt="Light theme" /><br/><sub><b>Light & dark</b> — every screen renders in both</sub></td>
    <td width="50%"><img src="https://raw.githubusercontent.com/codenameakshay/beui/main/.github/screenshots/06-compact.png" alt="Compact gallery" /><br/><sub><b>Compact</b> — sidebar collapses below 1000px</sub></td>
  </tr>
</table>

## Install

```yaml
dependencies:
  beui: ^4.1.0
```

Or from Git:

```yaml
dependencies:
  beui:
    git:
      url: https://github.com/codenameakshay/beui.git
```

Then import the single public entrypoint:

```dart
import 'package:beui/beui.dart';
```

## Quick start

### 1. Register the theme

Components read their colors from a `BeuiColors` `ThemeExtension`, so install it on your `ThemeData`. Color theme and brightness are independent axes — any of the 11 themes works in light or dark.

```dart
import 'package:beui/beui.dart';
import 'package:flutter/material.dart';

ThemeData beuiTheme(Brightness brightness) {
  final colors = BeuiColors.of(BeuiColorTheme.violet, brightness);
  final base = ThemeData(
    brightness: brightness,
    useMaterial3: true,
    fontFamily: 'Geist', // bundle it first; see Fonts below
  );
  return BeuiTextTheme.trackingNormal(
    base.copyWith(
      scaffoldBackgroundColor: colors.background,
      extensions: [
        colors,
        const BeuiAgentTheme(), // optional — omit to keep source-fidelity agent styling
      ],
    ),
  );
}

void main() {
  runApp(
    MaterialApp(
      theme: beuiTheme(Brightness.light),
      darkTheme: beuiTheme(Brightness.dark),
      home: const Scaffold(body: Center(child: Text('Hello, beUI'))),
    ),
  );
}
```

### Fonts

The package bundles no font files. `BeuiTextTheme` defaults to the source's families, Geist and Geist Mono, and some components ask for `Geist Mono` by name. If your app does not provide them, Flutter silently falls back to a platform font with different metrics, so labels and layouts drift from beui.dev.

Bundle both families (SIL OFL 1.1, from [vercel/geist-font](https://github.com/vercel/geist-font)) in your app's `pubspec.yaml`, then set `fontFamily: 'Geist'` on your `ThemeData` as in step 1:

```yaml
flutter:
  fonts:
    - family: Geist
      fonts:
        - asset: assets/fonts/Geist-Regular.ttf
          weight: 400
        - asset: assets/fonts/Geist-Medium.ttf
          weight: 500
        - asset: assets/fonts/Geist-SemiBold.ttf
          weight: 600
        - asset: assets/fonts/Geist-Bold.ttf
          weight: 700
    - family: Geist Mono
      fonts:
        - asset: assets/fonts/GeistMono-Regular.ttf
          weight: 400
        - asset: assets/fonts/GeistMono-Medium.ttf
          weight: 500
```

Code surfaces ask for the generic `monospace` family. Native platforms resolve it to their system monospace. Flutter web cannot, so on web also register the Geist Mono files under `family: monospace`, as the [example app](example/pubspec.yaml) does.

### 2. Drop in a component

Most interactive components mirror Flutter's controlled + uncontrolled convention. Pass the value and its callback (`value` + `onChanged`, `open` + `onOpenChange`, …) to control the component. Omit the value to let it hold its own state, seeded from `defaultValue` / `defaultOpen` where the component has one. These are controlled-only and require both: `BeuiSwitch` and `BeuiCheckbox` (`value` + `onChanged`), and `BeuiDrawer`, `BeuiBottomSheet` and `BeuiCenterMorphModal` (`open` + `onOpenChange`). The `BeuiOverlay` foundation is controlled-only by design, and display widgets such as `BeuiAnimatedNumber` simply require `value`.

```dart
// A spring-thumbed switch. Controlled-only: keep `wifi` in your State.
bool wifi = true;
BeuiSwitch(
  value: wifi,
  label: 'Wi-Fi',
  onChanged: (v) => setState(() => wifi = v),
);

// Tabs with a gliding indicator — pill / segment / underline
BeuiTabs<String>(
  variant: BeuiTabsVariant.underline,
  tabs: const [
    BeuiTab(value: 'overview', label: Text('Overview')),
    BeuiTab(value: 'activity', label: Text('Activity')),
  ],
  defaultValue: 'overview',
  onChanged: (v) => print(v),
);

// A spring-pressed button
BeuiButton(
  variant: BeuiButtonVariant.primary,
  onPressed: () {},
  child: const Text('Continue'),
);

// A hover/focus tooltip with a blur enter/exit
BeuiTooltip(
  content: const Text('Copy to clipboard'),
  side: BeuiTooltipSide.top,
  child: const Icon(LucideIcons.copy),
);

// A GPU shader background (mesh, grain, warp, waves, voronoi…)
SizedBox(
  height: 240,
  child: BeuiShaderBackground(
    variant: BeuiShaderVariant.meshGradient,
    speed: 0.6,
  ),
);
```

## Component catalog

Mirrors the [beui.dev](https://beui.dev) sidebar order. ✨ marks entries new since 4.0.0.

### Components — motion primitives

| Component | Widget(s) | What it does |
| --- | --- | --- |
| Timeline | `BeuiTimeline` | Draggable dated-event track around a focused card |
| Animated Alert | `BeuiAlert` | Composable dismissible feedback with five variants |
| Animated Collapsible | `BeuiCollapsible` | Height-spring disclosure with a rotating chevron |
| Aspect Ratio | `BeuiAspectRatio`, `BeuiAspectRatioImage` | Media frame that morphs between ratios |
| Arc Picker | `BeuiArcPicker` | Radial text picker with a growing selection bracket |
| Sortable List | `BeuiSortableList` | Composable sortable list with group, item, handle and undo |
| Image Viewer | `BeuiImageViewer` | Gallery lightbox with zoom, pan and keyboard navigation |
| Date Range Picker | `BeuiDateRangePicker` | Composable calendar with presets and keyboard navigation |
| Card | `BeuiCard` | Outlined or muted composable card with optional press |
| Color Picker | `BeuiColorPicker` | Saturation area, hue, alpha, hex, channels and presets |
| Animated Color Selector | `BeuiColorSelector` | Swatches with a spring-gliding selection ring |
| Pagination | `BeuiPagination` | Spring-animated pagination with page ranges and jump controls |
| Avatar Group | `BeuiAvatarGroup`, `BeuiAvatar` | Overlapping member avatars with an expandable overflow group |
| Animated Breadcrumb | `BeuiBreadcrumb` | Path trail with overflow ellipsis and custom separators |
| Tilt Card | `BeuiTiltCard` | 3D perspective tilt on hover with a cursor-tracked glare |
| Button | `BeuiButton`, `BeuiStatefulButton`, `BeuiMagneticButton`, `BeuiMetallicButton` | Spring-pressed Button plus Stateful, Magnetic and Metallic variants |
| Animated CTA Buttons | `BeuiExpandingArrowButton`, `BeuiHoldActionButton`, `BeuiSlideActionButton` | CTA buttons with expanding, hold-to-confirm and slide-to-confirm interactions |
| Expandable Control | `BeuiExpandableButton`, `BeuiExpandableChip` | Icon button and chip that expand with layout continuity |
| Adaptive Stepper | `BeuiAdaptiveStepper` | Quantity stepper whose footprint adapts at min/max |
| Marquee | `BeuiMarquee` | Infinite horizontal/vertical scroll with pause-on-hover |
| Tabs | `BeuiTabs` | Pill, segment or underline tabs with a spring indicator and optional icons |
| Switch | `BeuiSwitch` | Toggle with a spring-driven thumb and press feedback |
| Input | `BeuiInput` | Text field with icons, optional stable error row, error-shake replay and a success check draw |
| Select | `BeuiSelect`, `BeuiMorphSelect` | Panel that bouncily unfolds from the trigger, plus a Morph variant |
| Combobox | `BeuiCombobox` | Searchable grouped picker with a morphing panel |
| Multi Select | `BeuiMultiSelect` | Searchable options that become removable tokens |
| Checkbox | `BeuiCheckbox` | Draw-on checkmark with spring press feedback and indeterminate |
| Radio Group | `BeuiRadioGroup` | Single-select with a gliding indicator dot and spring feedback |
| Bottom Sheet | `BeuiBottomSheet` | Draggable sheet with snap points, inertia and a glass surface |
| Pull to Refresh | `BeuiPullToRefresh` | Pull-to-refresh with drag resistance and async handling |
| Shared Layout Background | `BeuiSharedLayoutBg` | A pill that glides between hovered items with a blur enter/exit |
| Bounce Sidebar | `BeuiBounceSidebar` | Vertical rail whose active dot jumps between destinations on a curved path |
| Animated Sidebar | `BeuiAnimatedSidebar` | App sidebar that folds to an icon rail, in sidebar, floating or inset chrome |
| File Tree | `BeuiFileTree` | File and folder tree with springing branches and keyboard navigation |
| Preview Rail | `BeuiPreviewRail` | Navigation rail of ticks that reveal a destination preview — hover on pointer, tap-to-preview on touch |
| Dock | `BeuiDock` | macOS-style dock with separator-grouped actions and a gliding active pill |
| Tooltip | `BeuiTooltip`, `BeuiTooltipProvider` | Hover or focus tooltip with arrow, `followCursor`, collision flip and a shared warm window |
| Context Menu | `BeuiContextMenu` | Pointer-origin clip morph with checkbox/radio rows, keyboard nav and typeahead |
| Popover | `BeuiPopover`, `BeuiMorphPopover` | Gooey popover that oozes from the trigger, plus a Morph variant |
| Morphing Modal | `BeuiMorphingModal` | A panel that morphs its height between inner views, blur cross-fade |
| Center Morph Modal | `BeuiCenterMorphModal` | A surface that unfolds from its exact center toward every edge |
| Text Animation | `BeuiTextScramble`, `BeuiTextReveal`, `BeuiTextShimmer`, `BeuiTextCascade`, `BeuiChromaticTextReveal` | Scramble, reveal, shimmer, letter-cascade and a chromatic sweep over cycling words |
| Number Animation | `BeuiDigitSwap`, `BeuiAnimatedNumber`, `BeuiNumberTicker` | Fixed-slot digit swap, count-up values and rolling digit tickers |
| Animated Badge | `BeuiAnimatedBadge` | Status badge with animated state icons and pulse feedback |
| Action Swap | `BeuiActionSwapButton` | Swap a button's text and icons with blur, roll or cascade motion |
| Animated Toast Stack | `BeuiAnimatedToastStack` | Stacked toasts with status morphs, swipe dismissal and actions |
| Theme Toggle | `BeuiThemeToggle`, `BeuiThemeSwitcher` | Theme toggle with a full-page clip-path reveal |
| Bouncy Accordion | `BeuiBouncyAccordion` | Single-open accordion with a weighted spring layout |
| Drawer | `BeuiDrawer` | Side panel that springs in with a backdrop blur and esc-to-close |
| Scroll Animation | `BeuiSmoothScroll`, `BeuiScrollProgress`, `BeuiScrollReveal`, `BeuiScrollTo`, `BeuiParallax` | Smooth-scroll provider (vertical or horizontal), reading-progress indicator, reveal, scroll-to and parallax |
| Range Slider | `BeuiInlineSlider`, `BeuiRangeSlider`, `BeuiFluidSlider`, `BeuiWaveSlider`, `BeuiBubbleSlider`, `BeuiRulerSlider` | Six sliders: inline label/value, ticked bar thumb, thumbless liquid fill, equalizer wave, velocity-leaning bubble, and a scale that scrolls under a fixed needle |
| Wheel Picker | `BeuiWheelPicker` | iOS-style 3D picker drum with momentum snap |
| Table | `BeuiTable` | Virtualized table with sorting, selection, resizing, reordering, editing and async loading |
| Shader Background | `BeuiShaderBackground` | 21 GPU shader backgrounds (mesh, grain, warp, waves, voronoi…) |
| Cylinder Carousel | `BeuiCylinderCarousel` | Items line the inside of a cylinder; drag or scroll with springy snap |
| Loader | `BeuiLoader` | Loading indicator with seventeen variants from one size prop |
| Dropdown Menu ✨ | `BeuiDropdownMenu` | Menu button with items, checkbox and radio rows, and submenus |
| Arc Dock ✨ | `BeuiArcDock` | Navigation bar with a raised center button that fans out three quick actions |
| Volvelle ✨ | `BeuiVolvelle` | Radial menu with a second ring of actions past each item |
| Particle Morph ✨ | `BeuiParticleMorph` | Word or icon made of dots that fly into the next shape |
| Text Morph ✨ | `BeuiTextMorph` | Text whose shared letters glide to their new places |
| Before After Slider ✨ | `BeuiBeforeAfterSlider` | Two layers compared across a divider that bends as you drag |
| QR Code ✨ | `BeuiQrCode` | QR code that draws itself in, in four styles |
| Split Flap ✨ | `BeuiSplitFlap` | Departures-board text that flips from letter to letter |
| Wave Reveal ✨ | `BeuiWaveReveal` | A wave that carries the next screen in from the button you pressed |
| Micro Interactions ✨ | `BeuiLikeButton`, `BeuiCopyButton`, `BeuiStarRating`, `BeuiReactionPicker`, … | 27 small animated controls: like, bookmark, follow, upvote, copy, send, share, notification bell, poll and more |


### Blocks — composed patterns

| Block | Widget | What it does |
| --- | --- | --- |
| Infinite Masonry | `BeuiInfiniteMasonry` | Masonry grid that lazily appends tiles as you scroll |
| Notification Stack | `BeuiNotificationStack` | Collapsed notification stack that expands with layout-aware motion |
| Project Folder | `BeuiProjectFolder` | Folder that fans file previews on hover or focus, then morphs into an overlay grid |
| Card Folder | `BeuiCardFolder` | Landscape card tucked in a stitched purse pocket, with DigitSwap details |
| Fixtures | `BeuiKnockoutBracket`, `BeuiKnockoutWheel` | Tournament fixtures: a paging knockout bracket and a wheel around the champion |
| Availability Scheduler | `BeuiAvailabilityScheduler` | Weekly availability grid with per-day time ranges |
| Multi-chain Swap | `BeuiMultiChainSwap` | Token swap card with chain switching and an animated quote |
| Dynamic Island | `BeuiDynamicIsland` | iOS-style island that morphs between compact and expanded views |
| Command Palette | `BeuiCommandPalette` | ⌘K palette with fuzzy search and spring-animated results |
| Morphing Search | `BeuiMorphingSearch`, `BeuiMorphingSearchChips` | Search field or icon that morphs into results, plus a chip search bar (`morphing-search-chips`) |
| Expandable Action Bar | `BeuiExpandableActionBar` | Icon rail whose segments expand to reveal a label on hover |
| Overflow Actions | `BeuiOverflowActions` | Primary actions with an overflow that fans out from a ⋯ toggle |
| Expandable Tabs | `BeuiExpandableTabs` | Icon tabs where the active tab expands to show its label |
| Morphing Tabs | `BeuiMorphingTabs` | Reorderable tabs whose selected item grows into a cream content surface |
| Swipeable List | `BeuiSwipeableList` | List rows with spring-backed swipe-to-reveal actions |
| File Upload | `BeuiAttachmentUpload`, `BeuiFileUpload` | Attachment workspace plus a progress queue with retry and removal |
| Prediction Market | `BeuiPredictionMarketCard`, `BeuiPredictionMarket` | Listing cards with percent-to-Yes/No odds pills and bookmarks, plus a trade ticket |
| Plinko | `BeuiPlinko` | Plinko board with animated balls, peg flashes and payouts |
| Card Dealer | `BeuiCardDealer` | Card table with a deck, a fanned hand and a discard pile |
| Wallet Card | `BeuiWalletCard` | Wallet card with an account switcher and morphing search |
| OTP Input | `BeuiOtpInput` | One-time-code field with per-cell focus and a success check |
| Sign Up Form | `BeuiSignUpForm` | Registration form with punish-late errors, strength meter, and stateful submit |
| Bloom Menu | `BeuiBloomMenu` | Radial action menu that blooms open from a floating trigger |
| Feedback Widget | `BeuiFeedbackWidget` | Feedback popover that retains rejected submissions, clears drafts on close and morphs to a success state |
| Mines | `BeuiMines` | Mines board with payout readouts and a cash-out flow |
| 404 / Not Found | `BeuiNotFoundGlitch`, `…Magnetic`, `…Spotlight`, `…Stacked`, `…Terminal` | Five expressive 404 treatments |
| Bookshelf ✨ | `BeuiBookshelf` | Shelf of books: tap one to pull it out and turn its cover to face you |
| Swipe Deck ✨ | `BeuiSwipeDeck` | Card deck you swipe left or right to decide |
| Liquid Action Menu ✨ | `BeuiLiquidActionMenu` | Actions that drip out of a round trigger |
| Flight Seat Map ✨ | `BeuiFlightSeatMap` | Cabin map for choosing seats |
| Crash ✨ | `BeuiCrash`, `BeuiCrashBalloon`, `BeuiCrashTower` | Rising-multiplier game with a cash-out, in three designs |
| Slide ✨ | `BeuiSlideGame` | Multiplier reel with bets, auto play and a history |

### AI Agents — conversational and agent-reasoning interfaces

| Component | Widget(s) | What it does |
| --- | --- | --- |
| Prompt Input | `BeuiPromptInput` | Auto-growing composer with attachment chips, a keyboarded model picker and animated send/stop |
| Message | `BeuiMessage` | Primitives for rows, avatars, metadata, live markers and an opt-in mount-only pop-up |
| Message Bubble | `BeuiMessageBubble` | Conversational surface with tones, alignment, grouping and expandable content |
| Message Scroller | `BeuiMessageScroller` | Viewport that follows streamed output, releases when the reader scrolls away, and offers a jump-to-latest pill |
| Streaming Response | `BeuiStreamingResponse` | Response surface with completion actions, a visible failed state and a stopped/continue path |
| Image Generation | `BeuiImageGeneration` | Queued → refining → complete image surface with determinate progress and cancel |
| Citations | `BeuiCitations` | Inline markers plus a collapsible, progressively rendered reference list |
| Agent Loading States | `BeuiThinkingShimmer`, `BeuiAgentProgress`, `BeuiReasoningText` | Shimmering status text, live progress and cycling reasoning phrases |
| Todo List | `BeuiTodoList` | Collapsible task plan with morphing status marks and a completion count |
| Agent Activity | `BeuiAgentActivity` | One adaptive stream for reasoning, searches, tool calls and traces — including failed and cancelled runs |
| Tool Result | `BeuiToolResult` | Execution disclosure for terminal or request output that collapses when done |
| Code Block | `BeuiCodeBlock` | Highlighted code that stays stable while streaming, with copy feedback |
| File Diff | `BeuiFileDiff` | Change disclosure with wrap or horizontal scroll, hunk-gap markers and live counts |
| Tool Approval | `BeuiToolApproval` | Permission card: allow once, remember access, or deny — with a destructive severity tier |
| Approval Card | `BeuiApprovalCard` | Human-in-the-loop surface for approvals, questions, and compact-to-expanded proposals |
| AI Sidebar | `BeuiAiSidebar` | Workspace sidebar for folders, projects, files and bookmarks with inline rename |
| Chat App | `BeuiChatApp` | A complete conversation workspace composing the widgets above, with a responsive sidebar |
| Voice Orb | `BeuiVoiceOrb` | Breathing liquid voice visualization with custom pigments, a voice-reactive silhouette, and a `size` override |
| Voice Note ✨ | `BeuiVoiceNote` | Mic button that opens into a recording bar with a live waveform |
| Context Meter ✨ | `BeuiContextMeter` | How full the model's context is, by segment |
| Agent Theme | — | Gallery route that installs a custom `BeuiAgentTheme` on the real widgets |

### Charts — animated data visualizations

The family arrived in 3.0.0.

| Chart | Widget(s) | What it does |
| --- | --- | --- |
| Dot Histogram ✨ | `BeuiDotHistogram` | Every event as one dot; drag to select a range and see it by year |
| Line Chart | `BeuiLineChart`, `BeuiLineChartPlot`, `BeuiLineChartTooltip` | Multi-series line or area chart with a crosshair inspector |
| Bar Chart | `BeuiBarChart`, `BeuiBarChartPlot`, `BeuiBarChartLegend` | Grouped or stacked bars, vertical or horizontal, with sorting |
| Sparkline | `BeuiSparkline` | Compact trend line with a live value, optional delta and sample inspection |
| Sankey Chart | `BeuiSankeyChart`, `BeuiSankeyData`, `BeuiSankeyNode`, `BeuiSankeyLink` | Weighted flows between stages that draw in and morph with the data |
| Treemap | `BeuiTreemap`, `BeuiTreemapPlot`, `BeuiTreemapTooltip`, `BeuiTreemapLegend` | Proportional tiles that morph with the data, with value and share tooltips |
| Candlestick Chart | `BeuiCandlestickChart`, `BeuiCandlestickPlot`, `BeuiCandlestickLegend` | OHLC candles with a live last price and volume |
| Donut Chart | `BeuiDonutChart`, `BeuiDonutPlot`, `BeuiDonutCenter`, `BeuiDonutLegend` | Round-capped ring with a live center and sweep-in motion |
| Volume Profile | `BeuiVolumeProfile`, `BeuiVolumeProfilePlot`, `BeuiVolumeProfileSummary` | Volume-by-price with POC and a value-area highlight |
| Status Bar | `BeuiStatusBar`, `BeuiStatusBarPlot`, `BeuiStatusBarLegend` | Proportional incident bar with operational / degraded / outage statuses |
| Composition Chart | `BeuiCompositionChart`, `BeuiCompositionPlot`, `BeuiCompositionLegend` | 100% stacked bar or area composition across periods |
| Funnel Chart | `BeuiFunnelChart`, `BeuiFunnelPlot`, `BeuiFunnelSummary` | Conversion funnel with curved morphs and drop-off |
| Liquidity Heatmap | `BeuiLiquidityHeatmap`, `BeuiLiquidityPlot`, `BeuiLiquidityLegend` | Order-book liquidity bands over time with a price trace |
| Bump Chart | `BeuiBumpChart`, `BeuiBumpPlot`, `BeuiBumpLegend` | Ranking bump chart with curved series that break on missing periods |
| Order Book | `BeuiOrderBook`, `BeuiOrderBookSide`, `BeuiOrderBookSpread` | Live bid/ask depth tables, spread, and a balance bar |
| Heat Calendar | `BeuiHeatCalendar`, `BeuiHeatCalendarGrid`, `BeuiHeatCalendarLegend` | GitHub-style contribution heatmap with range selection and filter fade |
| Returns Calendar | `BeuiReturnsCalendar`, `BeuiReturnsCalendarGrid` | Monthly returns grid with gain/loss tint and compounded totals |
| Price Target Fan | `BeuiPriceTargetFan`, `BeuiPriceTargetPlot`, `BeuiPriceTargetTooltip` | High/mean/low target fan over a history path |

Also exported as standalone primitives: `BeuiMagnetic` (cursor-follow pull) and the `BeuiOverlay` foundation.

## Theming

Three layers, installed once on [ThemeData](https://api.flutter.dev/flutter/material/ThemeData-class.html). Ordinary widgets then pick the values up — no per-component style wrappers.

| Layer | Owns | Install |
| --- | --- | --- |
| `ThemeData.fontFamily` / `BeuiTextTheme` | Global sans/mono **family names** and Material letter-spacing normalisation. The package ships no font files. | `ThemeData(fontFamily: 'General Sans')` plus `BeuiTextTheme.trackingNormal(...)` |
| `BeuiColors` | Palette: core tokens, brand themes, `BeuiGlass`, and `focusRing` (WCAG 2.2 3:1 non-text contrast). Not typography, radii, or spacing. | `extensions: [BeuiColors.of(theme, brightness)]` |
| `BeuiAgentTheme` | AI-agent **semantics**: type roles, bubble/card radii, conversation spacing, borders, optional glass cards, default icons, status palettes, and localizable `BeuiAgentStrings`. | `extensions: [BeuiAgentTheme(...)]` — omit it and widgets use source-fidelity defaults |

```dart
ThemeData(
  fontFamily: 'General Sans',
  extensions: [
    BeuiColors.of(BeuiColorTheme.green, Brightness.light).copyWith(
      primary: Color(0xFF3D6B2F),
    ),
    BeuiAgentTheme(
      shapes: BeuiAgentShapes(
        userBubble: BorderRadius.circular(20),
        assistantBubble: BorderRadius.circular(12),
        card: BorderRadius.circular(18),
      ),
      layout: BeuiAgentLayout(
        turnSpacing: 12,
        bubblePadding: EdgeInsets.fromLTRB(12, 8, 12, 8),
      ),
      icons: BeuiAgentIcons(edit: Icons.edit_outlined),
    ),
  ],
);

BeuiMessageBubble(
  child: BeuiMessageBubbleContent(child: Text('Ship it?')),
);
BeuiApprovalCard(
  title: 'Deploy to production',
  compactChild: Text('3 services changed'),
  expandedChild: Text('api, web and worker'), // compact-to-expanded; omit to keep the 1.0.0 API
);
BeuiToolResult(
  tool: 'bash',
  title: 'Run tests',
  status: BeuiToolResultStatus.success,
  child: Text('All tests passed'),
);
```

`BeuiColors` is a `ThemeExtension` ported from the source's design tokens. Read colors in your own widgets the same way components do:

```dart
final colors = BeuiColors.resolve(context);
Container(color: colors.card /* colors.foreground, .primary, .border, .muted, … */);
```

**11 color themes**, each valid in light and dark — resolve with `BeuiColors.of(theme, brightness)`:

`Mono` (neutral base) · `Violet` · `Blue` · `Green` · `Amber` · `Blood Orange` · `Rose` · `Red` · `Teal` · `Indigo` · `Lime`

Each `BeuiColorTheme` value carries picker metadata (`name`, `slug`, `swatch`) for building a theme switcher. Overlay surfaces use a dedicated frosted-glass tier (`BeuiGlass`) with the source's 20px backdrop blur.

Agent widgets that previously hard-coded `text-sm` / `rounded-2xl` / Lucide defaults now resolve those from `BeuiAgentTheme.of(context)`, which falls back to the same numbers and glyphs when the extension is missing. See the **Agent Theme** gallery route for a live custom palette, radii, icons, and an expandable approval card:

![Custom BeuiAgentTheme applied to real agent widgets](docs/screenshots/agent-theme.png)

1.2.0 adds two theme roles the audit needed: `BeuiColors.focusRing` (a 3:1 focus halo that paints outside layout, separate from the `ring` hairline) and `BeuiAgentTheme.strings` / `statusLight` / `statusDark` so agent copy and status color can be rethemed or localized without forking a widget.

## Motion system

The whole library speaks one motion language, defined once in `lib/src/tokens/motion.dart` and exported through the barrel:

| Token | Physics | Used for |
| --- | --- | --- |
| `beuiSpringPress` | stiffness 500 · damping 30 · mass 0.6 | Button / tap press feedback |
| `beuiSpringSwap` | stiffness 460 · damping 30 · mass 0.55 | Content swaps (label/icon slots) |
| `beuiSpringPanel` | stiffness 420 · damping 40 · mass 0.5 | Overlay panel entrances (modals, sheets) |
| `beuiSpringLayout` | stiffness 360 · damping 32 · mass 0.6 | Shared-layout glides (pills, indicators) |
| `beuiSpringMouse` | stiffness 200 · damping 15 · mass 0.3 | Cursor-follow physics (magnetic, tilt) |
| `beuiSpringGlide` | stiffness 700 · damping 50 · mass 0.5 | Slider thumb and fill |
| `beuiSpringSnap` | stiffness 700 · damping 60 · mass 1 | Reduced-motion settle |
| `beuiSpringScroll` | stiffness 120 · damping 30 · mass 0.6 | Scroll-linked follow motion |

Plus three easings — `beuiEaseOut`, `beuiEaseInOut`, `beuiEaseDrawer` — and helpers `beuiBlurSigma(px)` (CSS-blur → Flutter sigma) and `motionFor(context, token, isMovement:)` (the reduced-motion resolver).

**Reduced motion:** `motionFor` replaces movement-bearing tokens with movement-free motion while preserving opacity/color transitions. Individual effects can freeze or snap instead; text shimmer holds a static highlight and Number Ticker snaps its digits. See the Motion Guides page in the [live gallery](https://codenameakshay.github.io/beui/).

## Icons

beUI re-exports the [`flutter_lucide`](https://pub.dev/packages/flutter_lucide) icon set (the Flutter equivalent of the source's `lucide-react` glyphs), so defaults in badges, toasts, and the command palette work out of the box — `LucideIcons.*` is available from the barrel.

> **Transitive dependency:** adding `beui` pulls in the Lucide icon font whether or not you use a defaulted icon. Icon props accept the framework-native `IconData` (any glyph) or `Widget` (custom content), so you can override every default without depending on Lucide directly.

## Develop

Uses [FVM](https://fvm.app) (pinned to Flutter stable in `.fvmrc`).

```bash
fvm flutter pub get
fvm flutter analyze          # static analysis + lints
fvm flutter test             # widget + golden tests
fvm flutter test --update-goldens   # regenerate goldens after intentional visual changes
cd example && fvm flutter run       # the component explorer
dart tool/previews.dart record --only switch   # record a widget's GIF (see docs/PREVIEWS.md)
```

Run `fvm flutter analyze && fvm flutter test` before considering work done. See [`CLAUDE.md`](CLAUDE.md) for architecture and conventions, and [`docs/PORTING_SPEC.md`](docs/PORTING_SPEC.md) for the full catalog and the motion-token mapping.

## Credits

A Flutter port of **beUI** by **Saurabh Chauhan** — [beui.dev](https://beui.dev) (`starc007/ui-components`). All component designs and the original motion work are his; this package brings them to Flutter.

## License

MIT — see [`LICENSE`](LICENSE). Both the upstream copyright (Saurabh Chauhan) and the port's copyright are preserved, as the MIT license requires for derivative works.
