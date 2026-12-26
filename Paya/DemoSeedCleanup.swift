import Foundation
import SwiftData

// One-time cleanup of fake sessions that old DEBUG-only seeders wrote into
// history (they put a Goblet Squat into Monday's order and suggestions).
// Matching is strict so real workouts are never touched.
enum DemoSeedCleanup {
    private static let flag = "demo_seed_cleanup_v1_done"
    private static let seededNote = "Monday push/pull/legs + arms — full session completed"

    @MainActor
    static func removeIfNeeded(context: ModelContext) {
        guard !UserDefaults.standard.bool(forKey: flag) else { return }
        guard let sessions = try? context.fetch(FetchDescriptor<TrainingSession>()) else { return }
        let cal = Calendar.current
        for s in sessions {
            // Seeder 1: unique note text.
            let isAug10 = s.notes == seededNote
            // Seeder 2: Manual, 12:00 on 2026-08-19, with its signature last exercise.
            let c = cal.dateComponents([.year, .month, .day, .hour, .minute], from: s.date)
            let isAug19 = s.sessionType == "Manual" && c.year == 2026 && c.month == 8 && c.day == 19
                && c.hour == 12 && c.minute == 0
                && s.exercises.contains { $0.exerciseId == "goblet_squat" }
            if isAug10 || isAug19 { context.delete(s) }
        }
        try? context.save()

        // The seeders logged Goblet Squat twice, which made the lost-exercise repair
        // treat it as a habit and restore it into the day templates. Remove those
        // restored rows, but only if no real completed set of it exists any more.
        let realGoblet = (try? context.fetch(FetchDescriptor<ExerciseLog>()))?.contains {
            $0.exerciseName.lowercased() == "goblet squat" && $0.sets.contains { $0.isCompleted }
        } ?? true
        if !realGoblet, let rows = try? context.fetch(FetchDescriptor<CustomSessionExercise>()) {
            for r in rows where r.exerciseName.lowercased() == "goblet squat"
                && r.sourceRaw == CustomSessionExercise.Source.library.rawValue {
                context.delete(r)
            }
            try? context.save()
        }
        UserDefaults.standard.set(true, forKey: flag)
    }
}
