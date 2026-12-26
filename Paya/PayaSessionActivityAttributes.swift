import ActivityKit
import Foundation

// MARK: - Live Activity contract
// Mirrors PayaSessionActivityAttributes in the PayaWidgets target — same
// cross-target duplication convention already used for the widget snapshot
// (see RecoveryWidget.swift's PayaWidgetSnapshot comment): this project's
// file-system-synchronized target groups make cross-target file sharing
// more fragile than a small, deliberately-duplicated contract.

nonisolated struct PayaSessionActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var exerciseName: String
        var setLabel: String
        var exerciseProgress: String
        var restEndDate: Date?
        var restTotalSeconds: Int?
        /// Current set's weight — shown in the notification so the user can
        /// verify what they entered without unlocking.
        var weightKg: Double?
        /// Current set's rep count.
        var reps: Int?
        /// Exercise measurement type (e.g. "weightedReps", "bodyweightReps",
        /// "timed") — determines whether to show the weight field.
        var measurementRaw: String?
        /// Pound users see pounds on the lock screen (nil = kilograms, older builds).
        var useLbs: Bool?
        /// One-sided exercises: "Left side" / "Right side" (nil otherwise).
        var sideText: String?
        /// Backlog wave 5 · 1B: last set's effort during rest, "easy" / "ok" / "hard" (+ "*" when corrected), and its peak HR.
        var effortRaw: String? = nil
        var effortBPM: Int? = nil
    }

    var sessionLabel: String
    var colorHex: String
}
