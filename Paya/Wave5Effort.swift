import AppIntents
import SwiftUI

// MARK: - Backlog wave 5 · 1B: effort, automatic from the Watch (Emin's round-2 pick, Dec 23)
//
// Nothing to answer after a set. During the rest, the lock screen shows how hard the last set
// was — "Hard · HR 168" — read from the Watch: rep speed (SetEffortCheck, reps left) when the
// Watch sent rep data, else the set's peak heart rate against your max. One button corrects it
// ("It was easy" / "It was hard"). The read is saved as the set's effort (RPE) only when you
// hadn't rated the set yourself; a correction always wins.
// Executing copy of the intent (the widget has an identical copy so Button(intent:) compiles).

extension Notification.Name {
    static let payaLockCorrectEffort = Notification.Name("payaLockCorrectEffort")
}

struct CorrectEffortIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "Correct set effort"
    static var isDiscoverable: Bool = false
    init() {}
    func perform() async throws -> some IntentResult {
        await MainActor.run { NotificationCenter.default.post(name: .payaLockCorrectEffort, object: nil) }
        return .result()
    }
}

enum AutoEffort {
    enum Level: String { case easy, ok, hard }
    /// Sets the person corrected from the lock screen (set id → level). In memory, this session only.
    @MainActor static var corrected: [UUID: Level] = [:]

    static func rpe(_ l: Level) -> Int { l == .easy ? 6 : l == .ok ? 8 : 9 }

    /// From reps left (0–1 hard, 2 ok, 3+ easy), else peak heart rate as % of max.
    static func level(rir: Int?, peakHR: Int?, maxHR: Int) -> Level? {
        if let rir { return rir <= 1 ? .hard : rir == 2 ? .ok : .easy }
        guard let hr = peakHR, maxHR > 0 else { return nil }
        let p = Double(hr) / Double(maxHR)
        return p >= 0.87 ? .hard : p >= 0.75 ? .ok : .easy
    }
}

extension TrainViewModel {
    /// The most recently finished working set of this workout.
    private func lastFinishedSet() -> (exerciseId: String, index: Int, set: SetState)? {
        var best: (String, Int, SetState)?
        for (id, st) in exerciseStates {
            for (i, s) in st.sets.enumerated() where s.isCompleted && !s.isWarmup {
                if best == nil || (s.completedAt ?? .distantPast) > (best!.2.completedAt ?? .distantPast) { best = (id, i, s) }
            }
        }
        return best.map { ($0.0, $0.1, $0.2) }
    }

    /// What the lock screen shows during rest: "easy|ok|hard" (+ "*" when corrected) and the peak HR.
    /// Also saves the read as the set's effort when the set has no effort yet.
    func lockScreenEffort() -> (raw: String, bpm: Int?)? {
        guard isSessionActive, RestTimerManager.shared.isActive, let last = lastFinishedSet() else { return nil }
        if let fixed = AutoEffort.corrected[last.set.id] { return (fixed.rawValue + "*", last.set.peakHR) }
        let check = effortCheck(exerciseId: last.exerciseId, setIndex: last.index)
        let rir = (check?.confidence ?? .low) == .low ? nil : check?.estimatedRIR
        guard let lvl = AutoEffort.level(rir: rir, peakHR: last.set.peakHR, maxHR: LiveHRManager.shared.maxHR) else { return nil }
        if last.set.rpe == 0 { updateRPE(exerciseId: last.exerciseId, setIndex: last.index, rpe: AutoEffort.rpe(lvl)) }
        return (lvl.rawValue, last.set.peakHR)
    }

    /// "It was easy" when the read said hard or ok; "It was hard" when it said easy.
    func correctEffortFromActivity() {
        guard let last = lastFinishedSet(), let shown = lockScreenEffort() else { return }
        let current = AutoEffort.Level(rawValue: shown.raw.replacingOccurrences(of: "*", with: "")) ?? .ok
        let fixed: AutoEffort.Level = current == .easy ? .hard : .easy
        AutoEffort.corrected[last.set.id] = fixed
        updateRPE(exerciseId: last.exerciseId, setIndex: last.index, rpe: AutoEffort.rpe(fixed))
        pushWatchSnapshot()
    }
}

private struct AutoEffortControls: ViewModifier {
    let vm: TrainViewModel?
    func body(content: Content) -> some View {
        content.onReceive(NotificationCenter.default.publisher(for: .payaLockCorrectEffort)) { _ in
            vm?.correctEffortFromActivity()
        }
    }
}

extension View {
    /// Wiring: one line in TrainViewModel+LockScreen's modifier.
    func autoEffortControls(_ vm: TrainViewModel?) -> some View { modifier(AutoEffortControls(vm: vm)) }
}
