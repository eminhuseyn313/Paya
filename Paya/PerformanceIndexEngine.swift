import Foundation

// MARK: - Performance Index (PI)
//
// The foundation of the "Gym brain": one number per session that says how well
// you lifted relative to your own recent norm, so recovery/nutrition/pain
// patterns can be tested against performance instead of against raw weights.
//
// Per set:   RPE-adjusted Epley e1RM (see GymBrainMath.adjustedE1RM; Epley 1985,
//            RIR convention from Zourdos 2016; reps capped at 12).
// Per lift:  best e1RM of the session ... / best e1RM of the trailing 4 weeks.
//            Warm-ups: SetLog has no persisted warm-up flag, so sets lighter
//            than 60% of the lift's heaviest set that day (and sets explicitly
//            logged at RPE 1-5) are ignored. The 60% cut-off is a heuristic.
// Detrend:   each ratio is divided by the mean ratio of the previous 4 weeks, so
//            slow long-term progress cannot masquerade as a correlation with
//            whatever else also drifted (sleep, bodyweight, season).
// Session:   mean of the session's lift ratios, detrended the same way.
//            1.00 = a typical session for you; 0.94 = 6% below your recent norm.
// Gate:      needs >= 12 usable sessions spanning >= 4 weeks. Below that the
//            engine returns a "collecting data" state instead of numbers
//            (12 is a pragmatic floor for a rolling-norm statistic, (unverified)).

enum PerformanceIndexEngine {

    static let minSessions = 12
    static let windowDays = 28
    private static let minPriorForLift = 2
    private static let minPriorForSession = 3
    private static let warmupFraction = 0.6

    // MARK: Input (plain values so the maths is testable without SwiftData)

    struct SetInput {
        let weightKg: Double
        let reps: Int
        let rpe: Int
    }

    struct LiftInput {
        let name: String
        let sets: [SetInput]          // completed sets only
    }

    struct SessionInput {
        let id: UUID
        let date: Date
        let lifts: [LiftInput]
    }

    // MARK: Output

    struct SessionPI: Identifiable {
        let id: UUID
        let date: Date
        let pi: Double                // 1.0 = typical for you
        let liftCount: Int
        var percent: Double { (pi - 1) * 100 }
    }

    struct LiftPoint {
        let date: Date
        let pi: Double
    }

    enum State: Equatable {
        case collecting(have: Int, need: Int)
        case ready
    }

    struct Result {
        let state: State
        let sessions: [SessionPI]                 // chronological
        let lifts: [String: [LiftPoint]]          // per-lift detrended series
        let totalSessions: Int                    // completed sessions considered
        var n: Int { sessions.count }
        static let empty = Result(state: .collecting(have: 0, need: PerformanceIndexEngine.minSessions),
                                  sessions: [], lifts: [:], totalSessions: 0)
    }

    // MARK: Conversion from SwiftData models

    static func inputs(from sessions: [TrainingSession]) -> [SessionInput] {
        sessions.filter { $0.isCompleted && $0.sourceRaw == "app" }.map { s in
            // The same lift can appear twice in one session (e.g. re-added); merge.
            var byName: [String: [SetInput]] = [:]
            for log in s.exercises {
                let sets = log.sets.filter { $0.isCompleted }
                    .map { SetInput(weightKg: $0.weightKg, reps: $0.reps, rpe: $0.rpe) }
                byName[log.exerciseName, default: []] += sets
            }
            return SessionInput(id: s.id, date: s.date,
                                lifts: byName.map { LiftInput(name: $0.key, sets: $0.value) })
        }
    }

    // MARK: Core maths

    /// Best working-set e1RM for one lift in one session, nil for bodyweight-only
    /// or empty lifts.
    static func sessionE1RM(_ lift: LiftInput) -> Double? {
        let loaded = lift.sets.filter { $0.weightKg > 0 && $0.reps > 0 }
        guard let top = loaded.map(\.weightKg).max() else { return nil }
        let working = loaded.filter { $0.weightKg >= top * warmupFraction && !(1...5).contains($0.rpe) }
        return working.compactMap { GymBrainMath.adjustedE1RM(weightKg: $0.weightKg, reps: $0.reps, rpe: $0.rpe) }.max()
    }

    static func compute(sessions: [TrainingSession]) -> Result {
        compute(inputs: inputs(from: sessions))
    }

    static func compute(inputs: [SessionInput]) -> Result {
        let ordered = inputs.sorted { $0.date < $1.date }
        let span = Double(windowDays) * 86_400

        // 1. per-lift e1RM history, and ratio vs trailing-4-week best
        var history: [String: [(date: Date, e1rm: Double)]] = [:]
        var rawLift: [String: [(date: Date, value: Double)]] = [:]
        var rawSession: [(id: UUID, date: Date, value: Double, lifts: Int)] = []

        for s in ordered {
            var ratios: [Double] = []
            for lift in s.lifts {
                guard let e = sessionE1RM(lift) else { continue }
                let prior = (history[lift.name] ?? [])
                    .filter { s.date.timeIntervalSince($0.date) <= span && $0.date < s.date }
                if let best = prior.map(\.e1rm).max(), best > 0 {
                    let r = e / best
                    ratios.append(r)
                    rawLift[lift.name, default: []].append((s.date, r))
                }
                history[lift.name, default: []].append((s.date, e))
            }
            if let m = GymBrainMath.mean(ratios) {
                rawSession.append((s.id, s.date, m, ratios.count))
            }
        }

        // 2. detrend
        let detSessions = GymBrainMath.detrended(rawSession.map { (date: $0.date, value: $0.value) },
                                                 windowDays: windowDays, minPrior: minPriorForSession)
        var sessionPI: [SessionPI] = []
        for d in detSessions {
            if let raw = rawSession.first(where: { $0.date == d.date }) {
                sessionPI.append(SessionPI(id: raw.id, date: d.date, pi: d.value, liftCount: raw.lifts))
            }
        }
        var liftSeries: [String: [LiftPoint]] = [:]
        for (name, series) in rawLift {
            let d = GymBrainMath.detrended(series, windowDays: windowDays, minPrior: minPriorForLift)
            if !d.isEmpty { liftSeries[name] = d.map { LiftPoint(date: $0.date, pi: $0.value) } }
        }

        // 3. gate: enough sessions AND a 4-week span
        let spanOK: Bool = {
            guard let f = sessionPI.first?.date, let l = sessionPI.last?.date else { return false }
            return l.timeIntervalSince(f) >= span
        }()
        let state: State = (sessionPI.count >= minSessions && spanOK)
            ? .ready : .collecting(have: sessionPI.count, need: minSessions)
        return Result(state: state, sessions: sessionPI, lifts: liftSeries, totalSessions: ordered.count)
    }
}
