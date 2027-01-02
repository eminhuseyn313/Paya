import Foundation

/// Jan 2 2027 (expert review): Siri "Log my weight" saved 150 lb as 150 kg. Pure unit rules for the intent,
/// tested in tools/crash_logic_test.
nonisolated enum IntentWeight {
    /// Kilograms from what Siri or Shortcuts gave. A pounds unit converts; a kilograms unit stays; any other
    /// symbol (a bare number arrives in the phone's default unit) follows the unit picked in Paya.
    static func kilograms(value: Double, unitSymbol: String, prefersLbs: Bool) -> Double {
        switch unitSymbol.lowercased() {
        case "lb", "lbs", "pound", "pounds": return value / 2.2046226218
        case "kg", "kilogram", "kilograms": return value
        case "st", "stone": return value * 6.35029318
        case "g": return value / 1000
        default: return prefersLbs ? value / 2.2046226218 : value
        }
    }

    /// A body weight a person can have. Anything else is a mistake and is not saved.
    static func isPlausibleKg(_ kg: Double) -> Bool { kg.isFinite && kg >= 20 && kg <= 350 }
}
