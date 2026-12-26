# BUILD-BRIEF audit (20 Dec 2026)

Brief copies: `docs/BUILD-BRIEF.md`, `docs/ADDENDUM-ADAPTIVE.md`.
Method: each item checked against the code by search and reading the code paths. NOTHING was compiled or run (no SwiftUI compiler here), so "matches" means "code says so".

Status: OK = matched before this round · FIXED = changed this round · GAP = still not matching (reason).

## Section 1 — data bugs
| # | Item | Status |
|---|---|---|
| 1,2 | Duplicate workouts, counts | OK (SessionDedup, CustomSessionDedupe) — not re-run on real data |
| 3,36 | Duplicate meals, totals | OK (MealDuplicateCard, DayTotals) |
| 4 | One protein/kcal number | OK (DayTotals) |
| 5,6 | Steps / sleep one source | GAP: BiometricStore.DailySummary covers health only; food comes from DayTotals — two stores, not one |
| 7,37 | One verdict | OK (TodayVerdictCard on Home); GAP: no single `TodayCall` type, logic still spread over engines |
| 8 | Outlier guard | FIXED: also in post-workout records (SessionSummaryData) and PR count |
| 9 | 8-exercise cap | OK |
| 10 | Record types | OK (best set only) |
| 11–13 | Load/fatigue contradictions | GAP: not re-checked after dedupe |
| 14,15 | Stale data / device names | GAP: not checked |
| 16 | Əlaqələr 0/0 | GAP: not checked |
| 17 | Spinners | OK (TimedSpinner) |
| 18 | Greeting by clock | FIXED: Home 05–12 / 12–18 / 18–05; check-in headline no longer a greeting |
| 19,20,39 | Meal sections, supplements | OK |
| 21–23 | Weekly/roadmap counts, wrong template slot | GAP: not checked |
| 24 | End time read as duration | FIXED: now "~1 s 10 dəq" duration only |
| 25–27 | Week dots, chart labels | OK (earlier rounds) |
| 28 | Popover over card | OK (sheets) |
| 29 | Close button placement | FIXED: 13 more sheets now "Bağla" top right (was "Hazır" / left). Edit-style sheets (session editor, composer, profile switcher) keep Done on purpose |
| 30 | AM/PM | OK (no 12-hour formats in code) |
| 31,32 | Generic sentence, meaningless pairs | GAP: not checked |
| 33,40 | English strings, share card | OK / FIXED (Round 34) |
| 34 | Bell badge | OK (dot only, <3 days) |
| 35 | One calorie target | OK (profile target) |
| 38 | One recovery score | GAP: not checked |

## Sections 2–3 — design system and screens
| Item | Status |
|---|---|
| Tokens / components (PCard, PChip, PMetricTile, PBar, PSheet, PSegment, PPrimaryButton) | GAP: only PStatusRow exists by that name; the app uses Pulse tokens + pulseSurface. No rename done (large, build risk) |
| 3.1 Bu gün | FIXED: "More for today" removed (stress, daily actions, lifestyle, sharing, coach moved to their tabs); gentle check-in prompt stays before noon. OK: header, Ask pill, call card, 3 rows, quick log, week strip |
| 3.2 Niyə belə | OK (TodayVerdictCard "Why this call") |
| 3.3 Check-in | FIXED: headline + sub-line as mocked; 4 text-only cards (already) |
| 3.4 Həftən | OK (WeekSheet, share inside) |
| 3.5 Məşq | OK: Today/Program/History, Light/Full, cap 8. FIXED: duration not clock. FIXED: next-exercise preview in live workout |
| 3.6 Proqram + library | OK: muscle cards + body map segments already in ExerciseLibraryView |
| 3.7 Qida | OK: Today/Templates/Insights, time-grouped timeline, duplicate card, supplements apart; FIXED: food names AZ/TR/RU |
| 3.8 Sağlamlıq | FIXED: share row removed; body measurements row added (moved from Progress); GAP: not every removed item verified (expert questions, roadmap) |
| 3.9 Cihazlar və xatırlatmalar | GAP: is a collapsible, not a sheet; per-metric source picker not built |
| 3.10 İrəliləyiş | FIXED: 4 tabs (Overview, Strength+Records, Load, Discoveries); History merged into Overview; Body moved to Health; share row removed. GAP: "Ayın hekayəsi" button/streak rows not re-checked; one "More" menu remains with Share report |
| Rule 6 no r=/n= on screen | FIXED: delayed-effect text; GAP: ConditionInsights detail sheet still shows n = / rho |

## Section 10 — adaptive
All parts built in rounds 29–33 (profile, behaviour log, composer, setup, rules, persona switch, tests). GAP: copy variants for call/missed day placed on screens only partly.

## Not built / not possible here
- Real-data checks (dedupe on Emin's data, number agreement across screens) need a build on the phone.
- tr/ru translations for the other ~hundreds of long insight sentences were not reviewed.
