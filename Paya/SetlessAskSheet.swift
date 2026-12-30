import SwiftUI
import SwiftData

/// Backlog S11 (Dec 24 sweep, FIXES-23DEC §7): a strength workout imported from Apple Fitness has no
/// exercises, so Home says "trained" and "0 sets" at once. Ask once, right after: which exercises?
/// "Planned day" copies today's program day into that workout (planned sets, weights and reps),
/// then opens the editor so the person corrects what they really did. Nothing changes without a tap.
struct SetlessAskSheet: View {
    let session: TrainingSession
    let done: (_ openEditor: Bool) -> Void
    @Environment(\.modelContext) private var modelContext
    @State private var plan: CustomSession?
    @State private var dayName = ""

    static func wasAsked(_ s: TrainingSession) -> Bool { UserDefaults.standard.bool(forKey: "setlessAsked_\(s.id.uuidString)") }
    static func markAsked(_ s: TrainingSession) { UserDefaults.standard.set(true, forKey: "setlessAsked_\(s.id.uuidString)") }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(verbatim: NCopy.t("Which exercises did you do?", "Hansı hərəkətləri etdin?"))
                .font(.pulse(size: 22, weight: .bold)).foregroundColor(Pulse.textPrimary)
            Text(verbatim: NCopy.f("Strength · %lld min · from Apple Fitness", "Güc · %lld dəq · Apple Fitness-dən", session.durationMinutes))
                .font(.pulse(size: 15)).foregroundColor(Pulse.textSecondary)
            if let plan, !plan.sortedExercises.isEmpty {
                Button { addPlanned(plan); done(true) } label: {
                    VStack(spacing: 2) {
                        Text(verbatim: NCopy.f("Planned day: %@", "Planlı gün: %@", dayName))
                            .font(.pulse(size: 16, weight: .bold))
                        Text(verbatim: NCopy.f("%lld exercises · you can fix the weights", "%lld hərəkət · çəkiləri düzəldə bilərsən", plan.sortedExercises.count))
                            .font(.pulse(size: 13))
                    }
                    .foregroundColor(.black).frame(maxWidth: .infinity, minHeight: 56)
                    .background(RoundedRectangle(cornerRadius: 16).fill(Pulse.energy))
                }
                .buttonStyle(.plain)
            }
            Button { done(true) } label: {
                Text(verbatim: NCopy.t("Choose them myself", "Özüm seçəcəyəm"))
                    .font(.pulse(size: 16, weight: .semibold)).foregroundColor(Pulse.textPrimary)
                    .frame(maxWidth: .infinity, minHeight: 50)
                    .background(RoundedRectangle(cornerRadius: 16).fill(Pulse.ink.opacity(0.06)))
            }
            .buttonStyle(.plain)
            Button { done(false) } label: {
                Text(verbatim: NCopy.t("Later", "Sonra")).font(.pulse(size: 15)).foregroundColor(Pulse.textSecondary)
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(.plain)
        }
        .padding(20)
        .background(Pulse.canvasFallback.ignoresSafeArea())
        .presentationDetents([.medium])
        .onAppear(perform: loadPlan)
    }

    private func loadPlan() {
        guard let day = TrainingDayStore.today(context: modelContext) else { return }
        dayName = day.name
        let code = day.code, pid = ActiveProfile.id
        let d = FetchDescriptor<CustomSession>(predicate: #Predicate<CustomSession> { $0.sessionTypeRaw == code && $0.profileId == pid })
        plan = (try? modelContext.fetch(d))?.first
    }

    private func addPlanned(_ plan: CustomSession) {
        guard session.exercises.isEmpty else { return }
        session.sessionType = plan.sessionTypeRaw
        for (i, ex) in plan.sortedExercises.enumerated() {
            let log = ExerciseLog(exerciseId: ex.exerciseId, exerciseName: ex.exerciseName, orderIndex: i, muscleGroup: "")
            modelContext.insert(log)
            session.exercises.append(log)
            for n in 0..<max(1, ex.sets) {
                let set = SetLog(setNumber: n + 1, weightKg: ex.startWeightKg, reps: ex.repMax > 0 ? ex.repMin : 8, isCompleted: true)
                modelContext.insert(set)
                log.sets.append(set)
            }
        }
        try? modelContext.save()
        Haptics.success()
    }
}
