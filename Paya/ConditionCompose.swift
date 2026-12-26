import Foundation

// MARK: - Condition insights: pure pipeline (engines -> BH -> items)
// Foundation-only so it can be exercised by a standalone script.

enum ConditionCompose {

    /// FDR level for the whole card (Paya heuristic; Benjamini & Hochberg 1995 define the procedure).
    static let fdr = 0.10

    static func analyze(_ input: CIInput) -> ConditionSnapshot {
        let parts: [CIPart] = [
            ConditionEngines.illness(input),
            ConditionEngines.stiffness(input),
            ConditionEngines.weather(input),
            ConditionEngines.sleep(input),
            ConditionEngines.medication(input),
            ConditionEngines.safeLoad(input),
            ConditionEngines.diet(input),
            ConditionEngines.pacing(input),
            ConditionEngines.flareProfile(input),
            ConditionEngines.stress(input)
        ]
        let (items, tests) = compose(parts)
        let findings = items.filter { if case .finding = $0.status { return true }; return false }
        let headline = findings.min { $0.rank < $1.rank }
        let clin = items.compactMap { i -> String? in
            if case .collecting = i.status { return nil }
            return i.clinicianLine
        }
        return ConditionSnapshot(items: items, headline: headline, clinicianLines: clin, testsRun: tests, computedAt: .now)
    }

    /// BH across all tests, then per-kind composition. Exposed for scripted checks.
    static func compose(_ parts: [CIPart]) -> (items: [CIItem], testsRun: Int) {
        let all = parts.flatMap(\.tests)
        let q = GymBrainMath.benjaminiHochberg(all.map(\.p))
        var built: [CIItem] = []
        var bestPerGroup: [String: (q: Double, item: CIItem)] = [:]
        for (t, qv) in zip(all, q) {
            let passes = t.eligible && qv <= fdr && abs(t.effect) >= t.minEffect && t.replicated != false
            guard let item = t.build(qv, passes) else { continue }
            let key = t.kind.rawValue + "|" + t.group
            if let cur = bestPerGroup[key], cur.q <= qv { continue }
            bestPerGroup[key] = (qv, item)
        }
        built = bestPerGroup.values.map(\.item)

        var out: [CIItem] = []
        for kind in CIKind.allCases {
            let part = parts.first { $0.fallback.kind == kind }
            var items = (part?.direct ?? []) + built.filter { $0.kind == kind }
            // A weather "no sensitivity" verdict must not sit beside a "sensitive" one.
            if items.contains(where: { $0.id == "wx.sensitive" }) { items.removeAll { $0.id == "wx.notsensitive" } }
            items.sort { $0.rank < $1.rank }
            let limit = kind == .diet ? 2 : 4
            items = Array(items.prefix(limit))
            if items.isEmpty, let fb = part?.fallback { items = [fb] }
            out.append(contentsOf: items)
        }
        return (out, all.count)
    }
}
