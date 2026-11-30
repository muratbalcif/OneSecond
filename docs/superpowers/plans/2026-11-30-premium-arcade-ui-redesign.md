# Premium Arcade UI Redesign Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans. Steps use checkbox syntax.

**Goal:** Rebuild OneSecond's mobile screens around the supplied dark-neon arcade reference while preserving gameplay, navigation, services, TR/EN and profile data.

**Architecture:** Keep the existing scene router and screen scripts as owners of page data and actions. Introduce reusable layout, card, button, navigation and chart controls under `ui/components/`; use the existing `SafeScreen`, typed design tokens, theme, haptics, transition and localization services. Do not add dependencies or change saved data.

**Tech Stack:** Godot 4.7.2, typed GDScript, Control/Container layouts, existing translations and headless runner.

**Spec:** User's premium arcade UI redesign request and attached `Neon Refleks Oyunu Arayüzleri.png`.

## Approaches

- Replace scenes with hand-authored fixed layouts: rejected because it duplicates existing route/data logic and scales poorly across device ratios.
- Retain each existing layout and only repaint its theme: rejected because the reference calls for new hierarchy, navigation and card composition.
- **Chosen:** Keep page logic and rebuild composition with shared Godot controls. This retains tested gameplay/service boundaries while enabling a consistent arcade shell and responsive page layouts.

## Global Constraints

- Use dark navy, mint highlights, colorful mode accents, gradient depth, compact headers and touch-safe controls.
- Provide persistent Home, Challenges, Shop and Profile navigation on menu pages; keep active gameplay focused.
- Preserve five duration choices, modes, daily/weekly challenges, profile, achievements, rewards, shop, customization, settings, online flows and game-over actions.
- Use live profile, score, progression, wallet and statistics values; no example/reference player data.
- Add both English and Turkish keys for new visible text.
- Preserve safe-area behavior and existing save format.

## Review Focus

- Every migrated route retains its action, owner and data binding; route tests cover each page.
- Long TR labels, narrow screens, safe insets and large text do not clip or overlap; layout tests cover all ratios and both locales.
- 48dp controls stay reachable, including segmented duration, switches and sliders.
- Statistics charts are derived only from saved real samples and show an honest empty state when samples are missing.
- New navigation does not appear over the active game arena or capture gameplay input.

## Tasks

### Task 1: Baseline and contract tests

**Files:** Create `tests/ui_redesign.gd`; modify `tests/smoke.gd`; capture current device UI under `docs/screenshots/ui-redesign/before/`.

- [ ] Add failing checks for four-item shared navigation, 2-column mode catalog, themed controls, chart data binding, and page layout at supported viewport sizes in English and Turkish.
- [ ] Run the focused UI check and confirm it fails on the current UI.

### Task 2: Shared arcade design system

**Files:** `ui/design_system/design_tokens.gd`, `data/theme.tres`, `ui/safe_screen.gd`; create reusable `ArcadeBackdrop`, `ArcadeCard`, `ArcadeButton`, `ArcadeBottomNavigation`, `ArcadeMetricCard`, `ArcadeBarChart` components; add TR/EN navigation and chart keys.

- [ ] Implement token and theme styles with readable contrast and minimum touch areas.
- [ ] Use containers and safe margins; reserve space for a fixed bottom bar rather than overlaying scroll content.
- [ ] Run focused component assertions and responsive shell checks.

### Task 3: Core arcade screens

**Files:** `ui/menu_screen.gd`, `ui/mode_selection_screen.gd`, `ui/components/game_mode_card.gd`, `ui/statistics_screen.gd`, mode and game-over screens.

- [ ] Rebuild home hierarchy, real profile/wallet/level/best values, play CTA, duration selector and compact shortcuts.
- [ ] Rebuild the six mode cards in a responsive two-column grid.
- [ ] Add real metric cards and category-performance bars backed by local profile data; render an empty state when there is no sample data.
- [ ] Recompose game over and mode configuration without changing game controller APIs.

### Task 4: Progression, shop and settings

**Files:** `ui/progression/progression_screen.gd`, `ui/progression/progression_widgets.gd`, achievement/reward cards, `ui/cosmetics/shop_screen.gd`, settings helpers.

- [ ] Replace plain rows with reusable collectible cards, icons, progress meters and reward status.
- [ ] Rebuild shop/customization as responsive featured/category/item cards using the actual cosmetic catalog and wallet.
- [ ] Style switches, segmented controls, dropdowns and sliders from shared theme; preserve persistence and accessibility settings.

### Task 5: Remaining screens and visual QA

**Files:** gameplay, tutorial, online, ranked, pause and transition components; `tests/ui_redesign.gd`; `docs/UI_DESIGN_SYSTEM.md`; screenshot captures.

- [ ] Apply the visual system to every screen while preserving active-game input, online status, purchase/claim actions and transitions.
- [ ] Run all Godot tests and route/layout checks for all screen pages, TR/EN and supported aspect ratios.
- [ ] Export/install a development build on the paired Android device, exercise each route, save after screenshots, and fix observed visual defects.
- [ ] Capture final screenshots for the key screens and record any native device checks not possible.

## Verification

```sh
HOME=/tmp/onesecond-ui-tests ./tests/run.sh
godot --headless --path . --export-debug "Android" /tmp/onesecond-ui-redesign.apk
```

## Implementation Ruling

The supplied reference and the user's detailed screen list establish the visual direction; implement directly with reasonable values without pausing for design approval. Work on a separate local branch to keep the open OS-13 PR unchanged. Preserve the pre-existing `export_presets.cfg` Team ID modification without staging it.
