import SwiftUI

struct PRTimelineCard: View {

    @Environment(AppState.self) private var appState
    var sessions: [TrainingSession]

    @State private var events: [PREvent] = []
    @State private var showAll = false

    private var useLbs: Bool { appState.profile.prefersLbs }

    private var displayEvents: [PREvent] {
        showAll ? events : Array(events.prefix(5))
    }

    // Dec 26: an empty Group never fires onAppear/task, so this card never loaded and stayed hidden.
    // A zero-height placeholder shows until the first load; then the card shows or hides as before.
    @State var didAppearOnce = false

    var body: some View {
        Group {
            if !didAppearOnce { Color.clear.frame(height: 0) } else if !events.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Image(systemName: "trophy.fill")
                            .foregroundColor(Pulse.warning)
                        Text("PR Timeline")
                            .font(.pulse(size: 15, weight: .semibold))
                        Spacer()
                        Text("\(events.count) PRs")
                            .font(.pulse(size: 13, weight: .bold))
                            .foregroundColor(Pulse.warning)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(Pulse.warning.opacity(0.12))
                            .clipShape(Capsule())
                    }

                    ForEach(Array(displayEvents.enumerated()), id: \.element.id) { index, event in
                        HStack(alignment: .top, spacing: 10) {
                            VStack(spacing: 0) {
                                Circle()
                                    .fill(event.isRecent ? Pulse.positive : Pulse.warning)
                                    .frame(width: 10, height: 10)
                                if index < displayEvents.count - 1 {
                                    Rectangle()
                                        .fill(Color.secondary.opacity(0.15))
                                        .frame(width: 1.5)
                                        .frame(maxHeight: .infinity)
                                }
                            }

                            VStack(alignment: .leading, spacing: 2) {
                                HStack {
                                    Text(event.exerciseName)
                                        .font(.pulse(size: 13, weight: .semibold))
                                        .lineLimit(1)
                                    if event.isRecent {
                                        Text("NEW")
                                            .font(.pulse(size: 13, weight: .black))
                                            .foregroundColor(Pulse.onFill)
                                            .padding(.horizontal, 4)
                                            .padding(.vertical, 1)
                                            .background(Pulse.positive)
                                            .clipShape(Capsule())
                                    }
                                    Spacer()
                                    Text(event.date.formatted(.dateTime.month(.abbreviated).day()))
                                        .font(.pulse(.caption))
                                        .foregroundColor(Pulse.textTertiary)
                                }
                                HStack(spacing: 8) {
                                    let w = useLbs ? event.weightKg * WeightUnit.lbPerKg : event.weightKg
                                    Text(String(format: "%.0f %@ × %d", w, WeightUnit.label(useLbs), event.reps))
                                        .font(.pulse(size: 13, weight: .semibold, design: .rounded))
                                        .foregroundColor(Pulse.warning)
                                    let e1rm = useLbs ? event.e1RM * WeightUnit.lbPerKg : event.e1RM
                                    Text(String(format: "e1RM %.0f", e1rm))
                                        .font(.pulse(.caption))
                                        .foregroundColor(Pulse.textTertiary)
                                }
                            }
                            .padding(.bottom, 8)
                        }
                    }

                    if events.count > 5 {
                        Button {
                            withAnimation(.easeInOut(duration: 0.2)) { showAll.toggle() }
                        } label: {
                            HStack {
                                Text(showAll ? "Show less" : "Show \(events.count - 5) more")
                                    .font(.pulse(.caption))
                                Image(systemName: showAll ? "chevron.up" : "chevron.down")
                                    .font(.pulse(.caption))
                            }
                            .foregroundColor(Pulse.warning)
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .contentShape(Rectangle())
                        }
                    }
                }
                .payaCard(padding: 14)
            }
        }
        .task { try? await Task.sleep(nanoseconds: 150_000_000); guard !Task.isCancelled else { return }; buildTimeline(); didAppearOnce = true }
    }

    private func buildTimeline() {
        let calendar = Calendar.current
        let now = Date()
        let sevenDaysAgo = calendar.date(byAdding: .day, value: -7, to: now)!
        var bestByExercise: [String: (weight: Double, reps: Int, e1rm: Double, date: Date)] = [:]

        for session in sessions.filter(\.isCompleted).sorted(by: { $0.date < $1.date }) {
            for log in session.exercises {
                for set in log.sets where set.countsAsWork && set.weightKg > 0 && !log.loadProfile.isAssisted {
                    let e1rm = set.e1RMKg
                    if let existing = bestByExercise[log.exerciseName] {
                        if e1rm > existing.e1rm {
                            bestByExercise[log.exerciseName] = (set.weightKg, set.reps, e1rm, session.date)
                        }
                    } else {
                        bestByExercise[log.exerciseName] = (set.weightKg, set.reps, e1rm, session.date)
                    }
                }
            }
        }

        events = bestByExercise.map { name, data in
            PREvent(
                exerciseName: name,
                weightKg: data.weight,
                reps: data.reps,
                e1RM: data.e1rm,
                date: data.date,
                isRecent: data.date >= sevenDaysAgo
            )
        }
        .sorted { $0.date > $1.date }
    }
}

private struct PREvent: Identifiable {
    let id = UUID()
    let exerciseName: String
    let weightKg: Double
    let reps: Int
    let e1RM: Double
    let date: Date
    let isRecent: Bool
}
