import Foundation

// MARK: - Rest time vs rep drop-off
//
// Question: "For this exercise, do longer rests keep my reps from falling across the
// sets?" and, if so, "what rest should I default to?"
//
// DATA STATUS: rest durations are NOT persisted per set. RestTimerManager.restHistory
// holds only the last 10 rests per exercise in memory (lost on relaunch) and SetLog
// has no rest/timestamp field, so today every GXSet.restBeforeSeconds is nil and this
// engine returns "not tracked yet". The maths below is complete and runs as soon as
// a rest value is stored per set (suggested change, owned by the Train code:
// `SetLog.restBeforeSeconds: Int? = nil`, written where a set is completed in
// TrainViewModel and copied in the SetLog creation at session save).
//
// Per session and exercise (same weight within 2.5% on every set, >= 3 sets, rest
// known for sets 2..n):
//   x = mean rest before sets 2..n (seconds)
//   y = rep drop-off % = (reps of set 1 - reps of last set) / reps of set 1 * 100
// Per exercise with >= 6 such sessions (own heuristic): Spearman rho(x, y), p via the
// t approximation; Bonferroni across the exercises tested (the family BH then sees
// one p). Surfaced when rho <= -0.4 (longer rest, smaller drop) and the older/newer
// half agree in sign where each half has >= 4 sessions. Suggested rest = median rest
// of the half of sessions with the smaller drop-off, rounded to 15 s and kept in
// 45-300 s (own heuristic range).
//
// Grounding: Schoenfeld BJ et al. 2016, J Strength Cond Res 30:1805 (longer inter-set
// rest, ~3 min vs ~1 min, gave more strength and thicker quads in trained men);
// Singer A et al. 2024, Bayesian meta-analysis of inter-set rest and hypertrophy
// (journal details unverified): little difference once volume is matched, so the
// "right" rest is individual, which is what this tests. Association only.

enum GymRestDropoffEngine {

    static let minSessions = 6
    static let minSetsPerExercise = 3

    struct Input {
        let sessions: [GXSession]
    }

    struct Obs {
        let date: Date
        let rest: Double
        let drop: Double
    }

    private static var evidence: String {
        Tr.t("Schoenfeld 2016 (JSCR).")
    }

    static func analyze(_ input: Input) -> GymExtraInsight {
        let kind = GymExtraKind.rest
        let anyRest = input.sessions.contains { $0.lifts.contains { $0.sets.contains { $0.restBeforeSeconds != nil } } }
        guard anyRest else {
            return .notTracked(kind,
                text: Tr.t("Rest time between sets is not saved with your sets yet, so this cannot be analysed. Once it is stored, Paya will compare it with how many reps you lose from the first to the last set."),
                evidence: evidence)
        }

        var byExercise: [String: [Obs]] = [:]
        for s in input.sessions {
            for l in s.lifts {
                let sets = l.sets
                guard sets.count >= minSetsPerExercise, let first = sets.first, first.reps > 0, first.weightKg > 0,
                      sets.allSatisfy({ abs($0.weightKg - first.weightKg) <= first.weightKg * 0.025 && $0.reps > 0 }),
                      let last = sets.last else { continue }
                let rests = sets.dropFirst().compactMap(\.restBeforeSeconds).map(Double.init)
                guard rests.count >= sets.count - 1, let mean = GymBrainMath.mean(rests) else { continue }
                let drop = Double(first.reps - last.reps) / Double(first.reps) * 100
                byExercise[l.name, default: []].append(Obs(date: s.date, rest: mean, drop: drop))
            }
        }
        let eligible = byExercise.filter { $0.value.count >= minSessions }
        guard !eligible.isEmpty else {
            let best = byExercise.values.map(\.count).max() ?? 0
            return .collecting(kind, have: best, need: minSessions,
                               unit: Tr.t("sessions of one exercise with rest times"), evidence: evidence)
        }

        struct Test { let name: String; let obs: [Obs]; let rho: Double; let p: Double; let rep: Bool? }
        var tests: [Test] = []
        for (name, obs) in eligible {
            let sorted = obs.sorted { $0.date < $1.date }
            guard let rho = GymBrainMath.spearman(sorted.map(\.rest), sorted.map(\.drop)) else { continue }
            let p = GymBrainMath.spearmanP(rho: rho, n: sorted.count)
            let half = sorted.count / 2
            func r(_ s: ArraySlice<Obs>) -> Double? {
                s.count >= 4 ? GymBrainMath.spearman(s.map(\.rest), s.map(\.drop)) : nil
            }
            let rep: Bool? = {
                guard let a = r(sorted[..<half]), let b = r(sorted[half...]) else { return nil }
                return a.sign == rho.sign && b.sign == rho.sign
            }()
            tests.append(Test(name: name, obs: sorted, rho: rho, p: p, rep: rep))
        }
        guard !tests.isEmpty else {
            return .collecting(kind, have: 0, need: minSessions, unit: Tr.t("sessions of one exercise with rest times"), evidence: evidence)
        }
        let k = Double(tests.count)
        let hits = tests.filter { $0.rho <= -GymExtras.minRho && $0.rep != false }.sorted { $0.rho < $1.rho }
        let focus = hits.first ?? tests.min(by: { $0.p < $1.p })!
        let n = tests.reduce(0) { $0 + $1.obs.count }

        var i = GymExtraInsight(kind: kind, status: hits.isEmpty ? .noEffect : .finding, headline: "")
        i.n = n; i.nUnit = Tr.t("exercise sessions"); i.evidence = evidence
        i.p = min(1, focus.p * k)           // Bonferroni across exercises
        i.confidence = GymExtras.confidence(n: focus.obs.count, effect: abs(focus.rho))
        i.noEffectText = Tr.t("No exercise shows a reliable link between how long you rest and how many reps you lose across sets.")
        if let h = hits.first {
            let byDrop = h.obs.sorted { $0.drop < $1.drop }
            let lowHalf = byDrop.prefix(max(1, byDrop.count / 2))
            let med = GymBrainMath.median(lowHalf.map(\.rest)) ?? 90
            let rounded = Int(max(45, min(300, (med / 15).rounded() * 15)))
            i.headline = Tr.f("On %@, longer rests go with fewer reps lost from the first to the last set.", h.name)
            i.suggestion = Tr.f("Try about %lld s of rest between %@ sets.", rounded, h.name)
            i.detail = Tr.f("%lld sessions of %@ with rest times (rank correlation %+.2f).", h.obs.count, h.name, h.rho)
            i.lines = hits.dropFirst().prefix(3).map { Tr.f("Also on %@.", $0.name) }
        } else {
            i.headline = i.noEffectText
        }
        return i
    }
}
