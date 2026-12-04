import Foundation

// MARK: - Caffeine vs performance, and the sleep cost of late caffeine
//
// Source of caffeine: WaterEventLog drinks (ml x DrinkType.caffeineMgPer250ml, the
// app's USDA/Mayo averages). Pre-workout supplements are NOT logged with a time, so
// only drinks count. Sessions have a start time (TrainingSession.date); caffeine is
// the sum of drinks logged in the 90 minutes before it. Only days with at least one
// drink logged count at all, so "no caffeine" means "logged other drinks but none
// with caffeine", not "did not log".
//
// 1. Performance: sessions with >= 50 mg in the 90 min before (own heuristic; the
//    ergogenic range in the literature is ~3-6 mg/kg, so a small coffee is a weak
//    test) vs sessions with < 10 mg (own heuristic). Sessions in between are left
//    out. Outcome: Performance Index (percent vs norm). Needs >= 8 sessions in each
//    arm; Welch t, |Cohen d| >= 0.5; replication across older/newer half where each
//    half has >= 3 per arm. Message only when caffeine sessions are HIGHER (the
//    expected direction); a lower result is reported as "no reliable benefit".
// 2. Sleep: days with >= 50 mg after 14:00 (own heuristic, matching the app's existing
//    "no caffeine after 2 pm" advice; Drake C et al. 2013, J Clin Sleep Med found
//    caffeine even 6 h before bed cut sleep time, details unverified) vs days with
//    < 10 mg after 14:00; outcome = deep sleep minutes of the following night
//    (sleep is keyed to the wake-up day). >= 8 nights per arm, Welch t, |d| >= 0.5,
//    deep sleep must be LOWER with late caffeine.
//
// Grounding: Grgic J et al. 2020, Br J Sports Med 54:681, umbrella review of 21
// meta-analyses: caffeine improves strength and muscular endurance on average.
// Association only: people also drink coffee when they train in a good mood.

enum GymCaffeineEngine {

    static let preWindowMinutes = 90.0
    static let caffeineMg = 50.0
    static let noCaffeineMg = 10.0
    static let cutoffHour = 14
    static let minPerArm = GymExtras.minArm

    struct Input {
        let pi: PerformanceIndexEngine.Result
        let drinks: [GXDrink]
        let drinkLogDays: Set<Date>           // startOfDay of days with any drink logged
        let deepSleepHoursByDay: [Date: Double]   // keyed by wake-up day (startOfDay)
        let now: Date
    }

    private static var evidence: String {
        Tr.t("Grgic 2020 (BJSM umbrella review); Drake 2013 (J Clin Sleep Med). Only logged drinks are counted, not pre-workout powders.")
    }

    static func analyze(_ input: Input) -> [GymExtraInsight] {
        [performance(input), sleep(input)]
    }

    // MARK: Performance

    static func performance(_ input: Input) -> GymExtraInsight {
        let kind = GymExtraKind.caffeinePerformance
        guard input.pi.state == .ready else {
            return .collecting(kind, have: input.pi.n, need: PerformanceIndexEngine.minSessions,
                               unit: Tr.t("sessions"), evidence: evidence)
        }
        let cal = Calendar.current
        var withC: [GymExtras.Obs] = [], without: [GymExtras.Obs] = []
        var doses: [Double] = []
        for s in input.pi.sessions {
            guard input.drinkLogDays.contains(cal.startOfDay(for: s.date)) else { continue }
            let from = s.date.addingTimeInterval(-preWindowMinutes * 60)
            let mg = input.drinks.filter { $0.date >= from && $0.date <= s.date }.reduce(0) { $0 + $1.caffeineMg }
            if mg >= caffeineMg { withC.append(.init(date: s.date, value: s.percent, inA: true)); doses.append(mg) }
            else if mg < noCaffeineMg { without.append(.init(date: s.date, value: s.percent, inA: false)) }
        }
        guard withC.count >= minPerArm, without.count >= minPerArm else {
            return .collecting(kind, have: min(withC.count, without.count), need: minPerArm,
                               unit: Tr.t("sessions in each group (with and without caffeine before)"), evidence: evidence)
        }
        let a = withC.map(\.value), b = without.map(\.value)
        guard let t = GymExtras.welch(b, a), let ma = GymBrainMath.mean(a), let mb = GymBrainMath.mean(b) else {
            return .collecting(kind, have: min(withC.count, without.count), need: minPerArm, unit: Tr.t("sessions"), evidence: evidence)
        }
        let diff = ma - mb
        let rep = GymExtras.halvesAgree(withC + without, overallDiff: diff)
        let passes = diff > 0 && abs(t.d) >= GymExtras.minCohenD && rep != false
        let n = withC.count + without.count
        var i = GymExtraInsight(kind: kind, status: passes ? .finding : .noEffect, headline: "")
        i.n = n; i.nUnit = Tr.t("sessions"); i.p = t.p; i.evidence = evidence
        i.confidence = GymExtras.confidence(n: n, effect: abs(t.d))
        let dose = Int((GymBrainMath.mean(doses) ?? 0).rounded())
        i.detail = Tr.f("%lld sessions with caffeine in the 90 min before (about %lld mg) vs %lld without. Difference %+.1f%% PI.",
                        withC.count, dose, without.count, diff)
        i.noEffectText = Tr.f("No reliable difference in your lifts with caffeine in the 90 min before (%lld vs %lld sessions, %+.1f%% PI).",
                              withC.count, without.count, diff)
        if passes {
            i.headline = Tr.f("Sessions with caffeine in the 90 minutes before: PI %+.0f%% vs sessions without.", diff)
            i.suggestion = Tr.t("It looks like caffeine helps your lifts. Keep it before training, but see the sleep cost below.")
        } else {
            i.headline = i.noEffectText
        }
        return i
    }

    // MARK: Sleep

    static func sleep(_ input: Input) -> GymExtraInsight {
        let kind = GymExtraKind.caffeineSleep
        let cal = Calendar.current
        var late: [GymExtras.Obs] = [], none: [GymExtras.Obs] = []
        for day in input.drinkLogDays.sorted() {
            guard let next = cal.date(byAdding: .day, value: 1, to: day),
                  let deepH = input.deepSleepHoursByDay[next], deepH > 0 else { continue }
            let mg = input.drinks.filter { cal.startOfDay(for: $0.date) == day && GymExtras.hour(of: $0.date) >= cutoffHour }
                .reduce(0) { $0 + $1.caffeineMg }
            let mins = deepH * 60
            if mg >= caffeineMg { late.append(.init(date: day, value: mins, inA: true)) }
            else if mg < noCaffeineMg { none.append(.init(date: day, value: mins, inA: false)) }
        }
        guard late.count >= minPerArm, none.count >= minPerArm else {
            return .collecting(kind, have: min(late.count, none.count), need: minPerArm,
                               unit: Tr.t("nights in each group (late caffeine and none)"), evidence: evidence)
        }
        let a = late.map(\.value), b = none.map(\.value)
        guard let t = GymExtras.welch(b, a), let ma = GymBrainMath.mean(a), let mb = GymBrainMath.mean(b) else {
            return .collecting(kind, have: min(late.count, none.count), need: minPerArm, unit: Tr.t("nights"), evidence: evidence)
        }
        let diff = ma - mb                      // minutes, negative = less deep sleep after late caffeine
        let rep = GymExtras.halvesAgree(late + none, overallDiff: diff)
        let passes = diff < 0 && abs(t.d) >= GymExtras.minCohenD && rep != false
        let n = late.count + none.count
        var i = GymExtraInsight(kind: kind, status: passes ? .finding : .noEffect, headline: "")
        i.n = n; i.nUnit = Tr.t("nights"); i.p = t.p; i.evidence = evidence
        i.confidence = GymExtras.confidence(n: n, effect: abs(t.d))
        i.detail = Tr.f("%lld nights with caffeine after %lld:00 vs %lld without. Deep sleep %+.0f min.",
                        late.count, cutoffHour, none.count, diff)
        i.noEffectText = Tr.f("No reliable change in deep sleep after caffeine past %lld:00 (%lld vs %lld nights, %+.0f min).",
                              cutoffHour, late.count, none.count, diff)
        if passes {
            i.headline = Tr.f("On nights after caffeine past %lld:00 you got about %lld min less deep sleep.",
                              cutoffHour, Int(abs(diff).rounded()))
            i.suggestion = Tr.f("Try a caffeine cutoff at %lld:00. Test it for a week and compare.", cutoffHour)
            i.experiment = GymExperimentOffer(
                title: Tr.f("No caffeine after %lld:00", cutoffHour),
                metricRaw: "sleepHours",
                notes: i.headline)
        } else {
            i.headline = i.noEffectText
        }
        return i
    }
}
