# Issues file review — Dec 25

Source: Emin's Xcode build log (Pasted text, 836 KB, 5,873 lines). It has **0 errors** and **220 "warning:" lines**.
Each warning is printed twice (once as a line, once inside the code snippet), and some files were built twice,
so the 220 lines are **95 distinct issues** (110 hits). The log has no runtime lines; the runtime lines below are the ones Emin reported.

Code is **not compiled here** (no Swift compiler). "Fixed" = edited in code, waiting on Emin's next build.

## Summary

| Group | Distinct | Status |
|---|---|---|
| Real warnings (concurrency, unused value) | 14 | 11 fixed today (e175d6f), 1 fixed now (watch SensorPages), 2 left in PulseTrainView.swift (file owned by another engineer today) |
| Slow type-check notes (> 200 ms) | 81 | 1 fixed in 65ee6aa (Məşq tab, was 15.4 s), 24 split today in e175d6f, 2 in PulseTrainView left, 54 left as harmless notes |

Why the timing notes are harmless: the project turns on `-warn-long-function-bodies=200` and
`-warn-long-expression-type-checking=200` (Debug). They only report compile time. The app works the same.
The big ones (15 s, 1.1 s, 0.9 s, 0.7 s) are already split. The rest are 200–660 ms each.

## Every issue

| Issue | File:line (log) | Count | Status |
|---|---|---|---|
| add '@preconcurrency' to suppress 'Sendable'-related warnings from module 'AVFoundation' | FormCheck.swift:2 | 1 | Fixed today (e175d6f: @preconcurrency import) |
| capture of 's' with non-Sendable type 'AVCaptureSession' in a '@Sendable' closure | FormCheck.swift:191 | 1 | Fixed today (e175d6f: @preconcurrency import) |
| capture of 's' with non-Sendable type 'AVCaptureSession' in a '@Sendable' closure | FormCheck.swift:206 | 1 | Fixed today (e175d6f: @preconcurrency import) |
| call to main actor-isolated static method 'isGym' in a synchronous nonisolated context | MonthIconCalendarView.swift:224 | 1 | Fixed today (e175d6f: closure instead of method reference) |
| initialization of immutable value 'cal' was never used; consider replacing with assignment to '_' or removing it | PulseProgressView.swift:618 | 1 | Fixed today (e175d6f: unused 'cal' removed) |
| call to main actor-isolated static method 'isGym' in a synchronous nonisolated context | PulseTrainView.swift:780 | 1 | Left: PulseTrainView.swift is owned by another engineer today (now line 792, same one-line fix: `{ GymWeek.isGym($0) }`) |
| initialization of immutable value 'reasons' was never used; consider replacing with assignment to '_' or removing it | PulseTrainView.swift:928 | 1 | Left: same file lock (now line 940, `let reasons` unused: replace with nothing or `_ =`) |
| reference to captured var 'self' in concurrently-executing code; this is an error in the Swift 6 language mode | SensorPages.swift:215 | 4 | Fixed now (watch: weak self copied to a let before the main-actor task) |
| add '@preconcurrency' to suppress 'Sendable'-related warnings from module 'CoreNFC' | SensorPhoneCards2.swift:3 | 1 | Fixed today (e175d6f: @preconcurrency import) |
| capture of 'session' with non-Sendable type 'NFCNDEFReaderSession' in a '@Sendable' closure | SensorPhoneCards2.swift:405 | 1 | Fixed today (e175d6f: @preconcurrency import) |
| capture of 'payload' with non-Sendable type 'NFCNDEFPayload' in a '@Sendable' closure | SensorPhoneCards2.swift:406 | 1 | Fixed today (e175d6f: @preconcurrency import) |
| capture of 'tag' with non-Sendable type 'any NFCNDEFTag' in a '@Sendable' closure | SensorPhoneCards2.swift:406 | 1 | Fixed today (e175d6f: @preconcurrency import) |
| call to main actor-isolated static method 'key' in a synchronous nonisolated context | Wave4Crew.swift:264 | 1 | Fixed today (e175d6f: closure instead of method reference) |
| call to main actor-isolated static method 'isGym' in a synchronous nonisolated context | Wave4WeekStrip.swift:242 | 1 | Fixed today (e175d6f: closure instead of method reference) |
| slow type-check: static method 'totalVolume' (295 ms) | Achievement.swift:169 | 1 | Fixed today (commit e175d6f: split / plain loops). Confirm on next build |
| slow type-check: expression (293 ms) | Achievement.swift:170 | 1 | Fixed today (commit e175d6f: split / plain loops). Confirm on next build |
| slow type-check: instance method 'weeklyTopKg(_:now:)' (591 ms) | CheckupDigest.swift:102 | 1 | Left: timing note only (project asks the compiler to report anything over 200 ms). Not a bug, app runs the same |
| slow type-check: instance method 'compute()' (220 ms) | CircadianEngine.swift:162 | 1 | Left: timing note only (project asks the compiler to report anything over 200 ms). Not a bug, app runs the same |
| slow type-check: static method 'restore(context:)' (305 ms) | CloudRestore.swift:36 | 1 | Left: timing note only (project asks the compiler to report anything over 200 ms). Not a bug, app runs the same |
| slow type-check: getter for property 'body' (764 ms) | CoachFeedbackViews.swift:31 | 1 | Fixed today (commit e175d6f: split / plain loops). Confirm on next build |
| slow type-check: expression (648 ms) | CoachFeedbackViews.swift:32 | 1 | Fixed today (commit e175d6f: split / plain loops). Confirm on next build |
| slow type-check: static method 'gather(context:female:luteal:cycleKnown:)' (286 ms) | ConditionData.swift:71 | 1 | Left: timing note only (project asks the compiler to report anything over 200 ms). Not a bug, app runs the same |
| slow type-check: getter for property 'body' (284 ms) | ContentView.swift:13 | 2 | Fixed today (commit e175d6f: split / plain loops). Confirm on next build |
| slow type-check: getter for property 'body' (289 ms) | ContentView.swift:18 | 1 | Fixed today (commit e175d6f: split / plain loops). Confirm on next build |
| slow type-check: instance method 'mainTabs(state:)' (743 ms) | ContentView.swift:304 | 1 | Fixed today (commit e175d6f: split / plain loops). Confirm on next build |
| slow type-check: expression (209 ms) | ContentView.swift:333 | 1 | Fixed today (commit e175d6f: split / plain loops). Confirm on next build |
| slow type-check: getter for property 'body' (290 ms) | ContentView.swift:1017 | 2 | Fixed today (commit e175d6f: split / plain loops). Confirm on next build |
| slow type-check: getter for property 'body' (238 ms) | ContentView.swift:1215 | 2 | Fixed today (commit e175d6f: split / plain loops). Confirm on next build |
| slow type-check: getter for property 'logContent' (240 ms) | ContentView.swift:1770 | 2 | Fixed today (commit e175d6f: split / plain loops). Confirm on next build |
| slow type-check: static method 'gatherDailyMetrics(daysBack:context:)' (269 ms) | CorrelationEngine.swift:140 | 1 | Left: timing note only (project asks the compiler to report anything over 200 ms). Not a bug, app runs the same |
| slow type-check: getter for property 'body' (302 ms) | DailyCheckInView.swift:23 | 1 | Left: timing note only (project asks the compiler to report anything over 200 ms). Not a bug, app runs the same |
| slow type-check: getter for property 'body' (280 ms) | DashboardView.swift:73 | 1 | Left: timing note only (project asks the compiler to report anything over 200 ms). Not a bug, app runs the same |
| slow type-check: instance method 'fetchWeeklyInsight(context:apiKey:profile:)' (227 ms) | DashboardViewModel.swift:365 | 1 | Left: timing note only (project asks the compiler to report anything over 200 ms). Not a bug, app runs the same |
| slow type-check: static method 'exerciseSparkline' (376 ms) | DeepSummary+Strength.swift:174 | 1 | Fixed today (commit e175d6f: split / plain loops). Confirm on next build |
| slow type-check: expression (360 ms) | DeepSummary+Strength.swift:180 | 1 | Fixed today (commit e175d6f: split / plain loops). Confirm on next build |
| slow type-check: getter for property 'body' (290 ms) | DescribeFoodView.swift:82 | 1 | Left: timing note only (project asks the compiler to report anything over 200 ms). Not a bug, app runs the same |
| slow type-check: static method 'generate(daysBack:profileName:context:progress:sexRaw:)' (315 ms) | DoctorReportEngine.swift:60 | 1 | Left: timing note only (project asks the compiler to report anything over 200 ms). Not a bug, app runs the same |
| slow type-check: getter for property 'liveTrimp' (582 ms) | EffortBudgetBar.swift:20 | 1 | Left: timing note only (project asks the compiler to report anything over 200 ms). Not a bug, app runs the same |
| slow type-check: expression (569 ms) | EffortBudgetBar.swift:23 | 1 | Left: timing note only (project asks the compiler to report anything over 200 ms). Not a bug, app runs the same |
| slow type-check: getter for property 'body' (736 ms) | ExerciseCardView.swift:21 | 1 | Fixed today (commit e175d6f: split / plain loops). Confirm on next build |
| slow type-check: getter for property 'body' (238 ms) | ExerciseCardView.swift:2440 | 1 | Fixed today (commit e175d6f: split / plain loops). Confirm on next build |
| slow type-check: getter for property 'body' (294 ms) | ExerciseDetailView.swift:27 | 1 | Left: timing note only (project asks the compiler to report anything over 200 ms). Not a bug, app runs the same |
| slow type-check: instance method 'loadHistory()' (636 ms) | ExerciseDetailView.swift:344 | 1 | Left: timing note only (project asks the compiler to report anything over 200 ms). Not a bug, app runs the same |
| slow type-check: instance method 'buildSparklines()' (426 ms) | ExerciseSparklineCard.swift:155 | 1 | Fixed today (commit e175d6f: split / plain loops). Confirm on next build |
| slow type-check: expression (398 ms) | ExerciseSparklineCard.swift:163 | 1 | Fixed today (commit e175d6f: split / plain loops). Confirm on next build |
| slow type-check: static method 'generate(profile:context:)' (215 ms) | HealthNudgeEngine.swift:63 | 1 | Left: timing note only (project asks the compiler to report anything over 200 ms). Not a bug, app runs the same |
| slow type-check: getter for property 'body' (321 ms) | HomeBodyHero.swift:344 | 1 | Left: timing note only (project asks the compiler to report anything over 200 ms). Not a bug, app runs the same |
| slow type-check: getter for property 'body' (401 ms) | InsightsHubView.swift:31 | 1 | Left: timing note only (project asks the compiler to report anything over 200 ms). Not a bug, app runs the same |
| slow type-check: static method 'gather(context:profile:daysBack:)' (250 ms) | LifestyleData.swift:110 | 1 | Left: timing note only (project asks the compiler to report anything over 200 ms). Not a bug, app runs the same |
| slow type-check: getter for property 'currentBPM' (206 ms) | LiveHRManager.swift:106 | 1 | Left: timing note only (project asks the compiler to report anything over 200 ms). Not a bug, app runs the same |
| slow type-check: getter for property 'body' (322 ms) | LogView.swift:62 | 1 | Left: timing note only (project asks the compiler to report anything over 200 ms). Not a bug, app runs the same |
| slow type-check: getter for property 'body' (215 ms) | MeHubView.swift:86 | 1 | Left: timing note only (project asks the compiler to report anything over 200 ms). Not a bug, app runs the same |
| slow type-check: instance method 'runLiveCoach()' (268 ms) | MotionSetDetector.swift:124 | 2 | Left: timing note only (project asks the compiler to report anything over 200 ms). Not a bug, app runs the same |
| slow type-check: getter for property 'trend' (230 ms) | NoopInsightCards.swift:269 | 1 | Left: timing note only (project asks the compiler to report anything over 200 ms). Not a bug, app runs the same |
| slow type-check: expression (207 ms) | NoopInsightCards.swift:276 | 1 | Left: timing note only (project asks the compiler to report anything over 200 ms). Not a bug, app runs the same |
| slow type-check: getter for property 'body' (247 ms) | NumberPad.swift:68 | 1 | Left: timing note only (project asks the compiler to report anything over 200 ms). Not a bug, app runs the same |
| slow type-check: getter for property 'body' (226 ms) | NutrientDashboardCard.swift:339 | 1 | Left: timing note only (project asks the compiler to report anything over 200 ms). Not a bug, app runs the same |
| slow type-check: getter for property 'body' (267 ms) | NutritionView.swift:614 | 1 | Left: timing note only (project asks the compiler to report anything over 200 ms). Not a bug, app runs the same |
| slow type-check: getter for property 'setupStep' (263 ms) | OnboardingView.swift:355 | 1 | Left: timing note only (project asks the compiler to report anything over 200 ms). Not a bug, app runs the same |
| slow type-check: getter for property 'body' (257 ms) | OutdoorTimeCard.swift:91 | 1 | Left: timing note only (project asks the compiler to report anything over 200 ms). Not a bug, app runs the same |
| slow type-check: getter for property 'body' (208 ms) | PayaApp.swift:29 | 1 | Left: timing note only (project asks the compiler to report anything over 200 ms). Not a bug, app runs the same |
| slow type-check: instance method 'handle' (241 ms) | PayaWatchApp.swift:40 | 2 | Left: timing note only (project asks the compiler to report anything over 200 ms). Not a bug, app runs the same |
| slow type-check: instance method 'compute(appleRestingHR:)' (215 ms) | PersonalHRZoneCard.swift:192 | 1 | Left: timing note only (project asks the compiler to report anything over 200 ms). Not a bug, app runs the same |
| slow type-check: instance method 'gatherMonthlySummary()' (205 ms) | PersonalHealthNarrative.swift:170 | 1 | Left: timing note only (project asks the compiler to report anything over 200 ms). Not a bug, app runs the same |
| slow type-check: static method 'diagnose(flags:sessions:profile:context:)' (319 ms) | PlateauDiagnosisEngine.swift:179 | 1 | Left: timing note only (project asks the compiler to report anything over 200 ms). Not a bug, app runs the same |
| slow type-check: getter for property 'body' (282 ms) | ProfileSwitcherView.swift:17 | 1 | Left: timing note only (project asks the compiler to report anything over 200 ms). Not a bug, app runs the same |
| slow type-check: getter for property 'weeklyCard' (551 ms) | ProgramCheckupView.swift:148 | 1 | Left: timing note only (project asks the compiler to report anything over 200 ms). Not a bug, app runs the same |
| slow type-check: instance method 'trendValues' (598 ms) | ProgramCheckupView.swift:396 | 1 | Left: timing note only (project asks the compiler to report anything over 200 ms). Not a bug, app runs the same |
| slow type-check: getter for property 'loadSection' (202 ms) | ProgressView.swift:184 | 1 | Left: timing note only (project asks the compiler to report anything over 200 ms). Not a bug, app runs the same |
| slow type-check: getter for property 'body' (942 ms) | PulseDashboard.swift:129 | 1 | Fixed today (commit e175d6f: split / plain loops). Confirm on next build |
| slow type-check: instance method 'loadData()' (295 ms) | PulseDashboard.swift:1060 | 1 | Fixed today (commit e175d6f: split / plain loops). Confirm on next build |
| slow type-check: getter for property 'body' (613 ms) | PulseNutritionView.swift:74 | 1 | Fixed today (commit e175d6f: split / plain loops). Confirm on next build |
| slow type-check: getter for property 'liveActive' (644 ms) | PulseTrainView.swift:90 | 2 | Left: file owned by another engineer today; timing note only, not a bug |
| slow type-check: getter for property 'body' (15358 ms) | PulseTrainView.swift:151 | 1 | Fixed today (commit 65ee6aa: Məşq tab body split, was 15.4 s) |
| slow type-check: instance method 'pulseDayHero(vm:)' (269 ms) | PulseTrainView.swift:858 | 1 | Left: file owned by another engineer today; timing note only, not a bug |
| slow type-check: instance method 'analyzeChannel(_:variances:totalVariance:)' (290 ms) | RepDetector.swift:221 | 2 | Left: timing note only (project asks the compiler to report anything over 200 ms). Not a bug, app runs the same |
| slow type-check: expression (247 ms) | RepDetector.swift:284 | 2 | Left: timing note only (project asks the compiler to report anything over 200 ms). Not a bug, app runs the same |
| slow type-check: getter for property 'currentVolume' (567 ms) | SessionComparisonBanner.swift:11 | 2 | Left: timing note only (project asks the compiler to report anything over 200 ms). Not a bug, app runs the same |
| slow type-check: static method 'build(session:context:profile:includeNext:)' (208 ms) | SessionSummaryData.swift:60 | 1 | Left: timing note only (project asks the compiler to report anything over 200 ms). Not a bug, app runs the same |
| slow type-check: static method 'snapshot(of:strain:)' (573 ms) | SessionVerdictCard.swift:39 | 1 | Left: timing note only (project asks the compiler to report anything over 200 ms). Not a bug, app runs the same |
| slow type-check: expression (562 ms) | SessionVerdictCard.swift:41 | 1 | Left: timing note only (project asks the compiler to report anything over 200 ms). Not a bug, app runs the same |
| slow type-check: getter for property 'body' (270 ms) | SettingsPages.swift:83 | 1 | Left: timing note only (project asks the compiler to report anything over 200 ms). Not a bug, app runs the same |
| slow type-check: getter for property 'body' (312 ms) | SettingsPages.swift:672 | 1 | Left: timing note only (project asks the compiler to report anything over 200 ms). Not a bug, app runs the same |
| slow type-check: static method 'clearAllData(context:)' (206 ms) | SettingsView.swift:112 | 1 | Left: timing note only (project asks the compiler to report anything over 200 ms). Not a bug, app runs the same |
| slow type-check: static method 'build(session:data:day:context:prefersLbs:name:readiness:)' (374 ms) | ShareCardDataBuilder.swift:10 | 1 | Left: timing note only (project asks the compiler to report anything over 200 ms). Not a bug, app runs the same |
| slow type-check: static method 'exerciseRecommendations(sessions:exercises:all:appState:)' (659 ms) | SmartProgramEngine.swift:277 | 1 | Left: timing note only (project asks the compiler to report anything over 200 ms). Not a bug, app runs the same |
| slow type-check: expression (1177 ms) | SupplementalExercises.swift:20 | 2 | Fixed today (commit e175d6f: split / plain loops). Confirm on next build |
| slow type-check: expression (587 ms) | TidyDaysView.swift (macro @State):216 | 1 | Left: timing note only (project asks the compiler to report anything over 200 ms). Not a bug, app runs the same |
| slow type-check: instance method 'startSession(appState:)' (257 ms) | TrainViewModel.swift:2256 | 1 | Left: timing note only (project asks the compiler to report anything over 200 ms). Not a bug, app runs the same |
| slow type-check: getter for property 'trainingSection' (513 ms) | TrendsView.swift:106 | 1 | Left: timing note only (project asks the compiler to report anything over 200 ms). Not a bug, app runs the same |
| slow type-check: static method 'build(context:profile:flareTracked:)' (527 ms) | WeeklyReview.swift:35 | 1 | Fixed today (commit e175d6f: split / plain loops). Confirm on next build |
| slow type-check: local function 'volume' (364 ms) | WeeklyReview.swift:50 | 1 | Fixed today (commit e175d6f: split / plain loops). Confirm on next build |
| slow type-check: expression (361 ms) | WeeklyReview.swift:51 | 1 | Fixed today (commit e175d6f: split / plain loops). Confirm on next build |
| slow type-check: instance method 'loadWeekData()' (227 ms) | WeeklySummaryShareCard.swift:103 | 1 | Left: timing note only (project asks the compiler to report anything over 200 ms). Not a bug, app runs the same |
| slow type-check: instance method 'end()' (268 ms) | WorkoutManager.swift:215 | 2 | Left: timing note only (project asks the compiler to report anything over 200 ms). Not a bug, app runs the same |
## Runtime log lines

| Line | Verdict |
|---|---|
| "Publishing changes from background threads is not allowed…" | **Real, fixed.** Source: the workout screen listened to `UserDefaults.didChangeNotification` with `.onReceive`. UserDefaults posts that on whatever thread changed a setting (often a background one), so SwiftUI updated from a background thread. Fixed with `.receive(on: DispatchQueue.main)` (TrainViewModel+LockScreen.swift, e175d6f). Checked and clean: all other `.onReceive` notifications (posted on main or via `MainActor.run`), BLE / WatchConnectivity / Multipeer / location / NFC delegates (all hop with `Task { @MainActor }`), HealthKit observers, FormCheck camera queue, speech, Music, `DispatchQueue.global` / `Task.detached` blocks (results go back on main), `@AppStorage` keys (written on main only). No `ObservableObject` on the phone. |
| CFPrefs "Using kCFPreferencesAnyUser with a container… group.Paya.Paya.shared … detaching from cfprefsd" | **iOS system noise, not a bug.** The app group is set correctly in the app, widget and watch entitlements, and data is shared fine. iOS prints it when an app-group store is opened. Reduced: one shared store instead of a new one on every write (LockScreenLanguage in e175d6f; WidgetSnapshotWriter + DoseLiveActivity now). DoseStore.swift:243 still opens one on a reset path (file owned by another engineer). |
| TLS error on adaptive-config.json | **Network, not the code.** The download is a plain HTTPS GET to the GitHub Pages copy; on failure Paya keeps the last good copy or the built-in defaults, so nothing breaks. Fixed now: after a failure it retries at most once an hour (it retried on every Home visit). Emin can check the link opens in Safari: https://eminhuseyn313.github.io/Paya/adaptive-config.json |
| Keyboard / gesture lines (constraints on keyboard views, "gesture gate timed out", text input session) | **iOS system noise.** Printed by the system keyboard and gesture system, not by Paya code. Nothing to fix. |

## Changed files (this pass)

- PayaWatch Watch App/SensorPages.swift — weak self copied to a let (2 places)
- Paya/WidgetSnapshotWriter.swift, Paya/DoseLiveActivity.swift — one shared app-group store
- Paya/RemoteConfig.swift — retry at most once an hour after a failed download
