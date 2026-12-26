import Foundation
import WatchConnectivity
import CoreMotion
import Observation
import WatchKit

// Streams wrist motion during an active workout. Rep counts remain suggestions
// for the user to confirm with Log Set.
@MainActor
@Observable
final class MotionSetDetector {

    static let shared = MotionSetDetector()

    var detectedReps: Int?
    private(set) var completedFeatures: MotionFeatureVector?
    /// Per-rep timing/amplitude and HR for the last completed set (sent to the phone for the Set Effort Check).
    private(set) var completedResult: RepDetector.Result?
    private(set) var completedStartHR: Int?
    private(set) var completedPeakHR: Int?
    private var completedAt: Date?
    private var lastHRSample = Date.distantPast
    private(set) var liveProgress: RepDetector.Progress?
    private(set) var isInSet = false
    private(set) var isRunning = false
    /// Settled reps seen so far in the current set (live counter on the watch face).
    private(set) var liveRepCount = 0
    private var lastTickedReps = 0

    /// Tempo taps while a set is in progress; 0 disables the metronome.
    var tempoSeconds: Int {
        didSet { UserDefaults.standard.set(tempoSeconds, forKey: "paya_tempo_seconds") }
    }
    private var lastTap = Date.distantPast

    /// Live cues (phone Settings toggle, pushed through application context). Default on.
    var liveCuesEnabled: Bool {
        didSet {
            UserDefaults.standard.set(liveCuesEnabled, forKey: "paya_live_set_cues")
            if !liveCuesEnabled { liveCue = nil; coach.reset() }
        }
    }
    /// Transient one-line cue for the log page; cleared after a few seconds or when the set ends.
    private(set) var liveCue: LiveSetCoach.Cue?
    private var coach = LiveSetCoach()
    /// Trust threshold for the current exercise (DetectionTrust); also gates the rep suggestion.
    var trustThreshold: Double = 0.7 {
        didSet { coach.minConfidence = trustThreshold }
    }
    private var cueClearTask: Task<Void, Never>?

    var enabled: Bool {
        didSet {
            UserDefaults.standard.set(enabled, forKey: "paya_auto_set_detection")
            if !enabled { stop() }
        }
    }

    /// Samples are discarded while resting or outside the log page.
    var suspended = false {
        didSet {
            guard suspended else { return }
            detector.reset()
            isInSet = false
            liveProgress = nil
            completedFeatures = nil; completedResult = nil; completedStartHR = nil; completedPeakHR = nil; completedAt = nil
            setStartedAt = nil
            clearLiveCue()
        }
    }

    /// Breaths per minute estimated from wrist stillness while resting between sets (nil = no clear reading).
    private(set) var restBreathing: BreathingEstimator.Reading?
    private var breathing = BreathingEstimator(inputRate: 25)
    private var lastBreathLog = Date.distantPast
    private var breathActive = false

    private let motion = CMMotionManager()
    private var detector = RepDetector(sampleRate: 25)

    /// Passive wrist-orientation summary for the last completed set (gyro share per axis, mean gravity).
    /// Logged for tuning only; it never changes rep counting or cues.
    struct OrientationSummary {
        let rotationShares: [Double]
        let meanGravity: [Double]
    }
    private(set) var completedOrientation: OrientationSummary?
    private var rotEnergy = [0.0, 0.0, 0.0]
    private var gravSum = [0.0, 0.0, 0.0]
    private var orientSamples = 0

    private func accumulateOrientation(rot: [Double], grav: [Double]) {
        for i in 0..<3 { rotEnergy[i] += rot[i] * rot[i]; gravSum[i] += grav[i] }
        orientSamples += 1
    }
    private func summarizeOrientation() -> OrientationSummary? {
        let total = rotEnergy.reduce(0, +)
        guard orientSamples > 10, total > 0 else { return nil }
        return OrientationSummary(rotationShares: rotEnergy.map { $0 / total },
                                  meanGravity: gravSum.map { $0 / Double(orientSamples) })
    }
    private func resetOrientation() {
        rotEnergy = [0, 0, 0]; gravSum = [0, 0, 0]; orientSamples = 0
    }
    private var setStartedAt: Date?
    private var lastProgressUpdate = Date.distantPast

    private init() {
        enabled = UserDefaults.standard.object(forKey: "paya_auto_set_detection") as? Bool ?? true
        tempoSeconds = UserDefaults.standard.integer(forKey: "paya_tempo_seconds")
        liveCuesEnabled = UserDefaults.standard.object(forKey: "paya_live_set_cues") as? Bool ?? true
    }

    private func clearLiveCue() {
        cueClearTask?.cancel()
        liveCue = nil
        liveRepCount = 0
        lastTickedReps = 0
        coach.reset()
    }

    /// Feeds the coach with the peaks seen so far and plays haptics for any new cue.
    /// Never touches detectedReps / completedResult, so logging and the post-set effort data are unchanged.
    private func runLiveCoach() {
        guard liveCuesEnabled else { return }
        let wc = WatchConnectivityManager.shared
        coach.plannedReps = wc.isTimed ? nil : wc.suggestedReps
        coach.pacedByTempo = tempoSeconds > 0
        guard let live = detector.liveAnalysis() else { return }
        // Live rep counter + one soft tap per newly settled rep (off while the tempo metronome taps).
        let settled = live.repTimes.filter { live.windowSeconds - $0 >= LiveSetCoach.peakSettleSeconds }.count
        if live.confidence >= 0.45 {
            if settled > lastTickedReps, tempoSeconds == 0 { WKInterfaceDevice.current().play(.click) }
            // Backlog NC 8 A (Emin, Dec 26): 2 reps moving while the rest still counts = the next set started.
            // The phone then drops "Still resting?" for this rest.
            if settled >= 2, lastTickedReps < 2, WatchConnectivityManager.shared.restEndDate != nil,
               WCSession.default.activationState == .activated, WCSession.default.isReachable {
                WCSession.default.sendMessage(["action": "setStarted"], replyHandler: nil, errorHandler: nil)
            }
            lastTickedReps = max(lastTickedReps, settled)
            liveRepCount = settled
        }
        let cues = coach.update(repTimes: live.repTimes, windowSeconds: live.windowSeconds,
                                confidence: live.confidence, repOffset: wc.repOffset,
                                amplitudes: live.amplitudes)
        guard let cue = cues.first else { return }   // at most one cue per tick; others fire on later ticks
        liveCue = cue
        let key: String
        switch cue {
        case .targetReached: key = "target"
        case .approachingLimit: key = "limit"
        case .tooFast: key = "fast"
        case .pushMore: key = "push"
        case .rangeShrinking: key = "range"
        case .uneven: key = "uneven"
        case .steady: key = "steady"
        }
        if WCSession.default.activationState == .activated, WCSession.default.isReachable {
            WCSession.default.sendMessage(["action": "liveCue", "cue": key], replyHandler: nil, errorHandler: nil)
        }
        switch cue {
        case .targetReached, .pushMore: WKInterfaceDevice.current().play(.click)           // short tap
        case .approachingLimit:
            WKInterfaceDevice.current().play(.click)                                      // double tap
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(180))
                WKInterfaceDevice.current().play(.click)
            }
        case .tooFast: WKInterfaceDevice.current().play(.directionDown)                    // softer, distinct
        case .rangeShrinking, .uneven: WKInterfaceDevice.current().play(.retry)
        case .steady: WKInterfaceDevice.current().play(.success)
        }
        cueClearTask?.cancel()
        cueClearTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(6))
            guard !Task.isCancelled else { return }
            self?.liveCue = nil
        }
    }

    func start() {
        guard enabled, !isRunning, motion.isDeviceMotionAvailable else { return }
        detector.reset()
        detectedReps = nil
        liveProgress = nil
        completedFeatures = nil; completedResult = nil; completedStartHR = nil; completedPeakHR = nil; completedAt = nil
        isInSet = false
        setStartedAt = nil
        isRunning = true
        motion.deviceMotionUpdateInterval = 1.0 / 25.0
        motion.startDeviceMotionUpdates(to: .main) { [weak self] data, _ in
            guard let data else { return }
            let acceleration = data.userAcceleration
            let rot = [data.rotationRate.x, data.rotationRate.y, data.rotationRate.z]
            let grav = [data.gravity.x, data.gravity.y, data.gravity.z]
            MainActor.assumeIsolated {
                self?.handle(acceleration.x, acceleration.y, acceleration.z, rot: rot, grav: grav)
            }
        }
    }

    func stop() {
        guard isRunning else { return }
        motion.stopDeviceMotionUpdates()
        isRunning = false
        detector.reset()
        detectedReps = nil
        liveProgress = nil
        completedFeatures = nil; completedResult = nil; completedStartHR = nil; completedPeakHR = nil; completedAt = nil
        isInSet = false
        setStartedAt = nil
        clearLiveCue()
    }

    func consume() {
        completedOrientation = nil
        resetOrientation()
        detector.reset()
        detectedReps = nil
        liveProgress = nil
        completedFeatures = nil; completedResult = nil; completedStartHR = nil; completedPeakHR = nil; completedAt = nil
        isInSet = false
        setStartedAt = nil
        clearLiveCue()
    }

    func resetForExerciseChange() {
        detector.reset()
        detectedReps = nil
        liveProgress = nil
        completedFeatures = nil; completedResult = nil; completedStartHR = nil; completedPeakHR = nil; completedAt = nil
        isInSet = false
        setStartedAt = nil
        clearLiveCue()
    }

    private func handle(_ x: Double, _ y: Double, _ z: Double, rot: [Double] = [0, 0, 0], grav: [Double] = [0, 0, 0]) {
        guard !suspended else {
            breathActive = true
            // Resting: the arm is usually still, so tiny gravity wobble tells us how fast you breathe.
            breathing.feed(gravity: grav, accelMagnitude: (x * x + y * y + z * z).squareRoot())
            let reading = breathing.latest
            if reading != restBreathing { restBreathing = reading }
            let t = Date()
            if let r = reading, t.timeIntervalSince(lastBreathLog) >= 15 {
                lastBreathLog = t
                DebugLog.log("breath", "rest \(r.perMinute)/min q=\(String(format: "%.2f", r.quality))")
            }
            return
        }
        if breathActive { breathing.reset(); restBreathing = nil; breathActive = false }
        let now = Date()
        let wasInSet = detector.isInSet
        let result = detector.feed(x, y, z, gyro: rot, gravity: grav)
        isInSet = detector.isInSet
        SensorExtras.shared.feedMotion(x, y, z, grav: grav, inSet: isInSet || wasInSet)   // Z4 lowering speed

        if !wasInSet && isInSet {
            SensorExtras.shared.setStarted(previous: completedResult, trust: trustThreshold)   // Z3 unlogged set
            completedFeatures = nil; completedResult = nil; completedPeakHR = nil; completedAt = nil
            completedStartHR = WorkoutManager.shared.heartRate
            completedOrientation = nil
            resetOrientation()
            clearLiveCue()
            setStartedAt = now
            lastProgressUpdate = .distantPast
        }

        if isInSet || wasInSet { accumulateOrientation(rot: rot, grav: grav) }
        if let result {
            SensorExtras.shared.setEnded()   // Z4: keep this set's lowering time
            completedOrientation = summarizeOrientation()
            resetOrientation()
            detectedReps = result.reps
            completedFeatures = result.features
            completedResult = result
            completedAt = now
            liveProgress = nil
            isInSet = false
            setStartedAt = nil
            clearLiveCue()
            WKInterfaceDevice.current().play(.notification)
            return
        }

        // Track the HR peak during the set and for a short while after it (wrist HR lags),
        // until the set is logged or the window closes.
        if isInSet || completedAt.map({ now.timeIntervalSince($0) < 45 }) == true,
           now.timeIntervalSince(lastHRSample) >= 1,
           let bpm = WorkoutManager.shared.heartRate {
            lastHRSample = now
            completedPeakHR = max(completedPeakHR ?? 0, bpm)
        }

        guard isInSet else { return }

        if tempoSeconds > 0, now.timeIntervalSince(lastTap) >= Double(tempoSeconds) {
            lastTap = now
            WKInterfaceDevice.current().play(.click)
        }

        guard now.timeIntervalSince(lastProgressUpdate) >= 1 else { return }
        lastProgressUpdate = now
        if let started = setStartedAt {
            liveProgress = detector.progress(elapsedSeconds: now.timeIntervalSince(started))
        }
        runLiveCoach()
    }
}
