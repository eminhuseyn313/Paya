import Foundation

// MARK: - Gym Brain Math
//
// Pure, Foundation-only statistics shared by the "Gym brain" engines
// (PerformanceIndexEngine, RecoveryPerformanceEngine, PlateauDiagnosisEngine,
// PainAttributionEngine). Nothing here touches SwiftData/HealthKit so it can be
// compiled and sanity-checked on its own (see the script noted in the report).
//
// Sources:
//  - Epley formula: Epley B. "Poundage Chart", Boyd Epley Workout, Univ. of
//    Nebraska, 1985 -> 1RM = w * (1 + reps / 30).
//  - RPE -> reps-in-reserve: Zourdos MC et al. 2016, J Strength Cond Res
//    "Novel Resistance Training-Specific RPE Scale Measuring Repetitions in
//    Reserve" (RIR = 10 - RPE). Use of it to inflate e1RM is the common
//    coaching convention (Helms et al.), not a validated e1RM estimator.
//  - Spearman rank correlation + t approximation for its p-value: standard
//    textbook (df = n - 2).
//  - Benjamini-Hochberg FDR: Benjamini & Hochberg 1995, J R Stat Soc B.
//  - Cohen's d and its conventional 0.5 "medium" benchmark: Cohen 1988.

enum GymBrainMath {

    // MARK: e1RM

    /// Epley is unreliable far from a 1-10 rep range, so effective reps are
    /// capped (12 is the coaching convention; exact cap is a judgement call,
    /// not a published constant (unverified)).
    static let repCap = 12.0

    /// RPE-adjusted Epley e1RM. `rpe` 6...10 adds reps-in-reserve (10 - rpe)
    /// to the performed reps; 0 (unrecorded) or <6 adds nothing.
    static func adjustedE1RM(weightKg: Double, reps: Int, rpe: Int) -> Double? {
        guard weightKg > 0, reps > 0 else { return nil }
        let rir = (6...10).contains(rpe) ? Double(10 - rpe) : 0
        let effective = min(Double(reps) + rir, repCap)
        return weightKg * (1 + effective / 30.0)
    }

    // MARK: Descriptives

    static func mean(_ v: [Double]) -> Double? {
        v.isEmpty ? nil : v.reduce(0, +) / Double(v.count)
    }

    static func median(_ v: [Double]) -> Double? {
        guard !v.isEmpty else { return nil }
        let s = v.sorted()
        let m = s.count / 2
        return s.count % 2 == 1 ? s[m] : (s[m - 1] + s[m]) / 2
    }

    /// Sample standard deviation (n - 1).
    static func sd(_ v: [Double]) -> Double? {
        guard v.count >= 2, let m = mean(v) else { return nil }
        let ss = v.reduce(0) { $0 + ($1 - m) * ($1 - m) }
        return (ss / Double(v.count - 1)).squareRoot()
    }

    /// Cohen's d (b - a) using the pooled SD. Nil if either arm has <2 points
    /// or there is no spread at all.
    static func cohenD(_ a: [Double], _ b: [Double]) -> Double? {
        guard a.count >= 2, b.count >= 2, let ma = mean(a), let mb = mean(b),
              let sa = sd(a), let sb = sd(b) else { return nil }
        let na = Double(a.count), nb = Double(b.count)
        let pooled = (((na - 1) * sa * sa + (nb - 1) * sb * sb) / (na + nb - 2)).squareRoot()
        guard pooled > 0 else { return nil }
        return (mb - ma) / pooled
    }

    // MARK: Spearman

    /// Average ranks (ties share the mean rank), 1-based.
    static func ranks(_ v: [Double]) -> [Double] {
        let idx = v.indices.sorted { v[$0] < v[$1] }
        var r = [Double](repeating: 0, count: v.count)
        var i = 0
        while i < idx.count {
            var j = i
            while j + 1 < idx.count, v[idx[j + 1]] == v[idx[i]] { j += 1 }
            let avg = Double(i + j) / 2.0 + 1.0
            for k in i...j { r[idx[k]] = avg }
            i = j + 1
        }
        return r
    }

    static func pearson(_ x: [Double], _ y: [Double]) -> Double? {
        guard x.count == y.count, x.count >= 3, let mx = mean(x), let my = mean(y) else { return nil }
        var sxy = 0.0, sxx = 0.0, syy = 0.0
        for i in x.indices {
            let dx = x[i] - mx, dy = y[i] - my
            sxy += dx * dy; sxx += dx * dx; syy += dy * dy
        }
        guard sxx > 0, syy > 0 else { return nil }
        return sxy / (sxx * syy).squareRoot()
    }

    static func spearman(_ x: [Double], _ y: [Double]) -> Double? {
        guard x.count == y.count else { return nil }
        return pearson(ranks(x), ranks(y))
    }

    /// Two-sided p for a Spearman rho via the t approximation (df = n - 2).
    static func spearmanP(rho: Double, n: Int) -> Double {
        guard n > 3 else { return 1 }
        if abs(rho) >= 1 { return 0 }
        let df = Double(n - 2)
        let t = rho * ((df) / (1 - rho * rho)).squareRoot()
        return twoSidedTP(t: t, df: df)
    }

    // MARK: Student t / incomplete beta

    static func twoSidedTP(t: Double, df: Double) -> Double {
        let x = df / (df + t * t)
        return min(1, max(0, regIncBeta(a: df / 2, b: 0.5, x: x)))
    }

    private static func betacf(_ a: Double, _ b: Double, _ x: Double) -> Double {
        let fpmin = 1e-300, eps = 3e-12
        let qab = a + b, qap = a + 1, qam = a - 1
        var c = 1.0
        var d = 1 - qab * x / qap
        if abs(d) < fpmin { d = fpmin }
        d = 1 / d
        var h = d
        for mi in 1...300 {
            let m = Double(mi), m2 = 2 * m
            var aa = m * (b - m) * x / ((qam + m2) * (a + m2))
            d = 1 + aa * d; if abs(d) < fpmin { d = fpmin }
            c = 1 + aa / c; if abs(c) < fpmin { c = fpmin }
            d = 1 / d; h *= d * c
            aa = -(a + m) * (qab + m) * x / ((a + m2) * (qap + m2))
            d = 1 + aa * d; if abs(d) < fpmin { d = fpmin }
            c = 1 + aa / c; if abs(c) < fpmin { c = fpmin }
            d = 1 / d
            let del = d * c
            h *= del
            if abs(del - 1) < eps { break }
        }
        return h
    }

    static func regIncBeta(a: Double, b: Double, x: Double) -> Double {
        if x <= 0 { return 0 }
        if x >= 1 { return 1 }
        let bt = exp(lgamma(a + b) - lgamma(a) - lgamma(b) + a * log(x) + b * log(1 - x))
        if x < (a + 1) / (a + b + 2) { return bt * betacf(a, b, x) / a }
        return 1 - bt * betacf(b, a, 1 - x) / b
    }

    // MARK: Benjamini-Hochberg

    /// BH-adjusted q-values, returned in the input order (monotone, capped at 1).
    static func benjaminiHochberg(_ p: [Double]) -> [Double] {
        let m = p.count
        guard m > 0 else { return [] }
        let order = p.indices.sorted { p[$0] < p[$1] }
        var q = [Double](repeating: 1, count: m)
        var running = 1.0
        for (rankFromEnd, i) in order.enumerated().reversed() {
            let rank = Double(rankFromEnd + 1)
            running = min(running, p[i] * Double(m) / rank)
            q[i] = min(1, running)
        }
        return q
    }

    // MARK: Detrending

    /// Divides every value by the mean of the values that came strictly before it
    /// inside `windowDays`. This removes slow, long-term drift (e.g. months of
    /// progressive overload) so only deviations from the recent norm remain.
    /// Points with fewer than `minPrior` earlier points are dropped.
    static func detrended(_ series: [(date: Date, value: Double)],
                          windowDays: Int, minPrior: Int) -> [(date: Date, value: Double)] {
        let s = series.sorted { $0.date < $1.date }
        let span = Double(windowDays) * 86_400
        var out: [(Date, Double)] = []
        for (i, point) in s.enumerated() {
            let prior = s[..<i].filter { point.date.timeIntervalSince($0.date) <= span }.map(\.value)
            guard prior.count >= minPrior, let m = mean(prior), m > 0 else { continue }
            out.append((point.date, point.value / m))
        }
        return out.map { (date: $0.0, value: $0.1) }
    }

    // MARK: Confidence

    /// Plain-language confidence label from sample size and effect size. Wording
    /// is deliberately conservative: nothing here is a proven cause.
    static func confidenceLabel(n: Int, effect: Double) -> String {
        let e = abs(effect)
        if n >= 30 && e >= 0.5 { return Tr.t("Fairly strong signal") }
        if n >= 20 && e >= 0.4 { return Tr.t("Moderate signal") }
        return Tr.t("Early signal")
    }
}
