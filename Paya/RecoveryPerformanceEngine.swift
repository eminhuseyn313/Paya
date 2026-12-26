import Foundation
import SwiftData

// MARK: - Recovery state -> performance calibration
//
// Question answered: "Which of my recovery signals actually predicts how well I
// lift?" - tested on the user's own history, not on population averages.
//
// For every session with a Performance Index (PerformanceIndexEngine), the
// recovery context of that session day is read: overnight HRV and resting HR
// relative to the personal 28-day baseline, last night's sleep, a 5-night sleep
// debt, and the morning check-in (soreness, energy).
//
// Statistics (kept deliberately strict; small personal datasets produce a lot of
// false patterns):
//  - Spearman rank correlation between each context and PI, with a t-approximated
//    p-value; Benjamini-Hochberg FDR (q <= 0.10) across the six-context shortlist
//    (Benjamini & Hochberg 1995).
//  - Minimum effect: |rho| >= 0.4 OR |Cohen d| >= 0.5 for a median split (Cohen 1988
//    "medium" benchmark).
//  - n >= 10 per arm of the median split (so >= 20 paired sessions).
//  - Replication: the same direction (and |rho| >= 0.25) must appear in BOTH the
//    older and the newer half of the sessions (two non-overlapping windows). The
//    0.25 floor is a heuristic for n ~ 10 halves, (unverified).
//  - Nothing is surfaced unless it passes all four gates. Tested-but-null contexts
//    are reported as "no effect found for you" so users do not chase noise.
//
// Priors used to choose the shortlist (not to set thresholds):
//  - Knowles OJ et al. 2018, J Sci Med Sport: sleep restriction impairs strength
//    / performance in resistance trained people (effect varies a lot between
//    individuals, which is why this is calibrated per person).
//  - HRV-guided training literature (Plews 2013; Kiviniemi 2007) - HRV relative to
//    the personal baseline, not absolute values (citation details unverified).
//  - Sleep need of 8 h (mid-point of the 7-9 h National Sleep Foundation adult
//    range, also used by ReadinessEngine) for the sleep-debt calculation.
//
// The suggested ReadinessEngine re-weighting is DISPLAY ONLY. The readiness score
// itself is never changed by this file.

enum RecoveryPerformanceEngine {

    // Gates
    static let minPerArm = 10
    static let fdrQ = 0.10
    static let minRho = 0.4
    static let minCohenD = 0.5
    static let minHalfRho = 0.25
    static let sleepNeedHours = 8.0
    static let sleepDebtNights = 5
    static let baselineDays = 28
    static let sleepProbeHours = 6.5

    // MARK: Types

    enum Context: String, CaseIterable, Identifiable {
        case hrv, restingHR, sleep, sleepDebt, soreness, energy
        var id: String { rawValue }

        var label: String {
            switch self {
            case .hrv: return Tr.t("HRV vs your baseline")
            case .restingHR: return Tr.t("Resting HR vs your baseline")
            case .sleep: return Tr.t("Last night's sleep")
            case .sleepDebt: return Tr.t("Sleep debt (5 nights)")
            case .soreness: return Tr.t("Morning soreness")
            case .energy: return Tr.t("Morning energy")
            }
        }

        /// Which ReadinessEngine component this signal feeds.
        var readinessComponent: String {
            switch self {
            case .hrv: return "HRV"
            case .restingHR: return "Resting HR"
            case .sleep, .sleepDebt: return "Sleep"
            case .soreness, .energy: return "Check-in"
            }
        }

        /// True when a HIGHER value is the "worse recovery" side.
        var higherIsWorse: Bool {
            switch self {
            case .restingHR, .sleepDebt, .soreness: return true
            default: return false
            }
        }
    }

    /// One calendar day of recovery inputs (all optional).
    struct DayContext {
        var hrv: Double?
        var restingHR: Double?
        var sleepHours: Double?
        var soreness: Double?
        var energy: Double?
    }

    struct Finding: Identifiable {
        var id: String { context.rawValue }
        let context: Context
        let n: Int
        let rho: Double
        let p: Double
        var q: Double
        let cohenD: Double?
        let splitValue: Double
        let weakArmIsLow: Bool            // the side of the split with the lower PI
        let weakArmN: Int
        let otherArmN: Int
        let piDifferencePct: Double       // weak arm mean PI minus other arm mean PI, in % points
        let halvesAgree: Bool
        let passedStrength: Bool          // FDR + effect-size + arm size
        var surfaced: Bool { passedStrength && halvesAgree }
        let message: String
        let confidence: String
    }

    struct WeightSuggestion: Identifiable {
        var id: String { component }
        let component: String
        let currentPct: Int
        let suggestedPct: Int
        let reason: String
    }

    enum State: Equatable {
        case collecting(have: Int, need: Int)     // PI not ready yet
        case needsMoreRecoveryData(have: Int)     // PI ready, but < 20 sessions with recovery data
        case ready
    }

    struct Result {
        let state: State
        let n: Int
        let surfaced: [Finding]
        let noEffect: [Finding]                   // tested, no reliable link
        let sleepProbeNote: String?
        let weightSuggestions: [WeightSuggestion]
        let todayNote: String?
        static let empty = Result(state: .collecting(have: 0, need: PerformanceIndexEngine.minSessions),
                                  n: 0, surfaced: [], noEffect: [], sleepProbeNote: nil,
                                  weightSuggestions: [], todayNote: nil)
    }

    // ReadinessEngine's documented relative weights (HRV 40 / RHR 25 / sleep 25 /
    // load 10 / variety 10 / check-in 15). Duplicated here because they are private literals
    // there; if they change, update this table (display only).
    private static let readinessWeights: [(component: String, weight: Double)] = [
        ("HRV", 0.40), ("Resting HR", 0.25), ("Sleep", 0.25), ("Training load", 0.10), ("Training variety", 0.10), ("Check-in", 0.15)
    ]

    // MARK: Pair building (pure)

    struct Pair {
        let date: Date
        let x: Double
        let pi: Double         // percent vs typical
    }

    /// Context value for one session day, or nil when the inputs are missing.
    static func contextValue(_ c: Context, on day: Date, days: [Date: DayContext]) -> Double? {
        let cal = Calendar.current
        let d0 = cal.startOfDay(for: day)
        guard let today = days[d0] else { return nil }

        func baseline(_ pick: (DayContext) -> Double?) -> Double? {
            var vals: [Double] = []
            for k in 1...baselineDays {
                if let d = cal.date(byAdding: .day, value: -k, to: d0), let v = days[d].flatMap(pick) { vals.append(v) }
            }
            return vals.count >= 7 ? GymBrainMath.mean(vals) : nil
        }

        switch c {
        case .hrv:
            guard let v = today.hrv, let b = baseline({ $0.hrv }), b > 0 else { return nil }
            return v / b * 100
        case .restingHR:
            guard let v = today.restingHR, let b = baseline({ $0.restingHR }), b > 0 else { return nil }
            return v / b * 100
        case .sleep:
            return today.sleepHours
        case .sleepDebt:
            var nights: [Double] = []
            for k in 0..<sleepDebtNights {
                if let d = cal.date(byAdding: .day, value: -k, to: d0), let h = days[d]?.sleepHours { nights.append(h) }
            }
            guard nights.count >= sleepDebtNights - 1 else { return nil }
            return nights.reduce(0) { $0 + max(0, sleepNeedHours - $1) }
        case .soreness:
            return today.soreness
        case .energy:
            return today.energy
        }
    }

    static func pairs(for c: Context, pi: [PerformanceIndexEngine.SessionPI], days: [Date: DayContext]) -> [Pair] {
        let cal = Calendar.current
        // Several sessions on one day share one recovery state; average their PI.
        var byDay: [Date: [Double]] = [:]
        for s in pi { byDay[cal.startOfDay(for: s.date), default: []].append(s.percent) }
        return byDay.keys.sorted().compactMap { day in
            guard let x = contextValue(c, on: day, days: days),
                  let y = GymBrainMath.mean(byDay[day] ?? []) else { return nil }
            return Pair(date: day, x: x, pi: y)
        }
    }

    // MARK: Per-context test (pure)

    private struct RawTest {
        let context: Context
        let pairs: [Pair]
        let rho: Double
        let p: Double
        let d: Double?
        let split: Double
        let lowIsWeak: Bool
        let lowN: Int
        let highN: Int
        let diffPct: Double
        let armsOK: Bool
        let halvesAgree: Bool
    }

    private static func test(_ c: Context, pairs: [Pair]) -> RawTest? {
        guard pairs.count >= minPerArm * 2 else { return nil }
        let xs = pairs.map(\.x), ys = pairs.map(\.pi)
        guard let rho = GymBrainMath.spearman(xs, ys), let med = GymBrainMath.median(xs) else { return nil }
        let p = GymBrainMath.spearmanP(rho: rho, n: pairs.count)

        // Median split; with discrete scales (energy 1-3) try both tie conventions.
        var lowIdx = pairs.indices.filter { xs[$0] < med }
        var highIdx = pairs.indices.filter { xs[$0] >= med }
        if min(lowIdx.count, highIdx.count) < minPerArm {
            lowIdx = pairs.indices.filter { xs[$0] <= med }
            highIdx = pairs.indices.filter { xs[$0] > med }
        }
        let armsOK = min(lowIdx.count, highIdx.count) >= minPerArm
        let low = lowIdx.map { ys[$0] }, high = highIdx.map { ys[$0] }
        let d = GymBrainMath.cohenD(low, high)          // positive = high arm has higher PI
        let lowMean = GymBrainMath.mean(low) ?? 0, highMean = GymBrainMath.mean(high) ?? 0
        let lowIsWeak = lowMean < highMean
        let diff = lowIsWeak ? lowMean - highMean : highMean - lowMean

        // Replication across two non-overlapping windows (older half / newer half).
        let half = pairs.count / 2
        func rhoOf(_ slice: ArraySlice<Pair>) -> Double? {
            guard slice.count >= minPerArm else { return nil }
            return GymBrainMath.spearman(slice.map(\.x), slice.map(\.pi))
        }
        let r1 = rhoOf(pairs[..<half]), r2 = rhoOf(pairs[half...])
        let agree: Bool = {
            guard let a = r1, let b = r2 else { return false }
            return a.sign == rho.sign && b.sign == rho.sign && abs(a) >= minHalfRho && abs(b) >= minHalfRho
        }()

        return RawTest(context: c, pairs: pairs, rho: rho, p: p, d: d, split: med,
                       lowIsWeak: lowIsWeak, lowN: lowIdx.count, highN: highIdx.count,
                       diffPct: diff, armsOK: armsOK, halvesAgree: agree)
    }

    // MARK: Wording

    private static func splitPhrase(_ c: Context, value: Double, low: Bool) -> String {
        switch c {
        case .hrv:
            let v = Int(value.rounded())
            return low ? Tr.f("HRV is under %lld%% of your baseline", v) : Tr.f("HRV is above %lld%% of your baseline", v)
        case .restingHR:
            let v = Int(value.rounded())
            return low ? Tr.f("resting HR is under %lld%% of your baseline", v) : Tr.f("resting HR is above %lld%% of your baseline", v)
        case .sleep:
            return low ? Tr.f("you slept under %.1f h", value) : Tr.f("you slept more than %.1f h", value)
        case .sleepDebt:
            return low ? Tr.f("your 5-night sleep debt is under %.1f h", value) : Tr.f("your 5-night sleep debt is over %.1f h", value)
        case .soreness:
            return low ? Tr.f("morning soreness is under %.1f of 5", value) : Tr.f("morning soreness is %.1f of 5 or more", value)
        case .energy:
            return low ? Tr.f("morning energy is under %.1f of 3", value) : Tr.f("morning energy is %.1f of 3 or more", value)
        }
    }

    private static func message(_ t: RawTest) -> String {
        let phrase = splitPhrase(t.context, value: t.split, low: t.lowIsWeak)
        let pct = Int(abs(t.diffPct).rounded())
        return Tr.f("Your PI is about %lld%% lower on session days when %@.", max(pct, 1), phrase)
    }

    // MARK: Orchestration (pure)

    static func analyze(pi: PerformanceIndexEngine.Result, days: [Date: DayContext], today: Date = .now) -> Result {
        guard pi.state == .ready else {
            if case .collecting(let have, let need) = pi.state {
                return Result(state: .collecting(have: have, need: need), n: 0, surfaced: [], noEffect: [],
                              sleepProbeNote: nil, weightSuggestions: [], todayNote: nil)
            }
            return .empty
        }

        var tests: [RawTest] = []
        var longest = 0
        for c in Context.allCases {
            let ps = pairs(for: c, pi: pi.sessions, days: days)
            longest = max(longest, ps.count)
            if let t = test(c, pairs: ps) { tests.append(t) }
        }
        guard !tests.isEmpty else {
            return Result(state: .needsMoreRecoveryData(have: longest), n: longest, surfaced: [], noEffect: [],
                          sleepProbeNote: nil, weightSuggestions: [], todayNote: nil)
        }

        // FDR across the shortlist actually tested.
        let q = GymBrainMath.benjaminiHochberg(tests.map(\.p))
        var findings: [Finding] = []
        for (i, t) in tests.enumerated() {
            let strong = q[i] <= fdrQ && t.armsOK && (abs(t.rho) >= minRho || abs(t.d ?? 0) >= minCohenD)
            findings.append(Finding(
                context: t.context, n: t.pairs.count, rho: t.rho, p: t.p, q: q[i], cohenD: t.d,
                splitValue: t.split, weakArmIsLow: t.lowIsWeak,
                weakArmN: t.lowIsWeak ? t.lowN : t.highN, otherArmN: t.lowIsWeak ? t.highN : t.lowN,
                piDifferencePct: t.diffPct, halvesAgree: t.halvesAgree, passedStrength: strong,
                message: message(t),
                confidence: GymBrainMath.confidenceLabel(n: t.pairs.count, effect: max(abs(t.rho), abs(t.d ?? 0) / 2))
            ))
        }
        let surfaced = findings.filter(\.surfaced).sorted { abs($0.rho) > abs($1.rho) }
        let nulls = findings.filter { !$0.surfaced }

        // "Sleep under 6.5 h shows no effect for you" probe, only when sleep was not surfaced.
        var sleepNote: String?
        if !surfaced.contains(where: { $0.context == .sleep }) {
            let ps = pairs(for: .sleep, pi: pi.sessions, days: days)
            let short = ps.filter { $0.x < sleepProbeHours }.map(\.pi)
            let rest = ps.filter { $0.x >= sleepProbeHours }.map(\.pi)
            if short.count >= minPerArm && rest.count >= minPerArm,
               let a = GymBrainMath.mean(short), let b = GymBrainMath.mean(rest),
               abs(GymBrainMath.cohenD(short, rest) ?? 0) < minCohenD {
                sleepNote = Tr.f("Sleep under %.1f h shows no clear effect on your PI (%lld short nights vs %lld others, difference %+.0f%%).",
                                 sleepProbeHours, short.count, rest.count, a - b)
            }
        }

        let weights = suggestWeights(surfaced: surfaced, tested: tests.map(\.context))
        let todayNote = todayAlert(surfaced: surfaced, days: days, today: today)
        return Result(state: .ready, n: longest, surfaced: surfaced, noEffect: nulls,
                      sleepProbeNote: sleepNote, weightSuggestions: weights, todayNote: todayNote)
    }

    // MARK: Re-weighting suggestion (display only)

    static func suggestWeights(surfaced: [Finding], tested: [Context]) -> [WeightSuggestion] {
        let total = readinessWeights.reduce(0) { $0 + $1.weight }
        var adjusted: [(String, Double, Double, String)] = []
        for (comp, w) in readinessWeights {
            let contexts = Context.allCases.filter { $0.readinessComponent == comp }
            var mult = 1.0
            var reason = Tr.t("No personal evidence either way yet")
            if contexts.contains(where: { c in surfaced.contains { $0.context == c } }) {
                mult = 1.3
                reason = Tr.t("Predicts your lifting in your own data")
            } else if !contexts.isEmpty, contexts.allSatisfy({ tested.contains($0) }) {
                mult = 0.7
                reason = Tr.t("No reliable link to your lifting found")
            }
            adjusted.append((comp, w / total, mult, reason))
        }
        let newTotal = adjusted.reduce(0) { $0 + $1.1 * $1.2 }
        let out = adjusted.map { (comp, share, mult, reason) -> WeightSuggestion in
            WeightSuggestion(component: comp,
                             currentPct: Int((share * 100).rounded()),
                             suggestedPct: Int((share * mult / newTotal * 100).rounded()),
                             reason: reason)
        }
        // Nothing worth showing if no component moves by at least 3 points.
        return out.contains(where: { abs($0.suggestedPct - $0.currentPct) >= 3 }) ? out : []
    }

    // MARK: Today

    private static func todayAlert(surfaced: [Finding], days: [Date: DayContext], today: Date) -> String? {
        for f in surfaced {
            guard let v = contextValue(f.context, on: today, days: days) else { continue }
            let inWeak = f.weakArmIsLow ? v < f.splitValue : v >= f.splitValue
            guard inWeak else { continue }
            let phrase = splitPhrase(f.context, value: f.splitValue, low: f.weakArmIsLow)
            let pct = max(Int(abs(f.piDifferencePct).rounded()), 1)
            return Tr.f("Today %@ - on days like this your lifts tend to run about %lld%% below your norm (%lld sessions). Adjust loads by feel.",
                        phrase, pct, f.n)
        }
        return nil
    }

    // MARK: Data gathering

    /// Pulls ~5 months of recovery context from the same sources the readiness and
    /// correlation engines use.
    @MainActor
    static func gatherDays(context: ModelContext) async -> [Date: DayContext] {
        let store = BiometricStore.shared
        let cutoff = Calendar.current.date(byAdding: .day, value: -100, to: .now) ?? .now
        if (store.history.map(\.date).min() ?? .now) > cutoff {
            await store.loadHistory(daysBack: 150)
        }
        let metrics = await CorrelationEngine.gatherDailyMetrics(daysBack: 150, context: context)
        var out: [Date: DayContext] = [:]
        for m in metrics {
            out[Calendar.current.startOfDay(for: m.date)] = DayContext(
                hrv: m.hrv, restingHR: m.restingHR, sleepHours: m.sleepHours,
                soreness: m.checkInSoreness, energy: m.checkInEnergy)
        }
        return out
    }
}
