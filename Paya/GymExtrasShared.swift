import Foundation

// MARK: - Gym extras: shared types and helpers
//
// Seven further "Gym brain" insights (deficit guard, protein, fatigue drift,
// caffeine, soreness-gated retraining, rest vs rep drop-off, time of day). All
// engines are pure (Foundation only): the SwiftData -> plain-value conversion
// lives in GymExtrasStore.swift. Statistics are REUSED from GymBrainMath
// (Spearman, Cohen d, Benjamini-Hochberg, confidence labels) and the Performance
// Index from PerformanceIndexEngine; only Welch's t-test and a partial rank
// correlation are added here (both textbook, built on GymBrainMath.twoSidedTP).
//
// House rules, identical to Gym brain:
//  - n on every insight, plain confidence label, minimum sample + minimum effect.
//  - BH FDR (q <= 0.10) across the family of tests that produce a p-value.
//    Engines that run several internal tests (time of day, rest) apply a
//    Bonferroni correction inside the engine and pass one p to the family.
//  - Replication in two non-overlapping windows (older / newer half) where the
//    sample allows it; when it does not, the insight is labelled as early.
//  - Association in the user's own data, never proof of cause.
//  - Every threshold that is not from a named paper is marked "(own heuristic)".

// MARK: Plain input values

struct GXSet {
    let weightKg: Double
    let reps: Int
    let rpe: Int                    // 0 = unrecorded
    let avgHR: Int?
    let restBeforeSeconds: Int?     // not persisted by the app yet -> always nil today
}

struct GXLift {
    let name: String
    let regions: [String]           // BodyRegion raw values
    let sets: [GXSet]               // completed sets only
}

struct GXSession {
    let id: UUID
    let date: Date
    let avgHR: Int?
    let hrRecovery60: Int?
    let lifts: [GXLift]
}

struct GXWeight { let date: Date; let kg: Double }
struct GXNutritionDay { let date: Date; let calories: Double; let protein: Double; let mealProteins: [Double] }
struct GXDrink { let date: Date; let caffeineMg: Double }
struct GXSoreness { let date: Date; let domsRegions: Set<String> }

// MARK: Output

enum GymExtraKind: String, CaseIterable, Identifiable {
    case deficit, proteinThreshold, proteinDistribution, fatigue
    case caffeinePerformance, caffeineSleep, soreness, rest, timeOfDay

    var id: String { rawValue }

    var title: String {
        switch self {
        case .deficit: return Tr.t("Deficit guard")
        case .proteinThreshold: return Tr.t("Protein and progress")
        case .proteinDistribution: return Tr.t("Protein spread across meals")
        case .fatigue: return Tr.t("Fatigue drift")
        case .caffeinePerformance: return Tr.t("Caffeine and your lifts")
        case .caffeineSleep: return Tr.t("Caffeine and deep sleep")
        case .soreness: return Tr.t("Training while sore")
        case .rest: return Tr.t("Rest time and rep drop-off")
        case .timeOfDay: return Tr.t("Best time of day")
        }
    }

    var icon: String {
        switch self {
        case .deficit: return "scalemass.fill"
        case .proteinThreshold, .proteinDistribution: return "fork.knife"
        case .fatigue: return "battery.25percent"
        case .caffeinePerformance, .caffeineSleep: return "cup.and.saucer.fill"
        case .soreness: return "figure.cooldown"
        case .rest: return "timer"
        case .timeOfDay: return "clock.fill"
        }
    }

    /// Display order in the detail sheet and priority order for the summary
    /// line (safety-relevant first).
    var priority: Int { GymExtraKind.allCases.firstIndex(of: self) ?? 99 }
}

struct GymExperimentOffer {
    let title: String
    let metricRaw: String       // ExperimentMetric raw value
    let notes: String
}

struct GymExtraInsight: Identifiable {
    enum Status: Equatable {
        case collecting(have: Int, need: Int, unit: String)
        case notTracked
        case noEffect
        case finding
    }

    let kind: GymExtraKind
    var id: String { kind.rawValue }
    var status: Status
    var headline: String              // what to show for the current status
    var noEffectText: String = ""     // fallback if FDR demotes a provisional finding
    var suggestion: String? = nil
    var detail: String? = nil
    var lines: [String] = []
    var n: Int = 0
    var nUnit: String = ""
    var confidence: String = ""
    var evidence: String = ""
    var p: Double? = nil
    var q: Double? = nil
    var experiment: GymExperimentOffer? = nil

    var isFinding: Bool { status == .finding }

    static func collecting(_ kind: GymExtraKind, have: Int, need: Int, unit: String, evidence: String) -> GymExtraInsight {
        GymExtraInsight(kind: kind, status: .collecting(have: have, need: need, unit: unit),
                        headline: Tr.f("Collecting data (%lld of %lld %@)", have, need, unit),
                        n: have, nUnit: unit, evidence: evidence)
    }

    static func notTracked(_ kind: GymExtraKind, text: String, evidence: String) -> GymExtraInsight {
        GymExtraInsight(kind: kind, status: .notTracked, headline: text, evidence: evidence)
    }
}

// MARK: Shared helpers

enum GymExtras {
    static let fdrQ = 0.10                 // same as RecoveryPerformanceEngine
    static let minCohenD = 0.5             // Cohen 1988 "medium"
    static let minRho = 0.4                // same as RecoveryPerformanceEngine
    static let minArm = 8                  // per-arm minimum for two-group comparisons (own heuristic; spec)

    static let day: TimeInterval = 86_400

    /// Whole calendar days between `date` and `now` (0 = today).
    static func daysAgo(_ date: Date, now: Date, calendar: Calendar = .current) -> Int {
        let a = calendar.startOfDay(for: date), b = calendar.startOfDay(for: now)
        return Int((b.timeIntervalSince(a) / day).rounded())
    }

    static func hour(of date: Date, calendar: Calendar = .current) -> Int {
        calendar.component(.hour, from: date)
    }

    // MARK: Welch t-test (unequal variances), two-sided

    /// `d` is Cohen's d (b - a, pooled SD) from GymBrainMath; `p` is Welch's.
    static func welch(_ a: [Double], _ b: [Double]) -> (d: Double, p: Double)? {
        guard a.count >= 2, b.count >= 2,
              let ma = GymBrainMath.mean(a), let mb = GymBrainMath.mean(b),
              let sa = GymBrainMath.sd(a), let sb = GymBrainMath.sd(b),
              let d = GymBrainMath.cohenD(a, b) else { return nil }
        let va = sa * sa / Double(a.count), vb = sb * sb / Double(b.count)
        guard va + vb > 0 else { return nil }
        let t = (mb - ma) / (va + vb).squareRoot()
        let df = (va + vb) * (va + vb) / (va * va / Double(a.count - 1) + vb * vb / Double(b.count - 1))
        return (d, GymBrainMath.twoSidedTP(t: t, df: df))
    }

    // MARK: Partial rank correlation (x vs y controlling for z)

    /// Spearman partial correlation: Pearson partial correlation on average
    /// ranks. p from t with df = n - 3. Needs n >= 5.
    static func partialSpearman(_ x: [Double], _ y: [Double], controlling z: [Double]) -> (r: Double, p: Double)? {
        guard x.count == y.count, y.count == z.count, x.count >= 5,
              let rxy = GymBrainMath.spearman(x, y),
              let rxz = GymBrainMath.spearman(x, z),
              let ryz = GymBrainMath.spearman(y, z) else { return nil }
        let denom = ((1 - rxz * rxz) * (1 - ryz * ryz)).squareRoot()
        guard denom > 1e-9 else { return nil }
        let r = max(-1, min(1, (rxy - rxz * ryz) / denom))
        if abs(r) >= 1 { return (r, 0) }
        let df = Double(x.count - 3)
        let t = r * (df / (1 - r * r)).squareRoot()
        return (r, GymBrainMath.twoSidedTP(t: t, df: df))
    }

    // MARK: Replication (older half vs newer half)

    struct Obs {
        let date: Date
        let value: Double
        let inA: Bool       // arm A vs arm B
    }

    /// Mean(A) - mean(B) in the older and the newer half; true when both have the
    /// overall sign. nil when either half has fewer than `minPerArm` in an arm
    /// (sample does not allow a replication check).
    static func halvesAgree(_ obs: [Obs], overallDiff: Double, minPerArm: Int = 3) -> Bool? {
        let s = obs.sorted { $0.date < $1.date }
        let half = s.count / 2
        func diff(_ part: ArraySlice<Obs>) -> Double? {
            let a = part.filter(\.inA).map(\.value), b = part.filter { !$0.inA }.map(\.value)
            guard a.count >= minPerArm, b.count >= minPerArm,
                  let ma = GymBrainMath.mean(a), let mb = GymBrainMath.mean(b) else { return nil }
            return ma - mb
        }
        guard let d1 = diff(s[..<half]), let d2 = diff(s[half...]) else { return nil }
        return d1.sign == overallDiff.sign && d2.sign == overallDiff.sign
    }

    // MARK: Confidence

    /// effect should be on a Cohen-d-like scale (0.5 = medium).
    static func confidence(n: Int, effect: Double) -> String {
        GymBrainMath.confidenceLabel(n: n, effect: effect)
    }

    // MARK: Family-wise FDR

    /// Applies Benjamini-Hochberg across every insight that ran a test. A
    /// provisional finding whose q exceeds the threshold is demoted to "no
    /// reliable link" (the tested-but-null state).
    static func applyFDR(_ items: [GymExtraInsight]) -> [GymExtraInsight] {
        var out = items
        let idx = out.indices.filter { out[$0].p != nil }
        guard !idx.isEmpty else { return out }
        let q = GymBrainMath.benjaminiHochberg(idx.map { out[$0].p ?? 1 })
        for (k, i) in idx.enumerated() {
            out[i].q = q[k]
            if out[i].status == .finding, q[k] > fdrQ {
                out[i].status = .noEffect
                out[i].headline = out[i].noEffectText
                out[i].suggestion = nil
                out[i].experiment = nil
            }
        }
        return out
    }

    // MARK: Small formatting helpers

    static func signedPct(_ v: Double) -> String { String(format: "%+.0f%%", v) }
}
