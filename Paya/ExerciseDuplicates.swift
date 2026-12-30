import Foundation

// MARK: - Library duplicates (Dec 30, Emin's picks)
//
// The same movement was in the library twice under two names. Emin picked which copy goes.
// A removed copy is hidden from the library only: its name still opens the kept one, so logged
// history, programs, plans and swaps that use the old name keep working.
nonisolated enum ExerciseDuplicates {

    /// Removed name (lowercased) -> name of the copy that stays.
    static let keeperByRemoved: [String: String] = [
        "shoulder press machine": "Machine Shoulder Press",
        "machine shoulder (military) press": "Machine Shoulder Press",
        "triceps dip machine": "Dip Machine",
        "overhead cable triceps extension": "Cable Rope Overhead Triceps Extension",
        "triceps overhead extension with rope": "Cable Rope Overhead Triceps Extension",
        "chest press machine": "Machine Bench Press",
        "hip adduction machine": "Thigh Adductor",
        "upright cable row": "Cable Upright Row",
        "decline smith press": "Smith Machine Decline Press",
        "barbell full squat": "Barbell Squat",
    ]

    /// The kept name when `name` is a removed copy, else nil.
    static func keeper(for name: String) -> String? {
        keeperByRemoved[name.lowercased()]
    }

    static func isRemoved(_ name: String) -> Bool {
        keeperByRemoved[name.lowercased()] != nil
    }
}
