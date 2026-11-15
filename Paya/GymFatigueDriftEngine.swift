import Foundation

// MARK: - Fatigue-efficiency drift
//
// Question: "Do the same loads now cost more than they did 3 weeks ago?" - an
// early warning that comes before the app's 5-week deload trigger (DeloadEngine).
//
// Matching: sets of the SAME exercise at the SAME load (weight rounded to 0.5 kg)
// that appear in both windows: recent = last 14 days, reference = days 14-34
// (~3 weeks earlier). A matched key needs >= 2 completed sets in each window.
// Three markers, each compared recent vs reference:
//   1. average heart rate during those sets   worse if  >= +4 bpm   (own heuristic)
//   2. RPE logged on those sets                worse if  >= +0.7     (own heuristic)
//   3. HR recovery 60 s after the session      worse if  <= -4 bpm   (own heuristic;
//      session-level, needs >= 2 sessions with the value in each window)
// An insight is raised ONLY when >= 2 markers are measurable and >= 2 of them are
// worse, and no measurable marker moved the other way by the same threshold. A
// single marker is never enough.
//
// Grounding: Meeusen R et al. 2013, Eur J Sport Sci / Med Sci Sports Exerc joint
// ECSS-ACSM consensus on the overtraining syndrome: no single marker is diagnostic,
// look for converging changes in performance, effort and recovery. Bellenger CR et
// al. 2016, Sports Med (systematic review/meta-analysis of heart-rate based
// monitoring): HR indices move inconsistently between individuals and training
// states, which is exactly why this requires agreement between markers; the
// direction used here for each marker is the common-sense one (unverified). The
// bpm/RPE cut-offs are NOT from those papers.
//
// This is a rule, not a hypothesis test, so it does not enter the FDR family.

enum GymFatigueDriftEngine {

    static let recentDays = 14
    static let referenceFrom = 14
    static let referenceTo = 34
    static let hrWorse = 4.0
    static let rpeWorse = 0.7
    static let hrrWorse = -4.0
    static let minSetsPerWindow = 2
    static let minKeys = 2

    struct Input {
        let sessions: [GXSession]
        let weeksTrained: Int          // DeloadEngine.Suggestion.weeksTrained
        let deloadActive: Bool
        let now: Date
    }

    private static var evidence: String {
        Tr.t("Meeusen 2013 (ECSS/ACSM consensus); Bellenger 2016 (Sports Med). HR markers are inconsistent between people, so 2 or more must agree.")
    }

    private struct Key: Hashable { let name: String; let load: Int }   // load in half-kg units

    static func analyze(_ input: Input) -> GymExtraInsight {
        let kind = GymExtraKind.fatigue
        var recent: [Key: [GXSet]] = [:], ref: [Key: [GXSet]] = [:]
        var hrrRecent: [Double] = [], hrrRef: [Double] = []

        for s in input.sessions {
            let d = GymExtras.daysAgo(s.date, now: input.now)
            let isRecent = (0..<recentDays).contains(d)
            let isRef = (referenceFrom...referenceTo).contains(d) && !isRecent
            guard isRecent || isRef else { continue }
            if let h = s.hrRecovery60 { if isRecent { hrrRecent.append(Double(h)) } else { hrrRef.append(Double(h)) } }
            for l in s.lifts {
                for set in l.sets where set.weightKg > 0 && set.reps > 0 {
                    let key = Key(name: l.name, load: Int((set.weightKg * 2).rounded()))
                    if isRecent { recent[key, default: []].append(set) } else { ref[key, default: []].append(set) }
                }
            }
        }
        let keys = recent.keys.filter {
            (recent[$0]?.count ?? 0) >= minSetsPerWindow && (ref[$0]?.count ?? 0) >= minSetsPerWindow
        }
        let nSets = keys.reduce(0) { $0 + (recent[$1]?.count ?? 0) + (ref[$1]?.count ?? 0) }
        guard keys.count >= minKeys else {
            return .collecting(kind, have: keys.count, need: minKeys,
                               unit: Tr.t("lifts repeated at the same weight 3 weeks apart"), evidence: evidence)
        }

        func keyDelta(_ pick: (GXSet) -> Double?) -> Double? {
            var ds: [Double] = []
            for k in keys {
                let a = (ref[k] ?? []).compactMap(pick), b = (recent[k] ?? []).compactMap(pick)
                guard a.count >= minSetsPerWindow, b.count >= minSetsPerWindow,
                      let ma = GymBrainMath.mean(a), let mb = GymBrainMath.mean(b) else { continue }
                ds.append(mb - ma)
            }
            return ds.count >= minKeys ? GymBrainMath.mean(ds) : nil
        }
        let hrDelta = keyDelta { $0.avgHR.map(Double.init) }
        let rpeDelta = keyDelta { $0.rpe > 0 ? Double($0.rpe) : nil }
        let hrrDelta: Double? = {
            guard hrrRecent.count >= 2, hrrRef.count >= 2,
                  let a = GymBrainMath.mean(hrrRef), let b = GymBrainMath.mean(hrrRecent) else { return nil }
            return b - a
        }()

        // (delta, worse?, better?) per measurable marker
        var worse = 0, better = 0, measurable = 0
        var parts: [String] = []
        if let d = hrDelta {
            measurable += 1; if d >= hrWorse { worse += 1 }; if d <= -hrWorse { better += 1 }
            parts.append(Tr.f("average HR %+.0f bpm", d))
        }
        if let d = rpeDelta {
            measurable += 1; if d >= rpeWorse { worse += 1 }; if d <= -rpeWorse { better += 1 }
            parts.append(Tr.f("RPE %+.1f", d))
        }
        if let d = hrrDelta {
            measurable += 1; if d <= hrrWorse { worse += 1 }; if d >= -hrrWorse { better += 1 }
            parts.append(Tr.f("HR recovery %+.0f bpm", d))
        }
        guard measurable >= 2 else {
            return .collecting(kind, have: measurable, need: 2,
                               unit: Tr.t("fatigue markers (heart rate, RPE, HR recovery)"), evidence: evidence)
        }

        var i = GymExtraInsight(kind: kind, status: .noEffect, headline: "")
        i.n = nSets
        i.nUnit = Tr.t("matched sets")
        i.evidence = evidence
        i.detail = Tr.f("Compared with 3 weeks ago on %lld repeated lifts: %@.", keys.count, parts.joined(separator: " - "))
        i.confidence = GymExtras.confidence(n: nSets, effect: Double(worse) / 3.0 * 0.5)
        i.noEffectText = Tr.t("No fatigue drift: the same loads are not costing you more effort or heart rate than 3 weeks ago.")
        if worse >= 2 && better == 0 {
            i.status = .finding
            i.headline = Tr.f("The same weights are costing you more than 3 weeks ago (%@).", parts.joined(separator: ", "))
            let weeksLeft = max(0, 5 - input.weeksTrained)
            if input.deloadActive {
                i.suggestion = Tr.t("You are already in a deload week - let it do its job.")
            } else if weeksLeft > 0 {
                i.suggestion = Tr.f("Consider an easier week soon rather than waiting for the 5-week deload prompt (%lld weeks away).", weeksLeft)
            } else {
                i.suggestion = Tr.t("Your 5-week deload is due now - this supports taking it.")
            }
        } else {
            i.headline = i.noEffectText
        }
        return i
    }
}
