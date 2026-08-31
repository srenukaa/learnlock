# LearnLock UI Redesign — Match Mockup Specifications

## Background

The LearnLock app currently has a fully functional codebase with an "Atelier" editorial design system (ink-black hard shadows, paper surfaces, brutalist buttons). The user has provided **pixel-precise mockups** and a detailed specification for a completely different visual identity: **soft pale-yellow, frosted-glass cards, minimalist rounded corners, and clean pill-shaped controls**.

This plan covers a **full visual redesign** of all screens—onboarding (9 screens), home dashboard, app lock screen, and settings—to match the mockups exactly, while preserving all existing functional logic (state management, native bridge, question pipeline, routing).

> [!IMPORTANT]
> **This is a visual/UI-only refactor.** All business logic, providers, repositories, native bridge calls, routing, and data models remain unchanged. The functional skeleton is solid; we are re-skinning every screen.

---

## User Review Required

> [!WARNING]
> **Color token overhaul.** The mockup colors differ significantly from the current Atelier palette. The new palette will be:
> | Token | Current | New (Mockup) |
> |-------|---------|-------------|
> | Background | `#FFFDF5` (warm paper) | `#FBF6CA` (soft pale-yellow) |
> | Card surface | `#FFFFFF` (opaque white) | `rgba(255,255,255,0.7)` (frosted glass) |
> | Primary text | `#0F0F0E` (near-black) | `#161616` (deep obsidian charcoal) |
> | Accent | `#FFD400` (marker yellow) | `#FFD439` (warm golden-yellow) |
> | Muted text | `#7A7768` | `#7A786A` |
> | Card border | `#DDD8C0` (1.2px) | `rgba(255,255,255,0.3)` (1px crisp) |

> [!IMPORTANT]
> **Design system shift: Hard shadows → Frosted glass.** The current `GlassContainer` defaults to opaque paper + 3px ink hard-shadow. The mockup uses `BackdropFilter` blur + semi-transparent white overlays + hairline borders. The `GlassContainer` will be updated to default to frosted-glass mode, and the `hardShadow` parameter will be deprecated/removed.

> [!IMPORTANT]
> **Onboarding structure change.** The current flow has **8 steps** (Welcome → Name → Topics → Difficulty → Apps → Timer → Permissions → Generation). The mockup has **9 screens** adding a **Review Selections** screen between Timer and Permissions, and renaming/restyling the final Generation page to an "All Set" celebration screen. The `_step` indices and `PageView` children array will change.

> [!IMPORTANT]
> **Button style change.** Current primary button: ink-black fill, ink border, hard offset shadow, 18px radius. Mockup: ink-black fill, **no visible border**, **no hard shadow**, **stadium/pill shape** (border-radius 999 or ~28px), with a trailing `→` arrow. The `AppButton` widget needs a significant visual rework.

> [!IMPORTANT]
> **Bottom nav style change.** Current: floating paper slab with ink hard shadow and accent pill selection. Mockup: rounded white floating bar with simpler icon+label items, active item shown by a soft yellow pill fill (no hard shadow, no ink border).

---

## Open Questions

> [!IMPORTANT]
> **Q1: Hero illustrations.** The mockups show 3D glossy padlock illustrations (Intro screen, All Set screen). Currently the app uses `assets/images/learnlock_hero.png`. Should I:
> - **(A)** Use placeholder icons/emojis that approximate the mockup shapes (padlock icon composites), allowing the app to build immediately?
> - **(B)** Generate the 3D illustrations using the image generation tool and embed them as PNG assets?
> - **(C)** Keep the existing `learnlock_hero.png` asset for now with a TODO to replace later?

> [!IMPORTANT]
> **Q2: Timer gauge.** The mockup shows a "yellow speed-meter gauge" on the Set Timer screen. The current implementation uses a large accent card with preset buttons + slider. Should I:
> - **(A)** Build a custom `CustomPainter` arc gauge that looks like a speedometer?
> - **(B)** Use a simpler circular progress indicator styled yellow with +/- buttons (closer to the mockup, faster to build)?

> [!IMPORTANT]
> **Q3: App icons.** The mockup shows real app icons (Instagram, YouTube, etc.) in the apps list. The current implementation shows a letter avatar (first character). On a real device, the native bridge provides app labels but not icons. Should I:
> - **(A)** Keep the letter-avatar approach (functional, works without native icon extraction)?
> - **(B)** Add a native Kotlin method to extract actual app icons as base64/byte data and display them?

> [!IMPORTANT]
> **Q4: Review screen editability.** The mockup shows pencil "edit" icons on each row of the Review screen. Should tapping edit:
> - **(A)** Navigate back to the corresponding onboarding step (e.g., tap edit on "Topics" → jump to step 3)?
> - **(B)** Open an inline bottom sheet for quick edits without leaving the review screen?

---

## Proposed Changes

### Component 1: Design Tokens & Theme

#### [MODIFY] [app_colors.dart](file:///d:/learnlock/app/lib/src/core/theme/app_colors.dart)

Update all color constants to match the mockup palette:
- `canvas` → `Color(0xFFFBF6CA)` (soft pale-yellow background)
- `paper` → `Color(0xFFFFFFFF)` stays white but will be used with opacity in `GlassContainer`
- `ink` → `Color(0xFF161616)` (deep obsidian charcoal)
- `muted` → `Color(0xFF7A786A)`
- `accent` → `Color(0xFFFFD439)` (warm golden-yellow)
- Add new tokens: `glassFill = Colors.white.withOpacity(0.7)`, `glassBorder = Colors.white.withOpacity(0.3)`
- Update dark mode counterparts proportionally

#### [MODIFY] [app_theme.dart](file:///d:/learnlock/app/lib/src/core/theme/app_theme.dart)

- Increase `buttonRadius` from `18.0` to `28.0` (stadium/pill)
- Remove hard shadow from elevated/filled button styles
- Update `cardTheme.shape` border radius from `20` to `24`
- Remove ink border from primary button (`side: BorderSide.none`)
- Update `inputDecorationTheme` border radius from `16` to `24` (more rounded)
- Update chip border radius to `999` (already pill)
- Set `appBarTheme.backgroundColor` to transparent (screens manage their own header)

---

### Component 2: Core Widgets

#### [MODIFY] [glass_container.dart](file:///d:/learnlock/app/lib/src/core/widgets/glass_container.dart)

Major rework to match mockup's frosted-glass aesthetic:
- **Default mode** changes from "paper with hard shadow" to "frosted glass" (`blur: 12` default instead of `0`)
- Default surface: `Colors.white.withOpacity(0.7)` (light) / `Colors.white.withOpacity(0.08)` (dark)
- Default border: `Colors.white.withOpacity(0.3)`, width `1.0` (not `1.2`)
- Remove `hardShadow` parameter — replace with subtle soft shadow (`blurRadius: 20, opacity: 0.08`)
- Keep `AtelierCard` and `AccentCard` but update them to use the new defaults
- Add `borderRadius: 24` default (was `20`)

#### [MODIFY] [app_button.dart](file:///d:/learnlock/app/lib/src/core/widgets/app_button.dart)

Restyle to match mockup's pill buttons:
- Primary: solid black fill `#161616`, white text, **stadium shape** (`borderRadius: 999`), no border, no hard shadow
- Include trailing `→` arrow icon by default for primary "Continue" buttons (add `trailingArrow` parameter)
- Accent: golden-yellow fill `#FFD439`, black text, stadium shape
- Remove the hard-shadow animation entirely — use a subtle press scale only (current `_press` controller, but `hardShadow = false` always)
- Minimum height: `56` stays

#### [MODIFY] [app_bottom_nav.dart](file:///d:/learnlock/app/lib/src/core/widgets/app_bottom_nav.dart)

Restyle to match mockup's floating white nav bar:
- Container: white fill, `borderRadius: 28`, subtle soft shadow (no ink hard shadow), thin `1px` border `rgba(0,0,0,0.06)`
- Active pill: soft yellow fill `#FFD439`, no ink border
- Icons: slightly larger (`22`), labels `fontSize: 11`
- Remove hard shadow `BoxShadow(color: ink, offset: Offset(3,3))`

#### [MODIFY] [select_chip.dart](file:///d:/learnlock/app/lib/src/core/widgets/select_chip.dart)

Update selection states to match mockup:
- **Selected**: black background `#161616`, white text, yellow checkmark icon ✓
- **Unselected**: frosted white glass card, dark text, plus `+` icon
- Border radius stays `999` (pill)
- Remove hard shadow on selected state

#### [MODIFY] [section_header.dart](file:///d:/learnlock/app/lib/src/core/widgets/section_header.dart)

Minor typography adjustments to match mockup header styles.

#### [MODIFY] [segmented_progress.dart](file:///d:/learnlock/app/lib/src/core/widgets/segmented_progress.dart)

Restyle progress dots to match mockup's page indicator dots (small circles at bottom of onboarding screens).

---

### Component 3: Onboarding Flow (9 Screens)

#### [MODIFY] [onboarding_flow.dart](file:///d:/learnlock/app/lib/src/features/onboarding/onboarding_flow.dart)

This is the largest change — ~1059 lines need significant visual rework. The **functional logic stays identical** but every sub-widget's `build()` method gets restyled.

**Structural changes:**
1. Add a **9th page** (`_ReviewPage`) between Timer and Permissions
2. Update `_step` indices: `0`=Intro, `1`=Name, `2`=Topics, `3`=Difficulty, `4`=Apps, `5`=Timer, `6`=Review, `7`=Permissions, `8`=AllSet
3. Update labels array to 9 entries
4. Move `_generateInitialBatch()` trigger to step 8 (was step 7)
5. Update `_canContinue` switch for the new indices
6. Change bottom CTA text for step 7 → "Looks Good, Continue →" (golden-yellow accent button)

**Per-screen visual changes:**

##### Screen 1: Intro (`_IntroPage`)
- **Current**: Editorial text "Trade doomscroll for deep work", 2×2 feature bento grid, callout card
- **Mockup**: Centered 3D padlock illustration, "LearnLock" title, "Lock distractions. Unlock your best." subtitle, description text, black pill "Let's Get Started →"
- Rework layout to vertically-centered single-column. Remove feature bento grid and callout. Use `Image.asset` for hero illustration.

##### Screen 2: Name (`_NamePage`)
- **Current**: Waving hand circle, "Let's make this personal", input with privacy callout
- **Mockup**: Back arrow, "Nice to meet you! 👋", soft yellow round avatar icon, white rounded input "Enter your name" with person icon, helper text
- Restyle: yellow circle avatar instead of accent circle with wave, simpler layout, cleaner input card

##### Screen 3: Topics (`_TopicsPage`)
- **Current**: "Shape your desk", categorized topic catalog with sections
- **Mockup**: "Choose 2 to 5 topics you want to learn", white search bar, 2-column grid of pill topic buttons, "3 topics selected" counter
- Rework grid layout from `Wrap` to `GridView.count(crossAxisCount: 2)` for strict 2-column layout. Remove category sections — show flat list. Selected chips: black with yellow check. Unselected: white glass with plus.

##### Screen 4: Difficulty (`_DifficultyPage`)
- **Current**: Per-topic difficulty cards with 3-way toggle
- **Mockup**: Three vertical white cards (Beginner/Intermediate/Advanced) with icon, description, and radio-style selection
- **Key change**: Mockup shows a **single global difficulty** selection (not per-topic). However, per AGENTS.md spec: "Per-topic difficulty (beginner/intermediate/advanced)". 
  - **Decision**: Keep per-topic difficulty (spec wins), but restyle the cards to match the mockup's vertical card layout with icon + description + radio circle.

##### Screen 5: Apps (`_AppsPage`)
- **Current**: Text-heavy, letter avatars, toggle switches
- **Mockup**: Search bar, "Selected (3)" section with yellow check/remove, "All Apps" section with plus icons, real app icons
- Restyle tiles: cleaner cards, yellow accent for selected state, remove toggle switches → use check/plus icons

##### Screen 6: Timer (`_TimerPage`)
- **Current**: Large accent card with time presets, slider
- **Mockup**: Large white card with yellow speed-meter gauge, big number display, minus/plus round buttons
- Replace preset row + slider with a centered gauge display and `−` / `+` buttons in round containers

##### Screen 7: Review (`_ReviewPage`) [NEW]
- **New screen** — "Let's review your selections"
- Large white glass card with 4 rows:
  - Topics (count) — list of selected topics — pencil edit icon
  - Difficulty — selected level — pencil edit icon  
  - Locked Apps (count) — list of selected apps — pencil edit icon
  - Unlock Time — selected minutes — pencil edit icon
- Bottom: **Golden-yellow** accent button "Looks Good, Continue →"
- Tapping edit icons navigates back to the corresponding step

##### Screen 8: Permissions (`_PermissionsPage`)
- **Current**: "Grant the desk keys", permission cards with Enable buttons
- **Mockup**: "Almost there! Enable permissions", 4 white rows with green "Granted" badges or yellow "Open" button
- Restyle to simpler list rows, green badge for granted, yellow outlined button for pending

##### Screen 9: All Set (`_GenerationPage` → `_AllSetPage`)
- **Current**: Spinning animation circle with "Building your paper bank" text
- **Mockup**: Two-phase: first show "Preparing your questions..." with progress bar, then transition to "You're All Set!" with 3D golden shield + confetti + "Go to Home →" button
- Add a state transition: `_generating = true` shows progress phase; `_generating = false` shows celebration phase

**Header/progress bar changes:**
- Replace current editorial header (back button + "TOPICS • 3/8" + segmented progress) with simpler dots indicator at bottom of each page (matching mockup's row of dots)
- Back arrow: simple `Icons.arrow_back_ios_rounded` in top-left, no border box

---

### Component 4: Home Dashboard

#### [MODIFY] [home_shell.dart](file:///d:/learnlock/app/lib/src/features/home/home_shell.dart)

- Replace the custom `PreferredSize` header with a simpler top bar: "LearnLock" text with lock icon on left, notification bell icon on right
- Update `AppBottomNav` item labels: "Home", "Apps", "Settings" (currently "Desk", "Apps", "Settings")

#### [MODIFY] [home_dashboard.dart](file:///d:/learnlock/app/lib/src/features/home/home_dashboard.dart)

Restyle to match mockup dashboard layout:

1. **Focus Score Card**: Circular progress meter (green arc) showing "82%" with "Today's Focus Score" title. Right side: stats rows for "Correct Answers: 24", "Wrong Answers: 5", "Questions Answered: 29", "Accuracy: 82%". Replace `_LearningOverview` widget.

2. **Overview (Today) Row**: 4 equal-width quick-stat pills in a horizontal scroll: Correct (green ✓), Wrong (red ✗), Emergency (yellow ⚠), Focus Time (clock icon). Replace the current 2×2 `_MetricAccent`/`_MetricPaper` grid.

3. **Topic Performance Card**: Replace `_TopicRow` layout with horizontal progress bars showing topic name, percentage, and colored bar. Add "Strongest Topic" trophy badge for highest accuracy. Add "View Details" link. Add edit option linking to topics management.

4. **Restricted App Usage Card**: New card with bar chart showing app usage timing per locked app (Instagram, YouTube, etc.) with app icons on top of each bar and usage in minutes. This replaces or supplements `_InlinePaperStat`.

5. **Questions Left Card**: "18 Usable Questions" with a "Refill Soon" tag button. When pressed, trigger refill and show "Refill Successful" toast. Show a mini bar chart of usage.

6. **Your Selected Topics**: Horizontal scrollable row of topic chips with difficulty badges, "Edit" link, "+N" overflow indicator. Reuse existing `home_topics_widget.dart`.

7. Remove `_EnforcementBanner` (bulky), replace with a simpler permission alert if needed.
8. Remove `_SparklinePainter` (unused in mockup).
9. Remove Practice CTA card (not in mockup).

---

### Component 5: App Lock Screen

#### [MODIFY] [apps_screen.dart](file:///d:/learnlock/app/lib/src/features/apps/apps_screen.dart)

Restyle to match mockup:

1. **Header**: Shield icon + "App Lock" title + "Select apps to lock and stay focused." subtitle
2. **Toggle tabs**: Two pill tabs "Locked Apps (5)" (active yellow) and "Unlocked Apps" — replace the current section-based layout with a `SegmentedButton` or custom toggle
3. **Search bar**: White pill search bar with sort dropdown ("A-Z")
4. **App list cards**: Each card shows app icon (or letter), name, yellow "15 min" badge, trailing arrow `>`. Remove toggle switches — show simple list items
5. **Bottom CTA**: Full-width black pill button "+ Add / Remove Apps"
6. Remove timer editing from this screen (it's in settings)

---

### Component 6: Settings Screen

#### [MODIFY] [settings_screen.dart](file:///d:/learnlock/app/lib/src/features/settings/settings_screen.dart)

Restyle to match mockup sections:

1. **Header**: Shield icon + "Settings" title + "Customize LearnLock to fit your needs." subtitle
2. **General section**: White glass card with rows:
   - Theme → "System" value (tap to change)
   - Focus Time (Unlock Duration) → "15 minutes"
   - Language → "English"
   - Difficulty Reminder → "On" toggle
3. **Topics section**: "Manage Topics" row with "5 Topics" count → navigates to topic manager. Below: horizontal row of topic chips with difficulty badge (e.g., "History • Intermediate", "Science • Beginner")
4. **Permissions & Access section**: 4 rows with green "Granted" / yellow "Ignoring" / green "Running" status badges:
   - Usage Access
   - Display Over Other Apps
   - Battery Optimization
   - Foreground Service
5. **About section**: 
   - "How LearnLock Works" → expandable or navigable detail page with the full description text
   - "About LearnLock" → app info
6. **Backend section**: API Base URL + App version "1.0.0"
7. Remove debug toggle (keep in code but hide from main UI, or move to a long-press easter egg)

---

### Component 7: Assets

#### [NEW] `app/assets/images/` — Hero illustrations

Depending on Q1 answer, either:
- Generate 3D padlock, book, shield illustrations as PNG assets
- Or use placeholder icon composites

---

## Verification Plan

### Automated Tests
```bash
cd d:\learnlock\app && flutter analyze
cd d:\learnlock\app && flutter test
cd d:\learnlock\backend && .venv\Scripts\python -m pytest -q
```
All existing tests must continue to pass since we're only changing UI code, not business logic.

### Build Verification
```bash
cd d:\learnlock\app && flutter build apk --debug
```
The debug APK must compile successfully (proves all Kotlin + Dart code is consistent).

### Manual Verification
1. Run on Android emulator: `flutter run` in `app/`
2. Walk through all 9 onboarding screens — verify layout matches mockups
3. Verify home dashboard cards, bottom nav, app lock screen, and settings
4. Verify dark mode variant looks consistent
5. Verify all functional flows still work (topic selection, app locking, permissions, question generation)
