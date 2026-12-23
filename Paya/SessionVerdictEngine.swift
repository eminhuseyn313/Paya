import Foundation

// MARK: - Session Verdict Engine
//
// Turns the raw numbers on the post-workout summary (volume, TRIMP, HR zones,
// HR recovery, set RPE) into a plain-language read: one headline, up to three
// "what this means" bullets, and one concrete next step. Pure value in, value
// out — no SwiftData, no SwiftUI — so it can be unit-tested with hand-built
// snapshots. Every sentence is tied to a number that is computed from the
// logged sets or the stored HR samples; nothing is guessed.
//
// Sources / grounding (association, not causation; marked where unverified):
//  - TRIMP: Banister EW (1991), "Modeling elite athletic performance" — already
//    implemented in SessionStrainCalculator; we reuse its band labels. TRIMP was
//    designed for endurance sport, so for lifting it is only a personal yardstick
//    (comparison against the user's own recent sessions, not against other people).
//  - HR zones in resistance training: HR rises during sets and falls in the
//    rests, so Z1-Z2 dominance is normal for lifting; HR is a weak proxy of the
//    hypertrophy/strength stimulus, which is driven mainly by mechanical tension
//    and proximity to failure (Schoenfeld BJ 2010, J Strength Cond Res 24(10)).
//  - HR recovery: Cole CR et al. 1999, NEJM 341:1351 (<=12 bpm drop at 1 min
//    after a treadmill test was flagged). Not validated after lifting, so the UI
//    only frames it as a personal trend.
//  - RPE: Zourdos MC et al. 2016, J Strength Cond Res 30(1) — RIR-based RPE
//    scale (RPE 10 = no reps left, RPE 8 ≈ 2 reps in reserve).
//  - Next-step timing: ~48 h before training the same muscles hard again is a
//    common guideline (e.g. Schoenfeld BJ, Ogborn D, Krieger JW 2016 on weekly
//    frequency; exact 48 h figure is a rule of thumb) (unverified).
//  - Deload cadence comes from DeloadEngine (Israetel/RP guidance), not re-derived.
//  - Epley e1RM (w * (1 + reps/30)) is the same formula already used by the
//    completion sheet's PR detection.
//
// The "high effort" thresholds (TRIMP >= 60 i.e. the calculator's "Hard" band,
// or mean set RPE >= 9) and the +/-5% "about the same" volume band are this
// app's own choices, not published cut-offs (unverified).

enum SessionVerdictEngine {

    // MARK: Input (plain values)

    struct SetSnap {
        let weightKg: Double
        let reps: Int
        let rpe: Int            // 0 = not rated
        /// Real work in kg (per-hand, bodyweight, both sides). nil = old style weight x reps.
        var volumeKg: Double? = nil
        /// Real estimated 1RM in kg. nil = old style.
        var e1RMKg: Double? = nil
    }

    struct ExerciseSnap {
        let name: String
        let muscleGroup: String
        let sets: [SetSnap]     // completed sets only, in performed order

        var volume: Double { sets.reduce(0) { $0 + ($1.volumeKg ?? $1.weightKg * Double($1.reps)) } }
        var reps: Int { sets.reduce(0) { $0 + $1.reps } }
        /// Best estimated 1RM among loaded sets (Epley).
        var topE1RM: Double? {
            sets.filter { $0.weightKg > 0 && $0.reps > 0 }
                .map { $0.e1RMKg ?? LoadMath.e1RM(weight: $0.weightKg, reps: $0.reps) }
                .max()
        }
        /// Heaviest set (ties broken by reps) — used to word progress.
        var topSet: SetSnap? {
            sets.filter { $0.weightKg > 0 && $0.reps > 0 }
                .max { ($0.weightKg, $0.reps) < ($1.weightKg, $1.reps) }
        }
        var avgRPE: Double? {
            let r = sets.filter { $0.rpe > 0 }.map { Double($0.rpe) }
            return r.isEmpty ? nil : r.reduce(0, +) / Double(r.count)
        }
        var key: String { SessionVerdictEngine.normalize(name) }
    }

    struct SessionSnap {
        let exercises: [ExerciseSnap]
        let trimp: Double?
        let peakHR: Int?
        let avgHR: Int?
        let hrRecovery60: Int?
        let zoneSeconds: [Int]?     // [Z1...Z5]

        init(exercises: [ExerciseSnap], trimp: Double? = nil, peakHR: Int? = nil, avgHR: Int? = nil,
             hrRecovery60: Int? = nil, zoneSeconds: [Int]? = nil) {
            self.exercises = exercises
            self.trimp = trimp
            self.peakHR = peakHR
            self.avgHR = avgHR
            self.hrRecovery60 = hrRecovery60
            self.zoneSeconds = zoneSeconds
        }

        var totalSets: Int { exercises.reduce(0) { $0 + $1.sets.count } }
        var totalReps: Int { exercises.reduce(0) { $0 + $1.reps } }
        var volume: Double { exercises.reduce(0) { $0 + $1.volume } }
        var avgRPE: Double? {
            let r = exercises.flatMap { $0.sets }.filter { $0.rpe > 0 }.map { Double($0.rpe) }
            return r.isEmpty ? nil : r.reduce(0, +) / Double(r.count)
        }
        var zoneTotal: Int { (zoneSeconds ?? []).reduce(0, +) }
        var hasHR: Bool { (trimp ?? 0) > 0 && zoneTotal > 0 }
        /// Share (0...1) of tracked zone time spent in Zones 1-2.
        var lowZoneShare: Double? {
            guard let z = zoneSeconds, zoneTotal > 0, z.count >= 5 else { return nil }
            return Double(z[0] + z[1]) / Double(zoneTotal)
        }
        var highZoneShare: Double? {
            guard let z = zoneSeconds, zoneTotal > 0, z.count >= 5 else { return nil }
            return Double(z[2] + z[3] + z[4]) / Double(zoneTotal)
        }
    }

    struct Context {
        var deloadDue = false
        var weeksTrained = 0
        /// TRIMP of the user's recent earlier sessions (newest first), for a personal baseline.
        var recentTrimps: [Double] = []
        var useLbs = false
        init(deloadDue: Bool = false, weeksTrained: Int = 0, recentTrimps: [Double] = [], useLbs: Bool = false) {
            self.deloadDue = deloadDue
            self.weeksTrained = weeksTrained
            self.recentTrimps = recentTrimps
            self.useLbs = useLbs
        }
    }

    // MARK: Output

    enum Kind: Equatable { case baseline, moreWork, similar, lighter }

    enum Metric: String, CaseIterable {
        case volume, trimp, zones, hrRecovery, effort, progress
    }

    enum Driver: Equatable {
        case sets(cur: Int, prev: Int)
        case repsPerSet(cur: Double, prev: Double)
        case loadPerRep(cur: Double, prev: Double)     // kg
        case skipped([String])
        case added([String])
        case mixed
    }

    struct Bullet: Identifiable {
        let id = UUID()
        let metric: Metric
        let text: String
    }

    struct Verdict {
        let kind: Kind
        let headline: String
        let bullets: [Bullet]
        let nextStep: String
        /// Honest note about thin data (no HR, first session, no previous). nil when data is rich.
        let dataNote: String?
        let volumeDeltaPercent: Double?
        let driver: Driver?
        let isHighEffort: Bool
        /// Metrics worth a "?" explainer in the UI (only those actually present).
        let metrics: [Metric]
    }

    // MARK: Entry point

    static func verdict(current: SessionSnap, previous: SessionSnap?, context: Context = Context()) -> Verdict {
        let highEffort = isHighEffort(current)

        // --- Volume vs previous -------------------------------------------------
        var kind: Kind = .baseline
        var deltaPct: Double? = nil
        var driver: Driver? = nil
        var volumeBullet: Bullet? = nil

        if let prev = previous, prev.totalSets > 0, current.totalSets > 0 {
            let useVolume = prev.volume > 0 && current.volume > 0
            let curM = useVolume ? current.volume : Double(current.totalReps)
            let prevM = useVolume ? prev.volume : Double(prev.totalReps)
            if prevM > 0 {
                let pct = (curM - prevM) / prevM * 100
                deltaPct = pct
                kind = pct >= 5 ? .moreWork : (pct <= -5 ? .lighter : .similar)
                driver = Self.driver(current: current, previous: prev, useVolume: useVolume, deltaPct: pct)
                volumeBullet = Bullet(
                    metric: .volume,
                    text: volumeText(current: current, previous: prev, pct: pct, driver: driver, useVolume: useVolume, context: context)
                )
            }
        }

        // --- Bullets -------------------------------------------------------------
        var bullets: [Bullet] = []
        if let v = volumeBullet { bullets.append(v) }
        if let e = effortBullet(current: current, context: context) { bullets.append(e) }
        if bullets.count < 3 {
            if let r = current.hrRecovery60, r > 0 {
                bullets.append(Bullet(metric: .hrRecovery, text: Tr.f(
                    "Your heart rate dropped %lld bpm in the first minute after your last effort. Treat this as a personal trend marker, not a score.", r)))
            } else if let p = previous, let prog = progressBullet(current: current, previous: p, context: context) {
                bullets.append(prog)
            }
        }

        // --- Data note -----------------------------------------------------------
        var notes: [String] = []
        if previous == nil || kind == .baseline {
            notes.append(Tr.t("This is your first logged session of this type, so there is nothing to compare it with yet."))
        }
        if !current.hasHR && current.avgRPE == nil {
            notes.append(Tr.t("No heart-rate data or set RPE was recorded, so effort can't be judged. Connect a heart-rate monitor or rate your sets next time."))
        } else if !current.hasHR {
            notes.append(Tr.t("No heart-rate data was recorded, so effort is based on your set RPE only."))
        }

        var shown: [Metric] = []
        for m in [Metric.volume, .trimp, .zones, .effort, .hrRecovery, .progress] {
            switch m {
            case .volume: if volumeBullet != nil { shown.append(m) }
            case .trimp, .zones: if current.hasHR { shown.append(m) }
            case .effort: if current.avgRPE != nil { shown.append(m) }
            case .hrRecovery: if (current.hrRecovery60 ?? 0) > 0 { shown.append(m) }
            case .progress: if bullets.contains(where: { $0.metric == .progress }) { shown.append(m) }
            }
        }

        return Verdict(
            kind: kind,
            headline: headline(kind: kind, highEffort: highEffort, hasData: current.totalSets > 0),
            bullets: Array(bullets.prefix(3)),
            nextStep: nextStep(current: current, previous: previous, kind: kind, driver: driver, highEffort: highEffort, context: context),
            dataNote: notes.isEmpty ? nil : notes.joined(separator: " "),
            volumeDeltaPercent: deltaPct,
            driver: driver,
            isHighEffort: highEffort,
            metrics: shown
        )
    }

    // MARK: Effort

    static func isHighEffort(_ s: SessionSnap) -> Bool {
        if let t = s.trimp, t >= 60 { return true }          // "Hard" band in SessionStrainCalculator
        if let r = s.avgRPE, r >= 9 { return true }
        return false
    }

    static func isLowEffort(_ s: SessionSnap) -> Bool {
        if let t = s.trimp, t > 0 { return t < 30 && (s.avgRPE ?? 0) < 8 }   // "Light" band
        if let r = s.avgRPE { return r <= 6 }
        return false
    }

    // MARK: Headline

    private static func headline(kind: Kind, highEffort: Bool, hasData: Bool) -> String {
        guard hasData else { return Tr.t("Not enough completed sets to read this session yet.") }
        switch (kind, highEffort) {
        case (.baseline, true):  return Tr.t("Session logged. A demanding one. It is now your starting point.")
        case (.baseline, false): return Tr.t("Session logged. It is now your starting point for next time.")
        case (.moreWork, true):  return Tr.t("A demanding session: more work than last time at a high effort.")
        case (.moreWork, false): return Tr.t("A step forward: you did more total work than last time.")
        case (.similar, true):   return Tr.t("A hard session at about the same volume as last time.")
        case (.similar, false):  return Tr.t("A steady session: about the same total work as last time.")
        case (.lighter, true):   return Tr.t("Less volume than last time, but still a demanding session.")
        case (.lighter, false):  return Tr.t("A lighter session than last time — light days are a normal part of training.")
        }
    }

    // MARK: Volume driver

    /// Decomposes the volume change as sets x reps-per-set x load-per-rep:
    /// ln(V1/V0) = ln(S1/S0) + ln(R1S1 / R0S0) + ln(L1/L0). The factor with the
    /// largest |ln| is the main driver. Skipped/added exercises are checked first
    /// because they explain a change better than averages do.
    static func driver(current: SessionSnap, previous: SessionSnap, useVolume: Bool, deltaPct: Double) -> Driver {
        let curKeys = Set(current.exercises.map(\.key))
        let prevKeys = Set(previous.exercises.map(\.key))
        func measure(_ e: ExerciseSnap) -> Double { useVolume ? e.volume : Double(e.reps) }
        let curTotal = current.exercises.reduce(0) { $0 + measure($1) }
        let prevTotal = previous.exercises.reduce(0) { $0 + measure($1) }
        let change = curTotal - prevTotal

        let skipped = previous.exercises.filter { !curKeys.contains($0.key) }
        let added = current.exercises.filter { !prevKeys.contains($0.key) }
        let skippedLoss = skipped.reduce(0) { $0 + measure($1) }
        let addedGain = added.reduce(0) { $0 + measure($1) }

        if change < 0, !skipped.isEmpty, skippedLoss >= 0.5 * abs(change) {
            return .skipped(skipped.sorted { measure($0) > measure($1) }.prefix(2).map(\.name))
        }
        if change > 0, !added.isEmpty, addedGain >= 0.5 * abs(change) {
            return .added(added.sorted { measure($0) > measure($1) }.prefix(2).map(\.name))
        }

        let s0 = Double(previous.totalSets), s1 = Double(current.totalSets)
        let r0 = Double(previous.totalReps), r1 = Double(current.totalReps)
        guard s0 > 0, s1 > 0, r0 > 0, r1 > 0 else { return .mixed }
        let lnSets = log(s1 / s0)
        let lnReps = log((r1 / s1) / (r0 / s0))
        var lnLoad = 0.0
        var l0 = 0.0, l1 = 0.0
        if useVolume {
            l0 = previous.volume / r0
            l1 = current.volume / r1
            lnLoad = log(l1 / l0)
        }
        let total = abs(lnSets) + abs(lnReps) + abs(lnLoad)
        guard total > 0 else { return .mixed }
        let top = max(abs(lnSets), abs(lnReps), abs(lnLoad))
        // A single factor must carry at least 45% of the movement to be called "the" driver.
        guard top / total >= 0.45 else { return .mixed }
        if top == abs(lnSets) { return .sets(cur: current.totalSets, prev: previous.totalSets) }
        if top == abs(lnReps) { return .repsPerSet(cur: r1 / s1, prev: r0 / s0) }
        return .loadPerRep(cur: l1, prev: l0)
    }

    private static func volumeText(current: SessionSnap, previous: SessionSnap, pct: Double,
                                   driver: Driver?, useVolume: Bool, context: Context) -> String {
        let pctStr = String(format: "%+.0f%%", pct)
        var lead: String
        if useVolume {
            lead = Tr.f("Total volume %@ vs last time (%@ → %@).", pctStr,
                        weight(previous.volume, context), weight(current.volume, context))
        } else {
            lead = Tr.f("Total reps %@ vs last time (%lld → %lld).", pctStr, previous.totalReps, current.totalReps)
        }
        guard abs(pct) >= 5, let driver else { return lead }
        let reason: String
        switch driver {
        case .sets(let c, let p):
            reason = c < p
                ? Tr.f("Main reason: fewer sets completed (%lld vs %lld).", c, p)
                : Tr.f("Main reason: more sets completed (%lld vs %lld).", c, p)
        case .repsPerSet(let c, let p):
            reason = Tr.f("Main reason: average reps per set (%@ vs %@).", one(c), one(p))
        case .loadPerRep(let c, let p):
            reason = Tr.f("Main reason: average weight lifted per rep (%@ vs %@).", weight(c, context), weight(p, context))
        case .skipped(let names):
            reason = Tr.f("Main reason: %@ was not done this time.", names.joined(separator: ", "))
        case .added(let names):
            reason = Tr.f("Main reason: you added %@ this time.", names.joined(separator: ", "))
        case .mixed:
            reason = Tr.t("No single cause — the change is spread across sets, reps and weight.")
        }
        lead += " " + reason
        return lead
    }

    // MARK: Effort bullet

    private static func effortBullet(current: SessionSnap, context: Context) -> Bullet? {
        if current.hasHR, let trimp = current.trimp {
            let band = SessionStrainCalculator.StrainReport(
                peakHR: nil, avgHR: nil, trimpScore: trimp, timeInZoneSeconds: [0, 0, 0, 0, 0], totalActiveSeconds: 0
            ).strainLabel
            var text = Tr.f("Heart-rate workload was %lld — rated “%@”.", Int(trimp.rounded()), Tr.t(band))
            let base = context.recentTrimps.filter { $0 > 0 }
            if base.count >= 3 {
                let avg = base.reduce(0, +) / Double(base.count)
                let ratio = trimp / avg
                let avgStr = String(Int(avg.rounded()))
                if ratio >= 1.15 {
                    text += " " + Tr.f("That is higher than your recent average (%@).", avgStr)
                } else if ratio <= 0.85 {
                    text += " " + Tr.f("That is lower than your recent average (%@).", avgStr)
                } else {
                    text += " " + Tr.f("That is in line with your recent average (%@).", avgStr)
                }
            }
            if let low = current.lowZoneShare, let high = current.highZoneShare {
                let lowPct = Int((low * 100).rounded()), highPct = Int((high * 100).rounded())
                if low >= 0.6 {
                    text += " " + Tr.f("%lld%% of tracked time was in Zones 1–2 — normal for lifting, because rests between sets let your heart rate fall.", lowPct)
                } else if high >= 0.4 {
                    text += " " + Tr.f("%lld%% of tracked time was in Zones 3–5, a high cardio demand for lifting — typical of short rests or big leg and back exercises.", highPct)
                } else {
                    text += " " + Tr.f("Time in zones was mixed (%lld%% in Zones 1–2).", lowPct)
                }
            }
            return Bullet(metric: .trimp, text: text)
        }
        if let rpe = current.avgRPE {
            let desc: String
            switch rpe {
            case ..<6.5: desc = Tr.t("comfortable, with plenty of reps left in reserve")
            case 6.5..<8.5: desc = Tr.t("solid work with a couple of reps left in reserve")
            default: desc = Tr.t("close to failure on most sets")
            }
            return Bullet(metric: .effort, text: Tr.f("Your sets averaged RPE %@ — %@.", one(rpe), desc))
        }
        return nil
    }

    // MARK: Progress bullet

    private static func progressBullet(current: SessionSnap, previous: SessionSnap, context: Context) -> Bullet? {
        var best: (name: String, gain: Double, cur: SetSnap, prev: SetSnap)?
        for e in current.exercises {
            guard let p = previous.exercises.first(where: { $0.key == e.key }),
                  let ce = e.topE1RM, let pe = p.topE1RM, pe > 0,
                  let cs = e.topSet, let ps = p.topSet else { continue }
            let gain = ce / pe - 1
            if gain >= 0.02, best == nil || gain > best!.gain { best = (e.name, gain, cs, ps) }
        }
        guard let b = best else { return nil }
        return Bullet(metric: .progress, text: Tr.f("Progress on %@: top set %@ × %lld vs %@ × %lld last time.",
                                                     b.name, weight(b.cur.weightKg, context), b.cur.reps,
                                                     weight(b.prev.weightKg, context), b.prev.reps))
    }

    // MARK: Next step

    private static func nextStep(current: SessionSnap, previous: SessionSnap?, kind: Kind, driver: Driver?,
                                 highEffort: Bool, context: Context) -> String {
        guard current.totalSets > 0 else { return Tr.t("Next: complete a few sets next time so Paya can read your session.") }

        // 1. Deload is the strongest signal — it comes from DeloadEngine, not re-derived here.
        if context.deloadDue {
            return Tr.f("Next: you have trained for about %lld weeks without a break — plan a lighter deload week soon (roughly 35%% lighter loads).", max(1, context.weeksTrained))
        }
        // 2. Hard session -> recovery window for the muscles that did the work.
        if highEffort {
            let muscles = topMuscles(current)
            return muscles.isEmpty
                ? Tr.t("Next: this was demanding — give the muscles you trained about 48 hours before training them hard again, and prioritise sleep and protein today.")
                : Tr.f("Next: this was demanding — give %@ about 48 hours before training them hard again, and prioritise sleep and protein today.", muscles)
        }
        // 3. Lighter because sets were missed/skipped -> restore the plan, no pressure.
        if kind == .lighter, let driver {
            switch driver {
            case .skipped, .sets:
                return Tr.t("Next: keep this day as planned and aim to finish all planned sets — no need to make up for today.")
            default: break
            }
        }
        // 4. Reps in reserve -> a concrete progression target.
        if let target = progressionCandidate(current) {
            return Tr.f("Next: your sets on %@ averaged RPE %@, so there was room left — try one more rep per set, or the smallest weight step, next time.", target.name, one(target.rpe))
        }
        // 5. Easy session -> short recovery.
        if isLowEffort(current) {
            return Tr.t("Next: this was easy on your body — you can train again within a day if you feel fresh.")
        }
        // 6. First session of its kind.
        if previous == nil {
            return Tr.t("Next: repeat this day in a few days with similar weights so Paya can compare and show your progress.")
        }
        return Tr.t("Next: repeat the same weights next time and aim to add a rep or two before adding load.")
    }

    private static func progressionCandidate(_ s: SessionSnap) -> (name: String, rpe: Double)? {
        s.exercises
            .filter { $0.sets.count >= 2 && $0.volume > 0 && (($0.avgRPE ?? 99) <= 7.5) }
            .sorted { $0.volume > $1.volume }
            .first
            .flatMap { e in e.avgRPE.map { (e.name, $0) } }
    }

    private static func topMuscles(_ s: SessionSnap) -> String {
        var vol: [String: Double] = [:]
        for e in s.exercises where !e.muscleGroup.isEmpty {
            vol[e.muscleGroup, default: 0] += max(e.volume, Double(e.reps))
        }
        return vol.sorted { $0.value > $1.value }.prefix(2).map { muscleName($0.key) }.joined(separator: " / ")
    }

    // MARK: Explanations for the "?" buttons

    static func explanation(for metric: Metric) -> (title: String, body: String) {
        switch metric {
        case .volume:
            return (Tr.t("Volume vs last time"),
                    Tr.t("Volume is weight × reps added up over every completed set, compared with your last session of the same day. A drop usually comes from fewer sets, fewer reps, lighter weights or skipped exercises — the main reason is shown next to it."))
        case .trimp:
            return (Tr.t("Heart-rate workload"),
                    Tr.t("Heart-rate workload adds up how long and how close to your maximum your heart rate stayed during the session — one number for heart-rate workload. It was built for endurance sport (Banister 1991), so in lifting use it only to compare with your own other sessions."))
        case .zones:
            return (Tr.t("Heart-rate zones"),
                    Tr.t("Zones show how much time your heart rate spent between 50% (Zone 1) and 90%+ (Zone 5) of your maximum. In lifting your pulse rises in sets and falls in rests, so mostly Zone 1–2 is normal — muscle growth depends mainly on how hard the sets are, not on heart rate (Schoenfeld 2010)."))
        case .hrRecovery:
            return (Tr.t("Heart-rate recovery"),
                    Tr.t("How many beats per minute your pulse dropped in the first minute after your last hard effort. A bigger drop usually goes with better fitness and recovery (Cole 1999 studied this after treadmill tests). After lifting it is less standardised, so watch your own trend."))
        case .effort:
            return (Tr.t("Set RPE"),
                    Tr.t("RPE rates how hard a set felt from 1 to 10: 10 means no reps left, 8 means about two reps in reserve (Zourdos 2016)."))
        case .progress:
            return (Tr.t("Progress"),
                    Tr.t("Compares your best set per exercise with last time using an estimated one-rep max (Epley formula), so a heavier weight or more reps both count."))
        }
    }

    // MARK: Helpers

    static func normalize(_ name: String) -> String {
        name.lowercased().filter { $0.isLetter || $0.isNumber }
    }

    /// "muscle: Back" -> "kürək" (a dedicated key, because plain "Back" already means "Geri").
    private static func muscleName(_ group: String) -> String {
        let key = "muscle: " + group
        let t = Tr.t(key)
        return t == key ? group.lowercased() : t
    }

    private static func one(_ v: Double) -> String { String(format: "%.1f", v) }

    private static func weight(_ kg: Double, _ c: Context) -> String {
        let v = c.useLbs ? kg * WeightUnit.lbPerKg : kg
        let n = v >= 100 ? String(Int(v.rounded())) : String(format: "%.1f", v)
        return "\(n) \(Tr.t(c.WeightUnit.label(useLbs)))"
    }
}
