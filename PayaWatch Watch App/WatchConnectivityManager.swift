import Foundation
import WatchConnectivity
import WatchKit

// MARK: - Watch Connectivity Manager (watchOS side)
// Mirrors the iPhone's active session + water total, and sends set-logged /
// water-added actions back. Uses application context for state (so the watch
// UI reflects the phone even after a relaunch) and messages for actions.
//
// NEW: starts an HKWorkoutSession when the phone's training session begins,
// streams live heart rate samples back via sendMessage so the phone's
// LiveHRManager has real-time BPM during exercises.

@MainActor
@Observable
final class WatchConnectivityManager: NSObject {

    static let shared = WatchConnectivityManager()

    var sessionActive: Bool = false
    /// QA Dec 31: the phone says every set is ticked but the workout is still open (not finished yet).
    /// The workout keeps running here until End on the Watch or Finish on the phone.
    var allSetsDone: Bool = false
    var exerciseName: String = ""
    var setLabel: String = ""
    var suggestedWeightKg: Double = 20
    var suggestedReps: Int = 10
    var sessionLabel: String = ""
    var colorHex: String = "2563EB"
    /// Mirrors ExerciseMeasurement's rawValue from the phone target (not
    /// shared as a type across targets — plain string comparison instead of
    /// pulling the whole file into the watch target for one enum).
    var measurementRaw: String = "weightedReps"
    var showsWeightField: Bool { measurementRaw != "bodyweightReps" && measurementRaw != "timed" }
    var isTimed: Bool { measurementRaw == "timed" }

    // Health context pushed from the phone (all empty until the phone has real data)
    struct WatchMed: Identifiable { var id: String; var name: String; var dose: String; var taken: Bool }
    var flareLevel: String = ""
    var flareWorsening = false
    var flareSummary: String = ""
    var briefing: String = ""
    var postWorkoutProteinG: Int = 0
    var meds: [WatchMed] = []
    /// Shown as a banner (with haptic) once per day when the 24–48 h flare forecast worsens.
    var flareAlertBanner: String?
    private var lastSeenFlareAlert: String? = UserDefaults.standard.string(forKey: "paya_watch_last_flare_alert")

    struct QuickMeal: Identifiable { var id: String; var name: String; var kcal: Int; var protein: Int }
    var quickMeals: [QuickMeal] = []
    var sleepHours: Double = 0
    var hrvMs: Double = 0
    var restingHR: Int = 0
    var latestWeightKg: Double = 0

    var prefersLbs: Bool = false
    var maxHR: Int? = nil
    var previousWeightKg: Double? = nil
    var previousReps: Int? = nil
    var setsCompleted: Int = 0
    var volumeKg: Double = 0
    var adjustPct: Int = 0
    /// Personal auto-detect correction computed on the phone from real logged sets.
    var repOffset: Int = 0
    /// Shown briefly when the phone reports the set just logged was a personal record.
    var prBanner: String?
    private var lastSeenPRId: String? = UserDefaults.standard.string(forKey: "paya_watch_last_pr_id")
    /// Highest phone snapshot number applied; older (stale) snapshots are ignored.
    private var lastAppliedSeq = 0
    /// Bumped whenever the phone moves to a different exercise or set, so the screen can
    /// drop local weight/rep edits that belonged to the previous one.
    var snapshotRevision = 0

    /// State of the most recent set sent to the phone.
    enum LogState { case idle, sending, queued, confirmed }
    var logState: LogState = .idle
    private var lastSetId: String?
    var isFlareDay: Bool = false
    var flareEnabled: Bool = false

    var waterMl: Int = 0
    var waterTargetMl: Int = 2500

    // Readiness score pushed from the phone's baseline-relative
    // ReadinessEngine — preferred over local absolute-threshold guesswork.
    var phoneReadinessScore: Int? = nil
    var phoneReadinessBand: String? = nil
    nonisolated static var appliedLanguage: String? { UserDefaults.standard.string(forKey: "paya_watch_lang") }
    var phoneReadinessRecommendation: String? = nil
    var phoneReadinessTimestamp: Date? = nil
    // Sleep + Effort scores (0...100) from the phone, for the 3-ring glance.
    var phoneSleepScore: Int? = nil
    var phoneEffortScore: Int? = nil

    // Rest timer — end date + total duration from the phone, counted down
    // locally by SessionView (against its own ticking `now`) so there's no
    // ongoing WCSession traffic just to keep a clock running.
    var restEndDate: Date? = nil
    private var lastRestNudgeHandled: Date = .distantPast
    var restTotalSeconds: Int = 0
    var exerciseProgress: String = ""
    var exerciseId: String = ""
    var supersetNote: String? = nil
    /// One-sided exercises: "Left side now, then Right" (nil for two-sided work).
    var sideNote: String? = nil
    /// What the weight number means: "per hand", "total on bar", "stack" (nil when obvious).
    var loadHint: String? = nil
    /// One-line coaching comment from the phone, shown on the rest screen.
    var coachLine: String? = nil
    var suggestionReason: String? = nil
    struct ExerciseItem: Identifiable { let id: String; let name: String; let done: Int; let total: Int }
    var exerciseList: [ExerciseItem] = []

    /// Brief "Logged!" confirmation while we wait for the phone's next-set
    /// snapshot to arrive — previously the UI dropped straight to "No active
    /// session" after every single set, which read as the whole session
    /// ending rather than one set being recorded.
    var justLoggedSet: Bool = false

    /// Set the instant a logSet send genuinely fails to reach the phone
    /// (out of range, phone locked away, Bluetooth/Wi-Fi dropped — all
    /// realistic mid-gym scenarios) so the watch never shows a false
    /// "Logged!" confirmation for a set the phone never received. Cleared
    /// automatically the next time the phone's application context arrives,
    /// confirming the link is back.
    var lastLogFailed: Bool = false

    private override init() {
        super.init()
    }

    func activate() {
        guard WCSession.isSupported() else { return }
        WCSession.default.delegate = self
        WCSession.default.activate()
    }

    // MARK: - Send actions to phone

    /// Sets are sent live when the phone is reachable; otherwise (or if the
    /// live send fails) they go through `transferUserInfo`, which the system
    /// queues and delivers in order whenever the phone is next available —
    /// even hours later. Each set carries a unique id so a set that arrives
    /// both ways is only applied once on the phone.
    func logSet(weightKg: Double, reps: Int, detected: Int? = nil, hrRecovery: Int? = nil, effort: [String: Any] = [:]) {
        if OfflineSessionManager.shared.isActive {
            OfflineSessionManager.shared.logSet(weightKg: weightKg, reps: reps)
            justLoggedSet = true
            Task { try? await Task.sleep(for: .seconds(1.5)); justLoggedSet = false }
            return
        }
        guard WCSession.default.activationState == .activated else { return }
        var payload: [String: Any] = [
            "action": "logSet", "weightKg": weightKg, "reps": reps,
            "setId": UUID().uuidString,
            "exerciseId": exerciseId,
        ]
        if let detected { payload["detectedReps"] = detected }
        if let hrRecovery { payload["hrRecovery"] = hrRecovery }
        // Per-rep timing + HR for the phone's Set Effort Check (suggestion-only; no raw samples).
        payload.merge(effort) { current, _ in current }
        let setId = payload["setId"] as? String ?? ""
        lastSetId = setId
        logState = .sending
        payload["sentAt"] = Date()
        payload["displayedWeightKg"] = weightKg
        payload["suggestedWeightKg"] = suggestedWeightKg
        payload["snapshotSeq"] = lastAppliedSeq
        if WCSession.default.isReachable {
            DebugLog.log("logSet", "send live id=\(setId.prefix(8)) w=\(weightKg) reps=\(reps) ex=\(exerciseId) suggested=\(suggestedWeightKg)")
            WCSession.default.sendMessage(payload, replyHandler: { [weak self] reply in
                Task { @MainActor in
                    guard let self, (reply["status"] as? String) == "applied", self.lastSetId == setId else { return }
                    DebugLog.log("logSet", "confirmed by phone id=\(setId.prefix(8))")
                    self.markConfirmed()
                }
            }, errorHandler: { [weak self] error in
                WCSession.default.transferUserInfo(payload)
                DebugLog.log("logSet", "live send FAILED, queued id=\(setId.prefix(8)) err=\(error.localizedDescription)")
                Task { @MainActor in
                    self?.lastLogFailed = true
                    if self?.lastSetId == setId { self?.logState = .queued }
                }
            })
            lastLogFailed = false
        } else {
            WCSession.default.transferUserInfo(payload)
            DebugLog.log("logSet", "phone not reachable, queued id=\(setId.prefix(8)) w=\(weightKg) reps=\(reps)")
            lastLogFailed = true      // "saved, will sync" — nothing is lost
            logState = .queued
        }
        justLoggedSet = true
        Task {
            try? await Task.sleep(for: .seconds(1.5))
            justLoggedSet = false
        }
        // No confirmation within 5 s: say "Queued" instead of pretending it is done.
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(5))
            if self?.lastSetId == setId, self?.logState == .sending { self?.logState = .queued }
        }
    }

    private func markConfirmed() {
        logState = .confirmed
        lastLogFailed = false
        let id = lastSetId
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(3))
            if self?.lastSetId == id, self?.logState == .confirmed { self?.logState = .idle }
        }
    }

    /// Sends this watch's debug log to the phone (Settings > Diagnostics on the phone requests it).
    func sendDebugLogToPhone() {
        guard WCSession.default.activationState == .activated, let url = DebugLog.snapshotForTransfer() else { return }
        WCSession.default.transferFile(url, metadata: ["kind": "debuglog"])
        DebugLog.log("diag", "sent watch log to phone")
    }

    func requestWarmups() {
        guard WCSession.default.activationState == .activated, WCSession.default.isReachable else { return }
        WCSession.default.sendMessage(["action": "addWarmups"], replyHandler: nil, errorHandler: nil)
    }

    func sendNote(_ text: String) {
        guard WCSession.default.activationState == .activated else { return }
        let payload: [String: Any] = ["action": "exerciseNote", "text": text]
        if WCSession.default.isReachable {
            WCSession.default.sendMessage(payload, replyHandler: nil, errorHandler: { _ in
                WCSession.default.transferUserInfo(payload)
            })
        } else {
            WCSession.default.transferUserInfo(payload)
        }
    }

    func addWater(_ ml: Int) {
        guard WCSession.default.activationState == .activated else { return }
        waterMl += ml
        WCSession.default.sendMessage(
            ["action": "addWater", "ml": ml],
            replyHandler: nil,
            errorHandler: { [weak self] _ in
                // Best-effort optimistic update above already happened;
                // roll it back since the phone never actually got it.
                Task { @MainActor in
                    self?.waterMl -= ml
                }
            }
        )
    }

    func setFlareDay(_ value: Bool) {
        guard WCSession.default.activationState == .activated else { return }
        isFlareDay = value   // optimistic; the phone's next snapshot confirms
        WCSession.default.sendMessage(["action": "setFlareDay", "value": value], replyHandler: nil, errorHandler: { [weak self] _ in
            Task { @MainActor in self?.isFlareDay = !value }
        })
    }

    /// Lets the phone show what the watch measured on its post-workout screen.
    func sendWorkoutSummary(_ s: WorkoutManager.Summary, start: Date, end: Date) {
        guard WCSession.default.activationState == .activated else { return }
        var payload: [String: Any] = [
            "action": "workoutSummary", "kind": s.kind.rawValue, "start": start, "end": end,
            "durationSec": s.duration, "activeKcal": s.activeKcal, "totalKcal": s.totalKcal,
        ]
        if let hr = s.avgHeartRate { payload["avgHR"] = hr }
        WCSession.default.transferUserInfo(payload)
    }

    func sendOfflineSession(_ payload: [String: Any]) {
        guard WCSession.default.activationState == .activated else { return }
        WCSession.default.transferUserInfo(payload)   // delivered whenever the phone is next available
    }

    /// Ask the phone to switch the current exercise (watch has no other way to change it).
    func selectExercise(_ id: String) {
        guard WCSession.default.activationState == .activated, WCSession.default.isReachable else { return }
        exerciseId = id
        WCSession.default.sendMessage(["action": "selectExercise", "exerciseId": id], replyHandler: nil, errorHandler: nil)
    }

    /// +30 s on the watch countdown (local only; the next phone update may reset it).
    func extendRest(by seconds: Int = 30) {
        guard let end = restEndDate else { return }
        restEndDate = end.addingTimeInterval(Double(seconds))
        restTotalSeconds += seconds
    }

    func skipRest() {
        if OfflineSessionManager.shared.isActive { OfflineSessionManager.shared.skipRest(); return }
        guard WCSession.default.activationState == .activated else { return }
        // Clear locally right away — no need to wait on a round trip just
        // to stop showing a countdown the user already dismissed.
        restEndDate = nil
        WCSession.default.sendMessage(["action": "skipRest"], replyHandler: nil, errorHandler: nil)
    }

    func endSession() {
        if OfflineSessionManager.shared.isActive { OfflineSessionManager.shared.finish(); return }
        // End the watch workout right away (it saves to Health) regardless of
        // phone reachability, then tell the phone to wrap up its session.
        if sessionActive { suppressAutoStart = true }
        WorkoutManager.shared.end()
        guard WCSession.default.activationState == .activated else { return }
        WCSession.default.sendMessage(["action": "endSession"], replyHandler: nil, errorHandler: nil)
    }

    func sendCheckIn(_ payload: [String: Any]) {
        guard WCSession.default.activationState == .activated else { return }
        var msg = payload
        msg["action"] = "quickCheckIn"
        WCSession.default.sendMessage(msg, replyHandler: nil, errorHandler: nil)
    }

    // MARK: - Live HR relay
    //
    // WorkoutManager (HKWorkoutSession + live builder) produces the heart-rate
    // samples; this just forwards them to the phone. `sendMessage` needs the
    // phone to be reachable; when it isn't (locked/pocketed mid-set) the BPM
    // goes via application context, which doesn't, so HR never goes dark.

    nonisolated static func relayHeartRate(_ bpm: Int) {
        guard WCSession.default.activationState == .activated else { return }
        if WCSession.default.isReachable {
            WCSession.default.sendMessage(
                ["action": "heartRate", "bpm": bpm],
                replyHandler: nil,
                errorHandler: { _ in pushHRViaApplicationContext(bpm: bpm) }
            )
        } else {
            pushHRViaApplicationContext(bpm: bpm)
        }
    }

    private nonisolated static func pushHRViaApplicationContext(bpm: Int) {
        var context = WCSession.default.applicationContext
        context["watchHR"] = bpm
        try? WCSession.default.updateApplicationContext(context)
    }

    /// True after the user ends a phone-linked workout from the watch, until
    /// the phone confirms its session is over — stops a late context push
    /// from silently restarting the workout.
    private var suppressAutoStart = false

    /// When the Watch last tried to start the phone-linked workout (retry after 30 s if it failed).
    private var lastAutoStartTry: Date?

    private func startWorkoutForHR() {
        guard !suppressAutoStart else { return }
        lastAutoStartTry = Date()
        if WorkoutManager.shared.isActive {
            WorkoutManager.shared.linkedToPhone = true   // adopt a workout already running
        } else {
            WorkoutManager.shared.start(.strength, linked: true)   // ignored while one is starting (Jan 2)
        }
    }

    /// Called when the phone launched this app via startWatchApp(with:) at session start.
    func startPhoneLaunchedWorkout() {
        suppressAutoStart = false
        startWorkoutForHR()
    }

    /// QA Dec 31: `discard` = the phone threw the session away, so the Watch drops the Health workout too.
    private func stopWorkoutForHR(discard: Bool = false) {
        WorkoutManager.shared.end(discard: discard)
    }

    // MARK: - Start today's session from the watch

    enum StartResult { case idle, starting, started, needsPhone }
    var startResult: StartResult = .idle

    /// Jan 2 (Emin: "when I click on Start Workout in Apple Watch, it doesn't start. Just same buttons again
    /// and again"). The Watch used to wait for the phone and, when the phone said no (Paya closed, not on the
    /// Train tab, out of reach), only changed a small subtitle. Now the Watch workout always starts:
    /// linked to the phone when it started, otherwise today's plan on the Watch (sets sync later).
    func requestStartSession() {
        guard WCSession.default.activationState == .activated, WCSession.default.isReachable else {
            finishStart(reachable: false, reply: nil)
            return
        }
        startResult = .starting
        WCSession.default.sendMessage(
            ["action": "startSession"],
            replyHandler: { reply in
                let status = reply["status"] as? String
                Task { @MainActor in WatchConnectivityManager.shared.finishStart(reachable: true, reply: status) }
            },
            errorHandler: { _ in
                Task { @MainActor in WatchConnectivityManager.shared.finishStart(reachable: true, reply: nil) }
            }
        )
    }

    private func finishStart(reachable: Bool, reply: String?) {
        let offline = OfflineSessionManager.shared
        let action = WatchStartRules.afterPhoneAsk(reachable: reachable, phoneReply: reply, hasPlan: offline.hasPlan)
        DebugLog.log("start", "watch start reachable=\(reachable) reply=\(reply ?? "-") -> \(action)")
        switch action {
        case .linkedToPhone:
            startResult = .started
            startPhoneLaunchedWorkout()   // don't wait for the phone's context to arrive
        case .watchPlan:
            startResult = .needsPhone
            offline.releaseIfStuck()
            offline.start()
        case .watchOnly:
            startResult = .needsPhone
            WorkoutManager.shared.start(.strength, linked: false)
        }
    }

    // MARK: - Apply incoming context

    private func applyHealth(_ c: [String: Any]) {
        flareLevel = c["flareLevel"] as? String ?? flareLevel
        flareWorsening = c["flareWorsening"] as? Bool ?? flareWorsening
        flareSummary = c["flareSummary"] as? String ?? flareSummary
        briefing = c["briefing"] as? String ?? briefing
        postWorkoutProteinG = c["postWorkoutProteinG"] as? Int ?? postWorkoutProteinG
        sleepHours = c["sleepHours"] as? Double ?? sleepHours
        hrvMs = c["hrvMs"] as? Double ?? hrvMs
        restingHR = c["restingHR"] as? Int ?? restingHR
        latestWeightKg = c["latestWeightKg"] as? Double ?? latestWeightKg
        if let rows = c["quickMeals"] as? [[String: Any]] {
            quickMeals = rows.compactMap { r in
                guard let id = r["id"] as? String, let name = r["name"] as? String else { return nil }
                return QuickMeal(id: id, name: name, kcal: r["kcal"] as? Int ?? 0, protein: r["protein"] as? Int ?? 0)
            }
        }
        if let rows = c["meds"] as? [[String: Any]] {
            meds = rows.compactMap { r in
                guard let id = r["id"] as? String, let name = r["name"] as? String else { return nil }
                return WatchMed(id: id, name: name, dose: r["dose"] as? String ?? "", taken: r["taken"] as? Bool ?? false)
            }
        }
        // Never pop a full-screen flare alert mid-workout; it stays unseen and
        // shows once the session ends.
        if !sessionActive, let id = c["flareAlertId"] as? String, !id.isEmpty, id != lastSeenFlareAlert {
            lastSeenFlareAlert = id
            UserDefaults.standard.set(id, forKey: "paya_watch_last_flare_alert")
            flareAlertBanner = flareSummary.isEmpty ? "Flare risk is rising over the next 24–48 h." : flareSummary
        }
    }

    func markMedTaken(_ id: String) {
        guard let i = meds.firstIndex(where: { $0.id == id }), !meds[i].taken else { return }
        meds[i].taken = true   // optimistic; the phone confirms with its next push
        let payload: [String: Any] = ["action": "medTaken", "id": id]
        guard WCSession.default.activationState == .activated else { return }
        if WCSession.default.isReachable {
            WCSession.default.sendMessage(payload, replyHandler: nil, errorHandler: { _ in
                WCSession.default.transferUserInfo(payload)
            })
        } else {
            WCSession.default.transferUserInfo(payload)
        }
    }

    /// Sends a quick log (meal / weight) with guaranteed delivery if the phone is away.
    private func sendQuick(_ payload: [String: Any]) {
        guard WCSession.default.activationState == .activated else { return }
        if WCSession.default.isReachable {
            WCSession.default.sendMessage(payload, replyHandler: nil, errorHandler: { _ in
                WCSession.default.transferUserInfo(payload)
            })
        } else {
            WCSession.default.transferUserInfo(payload)
        }
    }
    func logMeal(_ id: String) { sendQuick(["action": "logMeal", "id": id]) }
    func logWeight(kg: Double) { sendQuick(["action": "logWeight", "kg": kg]) }

    func logSymptomFromAlert() {
        sendCheckIn(["energy": 2, "soreness": 1, "hasSymptom": true])
        flareAlertBanner = nil
    }

    private func apply(_ context: [String: Any], isReplay: Bool = false) {
        // Ignore a snapshot older than one already applied (contexts can arrive late or out of order).
        if let seq = context["seq"] as? Int {
            if seq < lastAppliedSeq {
                DebugLog.log("apply", "IGNORED stale seq=\(seq) < \(lastAppliedSeq)")
                return
            }
            lastAppliedSeq = seq
        }
        if let sentAt = context["sentAt"] as? Date {
            DebugLog.log("apply", "seq=\(context["seq"] as? Int ?? -1) age=\(String(format: "%.1f", Date().timeIntervalSince(sentAt)))s replay=\(isReplay) ex=\(context["exerciseId"] as? String ?? "-") set=\(context["setLabel"] as? String ?? "-") w=\(context["suggestedWeightKg"] as? Double ?? -1)")
        }
        // The phone confirms sets it has applied (also covers sets that arrived via transferUserInfo).
        if let acked = context["ackedSetIds"] as? [String], let last = lastSetId, acked.contains(last),
           logState == .sending || logState == .queued {
            DebugLog.log("logSet", "confirmed via ack id=\(last.prefix(8))")
            markConfirmed()
        }
        if let live = context["liveSetCues"] as? Bool { MotionSetDetector.shared.liveCuesEnabled = live }
        applyHealth(context)
        OfflineSessionManager.shared.loadPlan(from: context)
        OfflineSessionManager.shared.releaseIfStuck()   // Jan 2: a plan session with no workout must not block the phone
        if OfflineSessionManager.shared.isActive {
            // A local offline session owns the display; only keep preferences fresh.
            prefersLbs = context["prefersLbs"] as? Bool ?? prefersLbs
            maxHR = context["maxHR"] as? Int ?? maxHR
            repOffset = context["repOffset"] as? Int ?? repOffset
            waterMl = context["waterMl"] as? Int ?? waterMl
            return
        }
        justLoggedSet = false
        if logState != .queued { lastLogFailed = false }
        let wasActive = sessionActive
        let previousExerciseId = exerciseId
        let previousSetLabel = setLabel
        if let active = context["sessionActive"] as? Bool {
            sessionActive = active
        }
        allSetsDone = sessionActive && (context["allSetsDone"] as? Bool ?? false)   // QA Dec 31

        // Start/stop HR workout session based on phone's training state.
        // Jan 2: also retry (every 30 s at most) when the phone runs a session but the Watch has none,
        // e.g. the first start failed. Before, only the first "running" message could start it.
        let wm = WorkoutManager.shared
        if sessionActive && WatchStartRules.shouldAutoStart(
            phoneSessionActive: true, workoutActive: wm.isActive, starting: wm.isStarting,
            endedOnWatch: suppressAutoStart,
            secondsSinceLastTry: wasActive ? lastAutoStartTry.map { Date().timeIntervalSince($0) } : nil) {
            startWorkoutForHR()
        } else if sessionActive && wm.isActive {
            wm.linkedToPhone = true
        } else if !sessionActive {
            suppressAutoStart = false
            // QA Dec 31: the phone sends "sessionDiscarded" = true with the "no session" context when the
            // person tapped Discard; then the Watch must not save the workout to Apple Health.
            if wasActive { stopWorkoutForHR(discard: context["sessionDiscarded"] as? Bool ?? false) }
        }
        exerciseName = context["exerciseName"] as? String ?? exerciseName
        setLabel = context["setLabel"] as? String ?? setLabel
        suggestedWeightKg = context["suggestedWeightKg"] as? Double ?? suggestedWeightKg
        suggestedReps = context["suggestedReps"] as? Int ?? suggestedReps
        sessionLabel = context["sessionLabel"] as? String ?? sessionLabel
        colorHex = context["colorHex"] as? String ?? colorHex
        measurementRaw = context["measurementRaw"] as? String ?? measurementRaw
        waterMl = context["waterMl"] as? Int ?? waterMl
        waterTargetMl = context["waterTargetMl"] as? Int ?? waterTargetMl
        exerciseProgress = context["exerciseProgress"] as? String ?? exerciseProgress
        exerciseId = context["exerciseId"] as? String ?? exerciseId
        if exerciseId != previousExerciseId {
            prBanner = nil   // a record belongs to the exercise it was set on
        }
        if exerciseId != previousExerciseId || setLabel != previousSetLabel {
            snapshotRevision += 1   // new exercise/set: drop local weight and rep edits
        }
        supersetNote = context["supersetNote"] as? String
        sideNote = context["sideNote"] as? String
        loadHint = context["loadHint"] as? String
        suggestionReason = context["suggestionReason"] as? String
        coachLine = context["coachLine"] as? String
        if let list = context["exerciseList"] as? [[String: Any]] {
            exerciseList = list.compactMap {
                guard let id = $0["id"] as? String, let name = $0["name"] as? String else { return nil }
                return ExerciseItem(id: id, name: name, done: $0["done"] as? Int ?? 0, total: $0["total"] as? Int ?? 0)
            }
        }
        // Follow the iPhone app's language (applies the next time the watch app opens).
        if let lang = context["lang"] as? String { UserDefaults.standard.set([lang], forKey: "AppleLanguages") }
        prefersLbs = context["prefersLbs"] as? Bool ?? prefersLbs
        maxHR = context["maxHR"] as? Int ?? maxHR
        previousWeightKg = context["previousWeightKg"] as? Double
        previousReps = context["previousReps"] as? Int
        setsCompleted = context["setsCompleted"] as? Int ?? setsCompleted
        if let id = context["prId"] as? String, id != lastSeenPRId, let text = context["prText"] as? String {
            // Show only a fresh record for the exercise on screen; never on a replay of cached context.
            lastSeenPRId = id
            UserDefaults.standard.set(id, forKey: "paya_watch_last_pr_id")
            let prExercise = context["prExerciseId"] as? String
            let age = (context["prAt"] as? Date).map { Date().timeIntervalSince($0) }
            if !isReplay, prExercise == exerciseId, let age, age < 15 {
                prBanner = text
                DebugLog.log("pr", "shown id=\(id.prefix(8)) ex=\(exerciseId) age=\(String(format: "%.1f", age))s")
            } else {
                DebugLog.log("pr", "SUPPRESSED id=\(id.prefix(8)) replay=\(isReplay) prEx=\(prExercise ?? "-") curEx=\(exerciseId) age=\(age.map { String(format: "%.1f", $0) } ?? "-")")
            }
        }
        adjustPct = context["adjustPct"] as? Int ?? 0
        repOffset = context["repOffset"] as? Int ?? repOffset
        isFlareDay = context["isFlareDay"] as? Bool ?? isFlareDay
        flareEnabled = context["flareEnabled"] as? Bool ?? flareEnabled
        volumeKg = context["volumeKg"] as? Double ?? volumeKg
        // Present only when both keys are there — WatchSessionManager
        // removes both together once rest ends, so a partial pair would
        // mean stale data, not a real active rest window.
        if let restEnd = context["restEndDate"] as? Date, let restTotal = context["restTotalSeconds"] as? Int {
            restEndDate = restEnd
            restTotalSeconds = restTotal
        } else {
            restEndDate = nil
        }

        // Smart-rest nudge from the phone: one soft tap when HR has recovered.
        // Only honour a fresh, not-yet-seen timestamp (the context key persists).
        if let nudge = context["restNudgeAt"] as? Date,
           nudge > lastRestNudgeHandled,
           Date().timeIntervalSince(nudge) < 30 {
            lastRestNudgeHandled = nudge
            WKInterfaceDevice.current().play(.directionUp)
        }

        // Dec 30: follow the iPhone app's language from any context (it used to come only with a workout).
        if let lang = context["lang"] as? String, lang != Self.appliedLanguage {
            UserDefaults.standard.set([lang], forKey: "AppleLanguages")
            UserDefaults.standard.set(lang, forKey: "paya_watch_lang")
        }

        // Readiness from the phone's ReadinessEngine (baseline-relative)
        if let score = context["readinessScore"] as? Int {
            phoneReadinessScore = score
            phoneReadinessBand = context["readinessBand"] as? String
            phoneReadinessRecommendation = context["readinessRecommendation"] as? String
            phoneReadinessTimestamp = context["readinessTimestamp"] as? Date
            phoneSleepScore = context["sleepScore"] as? Int
            phoneEffortScore = context["effortScore"] as? Int
        }

        // Mirror into the App Group so the watch face complication (a
        // separate process — can't read this @Observable state directly)
        // has something fresh to show. Cheap to call on every context
        // update; the write itself is a small UserDefaults set.
        let nextSetText: String? = sessionActive && !exerciseName.isEmpty
            ? exerciseName + (showsWeightField ? " · \(String(format: "%.0f", suggestedWeightKg * (prefersLbs ? 2.20462262 : 1)))\(prefersLbs ? "lb" : "kg")×\(suggestedReps)" : " · \(suggestedReps)")
            : nil
        ComplicationSnapshotWriter.write(
            readinessScore: phoneReadinessScore,
            readinessBand: phoneReadinessBand,
            sessionLabel: sessionLabel.isEmpty ? nil : sessionLabel,
            waterMl: waterMl,
            waterTargetMl: waterTargetMl,
            nextSetText: nextSetText,
            briefing: briefing.isEmpty ? nil : briefing
        )
    }
}

// MARK: - WCSessionDelegate

extension WatchConnectivityManager: WCSessionDelegate {

    nonisolated func session(
        _ session: WCSession,
        activationDidCompleteWith activationState: WCSessionActivationState,
        error: Error?
    ) {
        Task { @MainActor in
            DebugLog.log("conn", "activated state=\(activationState.rawValue) reachable=\(session.isReachable) cachedContext=\(!session.applicationContext.isEmpty)")
            if !session.applicationContext.isEmpty {
                WatchConnectivityManager.shared.apply(session.applicationContext, isReplay: true)
            }
        }
    }

    nonisolated func session(_ session: WCSession, didReceiveApplicationContext applicationContext: [String: Any]) {
        Task { @MainActor in
            WatchConnectivityManager.shared.apply(applicationContext)
        }
    }

    nonisolated func session(_ session: WCSession, didReceiveMessage message: [String: Any]) {
        if (message["action"] as? String) == "sendLogs" {
            Task { @MainActor in WatchConnectivityManager.shared.sendDebugLogToPhone() }
        }
    }

    nonisolated func session(_ session: WCSession, didReceiveUserInfo userInfo: [String: Any] = [:]) {
        if (userInfo["action"] as? String) == "smartAlarm" {
            SmartAlarmSession.store(settings: userInfo)
            Task { @MainActor in SmartAlarmSession.shared.reloadSettings() }
            return
        }
        if (userInfo["action"] as? String) == "sendLogs" {
            Task { @MainActor in WatchConnectivityManager.shared.sendDebugLogToPhone() }
        }
    }

    nonisolated func sessionReachabilityDidChange(_ session: WCSession) {
        DebugLog.log("conn", "reachable=\(session.isReachable)")
    }

    #if os(iOS)
    nonisolated func sessionDidBecomeInactive(_ session: WCSession) {}

    nonisolated func sessionDidDeactivate(_ session: WCSession) {}
    #endif
}
