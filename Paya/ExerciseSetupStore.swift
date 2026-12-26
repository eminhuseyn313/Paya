import Foundation

// MARK: - Per-exercise setup (remembered on this phone)
//
// Small choices the user makes ONCE per exercise and expects to be remembered:
//  - "One side at a time" (left + right inside one set)
//  - which side goes first
//  - cable pulley 1:1 or 2:1
//  - "Add weight" on a bodyweight move (weighted pull-up / dip)
//
// Stored in UserDefaults (no database change). Keyed by the lower-cased English name,
// so it also works for exercises that were swapped in or added from the library.
// Foundation only.

enum ExerciseSetupStore {

    private static func key(_ name: String, _ field: String) -> String {
        "paya_ex_setup_\(field)_\(name.lowercased().trimmingCharacters(in: .whitespaces))"
    }

    // MARK: One side at a time

    /// nil = nobody decided yet, so the name-based guess is used.
    static func unilateralOverride(for name: String, defaults: UserDefaults = .standard) -> Bool? {
        defaults.object(forKey: key(name, "uni")) as? Bool
    }

    static func setUnilateral(_ value: Bool?, for name: String, defaults: UserDefaults = .standard) {
        if let value { defaults.set(value, forKey: key(name, "uni")) }
        else { defaults.removeObject(forKey: key(name, "uni")) }
    }

    static func isUnilateral(name: String, defaults: UserDefaults = .standard) -> Bool {
        unilateralOverride(for: name, defaults: defaults) ?? LoadProfile.infer(name: name).isUnilateral
    }

    // MARK: First side

    static func firstSide(for name: String, defaults: UserDefaults = .standard) -> BodySide {
        BodySide(rawValue: defaults.string(forKey: key(name, "first")) ?? "") ?? .left
    }

    static func setFirstSide(_ side: BodySide, for name: String, defaults: UserDefaults = .standard) {
        defaults.set(side.rawValue, forKey: key(name, "first"))
    }

    // MARK: Cable pulley

    static func pulley(for name: String, defaults: UserDefaults = .standard) -> CablePulley {
        CablePulley(rawValue: defaults.integer(forKey: key(name, "pulley"))) ?? .oneToOne
    }

    static func setPulley(_ value: CablePulley, for name: String, defaults: UserDefaults = .standard) {
        defaults.set(value.rawValue, forKey: key(name, "pulley"))
    }

    // MARK: Added weight on a bodyweight move

    static func addsWeight(name: String, defaults: UserDefaults = .standard) -> Bool {
        defaults.bool(forKey: key(name, "addw"))
    }

    static func setAddsWeight(_ value: Bool, for name: String, defaults: UserDefaults = .standard) {
        defaults.set(value, forKey: key(name, "addw"))
    }

    // MARK: Equipment remembered from the exercise library

    /// Called when an exercise is added from the library: the library knows its equipment
    /// ("dumbbell", "cable", "machine" ...) even when the name does not say it.
    static func setLibraryEquipment(_ equipment: String?, for name: String, defaults: UserDefaults = .standard) {
        guard let equipment, !equipment.isEmpty else { return }
        defaults.set(equipment, forKey: key(name, "libeq"))
    }

    static func libraryEquipment(for name: String, defaults: UserDefaults = .standard) -> String? {
        defaults.string(forKey: key(name, "libeq"))
    }

    // MARK: Merged profile

    /// Name-based guess + the library's equipment + the user's own choices.
    static func profile(for name: String, libraryEquipment: String? = nil,
                        defaults: UserDefaults = .standard) -> LoadProfile {
        let lib = libraryEquipment ?? Self.libraryEquipment(for: name, defaults: defaults)
        let inferred = LoadProfile.infer(name: name, libraryEquipment: lib)
        var p = inferred
        if let o = unilateralOverride(for: name, defaults: defaults) {
            p.isUnilateral = o
            // Switching "one side at a time" ON for a two-dumbbell move: you hold ONE dumbbell now.
            if o, !inferred.isUnilateral, inferred.entry == .perHand { p.entry = .singleImplement }
        }
        // "Add weight" on a bodyweight move (weighted pull-up, dip).
        if p.equipment == .bodyweight, p.entry == .none, addsWeight(name: name, defaults: defaults) {
            p.entry = .addedWeight
        }
        return p
    }
}
