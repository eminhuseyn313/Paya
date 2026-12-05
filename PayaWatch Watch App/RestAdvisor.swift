import Foundation

/// Picks the single most useful tip to show during rest between sets.
///
/// Pure Foundation logic: deterministic, no UI, no side effects.
///
/// Honest limits:
/// - Heart-rate readings from a wrist sensor are noisy and lag real cardiac
///   changes by several seconds; thresholds here are heuristics, not medical advice.
/// - `setSeconds` may be an upper bound (e.g. wall-clock between taps), so
///   duration-based tips are skipped when `setSecondsIsEstimate` is true.
/// - "Usual" values come from a small history (median of last 3 sets) and may
///   not represent today's load, weight or tempo.
/// - Tip text is advice about pacing only; it never knows about pain, form or fatigue.
struct RestAdvisor {

    struct Input {
        var elapsedRest: Int
        var plannedRest: Int
        var minRest: Int
        var hr: Int?
        var preSetHR: Int?
        var peakHR: Int?
        var dropSinceRestStart: Int?
        var maxHR: Int?
        var isHRRecovered: Bool
        var setSeconds: Double?
        var setSecondsIsEstimate: Bool
        var loggedReps: Int?
        var usualSetSeconds: Double?
        var usualDrop60: Int?

        init(elapsedRest: Int,
             plannedRest: Int,
             minRest: Int,
             hr: Int? = nil,
             preSetHR: Int? = nil,
             peakHR: Int? = nil,
             dropSinceRestStart: Int? = nil,
             maxHR: Int? = nil,
             isHRRecovered: Bool = false,
             setSeconds: Double? = nil,
             setSecondsIsEstimate: Bool = false,
             loggedReps: Int? = nil,
             usualSetSeconds: Double? = nil,
             usualDrop60: Int? = nil) {
            self.elapsedRest = elapsedRest
            self.plannedRest = plannedRest
            self.minRest = minRest
            self.hr = hr
            self.preSetHR = preSetHR
            self.peakHR = peakHR
            self.dropSinceRestStart = dropSinceRestStart
            self.maxHR = maxHR
            self.isHRRecovered = isHRRecovered
            self.setSeconds = setSeconds
            self.setSecondsIsEstimate = setSecondsIsEstimate
            self.loggedReps = loggedReps
            self.usualSetSeconds = usualSetSeconds
            self.usualDrop60 = usualDrop60
        }
    }

    struct Tip: Equatable {
        let id: String
        let text: String
        /// 1 = highest priority.
        let priority: Int
    }

    // MARK: - English source texts (used as localization keys)

    static let allTexts: [String] = [
        "HR settled. Go when ready.",
        "HR high. Add 20 s.",
        "Slower recovery today.",
        "Longer set than usual.",
        "Shorter set. Slow down.",
        "Slow the lowering."
    ]

    /// Draft Azerbaijani translations (need native review).
    static let azDrafts: [String: String] = [
        "HR settled. Go when ready.": "Nəbz sakitləşdi, başla",
        "HR high. Add 20 s.": "Nəbz yüksək, 20 s əlavə",
        "Slower recovery today.": "Bərpa bu gün yavaşdır",
        "Longer set than usual.": "Adi setdən uzun",
        "Shorter set. Slow down.": "Set qısa, yavaşla",
        "Slow the lowering.": "Enişi yavaşlat"
    ]

    // MARK: - Smoothing

    /// Median of the last 3 samples (or of fewer if fewer exist). Nil when empty.
    /// With exactly 2 samples returns their average (rounded down).
    static func smoothedHR(_ samples: [Int]) -> Int? {
        if samples.isEmpty { return nil }
        let tail = Array(samples.suffix(3))
        let sorted = tail.sorted()
        if sorted.count == 2 {
            return (sorted[0] + sorted[1]) / 2
        }
        return sorted[sorted.count / 2]
    }

    // MARK: - Advice

    /// Returns the highest-priority applicable tip, or nil.
    static func advise(_ input: Input) -> Tip? {
        let elapsed = input.elapsedRest

        // 1. Ready
        if elapsed >= max(input.minRest, 45) {
            var settled = input.isHRRecovered
            if !settled, let hr = input.hr, let pre = input.preSetHR {
                settled = hr <= pre + 8
            }
            if settled {
                return make("ready", "HR settled. Go when ready.", 1)
            }
        }

        // 2. HR high
        if input.plannedRest > 0,
           Double(elapsed) >= 0.75 * Double(input.plannedRest),
           let drop = input.dropSinceRestStart, drop < 15,
           let peak = input.peakHR, let maxHR = input.maxHR, maxHR > 0,
           Double(peak) >= 0.85 * Double(maxHR) {
            return make("hrHigh", "HR high. Add 20 s.", 2)
        }

        // 3. Slow recovery
        if elapsed >= 60,
           let usual = input.usualDrop60,
           let drop = input.dropSinceRestStart,
           drop <= usual - 10 {
            return make("slowRecovery", "Slower recovery today.", 3)
        }

        // 4/5. Set length vs usual (skip when the duration is only an estimate)
        if !input.setSecondsIsEstimate,
           let secs = input.setSeconds, secs > 0,
           let usual = input.usualSetSeconds, usual > 0 {
            if secs > 1.4 * usual {
                return make("longSet", "Longer set than usual.", 4)
            }
            if secs < 0.6 * usual {
                return make("shortSet", "Shorter set. Slow down.", 5)
            }
        }

        // 6. Low time under tension
        if !input.setSecondsIsEstimate,
           let secs = input.setSeconds,
           let reps = input.loggedReps, reps >= 3,
           secs / Double(reps) < 2.0 {
            return make("lowTUT", "Slow the lowering.", 6)
        }

        return nil
    }

    private static func make(_ id: String, _ key: String, _ priority: Int) -> Tip {
        let text = String(localized: String.LocalizationValue(key))
        return Tip(id: id, text: text, priority: priority)
    }
}
