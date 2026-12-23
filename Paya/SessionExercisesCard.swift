import SwiftUI
import SwiftData

// MARK: - Every exercise and set of a finished session

struct SessionExercisesCard: View {
    let session: TrainingSession
    let useLbs: Bool

    @Environment(\.modelContext) private var modelContext
    @State private var expanded: Set<UUID> = []
    /// Per exercise log: best weight and best estimated max from earlier sessions.
    @State private var earlier: [UUID: (topKg: Double, e1rm: Double)] = [:]

    private var logs: [ExerciseLog] {
        session.exercises
            .filter { $0.sets.contains { $0.isCompleted } }
            .sorted { $0.orderIndex < $1.orderIndex }
    }

    private func workSets(_ log: ExerciseLog) -> [SetLog] {
        log.sets.filter { $0.isCompleted && !$0.isWarmUp }.sorted { $0.setNumber < $1.setNumber }
    }

    private func bestSet(_ log: ExerciseLog) -> SetLog? {
        let sets = workSets(log).filter { !SetOutlierGuard.implausible(weightKg: $0.weightKg, exerciseName: log.exerciseName) }
        return sets.max { $0.e1RMKg < $1.e1RMKg } ?? sets.last
    }

    var body: some View {
        if !logs.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                PulseCapsLabel(title: Tr.t("Exercises"), icon: "list.bullet", tint: Pulse.textSecondary)
                ForEach(logs, id: \.id) { log in card(log) }
            }
            .task { loadEarlier() }
        }
    }

    @ViewBuilder
    private func card(_ log: ExerciseLog) -> some View {
        let sets = workSets(log)
        let best = bestSet(log)
        let prev = earlier[log.id]
        let isOpen = expanded.contains(log.id)
        let gain: Double? = {
            guard let best, let prev, prev.topKg > 0, best.weightKg > prev.topKg else { return nil }
            return best.weightKg - prev.topKg
        }()
        let isPR: Bool = {
            guard let best, let prev, prev.e1rm > 0 else { return false }
            return best.e1RMKg > prev.e1rm + 0.01
        }()
        VStack(alignment: .leading, spacing: 10) {
            Button {
                Haptics.select()
                withAnimation(Pulse.Motion.standard) {
                    if isOpen { expanded.remove(log.id) } else { expanded.insert(log.id) }
                }
            } label: {
                HStack(alignment: .center, spacing: 12) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(verbatim: Tr.exercise(log.exerciseName))
                            .font(.pulse(size: 15, weight: .semibold))
                            .foregroundColor(Pulse.textPrimary)
                            .lineLimit(2)
                        HStack(spacing: 8) {
                            if let best {
                                Text(verbatim: SetRowsView.text(best, useLbs: useLbs))
                                    .font(.pulse(size: 20, weight: .bold, design: .rounded))
                                    .foregroundColor(Pulse.textPrimary)
                                    .monospacedDigit()
                                    .lineLimit(1).minimumScaleFactor(0.7)
                            }
                            if let gain {
                                Text(verbatim: "+" + WeightUnit.text(kg: gain, useLbs: useLbs) + " " + Tr.t(uWeightUnit.label(seLbs)))
                                    .font(.pulse(size: 13, weight: .bold))
                                    .foregroundColor(Pulse.positive)
                            }
                            if isPR {
                                Label(Tr.t("PR"), systemImage: "trophy.fill")
                                    .font(.pulse(size: 13, weight: .bold))
                                    .foregroundColor(Pulse.energyText)
                                    .padding(.horizontal, 8).padding(.vertical, 3)
                                    .background(Pulse.energy.opacity(0.16))
                                    .clipShape(Capsule())
                            }
                        }
                    }
                    Spacer(minLength: 8)
                    VStack(alignment: .trailing, spacing: 6) {
                        setBars(sets)
                        rpeDots(sets)
                    }
                    Image(systemName: isOpen ? "chevron.up" : "chevron.down")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(Pulse.textTertiary)
                }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Tr.exercise(log.exerciseName))

            if isOpen {
                VStack(alignment: .leading, spacing: 4) {
                    SetRowsView(sets: log.sets, useLbs: useLbs)
                    if !log.note.isEmpty {
                        Text(verbatim: log.note).font(.pulse(size: 13)).foregroundColor(Pulse.textSecondary)
                    }
                }
                .transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .pulseSurface(padding: 14)
    }

    /// One thin bar per working set, height = weight (or reps for bodyweight sets).
    private func setBars(_ sets: [SetLog]) -> some View {
        let values = sets.map { $0.weightKg > 0 ? $0.weightKg : Double($0.totalReps) }
        let top = max(values.max() ?? 1, 1)
        return HStack(alignment: .bottom, spacing: 3) {
            ForEach(Array(values.enumerated()), id: \.offset) { _, v in
                RoundedRectangle(cornerRadius: 2)
                    .fill(Pulse.energy.opacity(0.85))
                    .frame(width: 6, height: max(4, 28 * CGFloat(v / top)))
            }
        }
        .frame(height: 28, alignment: .bottom)
        .accessibilityHidden(true)
    }

    /// Effort as a small coloured dot per set, not a text column.
    private func rpeDots(_ sets: [SetLog]) -> some View {
        HStack(spacing: 3) {
            ForEach(Array(sets.enumerated()), id: \.offset) { _, s in
                Circle()
                    .fill(s.rpe <= 0 ? Color.clear : (s.rpe <= 6 ? Pulse.positive : (s.rpe <= 8 ? Pulse.warning : Pulse.critical)))
                    .frame(width: 6, height: 6)
            }
        }
        .accessibilityHidden(true)
    }

    private func loadEarlier() {
        var out: [UUID: (topKg: Double, e1rm: Double)] = [:]
        for log in logs {
            let exId = log.exerciseId
            let desc = FetchDescriptor<ExerciseLog>(predicate: #Predicate<ExerciseLog> { $0.exerciseId == exId })
            var tops: [Double] = [], e1: [Double] = []
            for other in (try? modelContext.fetch(desc)) ?? [] {
                guard let s = other.session, s.id != session.id, s.date < session.date, s.isCompleted else { continue }
                let w = other.sets.filter { $0.isCompleted && !$0.isWarmUp && $0.weightKg > 0 && !SetOutlierGuard.implausible(weightKg: $0.weightKg, exerciseName: log.exerciseName) }
                if let t = w.map({ $0.weightKg }).max() { tops.append(t) }
                if let e = w.map({ $0.e1RMKg }).max() { e1.append(e) }
            }
            tops.sort(by: >); e1.sort(by: >)
            if tops.count >= 2, tops[0] > tops[1] * 1.6 { tops.removeFirst() }
            if e1.count >= 2, e1[0] > e1[1] * 1.6 { e1.removeFirst() }
            out[log.id] = (tops.first ?? 0, e1.first ?? 0)
        }
        earlier = out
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
        let repsPart = s.repsText
        guard s.weightKg > 0 else { return Tr.f("%lld reps", s.totalReps) }
        return "\(WeightUnit.text(kg: s.weightKg, useLbs: useLbs)) \(Tr.t(uWeightUnit.label(seLbs))) × \(repsPart)"
    }
}
