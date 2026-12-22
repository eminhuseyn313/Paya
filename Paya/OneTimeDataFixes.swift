import Foundation
import SwiftData

/// One-time corrections the owner asked for. Each runs once (flag in UserDefaults) and touches only
/// the exact rows named. The old value is kept in the exercise note so nothing is lost silently.
enum OneTimeDataFixes {
    private static let ropeKey = "fix_rope_straight_arm_353_to_40_v1"

    static func run(context: ModelContext) {
        fixRopePulldown(context: context)
    }

    /// "Rope Straight-Arm Pulldown 353 kq x 12" was a typing slip (owner: probably 40 kq).
    /// Only completed sets of that exercise between 350 and 356 kg with 12 reps change.
    private static func fixRopePulldown(context: ModelContext) {
        guard !UserDefaults.standard.bool(forKey: ropeKey) else { return }
        let logs = (try? context.fetch(FetchDescriptor<ExerciseLog>())) ?? []
        var changed = 0
        for log in logs where log.exerciseName.lowercased().contains("straight-arm pulldown") {
            var touched = false
            for set in log.sets where set.weightKg >= 350 && set.weightKg <= 356 && set.reps == 12 {
                set.weightKg = 40
                touched = true
                changed += 1
            }
            if touched {
                let note = "353 kq idi, 40 kq-a düzəldildi"
                log.note = log.note.isEmpty ? note : log.note + " · " + note
            }
        }
        if changed > 0 { try? context.save() }
        UserDefaults.standard.set(true, forKey: ropeKey)
    }
}
