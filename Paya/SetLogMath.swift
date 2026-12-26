import Foundation

// MARK: - Saved sets: one way to get volume, reps and e1RM
//
// Every screen that adds up weight x reps now calls these, so the phone, charts,
// the PDF report, the share cards and the coach all agree.
// The real rules live in ExerciseLoadLogic.swift (pure Foundation, tested on Linux).

/// Looks the exercise-name guess up once per name (charts walk thousands of sets).
final class LoadProfileCache: @unchecked Sendable {
    static let shared = LoadProfileCache()
    private let lock = NSLock()
    private var store: [String: LoadProfile] = [:]

    func profile(for name: String) -> LoadProfile {
        let key = name.lowercased()
        lock.lock(); defer { lock.unlock() }
        if let hit = store[key] { return hit }
        let p = LoadProfile.infer(name: name)
        if store.count > 4000 { store.removeAll() }
        store[key] = p
        return p
    }
}

extension ExerciseLog {
    /// What the weight of this exercise means. Uses what was saved at log time; older logs guess from the name.
    var loadProfile: LoadProfile {
        var p = LoadProfileCache.shared.profile(for: exerciseName)
        if let e = LoadEntry(rawValue: loadEntryRaw) { p.entry = e }
        if let q = LoadEquipment(rawValue: equipmentRaw) { p.equipment = q }
        if p.entry == .assistance { p.isAssisted = true; if p.bodyweightFraction == 0 { p.bodyweightFraction = 1 } }
        if p.entry != .assistance { p.isAssisted = false }
        if isUnilateral { p.isUnilateral = true }
        return p
    }

    /// Working (not warm-up) completed sets.
    var workingSets: [SetLog] { sets.filter { $0.isCompleted && !$0.isWarmUp } }

    /// Tonnage of this exercise (working sets, both sides, per-hand x2, bodyweight share).
    var volumeKg: Double { sets.reduce(0) { $0 + ($1.isCompleted ? $1.volumeKg : 0) } }
}

extension SetLog {
    var loadProfile: LoadProfile {
        exercise?.loadProfile ?? LoadProfileCache.shared.profile(for: "")
    }

    /// True for sets that count: finished and not a warm-up.
    var countsAsWork: Bool { isCompleted && !isWarmUp }

    /// All reps in this set (left + right for one-sided sets).
    var totalReps: Int { LoadMath.totalReps(reps: reps, repsRight: repsRight) }

    /// Kilograms moved on every rep (per-hand x2, assisted = body - help, pulley, body share).
    var loadPerRepKg: Double {
        LoadMath.loadPerRepKg(entered: weightKg, profile: loadProfile, bodyKg: bodyKg,
                              cableFactor: exercise?.cableFactor ?? 1)
    }

    /// Tonnage of this set. 0 for warm-ups. Call it only on finished sets (or filter yourself).
    var volumeKg: Double {
        LoadMath.volumeKg(entered: weightKg, reps: reps, repsRight: repsRight, isWarmUp: isWarmUp,
                          profile: loadProfile, bodyKg: bodyKg, cableFactor: exercise?.cableFactor ?? 1)
    }

    /// Estimated one-rep max (0 when unknown, for warm-ups, timed and reps-only moves).
    var e1RMKg: Double {
        LoadMath.e1RMKg(entered: weightKg, reps: reps, repsRight: repsRight, isWarmUp: isWarmUp,
                        profile: loadProfile, bodyKg: bodyKg)
    }

    /// "6 + 6" / "8 L + 7 R" / "10".
    var repsText: String {
        (repsRight > 0 || (exercise?.isUnilateral ?? false))
            ? UnilateralFlow.repsText(left: reps, right: repsRight) : "\(reps)"
    }
}
