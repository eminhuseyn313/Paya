import SwiftUI
import SwiftData

/// Shows the existing post-workout fuel card on the Nutrition tab, but only when a gym session
/// was completed today. Keeps training and food connected in one place.
struct TodayPostWorkoutFuel: View {
    @Environment(\.modelContext) private var modelContext
    @State private var session: TrainingSession?

    var body: some View {
        Group {
            if let session { PostWorkoutNutritionCard(session: session) }
        }
        .task { load() }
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
