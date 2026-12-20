import Foundation

// MARK: - Condition insights engines, part A
// Sleep fragmentation, medication timing, morning stiffness, weather, illness.
//
// Shared rules for every engine (pre-registered, fixed in code before any data is seen):
//  - a short, fixed list of tests per engine; Benjamini-Hochberg across ALL tests
//    from ALL engines (ConditionInsightsStore) and q <= 0.10 to surface;
//  - minimum effect size |rho| >= 0.4 or |d| >= 0.5 (heuristic bar, label it so);
//  - a pattern must keep its sign and >= half the bar in two non-overlapping
//    windows when the sample is big enough to split;
//  - user-marked illness days never enter a test; nil data is skipped, never zero.
// Sources are cited next to each engine; items from memory are marked (unverified).

enum ConditionEngines {

    static let minRho = 0.4
    static let minD = 0.5
    static let floorRho = 0.2
    static let floorD = 0.25

    // MARK: helpers

    static func pain(_ d: [CIDay], _ i: Int) -> Double? {
        guard d.indices.contains(i), d[i].hasLog, !d[i].illness else { return nil }
        return d[i].pain
    }

    static func clean(_ d: [CIDay], _ i: Int) -> Bool { d.indices.contains(i) && !d[i].illness }

    static func collecting(_ kind: CIKind, have: Int, need: Int, unit: String, detail: String? = nil) -> CIItem {
        CIItem(id: kind.rawValue + ".collecting", kind: kind,
               status: .collecting(have: have, need: need, unit: unit),
               headline: Tr.f("Collecting data (%1$lld of %2$lld %3$@)", have, need, unit),
               detail: detail)
    }

    static func noPattern(_ kind: CIKind, n: Int, text: String) -> CIItem {
        CIItem(id: kind.rawValue + ".none", kind: kind, status: .noPattern, headline: text,
               stat: Tr.f("n = %lld", n))
    }

    static func rhoRep(_ xs: [Double], _ ys: [Double], overall: Double) -> Bool? {
        ConditionStats.replicated(count: xs.count, minHalf: 10, overall: overall, floor: floorRho) { r in
            GymBrainMath.spearman(Array(xs[r]), Array(ys[r]))
        }
    }

    /// Group rows (flag, value) in time order; Cohen d (flagged minus other) in two halves.
    static func dRep(_ rows: [(flag: Bool, v: Double)], overall: Double, minPerGroup: Int = 3) -> Bool? {
        let mid = rows.count / 2
        func d(_ part: ArraySlice<(flag: Bool, v: Double)>) -> Double? {
            let a = part.filter { !$0.flag }.map(\.v), b = part.filter { $0.flag }.map(\.v)
            guard a.count >= minPerGroup, b.count >= minPerGroup else { return nil }
            return GymBrainMath.cohenD(a, b)
        }
        guard let x = d(rows[..<mid]), let y = d(rows[mid...]) else { return nil }
        let s = overall >= 0 ? 1.0 : -1.0
        return x * s >= floorD && y * s >= floorD
    }

    // MARK: 1. Sleep fragmentation -> next-day pain
    //
    // Partial Spearman of the night's WASO / awakenings / efficiency against that
    // day's joint pain, controlling for the previous day's pain (pain can break
    // sleep as well as the reverse). One reverse-direction test (yesterday's pain ->
    // tonight's WASO, controlling for last night's WASO). >= 21 nights.
    // Sources: Irwin MR et al. Sleep 2012 (sleep loss raised pain in RA; verified
    // by search); Finan PH, Goodin BR, Smith MT. J Pain 2013 (sleep impairment is
    // the stronger predictor of pain than the reverse; journal verified by search -
    // the request said "Sleep", it is J Pain).

    static let sleepNeed = 21

    static func sleep(_ inp: CIInput) -> CIPart {
        let d = inp.days
        typealias M = (id: String, label: String, positive: Bool, get: (CIDay) -> Double?)
        let metrics: [M] = [
            ("waso", Tr.t("time awake in the night"), true, { $0.waso }),
            ("eff", Tr.t("sleep efficiency"), false, { $0.efficiency }),
            ("awk", Tr.t("number of awakenings"), true, { $0.awakenings })
        ]
        let cite = "Irwin 2012 (Sleep); Finan 2013 (J Pain)"
        var tests: [CITest] = []
        var maxRows = 0

        for m in metrics {
            var xs: [Double] = [], ys: [Double] = [], zs: [Double] = []
            for i in 1..<max(1, d.count) {
                guard clean(d, i), let x = m.get(d[i]), let y = pain(d, i), let z = pain(d, i - 1) else { continue }
                xs.append(x); ys.append(y); zs.append(z)
            }
            maxRows = max(maxRows, xs.count)
            guard xs.count >= sleepNeed, let c = ConditionStats.partialSpearman(xs, ys, controlling: zs) else { continue }
            let rep = ConditionStats.replicated(count: xs.count, minHalf: 10, overall: c.rho, floor: floorRho) { r in
                ConditionStats.partialSpearman(Array(xs[r]), Array(ys[r]), controlling: Array(zs[r]))?.rho
            }
            let eligible = m.positive ? c.rho > 0 : c.rho < 0
            let n = xs.count
            tests.append(CITest(kind: .sleep, group: "fwd." + m.id, p: c.p, effect: c.rho, minEffect: minRho,
                                eligible: eligible, replicated: rep) { q, passes in
                guard passes else { return nil }
                let word = m.positive ? Tr.t("higher") : Tr.t("lower")
                return CIItem(id: "sleep.fwd." + m.id, kind: .sleep, status: .finding,
                              headline: Tr.f("When your %1$@ is %2$@, your joint pain tends to be higher that day, even after accounting for the previous day's pain.", m.label, word),
                              stat: CIFmt.stat(n: n, label: Tr.t("partial rho"), value: c.rho, ci: c.ci, p: c.p, unit: Tr.t("nights")),
                              confidence: CIFmt.conf(n: n, effect: c.rho, replicated: rep),
                              advice: Tr.t("Try a steady bedtime and a calm, dark room. If broken sleep lasts, talk to your doctor."),
                              caveat: CIFmt.replicationNote(rep) ?? CIFmt.association,
                              citation: cite, discuss: true, tone: .caution,
                              clinicianLine: Tr.f("Broken sleep (%1$@) tracked with next-day joint pain after controlling for prior-day pain (partial rho %2$@, n = %3$lld nights, q = %4$@).", m.label, ConditionStats.fmt(c.rho), n, ConditionStats.fmt(q)),
                              rank: q)
            })
        }

        // Reverse direction: pain yesterday -> tonight's WASO | last night's WASO
        var rx: [Double] = [], ry: [Double] = [], rz: [Double] = []
        for i in 1..<max(1, d.count) {
            guard clean(d, i), clean(d, i - 1), let x = pain(d, i - 1), let y = d[i].waso, let z = d[i - 1].waso else { continue }
            rx.append(x); ry.append(y); rz.append(z)
        }
        if rx.count >= sleepNeed, let c = ConditionStats.partialSpearman(rx, ry, controlling: rz) {
            let rep = ConditionStats.replicated(count: rx.count, minHalf: 10, overall: c.rho, floor: floorRho) { r in
                ConditionStats.partialSpearman(Array(rx[r]), Array(ry[r]), controlling: Array(rz[r]))?.rho
            }
            let n = rx.count
            tests.append(CITest(kind: .sleep, group: "rev.waso", p: c.p, effect: c.rho, minEffect: minRho,
                                eligible: c.rho > 0, replicated: rep) { _, passes in
                guard passes else { return nil }
                return CIItem(id: "sleep.rev", kind: .sleep, status: .finding,
                              headline: Tr.t("After higher-pain days, your night tends to be more broken. The link may run both ways."),
                              stat: CIFmt.stat(n: n, label: Tr.t("partial rho"), value: c.rho, ci: c.ci, p: c.p, unit: Tr.t("nights")),
                              confidence: CIFmt.conf(n: n, effect: c.rho, replicated: rep),
                              caveat: CIFmt.replicationNote(rep) ?? CIFmt.association,
                              citation: cite, discuss: true, tone: .info)
            })
        }

        let fb: CIItem
        if maxRows < sleepNeed {
            let hasData = d.contains { $0.waso != nil || $0.efficiency != nil }
            fb = collecting(.sleep, have: maxRows, need: sleepNeed, unit: Tr.t("nights"),
                            detail: hasData ? nil : Tr.t("Needs a Watch or sleep tracker that records awake time."))
        } else {
            fb = noPattern(.sleep, n: maxRows, text: Tr.t("No clear link between broken sleep and next-day pain in your data so far."))
        }
        return CIPart(tests: tests, direct: [], fallback: fb)
    }

    // MARK: 2. Medication dose phase and timing
    //
    // Per medication (max 3, most doses first), >= 6 logged doses. Pre-registered:
    //  - phase (days since dose / interval) vs outcome, non-daily meds;
    //  - "wearing-off": final 2 days before the next expected dose vs other days,
    //    for intervals >= 7 days;
    //  - hour the dose was taken vs the FOLLOWING day's outcome, daily/as-needed meds;
    // outcomes: joint pain, symptom severity, morning stiffness. Never advises a
    // dose change - only "ask your clinician whether timing can move".
    // Context: Buttgereit F et al. Lancet 2008 (CAPRA-1: bedtime modified-release
    // prednisone shortened morning stiffness vs morning dosing; verified by search).
    // The tests themselves are Paya's own design.

    static let medNeed = 6

    static func medication(_ inp: CIInput) -> CIPart {
        let d = inp.days
        let cal = Calendar.current
        let start = d.first?.date ?? .now
        func dayIdx(_ date: Date) -> Int {
            cal.dateComponents([.day], from: start, to: cal.startOfDay(for: date)).day ?? -1
        }
        typealias O = (id: String, label: String, get: (Int) -> Double?)
        let outcomes: [O] = [
            ("pain", Tr.t("joint pain"), { pain(d, $0) }),
            ("sym", Tr.t("symptom severity"), { clean(d, $0) && d[$0].hasLog ? d[$0].symptomSeverity ?? 0 : nil }),
            ("stiff", Tr.t("morning stiffness"), { clean(d, $0) ? d[$0].stiffnessMin : nil })
        ]
        let meds = inp.medications.filter { $0.doses.count >= 1 }.sorted { $0.doses.count > $1.doses.count }.prefix(3)
        var tests: [CITest] = []
        var best = 0
        let cite = "Buttgereit 2008 (Lancet, CAPRA-1)"

        for med in meds {
            best = max(best, med.doses.count)
            guard med.doses.count >= medNeed else { continue }
            let doseDays = med.doses.map { dayIdx($0) }.filter { d.indices.contains($0) }
            guard let firstDay = doseDays.min(), let lastDay = doseDays.max(), lastDay > firstDay else { continue }
            // Last-dose day for each calendar day in range
            var daysSince = [Int: Int]()
            let sortedDoseDays = Array(Set(doseDays)).sorted()
            var k = 0
            for i in firstDay...lastDay {
                while k + 1 < sortedDoseDays.count && sortedDoseDays[k + 1] <= i { k += 1 }
                daysSince[i] = i - sortedDoseDays[k]
            }
            let interval = med.intervalDays

            for o in outcomes {
                // phase
                if let iv = interval, iv >= 2 {
                    var xs: [Double] = [], ys: [Double] = []
                    for i in firstDay...lastDay {
                        guard let ds = daysSince[i], let y = o.get(i) else { continue }
                        xs.append(Double(ds) / Double(iv)); ys.append(y)
                    }
                    if xs.count >= 21, let c = ConditionStats.spearman(xs, ys) {
                        let rep = rhoRep(xs, ys, overall: c.rho)
                        let n = xs.count, name = med.name
                        tests.append(CITest(kind: .medication, group: "phase.\(med.id).\(o.id)", p: c.p, effect: c.rho,
                                            minEffect: minRho, eligible: c.rho > 0, replicated: rep) { q, passes in
                            guard passes else { return nil }
                            return CIItem(id: "med.phase.\(med.id).\(o.id)", kind: .medication, status: .finding,
                                          headline: Tr.f("Your %1$@ tends to be worse later in the %2$@ cycle.", o.label, name),
                                          stat: CIFmt.stat(n: n, label: "rho", value: c.rho, ci: c.ci, p: c.p, unit: Tr.t("days")),
                                          confidence: CIFmt.conf(n: n, effect: c.rho, replicated: rep),
                                          advice: Tr.t("Ask your doctor before moving a dose. Do not change it on your own."),
                                          caveat: CIFmt.replicationNote(rep) ?? CIFmt.association,
                                          citation: cite, discuss: true, tone: .caution,
                                          clinicianLine: Tr.f("%1$@: %2$@ tracked with days since dose (rho %3$@, n = %4$lld days, q = %5$@).", name, o.label, ConditionStats.fmt(c.rho), n, ConditionStats.fmt(q)),
                                          rank: q)
                        })
                    }
                }
                // wearing-off
                if let iv = interval, iv >= 7 {
                    var rows: [(flag: Bool, v: Double)] = []
                    for i in firstDay...lastDay {
                        guard let ds = daysSince[i], let y = o.get(i) else { continue }
                        rows.append((ds >= iv - 2, y))
                    }
                    let a = rows.filter { !$0.flag }.map(\.v), b = rows.filter { $0.flag }.map(\.v)
                    if a.count >= 5, b.count >= 5, let df = ConditionStats.compare(a, b) {
                        let rep = dRep(rows, overall: df.d)
                        let name = med.name
                        tests.append(CITest(kind: .medication, group: "wear.\(med.id).\(o.id)", p: df.p, effect: df.d,
                                            minEffect: minD, eligible: df.d > 0, replicated: rep) { q, passes in
                            guard passes else { return nil }
                            return CIItem(id: "med.wear.\(med.id).\(o.id)", kind: .medication, status: .finding,
                                          headline: Tr.f("In the last 2 days before your next %1$@ dose, your %2$@ tends to be higher (possible wearing-off).", name, o.label),
                                          detail: Tr.f("Average %1$@ vs %2$@ on other days.", ConditionStats.fmt(df.meanB, 1), ConditionStats.fmt(df.meanA, 1)),
                                          stat: CIFmt.stat(n: df.na + df.nb, label: "d", value: df.d, ci: df.ci, p: df.p, unit: Tr.t("days")),
                                          confidence: CIFmt.conf(n: df.na + df.nb, effect: df.d, replicated: rep),
                                          advice: Tr.t("Ask your doctor before moving a dose. Do not change it on your own."),
                                          caveat: CIFmt.replicationNote(rep) ?? CIFmt.association,
                                          citation: cite, discuss: true, tone: .caution,
                                          clinicianLine: Tr.f("%1$@: %2$@ higher in the last 2 days of the dosing interval (d = %3$@, n = %4$lld days, q = %5$@).", name, o.label, ConditionStats.fmt(df.d), df.na + df.nb, ConditionStats.fmt(q)),
                                          rank: q)
                        })
                    }
                }
                // dose hour vs following day
                if interval == nil || interval == 1 {
                    var xs: [Double] = [], ys: [Double] = []
                    var seen = Set<Int>()
                    for dose in med.doses {
                        let i = dayIdx(dose)
                        guard !seen.contains(i), let y = o.get(i + 1) else { continue }
                        seen.insert(i)
                        let c = cal.dateComponents([.hour, .minute], from: dose)
                        xs.append(Double(c.hour ?? 0) + Double(c.minute ?? 0) / 60); ys.append(y)
                    }
                    if xs.count >= 15, (GymBrainMath.sd(xs) ?? 0) >= 1.0, let c = ConditionStats.spearman(xs, ys) {
                        let rep = rhoRep(xs, ys, overall: c.rho)
                        let n = xs.count, name = med.name
                        tests.append(CITest(kind: .medication, group: "hour.\(med.id).\(o.id)", p: c.p, effect: c.rho,
                                            minEffect: minRho, eligible: true, replicated: rep) { q, passes in
                            guard passes else { return nil }
                            let word = c.rho > 0 ? Tr.t("later") : Tr.t("earlier")
                            let dir = c.rho > 0 ? Tr.t("higher") : Tr.t("lower")
                            return CIItem(id: "med.hour.\(med.id).\(o.id)", kind: .medication, status: .finding,
                                          headline: Tr.f("When you take %1$@ %2$@ in the day, your %3$@ the next day tends to be %4$@.", name, word, o.label, dir),
                                          stat: CIFmt.stat(n: n, label: "rho", value: c.rho, ci: c.ci, p: c.p, unit: Tr.t("doses")),
                                          confidence: CIFmt.conf(n: n, effect: c.rho, replicated: rep),
                                          advice: Tr.t("Ask your doctor before moving a dose. Do not change it on your own."),
                                          caveat: CIFmt.replicationNote(rep) ?? CIFmt.association,
                                          citation: cite, discuss: true, tone: .info,
                                          clinicianLine: Tr.f("%1$@: dose time tracked with next-day %2$@ (rho %3$@, n = %4$lld doses, q = %5$@).", name, o.label, ConditionStats.fmt(c.rho), n, ConditionStats.fmt(q)),
                                          rank: q)
                        })
                    }
                }
            }
        }

        let fb: CIItem
        if inp.medications.isEmpty {
            fb = CIItem(id: "med.none", kind: .medication, status: .collecting(have: 0, need: medNeed, unit: Tr.t("doses")),
                        headline: Tr.t("Add a medication and log your doses to unlock timing patterns."))
        } else if best < medNeed {
            fb = collecting(.medication, have: best, need: medNeed, unit: Tr.t("doses"))
        } else {
            fb = noPattern(.medication, n: best, text: Tr.t("No clear link between dose timing and how you feel so far."))
        }
        return CIPart(tests: tests, direct: [], fallback: fb)
    }

    // MARK: 3. Morning stiffness
    //
    // Minutes of morning stiffness from the check-in chips (bucket midpoints).
    // Trend: last 7 days vs the 28 days before; flagged when the recent mean is
    // at least double a baseline of >= 10 min and >= 20 min in absolute terms
    // (Paya heuristic). Correlated (>= 21 days) with sleep, WASO, hours since the
    // last logged dose at 07:00, humidity, temperature and the 24 h pressure drop.
    // Stiffness duration is a standard RA / axial SpA symptom marker (BASDAI
    // question 6; ACR tradition) - not a diagnostic.

    static let stiffNeed = 21

    static func stiffness(_ inp: CIInput) -> CIPart {
        let d = inp.days
        let cal = Calendar.current
        let n = d.count
        let have = d.filter { $0.stiffnessMin != nil && !$0.illness }.count
        var part = CIPart(fallback: collecting(.stiffness, have: have, need: stiffNeed, unit: Tr.t("mornings"),
                                               detail: Tr.t("Answer the morning stiffness question in your daily check-in.")))
        guard have >= 5 else { return part }

        func mean(_ range: Range<Int>) -> (Double, Int)? {
            let v = range.compactMap { d.indices.contains($0) && !d[$0].illness ? d[$0].stiffnessMin : nil }
            guard let m = GymBrainMath.mean(v) else { return nil }
            return (m, v.count)
        }
        let spark = d.suffix(35).compactMap { $0.stiffnessMin }
        if let (recent, rn) = mean(max(0, n - 7)..<n), rn >= 3, let (base, bn) = mean(max(0, n - 35)..<max(0, n - 7)), bn >= 8 {
            let doubled = base >= 10 && recent >= 2 * base && recent >= 20
            if doubled {
                part.direct.append(CIItem(
                    id: "stiff.doubled", kind: .stiffness, status: .finding,
                    headline: Tr.f("Your morning stiffness has more than doubled: about %1$@ min this week vs %2$@ min before.", ConditionStats.fmt(recent, 0), ConditionStats.fmt(base, 0)),
                    stat: Tr.f("%1$lld recent and %2$lld earlier mornings", rn, bn),
                    advice: Tr.t("If morning stiffness stays higher, tell your doctor."),
                    caveat: Tr.t("Bucketed self-report, so values are approximate. The flag level is Paya's own rule."),
                    discuss: true, tone: .caution, spark: spark.map { $0 },
                    clinicianLine: Tr.f("Morning stiffness rose from about %1$@ to %2$@ min (7-day mean vs prior 28 days).", ConditionStats.fmt(base, 0), ConditionStats.fmt(recent, 0)),
                    rank: 0))
            } else {
                part.direct.append(CIItem(
                    id: "stiff.trend", kind: .stiffness, status: .info,
                    headline: Tr.f("Morning stiffness: about %1$@ min this week, %2$@ min over the 4 weeks before.", ConditionStats.fmt(recent, 0), ConditionStats.fmt(base, 0)),
                    stat: Tr.f("%1$lld recent and %2$lld earlier mornings", rn, bn),
                    caveat: Tr.t("Bucketed self-report, so values are approximate."),
                    tone: .info, spark: spark.map { $0 },
                    clinicianLine: Tr.f("Morning stiffness averaged about %1$@ min over the last 7 days (prior 28 days: about %2$@ min).", ConditionStats.fmt(recent, 0), ConditionStats.fmt(base, 0)),
                    rank: 50))
            }
        } else if have >= 5 {
            part.direct.append(CIItem(id: "stiff.early", kind: .stiffness, status: .info,
                                      headline: Tr.f("Morning stiffness logged on %lld mornings so far. A trend line needs about a month.", have),
                                      tone: .info, spark: spark.map { $0 }, rank: 60))
        }

        // Correlates
        let primary = inp.medications.filter { ($0.intervalDays ?? 1) <= 2 }.max { $0.doses.count < $1.doses.count }
        func hoursSinceDose(_ i: Int) -> Double? {
            guard let med = primary, d.indices.contains(i) else { return nil }
            guard let ref = cal.date(bySettingHour: 7, minute: 0, second: 0, of: d[i].date) else { return nil }
            guard let last = med.doses.last(where: { $0 <= ref }) else { return nil }
            let h = ref.timeIntervalSince(last) / 3600
            return h <= 72 ? h : nil
        }
        typealias C = (id: String, label: String, get: (Int) -> Double?)
        let cands: [C] = [
            ("sleep", Tr.t("sleep duration"), { d[$0].sleepHours }),
            ("waso", Tr.t("time awake in the night"), { d[$0].waso }),
            ("dose", Tr.t("hours since your last dose"), { hoursSinceDose($0) }),
            ("humid", Tr.t("humidity"), { d[$0].humidity }),
            ("temp", Tr.t("temperature"), { d[$0].temperature }),
            ("pdrop", Tr.t("pressure drop"), { i in
                guard i > 0, let a = d[i - 1].pressureKPa, let b = d[i].pressureKPa else { return nil }
                return (a - b) * 10 })
        ]
        for c in cands {
            var xs: [Double] = [], ys: [Double] = []
            for i in 0..<n {
                guard clean(d, i), let y = d[i].stiffnessMin, let x = c.get(i) else { continue }
                xs.append(x); ys.append(y)
            }
            guard xs.count >= stiffNeed, let r = ConditionStats.spearman(xs, ys) else { continue }
            let rep = rhoRep(xs, ys, overall: r.rho)
            let cnt = xs.count
            part.tests.append(CITest(kind: .stiffness, group: "stiff." + c.id, p: r.p, effect: r.rho, minEffect: minRho,
                                     eligible: true, replicated: rep) { q, passes in
                guard passes else { return nil }
                let dir = r.rho > 0 ? Tr.t("longer") : Tr.t("shorter")
                let more = r.rho > 0 ? Tr.t("higher") : Tr.t("lower")
                return CIItem(id: "stiff.corr." + c.id, kind: .stiffness, status: .finding,
                              headline: Tr.f("When your %1$@ is %2$@, your morning stiffness tends to be %3$@.", c.label, more, dir),
                              stat: CIFmt.stat(n: cnt, label: "rho", value: r.rho, ci: r.ci, p: r.p, unit: Tr.t("mornings")),
                              confidence: CIFmt.conf(n: cnt, effect: r.rho, replicated: rep),
                              caveat: CIFmt.replicationNote(rep) ?? CIFmt.association,
                              citation: "BASDAI q6 / ACR tradition", discuss: true, tone: .info,
                              clinicianLine: Tr.f("Morning stiffness tracked with %1$@ (rho %2$@, n = %3$lld, q = %4$@).", c.label, ConditionStats.fmt(r.rho), cnt, ConditionStats.fmt(q)),
                              rank: q)
            })
        }
        return part
    }

    // MARK: 4. Personal weather-sensitivity test
    //
    // Pressure-drop days (>= 4 hPa fall vs the previous day's reading, from the
    // once-a-day EnvironmentalReading) are each matched to the nearest non-drop day
    // (within 21 days, >= 2 days away) with the closest previous-day pain, and the
    // paired pain differences are tested with a 5000-draw sign-flip permutation test.
    // Humidity and temperature are secondary Spearman tests. Needs 30+ days with a
    // pressure change and 8+ drop days. Evidence is mixed and the item says so:
    // Dixon WG et al. npj Digit Med 2019 (smartphone study, pain more likely on
    // humid, windy days; verified by search); Jena AB et al. BMJ 2017 (no link
    // between rain and joint/back pain clinic visits; verified by search).
    // The reading is a phone barometer sampled when the app opens, so day-to-day
    // differences include time-of-day noise - stated as a caveat.

    static let weatherDays = 30
    static let weatherDrops = 8

    static func weather(_ inp: CIInput) -> CIPart {
        let d = inp.days
        let n = d.count
        func drop(_ i: Int) -> Double? {
            guard i > 0, let a = d[i - 1].pressureKPa, let b = d[i].pressureKPa else { return nil }
            return (a - b) * 10   // kPa -> hPa
        }
        let valid = (0..<n).filter { drop($0) != nil }
        let dropDays = valid.filter { (drop($0) ?? 0) >= 4 }
        let others = valid.filter { (drop($0) ?? 0) < 4 }
        let cite = "Dixon 2019 (npj Digit Med); Jena 2017 (BMJ)"
        let mixed = Tr.t("Research is mixed: one large smartphone study linked pain to humid, windy days, while a claims study found no link with rain.")
        var part = CIPart(fallback: collecting(.weather, have: valid.count, need: weatherDays, unit: Tr.t("days"),
                                               detail: Tr.f("%1$lld of %2$lld pressure-drop days (4 hPa or more) seen so far.", dropDays.count, weatherDrops)))

        let enough = valid.count >= weatherDays && dropDays.count >= weatherDrops
        func make(outcome: @escaping (Int) -> Double?, id: String, label: String) {
            let diffs = ConditionStats.matchedDiffs(events: dropDays, pool: others,
                                                    key: { pain(d, $0 - 1) }, outcome: outcome)
            guard diffs.count >= weatherDrops, let m = GymBrainMath.mean(diffs), let s = GymBrainMath.sd(diffs), s > 0 else { return }
            let dz = m / s
            let p = ConditionStats.signFlipP(diffs)
            let se = (1 / Double(diffs.count) + dz * dz / (2 * Double(diffs.count))).squareRoot()
            let ci = (dz - 1.96 * se)...(dz + 1.96 * se)
            let k = diffs.count
            let half = k / 2
            let rep: Bool? = k >= 16 ? {
                func z(_ s: ArraySlice<Double>) -> Double? {
                    guard let mm = GymBrainMath.mean(Array(s)), let sd = GymBrainMath.sd(Array(s)), sd > 0 else { return nil }
                    return mm / sd
                }
                guard let a = z(diffs[..<half]), let b = z(diffs[half...]) else { return nil }
                let sg = dz >= 0 ? 1.0 : -1.0
                return a * sg >= floorD && b * sg >= floorD
            }() : nil
            let isPain = id == "pain"
            part.tests.append(CITest(kind: .weather, group: "wx.pressure." + id, p: p, effect: dz, minEffect: minD,
                                     eligible: enough && dz > 0, replicated: rep) { q, passes in
                if isPain {
                    if passes {
                        return CIItem(id: "wx.sensitive", kind: .weather, status: .finding,
                                      headline: Tr.f("You look pressure-sensitive: pain was higher on %lld pressure-drop days than on matched calm days.", k),
                                      detail: Tr.f("Average difference %@ points of pain (0-10).", ConditionStats.fmt(m, 1)),
                                      stat: CIFmt.stat(n: k, label: "dz", value: dz, ci: ci, p: p, unit: Tr.t("matched pairs")),
                                      confidence: CIFmt.conf(n: k, effect: dz, replicated: rep),
                                      advice: Tr.t("Pressure-drop alerts are likely useful for you. Planning gentler days around a forecast drop may help."),
                                      caveat: mixed + " " + Tr.t("The phone barometer is read once a day, so readings carry some noise."),
                                      citation: cite, discuss: true, tone: .caution,
                                      clinicianLine: Tr.f("Pain was higher on pressure-drop days (4 hPa or more) in %1$lld matched pairs (dz = %2$@, q = %3$@).", k, ConditionStats.fmt(dz), ConditionStats.fmt(q)),
                                      rank: q)
                    }
                    guard enough else { return nil }
                    return CIItem(id: "wx.notsensitive", kind: .weather, status: .noPattern,
                                  headline: Tr.f("Your data do not show pressure sensitivity (n = %1$lld matched pairs, p %2$@).", k, ConditionStats.pText(p)),
                                  detail: Tr.t("With this many drop days only fairly large effects can be detected, so a small one could still be hiding."),
                                  stat: CIFmt.stat(n: k, label: "dz", value: dz, ci: ci, p: p, unit: Tr.t("matched pairs")),
                                  advice: Tr.t("The generic pressure-drop alert may not be useful for you. Consider ignoring or muting it. Paya's alert itself is unchanged."),
                                  caveat: mixed, citation: cite, tone: .info,
                                  clinicianLine: Tr.f("No pain response to pressure drops detected (%lld matched pairs).", k),
                                  rank: 40)
                }
                guard passes else { return nil }
                return CIItem(id: "wx.flare", kind: .weather, status: .finding,
                              headline: Tr.t("Flare days were more common on pressure-drop days."),
                              stat: CIFmt.stat(n: k, label: "dz", value: dz, ci: ci, p: p, unit: Tr.t("matched pairs")),
                              confidence: CIFmt.conf(n: k, effect: dz, replicated: rep),
                              caveat: mixed, citation: cite, discuss: true, tone: .caution, rank: q)
            })
        }
        make(outcome: { pain(d, $0) }, id: "pain", label: "pain")
        make(outcome: { clean(d, $0) && d[$0].hasLog ? (d[$0].isFlare ? 1 : 0) : nil }, id: "flare", label: "flare")

        for (id, label, get): (String, String, (CIDay) -> Double?) in [
            ("humid", Tr.t("humidity"), { $0.humidity }), ("temp", Tr.t("temperature"), { $0.temperature })
        ] {
            var xs: [Double] = [], ys: [Double] = []
            for i in 0..<n {
                guard let x = get(d[i]), let y = pain(d, i) else { continue }
                xs.append(x); ys.append(y)
            }
            guard xs.count >= weatherDays, let r = ConditionStats.spearman(xs, ys) else { continue }
            let rep = rhoRep(xs, ys, overall: r.rho)
            let cnt = xs.count
            part.tests.append(CITest(kind: .weather, group: "wx." + id, p: r.p, effect: r.rho, minEffect: minRho,
                                     eligible: true, replicated: rep) { q, passes in
                guard passes else { return nil }
                let dir = r.rho > 0 ? Tr.t("higher") : Tr.t("lower")
                return CIItem(id: "wx.corr." + id, kind: .weather, status: .finding,
                              headline: Tr.f("Your joint pain tends to be %1$@ on days with higher %2$@.", dir, label),
                              stat: CIFmt.stat(n: cnt, label: "rho", value: r.rho, ci: r.ci, p: r.p, unit: Tr.t("days")),
                              confidence: CIFmt.conf(n: cnt, effect: r.rho, replicated: rep),
                              caveat: mixed, citation: cite, discuss: true, tone: .info, rank: q)
            })
        }
        if enough { part.fallback = noPattern(.weather, n: valid.count, text: Tr.t("No weather link found in your data so far.")) }
        return part
    }

    // MARK: 5. Illness vs flare
    //
    // Compares the latest day's wearable signals with the user's own 28 previous
    // days (illness days excluded): resting HR up, overnight wrist temperature up,
    // respiratory rate up, HRV down - each needs z >= 1.5 plus a minimum absolute
    // change (Paya heuristics). An infection-like signature needs the signals to
    // CONVERGE (3 of 4; 3 of 3 when wrist temperature is excluded). Wrist
    // temperature is excluded for female users unless CycleAwareEngine says the
    // user is NOT in the luteal phase, because the luteal offset (~0.2-0.5 C) would
    // otherwise mimic fever. A flare reads as joint-pain-led: pain well above
    // baseline without the systemic signature.
    // Sources: Mishra T et al. Nat Biomed Eng 2020 (pre-symptomatic infection
    // detection from resting HR / activity); Quer G et al. Nat Med 2021 (wearable
    // RHR/sleep/activity changes with COVID-19) - both from memory, unverified.
    // The 4-signal rule and cut-offs are Paya's own; this is not a diagnosis.

    static let illnessBaselineNeed = 14

    static func illness(_ inp: CIInput) -> CIPart {
        let d = inp.days
        let n = d.count
        let cite = "Mishra 2020 (Nat Biomed Eng); Quer 2021 (Nat Med) (unverified)"
        func signalCount(_ i: Int) -> Int {
            [d[i].rhr, d[i].hrv, d[i].resp, d[i].wristTemp].compactMap { $0 }.count
        }
        guard let t = (max(0, n - 2)..<n).reversed().first(where: { signalCount($0) >= 3 }) else {
            let baseDays = d.filter { $0.rhr != nil }.count
            return CIPart(fallback: baseDays < illnessBaselineNeed
                          ? collecting(.illness, have: baseDays, need: illnessBaselineNeed, unit: Tr.t("days with wearable data"))
                          : CIItem(id: "ill.nodata", kind: .illness, status: .info,
                                   headline: (max(0, n - 2)..<n).contains(where: { signalCount($0) >= 1 })
                                       ? Tr.t("Your device sent only some readings in the last 2 days. Paya needs 3 of 4 (resting heart rate, heart recovery, breathing, temperature) to compare today with your normal.")
                                       : Tr.t("No fresh wearable data from the last 2 days, so Paya cannot compare today with your normal.")))
        }
        let base = (max(0, t - 28)..<t).filter { !d[$0].illness }
        func z(_ get: (CIDay) -> Double?, floor: Double) -> (z: Double, delta: Double, have: Int)? {
            guard let v = get(d[t]) else { return nil }
            let vals = base.compactMap { get(d[$0]) }
            guard vals.count >= illnessBaselineNeed, let m = GymBrainMath.mean(vals), let s = GymBrainMath.sd(vals) else { return nil }
            return ((v - m) / max(s, floor), v - m, vals.count)
        }
        let rhr = z({ $0.rhr }, floor: 1.0)
        let hrv = z({ $0.hrv }, floor: 3.0)
        let resp = z({ $0.resp }, floor: 0.3)
        let temp = z({ $0.wristTemp }, floor: 0.1)
        let have = [rhr?.have, hrv?.have, resp?.have, temp?.have].compactMap { $0 }.max() ?? 0
        guard have >= illnessBaselineNeed else {
            return CIPart(fallback: collecting(.illness, have: have, need: illnessBaselineNeed, unit: Tr.t("days with wearable data")))
        }

        let tempUsable = !inp.female || (inp.cycleKnown && inp.luteal == false)
        var hits: [String] = []
        var usable = 0
        if let r = rhr { usable += 1; if r.z >= 1.5 && r.delta >= 3 { hits.append(Tr.f("resting heart rate +%@ bpm", ConditionStats.fmt(r.delta, 0))) } }
        if let h = hrv { usable += 1; if h.z <= -1.5 { hits.append(Tr.f("heart rate variability %@ ms", ConditionStats.fmt(h.delta, 0))) } }
        if let r = resp { usable += 1; if r.z >= 1.5 && r.delta >= 1 { hits.append(Tr.f("breathing rate +%@ per min", ConditionStats.fmt(r.delta, 1))) } }
        if tempUsable, let tp = temp { usable += 1; if tp.z >= 1.5 && tp.delta >= 0.3 { hits.append(Tr.f("wrist temperature +%@ C", ConditionStats.fmt(tp.delta, 1))) } }
        let needed = 3
        let signature = usable >= 3 && hits.count >= needed

        var painUp = false
        if let pt = pain(d, t) {
            let pv = base.compactMap { pain(d, $0) }
            if pv.count >= 7, let m = GymBrainMath.mean(pv) { painUp = pt >= max(4, m + 2) }
        }
        let tempNote: String? = (inp.female && !tempUsable)
            ? Tr.t("Wrist temperature was left out because it can rise in the second half of the menstrual cycle.") : nil
        let list = hits.joined(separator: ", ")
        let rest = Tr.t("Consider a rest day, fluids and easier movement.")

        var out: CIItem
        if signature && !painUp {
            out = CIItem(id: "ill.possible", kind: .illness, status: .finding,
                         headline: Tr.t("This looks more like a possible illness than a flare: several body-wide signals moved together while joint pain did not."),
                         detail: Tr.f("Signals vs your last 28 days: %@.", list),
                         stat: Tr.f("%1$lld of %2$lld signals converging", hits.count, usable),
                         advice: rest, caveat: (tempNote.map { $0 + " " } ?? "") + Tr.t("Paya's own rule. If this worries you, talk to your doctor."),
                         citation: cite, discuss: true, tone: .caution,
                         clinicianLine: Tr.f("Wearable signals suggested a possible infection rather than a flare on the latest day (%@).", list),
                         rank: 0.0001)
        } else if signature && painUp {
            out = CIItem(id: "ill.both", kind: .illness, status: .finding,
                         headline: Tr.t("Body-wide signals and joint pain are both up. This could be an illness on top of a flare."),
                         detail: Tr.f("Signals vs your last 28 days: %@.", list),
                         stat: Tr.f("%1$lld of %2$lld signals converging", hits.count, usable),
                         advice: rest, caveat: (tempNote.map { $0 + " " } ?? "") + Tr.t("Paya's own rule. If this worries you, talk to your doctor."),
                         citation: cite, discuss: true, tone: .caution, rank: 0.0001)
        } else if painUp {
            out = CIItem(id: "ill.flare", kind: .illness, status: .info,
                         headline: Tr.t("Joint pain is up without body-wide signals, which looks more like a flare than an infection."),
                         stat: Tr.f("%1$lld of %2$lld signals converging", hits.count, usable),
                         caveat: (tempNote.map { $0 + " " } ?? "") + Tr.t("Paya's own rule. If this worries you, talk to your doctor."),
                         citation: cite, discuss: true, tone: .info, rank: 30)
        } else {
            out = CIItem(id: "ill.clear", kind: .illness, status: .noPattern,
                         headline: Tr.t("No sign of illness today: your resting heart rate, heart rate variability, breathing and temperature are close to your normal."),
                         stat: Tr.f("%1$lld of %2$lld signals converging", hits.count, usable),
                         caveat: tempNote, tone: .positive, rank: 90)
        }
        return CIPart(direct: [out], fallback: out)
    }
}
