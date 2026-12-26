# UX / UI / CX audit (read from code, not compiled or run)

Scope: Home, Train (+ live workout), Nutrition, Health, Progress, tab bar, shared kit.
Rules used: one hero action per screen, text 13pt or bigger, targets 44pt or bigger, no leading negative number, no jargon, calm and obvious (owner has ADHD).
Method: I read the Swift files. Nothing was run. Line numbers are from the current tree.

## 1. Headline findings

1. **Every tab is a long scroll of 8 to 14 blocks.** Home has about 12 blocks before "More for today". Health has about 9. Progress has 6 sub-panes with about 25 folded sections. "One next action" exists in code (PulseDashboard 118-176) but the hero rings, coach chip, workout card, stress card, vitals grid, week strip and chips all sit above or beside it.
2. **Small text is everywhere.** Count of `.pulse(size: 9...12)` in non-kit files: Train 29, Dashboard 21, Progress 13, Nutrition 9, Health 6, LiveDock 3. `.pulse(size:)` scales only a little (cap 1.35x), so 9-11pt stays tiny. This breaks the 13pt rule most on Train (day cards, recovery badge) and Home (week strip, vitals orbs).
3. **Many targets are under 44pt.** Pause button 32pt (PulseTrainView 304). Finish button `minHeight: 36` (390). Exercise counter in live bar `minHeight: 36` (LiveDock ~452). Week-strip day buttons 28pt (Dashboard 1190, 1203). Dashboard 30-32pt icon buttons (1398, 1465). Progress 30pt and 40pt icon frames (425, 654, 739). Nutrition icon circle 40pt (301, fine if the whole row is the button). Progress range chips use 12pt text (281).
4. **Two competing "Home" experiences in one file.** PulseDashboard.swift still holds old blocks (Vitals Orbs 812, Driver Strip 685, "Why this number" 639, Watch pill 760, Health Journey banner 1323). Some are reachable through "More for today". Duplicate info: Readiness appears in the ring hero, the driver strip, the coach chip, "Why this number", Health hero, and the Train recovery badge.
5. **Jargon.** Default day names are "Session A/B/C". `DayText.name` (MuscleNames.swift 40-47) even localises the pattern. Others: "Strain" with "Aim 40-60", "Readiness", "HRV", "Deload", "Volume & periodization", "Fatigue & recovery", "Session trends", "Stress & load", "Conditions & risk", "TDEE" in code paths, "Flare". Ring labels "Recovery / Sleep / Strain" on Home, plus "Readiness" elsewhere: two words for one idea.
6. **Card styles are not unified.** The kit has `pulseCard` (PulseKit 7). But Nutrition uses `pulseSurfaceGlow`, Health uses `PulseCollapsible` (own `pulseCard(padding: 0)`), Home mixes `pulseCard`, `PulseChip` and plain `RoundedRectangle` (the "More for today" bar, Dashboard ~135), Train uses solid day-colour fills and 0.5pt strokes. Corner radii vary: 14, 22, 24, 28, `Pulse.Radius.sm/md`.
7. **Nav titles waste space and differ.** Train has a solid nav bar. Home hides it. Nutrition, Health and Progress use a hidden bar with a centred 17pt title. Home has its own greeting instead.
8. **Tab bar / bottom overlap.** Tab bar is set to `.never` minimise and a solid background (ContentView 322-325), which is good. But the content uses guessed spacers (`Spacer().frame(height: 40)` Nutrition 89, Progress 152, Health, `56` Home) instead of one shared safe-area inset. On Train only, the LiveDock is a real `safeAreaInset`. Home has a session bar above the TabView, which pushes every tab down.
9. **Hero action is unclear on Home and Health.** Home hero = three rings (no action). Health hero = readiness plus chips. The one tap that matters (Start today's workout / Log food) is 3 to 5 blocks down.
10. **Strain shows as a score before a decision.** Ring caption "Aim 40-60" and a reason line. For an ADHD user, "Train hard / light / rest" should come first. The decision logic exists (StrainEngine.Decision) but is a sub-line inside the hero.

## 2. User journeys (as the code builds them)

### Home (Today)
- First open: Health primer alert after 1.2s (Dashboard 372). Then rings show "No data yet" three times. Empty state is three dashes, no clear next step.
- Daily: greeting, three rings, coach chip, workout card, Stress card, vitals grid, week strip, quick chips, "More for today" (collapsed). About 10 blocks, about 3 screens of scroll.
- Log workout: tap workout card, jump to Train. OK, but the card is the 4th block.
- Log food: quick chip "Log food" is a small horizontal chip near the bottom, opens a picker sheet, then switches tab after 0.3s delay. Two extra steps.
- Check progress: "Insights" chip, tiny, then Progress tab.

### Train
- First open: skeleton, then day picker (only if 2+ days), week strip, day hero, deload card, exercise list, plan row, tidy-days banner. Segmented "Workout / History".
- Daily: Week strip AND day picker both show the same days (duplicate). Day card has 9-12pt text (lines 764-1005).
- Start: LiveDock bottom "Start". Good pattern (one dock).
- In workout: top status row, slim toolbar (pause 32pt, Finish 36pt, grey "quiet" Finish), exercise list with sets, dock with next set. Dock text 9-11pt for "bpm" and chevrons. Rest timer swaps with Log (dock height changes, handled).
- Finish: end summary (PRs, volume vs last) exists in parts; volume-vs-last row appears mid-session as soon as one exercise is done.

### Nutrition
- First open: magic input ("Describe your meal", 56pt, good), rings, MacroBalanceCard, segmented Today / Templates / Insights.
- Daily log: strongest tab. Hero action is first. Problems: sub-caption 11pt (308), macro labels 10pt (238, 265), "Calories & nutrients" and "Supplements" folded below, three sections under a segmented control.
- Empty state: rings at 0, no "Add your first meal" guidance beyond the input bar.

### Health
- Hero (readiness), CareTeamPrompt, Narrative, Sleep score, Stress, vitals tiles, "Log today", then 6 folded groups (Sleep details, Activity, Body, Nutrition & plan, Stress & load, Conditions & risk).
- No single hero action. Overlaps Home (readiness, sleep, stress all repeated). Stress card appears on Home AND Health.
- Source chip 12pt (400-402), section header 12pt (441), 10pt tags (460, 872).

### Progress
- Empty state is good ("Your journey starts here").
- With data: 6-pane chip picker (Overview, Strength, Body, Load, History, Insights), range chips (12pt), hero, latest record, this week goal, explore list, consistency. Many nested folds (Strength has 3, Load has 5, History 2).
- Labels 9-12pt in hero (459-506), explore rows 11-12pt (634-668), body pane 11pt (749-757).

## 3. Issue table

Severity: H = breaks a rule or blocks the main task, M = hurts clarity, L = polish.

| # | Screen | Problem | Sev | Concrete fix |
|---|---|---|---|---|
| 1 | Home | 10+ blocks, hero action buried (workout card is block 4) | H | Replace block order with the target layout below. Add one `HeroActionCard` (big button "Start Upper body" / "Rest today") directly under the greeting. Move rings below it, smaller (size 84). |
| 2 | Home | Three rings + coach chip + strain reason = 5 explanations of "how am I" | H | Keep ONE `PulseScoreRing` (Recovery, size 120) and a one-line `CoachChipCard`. Show Sleep and Strain as two small tiles via `PulseVitalTile` (already exists). Delete the reason strip under the rings (PulseKit 142-153); fold its text into the coach chip. |
| 3 | Home | Dead/duplicate blocks (vitals orbs, driver strip, "Why this number", watch pill, health journey banner) | M | Delete or move behind "Details" in `ReadinessDetailView`. Keep `vitalsGrid` only. |
| 4 | Home | Text 9-12pt at lines 445-447, 476, 692-717, 783-787, 1051-1059, 1133, 1167-1194, 1258, 1404-1434, 1485 | H | Raise all to `.pulse(size: 13)` minimum. Streak badge 13pt bold. Week-strip day letters 13pt. |
| 5 | Home | Week strip 28pt circles; icon buttons 30-32pt | H | Wrap in `Button` with `.frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())`. Keep 28pt visual circle inside. |
| 6 | Home | "More for today" holds 7 cards incl. duplicates of `todayFocus` | M | Limit to: Weekly review, Daily action, Insights. Remove second `todayFocus`; remove `heroInsightCard` when already shown. |
| 7 | Home | Food and water logging is a small chip row near the bottom; picker sheet + 0.3s tab hop | M | Add a two-button row "Log food" and "Log water" (each 52pt tall, full width halves) right under the workout card. Food button goes straight to Nutrition with the magic input focused. |
| 8 | Home | "Aim 40-60" and "Strain" are jargon and numeric | M | Rename ring to "Effort today". Caption "Easy / Good / Hard" with the number secondary. Decision words: "Train hard", "Go easy", "Rest". |
| 9 | Home | First open: three "No data yet" rings | M | If no data: replace rings with one `PulseEmptyState` card: "Connect Apple Health" (primary button) + "Or just start a workout". |
| 10 | Home | Tab bar and session bar: bar is placed above TabView, shifting all tabs (ContentView 277-286) | M | Move the active-session bar into `.safeAreaInset(edge: .bottom)` above the tab bar on non-Train tabs, same as `LiveDock`. |
| 11 | Train | Week strip and day picker repeat the same days | H | Delete `pulseDayPicker`. Make `TrainWeekStrip` tappable (44pt) to switch day. |
| 12 | Train | "Session A/B/C" default names | H | Default plan names become muscle groups ("Chest and back", "Legs", "Shoulders and arms"). Migrate existing default names in `DayText.name`: map "Session A" to the first muscle-group title from the plan. Never show the letter. |
| 13 | Train | Day card text 9-12pt (lines 764-833, 982-1005, 1054-1082), "Shorter option: 20 min" 11pt | H | 13pt min. Merge badges: show only duration + exercise count under the title. Move "Focus", recovery reasons and the shorter option into a single line "Tip" row, 13pt. |
| 14 | Train | Pause 32pt, Finish 36pt, exercise counter 36pt | H | 44x44 frames. Finish: text button 44pt high, red-tinted only after all sets done. |
| 15 | Train | LiveDock 9-11pt (446, 467, 475), HR label unit 10pt | M | 13pt for "bpm", chevron icon 13pt. Keep the 15pt number. |
| 16 | Train | Pre-workout stack: segmented, week strip, picker, hero, deload, list, plan row, tidy banner | M | Order: hero (Start), exercise list, then ONE "Plan tools" row (plan + tidy days + deload). Deload becomes a line inside the hero when active. |
| 17 | Train | "Volume vs last" row appears after only one exercise and can show negative % first | M | Show only at Finish summary, lead with the positive number ("Lifted 12.4 t"), not a negative delta. |
| 18 | Train | Segmented Workout/History competes with nav title | L | Move History to a toolbar clock icon (44pt) and drop the segmented control while idle. |
| 19 | Nutrition | Primary action is good, but sub-caption 11pt, macro labels 10-12pt (238, 243, 265, 270, 308, 314, 365, 415, 429) | M | 13pt min. Drop "Speak or type what you ate" caption to 13pt or remove it. |
| 20 | Nutrition | Rings + MacroBalanceCard + 3-way segmented + Calories & nutrients + Supplements = heavy | M | One rings card (Protein and Calories). Fold `MacroBalanceCard` into a "More" row. Replace segmented with Meals list always visible; Templates and Insights become two quick-action rows. |
| 21 | Nutrition | Empty state | M | When 0 meals: replace meal list with `PulseEmptyState` "Add your first meal" with the same action as the magic bar. |
| 22 | Nutrition | Card style differs (`pulseSurfaceGlow`) | L | Use `pulseCard(tint:)`. |
| 23 | Health | No hero action; repeats Home (readiness, sleep, stress) | H | Make Health the "details" tab: hero = Sleep (last night), then Recovery, then Stress. Remove them from Home except the one ring. Hero action = "Log how you feel" (`logTodaySection` moved up, one button). |
| 24 | Health | 6 folded groups at the bottom with technical names | M | Rename: "Sleep details" to "Sleep", "Activity" to "Movement", "Body", "Nutrition & plan" to "Food plan", "Stress & load" to "Stress", "Conditions & risk" to "Health notes". Keep fold, but show one summary line per row. |
| 25 | Health | 10-12pt (400-402, 441, 460, 872) | H | 13pt min. Source chip: 13pt, 44pt tall. |
| 26 | Health | HRV, "Readiness", "load" jargon | M | "Heart recovery (HRV)" once with a "What is this?" sheet, then "Heart recovery". |
| 27 | Progress | 6 panes, 25 folds | H | Cut to 3 panes: "This week", "Strength", "Body". Merge Load, History and Insights into "This week" (as folds). |
| 28 | Progress | Tiny text (237, 264, 281, 459-506, 634-668, 749-757) and 30pt/40pt icon frames | H | 13pt min. Range chips 44pt tall, 13pt text. |
| 29 | Progress | Jargon: "Volume & periodization", "Fatigue & recovery", "Session trends", "Strength analysis" | M | "Weight lifted over time", "Tiredness", "Workout length", "Strength". |
| 30 | Progress | Hero action missing | M | Hero = one big result: "Best lift this month: Bench 80 kg, up 5". Positive first. Share button 44pt. |
| 31 | All | Bottom spacers are guessed (40/56) | M | Add one `.safeAreaInset(edge: .bottom) { Color.clear.frame(height: 24) }` via a shared `View.tabContentPadding()` in PulseKit and use it on all 5 tabs. |
| 32 | All | Nav title styles differ | L | Use `.navigationTitle` + `.toolbarTitleDisplayMode(.large)` for Nutrition, Health, Progress (gives a calm, big title). |
| 33 | All | `textTertiary` = white 50% on tinted cards (PulseDesignSystem 61) | M | Raise to 0.6 for any text under 15pt. Aim for 4.5:1 on `pulseCard` backgrounds. Check with Xcode Accessibility Inspector. |
| 34 | All | Glow backgrounds are built per tab with fixed 300-420pt circles (Dashboard 411, Train 637, Nutrition 174-179, Progress 188-193) | L | Use `PulseTabGlow(tint:)` from PulseKit everywhere. |
| 35 | All | `PulseCapsLabel` UPPERCASE at 13pt with tracking | L | Fine for labels; do not use for sentences. Use sentence case for tips. |

## 4. Target layouts (top to bottom)

Rule for all: max 6 blocks above the first fold. Everything else is one tap away.

### Home ("Today")
1. Greeting row: name, small streak flame (13pt), profile button (44pt).
2. **Hero card:** "Today: Upper body, 45 min" + big button **Start workout**. Rest day: "Rest day. Walk 20 min" with button **Log a walk**. No data yet: **Connect Apple Health**.
3. Recovery ring (one) + one-line coach tip.
4. Two buttons: **Log food**, **Log water**.
5. Two tiles: Sleep, Effort today (use `PulseVitalTile`).
6. Week strip (7 days, 44pt targets).
7. "More" fold: weekly review, daily action, insights, health summary.
Flare alert replaces block 2 only when active.

### Train
1. Nav: "Train", History icon (44pt).
2. Week strip (tap to change day).
3. **Hero day card:** name in plain words, "5 exercises, about 45 min", one tip line, big **Start** (also in LiveDock).
4. Exercise list (collapsed to names, tap to expand).
5. "Plan tools" row (edit plan, tidy days, deload).
Live: slim top bar (pause 44, timer, Finish 44), current exercise, set rows, dock with big **Log set**, rest timer. Finish summary: positive wins first (PRs, total lifted), share button.

### Nutrition
1. **Describe your meal** bar (keep).
2. One rings card: Protein and Calories (13pt labels).
3. Today's meals list (timeline) with empty state.
4. Water and supplements row.
5. "More": macro balance, templates, insights.

### Health
1. Hero: Sleep last night (ring + one sentence).
2. Recovery and Stress as two tiles.
3. **Log how you feel** (one button).
4. Coach narrative (one card).
5. Six folds, renamed, each with a one-line summary.

### Progress
1. Hero win card (best lift or streak, positive first) with Share.
2. This week goal ring + next step.
3. Segmented 3 panes: This week, Strength, Body.
4. Range chips (44pt) under the pane picker.
5. Folds inside each pane, max 3 each.

## 5. Order of work (smallest first, biggest gain)
1. Text floor: run a find and replace on every `.pulse(size: 9|10|11|12` to 13 in Train, Home, Nutrition, Health, Progress, LiveDock. Fix lines that then overflow with `lineLimit(2)`.
2. Targets: add `.frame(minWidth: 44, minHeight: 44)` plus `contentShape` to the listed buttons.
3. Rename Session A/B/C and the jargon list.
4. Home: add `HeroActionCard`, cut blocks to the target list.
5. Train: remove `pulseDayPicker`, merge badges.
6. Progress: cut to 3 panes.
7. Health: reorder hero, remove Home duplicates.
8. `tabContentPadding()` + `PulseTabGlow` everywhere.
Compile and test after each step. Nothing here has been built.
