import Foundation

extension Notification.Name {
    /// Posted by ContentView when scenePhase enters .background.
    /// PulseTrainView listens for this to persist the active session.
    static let payaWillBackground = Notification.Name("payaWillBackground")
    /// Dec 26: Home picked a workout day to open in the Train tab (see TrainViewModel.openDayKey).
    static let payaOpenTrainDay = Notification.Name("payaOpenTrainDay")
}

// MARK: - Active Session Persistence
//
// Saves the in-progress workout state to disk so that if the app is
// terminated (by the user, iOS memory pressure, or a crash) the session
// can be restored on next launch — no more lost sets.
//
// The snapshot is written:
//   • On every set toggle (completed/uncompleted)
//   • On every weight or rep edit
//   • When the app enters background (scenePhase == .background)
//   • When a session is started
//
// The snapshot is cleared:
//   • When the session is completed (data moves to SwiftData)
//   • When the session is explicitly discarded by the user
//
// Storage: JSON in UserDefaults under "paya_active_session". This is
// intentionally NOT SwiftData — the active session is transient state
// that doesn't need indexing, relationships, or migration. UserDefaults
// + Codable is simpler, faster to write (no context.save() overhead),
// and avoids the risk of SwiftData model version conflicts.

nonisolated struct ActiveSessionSnapshot: Codable {
    /// QA Dec 31: a workout with logged sets used to be thrown away (sets and all) once it was 6 h old.
    /// Now it is kept for 24 h so the person can still finish and save it; an empty one still expires at 6 h.
    var restoreWindow: TimeInterval {
        exercises.contains { $0.sets.contains { $0.isCompleted } } ? 24 * 3600 : 6 * 3600
    }
    let sessionTypeCode: String     // e.g. "A", "B", "C"
    let sessionLabel: String        // e.g. "Push/Pull/Legs + Arms"
    let startTime: Date
    let pausedElapsed: TimeInterval
    let isPaused: Bool
    let isSimpleMode: Bool
    let isFlareDay: Bool
    let exercises: [ExerciseSnapshot]
    /// QA Dec 31: when the current pause began. Optional so a session saved by an older build still restores.
    var pauseStartedAt: Date? = nil

    nonisolated struct ExerciseSnapshot: Codable {
        let id: String
        let name: String
        let muscleGroup: String
        let note: String
        let cableAttachment: String?
        let cablePosition: String?
        let isExpanded: Bool
        // We don't persist the full ExerciseDefinition — on restore we
        // rebuild from the program. Only the user-entered data matters.
        let sets: [SetSnapshot]
        var firstSideRaw: String? = nil   // one-sided exercises: "left" / "right"
    }

    nonisolated struct SetSnapshot: Codable {
        let setNumber: Int
        let weightKg: Double
        let reps: Int
        let isCompleted: Bool
        let isWarmup: Bool
        let setTypeRaw: String
        let rpe: Int
        let peakHR: Int?
        let avgHR: Int?
        let endHR: Int?
        // Added later: all optional so a session saved by an older build still restores.
        var repsRight: Int? = nil          // one-sided sets: right-side reps (reps = left)
        var sidesDone: Int? = nil          // one-sided sets: 0, 1 or 2 sides logged
        var restBeforeSeconds: Int? = nil
        var completedAt: Date? = nil
    }
}

enum ActiveSessionStore {

    private static let key = "paya_active_session"
    /// One serial queue: saving a set no longer encodes and writes on the main thread, and
    /// save / clear / load stay in order.
    private nonisolated static let queue = DispatchQueue(label: "paya.activeSession", qos: .utility)

    // MARK: - Save

    static func save(_ snapshot: ActiveSessionSnapshot) {
        let key = key
        queue.async {
            guard let data = try? JSONEncoder().encode(snapshot) else { return }
            UserDefaults.standard.set(data, forKey: key)
        }
    }

    // MARK: - Load

    static func load() -> ActiveSessionSnapshot? {
        let key = key
        let stored: Data? = queue.sync { UserDefaults.standard.data(forKey: key) }
        guard let data = stored,
              let snapshot = try? JSONDecoder().decode(ActiveSessionSnapshot.self, from: data) else {
            return nil
        }
        return snapshot
    }

    // MARK: - Clear

    static func clear() {
        let key = key
        queue.async { UserDefaults.standard.removeObject(forKey: key) }
    }

    // MARK: - Has Pending Session

    static var hasPendingSession: Bool {
        let key = key
        return queue.sync { UserDefaults.standard.data(forKey: key) != nil }
    }
}
