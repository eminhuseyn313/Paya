import Foundation

// MARK: - Condition insights engines, part B
// Safe training window, diet triggers, activity pacing, flare profile, stress lag.
// Same pre-registered guards as part A (see ConditionEnginesA.swift header).

extension ConditionEngines {

    // MARK: flare episodes (shared by flare profile and stress lag)

    struct Episode {
        let start: Int
        let end: Int
        var length: Int { end - start + 1 }
    }

    /// Runs of isFlare days; a single non-flare day between two flare days is
    /// treated as a blip and merged (Paya heuristic). Illness-only runs are dropped.
    static func episodes(_ d: [CIDay]) -> [Episode] {
        let flare = d.indices.filter { d[$0].hasLog && d[$0].isFlare }
        var out: [Episode] = []
        var s: Int?, e = 0
        for i in flare {
            if let st = s {
                if i - e <= 2 { e = i } else { out.append(Episode(start: st, end: e)); s = i; e = i }
            } else { s = i; e = i }
        }
        if let st = s { out.append(Episode(start: st, end: e)) }
        return out.filter { ep in (ep.start...ep.end).contains { !d[$0].illness } }
    }

    // MARK: 6. Personal safe-load window
    //
    // Each completed session is paired with the NEXT day: did the user log joint pain
    // (SorenessRegionLog kind .flare - DOMS is ignored)? Sessions where flare pain was
    // already logged on the session day, illness days and unobserved next days are
    // dropped. Load = session volume relative to the mean of the previous 28 days
    // (GymBrainMath.detrended, removes progressive-overload drift) and the session's
    // mean RPE. Rolling window = latest 60 sessions; Spearman (positive only) plus an
    // OLS slope. The "safe window" is the contiguous low-load bins whose next-day
    // pain rate is no higher than the overall rate. >= 30 sessions.
    // Source: Gabbett TJ. Br J Sports Med 2016 (training-load / injury relationship;
    // from memory, unverified). The binning and 60-session window are Paya heuristics.

    static let loadNeed = 30

    static func safeLoad(_ inp: CIInput) -> CIPart {
        let d = inp.days
        let n = d.count
        let allSessions = d.indices.compactMap { i -> (date: Date, value: Double)? in
            clean(d, i) ? d[i].sessionVolume.map { (d[i].date, $0) } : nil
        }
        let ratioByDate = Dictionary(GymBrainMath.detrended(allSessions, windowDays: 28, minPrior: 3).map { ($0.date, $0.value) },
                                     uniquingKeysWith: { a, _ in a })
        struct Row { let vol: Double; let ratio: Double; let rpe: Double?; let y: Double }
        var rows: [Row] = []
        for i in 0..<max(0, n - 2) {
            guard clean(d, i), clean(d, i + 1), d[i + 1].hasLog, let vol = d[i].sessionVolume,
                  let ratio = ratioByDate[d[i].date], d[i].flareRegions == 0 else { continue }
            rows.append(Row(vol: vol, ratio: ratio, rpe: d[i].sessionRPE, y: d[i + 1].flareRegions > 0 ? 1 : 0))
        }
        let all = rows.count
        rows = Array(rows.suffix(60))
        var part = CIPart(fallback: collecting(.safeLoad, have: all, need: loadNeed, unit: Tr.t("sessions"),
                                               detail: Tr.t("Log which joints hurt after training (flare, not just sore) so Paya can pair it with each session.")))
        guard all >= loadNeed else { return part }
        let cite = "Gabbett 2016 (BJSM) (unverified)"
        let ys = rows.map(\.y)
        let rate = (GymBrainMath.mean(ys) ?? 0)
        part.fallback = noPattern(.safeLoad, n: rows.count, text: Tr.t("No clear link between how hard you train and next-day joint pain so far."))
        guard (GymBrainMath.sd(ys) ?? 0) > 0 else { return part }

        // Volume ratio
        let xs = rows.map(\.ratio)
        if let rho = GymBrainMath.spearman(xs, ys) {
            let p = GymBrainMath.spearmanP(rho: rho, n: rows.count)
            let ci = ConditionStats.fisherCI(r: rho, n: Double(rows.count))
            let rep = rhoRep(xs, ys, overall: rho)
            let k = rows.count
            let slope = ConditionStats.slope(xs, ys)?.slope ?? 0
            // Safe window
            let sorted = rows.sorted { $0.ratio < $1.ratio }
            let bins = k >= 40 ? 4 : 3
            var safeHi: Double?
            var safeLo: Double?
            for b in 0..<bins {
                let lo = b * k / bins, hi = (b + 1) * k / bins
                let chunk = Array(sorted[lo..<hi])
                guard let r = GymBrainMath.mean(chunk.map(\.y)), r <= rate else { break }
                if b == 0 { safeLo = chunk.first?.ratio }
                safeHi = chunk.last?.ratio
            }
            let usual = GymBrainMath.median(rows.map { $0.vol / max($0.ratio, 0.01) }) ?? 0
            part.tests.append(CITest(kind: .safeLoad, group: "load.vol", p: p, effect: rho, minEffect: minRho,
                                     eligible: rho > 0 && safeHi != nil, replicated: rep) { q, passes in
                guard passes, let lo = safeLo, let hi = safeHi else { return nil }
                func pct(_ x: Double) -> Int { Int((x * 100 / 5).rounded()) * 5 }
                let window = Tr.f("%1$lld to %2$lld%% of your usual session volume (about %3$lld to %4$lld kg)",
                                  pct(lo), pct(hi), Int((lo * usual).rounded()), Int((hi * usual).rounded()))
                return CIItem(id: "load.vol", kind: .safeLoad, status: .finding,
                              headline: Tr.f("Your comfortable range looks like %@.", window),
                              detail: Tr.f("Each +10%% of session volume went with about %@ more points in the chance of joint pain the next day.", ConditionStats.fmt(slope * 10, 1)),
                              stat: CIFmt.stat(n: k, label: "rho", value: rho, ci: ci, p: p, unit: Tr.t("sessions")),
                              confidence: CIFmt.conf(n: k, effect: rho, replicated: rep),
                              advice: Tr.t("Treat this as a guide, not a limit. Talk to your clinician or physio before pushing past it."),
                              caveat: (CIFmt.replicationNote(rep) ?? CIFmt.association) + " " + Tr.t("Based on your latest 60 sessions; the window moves as you do."),
                              citation: cite, discuss: true, tone: .caution,
                              clinicianLine: Tr.f("Next-day joint pain became more likely as session volume rose (rho %1$@, n = %2$lld sessions, q = %3$@).", ConditionStats.fmt(rho), k, ConditionStats.fmt(q)),
                              rank: q)
            })
        }

        // Effort (RPE)
        let rr = rows.compactMap { r in r.rpe.map { ($0, r.y) } }
        if rr.count >= loadNeed, let rho = GymBrainMath.spearman(rr.map(\.0), rr.map(\.1)) {
            let p = GymBrainMath.spearmanP(rho: rho, n: rr.count)
            let ci = ConditionStats.fisherCI(r: rho, n: Double(rr.count))
            let rep = rhoRep(rr.map(\.0), rr.map(\.1), overall: rho)
            let k = rr.count
            let med = GymBrainMath.median(rr.map(\.0)) ?? 8
            part.tests.append(CITest(kind: .safeLoad, group: "load.rpe", p: p, effect: rho, minEffect: minRho,
                                     eligible: rho > 0, replicated: rep) { q, passes in
                guard passes else { return nil }
                let hi = rr.filter { $0.0 > med }.map(\.1), lo = rr.filter { $0.0 <= med }.map(\.1)
                let a = Int(((GymBrainMath.mean(hi) ?? 0) * 100).rounded()), b = Int(((GymBrainMath.mean(lo) ?? 0) * 100).rounded())
                return CIItem(id: "load.rpe", kind: .safeLoad, status: .finding,
                              headline: Tr.f("Harder sessions (average effort above %@ out of 10) were more often followed by joint pain.", ConditionStats.fmt(med, 1)),
                              detail: Tr.f("Joint pain the next day after %1$lld%% of harder sessions vs %2$lld%% of easier ones.", a, b),
                              stat: CIFmt.stat(n: k, label: "rho", value: rho, ci: ci, p: p, unit: Tr.t("sessions")),
                              confidence: CIFmt.conf(n: k, effect: rho, replicated: rep),
                              advice: Tr.t("Keeping a rep or two in reserve on most sets is a common way to stay under this. Discuss training load with your clinician or physio."),
                              caveat: CIFmt.replicationNote(rep) ?? CIFmt.association,
                              citation: cite, discuss: true, tone: .caution, rank: q)
            })
        }
        return part
    }

    // MARK: 7. Diet-trigger discovery
    //
    // Pre-registered candidates: alcohol tag, sugar, fat, sodium, low fibre. Each is
    // tested at lags 0, 1 and 2 days against joint pain (Spearman, autocorrelation-
    // adjusted p). Only the expected direction counts (alcohol/sugar/fat/sodium up
    // with pain, fibre down); the best lag per food is kept and at most TWO foods are
    // ever shown, after BH across every test in the whole card. >= 40 days. The
    // suggestion is a structured 2-3 week experiment, never a restrictive diet on
    // its own. Days with under 800 kcal logged are treated as not logged. Direction
    // choices are plausibility priors, not published thresholds.

    static let dietNeed = 40

    static func diet(_ inp: CIInput) -> CIPart {
        let d = inp.days
        let n = d.count
        typealias C = (id: String, label: String, harmful: Bool, get: (CIDay) -> Double?)
        let cands: [C] = [
            ("alcohol", Tr.t("alcohol"), true, { $0.alcohol.map { $0 ? 1 : 0 } ?? ($0.calories != nil ? 0 : nil) }),
            ("sugar", Tr.t("sugar"), true, { $0.sugarG }),
            ("fat", Tr.t("fat"), true, { $0.fatG }),
            ("sodium", Tr.t("sodium"), true, { $0.sodiumMg }),
            ("fiber", Tr.t("fibre"), false, { $0.fiberG })
        ]
        var tests: [CITest] = []
        var have = 0
        for c in cands {
            for lag in 0...2 {
                var xs: [Double] = [], ys: [Double] = []
                for i in 0..<n {
                    guard clean(d, i), let x = c.get(d[i]), let y = pain(d, i + lag) else { continue }
                    xs.append(x); ys.append(y)
                }
                if lag == 0 { have = max(have, xs.count) }
                guard xs.count >= dietNeed, (GymBrainMath.sd(xs) ?? 0) > 0, let r = ConditionStats.spearman(xs, ys) else { continue }
                let rep = rhoRep(xs, ys, overall: r.rho)
                let cnt = xs.count
                tests.append(CITest(kind: .diet, group: "diet." + c.id, p: r.p, effect: r.rho, minEffect: minRho,
                                    eligible: c.harmful ? r.rho > 0 : r.rho < 0, replicated: rep) { q, passes in
                    guard passes else { return nil }
                    let when = lag == 0 ? Tr.t("the same day") : (lag == 1 ? Tr.t("the next day") : Tr.t("two days later"))
                    let head = c.harmful
                        ? Tr.f("Days with more %1$@ tend to be followed by more joint pain %2$@.", c.label, when)
                        : Tr.f("Days with less %1$@ tend to be followed by more joint pain %2$@.", c.label, when)
                    let exp = c.harmful
                        ? CIExperiment(title: Tr.f("3-week test: less %@", c.label),
                                       notes: Tr.t("Change only this for 2-3 weeks and keep everything else steady. Not a restrictive diet - talk to your clinician or dietitian first."))
                        : CIExperiment(title: Tr.f("3-week test: more %@", c.label),
                                       notes: Tr.t("Change only this for 2-3 weeks and keep everything else steady. Not a restrictive diet - talk to your clinician or dietitian first."))
                    return CIItem(id: "diet." + c.id, kind: .diet, status: .finding, headline: head,
                                  stat: CIFmt.stat(n: cnt, label: "rho", value: r.rho, ci: r.ci, p: r.p, unit: Tr.t("days")),
                                  confidence: CIFmt.conf(n: cnt, effect: r.rho, replicated: rep),
                                  advice: Tr.t("The best way to check is a structured 2-3 week experiment, not cutting foods out for good."),
                                  caveat: (CIFmt.replicationNote(rep) ?? "") + " " + Tr.t("Only what you logged is counted; meals can be incomplete."),
                                  discuss: true, tone: .info, experiment: exp,
                                  clinicianLine: Tr.f("Possible dietary pattern: %1$@ (lag %2$lld d) vs joint pain (rho %3$@, n = %4$lld, q = %5$@).", c.label, lag, ConditionStats.fmt(r.rho), cnt, ConditionStats.fmt(q)),
                                  rank: q)
                })
            }
        }
        let fb = have < dietNeed
            ? collecting(.diet, have: have, need: dietNeed, unit: Tr.t("days"),
                         detail: Tr.t("Needs days where you logged meals and pain."))
            : noPattern(.diet, n: have, text: Tr.t("No food or drink stands out as a likely trigger in your data so far."))
        return CIPart(tests: tests, direct: [], fallback: fb)
    }

    // MARK: 8. Boom-bust pacing
    //
    // Spike day = steps above 2x the user's median daily steps (Paya heuristic).
    // Each spike day is matched to the closest non-spike day by that day's pain
    // (guards against regression to the mean), and next-day pain is compared with a
    // sign-flip permutation test. >= 30 days, >= 4 spike days. The suggested floor /
    // ceiling are 0.6x and 1.5x the median - heuristics, not published values.
    // "Boom-bust" pacing is a standard chronic-pain management concept.

    static let pacingNeed = 30

    static func pacing(_ inp: CIInput) -> CIPart {
        let d = inp.days
        let n = d.count
        let valid = (0..<max(0, n - 1)).filter { clean(d, $0) && d[$0].steps != nil && pain(d, $0 + 1) != nil && pain(d, $0) != nil }
        var part = CIPart(fallback: collecting(.pacing, have: valid.count, need: pacingNeed, unit: Tr.t("days")))
        guard valid.count >= pacingNeed, let med = GymBrainMath.median(valid.compactMap { d[$0].steps }), med > 0 else { return part }
        let spikes = valid.filter { (d[$0].steps ?? 0) > 2 * med }
        let others = valid.filter { (d[$0].steps ?? 0) <= 2 * med }
        part.fallback = spikes.count < 4
            ? collecting(.pacing, have: spikes.count, need: 4, unit: Tr.t("big-step days"),
                         detail: Tr.t("Counts days with more than double your usual steps."))
            : noPattern(.pacing, n: valid.count, text: Tr.t("No clear pain after your biggest step days so far."))
        guard spikes.count >= 4 else { return part }
        let diffs = ConditionStats.matchedDiffs(events: spikes, pool: others, key: { pain(d, $0) },
                                                outcome: { pain(d, $0 + 1) })
        guard diffs.count >= 4, let m = GymBrainMath.mean(diffs), let s = GymBrainMath.sd(diffs), s > 0 else { return part }
        let dz = m / s
        let p = ConditionStats.signFlipP(diffs)
        let k = diffs.count
        let se = (1 / Double(k) + dz * dz / (2 * Double(k))).squareRoot()
        let ci = (dz - 1.96 * se)...(dz + 1.96 * se)
        let half = k / 2
        let rep: Bool? = k >= 8 ? {
            func z(_ sl: ArraySlice<Double>) -> Double? {
                guard let mm = GymBrainMath.mean(Array(sl)), let sd = GymBrainMath.sd(Array(sl)), sd > 0 else { return nil }
                return mm / sd
            }
            guard let a = z(diffs[..<half]), let b = z(diffs[half...]) else { return nil }
            return a >= floorD && b >= floorD
        }() : nil
        let ceiling = Int((med * 1.5 / 100).rounded()) * 100
        let floor = Int((med * 0.6 / 100).rounded()) * 100
        part.tests.append(CITest(kind: .pacing, group: "pace", p: p, effect: dz, minEffect: minD,
                                 eligible: dz > 0, replicated: rep) { q, passes in
            guard passes else { return nil }
            return CIItem(id: "pace", kind: .pacing, status: .finding,
                          headline: Tr.f("After your biggest step days (over %lld steps), your pain tends to be higher the next day.", Int((med * 2 / 100).rounded()) * 100),
                          detail: Tr.f("A steadier range might be roughly %1$lld to %2$lld steps a day (about 0.6x to 1.5x your usual %3$lld).", floor, ceiling, Int(med.rounded())),
                          stat: CIFmt.stat(n: k, label: "dz", value: dz, ci: ci, p: p, unit: Tr.t("matched pairs")),
                          confidence: CIFmt.conf(n: k, effect: dz, replicated: rep),
                          advice: Tr.t("Spreading activity evenly, with planned rests, is the usual way to avoid boom and bust. The floor and ceiling are Paya's own rule of thumb."),
                          caveat: CIFmt.replicationNote(rep) ?? CIFmt.association,
                          discuss: true, tone: .caution,
                          clinicianLine: Tr.f("Pain was higher the day after very high step counts (dz %1$@, %2$lld matched pairs, q = %3$@).", ConditionStats.fmt(dz), k, ConditionStats.fmt(q)),
                          rank: q)
        })
        return part
    }

    // MARK: 9. Flare duration / recovery profile
    //
    // Descriptive only (no test, so no p-value): episode length from runs of flare
    // days, shown as a range. For each finished episode, the last 2 flare days are
    // inspected for rest (no training), a logged medication dose, and above-median
    // sleep; a feature is only reported if it applies to at least 60% of episodes
    // (Paya heuristic). Needs >= 3 finished episodes.

    static let flareNeed = 3

    static func flareProfile(_ inp: CIInput) -> CIPart {
        let d = inp.days
        let n = d.count
        let eps = episodes(d)
        let done = eps.filter { $0.end <= n - 3 }
        let fb = collecting(.flareProfile, have: done.count, need: flareNeed, unit: Tr.t("finished flares"),
                            detail: Tr.t("Mark flare days in the Health tab so Paya can see how long they last."))
        guard done.count >= flareNeed else { return CIPart(fallback: fb) }
        let lens = done.map { Double($0.length) }
        let lo = Int(lens.min() ?? 0), hi = Int(lens.max() ?? 0)
        let med = GymBrainMath.median(lens) ?? 0
        let firstLog = d.firstIndex { $0.hasLog } ?? 0
        let observed = n - firstLog
        let perQuarter: Double? = observed >= 60 ? Double(eps.count) * 91.0 / Double(observed) : nil

        // Recovery features
        let cal = Calendar.current
        let start = d.first?.date ?? .now
        let doseDays = Set(inp.medications.flatMap { $0.doses }.map { cal.dateComponents([.day], from: start, to: cal.startOfDay(for: $0)).day ?? -1 })
        let trainsAtAll = d.filter { $0.sessionVolume != nil }.count >= 5
        let sleepMed = GymBrainMath.median(d.compactMap { $0.sleepHours })
        var rest = 0, restN = 0, dose = 0, doseN = 0, sleepHi = 0, sleepN = 0
        for ep in done {
            let w = [max(0, ep.end - 1), ep.end]
            if trainsAtAll { restN += 1; if w.allSatisfy({ d[$0].sessionVolume == nil }) { rest += 1 } }
            if !doseDays.isEmpty { doseN += 1; if w.contains(where: { doseDays.contains($0) }) { dose += 1 } }
            if let sm = sleepMed, let avg = GymBrainMath.mean(w.compactMap { d[$0].sleepHours }) { sleepN += 1; if avg > sm { sleepHi += 1 } }
        }
        var feats: [String] = []
        func add(_ k: Int, _ m: Int, _ text: String) {
            if m >= flareNeed, Double(k) / Double(m) >= 0.6 { feats.append(Tr.f(text, k, m)) }
        }
        add(rest, restN, "no training in the last 2 flare days (%1$lld of %2$lld flares)")
        add(dose, doseN, "a medication dose logged in the last 2 flare days (%1$lld of %2$lld flares)")
        add(sleepHi, sleepN, "above-median sleep in the last 2 flare days (%1$lld of %2$lld flares)")

        let head = Tr.f("Your finished flares lasted %1$lld to %2$lld days.", lo, hi)
        let detail = feats.isEmpty
            ? Tr.t("No consistent pattern in the 2 days before they settled.")
            : Tr.f("Before they settled you often had: %@.", feats.joined(separator: "; "))
        var clin = Tr.f("%1$lld flares in the logged period; median duration %2$@ days (range %3$lld to %4$lld).", eps.count, ConditionStats.fmt(med, 0), lo, hi)
        if let q = perQuarter { clin += " " + Tr.f("About %@ flares per quarter.", ConditionStats.fmt(q, 1)) }
        let item = CIItem(id: "flare.profile", kind: .flareProfile, status: .info, headline: head, detail: detail,
                          stat: Tr.f("n = %lld finished flares", done.count),
                          confidence: Tr.t("Early signal"),
                          caveat: Tr.t("A description of your own past flares, not a forecast. Ranges only; with few flares they will shift."),
                          discuss: true, tone: .info, clinicianLine: clin, rank: 20)
        return CIPart(direct: [item], fallback: item)
    }

    // MARK: 10. Stress before flare
    //
    // Event study at lag 1-2 days BEFORE a flare starts only (so stress that follows
    // pain cannot be counted). Pre-onset days are compared with ordinary flare-free
    // days (not in a flare, not in the 3 days after one, not illness) using Cohen d
    // and a 5000-draw label-permutation test. Predictors, fixed in advance: a
    // high-stress tag, and low HRV (negative z vs the previous 28 days) as a proxy.
    // Needs >= 4 flare onsets. Early pain could still raise stress, so the caveat says
    // the direction cannot be proven. Background: daily-diary studies of stress and
    // pain in arthritis (Zautra and colleagues) - exact citation unverified.

    static let stressNeed = 4

    static func stress(_ inp: CIInput) -> CIPart {
        let d = inp.days
        let n = d.count
        let eps = episodes(d)
        let onsets = eps.filter { $0.start >= 30 }
        var part = CIPart(fallback: collecting(.stress, have: onsets.count, need: stressNeed, unit: Tr.t("flare starts"),
                                               detail: Tr.t("Counts flares that began after a month of data.")))
        guard onsets.count >= stressNeed else { return part }
        part.fallback = noPattern(.stress, n: onsets.count, text: Tr.t("No stress signal stands out before your flares so far."))

        var excluded = Set<Int>()
        var pre = Set<Int>()
        for ep in eps {
            for i in ep.start...ep.end { excluded.insert(i) }
            for i in (ep.end + 1)...(ep.end + 3) { excluded.insert(i) }
            for i in max(0, ep.start - 2)..<ep.start { pre.insert(i); excluded.insert(i) }
        }
        func hrvStress(_ i: Int) -> Double? {
            guard let v = d[i].hrv else { return nil }
            let vals = (max(0, i - 28)..<i).compactMap { d[$0].illness ? nil : d[$0].hrv }
            guard vals.count >= 10, let m = GymBrainMath.mean(vals), let s = GymBrainMath.sd(vals) else { return nil }
            return -(v - m) / max(s, 3)
        }
        typealias P = (id: String, label: String, get: (Int) -> Double?)
        let preds: [P] = [
            ("tag", Tr.t("high-stress days"), { d[$0].highStress.map { $0 ? 1 : 0 } }),
            ("hrv", Tr.t("low HRV"), { hrvStress($0) })
        ]
        let preIdx = onsets.flatMap { ep in [ep.start - 1, ep.start - 2] }.filter { d.indices.contains($0) && !d[$0].isFlare && !d[$0].illness }
        for p in preds {
            var rows: [(idx: Int, flag: Bool, v: Double)] = []
            for i in preIdx { if let v = p.get(i) { rows.append((i, true, v)) } }
            for i in 0..<n where !excluded.contains(i) && !d[i].illness && d[i].hasLog {
                if let v = p.get(i) { rows.append((i, false, v)) }
            }
            rows.sort { $0.idx < $1.idx }
            let a = rows.filter { !$0.flag }.map(\.v), b = rows.filter { $0.flag }.map(\.v)
            guard b.count >= 4, a.count >= 15, let df = ConditionStats.compare(a, b) else { continue }
            let perm = ConditionStats.labelPermP(a, b)
            let rep = dRep(rows.map { ($0.flag, $0.v) }, overall: df.d)
            let isTag = p.id == "tag"
            part.tests.append(CITest(kind: .stress, group: "stress." + p.id, p: perm, effect: df.d, minEffect: minD,
                                     eligible: df.d > 0, replicated: rep) { q, passes in
                guard passes else { return nil }
                let head: String
                if isTag {
                    let x = Int(((GymBrainMath.mean(b) ?? 0) * 100).rounded()), y = Int(((GymBrainMath.mean(a) ?? 0) * 100).rounded())
                    head = Tr.f("In the 2 days before a flare started, %1$lld%% were high-stress days vs %2$lld%% of other days.", x, y)
                } else {
                    head = Tr.t("In the 2 days before a flare started, your HRV tended to be lower than your usual.")
                }
                return CIItem(id: "stress." + p.id, kind: .stress, status: .finding, headline: head,
                              stat: CIFmt.stat(n: df.na + df.nb, label: "d", value: df.d, ci: df.ci, p: perm, unit: Tr.t("days")),
                              confidence: CIFmt.conf(n: onsets.count, effect: df.d, replicated: rep),
                              advice: Tr.t("Short, regular wind-down habits on busy days are worth testing. If stress is heavy, discuss support with your clinician."),
                              caveat: (CIFmt.replicationNote(rep) ?? "") + " " + Tr.t("Only the 2 days before onset are used, but early pain could still raise stress, so direction cannot be proven."),
                              citation: nil, discuss: true, tone: .info,
                              clinicianLine: Tr.f("Stress marker (%1$@) was higher in the 2 days before flare onset (d = %2$@, %3$lld flares, q = %4$@).", p.label, ConditionStats.fmt(df.d), onsets.count, ConditionStats.fmt(q)),
                              rank: q)
            })
        }
        return part
    }
}
