import SwiftUI
import SwiftData

// MARK: - Training Volume Trend Alert
//
// Monitors weekly training volume (sets × reps × weight) and fires
// a dashboard card when:
// - Volume drops >25% vs 4-week rolling avg → detraining risk
// - Volume spikes >40% vs 4-week rolling avg → overreaching risk
//
// Research basis:
// - Schoenfeld et al. (2017), "Dose-response relationship between
//   weekly resistance training volume and increases in muscle mass"
//   — minimum effective volume ~10 sets/muscle/week.
// - Kreher & Schwartz (2012), "Overtraining Syndrome: A Practical
//   Guide" — recent vs usual workload >1.5 increases injury risk.

// MARK: - Engine

enum VolumeAlertEngine {

    enum Alert {
        case drop(currentVol: Double, avgVol: Double, pctDrop: Double)
        case spike(currentVol: Double, avgVol: Double, pctSpike: Double)
    }

    @MainActor
    static func evaluate(context: ModelContext) -> Alert? {
        let calendar = Calendar.current
        let pid = ActiveProfile.id
        let now = Date()

        // Gather last 5 weeks of sessions (current + 4 prior for avg)
        guard let fiveWeeksAgo = calendar.date(byAdding: .weekOfYear, value: -5, to: now) else { return nil }

        let desc = FetchDescriptor<TrainingSession>(
            predicate: #Predicate<TrainingSession> {
                $0.profileId == pid && $0.isCompleted && $0.date >= fiveWeeksAgo
            },
            sortBy: [SortDescriptor(\.date)]
        )
        guard let sessions = try? context.fetch(desc), sessions.count >= 3 else { return nil }

        // Dec 30 (Emin's screenshot: "100% aşağıdır (0 kq, ortalama 22109 kq)" on a Wednesday): a part of
        // this week was compared with whole past weeks, and an empty week said "-100%". Now this week so far
        // is compared with the SAME days of the 4 weeks before (Mon–Wed vs Mon–Wed), and nothing is said
        // until something is logged this week.
        let cal = GymWeek.calendar
        let thisWeek = GymWeek.start(of: now)
        let daysIn = max(1, (cal.dateComponents([.day], from: thisWeek, to: now).day ?? 0) + 1)
        guard daysIn >= 3, !DeloadEngine.isDeloadActive else { return nil }
        func volume(weekStart: Date) -> Double {
            guard let end = cal.date(byAdding: .day, value: daysIn, to: weekStart) else { return 0 }
            return sessions.filter { $0.date >= weekStart && $0.date < end }.reduce(0) { $0 + sessionVolume($1) }
        }
        let currentWeek = volume(weekStart: thisWeek)
        guard currentWeek > 0 else { return nil }
        let prior: [Double] = (1...4).compactMap { k in
            cal.date(byAdding: .day, value: -7 * k, to: thisWeek).map { volume(weekStart: $0) }
        }.filter { $0 > 0 }
        guard prior.count >= 2 else { return nil }
        let avgVolume = prior.reduce(0, +) / Double(prior.count)
        guard avgVolume > 0 else { return nil }
        let ratio = currentWeek / avgVolume

        if ratio < 0.75 {
            return .drop(currentVol: currentWeek, avgVol: avgVolume, pctDrop: (1 - ratio) * 100)
        } else if ratio > 1.4 {
            return .spike(currentVol: currentWeek, avgVol: avgVolume, pctSpike: (ratio - 1) * 100)
        }

        return nil
    }

    private static func sessionVolume(_ session: TrainingSession) -> Double {
        // Volume = total tonnage (sets × reps × weight) for weighted exercises
        // + set count for bodyweight exercises
        var total: Double = 0
        for exercise in session.exercises {
            for set in exercise.sets where set.isCompleted && !set.isWarmUp {
                let v = set.volumeKg
                if v > 0 {
                    total += v
                } else {
                    total += Double(set.totalReps) // reps-only work (no body weight known): count reps
                }
            }
        }
        return total
    }
}

// MARK: - Card

struct VolumeAlertCard: View {

    @Environment(\.modelContext) private var modelContext
    @State private var alert: VolumeAlertEngine.Alert?

    // Dec 26: an empty Group never fires onAppear/task, so this card never loaded and stayed hidden.
    // A zero-height placeholder shows until the first load; then the card shows or hides as before.
    @State var didAppearOnce = false

    var body: some View {
        Group {
            if !didAppearOnce { Color.clear.frame(height: 0) } else if let alert = alert {
                alertView(alert)
            }
        }
        .task {
            defer { didAppearOnce = true }
            try? await Task.sleep(nanoseconds: 150_000_000)
            alert = VolumeAlertEngine.evaluate(context: modelContext)
        }
    }

    @ViewBuilder
    private func alertView(_ alert: VolumeAlertEngine.Alert) -> some View {
        switch alert {
        case .drop(let current, let avg, let pct):
            volumeCard(
                icon: "arrow.down.right.circle.fill",
                colorHex: "F59E0B",
                title: Tr.t("Volume is dropping"),
                message: Tr.f("This week's volume is %.0f%% below your 4-week average (%.0f kg vs %.0f kg). A temporary dip is fine — deloads help — but sustained drops can slow progress.", pct, current, avg),
                source: Tr.t("Schoenfeld et al. (2017) — minimum effective dose")
            )
        case .spike(let current, let avg, let pct):
            volumeCard(
                icon: "arrow.up.right.circle.fill",
                colorHex: "FFB547",
                title: Tr.t("Big volume jump"),
                message: Tr.f("This week's volume is %.0f%% above your 4-week average (%.0f kg vs %.0f kg). Big jumps are linked to more injuries. Consider spreading the increase over 2-3 weeks.", pct, current, avg),
                source: Tr.t("Kreher & Schwartz (2012) — recent vs usual workload")
            )
        }
    }

    private func volumeCard(icon: String, colorHex: String, title: String, message: String, source: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                ZStack {
                    Circle()
                        .fill(Color(hex: colorHex).opacity(0.15))
                        .frame(width: 28, height: 28)
                    Image(systemName: icon)
                        .font(.pulse(.caption))
                        .foregroundColor(Color(hex: colorHex))
                }
                Text(title)
                    .font(.pulse(.caption))
                Spacer()
                Text("VOLUME")
                    .font(.pulse(.micro))
                    .foregroundColor(Color(hex: colorHex))
            }

            Text(message)
                .font(.pulse(.caption))
                .fixedSize(horizontal: false, vertical: true)
                .lineSpacing(1.5)

            HStack(spacing: 3) {
                Image(systemName: "lightbulb.fill")
                    .font(.pulse(.caption))
                Text(source)
                    .font(.pulse(.caption))
            }
            .foregroundColor(.secondary)
        }
        .payaCard(padding: 14)
    }
}
