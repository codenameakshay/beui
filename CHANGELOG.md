## 4.1.0

This release brings beUI level with the source at commit `a46a947`: four new widgets, and fixes to existing ones.

### New components

* Arc Dock (`BeuiArcDock`): a navigation bar with a raised center button that fans out three quick actions.
* Volvelle (`BeuiVolvelle`): a radial menu that opens from a button. Drag past an item to reach its actions.
* Particle Morph (`BeuiParticleMorph`): a word or icon made of dots that fly into the next shape and scatter from the pointer.
* Dot Histogram (`BeuiDotHistogram`): every event as one dot. Drag to select a range and watch it fly into a timeline by year.

### Improvements

* `BeuiRadioGroup` takes `semanticLabel`, `required`, `invalid` and `error` for screen readers, and `BeuiRadioItem` takes a `focusNode`.
* `BeuiSelect` keeps its panel 8px inside the screen on every side, moves it sideways near an edge, and follows its trigger when the page scrolls or the window resizes.
* `BeuiRangeSlider` and `BeuiInlineSlider` outline the whole track when you reach them with the keyboard. A tap or a drag does not show the outline. Update golden images that show a focused slider.

### Fixes

* The Todo List ring no longer jumps when an item starts, stops or gets a percentage, and the check always draws itself after a spin.
* A label that changes and comes straight back, in Action Swap or a stateful button, goes on from where its letters are.
* Screen readers can now read the data table of Line and Bar charts. It was missing from the accessibility tree.

## 4.0.0

This release brings beUI level with the source at commit `2a02046`: more than 40 new widgets, sounds, translations, and an update to almost every existing one.

### Compatibility changes

* Text parameters that had an English default are now nullable, and null means "use the translated default". Code that passes them is unaffected. Code that reads them back, such as `BeuiPagination.semanticLabel`, now gets a `String?`.
* `BeuiButton` no longer grows on hover, and presses to 0.97 instead of 0.93. Pass `enableHoverScale: true` and `pressScale: 0.93` for the old feel. Icon buttons are now round.
* `BeuiExpandingArrowButton` uses the theme's primary colors instead of lime on black. Pass `accentColor` and `backgroundColor` to keep the old look.
* `BeuiPredictionMarketCard` reports `no` for a card's second and fourth outcomes, as the source does.
* `BeuiColorPicker` hides the eyedropper unless you handle it, because Flutter has no system eyedropper.
* `BeuiFileUpload` has the source's new default copy, and the message scroller's jump button no longer shows a count.
* `BeuiProjectFolder.itemLabel` has no default. Leave it out to get the translatable `{count} files`.
* `BeuiMorphingSearch` no longer blurs the page behind it, and its panel keeps one height while a query narrows the list.
* `BeuiTimeline` cards no longer lift on hover, which the source never did.
* On touch, the first tap on `BeuiExpandableActionBar` now opens its labels and the second one acts, as in the source. Pass `expandOnHover: false` to make every tap act.
* `BeuiTabs` without a width limit, such as in a `Row`, is as wide as its tabs instead of 448px.
* Every blur is as strong as on beui.dev, which for most is about twice what it was. `beuiBlurSigma` now returns the CSS length unchanged instead of half of it. `BeuiOverlay.barrierBlur` is unchanged: it is the sigma. `BeuiScrollReveal.blur`, `BeuiTextReveal.blur` and `BeuiGlass.blur` keep their numbers and now blur by that many pixels, as CSS does.
* `BeuiPopover` and `BeuiMorphPopover` draw their panel over the whole app, as the source does. A parent that clips no longer cuts the panel, and controls in it take taps.
* Many radii, weights and paddings changed with the source. Update golden images that contain beUI widgets.

### Translations

* Add `BeuiLocaleProvider`. Give it your strings once and every widget below it uses them. Pass `labels` to a single widget to override that one. The defaults are public maps, such as `beuiPaginationMessages`, so you can see what there is to translate.

### Sounds

* Add optional interface sounds, off by default. Pass `sound: true` to a widget that has them, and mute them app-wide with `BeuiSoundProvider`. They are generated in code, so the package still ships no audio files.

### New components

* Dropdown Menu, Text Morph, Before After Slider, QR Code, Split Flap, Wave Reveal, Bookshelf, Swipe Deck, Liquid Action Menu and Flight Seat Map.
* Agents: Context Meter and Voice Note.
* Casino: Crash in three designs, and Slide.
* Micro interactions: like, bookmark, follow, upvote, clap, pin, copy, download, delete, resend, send, refresh, share, add to cart, star rating, reaction picker, password reveal, task check, back to top, lock, mute, notification bell, message status, poll vote, status icon, confetti and click burst.

### Accessibility

* Many more controls work from the keyboard. Expandable Tabs, the 404 pages, Theme Toggle and most of the multi-chain swap card took only taps before.
* Focus rings show for the keyboard only, and no longer stay on something you clicked. Hover styles keep working after a touch, on devices that have both.
* Screen readers can now read pop-up windows that have no anchor, such as modals and the command palette. They were missing from the accessibility tree.
* Every control a screen reader stops on has a name. Many had a second, silent stop around them.
* Table checkboxes, chart legends, the order book, the resend cooldown and the sidebar rename field say what the source says.
* The veil behind a Crash result is a real button: Enter or Space hides the result.
* A screen reader can finish `BeuiHoldActionButton`: its long press holds the button for the whole time.
* Screen readers can type a one-time code, and a masked code is no longer read out. Animated Sidebar rows work from the keyboard.
* Dock items, Overflow Actions and `BeuiScrollTo` work from the keyboard. `BeuiScrollTo` takes a `semanticLabel`.
* A tooltip no longer adds an unnamed target around its control on touch devices.
* Status changes are announced. Several live regions wrapped an empty box, which Flutter drops.
* Labels grow with the system text size in many more places instead of being cut off.

### Fixes

* AI Sidebar rows, treemap tiles, Sankey nodes and Returns Calendar cells no longer show the keyboard focus outline when you click or hover them.
* An off-canvas Animated Sidebar slides out at full width, as in the source, instead of squeezing its content.
* Buttons and fields inside an open `BeuiPopover` or `BeuiMorphPopover` take taps, and widgets placed after a popover no longer cover its panel.
* Gooey shapes have smooth edges on iOS and Android, where they were blocky or broken into dashes.
* Table and the Mines mini map no longer leave a gap the size of the phone's status bar, and table cells and headers stay on one line.
* On a phone, Overflow Actions keeps its close button in reach, Bloom Menu opens at full width, and Breadcrumb's menu stays on the screen.
* On a phone, Heat Calendar, Approval Card, Streaming Response sources, Code Block and Treemap fit narrow layouts, and Tilt Card shows no stray glare.
* VoiceOver no longer reads live toggles as dimmed, or a tooltip that repeats its control's name twice.
* Overlays keep their fades when the system's "remove animations" setting is on.
* Pagination keeps page numbers of any length on one line, on a phone too.
* The letter-by-letter loading text no longer reports a layout overflow when its line is taller than the letters.
* The adaptive stepper, gooey popover and liquid action menu draw clean round shapes instead of hard-edged crosses.
* The availability scheduler's menus open upward near the bottom of the screen.
* The arc picker's labels pivot at the bracket, and both brackets stay in view.
* The expanding arrow button no longer grows to the width of its parent on hover.
* The slide button's fill, label and icon travel with the thumb when you let go early.
* The 404 spotlight follows the pointer.
* The arc picker's outer labels fade out instead of being cut off.
* Keyboard focus draws an outline on see-through controls instead of filling them with color: the arc picker, collapsible headers, donut legend rows, Sankey nodes, ghost and outline buttons, checkboxes, radios, switches and the compact select.
* Heat Calendar drops its first month label when the next one starts beside it, so the two no longer run together.
* `BeuiTextScramble` no longer crashes when its text changes a second time.
* The multi-chain swap shows the right dollar value from 1,000 up, and the wallet card no longer prints `$9.999` as `$9.100`.
* Numbers, tickers and morphing Latin text keep their order in right-to-left layouts.
* The arrows of a scrolling tab list work under reduced motion.
* The message scroller lets go when you scroll up during a fast stream, opens at the end of long lazy chats, and counts only new messages as unread. Its scroll keys work.
* The chat app keeps the draft and focus when the keyboard opens or the window is resized.
* AI Sidebar rows select at once on a tap, and a failed move or rename no longer undoes other edits.
* A press on an approval question that is leaving no longer answers the next one, and a held Enter cannot approve a tool twice.
* Prompt Input shows the whole last line of a longer prompt, where the source cuts the bottoms off its letters.
* On a phone, the on-screen keyboard no longer covers Prompt Input's send button and model picker.
* The Tool Approval badge moves under the tool's name in a very narrow card, instead of wrapping, and a parameter's value takes a line of its own under its label.
* Prompt Input grows with large text, and follows a parent that changes or refuses an edit.
* Bottom Sheet and the modals stay above the on-screen keyboard inside a `Scaffold`.
* Long lists in Select, Dropdown Menu and Context Menu scroll instead of running off the screen, and the arrow keys keep the active row in view.
* Color Picker keeps the hue of grays and the saturation of black, and its arrow keys work on dark colors.
* Multi Select's search field shares the line with the chips when there is room.
* Content in Expandable Tabs and Morphing Modal keeps its state while it arrives and leaves. It used to start over when the blur ended.
* Tabs, Morphing Tabs and the wheel and arc pickers no longer crash when items are removed.
* The timeline follows a drag exactly, keeps a flick's speed, and moves with a sideways wheel or trackpad. Screen readers can activate its cards.
* Avatars keep the ring that separates them when they show a photo.
* A reduced-motion marquee can be scrolled by hand.
* The number ticker keeps trailing zeros with a translated number format.

## 3.1.0

beUI 3.1.0 adds Avatar Group, Pagination, three blocks and three charts, and aligns more widgets with the source.

### Compatibility changes

* beUI now depends on `file_selector` and `super_drag_and_drop` for File Upload and Attachment Upload, and directly on `web` for browser APIs. `super_drag_and_drop` builds native code: Android apps need `minSdkVersion 23` and the NDK, which the first build downloads if it is missing. On the other platforms it downloads precompiled binaries, unless Rust is installed. See its [setup notes](https://pub.dev/packages/super_drag_and_drop).
* `flutter_lucide` is capped below 1.64.0, because 1.64.0 removes glyphs that beUI uses.
* Three Agents defaults now match the source. `BeuiMessage.animateIn` and `BeuiMessageBubble.animateIn` default to `false`, and an uncontrolled `BeuiToolApproval` starts closed. To keep the old behavior, pass `animateIn: true` or `defaultOpen: true`.
* Chart readouts use the source number format, so a value shows as `100`, not `100.00`. Donut, Price Target Fan and Returns Calendar render differently to match the source. The Price Target Fan host now sizes to its content.

### Components

* Add `BeuiAvatarGroup` (with `BeuiAvatar`, member models and controlled expansion) and `BeuiPagination`, including `beuiPaginationRange`, range item types, and `getHref` / `linkBuilder` hooks for consumer-owned navigation.
* `BeuiAdaptiveStepperValue.builder` accepts decorative content for the clamped value; `BeuiAdaptiveStepper.formatValueText` controls its spoken text. Step calculations stay finite near the `double` limit. Number Ticker adds `decimals` and `formatNumber`; the legacy integer `format` callback remains supported.
* `BeuiTextShimmer.child` shimmers rich content.
* Select and Animated Sidebar match the source more closely. Tooltip anchors in overlay space and supports external anchors.
* Pagination places its indicator correctly in right-to-left layouts.

### Blocks

* Add Card Dealer (`BeuiCardDealer`), Mines (`BeuiMines`) and Plinko (`BeuiPlinko`), with gallery routes. Card Dealer exports its card contract and zone enum. Mines exports `MinesRound`, result types and multiplier helpers; Plinko exports `BeuiPlinkoValue` and `beuiPlinkoSlots`.
* File Upload and Attachment Upload use the platform file picker and desktop/web drag and drop. Both expose `onFilesAdded`, `accept`, `multiple`, `enableDrop` and `onAcquisitionError`; `onBrowse` exclusively replaces the picker, not drops. `BeuiUploadFile` provides lazy byte and stream reads. Attachment Upload adds `onFilesRejected` and bounded, cancellable previews. Rejected files no longer count toward `maxFiles`. Upload transport remains the consumer's responsibility.
* Bloom Menu ignores selections during its exit. Notification Stack keeps one tab stop per item. Infinite Masonry mounts the visible and overscan window, with `overscan` separate from load-ahead `prefetch` and optional `estimateSize` for lane assignment. Morphing Search Chips keeps recents in browser storage on the web.

### Agents

* Citations accept an item `icon` and an accessible marker `label`. Each marker is one focusable button, and markers drop stale numbers when the list empties.
* `BeuiThinkingShimmer.child` shimmers rich content.

### Charts

* Add `BeuiLineChart`, `BeuiBarChart` and `BeuiSparkline` on shared internal XY geometry and inspection helpers. Line and Bar export plot, tooltip, legend and series APIs. Line supports line/area variants, interpolation, explicit domains and loading status; Bar supports grouped/stacked layouts, orientation and sorting.
* CSS color literals parse without throwing. Stacked bar totals and bar lengths stay finite near the `double` limit.

### Fixes

* Streaming Response shows one retry control on error. The error notice's labelled Retry replaces the action-row retry icon, so `showActions: false` is no longer needed to avoid a duplicate. Errors without copy or sources no longer leave an empty actions footer. Complete and stopped responses keep the row icon.
* Prompt Input's model picker no longer clips its label and border in the 32px footer. It uses the new `BeuiSelectVariant.compact` trigger, matching the source's borderless 32px picker with a 12px label and a 208px panel.

## 3.0.0

beUI 3.0.0 integrates the remaining v3 catalog families into one package:
motion components, blocks, agents, and charts.

### Compatibility changes

* Prediction Market odds callbacks now report `side: "yes"` for every row, including rows displaying No, matching the source preview. The callback signature is unchanged.
* Feedback rejects empty or whitespace-only submissions. Closing discards the draft and selected sentiment; a rejected submission keeps the draft for retry.
* `BeuiTextTheme` defaults now name Geist and Geist Mono. Consumers must provide those fonts; the package still bundles no font assets.
* The minimum Flutter version is now 3.44.2 (was 3.44.0).

### Components

* Port Timeline, Animated Alert, Collapsible, Aspect Ratio, Arc Picker, Sortable List, Image Viewer, Date Range Picker, Card, Color Picker, Color Selector, Breadcrumb, Expandable Control, Adaptive Stepper, Combobox, Multi Select and File Tree.
* Add `BeuiMetallicButton`, `BeuiTextScramble`, `BeuiDigitSwap` and `BeuiInlineSlider`.
* Tabs gain optional icons (`always` / `selected`) plus overflow chevrons; tooltip gains arrow, align, disabled, `BeuiTooltipProvider`, `followCursor` and collision-aware flip.
* Color Selector selection ring hugs the active swatch in the swatch color; Adaptive Stepper rest actions paint circular surfaces and hover with muted; Digit Swap gallery Animate control is compact under the digits.
* Input gains `reserveErrorLine` so validation does not shift nearby content.
* Table gallery adds editable and async bands (`onCellEdit`, `onEndReached`).
* Reorder the motion gallery to match beui.dev (New first, then All).
* Table gains opt-in intrinsic sizing (`BeuiTableSizing`, `BeuiTableIntrinsicSample`). It also keeps collapsed grid geometry, menus, native keyboard input and the initial drag displacement.
* Tooltip supports controlled external anchors and keeps focus and dismissal correct when assistive technology activates it.
* Availability Scheduler's copy menu works from the keyboard: arrow keys move, Space toggles a day, and a disabled Apply never activates the schedule behind it.
* Range sliders match the source's pointer and keyboard input, and disabled wave and bubble sliders ignore drags.
* Number Ticker measures source digit slots and text baselines. Checkbox wraps long labels within the available width.
* Fix stale component lifecycle and gesture-release state, reduced-motion geometry, Alert exit continuity, Card gallery control names, Number gallery overflow, and Image Viewer demo opening.

### Blocks

* Project Folder (`BeuiProjectFolder`) — file fan on hover/focus that morphs into a focus-managed overlay grid; folder rotateX springs with the fan.
* Card Folder (`BeuiCardFolder`) — landscape card in a stitched purse pocket, with DigitSwap details and an optional overflow action.
* Morphing Search (`BeuiMorphingSearch`, `BeuiMorphingSearchChips`) — field or icon that morphs into results, plus a chip search bar with recents. The docked bar stays hittable while recents are open. Gallery slug `morphing-search-chips` isolates Chip Search.
* Morphing Tabs (`BeuiMorphingTabs`) — reorderable tabs whose selected item grows into a cream content surface on charcoal chrome (`#292929` / `#fafaf8`). Inactive tabs pack left with a hover fill.
* Sign Up Form (`BeuiSignUpForm`) — composed registration with punish-late field errors, strength meter, and a stateful submit.
* Prediction Market cards (`BeuiPredictionMarketCard`) — listing cards with a single odds pill (percent at rest, Yes/No on hover), payout multipliers, volume sparkline, and bookmarks, stacked with the existing trade ticket. Gallery slug `prediction-market-card` isolates the listing.
* Gallery order now matches beui.dev/components/blocks (Fixtures title; File Upload and Prediction Market stack their install targets).

### Agents

* `BeuiVoiceOrb` — breathing liquid voice visualization with flowing
  highlights, custom pigments, a voice-reactive silhouette, a caller-owned
  analyser, offscreen pause, a reduced-motion freeze, and a `size` override
  (default `w-64` / 256; the live preview uses `sm:w-72` / 288).
* Approval Card and its Input fields match the source's badge, counter and placeholder styles. File Diff keeps single-line diffs on narrow views.
* Gallery order now matches the source agents page clusters, then extras
  (AI Sidebar, Chat App, Voice Orb, Agent Theme).

### Charts

* Chart tooltip numeric labels use `BeuiChartTicker` for digit animation.
* `BeuiSankeyChart` — weighted flows between stages that draw in and morph with the data, with hover and keyboard inspection.
* `BeuiTreemap` — order-preserving binary tiles that spring to new sizes, with path tooltips and a group legend.
* `BeuiCandlestickChart` — OHLC candles with a live last price, volume, and keyboard inspection.
* `BeuiDonutChart` — round-capped ring with a live center, legend, and sweep-in motion.
* `BeuiVolumeProfile` — volume-by-price bins with POC and a value-area highlight.
* `BeuiStatusBar` — proportional incident bar with operational / degraded / outage statuses.
* `BeuiCompositionChart` — 100% stacked bar or area composition across periods.
* `BeuiFunnelChart` — conversion funnel with curved morphs and drop-off tooltips.
* `BeuiLiquidityHeatmap` — order-book liquidity bands over time with a cubic price trace through adjacent row centers.
* `BeuiBumpChart` — ranking bump chart with curved series that break on missing periods.
* `BeuiOrderBook` — live bid/ask depth tables, spread, and a balance bar; rest depth bars fill the row height.
* `BeuiHeatCalendar` — GitHub-style contribution heatmap with range selection; filtered cells fade; 16-week legends place the date range opposite less/more.
* `BeuiReturnsCalendar` — monthly returns grid with gain/loss tint and compounded totals; month labels use JS `Math.round`.
* `BeuiPriceTargetFan` — high/mean/low target fan over a history path.

### Known issues

* Combobox can lose the first characters typed into its search field on Flutter web. The cause is in the Flutter engine: it attaches text-editing listeners after the first input arrives. No safe fix is available yet.

## 2.0.0

Codebase slop audit. No component was redesigned; this release removes
duplication, dead code, and process residue that accumulated across the
1.x agent passes, and fixes the bugs found on the way. It is a major
because the dead and deprecated API below is deleted rather than kept.

### Removed (breaking)

* `beuiSidebarCanContain` (use `BeuiSidebarResource.canContain`) and
  `citationTargetId`.
* `BeuiGlass.strongBg`, `thinBg`, `strongBlur`, `thinBlur` — no component
  rendered them; `bg`, `border` and `blur` remain.
* `BeuiAgentLayout.density` and `BeuiAgentDensity` — no component branched
  on them; `BeuiAgentTheme.compact` still tightens the spacing tokens.
* The 1.x compatibility slots `BeuiCodeBlock.filenameNode`,
  `BeuiFileDiff.fileNode` and `BeuiPreviewRailStyle.trackExtent`; use
  `filename`/`filenameWidget`, `file`/`fileWidget` and `itemSize`.
* The widget-test key constants for the animated, AI and bounce sidebars
  are no longer exported from the barrel; they are `@visibleForTesting`
  internals.

### Fixed

* A fresh `pub get` no longer fails to compile: `flutter_lucide` renamed
  `trash_2` to `trash` in 1.41 and `rotate_ccw_clock` only exists from
  1.31, so the lower bound is now `>=1.41.0` and the glyph is renamed.
* `BeuiAgentTheme.decorateCard` passed the glass palette's 20px CSS radius
  straight in as a Gaussian sigma, rendering at twice the source blur.
* A `MaterialApp` without the `BeuiColors` extension no longer throws in
  36 components, and two components no longer fall back to the light
  palette in dark mode: every lookup goes through `BeuiColors.resolve`.
* `BeuiRangeSlider` adopts the shared slider state, so a range whose max
  is not a step multiple can reach it, fractional steps stop leaking
  float dust, and its semantics gain increase/decrease actions.
* `BeuiAttachmentUpload`: cancelling or removing a row mid-transfer no
  longer flips it to "Upload complete" when the simulated timer fires.
* `BeuiContextMenu` no longer throws from `num.clamp` on viewports
  narrower than the panel; its remeasure loop is capped.
* `BeuiPopover`'s hover-close delay is cancelled on re-hover and dispose.
* `BeuiPreviewRail`'s two-tap touch preview no longer resets itself on an
  unrelated rebuild.
* `BeuiPromptInput` re-measures when `maxRows` changes.
* `BeuiShaderBackground` discards a program that finished loading after
  the variant changed, and disposes superseded shaders and the noise codec.
* `BeuiAnimatedSidebar` honours a custom `width` in the offcanvas box;
  two `AnimatedOpacity` wrappers that could never animate are gone.
* `BeuiExpandingArrowButton` no longer allocates a `CurvedAnimation` per
  frame per chevron or wraps its reveal in a dead `TweenAnimationBuilder`.
* Availability scheduler's time select no longer leaks a
  `ScrollController` per overlay rebuild.
* Cascade text (`BeuiTextCascade`, stateful button, action swap, loading
  states) animates grapheme clusters instead of UTF-16 code units.
* Six hand-rolled focus borders use `BeuiFocusRing`, so focusing no
  longer shifts layout and the ring meets 3:1 contrast.

### Added

* `BeuiColors.resolve(context)`; `beuiSpringSnap` and `beuiSpringScroll`
  motion tokens.
* `BeuiAiSidebar.onRenameError`, `BeuiFeedbackWidget.onSubmitError`
  (errors were previously swallowed); `BeuiMultiChainSwap.networkFee`,
  `slippage`, `eta` (previously hardcoded literals).
* `BeuiAgentIcons.externalLink` now reaches the citation and attachment
  link glyphs.
* Widget tests for `BeuiMagnetic` and `BeuiParallax`.

### Internal

* Shared helpers replace per-file copies: cascade text, disclosure
  chevron, ring spinner, streaming status icon, glyph scramble, shake
  interpolator, thousands grouping and address truncation; `lerpDouble`,
  `listEquals`, `num.clamp`, `Curves.*` and `math.pi` replace hand-rolled
  equivalents; every blur routes through `beuiBlurSigma`.
* Dead parameters, fields, branches and the test-only probe shader are
  gone; comments no longer cite internal audit ticket ids.
* `test/support.dart` owns the themed test app, blur probe, frame pump
  and contrast math; ~110 tautological or build-only tests are deleted
  and the shader tests now assert the shader's own paint.
* The gallery's 14-in-one `core_demos.dart` is split per catalog slug
  (which fixes the Code tab's source paths), with one shared replay
  button, section label and pressable control.
* `.pubignore` excludes the example's platform folders and fonts.
* Reduced-motion token swaps route through `motionFor` (95 call sites);
  the bare `MediaQuery.disableAnimationsOf` reads that remain gate
  non-motion decisions (whether to mount a transform, blur or ticker).
  `BeuiAgentDisclosureInternal.reduce` is optional and defaults to the
  ambient value.
* A table-driven test guards every field of the eleven theme value types
  against a wrong `??` in `copyWith`, a field missing from `==`, or a
  swapped pair in `lerp`.
* Fifty test files build their app through `beuiTestApp` instead of a
  private copy of the themed `MaterialApp`.

## 1.2.0

UX-audit remediation across the chat/agent family — 154 audited findings
resolved (docs/UX_AUDIT_AGENT_CHAT_FLOWS.md holds the audit). Almost all API
is additive; the deliberate default changes are listed under "Changed
defaults" below.

### Trust & failure states

* `BeuiToolApproval`: details open by default whenever parameters exist; a
  `severity` tier (`normal`/`elevated`/`destructive`) that re-weights the
  actions for irreversible commands (warning glyph, tinted border, Deny
  promoted, Always-allow suppressed); `expired`/`timedOut` statuses; `grant`
  records once-vs-always and an `onRevoke` affordance for standing grants;
  the action row can no longer double-fire during its exit.
* `BeuiStreamingResponse`: `error` is now visibly failed (destructive notice
  + retry) instead of pixel-identical to `complete`; new `stopped` status with
  a Continue affordance.
* `BeuiAgentActivity`: `failed`/`cancelled` statuses — a crashed run no longer
  summarizes as success.
* `BeuiImageGeneration`: determinate `progress` hairline and `onCancel`.

### Keyboard & screen readers

* Full keyboard contracts (focus, Enter/Space, Esc, visible focus ring) for:
  tool-approval actions, the composer's `+` menu and model picker,
  `BeuiFileUpload` (dropzone/remove/retry), the feedback widget's trigger and
  close, and sidebar rows (visible focus + selected ≠ hover).
* Esc now dismisses `BeuiOverlay` surfaces even with `trapFocus: false`.
* The transcript announces streamed text through one debounced live region
  (sentence-boundary announcements; `announceText`/`onAnnounce` hooks) instead
  of 3–5 nested regions announcing nothing; terminal outcomes (Failed, Denied,
  Copied, Sent) are announced.
* Focus rings paint outside layout via the new `focusRing` color role
  (≥3:1 in all 22 theme×brightness combos) — focusing no longer shifts
  content.
* 44px minimum hit areas across the family; upload progress announced with
  units and completion.

### Contrast

* Placeholders, tool slugs, metadata, line-number gutters, citation domains,
  and light-mode status badges move from 1.6–3.7:1 to AA-passing values;
  `outline` bubbles get a visible edge; `danger` bubbles gain a leading glyph
  and AA text.

### Composer & uploads

* `BeuiPromptInput`: attachment chip rail (`attachments`, `onAttachmentRemoved`,
  `onAttachmentRetry`, `onSubmitFull` with `BeuiPromptSubmission`), one
  keyboard-driven model picker (`BeuiSelectOption.icon`), viewport-aware menu
  placement, Enter-while-streaming feedback (`onSubmitBlocked`), memoised
  measurement for large pastes.
* Upload components: real `progress` on attachment items, cancel-in-flight
  (`onCancel`) distinct from remove, `maxFileSize` + inline rejection notice,
  seekable audio scrubber (`onSeek`), honest default dropzone copy.
* `BeuiInput`: left-aligned error text (was centered — golden-verified),
  announced errors, label association, shake replay via `errorNonce`, and the
  standard `TextField` pass-throughs (autofill, input action, formatters,
  maxLength, readOnly…).
* `BeuiFeedbackWidget`: drafts survive dismissal, submit validates inline
  instead of disabling, optional sentiment row (`showSentiment`), announced
  and screen-reader-stable success state.

### Reading long/streamed content

* Jump-to-latest pills with unread counts on the message scroller; streaming
  code/diff/tool-result viewports stop yanking the reader to the live edge
  once they scroll away, and capped viewports show a fade + "N more lines".
* `BeuiFileDiff`: wide lines are horizontally scrollable or wrapped
  (`wrap: adaptive` by default) instead of ellipsised; header copy control;
  hunk-gap markers with optional context expansion (`onExpandContext`) and
  change navigation; unified-diff `copyText` default.
* `BeuiMessageScroller.builder` — lazy sliver path for long transcripts.
* `BeuiPreviewRail` works on touch (tap-to-preview, tap-again-to-commit) and
  marks the active destination by default.
* `BeuiChatApp`: responsive `sidebarBreakpoint`, keyboard-inset avoidance,
  bubble width clamped (no more debug assert below 44px).

### Changed defaults (deliberate, audit-driven)

* `BeuiMessage`/`BeuiMessageBubble` `animateIn` now default to true
  (mount-only; streaming updates never replay).
* `BeuiToolApproval.defaultOpen` resolves by `parameters.isNotEmpty`.
* `BeuiPreviewRail.highlightActive` defaults to true.
* `BeuiFileUpload` copy: "Browse files" / drag wording is opt-in
  (`dragAndDrop`) because OS drop needs a consumer plugin.
* `BeuiToolApproval`/`BeuiToolResult` `tool`/`title`/`description`/`meta`
  narrowed from `Object` to typed `String?` + `Widget?` pairs
  (`filename`/`file` likewise on code block and diff, with deprecated
  `*Node` params still accepted).

### Localization

* `BeuiAgentStrings` now covers the full agent family (approval, results,
  activity, todos, streaming actions, jump-to-latest); resolution is
  widget param → theme strings → defaults.

### Theming roles

* New `BeuiColors.focusRing` role — clears WCAG 2.2 SC 1.4.11 (3:1) on all
  11 themes in both brightnesses; `ring` is unchanged and stays for hairline
  borders. Amber and lime cannot clear 3:1 in light mode at any alpha, so
  their focus hue is darkened to 60% oklch lightness.
* New `BeuiAgentTheme.statusLight`/`statusDark` (`BeuiAgentStatusColors`,
  `BeuiAgentStatusPalette`) — agent status color was previously ~50 hardcoded
  literals and could not be rethemed; painted defaults are preserved except
  the AA lift noted under Contrast.

### Fixes

* The package did not compile: `LucideIcons.history` was removed in
  flutter_lucide 1.31.0. Replaced with `rotate_ccw_clock`.
* `BeuiPullToRefresh`: the indicator did not track the finger during the pull
  (frozen at rest until release) — for all users, not only reduced motion.
* Reduced-motion "arrival" fixes: the agent-activity feed, collapsible
  bubbles, todo progress arcs and strikethroughs, disclosure chevrons, and
  the command-palette/context-menu selection highlight now reach their target
  state under `disableAnimations` instead of freezing mid-transition.

### Internal

* One shared syntax highlighter replaces three diverged copies (JSON keys now
  highlight as properties, bash tokenizes positionally, diffs handle `@@`);
  one shared disclosure primitive replaces eight, with a reduced-motion branch
  that keeps an opacity fade instead of hard-cutting.

## 1.1.0

Semantic theming for the AI-agent family, plus compact-to-expanded approval
cards. Default visuals and motion are unchanged: omit `BeuiAgentTheme` and
every agent widget still resolves to the 1.0.0 source-fidelity look.

### Agent theming

* New `BeuiAgentTheme` `ThemeExtension` — typography roles, bubble/card
  radii, conversation spacing, density, borders, optional glass cards, and
  semantic icon slots. Install it next to `BeuiColors`; `ThemeData.fontFamily`
  still owns the typeface.
* AI-agent widgets read those tokens instead of hard-coded source sizes,
  padding, and Lucide defaults. Constructor overrides remain.
* Gallery route **Agent Theme** shows a custom warm-green palette, inherited
  font, radii, density, icons, and an expandable approval card using the real
  widgets.

### Approval card

* Additive compact-to-expanded API: `expanded` / `defaultExpanded` /
  `onExpandedChanged`, `compactChild` / `expandedChild`, `headerAction`.
  Existing call sites are unchanged. Height uses `beuiSpringLayout` and is
  interruptible; reduced motion snaps.

### Compatibility

* Minor release. No required migrations. `BeuiChatApp.borderRadius` and
  `BeuiMessageBubbleContent.maxWidthFactor` are now nullable so the theme can
  supply the default; omitted arguments still resolve to 16 and 0.82.

## 1.0.0

Initial release — a one-to-one Flutter port of beUI v2, built on the
[`motor`](https://pub.dev/packages/motor) motion engine so the source's exact
spring physics carry over. All 72 beui.dev catalog entries across three groups.

A beui.dev page is not always one component: several pages ship multiple
independently-installable widgets, and all of them are covered here.

### Components (motion primitives)

Tilt Card, Button (+ Stateful + Magnetic), Animated CTA Buttons (expanding /
hold / slide), Marquee, Tabs, Switch, Input, Select (+ Morph), Checkbox,
Radio Group, Bottom Sheet, Pull to Refresh, Shared Layout Background,
Bounce Sidebar, Animated Sidebar (sidebar / floating / inset), Preview Rail,
Dock (+ separator-grouped actions), Tooltip, Context Menu, Popover (+ Morph),
Morphing Modal, Center Morph Modal, Text Animation (reveal / shimmer /
cascade / chromatic), Number Animation (count-up + ticker), Animated Badge,
Action Swap (blur / roll / cascade), Animated Toast Stack, Theme Toggle
(rectangle / circle / circle-blur / blinds), Bouncy Accordion, Drawer,
Scroll Animation (smooth scroll / progress / reveal / scroll-to / parallax),
Range Slider (ticked / fluid / wave / bubble / ruler), Wheel Picker, Table,
Shader Background (21 GPU variants), Cylinder Carousel, Loader (17 variants).

### Blocks (composed patterns)

Infinite Masonry, Notification Stack, Fixtures (knockout bracket with
third-place playoff + knockout wheel), Availability Scheduler,
Multi-chain Swap, Dynamic Island, Command Palette, Expandable Action Bar,
Overflow Actions, Expandable Tabs, Swipeable List, File Upload (upload queue
+ attachment workspace), Prediction Market, Wallet Card, OTP Input,
Bloom Menu, Feedback Widget, 404 / Not Found (5 variants).

### AI Agents (conversational interfaces)

Message Bubble, Message, Message Scroller, Prompt Input, Todo List,
Code Block, Approval Card, File Diff, Tool Result, Streaming Response,
Image Generation, Tool Approval, Citations, Agent Activity, Agent Loading
States (thinking shimmer / agent progress / reasoning text), AI Sidebar,
Chat App.

### Foundation

* Spring and easing motion tokens mirroring the source `ease.ts`, resolved
  through a single `motor`-backed facade.
* `BeuiColors` `ThemeExtension` with light/dark and 11 color themes.
* Shared `BeuiOverlay` foundation for every floating surface (tooltip, drawer,
  sheet, modal, command palette).
* Reduced-motion resolver (`motionFor`) that drops movement while preserving
  opacity/color feedback.
* Default `flutter_lucide` icon set re-exported through the barrel.

### Deliberate departures from the source

* No dual-thumb range slider — beui.dev ships five single-value sliders and no
  range variant.
* File pickers are the consumer's: `BeuiFileUpload` and `BeuiAttachmentUpload`
  carry file metadata and expose `onBrowse`, so the package takes no
  file-picker dependency.
* Compound React components (`Tabs`/`TabsList`/`TabsTrigger`, `Select`/
  `SelectTrigger`/…, the `AnimatedSidebar*` family) collapse into single
  widgets taking item models, per the Flutter conventions in
  `docs/PORTING_SPEC.md` §6.
