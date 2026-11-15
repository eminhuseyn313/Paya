import Foundation

// MARK: - Sleep & Lifestyle insights: shared statistics + guards
//
// Every lifestyle insight goes through the same gates (a pre-registered shortlist,
// so nothing is cherry-picked after the fact):
//   1. Sample:      two-group tests need >= 10 days per arm (a per-insight override is
//                   documented where used); correlations need >= 14 paired days.
//   2. Effect size: |Cohen d| >= 0.5 or |Spearman rho| >= 0.4 (Cohen 1988 "medium").
//   3. Multiplicity: Benjamini-Hochberg FDR q <= 0.10 across EVERY outcome the shortlist
//                   defines (untestable outcomes count with p = 1, so the family size is
//                   fixed in advance rather than shrinking when data is thin).
//                   Benjamini & Hochberg 1995, J R Stat Soc B.
//   4. Detrending:  outcomes are expressed as deviations from the user's trailing 14-day
//                   mean and from their own weekday mean, so a slow drift (e.g. a diet
//                   phase) or "Mondays are different" cannot pose as an effect. The
//                   14-day and weekday windows are this app's own heuristics.
//   5. Replication: the effect must point the same way, with |effect| >= 0.25, in BOTH
//                   the older and the newer half of the data - when each half is big
//                   enough to test (>= 5 per arm / >= 8 pairs). When it is not, the
//                   insight may still show, but is capped at "Early signal".
//   6. Labels:      n on every insight, plain-language confidence
//                   (GymBrainMath.confidenceLabel), association-not-cause wording.

enum LifestyleStats {

    typealias Point = (date: Date, value: Double)

    // Gates
    static let minPerArm = 10
    static let minPairs = 14
    static let minD = 0.5
    static let minRho = 0.4
    static let fdrQ = 0.10
    static let halfFloor = 0.25      // own heuristic, same value RecoveryPerformanceEngine uses
    static let halfMinArm = 5
    static let halfMinPairs = 8
    static let rollingDays = 14

    enum Replication { case holds, fails, notTestable }

    struct Test {
        var effect: Double            // Cohen d (exposed - control) or Spearman rho
        var isD: Bool
        var p: Double
        var nExposed: Int             // for correlations: nExposed == nControl == pairs
        var nControl: Int
        var meanDiff: Double          // detrended mean difference, exposed - control (outcome units)
        var exposedMean: Double
        var controlMean: Double
        var replication: Replication
        var slope: Double? = nil      // OLS slope (correlations only)
        var n: Int { isD ? nExposed + nControl : nExposed }
        var effectFloor: Double { isD ? LifestyleStats.minD : LifestyleStats.minRho }
    }

    // MARK: Detrending

    /// Subtracts the trailing 14-day mean (needs >= 5 earlier points, else the point is
    /// dropped), then the weekday mean of what remains (only for weekdays with >= 3 points).
    static func detrend(_ series: [Point], rolling: Bool = true, weekday: Bool = true) -> [Point] {
        let s = series.sorted { $0.date < $1.date }
        var out: [Point] = []
        if rolling {
            let span = Double(rollingDays) * 86_400
            for (i, p) in s.enumerated() {
                let prior = s[..<i].filter { p.date.timeIntervalSince($0.date) <= span }.map(\.value)
                guard prior.count >= 5, let m = GymBrainMath.mean(prior) else { continue }
                out.append((p.date, p.value - m))
            }
        } else {
            out = s
        }
        guard weekday, !out.isEmpty else { return out }
        let cal = Calendar.current
        var byDow: [Int: [Double]] = [:]
        for p in out { byDow[cal.component(.weekday, from: p.date), default: []].append(p.value) }
        var dowMean: [Int: Double] = [:]
        for (k, v) in byDow where v.count >= 3 { dowMean[k] = GymBrainMath.mean(v) }
        // Without the rolling step the overall level must stay, so only remove the
        // weekday mean's deviation from the grand mean.
        let grand = rolling ? 0 : (GymBrainMath.mean(out.map(\.value)) ?? 0)
        return out.map { p in
            let k = cal.component(.weekday, from: p.date)
            return (p.date, p.value - (dowMean[k].map { $0 - grand } ?? 0))
        }
    }

    static func lookup(_ series: [Point]) -> [Date: Double] {
        let cal = Calendar.current
        var d: [Date: Double] = [:]
        for p in series { d[cal.startOfDay(for: p.date)] = p.value }
        return d
    }

    // MARK: Two-group test (Welch)

    static func twoGroup(exposed: [Point], control: [Point]) -> Test? {
        let a = control.map(\.value), b = exposed.map(\.value)
        guard a.count >= 2, b.count >= 2,
              let d = GymBrainMath.cohenD(a, b),
              let ma = GymBrainMath.mean(a), let mb = GymBrainMath.mean(b),
              let sa = GymBrainMath.sd(a), let sb = GymBrainMath.sd(b) else { return nil }
        let na = Double(a.count), nb = Double(b.count)
        let va = sa * sa / na, vb = sb * sb / nb
        guard va + vb > 0 else { return nil }
        let t = (mb - ma) / (va + vb).squareRoot()
        let df = (va + vb) * (va + vb) / (va * va / (na - 1) + vb * vb / (nb - 1))
        let p = GymBrainMath.twoSidedTP(t: t, df: max(1, df))

        // Replication across two non-overlapping halves of the timeline
        let all = (exposed + control).map(\.date).sorted()
        var rep = Replication.notTestable
        if let mid = all.isEmpty ? nil : all[all.count / 2] {
            func half(_ older: Bool) -> Double? {
                let ea = exposed.filter { older ? $0.date < mid : $0.date >= mid }.map(\.value)
                let ca = control.filter { older ? $0.date < mid : $0.date >= mid }.map(\.value)
                guard ea.count >= halfMinArm, ca.count >= halfMinArm else { return nil }
                return GymBrainMath.cohenD(ca, ea)
            }
            if let h1 = half(true), let h2 = half(false) {
                let sign = d >= 0 ? 1.0 : -1.0
                rep = (h1 * sign >= halfFloor && h2 * sign >= halfFloor) ? .holds : .fails
            }
        }
        return Test(effect: d, isD: true, p: p, nExposed: b.count, nControl: a.count,
                    meanDiff: mb - ma, exposedMean: mb, controlMean: ma, replication: rep)
    }

    // MARK: Correlation (Spearman)

    static func correlation(_ pairs: [(date: Date, x: Double, y: Double)]) -> Test? {
        guard pairs.count >= 4 else { return nil }
        let xs = pairs.map(\.x), ys = pairs.map(\.y)
        guard let rho = GymBrainMath.spearman(xs, ys) else { return nil }
        let p = GymBrainMath.spearmanP(rho: rho, n: pairs.count)

        let sorted = pairs.sorted { $0.date < $1.date }
        let mid = sorted[sorted.count / 2].date
        func half(_ older: Bool) -> Double? {
            let h = sorted.filter { older ? $0.date < mid : $0.date >= mid }
            guard h.count >= halfMinPairs else { return nil }
            return GymBrainMath.spearman(h.map(\.x), h.map(\.y))
        }
        var rep = Replication.notTestable
        if let h1 = half(true), let h2 = half(false) {
            let sign = rho >= 0 ? 1.0 : -1.0
            rep = (h1 * sign >= halfFloor && h2 * sign >= halfFloor) ? .holds : .fails
        }
        var slope: Double? = nil
        if let mx = GymBrainMath.mean(xs), let my = GymBrainMath.mean(ys) {
            let sxx = xs.reduce(0) { $0 + ($1 - mx) * ($1 - mx) }
            if sxx > 0 {
                slope = zip(xs, ys).reduce(0) { $0 + ($1.0 - mx) * ($1.1 - my) } / sxx
            }
        }
        return Test(effect: rho, isD: false, p: p, nExposed: pairs.count, nControl: pairs.count,
                    meanDiff: 0, exposedMean: 0, controlMean: 0, replication: rep, slope: slope)
    }

    // MARK: Gate

    /// Does this test clear the sample size and effect-size gates (before FDR / replication)?
    static func sampleOK(_ t: Test, minExposed: Int = minPerArm) -> Bool {
        t.isD ? (t.nExposed >= minExposed && t.nControl >= minPerArm) : t.n >= minPairs
    }

    static func confidence(_ t: Test) -> String {
        if t.replication == .notTestable { return Tr.t("Early signal") }
        return GymBrainMath.confidenceLabel(n: t.n, effect: t.effect)
    }

    // MARK: Small helpers

    static func percentile(_ v: [Double], _ q: Double) -> Double? {
        guard !v.isEmpty else { return nil }
        let s = v.sorted()
        let pos = q * Double(s.count - 1)
        let lo = Int(pos.rounded(.down)), hi = Int(pos.rounded(.up))
        return s[lo] + (s[hi] - s[lo]) * (pos - Double(lo))
    }

    /// Clock time as minutes after noon (so 23:30 = 690 and 00:30 = 750 sort correctly).
    nonisolated static func minutesAfterNoon(_ date: Date) -> Double {
        let c = Calendar.current.dateComponents([.hour, .minute], from: date)
        var m = Double((c.hour ?? 0) * 60 + (c.minute ?? 0)) - 720
        if m < 0 { m += 1440 }
        return m
    }
}
