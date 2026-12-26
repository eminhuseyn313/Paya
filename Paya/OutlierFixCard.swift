import SwiftUI
import SwiftData

/// Shows saved sets whose weight looks impossible (e.g. 353 kg on a cable move) and lets
/// the user fix or delete them. Renders nothing when everything looks normal.
struct OutlierFixCard: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(AppState.self) private var appState

    private struct Item: Identifiable {
        let id: UUID
        let set: SetLog
        let exercise: String
        let weight: Double
        let suggestion: Double?
    }
    @State private var items: [Item] = []

    private func scan() {
        guard let logs = try? modelContext.fetch(FetchDescriptor<ExerciseLog>()) else { items = []; return }
        var bestByName: [String: [Double]] = [:]
        for l in logs {
            for s in l.sets where s.isCompleted && !s.isWarmUp && s.weightKg > 0 {
                bestByName[l.exerciseName.lowercased(), default: []].append(s.weightKg)
            }
        }
        var found: [Item] = []
        for l in logs {
            let all = bestByName[l.exerciseName.lowercased()] ?? []
            for s in l.sets where s.isCompleted && !s.isWarmUp {
                // Heaviest OTHER value logged for this exercise name.
                let others = all.filter { $0 != s.weightKg }
                if let f = SetOutlierGuard.check(weightKg: s.weightKg, exerciseName: l.exerciseName, previousBestKg: others.max()) {
                    found.append(Item(id: s.id, set: s, exercise: l.exerciseName, weight: s.weightKg, suggestion: f.suggestionKg))
                }
            }
        }
        items = found
    }

    // Dec 26: an empty Group never fires onAppear/task, so this card never loaded and stayed hidden.
    // A zero-height placeholder shows until the first load; then the card shows or hides as before.
    @State var didAppearOnce = false

    var body: some View {
        Group {
            if !didAppearOnce { Color.clear.frame(height: 0) } else if !items.isEmpty {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 8) {
                        Image(systemName: "exclamationmark.triangle.fill").foregroundColor(Pulse.warning)
                        Text(verbatim: Tr.t("A weight looks wrong"))
                            .font(.pulse(size: 17, weight: .bold))
                            .foregroundColor(Pulse.textPrimary)
                    }
                    Text(verbatim: Tr.t("Fix it so records and trends stay correct."))
                        .font(.pulse(size: 13)).foregroundColor(Pulse.textSecondary)
                    ForEach(items.prefix(3)) { it in
                        VStack(alignment: .leading, spacing: 8) {
                            Text(verbatim: "\(Tr.exercise(it.exercise)) · \(String(format: "%.1f", it.weight)) kg")
                                .font(.pulse(size: 15, weight: .semibold)).foregroundColor(Pulse.textPrimary)
                            HStack(spacing: 10) {
                                if let fix = it.suggestion {
                                    Button {
                                        it.set.weightKg = fix
                                        try? modelContext.save()
                                        appState.dataRefreshTrigger = UUID()
                                        scan()
                                    } label: {
                                        Text(verbatim: Tr.f("Make it %@ kg", String(format: "%.1f", fix)))
                                            .font(.pulse(size: 15, weight: .semibold))
                                            .foregroundColor(Pulse.onFill)
                                            .frame(maxWidth: .infinity, minHeight: 44)
                                            .background(Pulse.warning)
                                            .clipShape(RoundedRectangle(cornerRadius: 12))
                                    }
                                }
                                Button {
                                    modelContext.delete(it.set)
                                    try? modelContext.save()
                                    appState.dataRefreshTrigger = UUID()
                                    scan()
                                } label: {
                                    Text(verbatim: Tr.t("Delete set"))
                                        .font(.pulse(size: 15, weight: .semibold))
                                        .foregroundColor(Pulse.textPrimary)
                                        .frame(maxWidth: .infinity, minHeight: 44)
                                        .background(Pulse.surfaceFallback)
                                        .clipShape(RoundedRectangle(cornerRadius: 12))
                                }
                            }
                        }
                    }
                }
                .pulseSurface(padding: 16)
            }
        }
        .task { scan(); didAppearOnce = true }
    }
}
