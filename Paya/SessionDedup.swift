import Foundation
import SwiftData

/// Cleans up duplicate TrainingSession rows (the same workout saved twice).
///
/// Why this exists: before the re-entry guard in `completeSession` and the single-flight
/// guard in `ExternalWorkoutImporter`, one workout could be saved several times. Every
/// total, record, calorie number and the month calendar then counted it several times.
///
/// Rule (same profile, same source, same day type, started within 10 minutes of each other,
/// or the same Apple workout id): keep the copy with the most completed sets and delete
/// the rest. Runs on every launch; it is cheap and does nothing when there are no copies.
enum SessionDedup {
    /// Dec 25 (8 copies removed on Emin's phone): copies removed here are remembered, so a cloud
    /// restore never brings the same copy back on the next launch.
    private static let removedKey = "sessionDedup_removedIds"
    nonisolated static var removedIds: Set<UUID> {
        Set((UserDefaults.standard.stringArray(forKey: removedKey) ?? []).compactMap(UUID.init(uuidString:)))
    }
    nonisolated private static func rememberRemoved(_ id: UUID) {
        var list = UserDefaults.standard.stringArray(forKey: removedKey) ?? []
        list.append(id.uuidString)
        UserDefaults.standard.set(Array(list.suffix(500)), forKey: removedKey)
    }

    @discardableResult
    @MainActor
    static func run(context: ModelContext) -> Int {
        let pid = ActiveProfile.id
        // QA Dec 31: this ran over the WHOLE history on every launch (slow after a year of workouts).
        // The whole history is cleaned once per profile; after that only the last 45 days, where new
        // copies can appear (imports, Watch, restore).
        let fullKey = "sessionDedup_full_v1_\(pid?.uuidString ?? "none")"
        let cutoff = UserDefaults.standard.bool(forKey: fullKey)
            ? Date().addingTimeInterval(-45 * 86_400) : Date.distantPast
        let descriptor = FetchDescriptor<TrainingSession>(
            predicate: #Predicate<TrainingSession> { $0.profileId == pid && $0.date >= cutoff },
            sortBy: [SortDescriptor(\.date)]
        )
        defer { UserDefaults.standard.set(true, forKey: fullKey) }
        guard let all = try? context.fetch(descriptor), all.count > 1 else { return 0 }

        func score(_ s: TrainingSession) -> Int {
            s.exercises.reduce(0) { $0 + $1.sets.filter(\.isCompleted).count } * 10_000
                + s.exercises.count * 100
                + (s.hrSamples?.count ?? 0) / 100
        }

        var removed = 0
        var gone = Set<UUID>()
        for (i, a) in all.enumerated() where !gone.contains(a.id) {
            var group = [a]
            var j = i + 1
            while j < all.count, all[j].date.timeIntervalSince(a.date) <= 600 {
                let b = all[j]
                let sameExternal = a.externalWorkoutId != nil && a.externalWorkoutId == b.externalWorkoutId
                let sameKind = a.sourceRaw == b.sourceRaw && a.sessionType == b.sessionType
                if !gone.contains(b.id), sameExternal || sameKind { group.append(b) }
                j += 1
            }
            // Same Apple workout id can also be further apart than 5 minutes.
            if let ext = a.externalWorkoutId {
                for b in all where b.id != a.id && b.externalWorkoutId == ext && !gone.contains(b.id)
                    && !group.contains(where: { $0.id == b.id }) { group.append(b) }
            }
            guard group.count > 1 else { continue }
            let keep = group.max { score($0) < score($1) } ?? a
            for s in group where s.id != keep.id {
                gone.insert(s.id)
                rememberRemoved(s.id)
                context.delete(s)
                removed += 1
            }
        }
        if removed > 0 {
            try? context.save()
            print("SessionDedup: removed \(removed) duplicate session(s)")
        }
        return removed
    }
}
