import Foundation

// MARK: - Set Effort Check
//
// Per completed set, combines what a wrist can honestly say about a set:
//   1. Rep-count agreement  (watch-detected reps vs reps you logged)
//   2. Rhythm / tempo       (time between detected rep peaks)
//   3. Rhythm slowdown      (proxy for how close to failure the set was)
//   4. Movement-size drop   (proxy for shrinking range of motion)
//   5. Heart-rate response  (weak supporting evidence only)
// Pure value in, value out: no SwiftUI, no SwiftData, no HealthKit, no writes.
//
// WHAT THIS IS NOT: it does NOT check exercise form or technique. A wrist
// accelerometer cannot see joint angles, bar path or spinal position. It reads
// rhythm, a rough range-of-motion proxy and effort. Results are suggestions;
// logged data is never edited.
//
// Grounding (cited only where the finding is established; everything else is
// labelled HEURISTIC = this app's own choice, not a published cut-off):
//  - Velocity loss tracks proximity to failure and fatigue within a set:
//    Sanchez-Medina L, Gonzalez-Badillo JJ (2011) "Velocity loss as an indicator
//    of neuromuscular fatigue during resistance training", Med Sci Sports Exerc
//    43(9):1725-1734.
//  - Training with different velocity-loss limits (20 % vs 40 %) changes how
//    close to failure sets end and the adaptations: Pareja-Blanco F et al.
//    (2017) Scand J Med Sci Sports 27(7):724-735.
//  - RIR-based RPE scale (RPE 10 = no reps left, RPE 8 = 2 in reserve):
//    Zourdos MC et al. (2016) J Strength Cond Res 30(1):267-275.
//  - Repetition duration between ~0.5 and 8 s gives similar hypertrophy; much
//    slower (>10 s) is worse: Schoenfeld BJ, Ogborn D, Krieger JW (2015)
//    Sports Med 45(4):577-585. So the "fast reps" flag below is about control
//    and momentum (a technique heuristic), NOT a hypertrophy cut-off.
//
// HONEST LIMITS
//  - Those velocity-loss studies measured BAR velocity with a linear encoder.
//    Here velocity is approximated by rep duration (range of motion roughly
//    constant => slower rep = lower mean velocity). That is a much noisier proxy.
//  - The velocity-loss -> reps-in-reserve bands below are HEURISTIC. Published
//    relationships are exercise- and person-specific.
//  - Self-paced tempo (metronome, deliberate slow lowering) removes the signal,
//    so the estimate is skipped when the watch tempo tap was on.
//  - Wrist optical HR lags fast changes, so on sets under ~40 s it is not used
//    as evidence at all. Session-level time-in-zone is the stronger HR signal.
//  - Sets with fewer than 5 detected reps are not scored for effort.

enum SetEffortCheck {

    // MARK: Inputs

    /// What the watch sends per set (all optional; older watch builds send none).
    struct Signals: Equatable {
        var detectedReps: Int?
        /// Seconds from set start to each detected rep's peak.
        var repTimes: [Double] = []
        /// Movement amplitude at each detected peak (arbitrary units, comparable within a set).
        var repAmplitudes: [Double] = []
        var setSeconds: Double?
        var hrStart: Int?
        var hrPeak: Int?
        var hrEnd: Int?
        /// True when the watch tempo tap was on, so rhythm was externally paced.
        var pacedByTempo = false
        /// Watch-side detection confidence 0...1 (nil from older watch builds).
        var detectionConfidence: Double?
        /// Distance of this set's motion from the user's own confirmed examples (0 same ... 1 different).
        var motionDistance: Double?

        init() {}

        init(message: [String: Any]) {
            detectedReps = message["detectedReps"] as? Int
            repTimes = (message["repTimes"] as? [Double]) ?? []
            repAmplitudes = (message["repAmps"] as? [Double]) ?? []
            setSeconds = message["setSeconds"] as? Double
            hrStart = message["hrStart"] as? Int
            hrPeak = message["hrPeak"] as? Int
            hrEnd = message["hrEnd"] as? Int
            pacedByTempo = (message["tempoPaced"] as? Bool) ?? false
            detectionConfidence = message["detConf"] as? Double
            motionDistance = message["motionDistance"] as? Double
        }

        /// True if the watch sent anything beyond what older builds sent.
        var hasRepData: Bool { repTimes.count >= 2 }
    }

    struct Input {
        var signals: Signals
        var loggedReps: Int
        var rpe: Int            // 0 = not rated
        var maxHR: Int
        var isWarmup = false
    }

    // MARK: Outputs

    enum Kind: Equatable {
        case solid, easy, easierThanRated, harderThanRated, fastReps, slowReps, countMismatch, unusualMotion
    }

    enum Confidence: String { case low, medium, high }

    enum Tone { case good, info, caution }

    struct Result: Equatable {
        let kind: Kind
        let chip: String
        let tone: Tone
        let details: [String]
        /// 0...4, where 4 means "4 or more reps left". nil when not estimable.
        let estimatedRIR: Int?
        let velocityLossPercent: Double?
        let medianRepSeconds: Double?
        /// nil = HR not usable as evidence for this set.
        let hrSupportsEffort: Bool?
        /// 0...1, HEURISTIC blend (see `confidence(...)`).
        var confidenceScore: Double = 0
        var confidence: Confidence { SetEffortCheck.level(confidenceScore) }
        /// Short next-set suggestion, only set when confidence is high.
        var nudge: String?
    }

    // MARK: Heuristic thresholds (this app's own choices; see header)

    static let minRepsForEffort = 5                // HEURISTIC: need >= 4 intervals to compare first vs last
    static let countMismatchAbs = 2                // HEURISTIC
    static let countMismatchFraction = 0.25        // HEURISTIC
    static let fastRepSeconds = 2.0                // HEURISTIC: full rep cycle shorter than this ~ momentum
    static let slowRepSeconds = 6.0                // HEURISTIC
    static let unevenCV = 0.35                     // HEURISTIC: coefficient of variation of rep durations
    static let amplitudeDropFlag = 0.25            // HEURISTIC
    static let hrMinSetSeconds = 40.0              // HEURISTIC: wrist HR lag
    static let hrMinRiseFraction = 0.04            // HEURISTIC: of (maxHR - startHR)
    static let unusualMotionDistance = 0.45        // HEURISTIC: half the L1 gap between axis-energy mixes
    static let highConfidence = 0.7                // HEURISTIC
    static let mediumConfidence = 0.5              // HEURISTIC

    static func level(_ score: Double) -> Confidence {
        score >= highConfidence ? .high : (score >= mediumConfidence ? .medium : .low)
    }

    /// HEURISTIC blend: 40 % watch detection confidence, 20 % rep-count agreement,
    /// 20 % number of reps (5 reps = little, 10+ = full), 20 % rhythm regularity.
    /// Older watch builds without a detection score count as 0.5.
    static func confidence(signals s: Signals, loggedReps: Int, intervals: [Double]) -> Double {
        let det = s.detectionConfidence ?? 0.5
        let agree: Double = {
            guard let d = s.detectedReps else { return 0.5 }
            return abs(d - loggedReps) <= 1 ? 1 : 0.5
        }()
        let n = Double(s.repTimes.count)
        let count = min(1, max(0, (n - 4) / 6))
        var regular = 0.5
        if intervals.count >= 3 {
            let mean = intervals.reduce(0, +) / Double(intervals.count)
            let variance = intervals.reduce(0) { $0 + ($1 - mean) * ($1 - mean) } / Double(intervals.count)
            if mean > 0 { regular = max(0, 1 - (variance.squareRoot() / mean) / 0.5) }
        }
        let blend = min(1, max(0, 0.4 * det + 0.2 * agree + 0.2 * count + 0.2 * regular))
        return det < 0.3 ? min(blend, 0.45) : blend      // a poor detection can't be rescued by other terms
    }

    // MARK: Entry point

    static func evaluate(_ input: Input) -> Result? {
        guard !input.isWarmup, input.loggedReps > 0 else { return nil }
        let s = input.signals
        var details: [String] = []

        // 1. Rep-count agreement ------------------------------------------------
        if let detected = s.detectedReps, (s.detectionConfidence ?? 0) >= 0.7 {
            let diff = abs(detected - input.loggedReps)
            if diff >= countMismatchAbs, Double(diff) >= countMismatchFraction * Double(input.loggedReps) {
                details.append(Tr.f("Your watch counted about %lld reps and you logged %lld. Check your count; nothing was changed.",
                                    detected, input.loggedReps))
                return Result(kind: .countMismatch, chip: Tr.t("Count mismatch"), tone: .caution,
                              details: details, estimatedRIR: nil, velocityLossPercent: nil,
                              medianRepSeconds: nil, hrSupportsEffort: nil,
                              confidenceScore: s.detectionConfidence ?? 0)
            }
        }

        // 2. Tempo ---------------------------------------------------------------
        let times = s.repTimes
        let intervals = zip(times.dropFirst(), times).map { $0 - $1 }.filter { $0 > 0.3 }
        let median = intervals.isEmpty ? nil : medianOf(intervals)
        var tempoKind: Kind?
        if let m = median, intervals.count >= 3 {
            if m < fastRepSeconds {
                tempoKind = .fastReps
                details.append(Tr.f("Reps averaged about %.1f s each. Quick reps can hide momentum; slowing the lowering keeps the muscle working.", m))
            } else if m > slowRepSeconds {
                tempoKind = .slowReps
                details.append(Tr.f("Reps averaged about %.1f s each, which is very slow. That is fine for control but limits how much weight you can use.", m))
            }
            if intervals.count >= 4 {
                let mean = intervals.reduce(0, +) / Double(intervals.count)
                let variance = intervals.reduce(0) { $0 + ($1 - mean) * ($1 - mean) } / Double(intervals.count)
                if mean > 0, variance.squareRoot() / mean > unevenCV {
                    details.append(Tr.t("Your rhythm was uneven from rep to rep."))
                }
            }
        }

        // 3. Velocity-loss proxy -> reps in reserve --------------------------------
        var velocityLoss: Double?
        var estRIR: Int?
        if s.pacedByTempo {
            details.append(Tr.t("The watch tempo tap was on, so rep speed was set by the tap and can't show how close to failure you were."))
        } else if times.count >= minRepsForEffort, intervals.count >= 4 {
            let first = (intervals[0] + intervals[1]) / 2
            let last = (intervals[intervals.count - 1] + intervals[intervals.count - 2]) / 2
            if last > 0 {
                // Mean velocity ~ 1 / duration when range of motion is constant.
                let loss = min(0.8, max(0, 1 - first / last))
                velocityLoss = loss * 100
                estRIR = rir(forVelocityLoss: loss * 100)
            }
        }

        // 4. Movement-size (range-of-motion proxy) -----------------------------------
        let amps = s.repAmplitudes
        if amps.count >= minRepsForEffort {
            let early = (amps[0] + amps[1]) / 2
            let late = (amps[amps.count - 1] + amps[amps.count - 2]) / 2
            if early > 0, 1 - late / early >= amplitudeDropFlag {
                details.append(Tr.f("Movement size dropped about %lld%% by the last reps. If the range shortened, that is worth a look.",
                                    Int(((1 - late / early) * 100).rounded())))
            }
        }

        // 5. Heart rate (weak, supporting) ------------------------------------------
        let hr = heartRateNote(s, maxHR: input.maxHR)
        if let note = hr.note { details.append(note) }

        // Compare with the user's own RPE (Zourdos 2016: RIR = 10 - RPE) ---------------
        var effortKind: Kind?
        if let est = estRIR {
            let loggedRIR: Int? = input.rpe > 0 ? max(0, min(4, 10 - input.rpe)) : nil
            if let lr = loggedRIR, est == 4, lr <= 2 {
                effortKind = .easierThanRated
                details.append(Tr.f("You rated this RPE %lld, but the last reps were nearly as quick as the first. It may have had more in reserve than you felt.", input.rpe))
            } else if let lr = loggedRIR, lr >= 3, est <= lr - 3 {
                effortKind = .harderThanRated
                details.append(Tr.f("You rated this RPE %lld, but your reps slowed a lot by the end. It may have been closer to failure than you felt.", input.rpe))
            } else if est >= 4 {
                effortKind = .easy
                details.append(Tr.t("Your last reps were about as quick as your first, so you likely had 4 or more reps left."))
            } else {
                effortKind = .solid
                details.append(Tr.f("Rep speed fell about %lld%% across the set, which fits roughly %lld rep(s) in reserve.",
                                    Int((velocityLoss ?? 0).rounded()), est))
            }
        }

        // Confidence: low-confidence reads are not shown at all rather than shown weakly.
        let score = confidence(signals: s, loggedReps: input.loggedReps, intervals: intervals)
        let level = Self.level(score)

        // Personal-reference motion check (soft): differs from YOUR usual pattern for this exercise.
        let unusual = (s.motionDistance ?? 0) >= unusualMotionDistance
        if unusual {
            details.append(Tr.t("This motion looks different from how you usually do this exercise on the watch. If you picked the wrong exercise, switch it. This is a comparison with your own past sets, not a form check."))
        }

        // Chip priority: rhythm flags > effort read > unusual motion.
        let kind: Kind
        if level == .low { return nil }
        if let t = tempoKind { kind = t }
        else if let e = effortKind { kind = e }
        else if unusual { kind = .unusualMotion }
        else { return nil }

        let (chip, tone) = presentation(kind)
        var nudge: String?
        if level == .high {
            switch kind {
            case .easy, .easierThanRated:
                nudge = Tr.t("Next set: consider adding a little weight or reps.")
            case .solid where (estRIR ?? 4) <= 1:
                nudge = Tr.t("This set was close to your limit. More sets at this weight may add little; consider stopping here.")
            default: break
            }
        }
        var r = Result(kind: kind, chip: chip, tone: tone, details: details, estimatedRIR: estRIR,
                       velocityLossPercent: velocityLoss, medianRepSeconds: median,
                       hrSupportsEffort: hr.supports)
        r.confidenceScore = score
        r.nudge = nudge
        return r
    }

    // MARK: Pieces

    /// HEURISTIC bands (not published cut-offs) mapping approximate velocity loss to reps in reserve.
    /// Direction is supported by Sanchez-Medina & Gonzalez-Badillo 2011 and Pareja-Blanco 2017
    /// (more velocity loss = closer to failure); the exact bands are this app's own.
    static func rir(forVelocityLoss percent: Double) -> Int {
        switch percent {
        case ..<10: return 4
        case ..<20: return 3
        case ..<30: return 2
        case ..<40: return 1
        default: return 0
        }
    }

    static func presentation(_ kind: Kind) -> (String, Tone) {
        switch kind {
        case .solid: return (Tr.t("Solid effort"), .good)
        case .easy: return (Tr.t("Looks easy — you could add weight"), .info)
        case .easierThanRated: return (Tr.t("Looked easier than rated"), .info)
        case .harderThanRated: return (Tr.t("Looked harder than rated"), .info)
        case .fastReps: return (Tr.t("Fast reps — slow the lowering"), .caution)
        case .slowReps: return (Tr.t("Very slow reps"), .info)
        case .countMismatch: return (Tr.t("Count mismatch"), .caution)
        case .unusualMotion: return (Tr.t("Unusual motion for this exercise"), .info)
        }
    }

    private static func heartRateNote(_ s: Signals, maxHR: Int) -> (note: String?, supports: Bool?) {
        guard let start = s.hrStart, let peak = s.hrPeak, start > 0, peak > 0 else { return (nil, nil) }
        guard let secs = s.setSeconds, secs >= hrMinSetSeconds else {
            return (Tr.t("This set was short, and wrist heart rate lags behind quick changes, so it isn't used as evidence here."), nil)
        }
        let rise = peak - start
        let reserve = Double(max(1, maxHR - start))
        let supports = Double(rise) >= max(5, hrMinRiseFraction * reserve)
        let text = supports
            ? Tr.f("Heart rate rose %lld bpm during the set, which fits real effort (weak evidence from a wrist sensor).", rise)
            : Tr.f("Heart rate rose only %lld bpm during the set (weak evidence from a wrist sensor).", max(0, rise))
        return (text, supports)
    }

    private static func medianOf(_ v: [Double]) -> Double {
        let s = v.sorted()
        return s.count % 2 == 1 ? s[s.count / 2] : (s[s.count / 2 - 1] + s[s.count / 2]) / 2
    }

    // MARK: Session aggregate

    /// One line for the post-session verdict, e.g.
    /// "Effort quality: 5 of 7 checked sets looked solid. Easy-looking: 1 · Fast reps: 1".
    static func summaryLine(_ results: [Result]) -> String? {
        summaryLine(kinds: results.map { "\($0.kind)" })
    }

    /// Same line from saved kind names (see SetEffortHistory), used when reopening a past session.
    static func summaryLine(kinds: [String]) -> String? {
        guard kinds.count >= 2 else { return nil }
        let n = kinds.count
        func count(_ k: Kind) -> Int { kinds.filter { $0 == "\(k)" }.count }
        var parts: [String] = []
        let easy = count(.easy) + count(.easierThanRated)
        if easy > 0 { parts.append(Tr.f("Easy-looking: %lld", easy)) }
        if count(.fastReps) > 0 { parts.append(Tr.f("Fast reps: %lld", count(.fastReps))) }
        if count(.slowReps) > 0 { parts.append(Tr.f("Very slow reps: %lld", count(.slowReps))) }
        if count(.harderThanRated) > 0 { parts.append(Tr.f("Harder than rated: %lld", count(.harderThanRated))) }
        if count(.countMismatch) > 0 { parts.append(Tr.f("Count mismatch: %lld", count(.countMismatch))) }
        var line = Tr.f("Effort quality: %lld of %lld checked sets looked solid.", count(.solid), n)
        if !parts.isEmpty { line += " " + parts.joined(separator: " · ") }
        return line
    }

    static var howItIsMeasured: String {
        Tr.t("Set Effort Check reads your Apple Watch's wrist motion and heart rate. It checks rep count, rhythm, a rough range-of-motion proxy and effort. It does NOT check exercise form or technique; a wrist cannot see that. Rep speed is estimated from how long each rep takes, not from a bar-speed sensor, so how close to failure a set was is only a rough estimate. Heart rate on a wrist lags, so for sets under about 40 seconds it is ignored. Sets with fewer than 5 reps are not scored. These are suggestions only; your logged data is never changed.")
    }
}

// MARK: - Settings gate

enum SetEffortSettings {
    static let key = "paya_set_effort_check_enabled"

    /// On by default only if watch data already exists; otherwise off until the user turns it on.
    static var isEnabled: Bool {
        get {
            if let v = UserDefaults.standard.object(forKey: key) as? Bool { return v }
            return !WatchTelemetryStore.all().isEmpty
        }
        set { UserDefaults.standard.set(newValue, forKey: key) }
    }
}

/// Live cues during a set, from the watch's motion sensor (default ON; can be switched off). Logic lives on the watch in
/// LiveSetCoach.swift; thresholds there mirror the heuristics in this file.
enum LiveSetCueSettings {
    static let key = "paya_live_set_cues"
    static var isEnabled: Bool {
        get { UserDefaults.standard.object(forKey: key) as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: key) }
    }
}
