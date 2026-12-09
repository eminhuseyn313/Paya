import Foundation

// MARK: - Live set cues (runs on the watch, no phone round trip)
//
// Pure logic: no UIKit/WatchKit, no storage. MotionSetDetector feeds it the rep peaks
// seen so far in the current set; it returns at most one cue per type per set.
//
// SOURCE OF TRUTH for the effort heuristics is Paya/SetEffortCheck.swift (the phone's
// post-set check). The watch target does not share that file, so the minimal constants
// are duplicated below. If you change a number there, change it here.
//
// Grounding: velocity loss within a set tracks proximity to failure
// (Sanchez-Medina & Gonzalez-Badillo 2011; Pareja-Blanco 2017); RIR scale from
// Zourdos 2016. Everything numeric below is a HEURISTIC of this app, not a published
// cut-off, and rep speed is approximated by rep duration from a wrist accelerometer,
// which is much noisier than a bar-velocity encoder.
//
// WHAT THIS IS NOT: it does not check form, and it never tells anyone to train to
// failure. "Approaching limit" is informational. Every cue is a suggestion and nothing
// here changes what gets logged.
struct LiveSetCoach {

    enum Cue: Equatable {
        case targetReached      // detected reps reached the plan
        case approachingLimit   // rep speed fell enough to fit ~1-2 reps in reserve
        case tooFast            // rep cycles shorter than the fast-rep heuristic, twice in a row
        case pushMore           // plan reached with almost no slowdown (set looked easy)
        case rangeShrinking     // rep amplitude fell: reps getting shorter / sloppier
        case uneven             // rep timing is inconsistent
        case steady             // positive: smooth, even tempo
    }

    // MARK: Heuristic constants (mirror Paya/SetEffortCheck.swift)

    /// SetEffortCheck.highConfidence
    static let minConfidence = 0.6
    /// SetEffortCheck.fastRepSeconds: full rep cycle shorter than this ~ momentum.
    static let fastRepSeconds = 2.0
    /// SetEffortCheck.rir(forVelocityLoss:): loss < 30 % maps to RIR <= 2; < 10 % maps to RIR 4.
    /// Live trigger uses the 20 % edge ("about 1-2 reps left").
    static let approachingLossPercent = 20.0
    static let easyLossPercent = 10.0
    /// Reps (rep peaks) needed before any cue. Cues never fire in the first 2 reps; the
    /// slowdown comparison needs 2 baseline + 2 recent rep durations (as SetEffortCheck does).
    static let minRepsAnyCue = 3
    /// Rep amplitude (last 2 vs first 2) below this share = range of motion shrinking (HEURISTIC).
    static let rangeDropShare = 0.7
    /// Coefficient of variation of rep intervals: above = uneven, below = steady (HEURISTIC).
    static let unevenCV = 0.30
    static let steadyCV = 0.12
    static let minRepsForSlowdown = 5
    static let minRepsForTooFast = 4
    /// The newest peak is only trusted once this many seconds of signal follow it.
    static let peakSettleSeconds = 0.5
    /// Slowdown must be seen on this many consecutive new reps before the cue fires (noise guard).
    static let slowdownConfirmations = 2

    // MARK: State (per set)

    private(set) var fired: Set<String> = []
    private var slowdownStreak = 0
    private var lastSlowdownRepCount = 0
    private var rangeStreak = 0

    /// Reps the plan asks for; nil/0 disables target and push cues (timed holds, no plan).
    var plannedReps: Int?
    /// Per-exercise trust threshold (see DetectionTrust); defaults to the global value.
    var minConfidence = LiveSetCoach.minConfidence
    /// True when the watch tempo tap is on: rep speed is externally paced, velocity cues are skipped.
    var pacedByTempo = false

    init(plannedReps: Int? = nil, pacedByTempo: Bool = false) {
        self.plannedReps = plannedReps
        self.pacedByTempo = pacedByTempo
    }

    mutating func reset() {
        fired = []
        slowdownStreak = 0
        lastSlowdownRepCount = 0
        rangeStreak = 0
    }

    // MARK: Update

    /// - Parameters:
    ///   - repTimes: seconds from a fixed origin to each rep peak found so far in this set.
    ///   - windowSeconds: length of the signal analysed (to drop a peak that is not yet settled).
    ///   - confidence: detector confidence 0...1 for this analysis.
    ///   - repOffset: user's rep-count correction (same offset the watch shows), added to the plan comparison.
    /// - Returns: the cues newly fired by this update (usually empty).
    mutating func update(repTimes: [Double], windowSeconds: Double, confidence: Double, repOffset: Int = 0, amplitudes: [Double] = []) -> [Cue] {
        guard confidence >= minConfidence else { return [] }

        // Only settled peaks count.
        let peaks = repTimes.filter { windowSeconds - $0 >= Self.peakSettleSeconds }
        let reps = peaks.count
        guard reps >= Self.minRepsAnyCue else { return [] }
        let intervals = zip(peaks.dropFirst(), peaks).map { $0 - $1 }.filter { $0 > 0.3 }
        guard intervals.count >= 2 else { return [] }

        var cues: [Cue] = []

        // Slowdown proxy: duration of the last 2 reps vs the first 2 of THIS set.
        var lossPercent: Double?
        if !pacedByTempo, reps >= Self.minRepsForSlowdown, intervals.count >= 4 {
            let first = (intervals[0] + intervals[1]) / 2
            let last = (intervals[intervals.count - 1] + intervals[intervals.count - 2]) / 2
            if last > 0 { lossPercent = min(80, max(0, (1 - first / last) * 100)) }
        }

        // (a) approaching limit: slowdown seen on consecutive new reps.
        if let loss = lossPercent {
            if loss >= Self.approachingLossPercent {
                if reps != lastSlowdownRepCount { slowdownStreak += 1; lastSlowdownRepCount = reps }
            } else {
                slowdownStreak = 0
            }
            if slowdownStreak >= Self.slowdownConfirmations, !fired.contains("limit") {
                fired.insert("limit")
                cues.append(.approachingLimit)
            }
        }

        // (b)/(d) plan reached. Easy sets get the "push" variant instead of a plain target cue.
        if let plan = plannedReps, plan >= Self.minRepsAnyCue, reps + repOffset >= plan,
           !fired.contains("target") {
            fired.insert("target")
            if let loss = lossPercent, loss < Self.easyLossPercent, !fired.contains("limit") {
                fired.insert("push")
                cues.append(.pushMore)
            } else {
                cues.append(.targetReached)
            }
        }

        // (c) too fast: last two rep cycles both under the fast-rep heuristic.
        if reps >= Self.minRepsForTooFast, !fired.contains("fast"),
           intervals.suffix(2).allSatisfy({ $0 < Self.fastRepSeconds }) {
            fired.insert("fast")
            cues.append(.tooFast)
        }
        // (e) range of motion shrinking: amplitude of the last two settled reps vs the first two.
        let amps = Array(amplitudes.prefix(peaks.count)).map { abs($0) }
        if amps.count >= 4, !fired.contains("range") {
            let first = (amps[0] + amps[1]) / 2
            let last = (amps[amps.count - 1] + amps[amps.count - 2]) / 2
            if first > 0, last < first * Self.rangeDropShare {
                rangeStreak += 1
            } else {
                rangeStreak = 0
            }
            if rangeStreak >= 2 {
                fired.insert("range")
                cues.append(.rangeShrinking)
            }
        }

        // (f) tempo consistency: uneven warns once, steady praises once.
        if intervals.count >= 4 {
            let mean = intervals.reduce(0, +) / Double(intervals.count)
            let variance = intervals.reduce(0) { $0 + ($1 - mean) * ($1 - mean) } / Double(intervals.count)
            let cv = mean > 0 ? variance.squareRoot() / mean : 0
            if cv > Self.unevenCV, confidence >= 0.75, !pacedByTempo, !fired.contains("uneven") {
                fired.insert("uneven")
                cues.append(.uneven)
            } else if cv < Self.steadyCV, cues.isEmpty, !fired.contains("steady") {
                fired.insert("steady")
                cues.append(.steady)
            }
        }
        return cues
    }

    // MARK: Text (short, one line, suggestions only)

    static func text(for cue: Cue) -> String {
        switch cue {
        case .targetReached: return String(localized: "Target reps reached")
        case .approachingLimit: return String(localized: "About 1–2 reps left")
        case .tooFast: return String(localized: "Reps are quick · slow the lowering")
        case .pushMore: return String(localized: "Looks easy · one more rep?")
        case .rangeShrinking: return String(localized: "Range is shrinking · full reps")
        case .uneven: return String(localized: "Uneven tempo · keep it steady")
        case .steady: return String(localized: "Smooth, steady tempo")
        }
    }
}
