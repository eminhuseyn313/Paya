import SwiftUI
import SwiftData

// MARK: - Past sessions of one exercise, set by set (opens during a workout)

struct ExerciseHistorySheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    let exerciseName: String
    let useLbs: Bool

    private struct Entry: Identifiable {
        let id: UUID
        let date: Date
        let sets: [SetLog]
        let note: String
    }

    @State private var entries: [Entry]?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 10) {
                    if let entries, entries.isEmpty {
                        Text("No earlier sessions for this exercise yet.")
                            .font(.pulse(.bodySm))
                            .foregroundColor(Pulse.textSecondary)
                            .padding(.top, 40)
                    }
                    ForEach(entries ?? []) { e in
                        VStack(alignment: .leading, spacing: 6) {
                            Text(e.date, format: .dateTime.weekday(.abbreviated).day().month(.wide))
                                .font(.pulse(size: 14, weight: .bold))
                                .foregroundColor(Pulse.textPrimary)
                            SetRowsView(sets: e.sets, useLbs: useLbs)
                            if !e.note.isEmpty {
                                Text(verbatim: e.note)
                                    .font(.pulse(.caption))
                                    .foregroundColor(Pulse.textTertiary)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(14)
                        .background(Pulse.surfaceFallback)
                        .clipShape(RoundedRectangle(cornerRadius: 14))
                    }
                }
                .padding(16)
            }
            .background(Pulse.canvasFallback.ignoresSafeArea())
            .navigationTitle(exerciseName)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button(Tr.t("Close")) { dismiss() } } }
        }
        .presentationDetents([.medium, .large])
        .task { load() }
    }

    private func load() {
        let pid = ActiveProfile.id
        let d = FetchDescriptor<TrainingSession>(
            predicate: #Predicate { $0.profileId == pid && $0.isCompleted },
            sortBy: [SortDescriptor(\.date, order: .reverse)]
        )
        var out: [Entry] = []
        for s in (try? modelContext.fetch(d)) ?? [] where out.count < 10 {
            for log in s.exercises where TrainViewModel.normalizeExerciseName(log.exerciseName) == TrainViewModel.normalizeExerciseName(exerciseName) && log.sets.contains(where: \.isCompleted) {
                out.append(Entry(id: log.id, date: s.date, sets: log.sets, note: log.note))
            }
        }
        entries = out
    }
}
