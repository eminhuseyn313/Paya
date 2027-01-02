import Foundation
import SwiftData

// MARK: - UI test mode (Jan 2 2027, Emin: "build the logic that you can do manual testing as well")
//
// Only active when the app is started by the UI tests (PayaUITests) with the launch argument -PayaUITest.
// A normal launch, TestFlight and the App Store never pass it, so none of this runs for real users.
//   -PayaUITest            test mode: its own database file, no Apple Health prompt
//   -PayaUITestReset       start from a fresh install (settings and test database wiped)
//   -PayaUITestHealth      fake Apple Health: last night from an Apple Watch (7 h 11 m) and steps
//   -PayaUITestSeed        4 past weeks with 5 gym days each (Mon to Fri), plus 1 this week (week streak checks)
//   -PayaUITestPersona <p> who the test user is, applied once setup is done (Jan 2 2027, Emin: test the nuances
//                          for everybody, not only his own case). p: condition (has a condition, flare features on),
//                          woman, lbs (pounds). Without it: a new person with no condition, in kg, a man.
//   env PAYA_UITEST_FITBIT_SYNC_AFTER=<seconds>: a Fitbit band "syncs" a fuller night (7 h 55 m) that
//        many seconds after launch, through the same refresh path a real Health change takes.
enum UITestMode {
    nonisolated static var args: [String] { ProcessInfo.processInfo.arguments }
    nonisolated static var isOn: Bool { args.contains("-PayaUITest") }
    nonisolated static var fakeHealth: Bool { isOn && args.contains("-PayaUITestHealth") }

    nonisolated static var storeURL: URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("PayaUITest.store")
    }

    /// Called first thing at launch.
    static func resetIfAsked() {
        guard isOn, args.contains("-PayaUITestReset") else { return }
        if let id = Bundle.main.bundleIdentifier { UserDefaults.standard.removePersistentDomain(forName: id) }
        for suffix in ["", "-wal", "-shm"] {
            try? FileManager.default.removeItem(at: URL(fileURLWithPath: storeURL.path + suffix))
        }
        if let id = Bundle.main.bundleIdentifier { UserDefaults.standard.removePersistentDomain(forName: id) }
    }

    /// Fake Health never asks iOS for permission: the simulator's Health sheet would block the test.
    static func prepareHealth() {
        guard fakeHealth else { return }
        UserDefaults.standard.set(true, forKey: "healthPrimerAccepted")
        UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: "healthPrimerLastOffered")
    }

    // MARK: Personas

    nonisolated static var persona: String? {
        guard isOn, let i = args.firstIndex(of: "-PayaUITestPersona"), i + 1 < args.count else { return nil }
        return args[i + 1]
    }

    /// Runs when the main tabs appear, after setup made the profile. Idempotent.
    static func applyPersonaIfAsked(context: ModelContext, appState: AppState) {
        guard let persona, let p = ProfileStore.current(context: context) else { return }
        switch persona {
        case "condition":
            if !p.hasInflammatoryCondition { p.hasInflammatoryCondition = true; p.chronicCondition = .rheumatoidArthritis }
        case "woman":
            p.sexRaw = "female"
        case "lbs":
            if !appState.profile.prefersLbs { appState.profile.prefersLbs = true }
        default:
            break
        }
        try? context.save()
        appState.syncFromPersonProfile(p)
    }

    // MARK: What the test can read back (a failing check says why)

    /// One line the UI tests read through accessibility: workouts, plan days, flare switch, pounds, profile.
    static func debugLine(context: ModelContext, appState: AppState) -> String {
        let pid = ActiveProfile.id
        let all = (try? context.fetch(FetchDescriptor<TrainingSession>())) ?? []
        let mine = all.filter { $0.profileId == pid && $0.isCompleted }
        let streak = GymWeek.streak(mine, planned: max(1, TrainingDayStore.all(context: context).count))
        return "debug sessions=\(all.count) mine=\(mine.count) planned=\(TrainingDayStore.all(context: context).count) "
            + "streak=\(streak) cond=\(appState.flareEngineEnabled) lbs=\(appState.profile.prefersLbs) "
            + "profile=\(pid == nil ? "none" : "set") seeded=\(UserDefaults.standard.bool(forKey: "uitest_seeded"))"
    }

    // MARK: Demo workouts

    static func seedIfAsked(context: ModelContext) {
        guard isOn, args.contains("-PayaUITestSeed"), !UserDefaults.standard.bool(forKey: "uitest_seeded") else { return }
        UserDefaults.standard.set(true, forKey: "uitest_seeded")
        let cal = GymWeek.calendar
        let monday = GymWeek.start()
        let pid = ActiveProfile.id
        var days: [Date] = []
        // Run 1019: the new-user plan has 6 days, and a week counts for the flame only when every planned day is
        // done, so 5 days a week gave 0. Log as many days a week as the plan has (at least 3, at most 7).
        // Run 1020: the seed runs before the plan is saved (count 0 -> 3 a day), so log every day: any plan is met.
        let perWeek = 7
        for w in 1...4 { for d in 0..<perWeek { days.append(cal.date(byAdding: .day, value: -7 * w + d, to: monday) ?? monday) } }
        days.append(monday)
        for day in days {
            let s = TrainingSession(sessionType: "Strength", date: day.addingTimeInterval(18 * 3600),
                                    durationMinutes: 50, isCompleted: true)
            s.profileId = pid
            context.insert(s)
        }
        try? context.save()
    }

    // MARK: Fake Apple Health (UITestFakeHealth.swift, pure, also run by tools/health_logic_test)

    static func fakeHistory() -> [DailySummary] { UITestFakeHealth.history(isOn: { SourcePrefs.isOn($0) }) }

    /// Starts the fake Fitbit sync timer (env PAYA_UITEST_FITBIT_SYNC_AFTER).
    static func scheduleFakeSyncIfAsked() {
        guard fakeHealth, let s = ProcessInfo.processInfo.environment["PAYA_UITEST_FITBIT_SYNC_AFTER"],
              let secs = Double(s) else { return }
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: UInt64(secs * 1_000_000_000))
            UITestFakeHealth.fitbitSynced = true
            BiometricStore.shared.scheduleLiveRefresh()   // same path a real HKObserverQuery takes
        }
    }

    // MARK: Jan 2 2027 crash tests (Emin: "I don't want this experience any crash in my app anymore")

    /// A screen the test opens straight away (PAYA_UITEST_OPEN=library): the exercise library.
    static var openScreen: String? { isOn ? ProcessInfo.processInfo.environment["PAYA_UITEST_OPEN"] : nil }

    /// Same path as the Lock Screen "Log set" button: after PAYA_UITEST_LOCKTAPS_AFTER seconds, N taps are
    /// written down and the Train screen is told (LogNextSetIntent does exactly this in the app's process).
    static func scheduleLockTapsIfAsked() {
        let env = ProcessInfo.processInfo.environment
        guard isOn, let n = env["PAYA_UITEST_LOCKTAPS"].flatMap(Int.init), n > 0 else { return }
        let secs = env["PAYA_UITEST_LOCKTAPS_AFTER"].flatMap(Double.init) ?? 20
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: UInt64(secs * 1_000_000_000))
            for _ in 0..<min(n, 10) { PendingLockScreenSets.add() }
            NotificationCenter.default.post(name: .payaLogNextSetFromActivity, object: nil)
        }
    }
}
