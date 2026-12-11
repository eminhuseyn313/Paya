import SwiftUI

// MARK: - Every exercise and set of a finished session

struct SessionExercisesCard: View {
    let session: TrainingSession
    let useLbs: Bool

    private var logs: [ExerciseLog] {
        session.exercises
            .filter { $0.sets.contains { $0.isCompleted } }
            .sorted { $0.orderIndex < $1.orderIndex }
    }

    var body: some View {
        if !logs.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                Text("Exercises")
                    .font(.pulse(size: 14, weight: .bold))
                    .foregroundColor(Pulse.textPrimary)
                ForEach(logs, id: \.id) { log in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(verbatim: log.exerciseName)
                            .font(.pulse(size: 14, weight: .semibold))
                            .foregroundColor(Pulse.textPrimary)
                        SetRowsView(sets: log.sets, useLbs: useLbs)
                        if !log.note.isEmpty {
                            Text(verbatim: log.note)
                                .font(.pulse(.caption))
                                .foregroundColor(Pulse.textTertiary)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .payaCard(padding: 14)
        }
    }
}

/// Numbered "weight × reps" rows for the completed sets of one exercise.
struct SetRowsView: View {
    let sets: [SetLog]
    let useLbs: Bool

    var body: some View {
        let done = sets.filter(\.isCompleted).sorted { $0.setNumber < $1.setNumber }
        ForEach(Array(done.enumerated()), id: \.element.id) { i, s in
            HStack(spacing: 10) {
                Text(verbatim: "\(i + 1)")
                    .foregroundColor(Pulse.textTertiary)
                    .frame(width: 18, alignment: .leading)
                Text(verbatim: Self.text(s, useLbs: useLbs))
                    .foregroundColor(Pulse.textPrimary)
                Spacer()
                if s.rpe > 0 {
                    Text(verbatim: "RPE \(s.rpe)").foregroundColor(Pulse.textTertiary)
                }
            }
            .font(.pulse(size: 13))
            .monospacedDigit()
        }
    }

    static func text(_ s: SetLog, useLbs: Bool) -> String {
        guard s.weightKg > 0 else { return Tr.f("%lld reps", s.reps) }
        let w = ((useLbs ? s.weightKg * 2.20462 : s.weightKg) * 10).rounded() / 10
        let ws = w == w.rounded() ? String(Int(w)) : String(format: "%.1f", w)
        return "\(ws) \(Tr.t(useLbs ? "lbs" : "kg")) × \(s.reps)"
    }
}
