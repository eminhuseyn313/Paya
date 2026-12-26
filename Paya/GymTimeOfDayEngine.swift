import Foundation

// MARK: - Time-of-day best window
//
// Question: "At what time of day do I lift best?" - Performance Index (percent vs your
// own norm, already detrended) by the hour the session STARTED (TrainingSession.date).
//
// Buckets (own heuristic): 5-9 am, 9 am-12 pm, 12-4 pm, 4-7 pm, 7 pm-5 am. A bucket
// qualifies with >= 4 sessions (own); >= 2 buckets must qualify; the whole analysis
// needs >= 15 PI sessions (spec). The best qualifying bucket (highest mean PI) is
// compared with all other sessions (Welch t). Picking the best of k buckets inflates
// false positives, so p is Bonferroni-multiplied by the number of qualifying buckets
// (own, conservative). Tests are run for the all-lifts session PI and for up to 3
// lifts with >= 15 per-lift PI points; the best result is shown and the p handed to
// the family BH is Bonferroni-corrected across these tests too.
// Gates: |Cohen d| >= 0.5, best bucket higher, older/newer half agree in sign where
// each half has >= 3 in-bucket and >= 3 other sessions (else labelled early).
//
// Grounding: Chtourou H, Souissi N 2012, J Strength Cond Res 26:217, "The effect of
// training at a specific time of day: a review" - strength is typically a little
// higher in the late afternoon/early evening, but gaps are small and people adapt to
// the time they usually train (so your own data matters more than the average).
// Association only: sleep, food and who you train with also differ by time.

enum GymTimeOfDayEngine {

    static let minSessions = 15
    static let minPerBucket = 4

    struct Bucket {
        let lo: Int, hi: Int            // [lo, hi) in hours, hi up to 29 means wraps past midnight
        let label: String
    }

    static var buckets: [Bucket] {
        [Bucket(lo: 5, hi: 9, label: Tr.t("5-9 am")),
         Bucket(lo: 9, hi: 12, label: Tr.t("9 am-12 pm")),
         Bucket(lo: 12, hi: 16, label: Tr.t("12-4 pm")),
         Bucket(lo: 16, hi: 19, label: Tr.t("4-7 pm")),
         Bucket(lo: 19, hi: 29, label: Tr.t("7 pm-5 am"))]
    }

    static func bucketIndex(hour: Int) -> Int {
        let h = hour < 5 ? hour + 24 : hour
        return buckets.firstIndex { h >= $0.lo && h < $0.hi } ?? 4
    }

    struct Input {
        let pi: PerformanceIndexEngine.Result
    }

    private static var evidence: String {
        Tr.t("Chtourou & Souissi 2012 (JSCR). Average differences are small and people adapt to their usual time, so your own data matters most.")
    }

    private struct Test {
        let label: String           // "" = all lifts
        let bucket: Bucket
        let diff: Double
        let d: Double
        let p: Double               // after bucket Bonferroni
        let rep: Bool?
        let inN: Int
        let outN: Int
    }

    private static func test(label: String, points: [(date: Date, value: Double)]) -> Test? {
        let b = buckets
        var groups = [[Double]](repeating: [], count: b.count)
        for pt in points { groups[bucketIndex(hour: GymExtras.hour(of: pt.date))].append(pt.value) }
        let qualifying = groups.indices.filter { groups[$0].count >= minPerBucket }
        guard qualifying.count >= 2,
              let best = qualifying.max(by: { (GymBrainMath.mean(groups[$0]) ?? 0) < (GymBrainMath.mean(groups[$1]) ?? 0) })
        else { return nil }
        let inside = points.filter { bucketIndex(hour: GymExtras.hour(of: $0.date)) == best }
        let outside = points.filter { bucketIndex(hour: GymExtras.hour(of: $0.date)) != best }
        guard let w = GymExtras.welch(outside.map(\.value), inside.map(\.value)),
              let mi = GymBrainMath.mean(inside.map(\.value)), let mo = GymBrainMath.mean(outside.map(\.value)) else { return nil }
        let diff = mi - mo
        let obs = inside.map { GymExtras.Obs(date: $0.date, value: $0.value, inA: true) }
            + outside.map { GymExtras.Obs(date: $0.date, value: $0.value, inA: false) }
        return Test(label: label, bucket: b[best], diff: diff, d: w.d,
                    p: min(1, w.p * Double(qualifying.count)),
                    rep: GymExtras.halvesAgree(obs, overallDiff: diff),
                    inN: inside.count, outN: outside.count)
    }

    static func analyze(_ input: Input) -> GymExtraInsight {
        let kind = GymExtraKind.timeOfDay
        let pi = input.pi
        guard pi.state == .ready, pi.n >= minSessions else {
            return .collecting(kind, have: pi.n, need: minSessions, unit: Tr.t("sessions"), evidence: evidence)
        }
        var tests: [Test] = []
        if let t = test(label: "", points: pi.sessions.map { (date: $0.date, value: $0.percent) }) { tests.append(t) }
        let topLifts = pi.lifts.filter { $0.value.count >= minSessions }
            .sorted { $0.value.count > $1.value.count }.prefix(3)
        for (name, pts) in topLifts {
            if let t = test(label: name, points: pts.map { (date: $0.date, value: ($0.pi - 1) * 100) }) { tests.append(t) }
        }
        guard !tests.isEmpty else {
            let qualifying = {
                var g = [Int](repeating: 0, count: buckets.count)
                for s in pi.sessions { g[bucketIndex(hour: GymExtras.hour(of: s.date))] += 1 }
                return g.filter { $0 >= minPerBucket }.count
            }()
            return .collecting(kind, have: qualifying, need: 2,
                               unit: Tr.t("time-of-day groups with 4+ sessions each"), evidence: evidence)
        }
        let k = Double(tests.count)
        let hits = tests.filter { $0.diff > 0 && $0.d >= GymExtras.minCohenD && $0.rep != false }
            .sorted { $0.d > $1.d }
        let focus = hits.first ?? tests.min(by: { $0.p < $1.p })!

        var i = GymExtraInsight(kind: kind, status: hits.isEmpty ? .noEffect : .finding, headline: "")
        i.n = pi.n; i.nUnit = Tr.t("sessions"); i.evidence = evidence
        i.p = min(1, focus.p * k)
        i.confidence = (focus.rep == nil) ? Tr.t("Early signal")
            : GymExtras.confidence(n: focus.inN + focus.outN, effect: abs(focus.d))
        i.noEffectText = Tr.t("No time of day stands out for you yet - your lifts look similar whenever you train.")
        if let h = hits.first {
            i.headline = h.label.isEmpty
                ? Tr.f("Your best sessions start %@ (PI %+.0f%% vs other times).", h.bucket.label, h.diff)
                : Tr.f("Your best %@ sessions start %@ (PI %+.0f%% vs other times).", h.label, h.bucket.label, h.diff)
            i.detail = Tr.f("%lld sessions in that window vs %lld at other times.", h.inN, h.outN)
            i.suggestion = Tr.t("If you can, schedule your hardest lifts in that window. Habit matters too, so shift gradually.")
            i.lines = hits.dropFirst().prefix(2).map {
                Tr.f("Also %@: %@ (PI %+.0f%%).", $0.label.isEmpty ? Tr.t("all lifts") : $0.label, $0.bucket.label, $0.diff)
            }
        } else {
            i.headline = i.noEffectText
        }
        return i
    }
}
