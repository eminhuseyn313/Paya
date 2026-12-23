import Foundation

// MARK: - Soreness-gated retraining
//
// Question: "Do my lifts for a muscle run worse when I train it while it is still
// sore from the last time?"
//
// Soreness status of a (session, muscle) pair comes from the latest SorenessRegionLog
// in the 36 hours before the session start (own heuristic: DOMS is logged daily, so
// a day and a half is the freshest usable reading):
//   - the muscle is logged with kind .doms  -> "sore"
//   - a log exists but the muscle is not in it -> "not sore"
//   - no log in that window -> pair skipped (unknown, not assumed clear)
// Joint/flare-type entries are ignored (they are not training soreness).
// Value of a pair = mean per-lift Performance Index (percent vs your norm) of the
// lifts that train that muscle in that session (muscle mapping:
// MuscleActivationEngine.regions(for:), applied when the inputs are built).
//
// Gates: >= 8 muscle-sessions sore and >= 8 not sore (own heuristic, same as the
// caffeine arms), Welch t, Cohen d <= -0.5 (sore lower), replication across older/
// newer half (>= 3 per arm in each half, else labelled early), BH across the family.
// A muscle-session is not independent of the other muscles in the same session, so n
// is shown as "muscle-sessions" and the p-value is, if anything, optimistic.
//
// Evidence is weak-to-moderate and mixed: Cheung K, Hume P, Maxwell L 2003, Sports
// Med 33:145 (DOMS and temporary strength loss); Damas F et al. 2016, J Physiol
// (muscle damage blunts early growth signalling; citation details unverified).
// Light training of a sore muscle is not harmful per se; this only asks whether YOUR
// lifts were weaker on those days.

enum GymSorenessGateEngine {

    static let windowHours = 36.0
    static let minPerArm = GymExtras.minArm

    struct Input {
        let pi: PerformanceIndexEngine.Result
        let sessions: [GXSession]
        let soreness: [GXSoreness]
    }

    private static var evidence: String {
        Tr.t("Weak-to-moderate evidence. Cheung 2003 (Sports Med); Damas 2016 (J Physiol).")
    }

    static func analyze(_ input: Input) -> GymExtraInsight {
        let kind = GymExtraKind.soreness
        guard input.pi.state == .ready else {
            return .collecting(kind, have: input.pi.n, need: PerformanceIndexEngine.minSessions,
                               unit: Tr.t("sessions"), evidence: evidence)
        }
        let logs = input.soreness.sorted { $0.date < $1.date }
        var sore: [GymExtras.Obs] = [], clear: [GymExtras.Obs] = []
        var regionCounts: [String: Int] = [:]

        for s in input.sessions {
            let from = s.date.addingTimeInterval(-windowHours * 3600)
            guard let log = logs.last(where: { $0.date >= from && $0.date <= s.date }) else { continue }
            // per-lift PI points at this session's date
            var byRegion: [String: [Double]] = [:]
            for lift in s.lifts {
                guard let pt = input.pi.lifts[lift.name]?.first(where: { $0.date == s.date }) else { continue }
                for r in lift.regions { byRegion[r, default: []].append((pt.pi - 1) * 100) }
            }
            for (region, vals) in byRegion {
                guard let v = GymBrainMath.mean(vals) else { continue }
                if log.domsRegions.contains(region) {
                    sore.append(.init(date: s.date, value: v, inA: true)); regionCounts[region, default: 0] += 1
                } else {
                    clear.append(.init(date: s.date, value: v, inA: false))
                }
            }
        }
        guard sore.count >= minPerArm, clear.count >= minPerArm else {
            return .collecting(kind, have: min(sore.count, clear.count), need: minPerArm,
                               unit: Tr.t("muscle-sessions in each group (sore and not sore)"), evidence: evidence)
        }
        let a = sore.map(\.value), b = clear.map(\.value)
        guard let t = GymExtras.welch(b, a), let ma = GymBrainMath.mean(a), let mb = GymBrainMath.mean(b) else {
            return .collecting(kind, have: min(sore.count, clear.count), need: minPerArm, unit: Tr.t("muscle-sessions"), evidence: evidence)
        }
        let diff = ma - mb
        let rep = GymExtras.halvesAgree(sore + clear, overallDiff: diff)
        let passes = diff < 0 && t.d <= -GymExtras.minCohenD && rep != false
        let n = sore.count + clear.count
        var i = GymExtraInsight(kind: kind, status: passes ? .finding : .noEffect, headline: "")
        i.n = n; i.nUnit = Tr.t("muscle-sessions"); i.p = t.p; i.evidence = evidence
        i.confidence = GymExtras.confidence(n: n, effect: abs(t.d))
        i.detail = Tr.f("%lld muscle-sessions trained while sore vs %lld when not sore. Difference %+.1f%% PI.",
                        sore.count, clear.count, diff)
        i.noEffectText = Tr.f("No reliable difference in your lifts when a muscle was still sore (%lld vs %lld muscle-sessions, %+.1f%% PI).",
                              sore.count, clear.count, diff)
        if passes {
            i.headline = Tr.f("When a muscle was still sore, your lifts for it ran about %lld%% below your norm compared with fresh sessions.",
                              Int(abs(diff).rounded()))
            if let top = regionCounts.max(by: { $0.value < $1.value })?.key,
               let name = BodyRegionName.name(top) {
                i.lines = [Tr.f("Most often it was %@.", DeepL10n.muscle(name))]
            }
            i.suggestion = Tr.t("Consider waiting until soreness clears before training that muscle again, or lowering the load that day.")
        } else {
            i.headline = i.noEffectText
        }
        return i
    }
}

/// BodyRegion raw value -> English display name, without importing the app's
/// BodyRegion type (keeps the engines Foundation-only).
enum BodyRegionName {
    static func name(_ raw: String) -> String? {
        switch raw {
        case "chest": return "Chest"
        case "frontDelts": return "Front Delts"
        case "biceps": return "Biceps"
        case "abs": return "Abs"
        case "quads": return "Quads"
        case "rearDelts": return "Rear Delts"
        case "back": return "Back"
        case "triceps": return "Triceps"
        case "glutes": return "Glutes"
        case "hamstrings": return "Hamstrings"
        case "calves": return "Calves"
        default: return nil
        }
    }
}
