# 07 UX review: readability in real gym use

Method: read code only (nothing run or compiled). Line numbers are from the current tree. The owner reports text size and colour problems and will send screenshots; this file gives the numbers to judge them against.

## 1. Context rules (numbers)

| Context | Viewing | Min body text | Min secondary | Contrast (text on its real background) |
|---|---|---|---|---|
| Gym, mid-set (arm's length 50-70 cm, glare, sweat, one hand) | Glance under 1 s | Values 17pt+ semibold, hero values 34-40pt | 13pt, never lighter than white 70% | 7:1 for anything read mid-set |
| Gym, between sets (rest, phone in hand) | 1-3 s | 15pt | 13pt | 4.5:1 minimum, aim 7:1 |
| Desk or sofa (Home, Nutrition, Progress) | Read | 15pt body | 13pt hard floor | 4.5:1 body, 3:1 for big (24pt+) or icons |

Why: Apple HIG minimum 11pt is a desktop-distance floor. At arm's length the same angular size needs about 1.3-1.5x. Sweat and glare cost roughly 30% of effective contrast, so we design for 7:1 where the user is moving. Fitts's law: bigger and nearer the thumb wins. One-handed reach is the bottom 40% of the screen.

Hard rules:
1. **Floor 13pt for any text.** Anything the user must read while lifting is 17pt+. Anything they act on (weight, reps, rest time, Log button) is 17pt+ and semibold or heavier.
2. **Tap targets.** 44x44pt minimum anywhere. 56pt+ for in-set actions (sweaty thumbs, gloves). 8pt minimum gap between two targets, 12pt+ between a destructive action and a primary one.
3. **Tertiary text (white 50%, 5.3:1 on canvas, 4.6-4.9 on tint) is only for non-essential, 13pt+, never data.** Raise `textTertiary` to white 60% (PulseDesignSystem.swift:61), which gives about 7:1 on canvas.
4. **Colour never carries meaning alone.** Pair every state colour with an icon or word (see section 2).
5. **Font weight over colour for emphasis.** Under 15pt use semibold minimum (thin strokes vanish in glare). No `.medium` under 15pt.

## 2. Colour and state meaning (one meaning each)

| Colour | Means | Always paired with |
|---|---|---|
| Day/session tint | "This is your workout", the primary button | Label text |
| Green (positive) | Done, PR, ready to go | Checkmark, "PR", or "Ready" word |
| Amber (warning) | Overdue rest, go easy | Word ("Overdue") |
| Red (critical) | Only stop/delete/over limit; NOT heart-rate zones as text | Icon or word |
| Grey | Not yet done or past data | Position (below the current set) |
| Blue/hydration | Water, and currently also 1RM text (ExerciseCardView 1253, 1849): confusing | Change 1RM to textSecondary |

Fixes: Overdue is amber text on the dark dock (LiveDock 296-ish); add a clock or "!" icon. The HR number takes its zone colour (LiveDock 471); zone colours (blue, violet) under 5:1 are hard to read, so keep the number white and show the zone as a small dot plus word. Violet/ai text is 4.5:1, borderline: do not use it for text under 17pt.

## 3. Information priority per moment (what must be biggest)

- **Mid-set (logging):** 1) weight and reps being logged, 2) the Log button, 3) "last time" reference, 4) rest timer when active, 5) everything else (HR, 1RM, RPE, tags) is at most 13pt and can hide.
- **Resting:** 1) countdown time, 2) next set preview (weight x reps), 3) Skip/Start set, 4) -15/+15. Nothing else.
- **Finish:** 1) one headline win, 2) PR list, 3) total lifted, 4) share.
- **Home glance (under 2 s):** 1) one decision ("Start Upper body" / "Rest"), 2) one recovery number, 3) protein/steps progress.
- **Food logging:** 1) the input, 2) protein remaining, 3) calories.

## 4. Density limits

- Live workout: max 5 distinct text styles on screen, max 3 colours besides white/grey. The focused set shows value, last-time line, stepper. Completed rows show one line only (value + PR badge). HR, 1RM, RPE chip move into a tap-to-expand detail.
- Rest dock: max 4 elements (time, state word, next set, 3 buttons).
- Home: 6 blocks above the fold (already in spec). Nutrition: 5.
- Rows: max 3 pieces of data per row at 13pt; more is a second line or a detail sheet.

## 5. Concrete changes per screen

### Starting a workout (Train hero + LiveDock start)

| Element | Current (file:line) | Recommended | Reason |
|---|---|---|---|
| Start button | LiveDock.swift:157, 170: 18pt bold, 60pt tall, full width | Keep. Add "6 exercises, about 45 min" under it at 15pt secondary (not 13 tertiary) | One hero action, Fitts: big, bottom, thumb zone |
| Pre-workout exercise number badge | LiveDock.swift (PulseSlimExerciseRow ~503): 13pt in 30pt circle | Fine as decoration; row title `.subheadline` (about 15pt) bump to 17pt semibold | Scanning list while standing |
| Pre-start exercise detail rows | ExerciseCardView.swift:144-154, 373, 405: 11pt | 13pt min, semibold | Rule 1; text floor |
| Body diagram "Front/Back" | ExerciseCardView.swift:110, 114: 9pt | 13pt or remove | Below floor |

### Logging a set mid-workout (ExerciseCardView, LiveDock)

| Element | Current | Recommended | Reason |
|---|---|---|---|
| Focused set weight/reps value | ExerciseCardView.swift:1960: 40pt bold, 56pt buttons | Keep. Best element in the app. Make the unit adjacent (kg/reps) 17pt secondary | Glanceability |
| Caption under value ("kg", "reps") | :1966: 11pt medium tertiary | 15pt semibold, textSecondary | Unit is data; 11pt tertiary fails |
| Quick step strip +/- | :1440-1448: 13pt, `minHeight: 40` | 17pt semibold, `minHeight: 48` | Under 44pt, small text on the most-used control |
| "Same ✓" quick repeat | :1535: 12pt bold | 17pt bold, 48pt tall, full row width; this is the fastest log path | Speed: one tap |
| Completed row value | :1840: 16pt semibold | 17pt semibold, white | Consistent with 17pt rule |
| Completed row set tag (W, D) | :1830: 10pt bold secondary | 13pt bold, tint + letter | Floor |
| PR badge in row | :1841, 1480: 10-11pt black | 13pt black, icon "arrow.up" beside | Floor; colour+icon |
| 1RM / HR / RPE labels | :1849, 1855, 1862, 1489-1494: 11pt medium | 13pt semibold, white 70%; hide HR and 1RM until tapped | Density; sweat |
| Previous-set column | :1060, 1066: 9pt; arrow 8pt (:1072) | 13pt semibold, textSecondary; arrow replaced by "+2.5" green text (never colour alone) | Worst offender (9pt) |
| Upcoming sets | :1905-1920: 14pt medium, `minHeight: 40` | 15pt semibold, `minHeight: 44` | Target and text |
| Done check button | :1819: 44x44 | Keep; 22pt icon to 24pt | Meets floor |
| Undo | LiveDock.swift:287-297: 14pt bold, 44pt tall | Keep; 15pt | OK |
| "Logged" confirmation | LiveDock.swift:349: 13pt secondary | 15pt semibold + green check | Confirms action, not colour only |
| Exercise counter "2/6" | LiveDock.swift:442: 15pt bold, 44pt | Keep, 17pt | Glance |
| HR in dock | LiveDock.swift:467-475: 13-15pt, number zone-coloured | 17pt bold white; zone shown by dot + word | Contrast (section 2) |
| Row swipe to log | ExerciseCardView.swift (swipeOffset) | Do not rely on it: always show a visible 44pt check | Discoverability, gloves |

### Resting between sets (LiveDock rest mode, 255-335)

| Element | Current | Recommended | Reason |
|---|---|---|---|
| Countdown | LiveDock.swift:261: 36pt bold | 56pt heavy rounded monospaced, white; green only when "Ready" | The rest timer is read from 1-2 m while tying shoes or drinking |
| State word | :266: 15pt bold | 17pt bold with icon (clock / check / "!") | Not colour only |
| Progress bar | :281: 4pt tall | 8pt tall, 3:1 vs track (track white 8% is too faint: make 16%) | Non-text contrast 3:1 |
| Next-set preview | :287: 15pt semibold | 20pt semibold ("Bench 80 kg x 8") | It is the thing you prepare for |
| -15 / +15 | :327: 64x48, 15pt | 72x52, 17pt bold | Sweat; mis-tap risk next to Skip |
| Skip rest | :310-312: 16pt, 48pt tall, tinted fill is grey 14% when not ready | 17pt bold, 52pt tall, keep fill contrast 4.5:1 with white text; grey fill 14% fails | Primary action visibility |
| Gap between -15/+15 and Skip | 8pt | 12pt | Fitts: avoid wrong tap |

### Finishing (SessionCelebrationView)

| Element | Current | Recommended | Reason |
|---|---|---|---|
| Headline | :164-168: 44pt icon, 34pt heavy | Keep; headline is one positive win | Peak-end rule: end positive |
| Stat numbers | :216-284: 24-30pt | Keep. Labels beneath must be 13pt+ secondary (check; no sub-13 found in this file) | Good |
| Order | PRs, then total lifted, muscles, share (spec) | Confirm Share and Done are 52pt tall; Done is the hero, Share secondary | One hero action |
| Negative deltas | spec | Never first. If lower than last time, show "Lifted 9.2 t" with no arrow | CLAUDE.md rule 3 |

### Logging food (PulseNutritionView)

| Element | Current | Recommended | Reason |
|---|---|---|---|
| Magic input bar | :327: 56pt | Keep, placeholder 17pt | Hero action |
| Meal rows | :449, 477: 48-52pt | Keep. Calories 17pt semibold, name 17pt, macros 13pt | Row glance |
| Remaining protein | ring card | Biggest number on screen (34pt+): "42 g to go", not "-42" | Positive framing |
| Secondary buttons | :537: 44pt | Keep; spacing 8pt+ | OK |
| Macro colours | protein/carbs/fat | Add letter (P, C, F) next to colour | Colour-blind (8% of men) |

Grep found no sub-13pt text in this file (already fixed in build 46).

### Glancing at Home (PulseDashboard)

| Element | Current | Recommended | Reason |
|---|---|---|---|
| Hero decision line | HomeTodayHero (:208) | 24pt bold sentence + one 56pt button | Hick's law: one choice |
| Recovery number | ring | 40pt+ in ring, word "Good/Easy/Low" 17pt next to it | Word plus number plus colour |
| Tiles (Sleep, Effort) | PulseVitalTile | Value 28pt, label 13pt secondary | Glance |
| Week strip | 44pt targets (spec) | Day letter 13pt, today marked with filled shape plus bold, not colour only | State not colour only |
| Streak | 13pt | 15pt bold with flame icon | Reward visibility |

## 6. Global fixes (do first)

1. `textTertiary` white 50% to 60% (PulseDesignSystem.swift:61). One line, helps every screen.
2. Replace every `.pulse(size: 8...12)` in ExerciseCardView.swift (about 60 uses in lines 110-2326) with 13 minimum. Key lines: 1060, 1066, 1072, 110, 114, 459, 475, 736, 860, 1830, 1841, 1849-1862.
3. Replace `.font(.caption)` / `.caption2` in ExerciseCardView.swift (232, 243, 260, 482, 653, 655, 880, 888): caption is 12pt, caption2 is 11pt. Use 13pt semibold.
4. Set row min height 44 (lines 1448 `minHeight: 40`, 1917 `minHeight: 40`, 2410 `height: 28`).
5. Rest timer 56pt; value stays 40pt; picker/stepper 17pt.
6. Add a "Gym mode" check: in the live session force text to white 85% and weight semibold (bright-light or high-contrast). Optional, measured by owner screenshots.
7. Dynamic Type: `Font.pulse(size:)` scales only to 1.35x. For live values allow up to 1.6x with `minimumScaleFactor(0.6)` so they never truncate.

## 7. What to check in owner screenshots

- Any text on a tinted card that is tertiary grey (hard to read).
- Colour-only states (coloured HR number, coloured +/- trend).
- Small text near the set rows (previous column, 1RM, RPE).
- Rest timer legibility from 1 m.

## 8. Honest limits

Based on code and the build 48 contrast facts in 05_measurements.md. No pixels seen. Contrast values for white-on-colour buttons (tint fills) were not measured; check green, amber and the day tints with white 17pt text (need 4.5:1; amber with white fails, use dark text on amber).
