# Paya market benchmark, whole app (Dec 2026)

Evidence note. Web search gave real facts on watchOS 26, Hevy/Strong/Fitbod, nutrition logging, Bevel/Whoop and Strava. It gave almost nothing on Oura, Athlytic, Ladder, Future, Cronometer UI, widgets or Live Activities per app, and no iOS 26 Fitness-app detail. Those rows are marked (E) = established practice I know, not freshly sourced. Most comparison posts are written by rival apps (Hevy, Jefit, SensAI, MacroFactor, Fitbod), so verdicts are biased. Nothing in Paya was compiled or run; code claims come from grep.

## What the search actually confirmed
- watchOS 26: Workout app got its biggest layout change, four corner buttons (Views, Custom Workout, Pacer, Race Route), Liquid Glass, and Workout Buddy (spoken, data-based motivation, needs iPhone with Apple Intelligence). Reviewers were lukewarm. Lesson: voice coaching is easy to copy, but only if it cites real data.
- Hevy = community and value pick. Strong = minimalist logger with the more polished Watch app (reviews). Fitbod = auto-generated workouts, dearest (about $96/yr). Prices conflict across sources; check the App Store.
- Nutrition: barcode is fastest for one packaged item. Photo AI is best for multi-food plates (MacroFactor's own words, still labelled beta). Photo AI sits behind paid tiers at Cronometer (Gold) and MyFitnessPal (premium). Accuracy numbers are competitor-sourced; ignore them.
- Bevel won Apple Watch App of the Year 2026 and Whoop is suing it over look-and-feel. Lesson: copy patterns (rings, one sentence, one action), not Whoop's exact screens.
- Strava: weekly streak stickers for sharing, coach-designed strength workouts (strength is now a battleground). Gentler Streak: streak status can be set to illness, injury or holiday, plus a Morning Check-In notification and a rebuilt, lighter share sheet.

## Area by area
Rank = impact vs effort (A = do first).

| Area | Best in class (who) | Pattern | Paya recommendation | Rank |
|---|---|---|---|---|
| Onboarding | Fitbod, Oura (E) | 5-7 questions, goal first, a preview of the result, permission asks explained one by one | Check `OnboardingView`: goal, level, kit, then ONE "your first day" preview. Ask HealthKit only after showing why | B |
| Settings | Apple Health, Hevy | Grouped lists, units, rest defaults, export, one "Data and privacy" page | Settings is big and has small text (05_measurements). Group into 6 sections, 13pt+ | B |
| Exercise library and detail | Hevy, JEFIT, Fitbod | Search plus muscle and equipment chips, loop video or image, "last 5 sessions" chart, PR list, notes | Paya has library, history sheet, sparkline, alternatives. Add per-exercise PR list and notes on the detail page | B |
| History | Strong, Hevy | Calendar plus list, tap for full workout, copy as template | Add "repeat this workout" from any past session if not there | A |
| Workout detail and summary | Hevy, Strava | Calm summary: PR badges first, volume delta in green, muscle map, share. Strava: map and splits | Summary exists (`SessionCelebrationView`). Lead with PRs, never a negative delta | A |
| Body measurements | Apple Health, Hevy (E) | Trend line with smoothing, weight plus waist/arms, goal line | `BodyTrackingView` and `ExerciseMeasurement` exist. Add 7-day smoothed weight like MacroFactor, and one-tap add | B |
| Photos | Strong/Hevy have none; coaching apps (E) | Front/side/back slots, same-pose overlay, date slider | Compare picker exists (`compareSelection`). Add pose guide overlay and a slider reveal | C |
| Nutrition logging | MacroFactor, Cronometer, MFP | Recents first, barcode, label scan, text/voice, photo for plates, "repeat meal" | Paya has barcode, label OCR, photo (Gemini), describe, templates. Gap is speed: make "Repeat yesterday" and recents the first row | A |
| Recipes and meal templates | Cronometer, MacroFactor | Build a recipe from ingredients, portion it, save as one-tap item | Only `SavedMealTemplate`/`CustomMealTemplate` found. No recipe builder with servings. Add | B |
| Water | Apple Health, WaterMinder (E) | Three quick buttons (glass, bottle, custom), widget, Live-style progress | `WaterStore`, `WaterQuickSheet`, `HydrationWidget` exist. Fine; add Lock Screen and Watch quick-add | C |
| Sleep | Oura, Whoop, Apple (iOS 26 sleep score, E) | Score ring, stages, debt, "bed by" tonight | Score, debt, stages exist. Add bedtime prompt and notification | A |
| Cycle tracking | Oura, Apple Health, Clue (E) | Period log, prediction, phase on every chart | Only `CycleAwareCard`/engine (phase-adapts training). No period logging or prediction found (`logPeriod` grep empty). Add log plus HealthKit read/write | B (L effort) |
| Notifications | Gentler Streak, Whoop | Few, specific, morning check-in, time-zone aware | Reuse weekly recap and PR notifications; add one Morning Check-In with a number in it. Cap at 2 a day | B |
| Widgets and Live Activity | Hevy, Strong (E) | Lock Screen rest timer, next set, complete button; small readiness ring widget | Paya has 4 widgets, a Live Activity, `LogNextSetIntent`. No ControlWidget, StandBy tuning or TipKit found. Add Control Center "Start workout" | B |
| Watch app | Strong, Apple Workout | Big rep and weight, Crown to adjust, rest ring, 3 rows glance | Built. Biggest risk is rep-counter trust (needs real logs). Show confidence, allow one-tap fix | A |
| Sharing cards | Strava, Gentler Streak, Bevel | Dark card, one big number, small logo, three aspect ratios | `WorkoutShareCard` and weekly card exist. Add PR card, weekly-streak sticker, 9:16 and 1:1 | B |
| Paywall and profile | Hevy, Oura (E) | Show value first, price clear, restore, no dark patterns; profile = streak, PRs, goals | `PaywallView` exists. Check it shows what is free; add a profile hero with weekly streak and PR count | C |
| Accessibility | Apple apps | Dynamic Type everywhere, VoiceOver labels, Reduce Motion, 4.5:1 contrast | 44 files have labels, 6 reduce-motion; Dynamic Type only partly scaled; ~1,270 text uses under 13pt (05_measurements). Fix is app-wide | A |

## TOP 15 missing or weak (code checked)
1. Real monthly recap with story, PR list, share. `MonthWrappedCard` is only a calendar (03_product). Impact high, effort M.
2. Period logging and prediction. Not found. High for half the audience, L.
3. Recipe builder (ingredients to servings). Only saved meals. M.
4. Social layer: follow, feed, challenges. Grep for friends/leaderboard finds nothing. Hevy and Strava lead here. Biggest gap, L. Start with share-only, not a feed.
5. Streak "life status" (illness, holiday, injury) like Gentler Streak, on top of the weekly streak. S.
6. Spoken or haptic Workout Buddy on Watch with data-cited lines. M.
7. Coach on Home. `CoachChipCard` shows a rule string; real AI is buried in `AskPayaView`. S.
8. Repeat workout and "copy as template" from History. S to verify.
9. Per-exercise PR list and notes on exercise detail. S.
10. Control Center control, StandBy and Lock Screen readiness widget. M.
11. Warm-up set flag in the logging UI. `isWarmup` exists in the model but the entry UI was flagged missing in 03_product. M.
12. Plan generation that adapts to readiness with a visible "why" and "keep original" (Fitbod, Strava strength). Partly built (`DeloadEngine`, `HRVAutoPeriodizerEngine`); not surfaced. M.
13. Photo pose guides and slider compare. M.
14. Smoothed weight trend as the default weight view. S.
15. First-run tips (TipKit) and honest empty states with a ghost preview. No TipKit found. S.

## TOP 10 visual and type patterns for the whole app
1. Short type scale, 6 steps only: Hero 56-72 rounded bold, Value 34-44, Title 20 semibold, Body 17, Label 13 caps, Footnote 13. No 8-12pt text anywhere. Hierarchy by size, not colour.
2. Tabular numerals on every changing number (`monospacedDigit` is in 55 files; make it a rule in the shared font helper) plus `contentTransition(.numericText)` (only 13 uses today).
3. Rings: max 3 per screen, thick stroke, round caps, fill animation 0.8s on first appear per day, one colour per metric, never red unless a real warning.
4. Cards: one anatomy (caps label, big value, two side stats, one cited sentence, chevron), 16pt radius, 12% tint, 44pt targets. Merge the 5+ overlapping load cards into one.
5. Charts: Swift Charts, one accent line, soft area fill, no gridlines except the baseline, target as dashed line, tap-and-hold scrub with a value bubble, 7/30/90 picker.
6. Haptics map: light on tap, selection on stepper, success on set done and PR, warning only for errors. 51 call sites exist; define the map once in one helper.
7. Empty states: ghost version of the real chart, one sentence on what unlocks it, one button. Never a blank ring or 0%.
8. Colour as meaning (Sleep purple, Strain orange, Recovery teal, Nutrition amber). Violet text on tint is only 4.5:1; lighten it.
9. Positive framing: lead with "Room to train" or "+4%", never a minus. Keep this rule in a shared string helper.
10. Dynamic Type and Reduce Motion by default: make `Font.pulse` fully scale, use `ScaledMetric` for icon boxes, replace springs with fades when Reduce Motion is on, and test at the largest accessibility size on Home and Train.

## Honest limits
- Oura, Athlytic, Ladder, Future, Cronometer layout and iOS 26 Fitness app details were not found; those rows are (E).
- Competitor feature lists and pricing come from rivals; verify in the App Store before copying.
- Paya's real look was not seen on a device. Contrast and size numbers come from 05_measurements.md.

Sources: Apple newsroom on watchOS 26 and MacRumors, DC Rainmaker watchOS 26 beta; Jefit, Hevy, SensAI, Boostcamp comparison posts (biased); MacroFactor AI food logging page and macaron.im roundups; the5krunner and TechRadar on Bevel vs Whoop; T3, TechRadar and endurance.biz on Strava 2026; Gentler Streak App Store notes.
