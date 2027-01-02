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
        // Dec 30, second round: Emin kept the Paya copy (it has the 3D clip); it also gets the photo (ExerciseImageOverrides).
        "leverage incline chest press": "Incline Chest Press Machine",
        "thigh abductor": "Hip Abduction Machine (Glute Abductor)",
        "low cable crossover": "Low Cable Fly",
        "one-legged cable kickback": "Cable Glute Kickback",
        "standing cable wood chop": "Cable Woodchop",
        "air bike": "Bicycle Crunch",
        "knee/hip raise on parallel bars": "Captain's Chair Leg Raise",
        "shoulder press - with bands": "Resistance Band Overhead Press",
        "cat stretch": "Cat Cow",
        // Jan 2 2027 (Emin: "hyperextension, back extension ... disappeared from my list. Fix it."):
        // "Hyperextensions (Back Extensions)" is visible again (listed in the keep list below).
        // Dec 31 (Emin, "Hamısını gizlət (5)"): missed in the Dec 30 review, found in the full sweep.
        "leverage shoulder press": "Machine Shoulder Press",
        "pushups (close and wide hand positions)": "Pushups",
    ]

    /// Names Emin asked to keep in the library. scripts/preflight.py fails if one of them is hidden above.
    static let mustStayVisible: [String] = [
        "Hyperextensions (Back Extensions)",   // Jan 2 2027
        "Back Extension Machine",              // Jan 2 2027
        "45-Degree Hip Extension",             // Jan 2 2027
    ]

    /// The kept name when `name` is a removed copy, else nil.
    static func keeper(for name: String) -> String? {
        keeperByRemoved[name.lowercased()]
    }

    static func isRemoved(_ name: String) -> Bool {
        keeperByRemoved[name.lowercased()] != nil
    }
}
