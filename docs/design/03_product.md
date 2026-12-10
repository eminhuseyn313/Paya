# Paya v-next: product review (PM view)

Honest verdict first. The owner is right that it "feels the same". Reason: the last builds added **cards and re-skinned them**. The app already had almost every feature (it has about 380 Swift files). What it lacks is not features. It lacks **one clear daily story, a weekly payoff, and a calm surface**. Bevel, Whoop and Oura win because you open them and see 3 numbers, one sentence, one action. Paya opens with that (build 45 rings hero), then hides a very deep pile of cards behind it.

Status words: BUILT = real code exists. THIN = exists but small or heuristic. CLAIMED = backlog says done but I found only a calendar/card, not the real thing. NONE = not found.
Caveat: nothing here was compiled or run. I read code, not screens. The owner must check on device.

## 1. Feature-gap matrix

| Feature | Exists? (file) | Gap | Impact | Effort |
|---|---|---|---|---|
| Recovery/Sleep/Strain rings on Home | BUILT. `PulseKit.swift` TodayRingsHero, `StrainAndHabits.swift` | Strain is Paya's own guess (sets + active energy). Not tied to HR load like Whoop. Rings do not show a trend or "vs yesterday" | High | M |
| Stress score | THIN. `StressCard` (HRV + resting HR vs 14-day baseline) | Home only, no all-day curve, no breathing action | Med | M |
| Sleep score + debt + stages | BUILT. `SleepScoreCard`, `SleepDebtCard`, `SleepStagesCard` | No "bedtime tonight" prompt or sleep notification | Med | S |
| Virtual Coach | THIN. `CoachChipCard` shows `readiness.recommendation` (a rule string). Real AI is in `AskPayaView`/`AIService` | The chip is not the coach. No chat entry on Home. This is the biggest "same" feeling | High | M |
| Ask-anything chat over your data | BUILT. `AskPayaView`, `AskPayaEngine` | Buried. Not on Home. | High | S |
| Goal heat-maps | BUILT. `HabitGridCard` (Workouts + Protein) | Only 2 goals. No sleep/steps/water grid. On Progress, not Home | Med | S |
| Health Wrapped monthly recap | **CLAIMED**. `MonthWrappedCard` is a workout calendar with a "vs last month" line. No story, no PR list, no share, no push | Real recap is missing | High | M |
| Weekly recap | THIN. `WeeklyReview`, `WeeklyDigestEngine`, `WeeklySummaryShareCard`, weekly notification | Exists but behind "More" on Home | High | S |
| Calories in/out | BUILT. `CalorieDeficitCard`, Energy balance in `PulseNutritionView`, `AdaptiveCalorieEngine`, `TDEEEngine` | OK. Lacks a single "left today" number on Home | Med | S |
| Training load | BUILT. `ACWRCard`, `WeeklyLoadCard`, `TrimpTimelineCard` | 5+ overlapping load cards; no one plain-words load meter | Med | S (merge) |
| Cycle tracking | THIN. `CycleAwareCard` + engine, only inside Health > collapsible | Adapts training by phase. No period logging, no prediction | Med | L |
| Watch glance | BUILT. `ReadinessGlanceView`, complication `ReadinessComplication` | Shows sleep hours and readiness. Does not show the 3 rings | Med | S |
| Watch rep counter | BUILT. `RepDetector`, `LiveSetCoach`, `MotionSetDetector`, `ExerciseRecognizer` | Accuracy unproven. Needs real logs (backlog says so). Biggest risk to trust | High | L |
| Watch rest timer | BUILT. `RestingView`, `RestAdvisor`, +30s/Skip | Fine | Low | - |
| Strong/Hevy: log sets fast, plate calc, supersets, PR badges, history | BUILT. `PlateCalculatorView`, `supersetGroup`, `NumberPad`, `PRWallCard`, new-record notification | Warm-up set flag not found (NONE). Superset UI weak | Med | M |
| Hevy/Strava: social, follow, feed | NONE (only share cards, 20 designs) | Intentionally skipped. Share card is enough | Low | XL |
| Fitbod: auto-generated workout from recovery + equipment | THIN. `SmartProgramEngine`, `ProgramAssembler`, `SessionAdvisor`, `DeloadEngine` | No "generate today's workout" button that picks from muscle freshness | High | M |
| Whoop: strain target + sleep need + journal impact | THIN. `ExperimentEngine`, `CorrelationEngine`, `BehaviorTag` | Journal correlations are hidden in cards | Med | M |
| Oura: readiness contributors, trends, cycle insights | BUILT. `ReadinessDetailView`, drivers strip | Fine | Low | - |
| Live Activity + widgets | BUILT. `PayaSessionLiveActivity`, `RecoveryWidget` | Only one widget file in the project. Backlog says Nutrition/Hydration/Training widgets exist. I did not find them. Treat as CLAIMED | Med | M |
| Onboarding to first win | THIN. `OnboardingView` 5 steps | Ends at the app, not at a first workout/first score | High | M |
| Streaks | BUILT. `MomentumSystem` (21-day permanent badge), `TrophyCaseCard` | No streak freeze, no streak on Home | High | S |

## 2. MUST-HAVE list for v-next (12, ordered)

Rule for all: ships behind the Home screen, one hero action, 13pt+ text, 44pt+ targets.

1. **Real Virtual Coach on Home.** Replace the rule chip with a one-sentence AI line (cached once per day, offline fallback = today's chip). Tap opens `AskPayaView`.
   - Done when: Home shows a different, specific sentence each morning that names one of my numbers. Tapping it opens chat. No internet still shows a sentence.
2. **Ask Paya as a visible button on Home.** "Ask your health anything" bar under the coach line.
   - Done when: it is reachable in one tap from Home, and offers 3 suggested questions.
3. **Real Month Wrapped (story).** 5 swipe cards: workouts, total weight lifted, best PR, best streak, a sleep/protein fact. Share button on the last card. A notification on the 1st of the month.
   - Done when: I can swipe it, share it as an image, and it arrives by notification once a month. The old calendar stays as "Calendar".
4. **Workout finish screen = the big payoff.** PRs, volume vs last time, muscles hit, one coach line, Share. (`SessionCelebrationView` exists: audit it, do not rebuild.)
   - Done when: every finished workout ends on one screen with one big "Share" or "Done" button, and PRs are shown first.
5. **Streak on Home + one freeze per week.** A flame number near the greeting. Missing a planned day does not break it if a freeze is free.
   - Done when: I see my weekly streak on Home. Skipping one day with a freeze keeps the number. A short message explains it.
6. **"Generate today's workout" (Fitbod style).** One button: picks the day from my program, swaps exercises for tired muscles, shows why in one line.
   - Done when: if a muscle is still sore/not recovered, the workout tells me what changed and why. I can undo.
7. **Watch rep counter you can trust, or hide it.** Show a "Beta" label, and a one-tap "that count was wrong" correction that feeds learning.
   - Done when: I can fix a wrong count in one tap, and the watch never shows a count it is unsure of.
8. **One plain Training Load meter.** Merge the 5 load cards into one: "Light / Right / High" with a line of advice.
   - Done when: Progress has one load card at the top and the others are inside its detail sheet.
9. **Watch glance with the 3 rings.** Recovery, Sleep, Strain as rings plus the coach sentence.
   - Done when: the watch glance matches the phone hero numbers exactly.
10. **First 7 days onboarding.** See section 3. A checklist card on Home that disappears when done.
    - Done when: a new guest user always has one clear next step on Home until day 7.
11. **Goal heat-maps: add Sleep and Steps/Water, move one to Home.** Same grid, tabs for goal.
    - Done when: I can pick any of 4 goals and see 6 months. Current week shows on Home as a small strip.
12. **Honest widgets.** Verify what widgets really exist, ship Recovery + Today's workout (home + lock screen). Remove claims that are not true.
    - Done when: I can add 2 widgets from the iPhone widget list and they update.

Not on the list on purpose: social feed, cycle logging (L effort, privacy cost), more engines.

## 3. Retention loops

**Streaks.** Weekly streak (hit planned days), not daily. Daily would punish rest days. Show on Home. One freeze per week. The 21-day permanent badge (`MomentumSystem`) stays: it is the right idea.

**Weekly recap.** Sunday evening notification: "Your week: 3 of 4 workouts, 1 PR". Opens a story card with a Share button. Uses `WeeklyDigestEngine`. Move `WeeklyReviewCard` out of "More" to the top on Sundays.

**PR celebration.** Moment of the PR, not later. In workout: after the set, a haptic and a gold row "New PR". On finish screen: PRs first. Notification on new record already exists (DONE): keep. Add PR count to Wrapped.

**First 7 days (guest-friendly, no sign-up wall).**
- Day 1: Pick goal. Do first workout (or a 10-minute starter). See finish screen.
- Day 2: Connect Health (explain the benefit: "your recovery score needs this").
- Day 3: Log first meal by photo or barcode.
- Day 4: Wear the watch for one set (only if a watch is paired).
- Day 5: Ask Paya one question (button with 3 suggestions).
- Day 6: First sleep score appears. Show "your baseline is ready".
- Day 7: First weekly recap. Offer cloud backup ("keep your streak safe").
Checklist: 7 dots on Home, one action per day, no more than one notification per day.

## 4. What to CUT or HIDE

Progress alone has 40+ cards (see `PulseProgressView.swift` lines 317 to 824): PR Wall, PR Timeline, Volume PR, Personal Best Timeline, Estimated 1RM, Strength Radar, Strength to Weight, 5 load cards, 4 HR cards, RPE, Mood, Felt vs Measured, Baselines, and more. Home "More" holds 6 more. Health has 6 collapsibles with dozens of cards. This is the "same" feeling: a long list that looks the same everywhere.

Cut or hide (keep the code, remove from default view):
- Merge the 5 PR cards into one "Records" screen. Show only the latest PR on Progress.
- Merge ACWR, WeeklyLoad, Trimp, Fatigue, Intensity into the Training Load meter (item 8).
- Move all HR, RPE, Mood, Felt vs Measured, Baselines, Session Duration, Rest Time cards into one "Lab" row under More. Off by default.
- Hide Conditions and risk, Flare, Glucose, Blood pressure, Biological age, Medications unless the user turned that condition on in Settings. They scare healthy users.
- Home: keep rings, coach line, today's workout, stress, vitals. Cut the duplicate "Why", "Daily action", "Lifestyle insights" and "Hero insight" into one "Today's insight".
- Hide the Paywall nag until after the first finished workout. Paya Pro is a one-time $14.99: say so on the first lock.
- Delete jargon: ACWR, TRIMP, allostasis, HRV only inside info sheets.

Rule going forward: **a card must earn its place**. If fewer than 20 percent of users open it in 30 days, it goes into Lab.

## Suggested order of work
Week 1: items 1, 2, 4, 5 (cheap, big feel). Week 2: items 3, 10, 9. Week 3: items 6, 8, 11. Week 4: items 7, 12, then the cuts in section 4. Cuts are the cheapest way to make the app feel new: do part of them in week 1.
