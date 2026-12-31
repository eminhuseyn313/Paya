import Foundation
import SwiftData

/// Cleans up duplicate TrainingSession rows (the same workout saved twice).
///
/// Why this exists: before the re-entry guard in `completeSession` and the single-flight
/// guard in `ExternalWorkoutImporter`, one workout could be saved several times. Every
/// total, record, calorie number and the month calendar then counted it several times.
///
/// Rule (same profile, same source, same day type, and the times overlap,
/// or the same Apple workout id; QA Dec 31): keep the copy with the most completed sets and delete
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
            // QA Dec 31: "same kind within 10 minutes" deleted real workouts (two short Apple walks).
            // Now a copy is only a copy when the Apple workout id matches (below), or when B starts
            // before A ends (the times overlap) and it is the same source and day type. Two different
            // Apple workout ids are never copies. A copy saved twice has the same start, so a
            // 0-minute session counts as 1 minute long here.
            let aEnd = a.date.addingTimeInterval(Double(max(a.durationMinutes, 1)) * 60)
            var j = i + 1
            while j < all.count, all[j].date < aEnd {
                let b = all[j]
                let sameExternal = a.externalWorkoutId != nil && a.externalWorkoutId == b.externalWorkoutId
                let differentApple = a.externalWorkoutId != nil && b.externalWorkoutId != nil && !sameExternal
                let sameKind = a.sourceRaw == b.sourceRaw && a.sessionType == b.sessionType
                if !gone.contains(b.id), sameExternal || (sameKind && !differentApple) { group.append(b) }
                j += 1
            }
            // Same Apple workout id can also be further apart (no overlap needed).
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
