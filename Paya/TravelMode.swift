import Foundation

/// Backlog W5 A (Emin, 24 Dec): "Səfərdəyəm" — one switch and a number of days.
/// While it's on, today's plan swaps exercises that need a barbell, cable or machine to one that needs
/// only dumbbells or your body (the plan's own alternatives first, then a pool exercise for the same muscle).
/// Today only: the saved program never changes, and it switches itself off when the days are over.
@MainActor
enum TravelMode {
    private static var key: String { "travel_until_\(ActiveProfile.id?.uuidString ?? "default")" }

    static var until: Date? {
        let t = UserDefaults.standard.double(forKey: key)
        guard t > 0 else { return nil }
        let d = Date(timeIntervalSince1970: t)
        return d > Date() ? d : nil
    }

    static var isActive: Bool { until != nil }

    /// Days left, counting today.
    static var daysLeft: Int {
        guard let u = until else { return 0 }
        let cal = Calendar.current
        return max(1, (cal.dateComponents([.day], from: cal.startOfDay(for: Date()), to: cal.startOfDay(for: u)).day ?? 0))
    }

    static func turnOn(days: Int) {
        let cal = Calendar.current
        let end = cal.date(byAdding: .day, value: days, to: cal.startOfDay(for: Date())) ?? Date().addingTimeInterval(Double(days) * 86400)
        UserDefaults.standard.set(end.timeIntervalSince1970, forKey: key)
    }

    static func turnOff() { UserDefaults.standard.removeObject(forKey: key) }

    /// Dumbbells, bands and plain bodyweight work in most hotel gyms.
    static func fits(_ name: String) -> Bool {
        guard let g = GymGear.needed(by: name) else { return true }
        return g == .dumbbell
    }

    /// The first travel-friendly stand-in for `def`, or nil when it already fits / nothing fits.
    static func standIn(for def: ExerciseDefinition, avoiding taken: Set<String>) -> String? {
        guard !fits(def.name) else { return nil }
        if let alt = def.alternatives.first(where: { fits($0) && !taken.contains($0) }) { return alt }
        if let alt = def.alternativeExercise, fits(alt), !taken.contains(alt) { return alt }
        return ExercisePool.all.first {
            $0.muscleGroup == def.muscleGroup && fits($0.name) && !taken.contains($0.name)
        }?.name
    }
}
