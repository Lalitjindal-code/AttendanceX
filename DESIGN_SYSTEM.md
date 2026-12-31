# Attendify Design System Specification

| Field | Value |
|---|---|
| **Document Version** | `2.1.0` |
| **Status** | **Active — Current Color Palette Locked** |
| **Last Audited Against** | Repository working tree (`pubspec.yaml` `1.2.0+6` (errata 2026-12-31)) |
| **Source Code Modified** | None (documentation only) |

### Change Summary (`2.0.0` → `2.1.0`)
- Removed the **Pine & Paper** rebrand proposal and all color-palette replacement tasks per product decision.
- Locked the **current app color palette** (`app_color_scheme.dart` + existing `SceneCard` / `HeaderIllustration` / hero artwork) as the approved visual identity.
- Kept verified typography, spacing, shape, attendance/task semantics, components, motion, accessibility, and code-mapping guidelines.

---

> **Errata (2026-12-31, audited against 1.2.0+6):** Medical/GT settings are now wired into the
> attendance engine (no longer hardcoded); `AppSettings.fromMap` fallback matches the constructor
> (dark + AMOLED); `flutter_animate` was removed from pubspec; `AppConfig.version` is 1.2.0.
> Sections below describing those as open mismatches are historical. Default first-install
> theme is dark + AMOLED. Hardcoded colour/radius migration remains in progress.


## 1. Executive Overview & Brand Identity

Attendify is an offline-first Flutter attendance and academic planner app for college students.

### Locked Color Direction
- **Palette Status:** **Keep the existing color palette as-is** (no color rebrand or palette replacement).
- Active core tokens live in [lib/core/theme/app_color_scheme.dart](lib/core/theme/app_color_scheme.dart) (**Ocean Slate Teal** primary `#0F6E7A` / `#5AD2DC` with Light, Dark, and AMOLED modes) and [lib/core/constants/app_colors.dart](lib/core/constants/app_colors.dart) (brightness-aware AA-contrast status ink/container pairs).
- Existing hero card gradients (`AppColorScheme.heroGradient` and screen-level `SceneCard` artwork) and animated alpine/sky scenes (`HeaderIllustration`, `SceneCard`) are **preserved**.
- This design system focuses on **consistency, typography, spacing, shape, component states, motion, accessibility, and real code correctness** — not changing the brand palette.

### Brand Consistency Across Surfaces
- **Verified launcher icon:** [assets/images/app_logo.png](assets/images/app_logo.png) (`flutter_launcher_icons`, `android: "ic_launcher"`, `ios: false` in `pubspec.yaml`). Visual inspection confirms a **blue-to-violet stylized "A"** with a **teal-emerald checkmark badge** on a near-white background.
- **Splash screen:** [lib/features/splash/screens/animated_splash_screen.dart](lib/features/splash/screens/animated_splash_screen.dart) hosted by `LaunchHost` (`lib/features/splash/screens/launch_artwork.dart`).
- **Marketing / Landing:** `landing/index.html`, `landing/style.css`, `landing/og-image.jpg`.

---

## 2. Design Tokens & Themes (Light · Dark · AMOLED)

### 2.1 Theme Modes & Defaults (Verified in Code)
- `AppSettings` constructor defaults ([lib/features/settings/models/app_settings.dart](lib/features/settings/models/app_settings.dart)): `themeMode = ThemeMode.dark`, `isAmoled = true`.
- `AppSettings.fromMap` fallback if keys are missing: `themeMode = ThemeMode.system`, `isAmoled = false`.
- **Unresolved mismatch:** New-instance defaults and deserialization fallbacks disagree.

### 2.2 Flutter `ColorScheme` — Current Working Tree (`Ocean Slate Teal`)
Mapped directly from [lib/core/theme/app_color_scheme.dart](lib/core/theme/app_color_scheme.dart) (standard Flutter `ColorScheme` roles):

| `ColorScheme` Role | Light | Dark | AMOLED | Mapped UI Role |
|---|---|---|---|---|
| `primary` | `#0F6E7A` | `#5AD2DC` | `#5AD2DC` | Primary CTAs, active nav label, focus borders, selected day |
| `onPrimary` | `#FFFFFF` | `#00363C` | `#00363C` | Text/icons on `primary` |
| `primaryContainer` | `#CBECEF` | `#004E57` | `#004E57` | Nav pill indicator, selected chip fill |
| `onPrimaryContainer` | `#002F35` | `#B8F2F7` | `#B8F2F7` | Text/icons on `primaryContainer` |
| `secondary` | `#D97706` | `#FBBF24` | `#FBBF24` | Secondary accents |
| `onSecondary` | `#2B1700` | `#451A03` | `#451A03` | Text/icons on `secondary` |
| `secondaryContainer` | `#FEF3C7` | `#78350F` | `#78350F` | Secondary chip/tint fill |
| `onSecondaryContainer` | `#78350F` | `#FEF3C7` | `#FEF3C7` | Text on `secondaryContainer` |
| `error` / `tertiary` | `#BE123C` | `#F87171` | `#F87171` | Errors, destructive actions |
| `onError` / `onTertiary` | `#FFFFFF` | `#410E18` | `#410E18` | Text on filled error controls |
| `errorContainer` / `tertiaryContainer` | `#FEE2E2` | `#991B1B` | `#991B1B` | Error banners (note: Light `onErrorContainer` is not explicitly overridden, only `onTertiaryContainer: #7F1D1D`) |
| `surface` | `#FFFFFF` | `#0B1214` | `#000000` | AppBar, NavigationBar, Light card surface, Dark/AMOLED scaffold |
| `surfaceContainerLowest` | `#FFFFFF` | `#070C0E` | `#000000` | Lowest recessed layer |
| `surfaceContainerLow` | `#F5F8F9` | `#121C1F` | `#0B0F10` | **Light scaffold**, Dark/AMOLED cards & inputs |
| `surfaceContainer` | `#ECF2F3` | `#1A262A` | `#131A1C` | Default tonal fills, heatmap empty cells |
| `surfaceContainerHigh` | `#E2EBED` | `#223136` | `#1B2326` | Dialogs, bottom sheets, elevated buttons |
| `surfaceContainerHighest` | `#D6E2E5` | `#2A3C42` | `#232E32` | Progress/slider tracks |
| `onSurface` | `#0E1B1E` | `#EEF4F5` | `#FAFAFF` | Primary text/icons *(AMOLED `#FAFAFF` gives 20.18:1 — consider softening)* |
| `onSurfaceVariant` | `#4D6065` | `#A0B5BA` | `#A0B5BA` | Secondary text, metadata, inactive icons |
| `outline` | `#AFC2C6` | `#5C7379` | `#5C7379` | Outlined buttons, switch tracks |
| `outlineVariant` | `#DCE7E9` | `#2B3B40` | `#2B3B40` | Hairline dividers, subtle card borders |

> **Contradiction resolved (Light scaffold vs. card):** In [lib/core/theme/app_theme.dart](lib/core/theme/app_theme.dart), `scaffoldBackgroundColor` uses `surfaceContainerLow` in **Light** mode (`#F5F8F9`) while cards use `surface` (`#FFFFFF`); in **Dark/AMOLED**, `scaffoldBackgroundColor` uses `surface` (`#0B1214` / `#000000`) while cards use `surfaceContainerLow` (`#121C1F` / `#0B0F10`). Use a custom semantic role (e.g., `AttendifySurfaces.canvas` and `AttendifySurfaces.card`) or consistently invert via `ThemeExtension` so widgets never guess which container role is the card.

### 2.3 Custom Extension Tokens (Not in Standard `ColorScheme`)
Currently scattered as static constants or inline literals; **target** is a single `ThemeExtension<AttendifyPalette>` attached to `light`, `dark`, and `amoled`:

| Custom Role | Purpose | Current Code Location |
|---|---|---|
| `heroGradient` / `heroBackground` | Top hero cards (Calendar, Settings, Analytics, Subjects, Schedule, Planner, More) | `AppColorScheme.heroGradient` (`#0D2B3E → #0F6E7A`) in Calendar & Settings; **5 other screens still hardcode `#142954 → #454593` / `#464596`** |
| `sceneSky*`, `sceneRidge*` | `HeaderIllustration` (day/twilight/night) and `SceneCard` artwork | Inline literals in `header_illustration.dart` and `scene_card.dart` (cool blue/indigo/aqua palette) |
| `status{Name}Ink` / `status{Name}Container` | Separate high-contrast ink vs. tinted fill for all 7 attendance statuses | Missing as separate ink tokens; `AppColors` currently holds single mid-tone colors |
| `chartSeries` | Line/bar chart strokes, gridlines, heatmap ramps | Hardcoded in `atd_line_chart.dart` (now `colorScheme.primary`), `day_of_week_chart.dart`, `attendance_activity_heatmap.dart`, `bunk_heatmap_chart.dart` |
| `subjectSwatches` | 8-color cycle for user-selectable subject badges | `AppColorScheme.subjectColors` (currently Ocean Slate palette) |

### 2.4 Reproducible Contrast Measurements (Reference)
Calculated with the WCAG 2.1/2.2 relative luminance formula (`L = 0.2126R + 0.7152G + 0.0722B`, ratio `(L1 + 0.05) / (L2 + 0.05)`):

| Foreground | Background | Ratio | WCAG 2.2 Normal Text (≥ 4.5:1) |
|---|---|---:|---|
| `#FFFFFF` (`onPrimary`) | `#0F6E7A` (`primary`, Light) | **5.95:1** | Pass (AA) |
| `#0E1B1E` (`onSurface`) | `#FFFFFF` (`surface`, Light) | **17.59:1** | Pass (AAA) |
| `#0E1B1E` (`onSurface`) | `#F5F8F9` (Light scaffold) | **16.48:1** | Pass (AAA) |
| `#4D6065` (`onSurfaceVariant`) | `#FFFFFF` / `#F5F8F9` | **6.61 / 6.19:1** | Pass (AA) |
| `#002F35` (`onPrimaryContainer`) | `#CBECEF` (`primaryContainer`, Light) | **11.51:1** | Pass (AAA) |
| `#FFFFFF` (`onError`) | `#BE123C` (`error`, Light) | **6.29:1** | Pass (AA) |
| `#00363C` (`onPrimary`) | `#5AD2DC` (`primary`, Dark) | **7.34:1** | Pass (AAA) |
| `#EEF4F5` (`onSurface`) | `#0B1214` (`surface`, Dark) | **17.01:1** | Pass (AAA) |
| `#A0B5BA` (`onSurfaceVariant`) | `#0B1214` / `#121C1F` (Dark) | **8.83 / 8.10:1** | Pass (AAA) |
| `#B8F2F7` (`onPrimaryContainer`) | `#004E57` (`primaryContainer`, Dark) | **7.67:1** | Pass (AAA) |
| `#410E18` (`onError`) | `#F87171` (`error`, Dark) | **5.84:1** | Pass (AA) |
| `#A0B5BA` (`onSurfaceVariant`) | `#0B0F10` (AMOLED card) | **9.00:1** | Pass (AAA) |

**Status Ink/Container Tokens (`lib/core/constants/app_colors.dart`)**

| Status | Light Ink on Tint | Ratio | Dark Ink on Tint | Ratio |
|---|---|---:|---|---:|
| Present | `#166534` on `#E6F4EA` | **6.28:1** (AA) | `#6EE7A0` on `#16291D` | **9.93:1** (AAA) |
| Absent | `#B42318` on `#FDECEC` | **5.76:1** (AA) | `#F98B83` on `#2D1918` | **7.16:1** (AAA) |
| Medical | `#9A5100` on `#FDF2E0` | **5.34:1** (AA) | `#F6C26B` on `#2B2214` | **9.58:1** (AAA) |
| GT / Duty | `#1D4ED8` on `#EAF1FD` | **5.90:1** (AA) | `#8AB4F8` on `#162235` | **7.58:1** (AAA) |
| Holiday | `#4B5563` on `#ECEEF0` | **6.50:1** (AA) | `#B7BFC6` on `#1F2427` | **8.42:1** (AAA) |
| Exam | `#7C3A0B` on `#F9EFE6` | **7.51:1** (AAA) | `#E3B08E` on `#2A1F18` | **8.31:1** (AAA) |
| Pending | `#4D5550` on `#EDEFEC` | **6.65:1** (AA) | `#AAB3AD` on `#1F2421` | **7.32:1** (AAA) |

### 2.5 AMOLED Ergonomics
- Keep `#000000` strictly as the scaffold background (`surface` / `surfaceContainerLowest`).
- Wrap scrolling content and cards in `#0B0F10`–`#131A1C` containers with subtle `outlineVariant` borders so layers remain distinguishable and OLED smear during scrolling is reduced.
- **Target:** Soften AMOLED `onSurface` from `#FAFAFF` (`20.18:1`) to `#E5E8E4`–`#E8ECEC` (`~17:1`) to limit halation for users with astigmatism.

---

## 3. Typography, Spacing & Shape

### 3.1 Verified Bundled Fonts (`pubspec.yaml` & `assets/fonts/`)
- `PlusJakartaSans` → `assets/fonts/PlusJakartaSans.ttf` (`176,288` bytes, OFL license bundled)
- `Inter` → `assets/fonts/Inter.ttf` (`876,576` bytes, OFL license bundled)
- **Important:** Both are **single variable/bundled `.ttf` assets** declared in `pubspec.yaml` with no separate italic/weight files. Verify italic rendering and bold weight interpolation on target Android devices.
- **Current code gap:** `AppTheme` sets `fontFamily: 'PlusJakartaSans'` globally, while buttons/badges/snackbars and 30+ inline `TextStyle(fontFamily: 'Inter')` overrides mix fonts inconsistently.

### 3.2 Type Scale (Current vs. Recommended Target)
Verified in [lib/core/theme/app_text_theme.dart](lib/core/theme/app_text_theme.dart):

| Role | Current (`app_text_theme.dart`) | Recommended Target | Notes |
|---|---|---|---|
| `displayLarge` | 57 / w700 / lh 1.12 / ls -1.0 | 52 / w700 / lh 1.10 / tabular | Hero / splash only |
| `displayMedium` | 45 / w700 / lh 1.16 / ls -0.5 | 38 / w700 / lh 1.12 / Inter / tabular | Overall attendance `%` |
| `displaySmall` | 36 / **w400** / lh 1.22 / ls -0.25 | 30 / **w600** / lh 1.18 / tabular | Fixes weight dip on detail stats |
| `headlineLarge` | 32 / w700 / lh 1.25 / ls -0.5 | 26–32 / w700 / lh 1.22 | Onboarding & major intros |
| `headlineMedium` | 28 / w700 / lh 1.29 / ls -0.25 | 22–28 / w700 / lh 1.25 | Hero panel date / semester |
| `headlineSmall` | 24 / w600 / lh 1.33 / ls 0 | 20–24 / w700 / lh 1.28 | Sheet / screen headings |
| `titleLarge` | 22 / w600 / lh 1.27 / ls -0.1 | 18–22 / w700 / lh 1.30 | Section headers, dialogs |
| `titleMedium` | 16 / w600 / lh 1.50 / ls 0.1 | 16 / w600 / lh 1.35 | Card titles (subject, task) |
| `titleSmall` | 14 / w600 / lh 1.43 / ls 0.1 | 14 / w600 / lh 1.40 / Inter | ListTile titles |
| `bodyLarge` | 16 / w400 / lh 1.50 / ls 0.15 | 15–16 / w400 / lh 1.48 / Inter | Reading text |
| `bodyMedium` | 14 / w400 / lh 1.43 / ls 0.1 | 14 / w400 / lh 1.45 / Inter | Descriptions, forms |
| `bodySmall` | **12** / w400 / lh 1.33 / ls 0.2 | **13** / w400 / lh 1.40 / Inter / tabular | Metadata, subtitles |
| `labelLarge` | 14 / w600 / lh 1.43 / ls 0.1 | 14 / w600 / lh 1.30 / Inter / tabular | Buttons, tabs |
| `labelMedium` | **12** / w600 / lh 1.33 / ls 0.4 | **12** / w600 / lh 1.30 / Inter / tabular | Chips, status pills |
| `labelSmall` | **12** / w600 / lh 1.45 / ls 0.5 | **11** / w600 / lh 1.25 / Inter / tabular | Micro eyebrows, nav labels |

- **Numeric formatting:** Apply `FontFeature.tabularFigures()` on percentages, ratios (`12/15`), timings (`09:00 – 10:00`), calendar days, month/year headers, and heatmap cells.
- **Small text & scaling:** Compact labels (`11sp` or rare `10–10.5sp` contextual badges) are **design baselines, never ceilings**. Never wrap text in fixed heights or suppress `MediaQuery.textScalerOf(context)`; every layout must grow gracefully through `1.0×`, `1.3×`, `1.5×`, and `2.0×`.

### 3.3 Spacing Grid (Verified in `lib/core/constants/app_spacing.dart`)
Uses **4dp increments**, with **8dp as the preferred layout rhythm**:
- `xs = 4.0`, `sm = 8.0`, `md = 12.0`, `lg = 16.0` (`screenH`, `screenV`, `cardPadding`), `xl = 20.0`, `xxl = 24.0`, `xxxl = 32.0`, `huge = 40.0`, `massive = 48.0` (`touchTarget`).
- `listGap = sm` (`8dp`).

### 3.4 Shape & Radii (Verified in `lib/core/constants/app_radius.dart`)
- Current tokens: `xs=4`, `sm=8`, `md=12` (inputs), `button=14`, `card=18`, `dialog=20`, `bottomSheet=28`, `largeCard=28`, `circular=999`.
- **Gap:** Feature widgets frequently bypass `AppRadius` with hardcoded `6`, `10`, `13`, `16`, `22`, `24`. Consolidating to fewer steps (`sm=10`, `md=16`, `lg=24`, `pill=999`) is a **target refinement**, not yet implemented.

---

## 4. Attendance & Task Semantics (Audited Against Code)

### 4.1 Attendance Statuses (`lib/core/enums/attendance_status.dart`)
Exact enum values (7): `present`, `absent`, `medical`, `gt`, `holiday`, `exam`, `pending`.
- `ExamType` (`lib/core/enums/exam_type.dart`): `midSem1`, `midSem2`, `endSem`, `practicalExam`.
- `LectureType` (`lib/core/enums/lecture_type.dart`): `lecture`, `lab`, `tutorial`, `internship`.

### 4.2 **Critical Code Mismatch:** Medical & GT Configurability
| Feature | Enum / Model (`app_settings.dart`, `gt_mode.dart`) | Actual Calculation (`lib/engines/attendance_engine.dart`) | Settings UI (`settings_screen.dart`) |
|---|---|---|---|
| **Medical (`medical`)** | `AppSettings.medicalCountsAsPresent` exists (constructor default **`false`**) | **Hardcoded:** always counts as **Present** (`effectivePresent++`, `effectiveTotal++`). Ignores `settings.medicalCountsAsPresent`! | Static text: `"Counts as Present"` (no toggle) |
| **GT (`gt`)** | `AppSettings.gtMode` exists with `GtMode`: `exclude` (default), `countAsPresent`, `countAsAbsent` | **Hardcoded:** always **excluded** (like Holiday). Ignores `settings.gtMode`! | Static text: `"Excluded from calculation"` (no picker) |
| **Holiday (`holiday`)** | Excluded | Excluded (consistent) | — |
| **Exam (`exam`)** | Excluded | Excluded (consistent) | — |
| **Pending (`pending`)** | Excluded (unmarked) | Excluded (consistent) | — |

> **Action needed:** Either wire `AttendanceEngine` to honor `AppSettings.medicalCountsAsPresent` and `AppSettings.gtMode` (with Settings controls), or explicitly document them as fixed rules and remove dead configuration fields.

### 4.3 **Critical Code Mismatch:** Risk Thresholds vs. Subject Goals
- `Subject` (`lib/database/collections/subject_collection.dart`) stores both `goalPercentage` (default `75.0`) and `minimumPercentage` (default `75.0`).
- `AppConfig` ([lib/core/config/app_config.dart](lib/core/config/app_config.dart)) defines `riskThreshold = 75.0`, `dangerThreshold = 65.0`, `minGoalPercentage = 1.0`, `maxGoalPercentage = 100.0`.
- `AppColors` comments describe `atRisk` as `goal% > x >= 75%` and `danger` as `< 75%` (conflicts with `AppConfig.dangerThreshold = 65.0`).
- `SettingsScreen` goal slider clamps to **`10.0–100.0`** (conflicts with `AppConfig.minGoalPercentage = 1.0`).
- **Actual UI (`HeroHealthCard`, `SubjectCard`):** Renders **only a binary state** (`percent >= goalPercentage` → green/safe; `< goalPercentage` → `colorScheme.error`). There is **no amber `atRisk` state** rendered today.

### 4.4 Task Enums (Verified in Code)
- `TaskPriority` (`lib/core/enums/task_priority.dart`): **`low`, `medium`, `high`, `critical`** (4 levels).
- `TaskStatus` (`lib/core/enums/task_status.dart`): `pending`, `inProgress`, `completed`, `cancelled`, `overdue`.
- `TaskType` (`lib/core/enums/task_type.dart`): `assignment`, `homework`, `quiz`, `labFile`, `practical`, `viva`, `assessment`, `midSem`, `endSem`, `project`, `presentation`, `seminar`, `internship`, `other`.

### 4.5 Icon Mismatch (`AppIcons` vs. `AttendanceStatusUI`)
- [lib/core/constants/app_icons.dart](lib/core/constants/app_icons.dart): `gt = verified_rounded`, `holiday = beach_access_rounded`, `medical = local_hospital_rounded`, `pending = radio_button_unchecked_rounded` (missing `exam`).
- [lib/core/extensions/attendance_status_extension.dart](lib/core/extensions/attendance_status_extension.dart): `gt = directions_walk`, `holiday = celebration`, `medical = local_hospital`, `exam = assignment_rounded`, `pending = help_outline` — **plus old Material colors (`Colors.purple` for Holiday, `Colors.blue` for GT, `Colors.green` for Present)**.
- **Target:** Consolidate into one status metadata source so Calendar, Dashboard, Schedule, and Analytics never disagree.

### 4.6 Non-Color Status Rule
Every attendance status must combine **color + icon + text label** (e.g., check icon + `"Present"`). In `ScheduleTimelineCard`, marked statuses currently always use `colorScheme.primary` — update to the status's semantic ink + icon.

---

## 5. Components, States & Interaction Patterns

### 5.1 Required Component States
Every interactive component must explicitly define:

| State | Standard Behavior |
|---|---|
| **Default** | Neutral surface + clear label/icon hierarchy |
| **Pressed / Hover / Focus** | Material ink ripple; visible keyboard focus ring (`2dp` `primary` border on inputs/controls) |
| **Selected** | `primaryContainer` or status tint + `1.5dp` accent border or checkmark icon (never color alone) |
| **Disabled** | Lowered opacity / muted `onSurfaceVariant`; `onPressed: null`; preserve readable label contrast |
| **Loading** | Keep existing content visible (`skipLoadingOnReload: true` on Calendar); inline `CircularProgressIndicator` (`16–20dp`) inside action buttons to prevent double-taps (implemented in Settings Sync/Restore, Calendar trays) |
| **Empty** | Centered muted icon + 1 concise sentence explaining why + optional primary CTA |
| **Error** | Plain-language message + actionable `Retry` (or inline error banner inside sheets without closing the sheet) |

### 5.2 Component Guidance
- **Buttons (`AppTheme`):** `FilledButton`, `OutlinedButton`, `TextButton`, `ElevatedButton` globally use `minimumSize: Size(64, 52)` and `AppRadius.button (14dp)`. Provide a documented compact variant for inline/trailing controls rather than ad-hoc `Size(0, 32)` overrides (always keeping ≥ `44–48dp` effective tap area).
- **Text Fields:** Filled `surfaceContainerLow`, `12dp` radius (`AppRadius.md`), `1.5dp` `outlineVariant` idle / `2dp` `primary` focus / `error` validation border.
- **Cards:**
  - *Hero:* Currently `SceneCard` with `alpine`/`coast`/`flight`/`campus`/`orbit` artwork on Dashboard, Calendar, More, Settings, Analytics, Subjects, Schedule, Planner.
  - *Daily Class Card (`DailyAttendanceCard`):* Subject color strip, lecture type/manual badge, faculty (`schedule.facultyOverride ?? subject.facultyName`), room, tabular timing, and `Completed / Upcoming / Unmarked` badges.
  - *Dashboard `LectureCard`:* **Bug found:** interpolates `'Faculty: ${subject.facultyName}'` without null guard or `facultyOverride`, and uses a hardcoded drop shadow (`Colors.black` 5% alpha).
- **Bottom Sheets & Dialogs:** `surfaceContainerHigh`, drag handle (`32×4dp` or `36×4dp`), `isScrollControlled: true` + `useSafeArea: true` + scrollable content (`SingleChildScrollView`), explicit confirmation CTA, and confirmation dialogs for irreversible destructive actions (`Clear All`, `Delete Semester`, `Remove Attendance`, `Restore from Cloud`).
- **Navigation (`ShellScaffold`):** 5-tab Material 3 `NavigationBar` (`72dp` height, `1px outlineVariant` top divider, pill indicator). Tabs: Dashboard, Subjects, Schedule, Planner, More.
- **Charts & Heatmaps:** `fl_chart` (line/bar trends) + custom `AttendanceActivityHeatmap` & `BunkHeatmapChart` (fixed 6-row grid, cached normalized date counts, `RepaintBoundary`, `tabularFigures`).

### 5.3 Gestures, Discoverability & Accessible Alternatives
Verified in [lib/core/widgets/motion.dart](lib/core/widgets/motion.dart) and [lib/features/dashboard/widgets/attendance_swipe.dart](lib/features/dashboard/widgets/attendance_swipe.dart):
- **`AttendanceSwipe`:** Distance-based horizontal swipe (`threshold = 0.4` of card width, RTL-aware, spring return, `Haptics.selection()` at threshold, `_saving` lock prevents double marks).
  - *Accessibility:* Wrapped with `excludeFromSemantics: true` — **must always be paired with explicit tap/chip/button alternatives** (currently present via `ChoiceChip` actions on pending `LectureCard` and `EditAttendanceBottomSheet` / `_UpdateAttendanceSheet`).
  - *Discoverability:* Keep clear visual affordance or one-time showcase hint so first-time users know swipe exists without obscuring content.
- **`SwipeSteps`:** Horizontal swipe confined to the bottom `NavigationBar` (`distance >= 42px` or velocity fling), `excludeFromSemantics: true`, backed by standard tappable `NavigationDestination` tabs.

### 5.4 Responsive Layout, Scrolling & Keyboard
- Keep forms/sheets scrollable (`SingleChildScrollView`, `keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag` on Settings search).
- On widths `< 360dp`, avoid squeezing trailing buttons next to long subtitles (use `Wrap` or stacked action row).
- On tablets/foldables (`≥ 600dp`), target constraining single-column content to `640dp` max width (not yet enforced app-wide).
- Ensure hardware-keyboard tab focus order follows reading order; never trap focus inside overlays.

---

## 6. Motion & Animated Illustrations

Preserves Attendify's existing animated experiences (**verified in code**):
- **`AnimatedSplashScreen`** (`lib/features/splash/screens/animated_splash_screen.dart`): `timelineMs = 2000`, `playbackRate = 0.5` (`4s` total), `handoff = 1750/2000`, pauses cleanly if `ready == false`, respects `MediaQuery.disableAnimationsOf(context)` (jumps straight to handoff and skips haptic tap).
- **`HeaderIllustration`** (`lib/features/dashboard/widgets/header_illustration.dart`): Time-of-day alpine lake scene (day / twilight / night) with `AppDurations.skyEntrance` (`10s`) one-shot entrance, wrapped in `RepaintBoundary`.
  - *Battery note:* Verify lifecycle pausing — unlike `SceneCard`, `HeaderIllustration` currently checks `disableAnimationsOf` but does **not** check `TickerMode.valuesOf(context).enabled`. Adding a `TickerMode` guard prevents off-tab ticks.
- **`SceneCard` / `CardSky`** (`lib/core/widgets/scene_card.dart`): One-shot `4200ms` canvas animation (`alpine`, `coast`, `flight`, `campus`, `orbit`), wrapped in `IgnorePointer` + `RepaintBoundary`, pauses/completes when `disableAnimationsOf` is `true` **or** `TickerMode.enabled` is `false`.
- **`TabMotion`** (`lib/core/widgets/motion.dart`): `230ms` `Curves.easeOutCubic` horizontal slide + opacity (`0.65 → 1.0`), RTL-aware, keeps navigators mounted via `Offstage` + `TickerMode`.
- **`MarkCue`**: Distance-coupled vector checkmark/cross stroke animation (`_MarkStroke`).

### Duration Tokens (Verified in `lib/core/constants/app_durations.dart`)
| Token | Value | Use |
|---|---|---|
| `instant` | `100ms` | Tap feedback, icon swap |
| `fast` | `150ms` | Status button highlight |
| `normal` | `200ms` | Color/scale transitions |
| `medium` | `300ms` | Card expansions, route transitions |
| `slow` | `400ms` | Chart reveal animations |
| `xSlow` | `600ms` | Hero transitions |
| `attendance` | `650ms` | Attendance gauge/ring fill |
| `shimmer` | `1200ms` | Skeleton loading loop |
| `snackbar` / `snackbarLong` | `2s` / `3s` | Transient feedback |
| `skyEntrance` | `10s` | Dashboard alpine sky entrance |

### Performance & Low-End Device Rules
- No new animation packages required (Flutter's built-in `AnimationController`, `CustomPainter`, `AnimatedSwitcher`, and `flutter_animate` already in `pubspec.yaml` suffice).
- Isolate `CustomPainter` and swipeable calendar/heatmap grids inside `RepaintBoundary`.
- Avoid continuous infinite animations on content screens; stop/complete ambient artwork when off-screen (`TickerMode`) or backgrounded (`AppLifecycleState`).
- Respect `MediaQuery.disableAnimationsOf(context)` everywhere with `Duration.zero` or instant final state.

---

## 7. Accessibility & Quality Verification

### Checklist (Separating **Verified** vs. **Target**)
| Check | Status | Validation Step |
|---|---|---|
| Core Light/Dark text contrast (≥ 4.5:1) | **Verified** (math in §2.5) | Re-run luminance script whenever `AppColorScheme` changes |
| Light status badge ink contrast (≥ 4.5:1) | **Target (currently FAIL: 1.93–4.34:1)** | Adopt darker ink tokens from §2.5; verify all 7 statuses |
| AMOLED halation check | **Target** | Soften `#FAFAFF` (`20.18:1`) to ~`#E5E8E4`–`#E8ECEC`; test on OLED phone in dark room |
| Text scaling `1.0×`, `1.3×`, `1.5×`, `2.0×` | **Verified** in Calendar & Settings widget tests; **Target** app-wide | Run widget tests pumping `TextScaler.linear(scale)` and assert `tester.takeException() == null` |
| Screen reader labels & semantic order | **Partial** (`Semantics` on Calendar, Heatmap, `LectureCard`, `AttendanceSwipe` excluded) | Test with Android TalkBack / iOS VoiceOver; verify swipe actions have button equivalents |
| Non-color status indicators | **Partial** (Calendar cards & `LectureCard` use icon+label; `ScheduleTimelineCard` lacks icon) | Inspect every status badge with grayscale color filter enabled |
| Reduced motion | **Verified** in `AnimatedSplashScreen`, `HeaderIllustration`, `SceneCard`, `TabMotion`, `CalendarWidget`, `BunkHeatmapChart` | Enable Android "Remove animations" / `disableAnimations: true` and verify zero sliding/flashing |
| Minimum touch targets (`48×48dp` M3) | **Partial** (global buttons `52dp`; some inline chips/buttons smaller) | Inspect hit boxes in Flutter Inspector / `WidgetTester` |
| Keyboard & responsive layouts (`320dp`–`600dp+`) | **Target** | Test narrow (`320dp`), standard (`390dp`), and tablet (`768dp`) widths + Tab key focus traversal |

---

## 8. Flutter Implementation Map

| Concern | Existing Repository File | Gap / Needed Infrastructure |
|---|---|---|
| Color schemes | `lib/core/theme/app_color_scheme.dart` | Add `ThemeExtension<AttendifyPalette>` for `canvas`/`card`, hero panels, status inks/tints, and scene tokens |
| Status/risk colors | `lib/core/constants/app_colors.dart` | Split single colors into `ink` + `container` (Light & Dark); reconcile `atRisk`/`danger` with `AppConfig` |
| Status UI metadata | `lib/core/extensions/attendance_status_extension.dart` | Replace hardcoded Material colors & mismatched icons with `AppColors` + `AppIcons` |
| Icon registry | `lib/core/constants/app_icons.dart` | Add `exam` icon; align `gt`/`holiday`/`pending` with `AttendanceStatusUI` |
| Typography | `lib/core/theme/app_text_theme.dart` | Clarify 2-font role split; fix `displaySmall` weight & `11/12/13` bottom scale |
| Spacing & Radii | `lib/core/constants/app_spacing.dart`, `app_radius.dart` | Replace hardcoded literals across feature widgets |
| Component themes | `lib/core/theme/app_theme.dart` | Add compact button style helper; remove inline overrides |
| Durations | `lib/core/constants/app_durations.dart` | Reuse existing tokens instead of inline `Duration(milliseconds: ...)` |
| Motion & scenes | `lib/core/widgets/motion.dart`, `scene_card.dart`, `lib/features/dashboard/widgets/header_illustration.dart`, `lib/features/splash/screens/animated_splash_screen.dart` | Add `TickerMode` check to `HeaderIllustration`; align hero gradients with approved direction |
| Attendance engine | `lib/engines/attendance_engine.dart` | Reconcile hardcoded `Medical`/`GT` logic with `AppSettings` |
| Screen hero panels | `attendance_overview.dart`, `more_screen.dart`, `planner_screen.dart`, `day_selector_pills.dart`, `subjects_screen.dart` | Still hardcode `#142954 → #454593` / `#464596` |

### Dependency Guidance
- **No additional packages are required.** Flutter's built-in `ThemeExtension<T>`, `ColorScheme`, `MediaQuery`, `CustomPainter`, and existing repo dependencies (`fl_chart`, `table_calendar`, `flutter_animate`, `showcaseview`) cover every requirement.
- *Optional (only if manual `ThemeExtension` boilerplate grows large):* `theme_tailor` (code-gen for `ThemeExtension` `copyWith`/`lerp`) — **trade-off:** adds another `build_runner` generator in a repo that already isolates Isar's `source_gen` version via `tool/generate_isar.dart`. Official link: https://pub.dev/packages/theme_tailor. **Not recommended** unless the custom extension exceeds ~30 fields.

---

## 9. Verified in Code vs. Needs Product/Design Decision

### Verified in Code
- Bundled offline fonts: `PlusJakartaSans.ttf` and `Inter.ttf` declared in `pubspec.yaml`.
- App launcher icon (`assets/images/app_logo.png`) is blue-to-violet with a teal-emerald checkmark badge.
- `AppSettings` constructor defaults to `ThemeMode.dark` + `isAmoled: true`; `fromMap` falls back to `ThemeMode.system` + `isAmoled: false`.
- `AppSpacing` uses `4dp` increments (`4, 8, 12, 16, 20, 24, 32, 40, 48`) with `8dp` preferred rhythm.
- `AppDurations` defines 10 duration tokens including `skyEntrance` (`10s`) and `attendance` (`650ms`).
- `AttendanceEngine` hardcodes **Medical = Present** and **GT = Excluded**, ignoring `AppSettings.medicalCountsAsPresent` and `AppSettings.gtMode`.
- `TaskPriority` has exactly 4 values: `low`, `medium`, `high`, `critical`.
- `SceneCard`, `HeaderIllustration`, `AnimatedSplashScreen`, `TabMotion`, `AttendanceSwipe`, and `SwipeSteps` all exist and are active.
- 6 Light-mode `AppColors` status ink-on-container pairs currently fail WCAG 4.5:1 normal-text contrast (`1.93:1–4.34:1`).

### Needs Product / Design Decision
1. **Medical & GT Rules:** Should `AttendanceEngine` honor `AppSettings.medicalCountsAsPresent` and `AppSettings.gtMode` with real Settings controls, or remain fixed rules with dead config removed?
2. **Risk Thresholds:** Binary (`>= goal` vs `< goal`) or 3-state (`safe`, `atRisk`, `danger`) with exact rules across `goalPercentage`, `minimumPercentage`, and `AppConfig.dangerThreshold` (`65.0`).
3. **Default Theme on First Install:** Align `AppSettings()` constructor (`dark` + `isAmoled: true`) and `AppSettings.fromMap` fallback (`system` + `isAmoled: false`).

---

## 10. Concise List of Unresolved Issues
1. **`AttendanceEngine` ignores `medicalCountsAsPresent` & `gtMode`** despite `AppSettings` and `GtMode` enum existing.
2. **`AppConfig.version`** (`1.0.0`) lags behind `pubspec.yaml` (`1.1.2+5`), and `SettingsScreen` goal slider (`10–100%`) disagrees with `AppConfig.minGoalPercentage` (`1.0%`).
3. **`HeaderIllustration`** `TickerMode` check should be verified alongside `SceneCard` during background/tab switches.
4. **Remaining feature widgets** still contain hardcoded radii and inline `fontFamily:` overrides outside `AppRadius` / `AppTextTheme`.
