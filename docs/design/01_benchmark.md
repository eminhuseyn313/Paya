# Paya benchmark: what the best apps do (and what we copy)

Scope: Home, Train, Nutrition, Health, Progress, Watch, in-workout. Patterns only, no assets or names copied.
Evidence note: web research was thin on design detail (mostly store pages, reviews, vendor blogs). Items marked (E) are established industry practice we know well, not freshly sourced. Treat vendor comparisons as biased.

## What the research actually showed
- Whoop home = three dials (Sleep, Recovery, Strain), each opens a deeper page. Reviewers call it busy, and say Strain is hard to act on. Oura home = Readiness, Sleep, Activity up front, friendlier for beginners.
- Bevel-style apps give a daily target Strain range but reviewers complain it does not say WHAT to do to hit it. Coach quality is mixed: vague tips hurt trust.
- Hevy: rest timer auto-starts on set complete, per-exercise default, -15/+15 buttons, Live Activity on lock screen, can complete sets from it, one-screen logging, keep-screen-awake option. Strong: per-set rest, spreadsheet-clean.
- Nutrition apps: speed of logging is the real UX. Fewer taps wins (MacroFactor ~24 actions vs ~36-40 for rivals, vendor claim). Week-1 logging days predict 90-day retention (vendor data: 5+ days in week 1 = 82% retained).
- Apple Fitness: rings only count real activity, streak + awards. Strava: streak counted in WEEKS, any sport counts. Critics: daily streaks push people through recovery days. Gentler-Streak-style "rest is allowed" is a differentiator.
- watchOS HIG: glanceable, shallow navigation, Digital Crown for scroll/precise adjust, always backed by touch; app must stay useful between wrist raises.

## Prioritized pattern table

| # | Pattern | Who does it | Why it works | How to adopt in Paya |
|---|---|---|---|---|
| 1 | ONE hero answer on Home: "Train hard / light / rest" + one-line reason, with the readiness ring beside it | Oura, Whoop, Athlytic (E), Fitbod | Users want a decision, not three numbers. Fixes the "Strain gives no action" complaint | Home hero = Readiness ring + decision pill + "Start today's workout" button (one hero action). Proposal B in DESIGN_PLAN |
| 2 | Max 3 score rings on a screen, each tappable to a detail page | Whoop, Oura, Apple | Scannable in 2 seconds; avoids Whoop clutter | Home: Readiness big, Sleep + Strain + Stress as small MetricCards below. Nothing else above the fold |
| 3 | Every strain/target number paired with an action | Fitbod, Apple Fitness | Bevel/Whoop gap: target with no "how" | Strain card says "Room for ~35 more: a 30 min leg session fits". Link to the workout |
| 4 | Card anatomy: caps label, big number/ring, 2-3 side stats, one-line coach sentence, chevron | Bevel, Oura, Apple Health | Same shape everywhere = learned once | MetricCard spec: tint 12-15% of metric colour on dark, 16pt radius, label 13pt caps, value 34-44pt rounded bold, side stats 15pt, 44pt tap target |
| 5 | Type scale with few steps | Apple Fitness, Whoop | Hierarchy by size, not by colour | Hero 56-72pt, card value 34-44, title 20, body 17, label 13 caps (min 13pt per CLAUDE.md) |
| 6 | Colour = meaning, not decoration. One colour per metric, glow only behind hero | Bevel (teal glow), Whoop, Oura | Colour memory builds fast; glow gives mood without noise | Sleep purple, Strain orange, Recovery/Readiness teal, Stress green, Nutrition amber. Red only for real warnings. Never lead with a negative number: show "Room to train" not "-12%" |
| 7 | Coach chip: one sentence, specific, with a data reason | Bevel, Whoop Coach, Oura Advisor | Trust needs specifics; vague tips are the top complaint | CoachChip text must cite a number ("HRV 12% under your norm, so go light"). Hide if no data rather than show generic |
| 8 | Honest empty states with a single next step and a preview of what will appear | Oura (calibration), Strong, Apple Health | Day-1 users have no data; blank rings feel broken | Ghost ring + "3 nights to unlock Recovery" progress. Never show 0% as failure |
| 9 | Auto-start rest timer on set complete, -15/+15, big ring countdown | Hevy, Strong | Removes a tap per set; adjusting without leaving flow | Rest timer starts on check; two 56pt buttons -15/+15; per-exercise default; haptic at 3-2-1 and end |
| 10 | Log a set in 2 taps, prefilled from last time, one screen | Hevy, Strong | Speed under fatigue; last-time prefill is the biggest saver | Prefill weight/reps from last session; big steppers (+2.5/+1); check button bottom-right for thumb; keep-awake on |
| 11 | Live Activity / Lock Screen: rest timer + next set + complete button | Hevy, Strong | Phone stays in pocket between sets | Add Live Activity with timer, next set, "Done" action. Widget for Readiness (proposal E) |
| 12 | Watch glance: 3 rows or one ring, Crown scrolls, touch backs it up | Apple Fitness, Athlytic (E), Livity-style counters | Seconds-long use, wrist raise | Watch home: Readiness ring + Sleep/Recovery/Strain rows. In workout: huge rep count, HR zone colour band, rest timer as full-screen ring, Crown adjusts weight/reps |
| 13 | Workout finish summary with PRs, volume vs last time, muscles hit, share card | Strava, Hevy, Apple Fitness | Peak-end rule: best moment to reward and capture a share | Confetti-free calm summary: PR badges first, then volume delta in green ("+4% vs last time"), muscle map, Share button (proposal C) |
| 14 | Weekly (not daily) streak with rest days counted | Strava (weeks), Gentler Streak | Daily streaks punish recovery and cause burnout | Streak = weeks that hit goal; planned rest/deload days never break it. Say so in the UI |
| 15 | Heat-map habit grid with streak + best | GitHub-style, Bevel goal grids, Apple | Shows consistency at a glance, makes gaps visible without shaming | HabitGrid: 6 months, 4 tint levels, tap a day for detail, "Best: 9 weeks" caption |
| 16 | Monthly / yearly recap ("Wrapped") | Bevel, Strava, Spotify-style (E) | Shareable, emotional, free marketing | Monthly bubble calendar auto-generated on the 1st, shareable card. Phase 2 |
| 17 | Fast nutrition logging: recent/frequent first, one-tap repeat meal, barcode, protein-first ring | MacroFactor, MyFitnessPal, Cronometer | Logging speed drives retention; week 1 is critical | "Repeat yesterday" button, recents on top, protein ring is the hero (strength users), calories second. Macro donut on detail only |
| 18 | Week-1 onboarding goal: log 5 days | Nutrition apps (vendor data) | Early habit predicts day-90 retention | First-week checklist card on Nutrition and Home; celebrate day 3 and 5 |
| 19 | Detail pages: trend chart first, explanation second, raw data last | Oura, Whoop, Apple Health | Most users stop after the chart | Sleep/Stress/Recovery pages: score ring, 7/30 day chart, one coach line, then stages/HRV table |
| 20 | Sleep: tonight's bedtime recommendation and sleep debt | Oura, Whoop, Bevel | Gives a forward action, not a report | Sleep page shows "Bed by 22:40 to hit 8h" + debt bar. Do not penalise unrealistic bedtimes (Oura complaint) |
| 21 | Motion: ring fills on appear (0.8s ease-out), number counts up, spring on tab switch, haptic on completion | Apple Fitness, Whoop | Feels alive; confirms state | Use only on first appear per day; respect Reduce Motion. Haptic .success on set complete and PR |
| 22 | Navigation: 5 tabs, big tabs, no hamburger; detail via card tap; Ask-anything as persistent chip | Apple, Oura, Whoop | Shallow nav, thumb reach | Keep Home/Train/Nutrition/Health/Progress. Coach chat opens from CoachChip and a floating "Ask" on Home and Health |
| 23 | Recovery-aware training suggestion adjusts the plan | Fitbod, Whoop | Personalisation is the retention hook | If readiness low, Train tab swaps to a lighter day with a visible "why" and an "Keep original" option |

## Per-surface summary
- Home: hero ring + decision + one button; 3 MetricCards; CoachChip; today's workout card. No more.
- Train: today card, week strip, muscle map, strain ring; before-workout shows "what to expect".
- In-workout: current exercise name 28pt, set rows 56pt tall, last-time ghost values, check bottom-right, rest ring takes the screen, one-handed everything within the lower 60%.
- Nutrition: protein + calorie rings, meal timeline, repeat-meal, coach tip.
- Health: three detail pages (Sleep, Stress, Recovery) following pattern 19.
- Progress: week-goal ring, PR hero, HabitGrid, monthly recap.
- Watch: glance + rep counter + rest timer.

## Build order (highest value first)
1. ScoreRing + MetricCard + CoachChip (patterns 2, 4, 6, 7). 2. Home hero decision (1, 3). 3. In-workout speed + auto rest timer + Live Activity (9, 10, 11). 4. Finish summary (13). 5. Empty states (8). 6. HabitGrid + weekly streak (14, 15). 7. Health detail pages (19, 20). 8. Nutrition speed (17, 18). 9. Watch (12). 10. Recap (16), motion polish (21).

## Risks to challenge
- Do not ship a Strain number without an action (pattern 3).
- Do not run daily streaks. Weekly with rest allowed.
- Coach tips must be data-backed or hidden.
- Medical wording: scores are guidance, not diagnosis.

Sources: Bevel App Store listing and Yahoo coverage; Whoop "all new home screen" post; Hevy rest-timer and compare pages; MacroFactor/MyNetDiary/Nutrola comparison posts (vendor-biased); strivecloud Apple Fitness gamification playbook; the5krunner streak critique; Apple HIG Workouts and designing-for-watchOS, WWDC23 10026.
