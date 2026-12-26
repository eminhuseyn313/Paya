import Foundation

// MARK: - Deficit guard
//
// Question: "Am I cutting so hard that my strength is paying for it?"
//
// Weight: 7-day averaged body weight (daily weigh-ins are noisy water swings).
//   rate %BW/week = (mean of last 7 days - mean of days 21-27 ago) / mean(old) / 3.
//   Needs >= 6 weigh-ins in 28 days, >= 2 in each of those two 7-day windows and
//   >= 21 days between the first and last weigh-in (all own heuristics).
// Strength: for every lift with >= 2 sessions in BOTH the last 3 weeks and the 3
//   weeks before (days 0-20 vs 21-41), change in mean RPE-adjusted e1RM
//   (PerformanceIndexEngine.sessionE1RM). Aggregate = median across lifts; needs
//   >= 2 such lifts (own heuristic). Replication: at least 2/3 of those lifts must
//   fall (independent lifts act as the second window; own heuristic).
// Trigger: cutting (<= -0.25 %BW/week, own heuristic) AND median e1RM change
//   <= -2.5% (own heuristic; roughly twice the session-to-session noise of an
//   RPE-adjusted e1RM, (unverified)).
//
// Grounding:
//  - Helms ER, Aragon AA, Fitschen PJ 2014, J Int Soc Sports Nutr 11:20
//    "Evidence-based recommendations for natural bodybuilding contest
//    preparation: nutrition and supplementation": loss of ~0.5-1% BW/week and
//    higher protein (2.3-3.1 g/kg of lean mass) when lean and cutting.
//  - Murphy C, Koehler K 2022, Scand J Med Sci Sports (title as recalled:
//    "Energy deficiency impairs resistance training gains in lean mass but not
//    strength") (unverified): strength is usually kept in a moderate deficit, so
//    a clear strength drop is a sign the deficit may be too aggressive for you.
//  - Morton RW et al. 2018, Br J Sports Med: 1.6 g/kg/day protein breakpoint.
//  - 7700 kcal per kg of body-weight change is the common rule of thumb (it
//    overstates precision; shown as "roughly").
//
// Association only: strength can also fall from sleep, stress or a bad block.

enum GymDeficitGuardEngine {

    static let minWeighIns = 6
    static let minSpanDays = 21
    static let cutRatePct = 0.25
    static let strengthDropPct = 2.5
    static let proteinFloor = 1.6
    static let helmsFastRatePct = 1.0

    struct Input {
        let weights: [GXWeight]
        let sessions: [GXSession]
        let nutrition: [GXNutritionDay]
        let fallbackWeightKg: Double
        let now: Date
    }

    private static var evidence: String {
        Tr.t("Helms, Aragon & Fitschen 2014 (JISSN); Morton 2018 (BJSM)")
    }

    static func analyze(_ input: Input) -> GymExtraInsight {
        let kind = GymExtraKind.deficit
        let now = input.now
        let recentW = input.weights.filter { (0...27).contains(GymExtras.daysAgo($0.date, now: now)) }

        func avg(_ lo: Int, _ hi: Int) -> (mean: Double, n: Int)? {
            let v = recentW.filter { (lo...hi).contains(GymExtras.daysAgo($0.date, now: now)) }.map(\.kg)
            guard v.count >= 2, let m = GymBrainMath.mean(v) else { return nil }
            return (m, v.count)
        }
        let spanDays: Int = {
            let ds = recentW.map(\.date)
            guard let a = ds.min(), let b = ds.max() else { return 0 }
            return Int(b.timeIntervalSince(a) / GymExtras.day)
        }()
        guard recentW.count >= minWeighIns, spanDays >= minSpanDays,
              let w0 = avg(0, 6), let w3 = avg(21, 27), w3.mean > 0 else {
            return .collecting(kind, have: recentW.count, need: minWeighIns,
                               unit: Tr.t("weigh-ins over 3+ weeks"), evidence: evidence)
        }

        let ratePct = (w0.mean - w3.mean) / w3.mean / 3.0 * 100.0   // negative = losing
        let nWeigh = recentW.count

        guard ratePct <= -cutRatePct else {
            var i = GymExtraInsight(kind: kind, status: .noEffect,
                                    headline: Tr.f("You are not in a cut (weight trend %+.1f%% per week), so there is no deficit to guard.", ratePct))
            i.n = nWeigh; i.nUnit = Tr.t("weigh-ins"); i.evidence = evidence
            return i
        }

        // Strength change per lift (RPE-adjusted e1RM, mean of session values).
        var perLift: [String: (recent: [Double], prior: [Double])] = [:]
        for s in input.sessions {
            let d = GymExtras.daysAgo(s.date, now: now)
            guard (0...41).contains(d) else { continue }
            for l in s.lifts {
                let li = PerformanceIndexEngine.LiftInput(
                    name: l.name,
                    sets: l.sets.map { PerformanceIndexEngine.SetInput(weightKg: $0.weightKg, reps: $0.reps, rpe: $0.rpe) })
                guard let e = PerformanceIndexEngine.sessionE1RM(li) else { continue }
                if d <= 20 { perLift[l.name, default: ([], [])].recent.append(e) }
                else { perLift[l.name, default: ([], [])].prior.append(e) }
            }
        }
        var changes: [Double] = []
        var nSessions = 0
        for (_, v) in perLift where v.recent.count >= 2 && v.prior.count >= 2 {
            guard let r = GymBrainMath.mean(v.recent), let p = GymBrainMath.mean(v.prior), p > 0 else { continue }
            changes.append((r / p - 1) * 100)
            nSessions += v.recent.count + v.prior.count
        }
        guard changes.count >= 2, let median = GymBrainMath.median(changes) else {
            return .collecting(kind, have: changes.count, need: 2, unit: Tr.t("lifts with 2+ sessions in each of the last two 3-week blocks"),
                               evidence: evidence)
        }
        let falling = changes.filter { $0 < 0 }.count
        let replicated = Double(falling) / Double(changes.count) >= 2.0 / 3.0

        let proteinPerKg = recentProteinPerKg(input)
        let kcalPerDay = ratePct / 100 * w0.mean * 7700 / 7      // negative

        var i = GymExtraInsight(kind: kind, status: .noEffect, headline: "")
        i.n = nSessions
        i.nUnit = Tr.t("lift sessions")
        i.evidence = evidence
        i.confidence = GymExtras.confidence(n: nSessions, effect: min(1, abs(median) / 10))
        i.detail = Tr.f("Body weight %+.1f%% per week (7-day averages, %lld weigh-ins) - roughly %lld kcal per day below maintenance. Lifts used: %lld.",
                        ratePct, nWeigh, Int(abs(kcalPerDay).rounded()), changes.count)

        if median <= -strengthDropPct && replicated {
            i.status = .finding
            i.headline = Tr.f("Your e1RMs are down %.1f%% over 3 weeks while you lose %.1f%% of body weight per week.",
                              abs(median), abs(ratePct))
            var tips: [String] = []
            if abs(ratePct) > helmsFastRatePct {
                tips.append(Tr.t("Slow the cut: 0.5-1% of body weight per week is the usual range for keeping strength."))
            } else {
                tips.append(Tr.t("Consider slowing the cut a little or adding a maintenance week."))
            }
            if let ppk = proteinPerKg, ppk < proteinFloor {
                tips.append(Tr.f("Raise protein: you average %.1f g/kg, the usual floor is 1.6 g/kg (more when lean and cutting).", ppk))
            } else if proteinPerKg != nil {
                tips.append(Tr.t("Keep protein high (it is above 1.6 g/kg now); more helps when you are lean."))
            }
            i.suggestion = tips.joined(separator: " ")
            i.noEffectText = Tr.f("Strength is holding (%+.1f%%) while you lose %.1f%% per week.", median, abs(ratePct))
        } else {
            i.headline = Tr.f("Strength is holding (%+.1f%% over 3 weeks) while you lose %.1f%% of body weight per week.",
                              median, abs(ratePct))
            i.noEffectText = i.headline
        }
        return i
    }

    private static func recentProteinPerKg(_ input: Input) -> Double? {
        let days = input.nutrition.filter {
            GymExtras.daysAgo($0.date, now: input.now) <= 20 && $0.calories > 0 && $0.protein > 0
        }
        guard days.count >= 7, let m = GymBrainMath.mean(days.map(\.protein)) else { return nil }
        let w = GymBrainMath.mean(input.weights.filter { GymExtras.daysAgo($0.date, now: input.now) <= 20 }.map(\.kg))
            ?? input.fallbackWeightKg
        return w > 0 ? m / w : nil
    }
}
