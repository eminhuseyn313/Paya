import SwiftUI
import SwiftData

/// "Workout cost": per workout type, what usually happens to your next-morning
/// recovery versus your own average. Positive framing, never red.
/// There is no saved per-day recovery score in the app, so each day gets a
/// recovery estimate from the HRV and resting heart rate history in
/// BiometricStore (each compared with your own normal).
struct ActivityCostCard: View {
    @Environment(\.modelContext) private var modelContext
    @State private var costs: [ActivityCostEngine.Cost] = []
    @State private var loaded = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "bolt.heart")
                    .foregroundColor(Pulse.recovery)
                Text(Tr.t("Workout cost"))
                    .font(.pulse(size: 15, weight: .semibold))
                    .foregroundColor(Pulse.textPrimary)
                Spacer(minLength: 0)
            }
            if loaded && costs.isEmpty {
                Text(Tr.t("Needs a few more weeks of workouts and recovery data"))
                    .font(.pulse(.bodySm))
                    .foregroundColor(Pulse.textSecondary)
                    .frame(minHeight: 44, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                ForEach(costs) { c in row(c) }
            }
            Text(Tr.t("Estimate, not medical."))
                .font(.pulse(.caption))
                .foregroundColor(Pulse.textTertiary)
        }
        .pulseCard(tint: Pulse.recovery)
        .onAppear(perform: load)
    }

    private func row(_ c: ActivityCostEngine.Cost) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(sentence(c))
                .font(.pulse(.bodySm))
                .foregroundColor(Pulse.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
            if let b = bounceText(c) {
                Text(b)
                    .font(.pulse(.caption))
                    .foregroundColor(Pulse.textSecondary)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private func sentence(_ c: ActivityCostEngine.Cost) -> String {
        let pts = Int(abs(c.averageDelta).rounded())
        switch c.direction {
        case .lower:
            return Tr.f("%@: next morning usually a bit lower (about %lld points)", c.type, pts)
        case .higher:
            return Tr.f("%@: next morning usually a bit higher (about %lld points)", c.type, pts)
        case .same:
            return Tr.f("%@: next morning usually about the same", c.type)
        }
    }

    private func bounceText(_ c: ActivityCostEngine.Cost) -> String? {
        guard c.direction == .lower, let d = c.daysToBounceBack else { return nil }
        switch d {
        case 0: return Tr.t("Back to your usual by the next morning.")
        case 1: return Tr.t("Usually back to your usual in 1 more day.")
        default: return Tr.f("Usually back to your usual in %lld more days.", d)
        }
    }

    // MARK: - Data

    private func load() {
        let cal = Calendar.current
        let pid = ActiveProfile.id
        guard let start = cal.date(byAdding: .day, value: -120, to: Date()) else { return }
        let desc = FetchDescriptor<TrainingSession>(
            predicate: #Predicate<TrainingSession> {
                $0.profileId == pid && $0.isCompleted && $0.date >= start
            }
        )
        let sessions = (try? modelContext.fetch(desc)) ?? []
        let cfgDesc = FetchDescriptor<TrainingDayConfig>(
            predicate: #Predicate<TrainingDayConfig> { $0.profileId == pid }
        )
        var names: [String: String] = [:]
        for c in (try? modelContext.fetch(cfgDesc)) ?? [] { names[c.code] = c.name }

        let workouts: [ActivityCostEngine.Workout] = sessions.compactMap { s in
            guard let label = label(for: s, names: names) else { return nil }
            let volume = s.exercises.reduce(0.0) { t, ex in
                t + ex.sets.filter(\.isCompleted).reduce(0.0) { $0 + $1.weightKg * Double($1.reps) }
            }
            return .init(date: s.date, type: label, load: max(volume, Double(s.durationMinutes), 1))
        }
        costs = ActivityCostEngine.evaluate(workouts: workouts, recovery: recoveryProxy())
        loaded = true
    }

    private func label(for s: TrainingSession, names: [String: String]) -> String? {
        if s.sourceRaw == "appleFitness" {
            let kind = ActivityKind(sessionLabel: s.sessionType)
            return kind.title
        }
        if let n = names[s.sessionType], !n.isEmpty { return n }
        if SessionType(rawValue: s.sessionType) != nil { return Tr.t("Strength") }
        let n = s.sessionType.trimmingCharacters(in: .whitespaces)
        return n.isEmpty ? nil : n
    }

    /// Daily recovery estimate (0-100): HRV and resting HR, each scored against
    /// the user's own average (same shape as ReadinessEngine: normal = 72).
    private func recoveryProxy() -> [ActivityCostEngine.DayValue] {
        let hist = BiometricStore.shared.history
        func stats(_ v: [Double]) -> (mean: Double, sd: Double)? {
            guard v.count >= 7 else { return nil }
            let m = v.reduce(0, +) / Double(v.count)
            let sd = (v.reduce(0) { $0 + ($1 - m) * ($1 - m) } / Double(v.count - 1)).squareRoot()
            return sd > 0 ? (m, sd) : nil
        }
        let hrv = stats(hist.compactMap(\.hrv))
        let rhr = stats(hist.compactMap(\.restingHR))
        return hist.compactMap { day in
            var parts: [Double] = []
            if let h = day.hrv, let st = hrv { parts.append(72 + 16 * ((h - st.mean) / st.sd)) }
            if let r = day.restingHR, let st = rhr { parts.append(72 - 16 * ((r - st.mean) / st.sd)) }
            guard !parts.isEmpty else { return nil }
            let v = min(100, max(0, parts.reduce(0, +) / Double(parts.count)))
            return .init(date: day.date, value: v)
        }
    }
}
