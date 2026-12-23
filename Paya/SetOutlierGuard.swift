import Foundation

/// Catches impossible typed weights (35.3 typed as 353) before they poison records,
/// trends and training load.
enum SetOutlierGuard {
    struct Finding {
        let weightKg: Double
        /// Likely intended value (decimal slip), nil when there is no obvious fix.
        let suggestionKg: Double?
    }

    private static let isolationWords = ["cable", "rope", "pulldown", "curl", "raise", "extension",
                                         "fly", "flye", "pushdown", "kickback", "face pull", "crunch"]

    /// - Parameters:
    ///   - weightKg: the value just logged
    ///   - previousBestKg: heaviest earlier set of the same exercise (0/nil if none)
    static func check(weightKg: Double, exerciseName: String, previousBestKg: Double?) -> Finding? {
        guard weightKg > 0 else { return nil }
        let name = exerciseName.lowercased()
        let isIsolation = isolationWords.contains { name.contains($0) }
        let prev = previousBestKg ?? 0
        let tooHeavyForMove = (isIsolation && weightKg > 300) || heavyRaise(name, weightKg)
        // A jump of more than half the previous best (and 10 kg+) is asked about, "Bu çəki düzdür?".
        let jumpedFromPrevious = prev > 0 && ((weightKg > prev * 2 && weightKg - prev > 20) || (weightKg > prev * 1.5 && weightKg - prev > 10))
        guard tooHeavyForMove || jumpedFromPrevious || weightKg > 600 else { return nil }
        let tenth = (weightKg / 10 * 10).rounded() / 10   // one decimal
        let plausible = tenth > 0 && tenth < weightKg && (prev == 0 || tenth <= prev * 2)
        return Finding(weightKg: weightKg, suggestionKg: plausible ? tenth : nil)
    }

    /// Front / lateral / rear raises with a dumbbell above 30 kg are a typo for almost everyone (32.5 for 2.5-12.5).
    private static func heavyRaise(_ name: String, _ kg: Double) -> Bool {
        name.contains("raise") && (name.contains("front") || name.contains("lateral") || name.contains("side") || name.contains("rear")) && kg > 30
    }

    /// True when a stored set is impossible on its own (no history needed): used to keep typos out of totals.
    static func implausible(weightKg: Double, exerciseName: String) -> Bool {
        guard weightKg > 0 else { return false }
        let name = exerciseName.lowercased()
        let isIsolation = isolationWords.contains { name.contains($0) }
        return (isIsolation && weightKg > 300) || weightKg > 600 || heavyRaise(name, weightKg)
    }
}
