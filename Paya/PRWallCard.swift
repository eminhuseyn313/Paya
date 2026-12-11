import SwiftUI

// Personal Records: the 3 strongest lifts get a clear, large treatment on the
// Progress tab; everything else lives behind "See all" in a searchable list.
// "e1RM" is spelled out as an estimated one-rep max (Epley), explained once.
struct PRWallCard: View {

    let sessions: [TrainingSession]
    @State private var showAll = false

    private var prs: [ExercisePR] { PRCalculator.records(from: sessions) }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: "medal.fill")
                    .foregroundColor(Pulse.nutrition)
                Text("Personal Records")
                    .font(.pulse(size: 15, weight: .semibold))
                    .foregroundColor(Pulse.textPrimary)
                Spacer()
                if prs.count > 3 {
                    Button {
                        Haptics.light()
                        showAll = true
                    } label: {
                        HStack(spacing: 4) {
                            Text("See all \(prs.count)")
                                .font(.pulse(size: 13, weight: .semibold))
                            Image(systemName: "chevron.right")
                                .font(.pulse(size: 13, weight: .bold))
                        }
                        .foregroundColor(Pulse.hydrationText)
                        .frame(minHeight: 44)
                    }
                }
            }

            if prs.isEmpty {
                Text("Log weighted sets to build your PR wall")
                    .font(.pulse(.caption))
                    .foregroundColor(Pulse.textSecondary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
            } else {
                ForEach(Array(prs.prefix(3).enumerated()), id: \.element.id) { idx, pr in
                    PRRow(pr: pr, rank: idx + 1, prominent: idx == 0)
                }
                Text("Ranked by estimated one-rep max — the heaviest single you could likely lift, calculated from your best set.")
                    .font(.pulse(.caption))
                    .foregroundColor(Pulse.textTertiary)
            }
        }
        .payaCard(padding: 14)
        .sheet(isPresented: $showAll) {
            PRListSheet(prs: prs)
        }
    }
}

private struct PRListSheet: View {
    @Environment(\.dismiss) private var dismiss
    let prs: [ExercisePR]
    @State private var query = ""

    private var filtered: [ExercisePR] {
        query.isEmpty ? prs : prs.filter { $0.name.localizedCaseInsensitiveContains(query) }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(spacing: 8) {
                    ForEach(Array(filtered.enumerated()), id: \.element.id) { idx, pr in
                        PRRow(pr: pr, rank: query.isEmpty ? idx + 1 : nil, prominent: false)
                            .padding(12)
                            .background(Pulse.surfaceElevatedFallback)
                            .clipShape(RoundedRectangle(cornerRadius: 14))
                    }
                }
                .padding(16)
            }
            .background(Pulse.canvasFallback.ignoresSafeArea())
            .searchable(text: $query, prompt: "Search exercises")
            .navigationTitle("Personal Records")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}

private struct PRRow: View {
    @Environment(AppState.self) private var appState
    let pr: ExercisePR
    let rank: Int?
    let prominent: Bool

    private var isRecent: Bool {
        (Calendar.current.dateComponents([.day], from: pr.date, to: Date()).day ?? 999) <= 7
    }

    var body: some View {
        let lbs = appState.profile.prefersLbs
        let w = lbs ? pr.weight * 2.20462 : pr.weight
        let e = lbs ? pr.e1rm * 2.20462 : pr.e1rm
        let unit = lbs ? "lbs" : "kg"

        HStack(spacing: 12) {
            if let rank {
                Text("\(rank)")
                    .font(.pulse(size: 15, weight: .bold))
                    .foregroundColor(prominent ? Pulse.onFill : Pulse.textSecondary)
                    .frame(width: 30, height: 30)
                    .background(prominent ? Pulse.nutrition : Pulse.surfaceElevatedFallback)
                    .clipShape(Circle())
            }

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(pr.name)
                        .font(.pulse(size: 15, weight: .semibold))
                        .foregroundColor(Pulse.textPrimary)
                        .lineLimit(2)
                    if isRecent {
                        Text("NEW")
                            .font(.pulse(size: 13, weight: .black))
                            .foregroundColor(Pulse.onFill)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Pulse.positive)
                            .clipShape(Capsule())
                    }
                }
                Text(pr.date.formatted(.dateTime.day().month(.abbreviated).year()))
                    .font(.pulse(.caption))
                    .foregroundColor(Pulse.textSecondary)
            }

            Spacer(minLength: 8)

            VStack(alignment: .trailing, spacing: 2) {
                Text("\(String(format: "%.0f", w)) \(unit) × \(pr.reps)")
                    .font(.system(size: prominent ? 20 : 16, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundColor(Pulse.textPrimary)
                Text("≈ \(String(format: "%.0f", e)) \(unit) 1RM")
                    .font(.pulse(.caption))
                    .foregroundColor(Pulse.textSecondary)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

struct ExercisePR: Identifiable {
    let name: String
    let weight: Double
    let reps: Int
    let e1rm: Double
    let date: Date
    var id: String { name }
}

enum PRCalculator {
    /// Best set per exercise by Epley estimated 1RM, strongest first.
    static func records(from sessions: [TrainingSession]) -> [ExercisePR] {
        var best: [String: ExercisePR] = [:]
        for session in sessions {
            for log in session.exercises {
                for set in log.sets where set.isCompleted && set.weightKg > 0 && set.reps > 0 {
                    let e1rm = set.weightKg * (1 + Double(set.reps) / 30.0)
                    if let existing = best[log.exerciseName], existing.e1rm >= e1rm { continue }
                    best[log.exerciseName] = ExercisePR(name: log.exerciseName, weight: set.weightKg,
                                                        reps: set.reps, e1rm: e1rm, date: session.date)
                }
            }
        }
        return best.values.sorted { $0.e1rm > $1.e1rm }
    }
}
