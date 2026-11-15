import Foundation

// MARK: - Rest Readiness Engine
//
// Pure, unit-testable logic: "is it a good moment to start the next set?"
//
// This is a SUGGESTION layer only — it never changes or ends the rest timer.
//
// Evidence & honesty notes
//  • Longer interset rest (~3 min vs ~1 min) improved strength and hypertrophy in
//    resistance-trained men: Schoenfeld et al. 2016, J Strength Cond Res
//    ("Longer interset rest periods enhance muscle strength and hypertrophy in
//    resistance-trained men"). Henselmans & Schoenfeld 2014, Sports Med, reviewed
//    interset rest and hypertrophy. That is why heavy/compound work never gets a
//    "go early" nudge below a floor, and only after a large share of the plan.
//  • Heart rate returning toward baseline reflects cardiovascular/autonomic
//    recovery. It is only WEAK evidence of muscular (phosphocreatine, neural)
//    readiness, so HR can only ever move the suggestion earlier by a limited
//    amount and never alone below the floor.
//  • Every numeric cut-off below is a HEURISTIC chosen for safety/calm UX, not a
//    published threshold. They are named constants so they can be tuned.

enum RestReadinessEngine {

    // MARK: Heuristic constants (not from a paper)

    /// Heavy/compound sets: never suggest starting before this many seconds.
    static let heavyFloorSeconds = 90
    /// Lighter/isolation sets: never suggest starting before this many seconds.
    static let lightFloorSeconds = 60
    /// Planned rests at or above this are treated as heavy/compound work
    /// (the app's compound defaults are 120-180 s, isolation 60-90 s).
    static let heavyPlannedThreshold = 120
    /// Share of the planned rest that must have elapsed before an HR-based early nudge.
    static let heavyEarlyFraction = 0.70
    static let lightEarlyFraction = 0.50
    /// HR counts as "back near pre-set" within max(8 bpm, 8 %) of the baseline.
    static let baselineToleranceBPM = 8
    static let baselineTolerancePct = 0.08
    /// Or when this share of the set-end rise above baseline has been recovered.
    static let recoveredFraction = 0.85
    /// HR still rising faster than this (bpm/min) blocks an early nudge.
    static let maxRisingSlope = 2.0
    /// RPE at or above this means the plan is kept (no early nudge).
    static let rpeKeepPlanned = 9
    /// "Overdue" starts after planned + max(90 s, half the plan).
    static let overdueMinGraceSeconds = 90
    static let overdueGraceFraction = 0.5

    // MARK: Types

    enum State: String { case keepResting, ready, overdue }
    enum Confidence: String { case low, medium, high }

    struct Input {
        var plannedSeconds: Int
        var elapsedSeconds: Int
        /// Typical HR before the set (baseline). nil if no HR data.
        var preSetBPM: Int? = nil
        /// Highest HR around the end of the set.
        var setEndPeakBPM: Int? = nil
        var currentBPM: Int? = nil
        /// Linear HR trend over the last ~45 s in bpm/min (negative = falling).
        var hrSlopeBpmPerMin: Double? = nil
        /// 1-10, if the user rated the last set.
        var lastSetRPE: Int? = nil
        /// Optional wrist motion: true = still, false = moving. nil = unknown.
        var wristStill: Bool? = nil
        /// From the exercise definition (compound = heavy). nil = infer from planned rest length.
        var exerciseIsHeavy: Bool? = nil
    }

    struct Advice: Equatable {
        var state: State
        /// One plain-English line, ready to show.
        var reason: String
        var confidence: Confidence
        /// Seconds below which no early nudge is ever given.
        var floorSeconds: Int
        /// True when the "ready" came from HR before the planned time was up.
        var isEarly: Bool
    }

    // MARK: Helpers

    /// Heuristic: compound lifts are "heavy" for rest purposes, isolation lifts are not.
    /// (Every rep range in the program is 8+ reps, so rep range does not separate them.)
    static func isHeavy(exercise: ExerciseDefinition) -> Bool { exercise.type == .compound }

    /// The exercise definition wins when the caller knows it; otherwise fall back to the planned rest length.
    static func isHeavy(plannedSeconds: Int, exerciseIsHeavy: Bool? = nil) -> Bool {
        exerciseIsHeavy ?? (plannedSeconds >= heavyPlannedThreshold)
    }

    static func floorSeconds(plannedSeconds: Int, exerciseIsHeavy: Bool? = nil) -> Int {
        min(plannedSeconds, isHeavy(plannedSeconds: plannedSeconds, exerciseIsHeavy: exerciseIsHeavy) ? heavyFloorSeconds : lightFloorSeconds)
    }

    static func overdueAfterSeconds(plannedSeconds: Int) -> Int {
        plannedSeconds + max(overdueMinGraceSeconds, Int(Double(plannedSeconds) * overdueGraceFraction))
    }

    /// Least-squares slope in bpm per minute. Needs >= 4 samples spanning >= 15 s.
    static func slopeBpmPerMin(_ samples: [(t: TimeInterval, bpm: Int)]) -> Double? {
        guard samples.count >= 4,
              let first = samples.first, let last = samples.last,
              last.t - first.t >= 15 else { return nil }
        let n = Double(samples.count)
        let mt = samples.map(\.t).reduce(0, +) / n
        let mb = samples.map { Double($0.bpm) }.reduce(0, +) / n
        var num = 0.0, den = 0.0
        for s in samples {
            num += (s.t - mt) * (Double(s.bpm) - mb)
            den += (s.t - mt) * (s.t - mt)
        }
        guard den > 0 else { return nil }
        return (num / den) * 60
    }

    // MARK: Evaluate

    static func evaluate(_ i: Input) -> Advice {
        let planned = max(1, i.plannedSeconds)
        let floor = floorSeconds(plannedSeconds: planned, exerciseIsHeavy: i.exerciseIsHeavy)
        let heavy = isHeavy(plannedSeconds: planned, exerciseIsHeavy: i.exerciseIsHeavy)
        let overdueAt = overdueAfterSeconds(plannedSeconds: planned)
        let hasHR = i.currentBPM != nil

        // 1) Overdue: well past the plan. Purely time-based, so confidence is high.
        if i.elapsedSeconds >= overdueAt {
            let extra = i.elapsedSeconds - planned
            let hrStillHigh: Bool = {
                guard let cur = i.currentBPM, let pre = i.preSetBPM else { return false }
                return cur > pre + max(baselineToleranceBPM, Int(Double(pre) * baselineTolerancePct)) + 10
            }()
            if hrStillHigh {
                return Advice(state: .overdue,
                              reason: Tr.f("%@ past your planned rest, though your heart rate is still elevated. Start when you feel ready.", mmss(extra)),
                              confidence: .medium, floorSeconds: floor, isEarly: false)
            }
            return Advice(state: .overdue,
                          reason: Tr.f("%@ past your planned rest. Long gaps cool you down and stretch the session.", mmss(extra)),
                          confidence: .high, floorSeconds: floor, isEarly: false)
        }

        // 2) Planned rest finished.
        if i.elapsedSeconds >= planned {
            return Advice(state: .ready,
                          reason: Tr.t("Planned rest complete."),
                          confidence: .high, floorSeconds: floor, isEarly: false)
        }

        // 3) Before the plan: only an HR-supported early nudge, and only above the floor.
        let fraction = heavy ? heavyEarlyFraction : lightEarlyFraction
        let earliest = max(floor, Int(Double(planned) * fraction))
        guard i.elapsedSeconds >= earliest else {
            return keep(i, floor: floor, hasHR: hasHR)
        }
        if let rpe = i.lastSetRPE, rpe >= rpeKeepPlanned { return keep(i, floor: floor, hasHR: hasHR) }
        if i.wristStill == false { return keep(i, floor: floor, hasHR: hasHR) }
        guard let cur = i.currentBPM, let pre = i.preSetBPM else {
            return keep(i, floor: floor, hasHR: hasHR)
        }
        if let slope = i.hrSlopeBpmPerMin, slope > maxRisingSlope {
            return keep(i, floor: floor, hasHR: hasHR)
        }

        let tol = max(baselineToleranceBPM, Int(Double(pre) * baselineTolerancePct))
        let nearBaseline = cur <= pre + tol
        var fractionRecovered = false
        if let peak = i.setEndPeakBPM, peak - pre >= 15 {
            fractionRecovered = Double(peak - cur) / Double(peak - pre) >= recoveredFraction
        }
        guard nearBaseline || fractionRecovered else { return keep(i, floor: floor, hasHR: hasHR) }

        // Confidence: baseline + peak + slope all present = high, otherwise medium.
        let conf: Confidence = (i.setEndPeakBPM != nil && i.hrSlopeBpmPerMin != nil && i.wristStill == true) ? .high : .medium
        let reason = nearBaseline
            ? Tr.t("Heart rate is back near your pre-set level.")
            : Tr.t("Heart rate has recovered most of the way from the set.")
        return Advice(state: .ready, reason: reason, confidence: conf, floorSeconds: floor, isEarly: true)
    }

    private static func keep(_ i: Input, floor: Int, hasHR: Bool) -> Advice {
        let reason: String
        if !hasHR {
            reason = Tr.t("Following your planned rest.")
        } else if i.elapsedSeconds < floor {
            reason = Tr.t("Minimum rest for this lift is not over yet.")
        } else if let rpe = i.lastSetRPE, rpe >= rpeKeepPlanned {
            reason = Tr.t("That set was very hard, so the full planned rest is kept.")
        } else {
            reason = Tr.t("Still recovering. Keep to your planned rest.")
        }
        return Advice(state: .keepResting, reason: reason,
                      confidence: hasHR && i.preSetBPM != nil ? .medium : .low,
                      floorSeconds: floor, isEarly: false)
    }

    private static func mmss(_ s: Int) -> String {
        let s = max(0, s)
        return s >= 60 ? "\(s / 60)m \(s % 60)s" : "\(s)s"
    }
}
