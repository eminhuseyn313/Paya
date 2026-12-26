import Foundation

// MARK: - Sleep & Lifestyle insight engines (pure)
//
// Nine pre-registered questions about the user's own data. Each engine returns a `Draft`
// (its outcomes, the progress toward testability, and how to word the result); the runner
// at the bottom applies the shared gates in LifestyleStats (sample, effect size, BH FDR
// over the whole shortlist, replication in two windows) and produces `LifestyleInsight`s.
//
// All of this is association in one person's data, never proof of cause. Where a number
// is this app's own heuristic (not from a paper) the comment says "own heuristic".

enum LifestyleKind: String, CaseIterable, Identifiable {
    case cravings, alcohol, sleepDebt, lateTraining, daylight, stress, eveningIntake, neat, habit
    var id: String { rawValue }

    var title: String {
        switch self {
        case .cravings:      return Tr.t("Short-night cravings")
        case .alcohol:       return Tr.t("Alcohol and recovery")
        case .sleepDebt:     return Tr.t("Sleep debt and training")
        case .lateTraining:  return Tr.t("Late hard training and sleep")
        case .daylight:      return Tr.t("Morning daylight and sleep")
        case .stress:        return Tr.t("Stress days")
        case .eveningIntake: return Tr.t("Evening eating and the scale")
        case .neat:          return Tr.t("Steps while eating less")
        case .habit:         return Tr.t("Logging gaps")
        }
    }

    var icon: String {
        switch self {
        case .cravings:      return "fork.knife"
        case .alcohol:       return "wineglass.fill"
        case .sleepDebt:     return "bed.double.fill"
        case .lateTraining:  return "moon.stars.fill"
        case .daylight:      return "sun.max.fill"
        case .stress:        return "bolt.heart.fill"
        case .eveningIntake: return "scalemass.fill"
        case .neat:          return "figure.walk"
        case .habit:         return "calendar.badge.exclamationmark"
        }
    }

    /// Where the question comes from (shown under every insight).
    var source: String {
        switch self {
        case .cravings:      return "Al Khatib 2017, Eur J Clin Nutr (meta-analysis); Greer 2013, Nat Commun"
        case .alcohol:       return "Pietila 2018, JMIR Ment Health; Ebrahim 2013, Alcohol Clin Exp Res"
        case .sleepDebt:     return "Knowles 2018, J Sci Med Sport; Reilly & Piercy 1994, Ergonomics"
        case .lateTraining:  return "Stutz 2019, Sports Med (meta-analysis)"
        case .daylight:      return "Wams 2017, Sleep; Figueiro (circadian light research)"
        case .stress:        return "Epel 2001, Psychoneuroendocrinology; Adam & Epel 2007, Physiol Behav"
        case .eveningIntake: return "Garaulet 2013, Int J Obes (meal timing)"
        case .neat:          return "Rosenbaum & Leibel 2010, Int J Obes; Hall 2012, Lancet"
        case .habit:         return "Lally 2010, Eur J Soc Psychol (habit formation)"
        }
    }
}

struct LifestyleOutcome: Identifiable {
    let id: String
    let label: String
    var sentence: String
    var test: LifestyleStats.Test?
    var expectedSign = 0          // +1 / -1 = only this direction counts as a finding; 0 = either
    var minExposed = LifestyleStats.minPerArm
    var q = 1.0
    var surfaced = false
}

struct LifestyleExperimentSpec {
    let title: String
    let metric: ExperimentMetric
    let notes: String
}

struct LifestyleAction {
    let title: String
    let lines: [String]
    let experiment: LifestyleExperimentSpec?
}

struct LifestyleInsight: Identifiable {
    enum State {
        case collecting(have: Int, need: Int, unit: String)
        case notApplicable(String)
        case noEffect
        case surfaced
    }
    let kind: LifestyleKind
    var id: String { kind.rawValue }
    var state: State
    var headline: String?
    var details: [String] = []
    var n = 0
    var confidence: String?
    var action: LifestyleAction?
    var caveat: String
    var magnitude = 0.0           // |effect| of the strongest surfaced outcome (for ranking)
    var extras: [String: Double] = [:]
    var surfacedOutcomes: [LifestyleOutcome] = []

    var isSurfaced: Bool { if case .surfaced = state { return true } else { return false } }
}

enum LifestyleInsightsEngine {

    struct Composed {
        var headline: String
        var details: [String] = []
        var action: LifestyleAction?
    }

    struct Draft {
        let kind: LifestyleKind
        var progress: (have: Int, need: Int, unit: String)
        var notApplicable: String? = nil
        var outcomes: [LifestyleOutcome]
        var caveat: String
        var extras: [String: Double] = [:]
        var idleAction: LifestyleAction? = nil
        var compose: ([LifestyleOutcome]) -> Composed
    }

    typealias Point = LifestyleStats.Point

    // MARK: Runner

    static func analyze(_ ds: LifestyleDataset) -> [LifestyleInsight] {
        var drafts: [Draft] = [
            cravings(ds), alcohol(ds), sleepDebt(ds), lateTraining(ds), daylight(ds),
            stress(ds), eveningIntake(ds), neat(ds), habit(ds)
        ]

        // One BH family: every outcome of every insight, untestable ones with p = 1.
        var ps: [Double] = []
        for d in drafts {
            for o in d.outcomes {
                if let t = o.test, LifestyleStats.sampleOK(t, minExposed: o.minExposed) { ps.append(t.p) } else { ps.append(1) }
            }
        }
        let qs = GymBrainMath.benjaminiHochberg(ps)
        var idx = 0
        for di in drafts.indices {
            for oi in drafts[di].outcomes.indices {
                var o = drafts[di].outcomes[oi]
                o.q = qs[idx]; idx += 1
                if let t = o.test, LifestyleStats.sampleOK(t, minExposed: o.minExposed),
                   abs(t.effect) >= t.effectFloor,
                   o.q <= LifestyleStats.fdrQ,
                   t.replication != .fails,
                   o.expectedSign == 0 || t.effect * Double(o.expectedSign) > 0 {
                    o.surfaced = true
                }
                drafts[di].outcomes[oi] = o
            }
        }

        return drafts.map { d in
            let surfaced = d.outcomes.filter(\.surfaced)
            let testable = d.outcomes.contains { o in
                guard let t = o.test else { return false }
                return LifestyleStats.sampleOK(t, minExposed: o.minExposed)
            }
            var ins = LifestyleInsight(kind: d.kind, state: .noEffect, caveat: d.caveat)
            ins.extras = d.extras
            ins.n = d.outcomes.compactMap { $0.test?.n }.max() ?? 0
            if let na = d.notApplicable {
                ins.state = .notApplicable(na)
            } else if !testable {
                ins.state = .collecting(have: d.progress.have, need: d.progress.need, unit: d.progress.unit)
            } else if surfaced.isEmpty {
                ins.state = .noEffect
                ins.action = d.idleAction
            } else {
                let c = d.compose(surfaced)
                ins.state = .surfaced
                ins.headline = c.headline
                ins.details = c.details
                ins.action = c.action
                ins.surfacedOutcomes = surfaced
                let best = surfaced.max { abs($0.test!.effect) < abs($1.test!.effect) }!.test!
                ins.n = best.n
                ins.magnitude = abs(best.effect)
                ins.confidence = LifestyleStats.confidence(best)
            }
            return ins
        }
    }

    // MARK: Helpers

    private static func series(_ ds: LifestyleDataset, rolling: Bool = true, weekday: Bool = true,
                               _ kp: (LifestyleDay) -> Double?) -> [Date: Double] {
        let pts: [Point] = ds.sortedDays.compactMap { d in kp(d).map { (date: d.date, value: $0) } }
        return LifestyleStats.lookup(LifestyleStats.detrend(pts, rolling: rolling, weekday: weekday))
    }

    private static func outcome(_ id: String, _ label: String, _ test: LifestyleStats.Test?, sign: Int = 0,
                                minExposed: Int = LifestyleStats.minPerArm,
                                _ sentence: (LifestyleStats.Test) -> String) -> LifestyleOutcome {
        LifestyleOutcome(id: id, label: Tr.t(label), sentence: test.map(sentence) ?? "", test: test,
                         expectedSign: sign, minExposed: minExposed)
    }

    private static func h1(_ x: Double) -> String { String(format: "%.1f", x) }
    private static func r0(_ x: Double) -> Int { Int(x.rounded()) }

    // MARK: 1. Short-night cravings tax
    //
    // Nights below a personal threshold vs the next day's total kcal. Threshold: 6.5 h
    // (own heuristic - a "short" night; the sleep-restriction trials behind Al Khatib 2017
    // use shorter, lab-imposed restriction, so this is a milder, free-living version).
    // If more than 60% of the user's nights fall below 6.5 h the threshold drops to their
    // own lower quartile (floor 5 h) so the two arms stay comparable (own heuristic).
    // Snack kcal is shown as a descriptive extra, not as a separate test.
    // The protein-first snack plan draws on protein's satiety effect (Leidy 2015, Am J Clin
    // Nutr; details from memory, unverified).

    static func personalSleepThreshold(_ ds: LifestyleDataset) -> Double {
        let sleeps = ds.sortedDays.compactMap(\.sleepH)
        guard sleeps.count >= 14 else { return 6.5 }
        let shortFraction = Double(sleeps.filter { $0 < 6.5 }.count) / Double(sleeps.count)
        if shortFraction > 0.6, let p25 = LifestyleStats.percentile(sleeps, 0.25) { return max(5.0, min(6.5, p25)) }
        return 6.5
    }

    static func cravings(_ ds: LifestyleDataset) -> Draft {
        let thr = personalSleepThreshold(ds)
        let kcal = series(ds) { $0.kcal }
        var exposed: [Point] = [], control: [Point] = []
        var rawShort = 0, rawNormal = 0
        var snackShort: [Double] = [], snackNormal: [Double] = []
        for d in ds.completeDays {
            guard let s = d.sleepH, d.kcal != nil else { continue }
            let short = s < thr
            if short { rawShort += 1 } else { rawNormal += 1 }
            if let sn = d.snackKcal { if short { snackShort.append(sn) } else { snackNormal.append(sn) } }
            if let v = kcal[d.date] { if short { exposed.append((d.date, v)) } else { control.append((d.date, v)) } }
        }
        let test = LifestyleStats.twoGroup(exposed: exposed, control: control)
        let thrText = h1(thr)
        let o = outcome("kcal", "Next-day calories", test, sign: 1) { t in
            t.meanDiff >= 0
                ? Tr.f("After nights under %@ h you ate about %lld kcal more the next day than your usual.", thrText, r0(abs(t.meanDiff)))
                : Tr.f("After nights under %@ h you ate about %lld kcal less the next day than your usual.", thrText, r0(abs(t.meanDiff)))
        }
        var extras = ["threshold": thr]
        if snackShort.count >= 5, snackNormal.count >= 5,
           let a = GymBrainMath.mean(snackShort), let b = GymBrainMath.mean(snackNormal) { extras["snackShort"] = a; extras["snackNormal"] = b }
        let plan = LifestyleAction(
            title: Tr.t("Protein-first snack plan"),
            lines: [
                Tr.f("Decide tonight: if you sleep under %@ h, your first snack tomorrow is protein - about 25 g (Greek yogurt, eggs, cottage cheese or a shake).", thrText),
                Tr.t("Have it before anything sweet or starchy, and a glass of water with it."),
                Tr.t("You do not need to eat less. The aim is only to put protein first.")
            ],
            experiment: LifestyleExperimentSpec(
                title: Tr.t("Protect the 7-hour night (7 days)"),
                metric: .sleepHours,
                notes: Tr.t("Aim for 7 hours asleep for 7 nights in a row, then compare next-day calories with your usual.")))
        return Draft(
            kind: .cravings,
            progress: (min(rawShort, rawNormal), LifestyleStats.minPerArm, rawShort < rawNormal ? Tr.t("short nights") : Tr.t("longer nights")),
            outcomes: [o],
            caveat: Tr.t("Calories come from your food log; days that look partly logged (under 800 kcal or one meal) are left out."),
            extras: extras,
            compose: { surfaced in
                var details: [String] = []
                if let a = extras["snackShort"], let b = extras["snackNormal"] {
                    details.append(Tr.f("Snack calories: about %lld kcal after short nights vs %lld kcal after longer ones.", r0(a), r0(b)))
                }
                return Composed(headline: surfaced[0].sentence, details: details, action: plan)
            })
    }

    // MARK: 2. Alcohol dose and lag
    //
    // Exposure = a day tagged "alcohol". Control = days you logged anything but did not tag
    // alcohol (and where the day before was not an alcohol day). Outcomes at day +1 and +2:
    // HRV, resting HR, plus REM at +1 (Pietila 2018 saw lower HRV and poorer sleep after
    // heavy drinking nights in a free-living sample; Ebrahim 2013 for the sleep-stage
    // effects). Only the expected direction counts. Dose: if the user records a drink
    // count, Spearman of drinks vs next-morning HRV deviation (>= 14 counted days).

    static func alcohol(_ ds: LifestyleDataset) -> Draft {
        let cal = Calendar.current
        let hrv = series(ds) { $0.hrv }
        let rem = series(ds) { $0.remH }
        let rhr = series(ds) { $0.rhr }
        let days = ds.sortedDays
        let exposedDays = days.filter { $0.alcohol == true && $0.date < ds.today }
        let controlDays = days.filter { d in
            guard d.engaged, d.alcohol != true, d.date < ds.today else { return false }
            return ds.day(ds.shifted(d.date, by: -1))?.alcohol != true
        }
        func points(_ map: [Date: Double], lag: Int, from list: [LifestyleDay]) -> [Point] {
            list.compactMap { d in
                guard let v = map[ds.shifted(d.date, by: lag)] else { return nil }
                return (d.date, v)
            }
        }
        func t(_ map: [Date: Double], _ lag: Int) -> LifestyleStats.Test? {
            LifestyleStats.twoGroup(exposed: points(map, lag: lag, from: exposedDays),
                                    control: points(map, lag: lag, from: controlDays))
        }
        let hrv1 = t(hrv, 1), hrv2 = t(hrv, 2), rem1 = t(rem, 1), rhr1 = t(rhr, 1), rhr2 = t(rhr, 2)

        // Dose
        var dose: LifestyleStats.Test? = nil
        let counted = exposedDays.compactMap { d -> (date: Date, x: Double, y: Double)? in
            guard let n = d.alcoholDrinks, let v = hrv[ds.shifted(d.date, by: 1)] else { return nil }
            return (d.date, Double(n), v)
        }
        if counted.count >= LifestyleStats.minPairs { dose = LifestyleStats.correlation(counted) }

        let outcomes: [LifestyleOutcome] = [
            outcome("hrv1", "HRV, next morning", hrv1, sign: -1) { Tr.f("The morning after alcohol your heart rate variability runs about %lld ms lower than your usual.", r0(abs($0.meanDiff))) },
            outcome("hrv2", "HRV, two days later", hrv2, sign: -1) { Tr.f("Two days after, your heart rate variability is still about %lld ms lower.", r0(abs($0.meanDiff))) },
            outcome("rem1", "REM sleep, next night", rem1, sign: -1) { Tr.f("REM sleep the night after drinking is about %lld min shorter than usual.", r0(abs($0.meanDiff) * 60)) },
            outcome("rhr1", "Resting heart rate, next morning", rhr1, sign: 1) { Tr.f("Your resting heart rate the next morning is about %@ bpm higher than usual.", h1(abs($0.meanDiff))) },
            outcome("rhr2", "Resting heart rate, two days later", rhr2, sign: 1) { Tr.f("Two days after, your resting heart rate is still about %@ bpm higher.", h1(abs($0.meanDiff))) },
            outcome("dose", "Drinks and HRV", dose, sign: -1) { t in
                Tr.f("More drinks went with a bigger drop in heart rate variability the next morning (about %@ ms per extra drink).", h1(abs(t.slope ?? 0)))
            }
        ]
        _ = cal
        var extras: [String: Double] = [:]
        if let h = hrv1 { extras["hrv1"] = h.meanDiff }
        if let h = hrv2 { extras["hrv2"] = h.meanDiff }
        if let r = rhr1 { extras["rhr1"] = r.meanDiff }
        let limiting = exposedDays.count <= controlDays.count
        return Draft(
            kind: .alcohol,
            progress: (min(exposedDays.count, controlDays.count), LifestyleStats.minPerArm,
                       limiting ? Tr.t("alcohol days") : Tr.t("alcohol-free logged days")),
            outcomes: outcomes,
            caveat: Tr.t("Alcohol days come from your own tags. A day you drank but did not tag counts as alcohol-free, which can only hide an effect."),
            extras: extras,
            compose: { surfaced in
                let ordered = ["hrv1", "rhr1", "rem1", "hrv2", "rhr2", "dose"].compactMap { id in surfaced.first { $0.id == id } }
                var details = ordered.dropFirst().map(\.sentence)
                details.append(Tr.t("Your recovery score is not changed. This only sets an expectation for the next days."))
                return Composed(
                    headline: ordered.first?.sentence ?? surfaced[0].sentence,
                    details: details,
                    action: LifestyleAction(
                        title: Tr.t("Try a dry month"),
                        lines: [Tr.t("Try 30 days without alcohol. Then see if your sleep and heart rate change.")],
                        experiment: LifestyleExperimentSpec(
                            title: Tr.t("30-day alcohol-free month"),
                            metric: .sleepHours,
                            notes: Tr.t("No alcohol for 30 days. Then compare your sleep and heart rate with the month before."))))
            })
    }

    // MARK: 3. Sleep debt and training
    //
    // Debt = sum over the last 5 nights of max(0, need - slept). The 5-night window sits in
    // the middle of the 3-7 night range and matches RecoveryPerformanceEngine. Need is the
    // user's 75th-percentile night over the last 60 nights, clamped 7-9 h (own heuristic;
    // 8 h if there is not enough data). Outcomes: Performance Index (negative expected) and
    // mean set RPE (positive expected: the same load feels harder), both against the
    // detrended debt. Sleep restriction hurting strength / performance: Knowles 2018;
    // total sleep deprivation and maximal lifts: Reilly & Piercy 1994.
    // % of normal performance = 100 + slope x current (detrended) debt; clamped 75-105.
    // Load modifier bands (-5% at <= 95%, -10% at <= 90%) are own heuristics, advice only.

    static let debtNights = 5

    static func sleepNeed(_ ds: LifestyleDataset) -> Double {
        let s = ds.sortedDays.suffix(60).compactMap(\.sleepH)
        guard s.count >= 14, let p = LifestyleStats.percentile(Array(s), 0.75) else { return 8.0 }
        return min(9.0, max(7.0, p))
    }

    static func debt(_ ds: LifestyleDataset, endingOn day: Date, need: Double, nights: Int = debtNights) -> Double? {
        var sum = 0.0, have = 0
        for k in 0..<nights {
            if let s = ds.day(ds.shifted(day, by: -k))?.sleepH { sum += max(0, need - s); have += 1 }
        }
        guard have >= nights - 1 else { return nil }
        return sum
    }

    static func sleepDebt(_ ds: LifestyleDataset) -> Draft {
        let need = sleepNeed(ds)
        let debtPts: [Point] = ds.sortedDays.compactMap { d in
            debt(ds, endingOn: d.date, need: need).map { (date: d.date, value: $0) }
        }
        let debtDet = LifestyleStats.lookup(LifestyleStats.detrend(debtPts))
        let cal = Calendar.current

        var piPairs: [(date: Date, x: Double, y: Double)] = []
        for s in ds.sessions {
            guard let pi = s.pi, let x = debtDet[cal.startOfDay(for: s.start)] else { continue }
            piPairs.append((s.start, x, (pi - 1) * 100))
        }
        let rpePts: [Point] = ds.sessions.compactMap { s in s.meanRPE.map { (date: s.start, value: $0) } }
        let rpeDet = LifestyleStats.lookup(LifestyleStats.detrend(rpePts, rolling: true, weekday: false))
        // Session-level lookup would collapse two sessions on one day; the last one wins.
        var rpePairs: [(date: Date, x: Double, y: Double)] = []
        var seen = Set<Date>()
        for s in ds.sessions.sorted(by: { $0.start > $1.start }) {
            let k = cal.startOfDay(for: s.start)
            guard !seen.contains(k), let y = rpeDet[k], let x = debtDet[k] else { continue }
            seen.insert(k); rpePairs.append((s.start, x, y))
        }
        let piTest = LifestyleStats.correlation(piPairs)
        let rpeTest = LifestyleStats.correlation(rpePairs)

        var extras: [String: Double] = ["need": need]
        if let cur = debt(ds, endingOn: ds.today, need: need) { extras["debtNow"] = cur }
        if let res = debtDet[ds.today] { extras["debtNowRes"] = res }
        if let s = piTest?.slope { extras["slope"] = s }

        let outcomes: [LifestyleOutcome] = [
            outcome("pi", "Performance Index", piTest, sign: -1) { _ in
                Tr.t("After nights with more sleep debt than usual your lifts come in lower than your own norm.")
            },
            outcome("rpe", "Effort (RPE)", rpeTest, sign: 1) { _ in
                Tr.t("With more sleep debt than usual, your sets feel harder for the same training.")
            }
        ]
        return Draft(
            kind: .sleepDebt,
            progress: (max(piPairs.count, rpePairs.count), LifestyleStats.minPairs, Tr.t("sessions with sleep data")),
            outcomes: outcomes,
            caveat: Tr.t("Compared with your own recent normal: a long-running shortfall is already part of your normal, so only extra debt shows up here."),
            extras: extras,
            compose: { surfaced in
                var details = surfaced.dropFirst().map(\.sentence)
                if let pct = sleepDebtPercent(extras: extras) {
                    details.append(Tr.f("Right now: about %lld%% of your normal performance expected.", pct))
                }
                return Composed(headline: surfaced[0].sentence, details: details,
                                action: LifestyleAction(title: Tr.t("Suggested load"), lines: [loadAdvice(extras: extras)], experiment: nil))
            })
    }

    static func sleepDebtPercent(extras: [String: Double]) -> Int? {
        guard let slope = extras["slope"], slope < 0, let res = extras["debtNowRes"] else { return nil }
        return Int(min(105, max(75, 100 + slope * res)).rounded())
    }

    static func loadModifier(percent: Int?) -> Int {
        guard let p = percent else { return 0 }
        if p <= 90 { return -10 }
        if p <= 95 { return -5 }
        return 0
    }

    static func loadAdvice(extras: [String: Double]) -> String {
        let m = loadModifier(percent: sleepDebtPercent(extras: extras))
        switch m {
        case -10: return Tr.t("Advice only: take about 10% off your working weights today, or keep the same weight and stop sets earlier.")
        case -5:  return Tr.t("Advice only: take about 5% off your working weights today, or stop one rep earlier.")
        default:  return Tr.t("No load change suggested right now. This is advice only; your plan is not changed.")
        }
    }

    // MARK: 4. Late hard training vs sleep
    //
    // Hard = session mean set RPE >= 7 (own heuristic for "vigorous"). Late = it ended within
    // 60 minutes of the user's habitual bedtime (median sleep onset over their nights; 23:00 if
    // unknown) - the one-hour cut-off comes from Stutz 2019. Control = hard sessions that ended
    // earlier. Outcomes on the following night: deep sleep, resting HR, and a sleep-latency
    // proxy (in-bed start to first asleep sample - only meaningful if the device records
    // in-bed time, otherwise it is flat and the test is skipped).

    static func lateTraining(_ ds: LifestyleDataset) -> Draft {
        let cal = Calendar.current
        let onsets = ds.sortedDays.compactMap { $0.bedtime.map(LifestyleStats.minutesAfterNoon) }
        let habitualBed = onsets.count >= 7 ? (GymBrainMath.median(onsets) ?? 660) : 660
        let deep = series(ds) { $0.deepH }
        let rhr = series(ds) { $0.rhr }
        let lat = series(ds) { $0.latencyMin }

        // latest hard session per day, finishing the same calendar day
        var lateDays: [Date] = [], earlyDays: [Date] = []
        var bestEnd: [Date: Date] = [:]
        for s in ds.sessions {
            guard let end = s.end, let rpe = s.meanRPE, rpe >= 7,
                  cal.isDate(end, inSameDayAs: s.start), s.start < ds.today else { continue }
            let k = cal.startOfDay(for: s.start)
            if bestEnd[k].map({ end > $0 }) ?? true { bestEnd[k] = end }
        }
        for (k, end) in bestEnd {
            if LifestyleStats.minutesAfterNoon(end) >= habitualBed - 60 { lateDays.append(k) } else { earlyDays.append(k) }
        }
        func pts(_ map: [Date: Double], _ days: [Date]) -> [Point] {
            days.compactMap { d in map[ds.shifted(d, by: 1)].map { (d, $0) } }
        }
        func t(_ map: [Date: Double]) -> LifestyleStats.Test? {
            LifestyleStats.twoGroup(exposed: pts(map, lateDays), control: pts(map, earlyDays))
        }
        let outcomes: [LifestyleOutcome] = [
            outcome("deep", "Deep sleep, that night", t(deep), sign: -1) { Tr.f("After hard sessions ending within an hour of your usual bedtime, deep sleep is about %lld min shorter than after earlier ones.", r0(abs($0.meanDiff) * 60)) },
            outcome("rhr", "Resting heart rate, next morning", t(rhr), sign: 1) { Tr.f("After hard sessions ending within an hour of your usual bedtime, your resting heart rate is about %@ bpm higher the next morning.", h1(abs($0.meanDiff))) },
            outcome("lat", "Time to fall asleep (estimate)", t(lat), sign: 1) { Tr.f("After hard sessions ending within an hour of your usual bedtime, it takes about %lld min longer to fall asleep (estimated from in-bed time).", r0(abs($0.meanDiff))) }
        ]
        let limiting = lateDays.count <= earlyDays.count
        return Draft(
            kind: .lateTraining,
            progress: (min(lateDays.count, earlyDays.count), LifestyleStats.minPerArm,
                       limiting ? Tr.t("late hard sessions") : Tr.t("earlier hard sessions")),
            outcomes: outcomes,
            caveat: Tr.t("Log how hard each set felt. We use it to guess how workouts change your sleep."),
            compose: { surfaced in
                Composed(headline: surfaced[0].sentence, details: surfaced.dropFirst().map(\.sentence),
                         action: LifestyleAction(title: Tr.t("Training time"),
                                                 lines: [Tr.t("Try to finish hard sessions at least an hour before bed. If you can only train late, keep it moderate.")],
                                                 experiment: nil))
            })
    }

    // MARK: 5. Morning daylight vs sleep
    //
    // Morning light = an outdoor log of >= 10 min stamped within 3 h of waking (wake time from
    // sleep data, 07:00 if unknown). The log timestamp is when the entry was made, used as a
    // proxy for when you were outside - logging later makes this less accurate. Outcomes on
    // that night: deep sleep (+), time to fall asleep (-), sleep-onset clock time (earlier).
    // Wams 2017 (field polysomnography: more daytime light, shorter sleep latency); the circadian
    // phase-shifting role of morning light is from Figueiro's lab (citation details unverified).

    static func daylight(_ ds: LifestyleDataset) -> Draft {
        let cal = Calendar.current
        let deep = series(ds) { $0.deepH }
        let lat = series(ds) { $0.latencyMin }
        let onset = series(ds) { $0.bedtime.map(LifestyleStats.minutesAfterNoon) }
        var exposed: [Date] = [], control: [Date] = []
        for d in ds.completeDays where d.engaged {
            let wake = d.wake ?? cal.date(bySettingHour: 7, minute: 0, second: 0, of: d.date) ?? d.date
            if let t = d.firstOutdoorAt, t <= wake.addingTimeInterval(3 * 3600) { exposed.append(d.date) } else { control.append(d.date) }
        }
        func pts(_ map: [Date: Double], _ days: [Date]) -> [Point] {
            days.compactMap { d in map[ds.shifted(d, by: 1)].map { (d, $0) } }
        }
        func t(_ map: [Date: Double]) -> LifestyleStats.Test? {
            LifestyleStats.twoGroup(exposed: pts(map, exposed), control: pts(map, control))
        }
        let outcomes: [LifestyleOutcome] = [
            outcome("deep", "Deep sleep, that night", t(deep), sign: 1) { Tr.f("On days you got outside within about 3 hours of waking, deep sleep that night was about %lld min longer.", r0(abs($0.meanDiff) * 60)) },
            outcome("lat", "Time to fall asleep (estimate)", t(lat), sign: -1) { Tr.f("On those days you fell asleep about %lld min faster (estimated from in-bed time).", r0(abs($0.meanDiff))) },
            outcome("onset", "Bedtime", t(onset), sign: -1) { Tr.f("On those days you fell asleep about %lld min earlier.", r0(abs($0.meanDiff))) }
        ]
        let limiting = exposed.count <= control.count
        return Draft(
            kind: .daylight,
            progress: (min(exposed.count, control.count), LifestyleStats.minPerArm,
                       limiting ? Tr.t("morning-outdoor days") : Tr.t("days without morning outdoors")),
            outcomes: outcomes,
            caveat: Tr.t("Uses the time you logged outdoor minutes as a stand-in for when you were outside. Log it right after you come in for the best accuracy."),
            compose: { surfaced in
                Composed(headline: surfaced[0].sentence, details: surfaced.dropFirst().map(\.sentence),
                         action: LifestyleAction(
                            title: Tr.t("Morning light"),
                            lines: [Tr.t("Get 10 minutes outside within an hour of waking, then log it.")],
                            experiment: LifestyleExperimentSpec(
                                title: Tr.t("10 min outside within an hour of waking (7 days)"),
                                metric: .sleepHours,
                                notes: Tr.t("Go outside for at least 10 minutes within an hour of waking for 7 days, and log it. Compare deep sleep and time to fall asleep."))))
            })
    }

    // MARK: 6. Stress days
    //
    // Same-day water, caffeine and snack kcal on days tagged "high stress" vs other logged
    // days. Stress and eating: Epel 2001 (cortisol reactivity and food intake), Adam & Epel
    // 2007 (stress, eating and reward). Minimum 6 stress days (the brief's relaxed floor, so
    // the exposed arm is 6 instead of 10; the control arm still needs 10, and the confidence
    // label stays "Early signal" until n grows). The stress tag is self-chosen and tends to be
    // used on notable days, which can itself change eating and drinking - stated in the caveat.

    static func stress(_ ds: LifestyleDataset) -> Draft {
        let water = series(ds) { $0.waterMl }
        let caffeine = series(ds) { $0.drinkLogged ? $0.caffeineMg : nil }
        let snack = series(ds) { $0.snackKcal }
        let exposed = ds.completeDays.filter { $0.stress == true }
        let control = ds.completeDays.filter { $0.engaged && $0.stress != true }
        func t(_ map: [Date: Double]) -> LifestyleStats.Test? {
            LifestyleStats.twoGroup(
                exposed: exposed.compactMap { d in map[d.date].map { (d.date, $0) } },
                control: control.compactMap { d in map[d.date].map { (d.date, $0) } })
        }
        let minExp = 6
        let outcomes: [LifestyleOutcome] = [
            outcome("water", "Water", t(water), sign: -1, minExposed: minExp) { Tr.f("On stressful days you drink about %lld ml less water than usual.", r0(abs($0.meanDiff))) },
            outcome("caffeine", "Caffeine", t(caffeine), sign: 1, minExposed: minExp) { Tr.f("On stressful days you take in about %lld mg more caffeine than usual.", r0(abs($0.meanDiff))) },
            outcome("snack", "Snack calories", t(snack), sign: 1, minExposed: minExp) { Tr.f("On stressful days you eat about %lld kcal more from snacks than usual.", r0(abs($0.meanDiff))) }
        ]
        return Draft(
            kind: .stress,
            progress: (exposed.count, minExp, Tr.t("stressful days")),
            outcomes: outcomes,
            caveat: Tr.t("The stress tag is your own call and tends to be used on unusual days, so part of this may be the kind of day it is, not stress itself."),
            compose: { surfaced in
                Composed(headline: surfaced[0].sentence, details: surfaced.dropFirst().map(\.sentence),
                         action: LifestyleAction(
                            title: Tr.t("Stress-day basics"),
                            lines: [Tr.t("On days you tag as stressful: put a full bottle of water where you work, set a 2 pm caffeine cut-off, and plan one protein snack ahead of time.")],
                            experiment: nil))
            })
    }

    // MARK: 7. Evening-loaded intake vs the next-morning scale
    //
    // Evening-loaded = more than 45% of the day's calories logged at/after 18:00 (own
    // heuristic). Outcomes: next-morning scale weight (deviation from your own recent weight
    // level) and a bloating symptom entry. Framed as a scale-noise explainer: a heavier
    // evening shifts water, glycogen and gut contents, so the next morning's number can read
    // higher without any change in body fat. Meal-timing literature: Garaulet 2013 (later
    // eating associated with less weight loss) - that is a different, slower question, and this
    // card never calls a one-morning change fat gain. The weigh-in confidence flag below is
    // exposed for display; AdaptiveCalorieEngine is not touched.
    // Bloating is a rare binary outcome, so it is compared raw (not detrended) and only tested
    // with >= 5 bloating days in the sample.

    static let eveningThreshold = 0.45

    static func eveningIntake(_ ds: LifestyleDataset) -> Draft {
        let weight = series(ds) { $0.weightKg }
        var exposed: [Point] = [], control: [Point] = []
        var exposedB: [Point] = [], controlB: [Point] = []
        var bloatDays = 0
        for d in ds.completeDays {
            guard let share = d.eveningShare else { continue }
            let next = ds.shifted(d.date, by: 1)
            let heavy = share > eveningThreshold
            if let w = weight[next] { if heavy { exposed.append((d.date, w)) } else { control.append((d.date, w)) } }
            if let nd = ds.day(next), nd.engaged || nd.weightKg != nil {
                let v = nd.bloating ? 1.0 : 0.0
                if nd.bloating { bloatDays += 1 }
                if heavy { exposedB.append((d.date, v)) } else { controlB.append((d.date, v)) }
            }
        }
        let wTest = LifestyleStats.twoGroup(exposed: exposed, control: control)
        let bTest = bloatDays >= 5 ? LifestyleStats.twoGroup(exposed: exposedB, control: controlB) : nil
        let outcomes: [LifestyleOutcome] = [
            outcome("weight", "Next-morning scale", wTest, sign: 1) { t in
                Tr.f("After evening-heavy days (over 45%% of calories after 6 pm) the next morning's scale reads about %@ kg above your recent level - mostly water and food still in the gut, not body fat.", h1(abs(t.meanDiff)))
            },
            outcome("bloat", "Bloating", bTest, sign: 1) { t in
                Tr.f("You also report bloating more often the next morning (%lld%% of those days vs %lld%% otherwise).", r0(t.exposedMean * 100), r0(t.controlMean * 100))
            }
        ]
        let limiting = exposed.count <= control.count
        var extras: [String: Double] = [:]
        if let w = wTest { extras["kg"] = w.meanDiff }
        return Draft(
            kind: .eveningIntake,
            progress: (min(exposed.count, control.count), LifestyleStats.minPerArm,
                       limiting ? Tr.t("evening-heavy days with a weigh-in next morning") : Tr.t("other days with a weigh-in next morning")),
            outcomes: outcomes,
            caveat: Tr.t("One morning's weight is mostly water. Look at the weekly trend, not a single reading. Only morning weigh-ins (before noon) are used."),
            extras: extras,
            compose: { surfaced in
                Composed(headline: surfaced[0].sentence, details: surfaced.dropFirst().map(\.sentence),
                         action: LifestyleAction(
                            title: Tr.t("Reading the scale"),
                            lines: [Tr.t("After a heavy evening, weigh again the next day or compare 7-day averages before reacting to the number.")],
                            experiment: nil))
            })
    }

    enum WeighInFlag: Equatable {
        case normal
        case interpretWithCare(String)
    }

    /// Weigh-in confidence for today's morning scale reading, from yesterday's eating pattern.
    static func weighInFlag(_ ds: LifestyleDataset, insights: [LifestyleInsight]) -> WeighInFlag {
        let yesterday = ds.shifted(ds.today, by: -1)
        guard let share = ds.day(yesterday)?.eveningShare, share > eveningThreshold else { return .normal }
        let pct = r0(share * 100)
        if let kg = insights.first(where: { $0.kind == .eveningIntake && $0.isSurfaced })?.extras["kg"], kg > 0 {
            return .interpretWithCare(Tr.f("%lld%% of yesterday's calories were after 6 pm. For you that usually shows as about %@ kg extra on the scale the next morning - water, not fat.", pct, h1(kg)))
        }
        return .interpretWithCare(Tr.f("%lld%% of yesterday's calories were after 6 pm, so this morning's scale may read higher from water and food still being digested. Judge by the weekly trend.", pct))
    }

    // MARK: 8. Steps / NEAT compensation during a deficit
    //
    // Last 14 complete days vs the 14 before, steps and logged intake (weekday-adjusted only;
    // the 14-day rolling detrend would remove exactly the shift we are looking for). A deficit
    // must exist in the logs (mean intake at least 100 kcal under target, own heuristic).
    // Compensation = steps falling (expected sign -) and/or intake rising (+). The split uses
    // 0.04 kcal per step (rough own conversion) for the steps part. Background: Rosenbaum &
    // Leibel 2010 (adaptive thermogenesis incl. lower spontaneous activity during weight loss),
    // Hall 2012 (quantifying energy imbalance).

    static let kcalPerStep = 0.04

    static func neat(_ ds: LifestyleDataset) -> Draft {
        let recentStart = ds.shifted(ds.today, by: -14)
        let priorStart = ds.shifted(ds.today, by: -28)
        let steps = series(ds, rolling: false) { $0.steps.flatMap { $0 > 0 ? $0 : nil } }
        let kcal = series(ds, rolling: false) { $0.kcal }
        func split(_ map: [Date: Double]) -> (recent: [Point], prior: [Point]) {
            var r: [Point] = [], p: [Point] = []
            for d in ds.completeDays {
                guard let v = map[d.date] else { continue }
                if d.date >= recentStart { r.append((d.date, v)) } else if d.date >= priorStart { p.append((d.date, v)) }
            }
            return (r, p)
        }
        let s = split(steps), k = split(kcal)
        let gaps: [Double] = ds.completeDays.filter { $0.date >= priorStart }.compactMap { d in
            guard let kc = d.kcal, let t = d.kcalTarget else { return nil }
            return kc - t
        }
        let sTest = LifestyleStats.twoGroup(exposed: s.recent, control: s.prior)
        let kTest = LifestyleStats.twoGroup(exposed: k.recent, control: k.prior)
        let have = min(s.recent.count, s.prior.count, k.recent.count, k.prior.count)
        var na: String? = nil
        if gaps.count >= 10, let m = GymBrainMath.mean(gaps), m > -100 {
            na = Tr.t("No calorie gap in your last 4 weeks of food logs, so there is nothing to make up.")
        }

        // plateau context: weight trend over 28 days
        var trend: Double? = nil
        let wPts = ds.completeDays.filter { $0.date >= priorStart }.compactMap { d in d.weightKg.map { (x: d.date.timeIntervalSince(priorStart) / 86_400, y: $0) } }
        if wPts.count >= 4, let mx = GymBrainMath.mean(wPts.map(\.x)), let my = GymBrainMath.mean(wPts.map(\.y)) {
            let sxx = wPts.reduce(0) { $0 + ($1.x - mx) * ($1.x - mx) }
            if sxx > 0 { trend = wPts.reduce(0) { $0 + ($1.x - mx) * ($1.y - my) } / sxx * 7 }
        }

        let outcomes: [LifestyleOutcome] = [
            outcome("steps", "Daily steps", sTest, sign: -1) { Tr.f("Your steps dropped by about %lld a day over the last 2 weeks compared with the 2 weeks before.", r0(abs($0.meanDiff))) },
            outcome("intake", "Daily intake", kTest, sign: 1) { Tr.f("Your logged intake rose by about %lld kcal a day over the last 2 weeks compared with the 2 weeks before.", r0(abs($0.meanDiff))) }
        ]
        var extras: [String: Double] = [:]
        if let t = trend { extras["trendKgPerWeek"] = t }
        return Draft(
            kind: .neat,
            progress: (have, LifestyleStats.minPerArm, Tr.t("days with steps and food logged in each 2-week period")),
            notApplicable: na,
            outcomes: outcomes,
            caveat: Tr.t("Steps convert to calories only roughly (about 0.04 kcal per step). Logged intake is only as accurate as the log."),
            extras: extras,
            compose: { surfaced in
                let stepsSurfaced = surfaced.first { $0.id == "steps" }?.test
                let intakeSurfaced = surfaced.first { $0.id == "intake" }?.test
                let move = stepsSurfaced.map { abs($0.meanDiff) * kcalPerStep } ?? 0
                let eat = intakeSurfaced.map { abs($0.meanDiff) } ?? 0
                let total = move + eat
                var headline = surfaced[0].sentence
                var details = surfaced.dropFirst().map(\.sentence)
                if total > 0 {
                    let eatPct = r0(eat / total * 100)
                    let movePct = 100 - eatPct
                    details.insert(surfaced[0].sentence, at: 0)
                    headline = Tr.f("Your calorie gap has shrunk by roughly %lld kcal a day: about %lld%% from eating more, %lld%% from moving less.", r0(total), eatPct, movePct)
                    details = Array(details.prefix(2))
                }
                if let tr = extras["trendKgPerWeek"] {
                    details.append(Tr.f("Weight trend over 4 weeks: %@ kg per week.", String(format: "%+.1f", tr)))
                }
                return Composed(headline: headline, details: details,
                                action: LifestyleAction(
                                    title: Tr.t("Close the gap"),
                                    lines: [stepsSurfaced != nil
                                            ? Tr.t("Put your daily steps back near your earlier level - a 10 minute walk after two meals is an easy start.")
                                            : Tr.t("Re-check portions on the meals where your logged intake crept up.")],
                                    experiment: nil))
            })
    }

    // MARK: 9. Habit drop-off predictor
    //
    // A "lapse" = 2 or more consecutive days with nothing logged (no meal, drink or check-in;
    // own heuristic definition). For every logged day P we ask whether a lapse starts on P+1,
    // and compare days with a given feature against the others: short sleep, a high-stress
    // tag, an alcohol tag, a Friday/Saturday, a hard session. Needs 60+ days of history and at
    // least 5 lapses. Habits do not break on a single miss (Lally 2010, ~66 days average to
    // automaticity, missing one opportunity did not materially hurt), which is why the
    // suggestion is a "minimum viable day" rather than a perfect one.

    static func habit(_ ds: LifestyleDataset) -> Draft {
        let cal = Calendar.current
        let span = ds.historySpanDays
        let features: [(id: String, label: String, test: (LifestyleDay) -> Bool)] = [
            ("sleep", "a short night", { ($0.sleepH ?? 99) < personalSleepThreshold(ds) }),
            ("stress", "a stressful day", { $0.stress == true }),
            ("alcohol", "an alcohol day", { $0.alcohol == true }),
            ("weekend", "a Friday or Saturday", { [6, 7].contains(cal.component(.weekday, from: $0.date)) }),
            ("training", "a hard training day", { d in
                ds.sessions.contains { cal.isDate($0.start, inSameDayAs: d.date) && ($0.meanRPE ?? 0) >= 8 } })
        ]
        let emptyOutcomes = features.map { LifestyleOutcome(id: $0.id, label: $0.label, sentence: "", test: nil, expectedSign: 1) }
        let yesterday = ds.shifted(ds.today, by: -1)
        func make(progress: (Int, Int, String), outcomes: [LifestyleOutcome], events: Int) -> Draft {
            Draft(kind: .habit, progress: progress, outcomes: outcomes,
                  caveat: Tr.t("A pause is 2 or more days with nothing logged."),
                  extras: ["lapses": Double(events)],
                  idleAction: minimumViableDay(ds, lead: nil),
                  compose: { surfaced in
                      let top = surfaced.max { abs($0.test!.effect) < abs($1.test!.effect) } ?? surfaced[0]
                      return Composed(headline: top.sentence, details: surfaced.filter { $0.id != top.id }.map(\.sentence),
                                      action: minimumViableDay(ds, lead: top.label))
                  })
        }
        guard span >= 60, let first = ds.sortedDays.first(where: { $0.engaged })?.date else {
            return make(progress: (span, 60, Tr.t("days of history")), outcomes: emptyOutcomes, events: 0)
        }

        var rows: [(day: LifestyleDay, lapse: Bool)] = []
        var cur = first
        while ds.shifted(cur, by: 2) <= yesterday {
            if let d = ds.day(cur), d.logged {
                let n1 = ds.day(ds.shifted(cur, by: 1))?.logged ?? false
                let n2 = ds.day(ds.shifted(cur, by: 2))?.logged ?? false
                rows.append((d, !n1 && !n2))
            }
            cur = ds.shifted(cur, by: 1)
        }
        let events = rows.filter(\.lapse).count
        guard events >= 5 else {
            return make(progress: (events, 5, Tr.t("logging pauses")), outcomes: emptyOutcomes, events: events)
        }
        var outcomes: [LifestyleOutcome] = []
        for f in features {
            let ex = rows.filter { f.test($0.day) }.map { (date: $0.day.date, value: $0.lapse ? 1.0 : 0.0) }
            let co = rows.filter { !f.test($0.day) }.map { (date: $0.day.date, value: $0.lapse ? 1.0 : 0.0) }
            let t = LifestyleStats.twoGroup(exposed: ex, control: co)
            outcomes.append(outcome(f.id, f.label, t, sign: 1) { t in
                Tr.f("Your logging gaps (2+ days) most often start after %@: %lld%% of such days vs %lld%% of other days.",
                     Tr.t(f.label), r0(t.exposedMean * 100), r0(t.controlMean * 100))
            })
        }
        let limiting = rows.count
        _ = limiting
        return make(progress: (events, 5, Tr.t("logging pauses")), outcomes: outcomes, events: events)
    }

    /// "Minimum viable day": the smallest log that keeps the chain alive, built around the
    /// habit the user already keeps most reliably.
    static func minimumViableDay(_ ds: LifestyleDataset, lead: String?) -> LifestyleAction {
        let recent = ds.completeDays.suffix(60)
        let total = max(1, recent.count)
        let meals = recent.filter { $0.mealCount > 0 }.count * 100 / total
        let drinks = recent.filter { $0.drinkLogged }.count * 100 / total
        let checks = recent.filter { $0.checkedIn }.count * 100 / total
        let best = [(Tr.t("a meal"), meals), (Tr.t("a drink"), drinks), (Tr.t("the morning check-in"), checks)].max { $0.1 < $1.1 } ?? (Tr.t("a meal"), 0)
        var lines = [
            Tr.f("Your easiest habit is logging %@ (%lld%% of recent days). On a rough day, do only that.", best.0, best.1),
            Tr.t("One entry is a complete day. Keeping the chain beats a perfect day.")
        ]
        if let lead { lines.insert(Tr.f("Be ready on %@: pick your one entry in advance.", Tr.t(lead)), at: 1) }
        return LifestyleAction(title: Tr.t("Minimum viable day"), lines: lines, experiment: nil)
    }
}
