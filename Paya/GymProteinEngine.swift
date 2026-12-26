import Foundation

// MARK: - Protein threshold and distribution vs weekly progress
//
// Weekly buckets (7 days back from today, last 16 weeks). A week counts when it has
// >= 4 food-logged days (calories and protein > 0; own heuristic, because
// under-logging is the main bias here - people forget snacks and sauces, so real
// protein is usually HIGHER than logged) and >= 2 sessions with a Performance Index.
//
//  1. Threshold: weeks with protein >= 1.6 g/kg vs weeks below -> mean weekly PI.
//     1.6 g/kg/day is the plateau for resistance-training gains in Morton RW et al.
//     2018, Br J Sports Med 52:376 (meta-analysis of 49 trials). Needs >= 4 weekly
//     buckets and >= 2 in each group. Tests: Welch t (p), Cohen d >= 0.5 or
//     |Spearman rho| >= 0.4.
//  2. Distribution: "largest-meal share" = the biggest meal's protein / day protein
//     (mean over days with >= 2 protein meals); lower = more evenly spread.
//     Schoenfeld BJ, Aragon AA 2018, J Int Soc Sports Nutr 15:10 suggest ~0.4 g/kg
//     per meal over >= 4 meals, but note that benefits beyond TOTAL daily protein
//     are not established. So this is a PARTIAL Spearman correlation controlling for
//     protein per kg, needs >= 6 weekly buckets (df = n - 3 >= 3; own heuristic)
//     and |partial r| >= 0.4.
//  Replication: older vs newer half of the weeks when each half has >= 3 weeks per
//  group (rarely true at this sample size); otherwise the result is labelled early.
//
// Association only. Weekly PI is itself a ratio to your own 4-week norm.

enum GymProteinEngine {

    static let minWeeks = 4
    static let minWeeksDistribution = 6
    static let minLoggedDays = 4
    static let minSessionsPerWeek = 2
    static let weeksBack = 16
    static let thresholdGPerKg = 1.6

    struct Input {
        let nutrition: [GXNutritionDay]
        let weights: [GXWeight]
        let fallbackWeightKg: Double
        let pi: PerformanceIndexEngine.Result
        let now: Date
    }

    struct Week {
        let weekStart: Date
        let proteinPerKg: Double
        let largestMealShare: Double?
        let pi: Double            // percent vs norm
    }

    private static var evidence: String {
        Tr.t("Morton 2018 (BJSM); Schoenfeld & Aragon 2018 (JISSN). Logged food is usually under-reported, so real intake is likely higher.")
    }

    static func weeks(_ input: Input) -> [Week] {
        let cal = Calendar.current
        var out: [Week] = []
        for w in 0..<weeksBack {
            let lo = w * 7, hi = lo + 6
            let days = input.nutrition.filter {
                (lo...hi).contains(GymExtras.daysAgo($0.date, now: input.now)) && $0.calories > 0 && $0.protein > 0
            }
            guard days.count >= minLoggedDays else { continue }
            let sessions = input.pi.sessions.filter { (lo...hi).contains(GymExtras.daysAgo($0.date, now: input.now)) }
            guard sessions.count >= minSessionsPerWeek,
                  let piMean = GymBrainMath.mean(sessions.map(\.percent)),
                  let prot = GymBrainMath.mean(days.map(\.protein)) else { continue }
            let wts = input.weights.filter { (lo...hi).contains(GymExtras.daysAgo($0.date, now: input.now)) }.map(\.kg)
            let kg = GymBrainMath.mean(wts) ?? input.fallbackWeightKg
            guard kg > 0 else { continue }
            let shares: [Double] = days.compactMap { d in
                let meals = d.mealProteins.filter { $0 >= 5 }
                guard meals.count >= 2, let mx = meals.max(), d.protein > 0 else { return nil }
                return min(1, mx / d.protein)
            }
            let start = cal.date(byAdding: .day, value: -hi, to: cal.startOfDay(for: input.now)) ?? input.now
            out.append(Week(weekStart: start, proteinPerKg: prot / kg,
                            largestMealShare: shares.count >= 3 ? GymBrainMath.mean(shares) : nil, pi: piMean))
        }
        return out.sorted { $0.weekStart < $1.weekStart }
    }

    static func analyze(_ input: Input) -> [GymExtraInsight] {
        guard input.pi.state == .ready else {
            let have = input.pi.n
            return [
                .collecting(.proteinThreshold, have: have, need: PerformanceIndexEngine.minSessions,
                            unit: Tr.t("sessions"), evidence: evidence),
                .collecting(.proteinDistribution, have: have, need: PerformanceIndexEngine.minSessions,
                            unit: Tr.t("sessions"), evidence: evidence)
            ]
        }
        let ws = weeks(input)
        return [threshold(ws), distribution(ws)]
    }

    // MARK: 1. Threshold

    static func threshold(_ ws: [Week]) -> GymExtraInsight {
        let kind = GymExtraKind.proteinThreshold
        guard ws.count >= minWeeks else {
            return .collecting(kind, have: ws.count, need: minWeeks,
                               unit: Tr.t("weeks with food and training logged"), evidence: evidence)
        }
        let hi = ws.filter { $0.proteinPerKg >= thresholdGPerKg }
        let lo = ws.filter { $0.proteinPerKg < thresholdGPerKg }
        guard hi.count >= 2, lo.count >= 2 else {
            return .collecting(kind, have: min(hi.count, lo.count), need: 2,
                               unit: Tr.t("weeks on each side of 1.6 g/kg"), evidence: evidence)
        }
        let loPI = lo.map(\.pi), hiPI = hi.map(\.pi)
        guard let t = GymExtras.welch(loPI, hiPI),
              let hiM = GymBrainMath.mean(hiPI), let loM = GymBrainMath.mean(loPI) else {
            return .collecting(kind, have: ws.count, need: minWeeks, unit: Tr.t("weeks"), evidence: evidence)
        }
        let rho = GymBrainMath.spearman(ws.map(\.proteinPerKg), ws.map(\.pi)) ?? 0
        let diff = hiM - loM
        let obs = ws.map { GymExtras.Obs(date: $0.weekStart, value: $0.pi, inA: $0.proteinPerKg >= thresholdGPerKg) }
        let rep = GymExtras.halvesAgree(obs, overallDiff: diff)
        // Weekly buckets are few, so the effect floor alone is lenient: also require raw p < 0.05
        // and the same direction in both halves (own heuristic, tightened after a noise-only simulation).
        let strong = abs(t.d) >= GymExtras.minCohenD && abs(rho) >= GymExtras.minRho && t.p < 0.05
        let passes = strong && rep == true

        var i = GymExtraInsight(kind: kind, status: passes ? .finding : .noEffect, headline: "")
        i.n = ws.count
        i.nUnit = Tr.t("weeks")
        i.p = t.p
        i.evidence = evidence
        i.confidence = (rep == nil && ws.count < 8) ? Tr.t("Early signal")
            : GymExtras.confidence(n: ws.count, effect: max(abs(t.d), abs(rho)))
        i.detail = Tr.f("%lld weeks at or above 1.6 g/kg vs %lld below. Mean weekly PI %+.0f%% vs %+.0f%%.",
                        hi.count, lo.count, hiM, loM)
        i.noEffectText = Tr.f("No reliable link between weekly protein and your lifts yet (%lld weeks above 1.6 g/kg, %lld below).",
                              hi.count, lo.count)
        if passes {
            i.headline = diff >= 0
                ? Tr.f("Weeks with 1.6 g/kg or more protein: PI %+.0f%% vs weeks below.", abs(diff))
                : Tr.f("Weeks with 1.6 g/kg or more protein: PI %@ vs weeks below - the opposite of what usually holds, so check your logging.",
                       GymExtras.signedPct(diff))
            if diff >= 0 {
                i.suggestion = Tr.t("Aim to land at or above 1.6 g/kg most days. Logged protein is usually under-reported, so you may already be higher.")
            }
        } else {
            i.headline = i.noEffectText
        }
        return i
    }

    // MARK: 2. Distribution (partial correlation)

    static func distribution(_ ws: [Week]) -> GymExtraInsight {
        let kind = GymExtraKind.proteinDistribution
        let usable = ws.filter { $0.largestMealShare != nil }
        guard usable.count >= minWeeksDistribution else {
            return .collecting(kind, have: usable.count, need: minWeeksDistribution,
                               unit: Tr.t("weeks with meal-level protein logged"), evidence: evidence)
        }
        let share = usable.compactMap(\.largestMealShare)
        guard let pr = GymExtras.partialSpearman(share, usable.map(\.pi), controlling: usable.map(\.proteinPerKg)) else {
            // Enough weeks, but no spread to compare (e.g. every week identical): tested, nothing to find.
            var i = GymExtraInsight(kind: kind, status: .noEffect,
                                    headline: Tr.t("Your protein spread across meals barely changes from week to week, so there is nothing to compare."))
            i.n = usable.count; i.nUnit = Tr.t("weeks"); i.evidence = evidence
            return i
        }
        // r < 0: a bigger largest-meal share (lumpier) goes with lower PI = even spread goes with higher PI.
        let passes = abs(pr.r) >= GymExtras.minRho
        var i = GymExtraInsight(kind: kind, status: passes ? .finding : .noEffect, headline: "")
        i.n = usable.count
        i.nUnit = Tr.t("weeks")
        i.p = pr.p
        i.evidence = evidence
        i.confidence = Tr.t("Early signal")      // n is small by construction (weekly buckets)
        i.detail = Tr.f("Partial correlation %+.2f after controlling for total protein per kg.", pr.r)
        i.noEffectText = Tr.t("Once total protein is accounted for, how evenly you spread it across meals shows no clear link to your lifts.")
        if passes {
            i.headline = pr.r < 0
                ? Tr.t("Beyond total protein, weeks where you spread protein more evenly across meals had a higher PI.")
                : Tr.t("Beyond total protein, weeks where you ate most protein in one big meal had a higher PI.")
            if pr.r < 0 {
                i.suggestion = Tr.t("Try spreading protein over 3-5 meals of roughly 0.3-0.4 g/kg each.")
            }
        } else {
            i.headline = i.noEffectText
        }
        return i
    }
}
