import Foundation
import UIKit
import WatchConnectivity
import HealthKit

// MARK: - Watch Session Manager (iOS side)
// Bridges the active training session and water intake to PayaWatch.
// Uses application context for "latest state" mirroring (session snapshot,
// water total) and messages for one-shot actions from the watch (log a set,
// add water) so the watch works even when it's not the frontmost app.

struct WatchSessionSnapshot {
    let exerciseName: String
    let setLabel: String            // "Set 2 of 4"
    let suggestedWeightKg: Double
    let suggestedReps: Int
    let sessionLabel: String
    let colorHex: String
    let measurementRaw: String      // ExerciseMeasurement rawValue-equivalent — see WatchConnectivityManager
    let exerciseProgress: String    // "3 of 7 exercises" — situational awareness without the phone
    // Rest timer — sent as an end date + total duration rather than a
    // live-ticking counter, so the watch can count down locally with no
    // ongoing WCSession traffic (battery-friendly) and stays correct even
    // if a message is dropped.
    let restEndDate: Date?
    let restTotalSeconds: Int?
    var previousWeightKg: Double? = nil
    var previousReps: Int? = nil
    var setsCompleted: Int = 0
    var volumeKg: Double = 0
    var adjustPct: Int = 0          // signed recovery/progression nudge on the suggested weight
    var isFlareDay: Bool = false
    var flareEnabled: Bool = false
    var exerciseId: String = ""
    /// [{id, name, done, total}] in on-screen order — lets the watch switch exercise.
    var exerciseList: [[String: Any]] = []
    /// Non-nil when the current exercise is in a superset, e.g. "Superset · alternates with RDL".
    var supersetNote: String? = nil
    /// Why this weight/reps was suggested (short), shown under the steppers on the watch.
    var suggestionReason: String? = nil
    /// One-sided exercises: which side is up, e.g. "Left side now, then Right". nil otherwise.
    var sideNote: String? = nil
    /// What the weight number means for this exercise: "per hand", "total on bar", "stack" ... nil when obvious.
    var loadHint: String? = nil
    /// QA Dec 31: every set is ticked but the workout is not finished yet. The Watch stays in the
    /// workout (shows "All sets done" + End) instead of ending and saving its Health workout early.
    var allSetsDone: Bool = false
}

@MainActor
@Observable
final class WatchSessionManager: NSObject {

    static let shared = WatchSessionManager()

    /// Set by TrainViewModel; invoked when the watch logs a completed set.
    /// QA Dec 31: sets that arrived before this was set (app killed mid-workout, reopened on Home,
    /// or woken in the background) wait on disk and are applied here, in order, once it is set.
    var onSetLogged: ((Double, Int) -> Void)? {
        didSet { if onSetLogged != nil { drainPendingWatchActions() } }
    }
    /// Exercise the watch was showing when it logged the set — the phone logs to exactly this
    /// exercise instead of re-deriving it (which could disagree and log to a different lift).
    var lastSetExerciseId: String?
    var onSelectExerciseRequested: ((String) -> Void)?
    /// Set by whoever owns water tracking; invoked when the watch adds water.
    var onWaterAdded: ((Int) -> Void)?
    /// Set by TrainViewModel; invoked when the watch asks to skip the rest timer.
    var onSkipRestRequested: (() -> Void)?
    /// Set by TrainViewModel; invoked when the watch asks to end the session.
    /// QA Dec 31: an "End" that arrived with no handler is kept and run here (after any waiting sets).
    var onEndSessionRequested: (() -> Void)? {
        didSet { if onEndSessionRequested != nil { drainPendingWatchActions() } }
    }

    // MARK: QA Dec 31: Watch sets / End that arrive before the Train screen is ready
    // The Train screen (PulseTrainView) restores the workout and attaches the handlers. Before that,
    // a Watch set used to be marked "received" and thrown away. Now it is parked in UserDefaults
    // (like offline sessions) and applied when the handler is attached, after the restore.
    private static let pendingWatchSetsKey = "paya_pending_watch_sets"
    private static let pendingWatchEndKey = "paya_pending_watch_end"
    /// Older than this, a parked set/End belongs to a workout that can no longer be restored (24 h window).
    private static let pendingMaxAge: TimeInterval = 24 * 3600

    private func queueWatchSet(_ message: [String: Any]) {
        var entry = message
        // UserDefaults raises on a non-plist value; keep only the set itself if anything else is odd.
        if !PropertyListSerialization.propertyList(entry, isValidFor: .binary) {
            let keep: Set<String> = ["action", "setId", "weightKg", "reps", "exerciseId", "detectedReps", "hrRecovery"]
            entry = entry.filter { keep.contains($0.key) && PropertyListSerialization.propertyList($0.value, isValidFor: .binary) }
        }
        entry["queuedAt"] = Date().timeIntervalSince1970
        var pending = (UserDefaults.standard.array(forKey: Self.pendingWatchSetsKey) as? [[String: Any]]) ?? []
        pending.append(entry)
        UserDefaults.standard.set(Array(pending.suffix(100)), forKey: Self.pendingWatchSetsKey)
        DebugLog.log("logSet", "QUEUED (no handler yet) id=\(((message["setId"] as? String) ?? "-").prefix(8)) waiting=\(min(pending.count, 100))")
    }

    /// True when this Watch set is parked and will be applied once the Train screen is ready.
    func isPendingWatchSet(_ setId: String) -> Bool {
        guard !setId.isEmpty,
              let pending = UserDefaults.standard.array(forKey: Self.pendingWatchSetsKey) as? [[String: Any]] else { return false }
        return pending.contains { ($0["setId"] as? String) == setId }
    }

    /// Applies parked Watch sets (oldest first), then a parked End. Sets go first so End never
    /// finishes a workout without them.
    private func drainPendingWatchActions() {
        let now = Date().timeIntervalSince1970
        if onSetLogged != nil,
           let pending = UserDefaults.standard.array(forKey: Self.pendingWatchSetsKey) as? [[String: Any]] {
            UserDefaults.standard.removeObject(forKey: Self.pendingWatchSetsKey)
            for entry in pending {
                let queuedAt = entry["queuedAt"] as? Double ?? 0
                guard now - queuedAt < Self.pendingMaxAge else { continue }
                applyWatchSet(entry)
            }
            if !pending.isEmpty { pushAck() }
        }
        guard UserDefaults.standard.array(forKey: Self.pendingWatchSetsKey) == nil,
              let handler = onEndSessionRequested,
              UserDefaults.standard.object(forKey: Self.pendingWatchEndKey) != nil else { return }
        let endAt = UserDefaults.standard.double(forKey: Self.pendingWatchEndKey)
        UserDefaults.standard.removeObject(forKey: Self.pendingWatchEndKey)
        guard now - endAt < Self.pendingMaxAge else { return }
        DebugLog.log("session", "applying Watch End that arrived before the Train screen was ready")
        handler()
    }

    /// Hands one validated Watch set to the Train screen (with the meta that rides along with it).
    private func applyWatchSet(_ message: [String: Any]) {
        guard let handler = onSetLogged else { return }
        let weight = message["weightKg"] as? Double ?? 0
        let reps = message["reps"] as? Int ?? 0
        lastSetMeta = (message["detectedReps"] as? Int, message["hrRecovery"] as? Int)
        lastSetSignals = SetEffortCheck.Signals(message: message)
        lastSetExerciseId = message["exerciseId"] as? String
        handler(weight, reps)
    }
    var onFlareDayRequested: ((Bool) -> Void)?
    var onAddWarmupsRequested: (() -> Void)?
    var onNoteReceived: ((String) -> Void)?
    var onMedTaken: ((String) -> Void)?
    var onMealRequested: ((String) -> Void)?
    var onWeightRequested: ((Double) -> Void)?
    var onOfflineSessionReceived: (([String: Any]) -> Void)? {
        didSet { if onOfflineSessionReceived != nil { drainPendingOfflineSessions() } }
    }
    private static let pendingOfflineKey = "paya_pending_offline_sessions"

    /// The watch delivers finished offline workouts whenever the phone next
    /// wakes — possibly before any view has registered a handler. Park them
    /// on disk so they are imported (never dropped) once a handler exists.
    private func drainPendingOfflineSessions() {
        guard let handler = onOfflineSessionReceived,
              let pending = UserDefaults.standard.array(forKey: Self.pendingOfflineKey) as? [[String: Any]],
              !pending.isEmpty else { return }
        UserDefaults.standard.removeObject(forKey: Self.pendingOfflineKey)
        pending.forEach(handler)
    }
    /// Auto-detect suggestion + HR recovery that came with the last watch set.
    var lastSetMeta: (detected: Int?, recovery: Int?) = (nil, nil)
    /// Per-rep timing + HR the watch sent with the last set (Set Effort Check input).
    var lastSetSignals: SetEffortCheck.Signals?
    /// Set by the Train view model when a watch-logged set beats the lift's history.
    var latestPR: (id: String, text: String, exerciseId: String, at: Date)?
    /// One-line coaching comment for the wrist rest screen (nil = none). Sent with the next snapshot.
    var coachLine: String?
    /// Live in-set cue forwarded from the watch ("target", "limit", "fast", "push"); auto-clears.
    private(set) var liveCueKey: String?
    @ObservationIgnored private var liveCueTask: Task<Void, Never>?
    private var processedSetIds: [String] = UserDefaults.standard.stringArray(forKey: "paya_processed_set_ids") ?? []
    /// Monotonic snapshot number (seeded from the clock so it survives relaunches); the watch drops older ones.
    private var snapshotSeq: Int = {
        let clock = Int(Date().timeIntervalSince1970)
        let last = UserDefaults.standard.integer(forKey: "paya_last_snapshot_seq")
        return max(clock, last + 1)
    }()
    private func persistProcessedIds() {
        UserDefaults.standard.set(Array(processedSetIds.suffix(200)), forKey: "paya_processed_set_ids")
    }
    /// Safe wrapper: logs failures instead of swallowing them. Returns true on success.
    @discardableResult
    private func sendContext(_ context: [String: Any], tag: String) -> Bool {
        do {
            try WCSession.default.updateApplicationContext(context)
            return true
        } catch {
            DebugLog.log("push", "\(tag) FAILED: \(error.localizedDescription)")
            return false
        }
    }
    /// Returns true if a session was actually started (Train screen loaded + idle).
    var onStartSessionRequested: (() -> Bool)?
    /// Set by ContentView; invoked when the watch sends a quick check-in.
    var onCheckInReceived: ((_ energy: Int, _ soreness: Int, _ hasSymptom: Bool) -> Void)?

    // MARK: - Live heart rate from watch

    /// Latest heart rate received from the watch companion app (updated in
    /// real-time when the watch streams HR during workouts or background
    /// monitoring). This supplements BLE HR — whichever source updates more
    /// recently wins in the UI.
    var watchHeartRate: Int? = nil
    /// When the last watch HR sample arrived — used for freshness checks.
    var watchHeartRateTimestamp: Date? = nil
    /// Dec 30: newest heart rate in Apple Health from a non-Apple watch (e.g. "Zepp"), last 12 h.
    var otherWearableName: String? = nil
    var otherWearableDate: Date? = nil

    // MARK: - Connection status (observable)

    /// Whether an Apple Watch is paired to this iPhone.
    var isWatchPaired: Bool = false
    /// Whether the paired watch's Paya companion app is installed.
    var isWatchAppInstalled: Bool = false
    /// Whether the watch is currently reachable (on-wrist, in range, etc.).
    var isWatchReachable: Bool = false
    /// True once WCSession activation completes — until then, pairing
    /// state is unknown and the UI should not claim "not connected."
    var hasActivated: Bool = false

    /// Most recent heart-rate sample written by an Apple Watch (HealthKit).
    /// A watch only records HR while it is on a wrist, so this — not
    /// WCSession reachability (which just means "app awake & in range") — is
    /// the honest signal for "is the user wearing it".
    var lastWatchSampleDate: Date? = nil

    enum WearState { case unknown, noWatch, worn, notWorn }

    var wearState: WearState {
        guard WCSession.isSupported(), hasActivated else { return .unknown }
        guard isWatchPaired else { return .noWatch }
        let freshest = [lastWatchSampleDate, watchHeartRateTimestamp].compactMap { $0 }.max()
        // Apple Watch writes heart rate every ~10 min while still and hands it to the
        // iPhone in batches, so a reading can be 30–60 min old on a watch that is on
        // the wrist. A 20-minute window wrongly reported "not worn".
        if let freshest, Date().timeIntervalSince(freshest) < 90 * 60 { return .worn }
        return .notWorn
    }

    /// Query HealthKit for the newest watch-sourced HR sample. Safe to call
    /// repeatedly; silently leaves the previous value if access is denied.
    func refreshWearSignal() {
        guard HKHealthStore.isHealthDataAvailable(),
              let type = HKQuantityType.quantityType(forIdentifier: .heartRate) else { return }
        let store = HKHealthStore()
        let since = Date().addingTimeInterval(-12 * 3600)
        let predicate = HKQuery.predicateForSamples(withStart: since, end: nil, options: [])
        let sort = NSSortDescriptor(key: HKSampleSortIdentifierEndDate, ascending: false)
        let q = HKSampleQuery(sampleType: type, predicate: predicate, limit: 25, sortDescriptors: [sort]) { [weak self] _, samples, _ in
            let watchSample = (samples ?? []).first {
                ($0.sourceRevision.productType ?? "").hasPrefix("Watch")
            }
            let date = watchSample?.endDate
            // Dec 30: another watch (Amazfit via Zepp, Garmin, Fitbit…) writing heart rate to Apple Health.
            let other = (samples ?? []).first {
                !($0.sourceRevision.productType ?? "").hasPrefix("Watch")
                    && !$0.sourceRevision.source.bundleIdentifier.lowercased().hasPrefix("com.apple")
            }
            let otherName = other?.sourceRevision.source.name
            let otherDate = other?.endDate
            guard let self else { return }
            Task { @MainActor [self] in
                self.lastWatchSampleDate = date
                self.otherWearableName = otherName
                self.otherWearableDate = otherDate
            }
        }
        store.execute(q)
    }

    /// Human-readable connection status for the UI. Never claims the watch
    /// is on a wrist unless a watch actually produced a recent reading.
    var connectionLabel: String {
        guard WCSession.isSupported() else { return Tr.t("Not supported") }
        guard hasActivated else { return Tr.t("Checking…") }
        switch wearState {
        case .noWatch: return Tr.t("No watch paired")
        case .worn:
            let freshest = [lastWatchSampleDate, watchHeartRateTimestamp].compactMap { $0 }.max()
            if let freshest, Date().timeIntervalSince(freshest) > 20 * 60 {
                return Tr.f("Watch on wrist · last reading %lld min ago", Int(Date().timeIntervalSince(freshest) / 60))
            }
            return Tr.t("Watch on wrist · live")
        case .notWorn, .unknown:
            return isWatchAppInstalled ? Tr.t("Watch not worn — no readings in the last 90 min") : Tr.t("Watch paired — Paya not installed on it")
        }
    }

    /// Whether the watch is paired at all — used for UI indicators.
    /// Previously required `isWatchAppInstalled`, which made the UI
    /// claim "not connected" even when the watch was on the user's
    /// wrist — HealthKit data still syncs without the companion app.
    var isConnected: Bool {
        hasActivated && isWatchPaired
    }

    /// Whether the companion app is installed and two-way messaging
    /// (session push, set logging from watch) is available.
    var isFullyConnected: Bool {
        hasActivated && isWatchPaired && isWatchAppInstalled
    }

    private override init() {
        super.init()
    }

    func activate() {
        guard WCSession.isSupported() else { return }
        WCSession.default.delegate = self
        WCSession.default.activate()
    }

    /// Refresh pairing state from WCSession — safe to call anytime.
    func refreshStatus() {
        guard WCSession.isSupported(), WCSession.default.activationState == .activated else { return }
        isWatchPaired = WCSession.default.isPaired
        isWatchAppInstalled = WCSession.default.isWatchAppInstalled
        isWatchReachable = WCSession.default.isReachable
        refreshWearSignal()
    }

    // MARK: - Launch the watch app with the phone session

    private let launchStore = HKHealthStore()
    private var lastWatchLaunch: Date = .distantPast

    /// Opens Paya on the Apple Watch and starts its strength workout at phone session start
    /// (HealthKit's standard phone -> watch launch). applicationContext alone only reaches a watch
    /// app that is already running, which is why the watch used to appear after the first set.
    /// Safe to call repeatedly; no-ops without a paired watch with Paya installed.
    func launchWatchWorkout() {
        guard HKHealthStore.isHealthDataAvailable(), WCSession.isSupported() else { return }
        guard Date().timeIntervalSince(lastWatchLaunch) > 3 else { return }
        lastWatchLaunch = Date()
        refreshStatus()
        guard WCSession.default.activationState == .activated,
              WCSession.default.isPaired, WCSession.default.isWatchAppInstalled else { return }
        let config = HKWorkoutConfiguration()
        config.activityType = .traditionalStrengthTraining
        config.locationType = .indoor
        launchStore.startWatchApp(with: config) { [weak self] ok, error in
            guard let self, !ok || error != nil else { return }
            // Launch refused (watch locked / unreachable): the queued applicationContext snapshot is
            // the fallback; the watch self-starts its workout when that context arrives.
            Task { @MainActor [self] in self.flushPendingPushes() }
        }
    }

    // MARK: - Push state to watch

    /// QA Dec 31: set by Discard right before the "no session" push, so the Watch throws its
    /// Health workout away instead of saving it (Watch reads "sessionDiscarded").
    var nextEndIsDiscard = false

    func pushSessionSnapshot(_ snapshot: WatchSessionSnapshot?) {
        if snapshot != nil { nextEndIsDiscard = false }   // QA Dec 31: a running workout is never a discard
        guard isFullyConnected, WCSession.default.activationState == .activated else {
            // Queue for retry when connectivity returns — only the latest
            // snapshot matters (older ones are stale by definition).
            if let snapshot {
                pendingSnapshot = snapshot
                DebugLog.log("push", "queued (not connected) ex=\(snapshot.exerciseId) w=\(snapshot.suggestedWeightKg)")
            }
            return
        }
        var context: [String: Any] = currentApplicationContext()
        snapshotSeq += 1
        UserDefaults.standard.set(snapshotSeq, forKey: "paya_last_snapshot_seq")
        context["seq"] = snapshotSeq
        context["sentAt"] = Date()
        context["ackedSetIds"] = Array(processedSetIds.suffix(20))
        if let snapshot {
            context["sessionActive"] = true
            context["allSetsDone"] = snapshot.allSetsDone   // QA Dec 31
            context["sessionDiscarded"] = false             // QA Dec 31
            context["exerciseName"] = snapshot.exerciseName
            context["setLabel"] = snapshot.setLabel
            context["suggestedWeightKg"] = snapshot.suggestedWeightKg
            context["suggestedReps"] = snapshot.suggestedReps
            context["sessionLabel"] = snapshot.sessionLabel
            context["colorHex"] = snapshot.colorHex
            context["measurementRaw"] = snapshot.measurementRaw
            context["exerciseProgress"] = snapshot.exerciseProgress
            if let w = snapshot.previousWeightKg, let r = snapshot.previousReps {
                context["previousWeightKg"] = w
                context["previousReps"] = r
            } else {
                context.removeValue(forKey: "previousWeightKg")
                context.removeValue(forKey: "previousReps")
            }
            context["setsCompleted"] = snapshot.setsCompleted
            if let pr = latestPR,
               pr.exerciseId == snapshot.exerciseId,
               Date().timeIntervalSince(pr.at) < 15 {
                context["prId"] = pr.id; context["prText"] = pr.text
                context["prExerciseId"] = pr.exerciseId; context["prAt"] = pr.at
            } else {
                context.removeValue(forKey: "prId"); context.removeValue(forKey: "prText")
                context.removeValue(forKey: "prExerciseId"); context.removeValue(forKey: "prAt")
            }
            if let line = coachLine { context["coachLine"] = line } else { context.removeValue(forKey: "coachLine") }
            context["adjustPct"] = snapshot.adjustPct
            context["isFlareDay"] = snapshot.isFlareDay
            context["flareEnabled"] = snapshot.flareEnabled
            context["exerciseId"] = snapshot.exerciseId
            context["exerciseList"] = snapshot.exerciseList
            if let r = snapshot.suggestionReason, !r.isEmpty { context["suggestionReason"] = r } else { context.removeValue(forKey: "suggestionReason") }
            if let note = snapshot.supersetNote { context["supersetNote"] = note } else { context.removeValue(forKey: "supersetNote") }
            if let side = snapshot.sideNote { context["sideNote"] = side } else { context.removeValue(forKey: "sideNote") }
            if let hint = snapshot.loadHint { context["loadHint"] = hint } else { context.removeValue(forKey: "loadHint") }
            context["volumeKg"] = snapshot.volumeKg
            context["prefersLbs"] = prefersLbs
            context["liveSetCues"] = LiveSetCueSettings.isEnabled
            context["lang"] = Self.watchLanguage
            context["repOffset"] = WatchTelemetryStore.repOffset
            context["maxHR"] = LiveHRManager.shared.maxHR
            // WCSession application context is plist-serialized — Date
            // survives, but only set the keys when there's an active rest
            // window so a stale rest end-date doesn't leak into the next
            // exercise's snapshot.
            if let restEnd = snapshot.restEndDate, let restTotal = snapshot.restTotalSeconds {
                context["restEndDate"] = restEnd
                context["restTotalSeconds"] = restTotal
            } else {
                context.removeValue(forKey: "restEndDate")
                context.removeValue(forKey: "restTotalSeconds")
            }
        } else {
            context["sessionActive"] = false
            context["allSetsDone"] = false   // QA Dec 31
            context["sessionDiscarded"] = nextEndIsDiscard   // QA Dec 31: Discard → Watch drops its Health workout
            nextEndIsDiscard = false
        }
        if sendContext(context, tag: "snapshot seq=\(snapshotSeq)") {
            pendingSnapshot = nil
            DebugLog.log("push", "snapshot seq=\(snapshotSeq) ex=\(snapshot?.exerciseId ?? "-") set=\(snapshot?.setLabel ?? "-") w=\(snapshot?.suggestedWeightKg ?? 0) reps=\(snapshot?.suggestedReps ?? 0) rest=\(snapshot?.restEndDate != nil)")
        } else if let snapshot {
            pendingSnapshot = snapshot   // retry on the next reachability change
        }
    }

    /// Unit + max-HR preferences the watch needs even before a session starts
    /// (standalone watch workouts show HR zones too).
    var prefersLbs = false
    func pushPreferences(prefersLbs: Bool) {
        self.prefersLbs = prefersLbs
        guard isFullyConnected, WCSession.default.activationState == .activated else { return }
        var context = currentApplicationContext()
        context["prefersLbs"] = prefersLbs
        context["liveSetCues"] = LiveSetCueSettings.isEnabled
            context["lang"] = Self.watchLanguage
        context["maxHR"] = LiveHRManager.shared.maxHR
        context["repOffset"] = WatchTelemetryStore.repOffset
        sendContext(context, tag: "context")
    }

    /// Today's exercises, so the watch can run the session without the phone.
    func pushPlan(dayName: String, colorHex: String, exercises: [[String: Any]], dayCode: String? = nil) {
        guard isFullyConnected, WCSession.default.activationState == .activated else { return }
        var context = currentApplicationContext()
        context["planDayName"] = DayText.name(dayName)   // Dec 30: in the app language ("Bütün bədən B")
        // QA Dec 31: the day's code too, so a Watch-only workout can be saved under it (Watch must echo it as "dayCode").
        if let dayCode, !dayCode.isEmpty { context["planDayCode"] = dayCode }
        context["planColorHex"] = colorHex
        context["planExercises"] = exercises
        sendContext(context, tag: "context")
    }

    /// Generic merge of health keys into the application context.
    private var pendingHealth: [String: Any] = [:]
    func pushHealth(_ values: [String: Any]) {
        guard isFullyConnected, WCSession.default.activationState == .activated else {
            pendingHealth.merge(values) { _, new in new }
            return
        }
        var context = currentApplicationContext()
        pendingHealth.merge(values) { _, new in new }
        pendingHealth.forEach { context[$0.key] = $0.value }
        pendingHealth = [:]
        sendContext(context, tag: "context")
    }

    func pushWaterTotal(_ ml: Int) {
        guard isFullyConnected, WCSession.default.activationState == .activated else {
            pendingWaterMl = ml
            return
        }
        pendingWaterMl = nil
        var context: [String: Any] = currentApplicationContext()
        context["waterMl"] = ml
        context["waterTargetMl"] = WaterStore.dailyTargetMl
        sendContext(context, tag: "context")
    }

    /// Push the phone's baseline-relative readiness score to the watch so it
    /// doesn't have to fall back on absolute-threshold guesswork (population
    /// averages for HRV/RHR miss personal baselines by a wide margin).
    func pushReadiness(score: Int, band: String, recommendation: String?,
                       sleepScore: Int? = nil, effortScore: Int? = nil) {
        guard isFullyConnected, WCSession.default.activationState == .activated else {
            pendingReadiness = (score, band, recommendation, sleepScore, effortScore)
            return
        }
        pendingReadiness = nil
        var context: [String: Any] = currentApplicationContext()
        context["lang"] = Self.watchLanguage   // Dec 30: sent with every readiness push, not only during a workout
        context["readinessScore"] = score
        context["readinessBand"] = band
        context["readinessRecommendation"] = recommendation ?? ""
        context["readinessTimestamp"] = Date()
        // Sleep + Effort scores for the watch's three-ring glance.
        // Removed when unknown so the watch shows "–", not a stale number.
        if let sleepScore { context["sleepScore"] = sleepScore } else { context.removeValue(forKey: "sleepScore") }
        if let effortScore { context["effortScore"] = effortScore } else { context.removeValue(forKey: "effortScore") }
        sendContext(context, tag: "context")
    }

    /// Tells the watch which sets the phone has applied (covers sets that arrived via transferUserInfo).
    fileprivate func pushAck() {
        guard isFullyConnected, WCSession.default.activationState == .activated else { return }
        var context = currentApplicationContext()
        context["ackedSetIds"] = Array(processedSetIds.suffix(20))
        // Not a new snapshot: drop seq so the watch doesn't re-apply the old one.
        context.removeValue(forKey: "seq")
        sendContext(context, tag: "ack")
    }

    /// Asks the watch to send its debug log (arrives via didReceive file).
    func requestWatchLogs() {
        guard WCSession.default.activationState == .activated else { return }
        let msg: [String: Any] = ["action": "sendLogs"]
        if WCSession.default.isReachable {
            WCSession.default.sendMessage(msg, replyHandler: nil, errorHandler: { _ in
                WCSession.default.transferUserInfo(msg)
            })
        } else {
            WCSession.default.transferUserInfo(msg)
        }
        DebugLog.log("diag", "requested watch log")
    }

    // MARK: - Pending push queue

    /// Holds the most recent snapshot that failed to send (connectivity down).
    /// Retried automatically when reachability changes. Only the latest
    /// snapshot matters — older ones are stale by definition.
    private var pendingSnapshot: WatchSessionSnapshot? = nil
    private var pendingWaterMl: Int? = nil
    private var pendingReadiness: (score: Int, band: String, recommendation: String?, sleepScore: Int?, effortScore: Int?)? = nil

    /// Retry any queued pushes — called when reachability flips to true.
    private func flushPendingPushes() {
        guard isFullyConnected, WCSession.default.activationState == .activated else { return }
        if !pendingHealth.isEmpty { pushHealth([:]) }
        if let snapshot = pendingSnapshot {
            pendingSnapshot = nil
            pushSessionSnapshot(snapshot)
        }
        if let ml = pendingWaterMl {
            pendingWaterMl = nil
            pushWaterTotal(ml)
        }
        if let r = pendingReadiness {
            pendingReadiness = nil
            pushReadiness(score: r.score, band: r.band, recommendation: r.recommendation,
                          sleepScore: r.sleepScore, effortScore: r.effortScore)
        }
    }

    /// The language the iPhone app shows, for the watch (Dec 30, Emin's Watch screenshots were in English).
    /// `Tr.bundle.preferredLocalizations` of an .lproj bundle doesn't reliably name its language.
    static var watchLanguage: String {
        let pick = UserDefaults.standard.string(forKey: "paya_language") ?? "system"
        if pick != "system" { return pick }
        let sys = String((Locale.preferredLanguages.first ?? "en").prefix(2))
        return sys == "az" ? "az" : "en"
    }

    private func currentApplicationContext() -> [String: Any] {
        WCSession.default.activationState == .activated
            ? WCSession.default.applicationContext
            : [:]
    }
}

// MARK: - WCSessionDelegate

extension WatchSessionManager: WCSessionDelegate {

    nonisolated func session(
        _ session: WCSession,
        activationDidCompleteWith activationState: WCSessionActivationState,
        error: Error?
    ) {
        DebugLog.log("conn", "activated state=\(activationState.rawValue) reachable=\(session.isReachable)")
        Task { @MainActor in
            WatchSessionManager.shared.hasActivated = true
            WatchSessionManager.shared.refreshStatus()
            // Flush anything queued before activation completed
            WatchSessionManager.shared.flushPendingPushes()
        }
    }

    nonisolated func sessionDidBecomeInactive(_ session: WCSession) {
        // Multi-watch switch: the old watch is disconnecting. Update status
        // so the UI reflects the transient state (Apple docs: this is brief,
        // followed by sessionDidDeactivate).
        Task { @MainActor in
            WatchSessionManager.shared.isWatchReachable = false
        }
    }

    nonisolated func sessionDidDeactivate(_ session: WCSession) {
        // Multi-watch handoff complete — re-activate so the new watch's
        // delegate callbacks start flowing (Apple docs requirement).
        session.activate()
    }

    nonisolated func sessionReachabilityDidChange(_ session: WCSession) {
        DebugLog.log("conn", "reachable=\(session.isReachable)")
        Task { @MainActor in
            WatchSessionManager.shared.refreshStatus()
            // When the watch comes back in range, flush any queued pushes
            // so the watch gets the latest state without user intervention.
            if session.isReachable {
                WatchSessionManager.shared.flushPendingPushes()
            }
        }
    }

    nonisolated func sessionWatchStateDidChange(_ session: WCSession) {
        Task { @MainActor in
            WatchSessionManager.shared.refreshStatus()
        }
    }

    // MARK: - Incoming messages (fire-and-forget)

    nonisolated func session(_ session: WCSession, didReceiveMessage message: [String: Any]) {
        Task { @MainActor in
            WatchSessionManager.shared.handleIncomingMessage(message)
        }
    }

    // MARK: - Incoming messages (reply expected)
    // If the watch ever sends with a replyHandler, WCSession requires this
    // overload — without it the watch times out after 60s and the user sees
    // a connectivity error. Even if we don't have meaningful reply data, we
    // must call the handler to close the channel.

    nonisolated func session(
        _ session: WCSession,
        didReceiveMessage message: [String: Any],
        replyHandler: @escaping ([String: Any]) -> Void
    ) {
        nonisolated(unsafe) let reply = replyHandler
        Task { @MainActor in
            if (message["action"] as? String) == "startSession" {
                let started = WatchSessionManager.shared.onStartSessionRequested?() ?? false
                reply(["status": started ? "started" : "unavailable"])
            } else if (message["action"] as? String) == "logSet" {
                WatchSessionManager.shared.handleIncomingMessage(message)
                // Reply even for duplicates so the watch can show "Logged"; but only if the phone can record it.
                // QA Dec 31: a set parked for the Train screen counts too (it is saved on the phone and applied later).
                let ok = WatchSessionManager.shared.onSetLogged != nil
                    || WatchSessionManager.shared.isPendingWatchSet((message["setId"] as? String) ?? "")
                reply(["status": ok ? "applied" : "unavailable", "setId": (message["setId"] as? String) ?? ""])
            } else {
                WatchSessionManager.shared.handleIncomingMessage(message)
                reply(["status": "ok"])
            }
        }
    }

    // MARK: - Guaranteed-delivery user info (watch queued while phone was away)

    nonisolated func session(_ session: WCSession, didReceiveUserInfo userInfo: [String: Any] = [:]) {
        Task { @MainActor in
            WatchSessionManager.shared.handleIncomingMessage(userInfo)
        }
    }

    // MARK: - Files (the watch's debug log)

    nonisolated func session(_ session: WCSession, didReceive file: WCSessionFile) {
        guard (file.metadata?["kind"] as? String) == "debuglog" else { return }
        // The file is deleted when this method returns, so copy it now.
        let dest = DebugLog.receivedWatchLogURL
        try? FileManager.default.removeItem(at: dest)
        try? FileManager.default.copyItem(at: file.fileURL, to: dest)
        DebugLog.log("diag", "received watch log")
    }

    // MARK: - Incoming application context
    // The watch can push context back to the phone (e.g. last workout HR
    // summary, complication state). Without this delegate method, those
    // updates silently vanish and the watch-side `updateApplicationContext`
    // call appears to succeed from the watch's perspective.

    nonisolated func session(
        _ session: WCSession,
        didReceiveApplicationContext applicationContext: [String: Any]
    ) {
        Task { @MainActor in
            // Fallback HR delivery path: the watch prefers `sendMessage` for
            // real-time BPM (handled in `handleIncomingMessage` below), but
            // that requires the phone to be reachable. When it isn't — phone
            // locked/backgrounded mid-set, the common case during an actual
            // lift — the watch pushes the latest BPM via application context
            // instead, which doesn't require reachability. Without this
            // path, HR only ever registered for whichever set happened
            // before the phone stopped being reachable.
            if let bpm = applicationContext["watchHR"] as? Int, bpm > 30 && bpm < 250 {
                WatchSessionManager.shared.watchHeartRate = bpm
                WatchSessionManager.shared.watchHeartRateTimestamp = Date()
            }
        }
    }
}

// MARK: - Message dispatch (shared by fire-and-forget + reply-handler paths)

extension WatchSessionManager {
    fileprivate func handleIncomingMessage(_ message: [String: Any]) {
        guard let action = message["action"] as? String else { return }
        switch action {
        case "setStarted":
            // Backlog NC 8 A: the Watch felt reps start during the rest.
            SmartRestCoach.shared.watchSawSetStart()
        case "logSet":
            // Sets can arrive twice (live message + guaranteed-delivery retry);
            // the watch tags each with a unique id so only one is applied.
            let setId = (message["setId"] as? String) ?? "-"
            let sentWeight = message["weightKg"] as? Double ?? 0
            let sentRepsRaw = message["reps"] as? Int ?? 0
            let appState = UIApplication.shared.applicationState
            if let id = message["setId"] as? String {
                guard !processedSetIds.contains(id) else {
                    DebugLog.log("logSet", "DUPLICATE ignored id=\(setId.prefix(8)) appState=\(appState.rawValue)")
                    return
                }
                processedSetIds.append(id)
                if processedSetIds.count > 200 { processedSetIds.removeFirst(100) }
                persistProcessedIds()
            }
            DebugLog.log("logSet", "received id=\(setId.prefix(8)) w=\(sentWeight) reps=\(sentRepsRaw) ex=\(message["exerciseId"] as? String ?? "-") appState=\(appState.rawValue)")
            let weight = message["weightKg"] as? Double ?? 0
            let reps = message["reps"] as? Int ?? 0
            // S-22: ignore impossible values from the watch.
            guard weight.isFinite, weight >= 0, weight <= 1000, reps >= 0, reps <= 500 else {
                DebugLog.log("logSet", "REJECTED out-of-range set")
                return
            }
            // QA Dec 31: no Train screen yet (app was killed / opened on Home): park the set, never drop it.
            if onSetLogged == nil {
                queueWatchSet(message)
            } else {
                applyWatchSet(message)
            }
            pushAck()
        case "debugLogRequest":
            break
        case "selectExercise":
            if let id = message["exerciseId"] as? String { onSelectExerciseRequested?(id) }
        case "offlineSession":
            if let handler = onOfflineSessionReceived {
                handler(message)
            } else {
                var pending = (UserDefaults.standard.array(forKey: Self.pendingOfflineKey) as? [[String: Any]]) ?? []
                pending.append(message)
                UserDefaults.standard.set(pending, forKey: Self.pendingOfflineKey)
            }
        case "workoutSummary":
            WatchWorkoutSummaryStore.add(from: message)
        case "addWarmups":
            onAddWarmupsRequested?()
        case "logMeal":
            if let id = message["id"] as? String { onMealRequested?(id) }
        case "logWeight":
            if let kg = message["kg"] as? Double { onWeightRequested?(kg) }
        case "medTaken":
            if let id = message["id"] as? String { onMedTaken?(id) }
        case "exerciseNote":
            onNoteReceived?(message["text"] as? String ?? "")
        case "addWater":
            let ml = message["ml"] as? Int ?? 0
            onWaterAdded?(ml)
        case "skipRest":
            onSkipRestRequested?()
        case "endSession":
            if let handler = onEndSessionRequested {
                handler()
            } else {
                // QA Dec 31: keep the Watch "End" until the Train screen has restored the workout.
                UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: Self.pendingWatchEndKey)
                DebugLog.log("session", "Watch End QUEUED (no handler yet)")
            }
        case "setFlareDay":
            onFlareDayRequested?(message["value"] as? Bool ?? false)
        case "quickCheckIn":
            let energy = message["energy"] as? Int ?? 2
            let soreness = message["soreness"] as? Int ?? 1
            let hasSymptom = message["hasSymptom"] as? Bool ?? false
            onCheckInReceived?(energy, soreness, hasSymptom)
        case "liveCue":
            guard LiveSetCueSettings.isEnabled, let key = message["cue"] as? String else { break }
            liveCueKey = key
            UIImpactFeedbackGenerator(style: key == "fast" ? .soft : .medium).impactOccurred()
            liveCueTask?.cancel()
            liveCueTask = Task { @MainActor [weak self] in
                try? await Task.sleep(nanoseconds: 8_000_000_000)
                guard !Task.isCancelled else { return }
                self?.liveCueKey = nil
            }
        case "heartRate":
            // Watch companion streams HR samples — Apple Watch writes HR
            // every ~5s during workouts, ~10min passively. This real-time
            // bridge avoids the HealthKit sync delay (up to 15 min).
            if let bpm = message["bpm"] as? Int, bpm > 30 && bpm < 250 {
                watchHeartRate = bpm
                watchHeartRateTimestamp = Date()
            }
        default:
            break
        }
    }
}
