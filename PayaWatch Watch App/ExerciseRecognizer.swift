import Foundation

/// On-watch exercise recognition that learns from YOUR confirmed sets.
///
/// Every logged set with a confident rep detection that matched what you logged (within 1 rep)
/// is stored as a 15-number motion "fingerprint" for that exercise (rep rhythm, size, smoothness,
/// accelerometer axis shares, gyro axis shares, wrist gravity). After a set, if its fingerprint is
/// clearly closer to a different exercise you have done before than to the selected one, the watch
/// asks "Looked like X. Switch?". It never switches by itself, and says nothing until each exercise
/// has at least 3 learned sets. Data stays on the watch. Heuristic, personal, not a validated classifier.
enum ExerciseRecognizer {
    struct Hint: Equatable { let exerciseId: String; let name: String }

    private static let storeKey = "paya_exrec_v1"
    private static let maxPerExercise = 12
    private static let minSamples = 3

    private struct Store: Codable {
        var vectors: [String: [[Double]]] = [:]
        var names: [String: String] = [:]
    }

    private static func load() -> Store {
        guard let d = UserDefaults.standard.data(forKey: storeKey),
              let s = try? JSONDecoder().decode(Store.self, from: d) else { return Store() }
        return s
    }
    private static func save(_ s: Store) {
        if let d = try? JSONEncoder().encode(s) { UserDefaults.standard.set(d, forKey: storeKey) }
    }

    /// 15-number fingerprint, or nil when any ingredient is missing.
    static func fingerprint(features f: MotionFeatureVector, gyro: [Double]?, gravity: [Double]?) -> [Double]? {
        guard let gyro, let gravity, gyro.count == 3, gravity.count == 3, f.axisEnergyShares.count == 3 else { return nil }
        let v = [f.cadenceSeconds, f.periodicity, log(max(f.movementAmplitude, 1e-4)), f.smoothness]
            + f.axisEnergyShares + gyro + gravity
        return v.allSatisfy { $0.isFinite } ? v : nil
    }

    /// Store a trusted sample under `exerciseId`.
    static func learn(exerciseId: String, name: String, vector: [Double]) {
        guard !exerciseId.isEmpty else { return }
        var s = load()
        var arr = s.vectors[exerciseId] ?? []
        arr.append(vector)
        s.vectors[exerciseId] = Array(arr.suffix(maxPerExercise))
        if !name.isEmpty { s.names[exerciseId] = name }
        save(s)
    }

    /// Is this set better explained by another exercise you've learned? Returns it, else nil.
    static func suggest(vector: [Double], current: String) -> Hint? {
        let s = load()
        guard let cur = s.vectors[current], cur.count >= minSamples else { return nil }
        let candidates = s.vectors.filter { $0.key != current && $0.value.count >= minSamples }
        guard !candidates.isEmpty else { return nil }

        // Per-dimension spread across everything learned, so no feature dominates by units.
        let all = s.vectors.values.flatMap { $0 }
        let dims = vector.count
        var scale = [Double](repeating: 1, count: dims)
        for d in 0..<dims {
            let col = all.compactMap { $0.count == dims ? $0[d] : nil }
            let mean = col.reduce(0, +) / Double(max(col.count, 1))
            let variance = col.reduce(0) { $0 + ($1 - mean) * ($1 - mean) } / Double(max(col.count, 1))
            scale[d] = max(variance.squareRoot(), 0.05)
        }
        func dist(_ a: [Double], _ samples: [[Double]]) -> Double {
            let n = Double(samples.count)
            var centroid = [Double](repeating: 0, count: dims)
            for v in samples where v.count == dims { for d in 0..<dims { centroid[d] += v[d] / n } }
            var sum = 0.0
            for d in 0..<dims { let z = (a[d] - centroid[d]) / scale[d]; sum += z * z }
            return (sum / Double(dims)).squareRoot()
        }
        let dCur = dist(vector, cur)
        guard let best = candidates.map({ ($0.key, dist(vector, $0.value)) }).min(by: { $0.1 < $1.1 }) else { return nil }
        // Clearly closer to the other exercise, and genuinely far from the selected one.
        guard best.1 < dCur * 0.6, dCur > 1.0 else { return nil }
        return Hint(exerciseId: best.0, name: s.names[best.0] ?? "")
    }
}
