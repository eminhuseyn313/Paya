# Noop-style insights, approved by Emin Dec 23 (D3, D4, D6, D7, D10)

Ideas from github.com/ryanbr/noop (feature list only, PolyForm Noncommercial: no code copied).
All code is in NEW files. Nothing existing was removed, hidden or changed. Not compiled here (no Swift compiler).

| # | What the user sees | File |
|---|---|---|
| D3 | Home banner "Bədənin yorğun görünür · Bu gün yüngül saxla" when 2+ of resting pulse +5, HRV -20%, wrist temp +0.6 °C, breathing +1 move together (last 2 days vs 28-day normal). Tap shows each sign. Max 1 notification a day. Hidden when nothing is wrong. | Paya/NoopInsights/NoopInsightCards.swift (IllnessWatchCard) |
| D4 | "Bu gecənin yuxusu 8 s 20 dəq · Yatma vaxtı 23:10", last 7 nights, sleep debt, wake-time stepper. Debt carries 55% of each night's shortfall. | SleepTargetCard |
| D6 | "Fitnes yaşın 29 · Pasport 33", weekly (Saturday), from resting pulse + last 4 weeks of workouts (Nes 2011 model). "Necə hesablanır?" sheet. | FitnessAgeCard |
| D7 | "Sakit vaxt 64%", one bar per hour (tap shows the hour's word). Hours with 1,000+ steps count as moving, not stress. | StressByHourCard |
| D10 | Watch page "HRV ölç": 1 min still, then HRV vs 14-day normal; if the watch recorded no HRV, shows calm pulse and says so. | PayaWatch Watch App/HRVCheckView.swift |

Maths: Paya/NoopInsights/NoopInsightEngines.swift. Strings (az/tr/ru/en): Paya/NoopInsights/NoopL10n.swift.

## Placement (one line each, in files the redesign work owns)
- Home (PulseDashboard): `IllnessWatchCard()` right under the readiness hero.
- Sağlamlıq (PulseHealthView): `SleepTargetCard()` next to `SleepDebtCard()` (keep both), `StressByHourCard()` in the stress area.
- İrəliləyiş (PulseProgressView): `FitnessAgeCard()` next to `VO2MaxCard`.
- Watch ContentView TabView: `HRVCheckView().tag(11)` after `BreathworkView().tag(6)`.

## Unverified
- Build on Xcode; whether Apple Watch records HRV inside a 1-minute mind-and-body session (if not, D10 shows calm pulse).
- Wrist temperature needs Apple Watch Series 8+ / Ultra; Fitbit sends fewer signs through Apple Health.

# Round 2 picks (Emin, Dec 23 19:05): D1 B, D2 B, D8 A, D9 B, D11 A, D12 A, D14 B, D15 B, D16 B, D17 A, D18 A
New files only: Paya/NoopInsights/NoopRound2Engines.swift, NoopRound2Views.swift, PayaWatch Watch App/NoopWatchRound2.swift. Strings added to NoopL10n.swift. Not compiled. D5 and D13 get new mocks (not built).

| # | What the user sees | View |
|---|---|---|
| D1 B | Thin outer ring around a score ring fills with days of data; under it "Öyrənir · 6/14 gün" until full, then "Etibarlı" on tap | `.noopLearningRing([.hrv, .restingHR, .sleepHours], size:)` |
| D2 B | Each readiness signal (HRV, resting pulse, sleep, yesterday's load) as a bar with your grey normal zone and today's dot; tap shows the number | `ReadinessBandsCard()` |
| D8 A | Double ring: outer = readiness, inner = today's load 0-21 with the target zone marked; "Hədəf 10–14" from readiness | `ReadinessLoadRing(readiness:)` |
| D9 B | Watch rest screen: green "Hazırsan" card + buzz when pulse has recovered (uses the existing smart-rest cue) | `RestReadyBanner(isReady:)` |
| D11 A | Breathing result as one big "48 → 61" HRV line (pulse line if no HRV) | `BreathHRVResult(preHRV:postHRV:calm:)` |
| D12 A | Watch notification "1 dəq nəfəs?" İndi / Sonra after an HRV dip while still. Off by default, max 2/day, 22-08 quiet | `StressBreathNudge.shared.start()`, `StressNudgeToggle()` |
| D14 B | "Məlumatını gətir" list: WHOOP import (works), Hevy/Strong (design being picked), Cronometer/MacroFactor open the existing food import | `DataImportHubView()` |
| D15 B | Pick up to 3 metrics, small charts stacked, one tap shows the same day on all | `MetricExplorerView()` |
| D16 B | One weekly card: big heart recovery change vs last week, chips (workouts, sleep, load), Share | `WeekReviewCard()` |
| D17 A | Settings: "Normalını yenidən öyrən" with reason chips (Xəstəlik/Səfər/Yeni rejim), confirm, then 14 days learning | `BaselineResetRow()` |
| D18 A | Import a program from a CSV (Excel/Numbers "save as CSV"), get the template, preview, added as NEW days | `ProgramImportView()` |

## Placement (redesign work owns these files)
- Home: `ReadinessLoadRing(readiness: <today's readiness score>)` near the readiness hero; `WeekReviewCard()`; readiness ring + `.noopLearningRing([.hrv, .restingHR, .sleepHours], size: <ring size>)`.
- Readiness detail / Sağlamlıq: `ReadinessBandsCard()` (existing "why" text stays).
- İrəliləyiş: `MetricExplorerView()`.
- Settings: `NavigationLink { DataImportHubView() } label: { Text(NoopL10n.t("Bring your data")) }` (existing food import row stays) and `BaselineResetRow()`.
- Məşq programs: a "Proqram gətir" button opening `.sheet { ProgramImportView() }`.
- Watch ContentView rest view (near `hrCued`): `.overlay(alignment: .top) { RestReadyBanner(isReady: hrCued) }`.
- Watch BreathworkView complete screen: show `BreathHRVResult(preHRV: preHRV, postHRV: postHRV, calm: nil)` in place of the small Before/After rows (same data, bigger); keep BreathCalmCard and the no-reading text.
- Watch PayaWatchApp: call `StressBreathNudge.shared.start()` at launch; `StressNudgeToggle()` on the Breathe page; notification action "now" opens the Breathe page, "later" calls `StressBreathNudge.snooze()`.
- Optional, for D17 to reach every score: in BiometricStore.baseline / recentZScores, use `BaselineReset.filter(history)`. Today it applies to the Noop cards and the learning ring.

## Unverified
Xcode build; WHOOP CSV column names (matched by name against WHOOP's usual export headers); background HRV delivery timing on watchOS (D12).

# Round 3 picks (Emin, Dec 23 19:50): D5 B, D13 B
New file Paya/NoopInsights/NoopRound3.swift (+ strings in NoopL10n, Hevy/Strong rows in DataImportHubView now work). Not compiled.

| # | What the user sees | View |
|---|---|---|
| D5 B | Pick a habit you logged (chips from check-in tags); last 28 days as a calendar, tagged days green/red by the next morning's HRV vs your normal; "Pis səhər: 3 / 7 gün" | `HabitCalendarCard()` |
| D13 B | Export in Hevy or Strong, tap Paya in the share menu: history by month, records, "Saxla" saves every workout with its sets (skips ones already imported). Same view from the data hub's Hevy/Strong rows. Strong gets a kq/lb switch | `.noopLiftImportHandler()` at app root, `LiftImportView` |

## Placement
- İrəliləyiş (or under the check-in tags): `HabitCalendarCard()`. The existing behaviour cards stay.
- App root view (where the main TabView is): `.noopLiftImportHandler()`.
- Info.plist, so Paya shows in the share menu for CSV files: CFBundleDocumentTypes with LSItemContentTypes = public.comma-separated-values-text and public.plain-text, CFBundleTypeRole = Viewer, LSHandlerRank = Alternate; plus LSSupportsOpeningDocumentsInPlace = NO.

## Unverified
Hevy and Strong column names are matched by name from their usual export format, not tested on a real file.
