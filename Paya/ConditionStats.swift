import Foundation

// MARK: - Condition insights: extra statistics
//
// Foundation-only helpers layered on GymBrainMath (Spearman, BH, Cohen d, ranks,
// Student-t). Nothing here touches SwiftData/HealthKit, so it can be compiled and
// sanity-checked on its own.
//
// Sources:
//  - Partial correlation from first-order correlations: standard textbook
//    formula r_xy.z = (r_xy - r_xz r_yz) / sqrt((1 - r_xz^2)(1 - r_yz^2)), t test
//    with df = n - 3. Applied to ranks => partial Spearman.
//  - Autocorrelation-adjusted effective sample size for two serially correlated
//    series: n_eff = n (1 - r1x r1y) / (1 + r1x r1y) (Dawdy & Matalas 1964;
//    Pyper & Peterman 1998, Can J Fish Aquat Sci - citation from memory,
//    unverified). Daily symptom series are autocorrelated, so a plain n would
//    overstate significance.
//  - Fisher z confidence interval for a correlation; Cohen d standard error
//    (Hedges & Olkin): se = sqrt((na+nb)/(na nb) + d^2 / (2 (na+nb))).
//  - Welch t test (Welch 1947) and sign-flip / label permutation tests
//    (Fisher randomisation tests) with a fixed seed so results are stable.

struct CISplitMix: RandomNumberGenerator {
    private var state: UInt64
    init(seed: UInt64) { state = seed }
    mutating func next() -> UInt64 {
        state &+= 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }
}

enum ConditionStats {

    // MARK: Correlation with autocorrelation-adjusted p

    struct Corr {
        let rho: Double
        let p: Double
        let n: Int
        let nEff: Double
        let ci: ClosedRange<Double>
    }

    static func lag1(_ v: [Double]) -> Double {
        guard v.count >= 4, let m = GymBrainMath.mean(v) else { return 0 }
        var num = 0.0, den = 0.0
        for i in v.indices {
            den += (v[i] - m) * (v[i] - m)
            if i > 0 { num += (v[i] - m) * (v[i - 1] - m) }
        }
        return den > 0 ? max(-0.9, min(0.95, num / den)) : 0
    }

    /// Effective n for two series (pairs must be in time order; gaps make this approximate).
    static func effectiveN(_ x: [Double], _ y: [Double]) -> Double {
        let n = Double(x.count)
        let prod = lag1(GymBrainMath.ranks(x)) * lag1(GymBrainMath.ranks(y))
        guard prod > 0 else { return n }
        return max(4, min(n, n * (1 - prod) / (1 + prod)))
    }

    static func fisherCI(r: Double, n: Double) -> ClosedRange<Double> {
        guard n > 3, abs(r) < 1 else { return r...r }
        let z = atanh(r), se = 1 / (n - 3).squareRoot()
        return tanh(z - 1.96 * se)...tanh(z + 1.96 * se)
    }

    static func spearman(_ x: [Double], _ y: [Double]) -> Corr? {
        guard x.count == y.count, x.count >= 8, let rho = GymBrainMath.spearman(x, y) else { return nil }
        let nEff = effectiveN(x, y)
        let p = GymBrainMath.spearmanP(rho: rho, n: Int(nEff.rounded()))
        return Corr(rho: rho, p: p, n: x.count, nEff: nEff, ci: fisherCI(r: rho, n: nEff))
    }

    /// Partial Spearman of x and y controlling for z.
    static func partialSpearman(_ x: [Double], _ y: [Double], controlling z: [Double]) -> Corr? {
        guard x.count == y.count, x.count == z.count, x.count >= 8 else { return nil }
        let rx = GymBrainMath.ranks(x), ry = GymBrainMath.ranks(y), rz = GymBrainMath.ranks(z)
        guard let rxy = GymBrainMath.pearson(rx, ry), let rxz = GymBrainMath.pearson(rx, rz),
              let ryz = GymBrainMath.pearson(ry, rz) else { return nil }
        let den = ((1 - rxz * rxz) * (1 - ryz * ryz)).squareRoot()
        guard den > 1e-9 else { return nil }
        let r = max(-0.999, min(0.999, (rxy - rxz * ryz) / den))
        let nEff = effectiveN(x, y)
        let df = nEff - 3
        guard df > 1 else { return nil }
        let t = r * (df / (1 - r * r)).squareRoot()
        let p = GymBrainMath.twoSidedTP(t: t, df: df)
        return Corr(rho: r, p: p, n: x.count, nEff: nEff, ci: fisherCI(r: r, n: nEff - 1))
    }

    // MARK: Two-group comparison

    struct Diff {
        let d: Double
        let p: Double
        let na: Int
        let nb: Int
        let meanA: Double
        let meanB: Double
        let ci: ClosedRange<Double>
    }

    /// b - a, Welch p.
    static func compare(_ a: [Double], _ b: [Double]) -> Diff? {
        guard a.count >= 3, b.count >= 3, let d = GymBrainMath.cohenD(a, b),
              let ma = GymBrainMath.mean(a), let mb = GymBrainMath.mean(b),
              let sa = GymBrainMath.sd(a), let sb = GymBrainMath.sd(b) else { return nil }
        let na = Double(a.count), nb = Double(b.count)
        let va = sa * sa / na, vb = sb * sb / nb
        guard va + vb > 0 else { return nil }
        let t = (mb - ma) / (va + vb).squareRoot()
        let df = (va + vb) * (va + vb) / (va * va / (na - 1) + vb * vb / (nb - 1))
        let p = GymBrainMath.twoSidedTP(t: t, df: max(1, df))
        let se = ((na + nb) / (na * nb) + d * d / (2 * (na + nb))).squareRoot()
        return Diff(d: d, p: p, na: a.count, nb: b.count, meanA: ma, meanB: mb, ci: (d - 1.96 * se)...(d + 1.96 * se))
    }

    // MARK: Permutation tests (seeded)

    /// Two-sided sign-flip test on the mean of paired differences.
    static func signFlipP(_ diffs: [Double], iterations: Int = 5000, seed: UInt64 = 7) -> Double {
        guard !diffs.isEmpty, let m = GymBrainMath.mean(diffs) else { return 1 }
        let obs = abs(m)
        guard obs > 0 else { return 1 }
        var rng = CISplitMix(seed: seed)
        var hits = 0
        for _ in 0..<iterations {
            var s = 0.0
            for d in diffs { s += Bool.random(using: &rng) ? d : -d }
            if abs(s / Double(diffs.count)) >= obs - 1e-12 { hits += 1 }
        }
        return Double(hits + 1) / Double(iterations + 1)
    }

    /// Two-sided label-shuffle test on the difference of means.
    static func labelPermP(_ a: [Double], _ b: [Double], iterations: Int = 5000, seed: UInt64 = 11) -> Double {
        guard let ma = GymBrainMath.mean(a), let mb = GymBrainMath.mean(b) else { return 1 }
        let obs = abs(mb - ma)
        var pool = a + b
        let na = a.count
        var rng = CISplitMix(seed: seed)
        var hits = 0
        for _ in 0..<iterations {
            pool.shuffle(using: &rng)
            let m1 = pool[..<na].reduce(0, +) / Double(na)
            let m2 = pool[na...].reduce(0, +) / Double(pool.count - na)
            if abs(m2 - m1) >= obs - 1e-12 { hits += 1 }
        }
        return Double(hits + 1) / Double(iterations + 1)
    }

    // MARK: Matched controls

    /// For each event index, the nearest-in-`key` unused pool index within
    /// `maxGap` days (and at least `minGap` days away). Returns outcome(event) -
    /// outcome(control) pairs. Matching on a pre-event level (e.g. pain the
    /// day before) guards against regression to the mean.
    static func matchedDiffs(events: [Int], pool: [Int], key: (Int) -> Double?,
                             outcome: (Int) -> Double?, maxGap: Int = 21, minGap: Int = 2) -> [Double] {
        var used = Set<Int>()
        var out: [Double] = []
        for e in events.sorted() {
            guard let ke = key(e), let oe = outcome(e) else { continue }
            var best: (idx: Int, dk: Double, dt: Int)?
            for c in pool where !used.contains(c) {
                let dt = abs(c - e)
                guard dt >= minGap, dt <= maxGap, let kc = key(c), outcome(c) != nil else { continue }
                let dk = abs(kc - ke)
                if best == nil || dk < best!.dk || (dk == best!.dk && dt < best!.dt) { best = (c, dk, dt) }
            }
            if let b = best, let oc = outcome(b.idx) { used.insert(b.idx); out.append(oe - oc) }
        }
        return out
    }

    // MARK: Regression

    /// OLS slope with a two-sided p (df = n - 2).
    static func slope(_ x: [Double], _ y: [Double]) -> (slope: Double, p: Double)? {
        guard x.count == y.count, x.count >= 5, let mx = GymBrainMath.mean(x), let my = GymBrainMath.mean(y) else { return nil }
        var sxy = 0.0, sxx = 0.0, syy = 0.0
        for i in x.indices { sxy += (x[i] - mx) * (y[i] - my); sxx += (x[i] - mx) * (x[i] - mx); syy += (y[i] - my) * (y[i] - my) }
        guard sxx > 0, syy > 0 else { return nil }
        let b = sxy / sxx
        let r = sxy / (sxx * syy).squareRoot()
        let p = GymBrainMath.spearmanP(rho: r, n: x.count)
        return (b, p)
    }

    // MARK: Two-window replication

    /// Splits a time-ordered sample into two non-overlapping halves and checks that
    /// `effect` has the same sign as `overall` and at least `floor` magnitude in
    /// both. nil = a half has fewer than `minHalf` points, so it cannot be checked.
    static func replicated(count n: Int, minHalf: Int, overall: Double, floor: Double,
                           effect: (Range<Int>) -> Double?) -> Bool? {
        guard n >= 2 * minHalf else { return nil }
        let mid = n / 2
        guard let a = effect(0..<mid), let b = effect(mid..<n) else { return nil }
        let sgn = overall >= 0 ? 1.0 : -1.0
        return a * sgn >= floor && b * sgn >= floor
    }

    // MARK: Formatting

    static func fmt(_ x: Double, _ digits: Int = 2) -> String { String(format: "%.\(digits)f", x) }

    static func pText(_ p: Double) -> String {
        p < 0.001 ? "< 0.001" : "= " + String(format: "%.3f", p)
    }
}
