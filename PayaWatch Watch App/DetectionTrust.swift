import Foundation

/// Learns, per exercise, how far to trust the watch's rep detection.
///
/// After each logged set we compare what the sensor counted with what the user confirmed.
/// Mostly matching -> cues and rep suggestions unlock a little earlier (0.6).
/// Often wrong -> they need stronger evidence (0.85). Default 0.7 until 5 sets of history.
/// Heuristic personal calibration, not a validated accuracy figure; stored only on the watch.
enum DetectionTrust {
    static let base = 0.7
    private static func key(_ id: String) -> String { "paya_det_trust_\(id)" }

    /// Call when a set is logged with a detection that was made (confidence > 0).
    static func record(exerciseId: String, detected: Int, logged: Int) {
        guard !exerciseId.isEmpty, detected > 0 else { return }
        var arr = (UserDefaults.standard.array(forKey: key(exerciseId)) as? [Int]) ?? []
        arr.append(detected == logged ? 1 : 0)
        UserDefaults.standard.set(Array(arr.suffix(8)), forKey: key(exerciseId))
    }

    static func threshold(for exerciseId: String) -> Double {
        let arr = (UserDefaults.standard.array(forKey: key(exerciseId)) as? [Int]) ?? []
        guard arr.count >= 5 else { return base }
        let acc = Double(arr.reduce(0, +)) / Double(arr.count)
        if acc >= 0.8 { return 0.6 }
        if acc <= 0.4 { return 0.85 }
        return base
    }

    /// Fraction of the set's amplitude lost from the first two reps to the last two (0...1).
    /// A rough range-of-motion / power fade proxy from a wrist sensor; informational only.
    static func amplitudeLoss(_ amps: [Double]) -> Double? {
        guard amps.count >= 4 else { return nil }
        let first = (amps[0] + amps[1]) / 2
        let last = (amps[amps.count - 1] + amps[amps.count - 2]) / 2
        guard first > 0 else { return nil }
        return max(0, min(1, 1 - last / first))
    }
}
