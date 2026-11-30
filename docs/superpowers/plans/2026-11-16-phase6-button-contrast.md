# Phase 6 — Button Contrast Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Every button in the app has readable text/icons: contrast ≥ 4.5:1 for text and ≥ 3:1 for icons/outlines, in the default theme and in the Remote-Config theme.

**Architecture:** One helper `onColorFor(bg)` picks white or `teal900` by WCAG contrast. Both theme builders (`lib/core/styles/theme.dart` and `ThemeProvider._buildThemeFromRemoteConfig`) define all button themes through it. Then every hard-coded `styleFrom(...)` / `ButtonStyle(...)` in `lib/` is fixed: a style that sets a background without a matching foreground, or whose pair is below the threshold, gets `foregroundColor: onColorFor(bg)` (or drops its colors to inherit the theme when the color carries no meaning).

**Tech Stack:** Flutter 3 / Dart ^3.8.1, Material 3 theming.

**Spec:** `docs/superpowers/specs/2026-11-11-family-scope-coupons-stats-design.md` §6.

## Global Constraints

- `double contrastRatio(Color a, Color b)` (WCAG 2.x relative luminance) and `Color onColorFor(Color bg)` in `lib/core/styles/colors.dart`; `onColorFor` returns `Colors.white` or `teal900` (`0xFF003844`), whichever has the higher ratio against `bg`.
- Thresholds: text 4.5:1; icons and `OutlinedButton` borders 3:1 against the surface they sit on.
- Button themes defined in BOTH builders: `ElevatedButton`, `FilledButton`, `OutlinedButton`, `TextButton`, `IconButton`, `FloatingActionButton`, `SegmentedButton`, `Chip` — with explicit disabled colors (disabled text ≥ 3:1 is acceptable; WCAG exempts disabled controls, but they must remain visible).
- Known bug to fix: `textButtonTheme.foregroundColor = AppColors.primaryLight` (`teal100`) is ~1.1:1 on light surfaces. Text buttons on light surfaces use `AppColors.primaryDark` (`teal700`), on dark surfaces `teal100` — the theme default must be the one for the surface the app actually uses most for dialogs/sheets (check `dialogTheme`/`bottomSheetTheme` backgrounds) and contrast-check it.
- Intentional brand colors (attendance type gradients `0xFF0D9488`, `0xFF0EA5E9`, `0xFF8B5CF6`, `0xFFF59E0B`, red destructive, gold accent) stay; only their foreground changes when needed.
- No visual redesign beyond contrast fixes. Preserve line endings; commits local; controller copies to device.

## Review Focus

1. **Remote Config sets a light primary color (e.g. yellow)** — expected: buttons switch to dark text automatically. Pinned by Task 1 test `remote theme with light primary uses dark foreground`.
2. **Disabled buttons** — expected: still visible (≥ 3:1). Pinned by Task 1 test `disabled colors meet 3:1`.
3. **A screen that sets only `backgroundColor`** — expected: foreground comes from `onColorFor`, not the theme default meant for another background. Pinned by Task 2/3 audit script check.
4. **Gold accent (`brown300`) with white text** — expected: fixed to dark text (white on `0xFFD3A34E` is < 4.5). Pinned by Task 1 test `accent buttons use dark text`.
5. **Dark surfaces with `TextButton`** — expected: light text. Pinned by Task 1 test `text button readable on dialog background`.

---

### Task 1: Contrast helper and button themes

**Files:** Modify `lib/core/styles/colors.dart`, `lib/core/styles/theme.dart`, `lib/core/providers/theme_provider.dart`; Test `test/theme/button_contrast_test.dart`.

- [ ] **Step 1: Write failing tests:** `contrastRatio black on white is 21`, `onColorFor picks white on teal900 and teal900 on teal100`, `accent buttons use dark text` (`onColorFor(brown300) == teal900`), then for both the default theme and a Remote-Config theme built with (a) the default brand colors and (b) a light primary `0xFFFFEB3B` + light secondary `0xFFFFF59D`: resolve each button theme's `foregroundColor`/`backgroundColor` for `{}` and `{WidgetState.disabled}` and assert text ≥ 4.5 (enabled) / ≥ 3 (disabled); `TextButton`/`OutlinedButton`/`IconButton` checked against the theme's `dialogTheme`/`scaffoldBackgroundColor` surface they render on (`text button readable on dialog background`); `remote theme with light primary uses dark foreground`; `disabled colors meet 3:1`. (To build the Remote-Config theme in a test, extract the pure part of `_buildThemeFromRemoteConfig` into `ThemeData buildRemoteTheme(Color primary, Color secondary)` and test that.)
- [ ] **Step 2: Run** `flutter test test/theme` — FAIL.
- [ ] **Step 3: Implement.**
- [ ] **Step 4: Run** `flutter test test/theme` — PASS; full `flutter test`; `flutter analyze` no new issues.
- [ ] **Step 5: Commit** `fix(theme): readable button colors in all themes`.

### Task 2: Fix hard-coded button styles — Attendance, Store, Admin, Coupons, Statistics

**Files:** every file under `lib/modules/Attendance/`, `lib/modules/Store/`, `lib/modules/Admin/`, `lib/modules/Coupons/`, `lib/modules/Statistics/` containing `styleFrom(` or `ButtonStyle(`; Create `tool/button_contrast_audit.dart` (a small Dart script: finds `styleFrom(`/`ButtonStyle(` blocks, resolves literal `Color(0x…)`, `Colors.*` and `AppColors.*`/palette constants, prints file:line, bg, fg, ratio, and flags: bg without fg, ratio < 4.5, unresolvable).

- [ ] **Step 1:** Write the audit script; run it for these folders; save its output to the report as the "before" list.
- [ ] **Step 2:** Fix every flagged style: add `foregroundColor: onColorFor(bg)` (and `iconColor` when used), or remove both colors to inherit the theme when the color is generic. Do not change layout, sizes, or meaning colors.
- [ ] **Step 3:** Re-run the audit for these folders — zero flags except entries explicitly justified in the report (e.g. color computed at runtime that already goes through `onColorFor`).
- [ ] **Step 4:** `flutter analyze` no new issues; full `flutter test`.
- [ ] **Step 5: Commit** `fix(ui): readable buttons in attendance, store and admin screens`.

### Task 3: Fix hard-coded button styles — everything else in `lib/`

**Files:** all remaining files in `lib/` (outside the Task 2 folders) containing `styleFrom(` or `ButtonStyle(` (Home, Bible, Hymns, Club, Competitions, Chat, Auth, Profile, Notifications, shared widgets, etc.).

- [ ] **Step 1:** Run the audit over all of `lib/`; save the "before" list.
- [ ] **Step 2:** Fix every flagged style as in Task 2.
- [ ] **Step 3:** Re-run the audit over all of `lib/` — zero unjustified flags.
- [ ] **Step 4:** `flutter analyze` no new issues; full `flutter test`.
- [ ] **Step 5: Commit** `fix(ui): readable buttons across the app`.

## Manual check (user)
Open a few screens (attendance types, store cart, competitions, Bible quiz, dialogs) in the app and confirm every button label is clearly readable; then change the Remote Config primary color to a light color and check again.
