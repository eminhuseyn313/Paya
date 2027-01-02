import Foundation
import SwiftUI
import SwiftData
import HealthKit
import BackgroundTasks
import UIKit

// Owner bug (Dec 25): "App açılanda Hazırlıq 80 göstərdi sonra 40-a düşdü. Niyə? Arxada app açılana qədər hazır etsin."
//
// Why it jumped:
//  1. The Home hero showed TodayState's built-in default (no data yet → 75 "Ready") on the first frame,
//     then dropped to 40 when the flare check finished (a flare day caps Hazırlıq at 40).
//  2. The load ring under the hero printed the raw ReadinessEngine number as "Hazırlıq 80",
//     a second formula next to the hero's 40.
//  3. Home never published "lighter week due" and "body stress", so the number moved again
//     whenever the Health tab or the stress card published them later.
//
// Fix:
//  - TodayStateBuilder builds every input of today's verdict in one go (same rules everywhere).
//  - TodayStateCache keeps today's last finished verdict (with its day). The app opens on it.
//  - With no finished verdict for today, Home shows "…" instead of a number.
//  - ReadinessPrecompute recomputes it in the background (BGAppRefreshTask + HealthKit
//    observer for HRV, resting heart rate and sleep), so the right number is ready before the app opens.

// MARK: - Today's verdict, stored with its day

enum TodayStateCache {
    private static let key = "todayStateCache.v1"
    private static let flareGateKey = "todayStateCache.flareGate"

    /// Today's last finished verdict, or nil when there is none for today.
    static func loadToday(now: Date = .now) -> TodayState? {
        guard let d = UserDefaults.standard.dictionary(forKey: key),
              let day = d["day"] as? Double,
              day == Calendar.current.startOfDay(for: now).timeIntervalSince1970 else { return nil }
        var s = TodayState()
        s.flare = (d["flare"] as? Bool) ?? false
        s.restDay = (d["restDay"] as? Bool) ?? false
        s.trainedToday = (d["trainedToday"] as? Bool) ?? false
        s.stressHigh = (d["stressHigh"] as? Bool) ?? false
        s.deloadDue = (d["deloadDue"] as? Bool) ?? false
        s.deloadActive = (d["deloadActive"] as? Bool) ?? false
        s.readiness = readiness(from: (d["readiness"] as? String) ?? "")
        return s
    }

    static func save(_ s: TodayState, now: Date = .now) {
        let d: [String: Any] = [
            "day": Calendar.current.startOfDay(for: now).timeIntervalSince1970,
            "flare": s.flare,
            "restDay": s.restDay,
            "trainedToday": s.trainedToday,
            "stressHigh": s.stressHigh,
            "deloadDue": s.deloadDue,
            "deloadActive": s.deloadActive,
            "readiness": code(s.readiness)
        ]
        UserDefaults.standard.set(d, forKey: key)
    }

    /// AppState.flareEngineEnabled is not stored on its own; the background run reuses the last value Home saw.
    static var flareGate: Bool {
        // Jan 2 2027: was `?? true`. Never on without condition tracking, whatever an older build stored.
        get { (UserDefaults.standard.object(forKey: flareGateKey) as? Bool ?? true) && ConditionGate.isOnNow }
        set { UserDefaults.standard.set(newValue, forKey: flareGateKey) }
    }

    private static func code(_ r: TodayState.Readiness?) -> String {
        guard let r else { return "" }
        switch r {
        case .primed: return "primed"
        case .steady: return "steady"
        case .caution: return "caution"
        case .recover: return "recover"
        }
    }

    private static func readiness(from code: String) -> TodayState.Readiness? {
        switch code {
        case "primed": return .primed
        case "steady": return .steady
        case "caution": return .caution
        case "recover": return .recover
        default: return nil
        }
    }
}

// MARK: - One builder for every input of today's verdict

@MainActor
enum TodayStateBuilder {
    /// Fills every input from fresh data at once, so the number never moves in steps.
    /// `viewModel` must have finished `loadAppleHealthData` (readiness + flare are set there).
    static func build(base: TodayState, viewModel vm: DashboardViewModel, context: ModelContext,
                      flareEnabled: Bool, isFlareDay: Bool) -> TodayState {
        var s = base
        s.restDay = TrainingDayStore.today(context: context) == nil && !ProgramData.isTodayTrainingDay
        s.flare = TodayState.isFlare(assessment: vm.flareAssessment, forecast: vm.flareForecast,
                                     enabled: flareEnabled && AdaptiveStore.flareAllowed(isFlareDay: isFlareDay))
        s.readiness = vm.readiness.map { TodayState.Readiness(band: $0.band) }
        let deload = DeloadEngine.evaluate(context: context)
        s.deloadDue = deload.isDue
        s.deloadActive = DeloadEngine.isDeloadActive
        s.stressHigh = (StressEngine.read().value ?? 0) >= 65
        return s
    }
}

extension AppState {
    /// True when the shown verdict was finished today (fresh compute, or today's stored one).
    var hasFreshToday: Bool {
        guard let day = todayStateDay else { return false }
        return Calendar.current.isDateInToday(day)
    }

    /// A load is building a new verdict: single-input publishes wait for it (see publishToday).
    var isTodayLoading: Bool {
        guard let since = todayLoadingSince else { return false }
        return Date().timeIntervalSince(since) < 20
    }

    func beginTodayLoad() { todayLoadingSince = .now }

    /// Shows a finished verdict and stores it for the next app open.
    func applyFreshToday(_ s: TodayState) {
        todayLoadingSince = nil
        if s != todayState { todayState = s }
        todayStateDay = .now
        todayBuiltAt = .now
        TodayStateCache.save(s)
        TodayStateCache.flareGate = flareEngineEnabled
        // Dec 30 (Emin's Watch: "Recovery 73 · 125h ago" next to phone 40): every finished verdict goes to
        // the watch too, so the watch never shows an old number or a different one from the phone.
        // QA Dec 31: never push the 72/75 base when there is no real input.
        guard s.hasReadinessData else { return }
        WatchSessionManager.shared.pushReadiness(score: s.score, band: s.scoreWord, recommendation: s.call.sentence)
    }
}

// MARK: - Background compute

@MainActor
enum ReadinessPrecompute {
    /// Must match BGTaskSchedulerPermittedIdentifiers in Paya/Info.plist.
    nonisolated static let taskID = "Paya.Paya.readinessRefresh"

    /// The running app's state, when there is one (set at launch). Nil on a pure background wake.
    static weak var liveAppState: AppState?

    private static let healthStore = HKHealthStore()
    private static var observing = false
    private static var running = false
    private static var lastRun = Date.distantPast

    /// Ask iOS to wake Paya in about an hour to refresh today's Hazırlıq. iOS picks the real time.
    static func scheduleNext() {
        let req = BGAppRefreshTaskRequest(identifier: taskID)
        req.earliestBeginDate = Date().addingTimeInterval(60 * 60)
        try? BGTaskScheduler.shared.submit(req)
    }

    /// Called by the BGAppRefreshTask (see PayaApp).
    static func backgroundRefresh() async {
        scheduleNext()
        await run()
        await NotificationEvents.refresh(.background)   // Backlog NC: hourly re-check of planned notifications
    }

    /// New HRV, resting heart rate or sleep in Apple Health wakes Paya and refreshes today's Hazırlıq.
    /// Call at launch. Safe to call many times.
    static func startObserving() {
        guard !observing, HKHealthStore.isHealthDataAvailable() else { return }
        observing = true
        var types: [(HKSampleType, HKUpdateFrequency)] = []
        if let t = HKObjectType.quantityType(forIdentifier: .heartRateVariabilitySDNN) { types.append((t as HKSampleType, .hourly)) }
        if let t = HKObjectType.quantityType(forIdentifier: .restingHeartRate) { types.append((t as HKSampleType, .hourly)) }
        // Immediate, like Morning Brief, so this never lowers its sleep wake-ups.
        if let t = HKObjectType.categoryType(forIdentifier: .sleepAnalysis) { types.append((t as HKSampleType, .immediate)) }
        for (type, frequency) in types {
            healthStore.enableBackgroundDelivery(for: type, frequency: frequency) { _, _ in }
            healthStore.execute(makeObserver(type: type))
        }
    }

    /// Built `nonisolated` so the HealthKit callback (background queue) is not main-actor code.
    nonisolated private static func makeObserver(type: HKSampleType) -> HKObserverQuery {
        HKObserverQuery(sampleType: type, predicate: nil) { _, completion, error in
            guard error == nil else { completion(); return }
            nonisolated(unsafe) let done = completion
            Task { @MainActor in
                await ReadinessPrecompute.run()
                done()
            }
        }
    }

    /// Recomputes today's verdict the same way Home does and stores it. Never stores a number
    /// made from missing data (locked phone, Health not allowed, nothing recorded).
    static func run() async {
        guard !running, Date().timeIntervalSince(lastRun) > 10 * 60 else { return }
        // QA Dec 31: claim the run BEFORE the first await. The 3 Health observers fire together at
        // launch; with the flag set after an await, all three passed the guard and worked it out 3 times.
        running = true
        var didRun = false
        defer { running = false; if didRun { lastRun = .now } }
        // Never add load in the middle of a workout.
        guard !ActiveSessionStore.hasPendingSession else { return }
        // A locked phone can't read Health data: every value would come back empty.
        guard UIApplication.shared.isProtectedDataAvailable else { return }
        guard SourcePrefs.appleHealthOn, UserDefaults.standard.bool(forKey: "healthPrimerAccepted") else { return }
        // Only when the Health question was already answered: a background run must never ask.
        guard let hrv = HKObjectType.quantityType(forIdentifier: .heartRateVariabilitySDNN),
              let status = try? await healthStore.statusForAuthorizationRequest(toShare: [], read: [hrv]),
              status == .unnecessary else { return }

        didRun = true

        let app = liveAppState
        let context = ModelContext(SharedModelContainer.shared)
        let vm = DashboardViewModel()
        await vm.loadAppleHealthData(context: context, profile: app?.profile ?? storedProfile())
        guard vm.readiness != nil || vm.hasWearableData else { return }

        let base = app?.todayState ?? TodayStateCache.loadToday() ?? TodayState()
        let fresh = TodayStateBuilder.build(
            base: base, viewModel: vm, context: context,
            flareEnabled: app?.flareEngineEnabled ?? TodayStateCache.flareGate,
            isFlareDay: app?.isFlareDay ?? UserDefaults.standard.bool(forKey: "isFlareDay"))
        if let app {
            app.applyFreshToday(fresh)
        } else {
            TodayStateCache.save(fresh)
        }
    }

    private static func storedProfile() -> UserProfile {
        if let data = UserDefaults.standard.data(forKey: "userProfile"),
           let p = try? JSONDecoder().decode(UserProfile.self, from: data) {
            return p
        }
        return UserProfile()
    }
}
