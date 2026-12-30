import SwiftUI
import SwiftData

/// Shows the existing post-workout fuel card on the Nutrition tab, but only when a gym session
/// was completed today. Keeps training and food connected in one place.
struct TodayPostWorkoutFuel: View {
    @Environment(\.modelContext) private var modelContext
    @State private var session: TrainingSession?
    /// Dec 30 (4B): "Qeyd et" logs the suggested meal on today's log.
    var vm: NutritionViewModel? = nil

    // Dec 26: an empty Group never fires onAppear/task, so this card never loaded and stayed hidden.
    // A zero-height placeholder shows until the first load; then the card shows or hides as before.
    @State var didAppearOnce = false

    var body: some View {
        Group {
            if !didAppearOnce { Color.clear.frame(height: 0) } else if let session { PostWorkoutNutritionCard(session: session, vm: vm) }
        }
        .task { load(); didAppearOnce = true }
    }

    private func load() {
        let pid = ActiveProfile.id
        let start = Calendar.current.startOfDay(for: .now)
        let all = (try? modelContext.fetch(FetchDescriptor<TrainingSession>(
            predicate: #Predicate<TrainingSession> { $0.profileId == pid && $0.isCompleted == true && $0.date >= start },
            sortBy: [SortDescriptor(\.date, order: .reverse)]))) ?? []
        session = all.first { GymWeek.isGym($0) }
    }
}
