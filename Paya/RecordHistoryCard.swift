import SwiftUI
import Charts

/// İrəliləyiş C3: record history per lift. Pick a lift, see the current record, the gain, a line over time
/// and the last 4 records with their dates. Typos are kept out by SetOutlierGuard.
struct RecordHistoryCard: View {
    let sessions: [TrainingSession]
    @Environment(AppState.self) private var appState
    @State private var lift: String?

    struct Record: Identifiable {
        let id = UUID()
        let date: Date
        let weightKg: Double
        let reps: Int
        let e1rm: Double
    }

    /// Every record for one lift, oldest first: a set is a record when its estimated max beats all earlier ones.
    private func records(for name: String) -> [Record] {
        var best = 0.0
        var out: [Record] = []
        for s in sessions.sorted(by: { $0.date < $1.date }) {
            var top: (SetLog, Double)?
            for ex in s.exercises where ex.exerciseName == name {
                for set in ex.sets where set.isCompleted && !set.isWarmUp && set.weightKg > 0 && (1...12).contains(set.reps) {
                    if SetOutlierGuard.implausible(weightKg: set.weightKg, exerciseName: name) { continue }
                    let e = LoadMath.e1RM(weight: set.weightKg, reps: set.reps)
                    if top == nil || e > top!.1 { top = (set, e) }
                }
            }
            if let (set, e) = top, e > best + 0.01 {
                best = e
                out.append(Record(date: s.date, weightKg: set.weightKg, reps: set.reps, e1rm: e))
            }
        }
        return out
    }

    /// Lifts with at least two records, most-trained first (max 6 chips).
    private var lifts: [String] {
        var counts: [String: Int] = [:]
        for s in sessions { for ex in s.exercises { counts[ex.exerciseName, default: 0] += 1 } }
        return counts.sorted { $0.value > $1.value }.map(\.key)
            .filter { records(for: $0).count >= 2 }
            .prefix(6).map { $0 }
    }

    private func num(_ kg: Double) -> String {
        let v = appState.profile.prefersLbs ? kg * 2.20462 : kg
        return (v - v.rounded()).magnitude < 0.05 ? "\(Int(v.rounded()))" : String(format: "%.1f", v)
    }
    private var unit: String { appState.profile.prefersLbs ? "lb" : Tr.t("kg") }
    private func kg(_ v: Double) -> String { num(v) + " " + unit }
    private func setText(_ r: Record) -> String { "\(num(r.weightKg)) \(unit) × \(r.reps)" }

    var body: some View {
        let list = lifts
        if list.isEmpty {
            EmptyView()
        } else {
            let name = lift.flatMap { list.contains($0) ? $0 : nil } ?? list[0]
            let recs = records(for: name)
            VStack(alignment: .leading, spacing: 12) {
                PulseCapsLabel(title: Tr.t("Record history"), icon: "trophy.fill", tint: Pulse.energy)

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(list, id: \.self) { n in
                            Button { lift = n } label: {
                                Text(verbatim: Tr.exercise(n)).font(.pulse(size: 14, weight: .semibold))
                                    .foregroundColor(n == name ? Pulse.onInk : Pulse.textPrimary)
                                    .padding(.horizontal, 14).frame(minHeight: 44)
                                    .background(Capsule().fill(n == name ? Pulse.ink : Pulse.surfaceFallback))
                            }.buttonStyle(.plain)
                        }
                    }
                }

                if let last = recs.last {
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Text(verbatim: setText(last))
                            .font(.pulse(size: 30, weight: .heavy, design: .rounded)).foregroundColor(Pulse.textPrimary)
                        if recs.count >= 2 {
                            let gain = last.e1rm - recs[0].e1rm
                            if gain > 0.4 {
                                Text(verbatim: "+" + kg(gain)).font(.pulse(size: 15, weight: .bold)).foregroundColor(Pulse.positive)
                            }
                        }
                    }
                }

                Chart(recs) { r in
                    LineMark(x: .value("Date", r.date), y: .value("Max", r.e1rm)).foregroundStyle(Pulse.energy)
                    PointMark(x: .value("Date", r.date), y: .value("Max", r.e1rm)).foregroundStyle(Pulse.energy)
                }
                .chartYAxis(.hidden)
                .frame(height: 110)

                VStack(spacing: 0) {
                    ForEach(Array(recs.suffix(4).reversed())) { r in
                        HStack {
                            Text(verbatim: r.date.formatted(.dateTime.day().month(.abbreviated)))
                                .font(.pulse(size: 14)).foregroundColor(Pulse.textSecondary)
                            Spacer()
                            Text(verbatim: setText(r))
                                .font(.pulse(size: 15, weight: .bold, design: .rounded)).foregroundColor(Pulse.textPrimary)
                        }
                        .frame(minHeight: 44)
                        Divider().overlay(Pulse.ink.opacity(0.06))
                    }
                }
            }
            .pulseSurface(radius: 22, padding: 16)
        }
    }
}
