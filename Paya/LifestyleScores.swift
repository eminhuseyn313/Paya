import Foundation

// MARK: - Sleep & Lifestyle composite scores
//
// Three 0-100 read-outs shown at the top of the lifestyle sheet. They are DESCRIPTIVE: each
// one summarises what the user's own logs say right now, they do not predict anything and
// they never change ReadinessEngine or any plan. Every weight below is this app's own
// heuristic unless a source is named; missing inputs drop out and the remaining weights are
// re-normalised (a score needs a minimum number of inputs, otherwise it says "collecting").

struct LifestyleScore {
    struct Part: Identifiable {
        var id: String { name }
        let name: String
        let detail: String
        let fraction: Double      // 0...1
        let weightPct: Int
    }
    var value: Int?
    var parts: [Part] = []
    var note: String?
    var modifier = 0              // Sleep-Debt Impact only: suggested load change in %
}

enum LifestyleScores {

    private static func clamp(_ x: Double) -> Double { min(1, max(0, x)) }
    private static func r0(_ x: Double) -> Int { Int(x.rounded()) }

    private static func combine(_ parts: [(LifestyleScore.Part, Double)], minParts: Int) -> LifestyleScore {
        guard parts.count >= minParts else {
            return LifestyleScore(value: nil, parts: parts.map(\.0), note: nil)
        }
        let wSum = parts.reduce(0) { $0 + $1.1 }
        let v = parts.reduce(0) { $0 + $1.0.fraction * $1.1 } / wSum
        return LifestyleScore(value: r0(v * 100), parts: parts.map(\.0), note: nil)
    }

    // MARK: Fuel Readiness
    //
    // Weights (own heuristic): yesterday's calories 25, protein per meal 15, carbs around
    // training 15, hydration 15, caffeine after 2 pm 10, hours since last meal 10, glucose
    // variability 10. Anchors that do have a source:
    //  - protein per meal target = 0.4 g/kg (clamped 20-40 g), Schoenfeld & Aragon 2018,
    //    J Int Soc Sports Nutr.
    //  - carbs around training target 0.4 g/kg inside [-3 h, +2 h] of the session (own
    //    heuristic, in the spirit of the ISSN nutrient-timing position stand, Kerksick 2017).
    //  - glucose: CV <= 36% is the consensus "stable" limit (Danne 2017, Diabetes Care);
    //    the score is full marks at <= 20% and zero at >= 50% (own heuristic slope).
    //  - caffeine: 100 mg after 14:00 = zero marks (own heuristic; caffeine 6 h before bed
    //    cut sleep time in Drake 2013, J Clin Sleep Med).

    static func fuelReadiness(_ ds: LifestyleDataset) -> LifestyleScore {
        var parts: [(LifestyleScore.Part, Double)] = []
        let yesterday = ds.day(ds.shifted(ds.today, by: -1))

        if let y = yesterday, let kcal = y.kcal, let target = y.kcalTarget, target > 0 {
            let r = kcal / target
            let f = clamp(r < 1 ? 1 - (1 - r) / 0.4 : 1 - (r - 1) / 0.6)
            parts.append((.init(name: Tr.t("Yesterday's calories"), detail: Tr.f("%lld of %lld kcal", r0(kcal), r0(target)), fraction: f, weightPct: 25), 25))
        }
        if let y = yesterday {
            let mealTarget = min(40, max(20, ds.weightKg * 0.4))
            let main = y.meals.filter { $0.kcal >= 250 }
            if main.count >= 2 {
                let f = GymBrainMath.mean(main.map { clamp($0.protein / mealTarget) }) ?? 0
                parts.append((.init(name: Tr.t("Protein per meal"), detail: Tr.f("target about %lld g per meal", r0(mealTarget)), fraction: f, weightPct: 15), 15))
            }
        }
        let recentSession = ds.sessions.filter { $0.start >= ds.shifted(ds.today, by: -1) && $0.carbsWindowG != nil }.max { $0.start < $1.start }
        if let s = recentSession, let carbs = s.carbsWindowG {
            let target = max(20, ds.weightKg * 0.4)
            parts.append((.init(name: Tr.t("Carbs around training"), detail: Tr.f("%lld g near your last session", r0(carbs)), fraction: clamp(carbs / target), weightPct: 15), 15))
        }
        if let y = yesterday, let ml = y.waterMl, ds.hydrationTargetMl > 0 {
            parts.append((.init(name: "Hydration", detail: Tr.f("%lld of %lld ml", r0(ml), r0(ds.hydrationTargetMl)), fraction: clamp(ml / ds.hydrationTargetMl), weightPct: 15), 15))
        }
        if let y = yesterday, y.drinkLogged {
            parts.append((.init(name: Tr.t("Caffeine after 2 pm"), detail: Tr.f("%lld mg yesterday", r0(y.caffeineLateMg)), fraction: clamp(1 - y.caffeineLateMg / 100), weightPct: 10), 10))
        }
        let lastMeal = (ds.day(ds.today)?.meals ?? []).map(\.at).max() ?? (yesterday?.meals ?? []).map(\.at).max()
        if let lm = lastMeal {
            let hours = max(0, ds.now.timeIntervalSince(lm) / 3600)
            let f = hours <= 4 ? 1.0 : (hours >= 10 ? 0.3 : 1 - (hours - 4) / 6 * 0.7)
            parts.append((.init(name: Tr.t("Hours since last meal"), detail: Tr.f("%lld h ago", r0(hours)), fraction: f, weightPct: 10), 10))
        }
        if let cv = yesterday?.glucoseCV {
            let f = cv <= 20 ? 1.0 : (cv >= 50 ? 0.0 : (50 - cv) / 30)
            parts.append((.init(name: Tr.t("Glucose steadiness"), detail: Tr.f("variability %lld%%", r0(cv)), fraction: f, weightPct: 10), 10))
        }
        var s = combine(parts, minParts: 3)
        if s.value != nil {
            s.note = Tr.t("A fasted morning lowers the meal-timing part on purpose. Unlogged items are left out, not counted as zero.")
        } else {
            s.note = Tr.f("Needs at least 3 of 7 inputs from yesterday's logs (%lld so far).", parts.count)
        }
        return s
    }

    // MARK: Sleep-Debt Impact (from the Sleep debt insight)

    static func sleepDebtImpact(_ ds: LifestyleDataset, insight: LifestyleInsight) -> LifestyleScore {
        var s = LifestyleScore()
        var parts: [LifestyleScore.Part] = []
        if let need = insight.extras["need"], let debt = insight.extras["debtNow"] {
            parts.append(.init(name: Tr.t("Sleep debt, last 5 nights"),
                               detail: Tr.f("%@ h short of your %@ h need", String(format: "%.1f", debt), String(format: "%.1f", need)),
                               fraction: clamp(1 - debt / 8), weightPct: 0))
        }
        s.parts = parts
        switch insight.state {
        case .surfaced:
            let pct = LifestyleInsightsEngine.sleepDebtPercent(extras: insight.extras)
            s.value = pct ?? 100
            s.modifier = LifestyleInsightsEngine.loadModifier(percent: pct)
            s.note = LifestyleInsightsEngine.loadAdvice(extras: insight.extras)
        case .noEffect:
            s.value = 100
            s.note = Tr.t("No measurable effect of sleep debt on your lifts so far, so no change is suggested.")
        case .collecting(let have, let need, _):
            s.note = Tr.f("Collecting data (%lld of %lld sessions) to learn how sleep debt affects your lifts.", have, need)
        case .notApplicable(let m):
            s.note = m
        }
        return s
    }

    // MARK: Habit Momentum
    //
    // Weights (own heuristic): 14-day logging consistency 40, workouts vs plan 25, bedtime
    // regularity 20, recovery after a miss 15.
    //  - Consistency: each of the last 14 complete days scores meal 0.5 + drink 0.25 +
    //    check-in 0.25; day weights rise linearly 1..14 so recent days count more.
    //  - Workouts: distinct training days in 14 days / (planned weekdays x 2), capped at 1.
    //  - Regularity: SD of sleep-onset clock time over the last 14 nights, 0 marks at >= 90
    //    min (own heuristic; irregular timing and health: Phillips 2017, Sci Rep - not a
    //    Sleep Regularity Index computation).
    //  - Recovery after a miss: average length of unlogged runs in the last 60 days; one
    //    missed day = full marks, 5+ days = zero (Lally 2010: a single miss did not hurt
    //    habit formation, so quick restarts are what is rewarded).

    static func habitMomentum(_ ds: LifestyleDataset) -> LifestyleScore {
        let cal = Calendar.current
        var parts: [(LifestyleScore.Part, Double)] = []
        guard ds.historySpanDays >= 7 else {
            return LifestyleScore(value: nil, parts: [], note: Tr.f("Collecting data (%lld of 7 days).", ds.historySpanDays))
        }

        var wSum = 0.0, sSum = 0.0
        for i in 1...14 {
            let d = ds.day(ds.shifted(ds.today, by: -(15 - i)))
            let s = (d.map { ($0.mealCount > 0 ? 0.5 : 0) + ($0.drinkLogged ? 0.25 : 0) + ($0.checkedIn ? 0.25 : 0) }) ?? 0
            wSum += Double(i); sSum += Double(i) * s
        }
        parts.append((.init(name: Tr.t("Logging, last 14 days"), detail: Tr.f("%lld%% weighted toward recent days", r0(sSum / wSum * 100)), fraction: sSum / wSum, weightPct: 40), 40))

        let planned = ds.trainingWeekdays.count * 2
        if planned > 0 {
            let from = ds.shifted(ds.today, by: -14)
            let done = Set(ds.sessions.filter { $0.start >= from }.map { cal.startOfDay(for: $0.start) }).count
            parts.append((.init(name: Tr.t("Workouts vs plan"), detail: Tr.f("%lld of %lld planned", done, planned), fraction: clamp(Double(done) / Double(planned)), weightPct: 25), 25))
        }

        let onsets = ds.completeDays.filter { $0.date >= ds.shifted(ds.today, by: -14) }
            .compactMap { $0.bedtime.map(LifestyleStats.minutesAfterNoon) }
        if onsets.count >= 7, let sd = GymBrainMath.sd(onsets) {
            parts.append((.init(name: Tr.t("Bedtime regularity"), detail: Tr.f("bedtime varies by about %lld min", r0(sd)), fraction: clamp(1 - sd / 90), weightPct: 20), 20))
        }

        // runs of unlogged days that ended with a return to logging
        var runs: [Int] = []
        var run = 0
        var seenLogged = false
        for k in stride(from: 60, through: 1, by: -1) {
            let logged = ds.day(ds.shifted(ds.today, by: -k))?.logged ?? false
            if logged { if seenLogged && run > 0 { runs.append(run) }; run = 0; seenLogged = true } else if seenLogged { run += 1 }
        }
        let avg = runs.isEmpty ? 1.0 : Double(runs.reduce(0, +)) / Double(runs.count)
        parts.append((.init(name: Tr.t("Bounce-back after a miss"),
                            detail: runs.isEmpty ? Tr.t("no gaps in 60 days") : Tr.f("gaps last %@ days on average", String(format: "%.1f", avg)),
                            fraction: clamp(1 - (avg - 1) / 4), weightPct: 15), 15))

        var s = combine(parts, minParts: 2)
        s.note = Tr.t("Describes the last two weeks of logging. A missed day is not a failure - quick restarts raise this score.")
        return s
    }
}
