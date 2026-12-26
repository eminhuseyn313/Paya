import SwiftUI

// MARK: - Sleep Debt Tracker
//
// Calculates accumulated sleep debt over the past 14 days relative
// to the National Sleep Foundation's 7-9h recommendation (Hirshkowitz
// et al. 2015, "National Sleep Foundation's sleep time duration
// recommendations"). Sleep debt is not a simple sum — it follows a
// decay model where older debt contributes less (Van Dongen et al.
// 2003, "The cumulative cost of additional wakefulness").
//
// Why this matters for training: sleep also affects how well you recover.

struct SleepDebtCard: View {

    @State private var sleepDebt: Double = 0
    @State private var recentSleep: [(day: String, hours: Double)] = []
    @State private var loaded = false

    private let targetHours: Double = 8.0  // midpoint of 7-9h recommendation

    // Dec 26: an empty Group never fires onAppear/task, so this card never loaded and stayed hidden.
    // A zero-height placeholder shows until the first load; then the card shows or hides as before.
    @State var didAppearOnce = false

    var body: some View {
        Group {
            if !didAppearOnce { Color.clear.frame(height: 0) } else if loaded {
                if recentSleep.count >= 3 {
                    cardView
                } else {
                    emptyView
                }
            }
        }
        .task { try? await Task.sleep(nanoseconds: 150_000_000); guard !Task.isCancelled else { return }; compute(); didAppearOnce = true }
    }

    /// Not enough nights with real sleep data — say so instead of showing a debt number.
    private var emptyView: some View {
        HStack(spacing: 8) {
            Image(systemName: "moon.zzz.fill")
                .font(.pulse(.caption))
                .foregroundColor(Pulse.textTertiary)
            VStack(alignment: .leading, spacing: 2) {
                Text("SLEEP BALANCE · —")
                    .font(.pulse(.caption))
                    .foregroundColor(Pulse.textTertiary)
                Text("Needs 3 nights of sleep data. Wear your Apple Watch to bed.")
                    .font(.pulse(.caption))
                    .foregroundColor(Pulse.textTertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .payaCard(padding: 14)
    }

    private var cardView: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                ZStack {
                    Circle()
                        .fill(debtColor.opacity(0.15))
                        .frame(width: 28, height: 28)
                    Image(systemName: "moon.zzz.fill")
                        .font(.pulse(.caption))
                        .foregroundColor(debtColor)
                }
                VStack(alignment: .leading, spacing: 1) {
                    Text("SLEEP BALANCE")
                        .font(.pulse(.caption))
                        .foregroundColor(debtTextColor)
                    Text(debtLabel)
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.textPrimary)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 0) {
                    Text(DurationText.hm(abs(sleepDebt)))
                        .font(.pulse(size: 20, weight: .bold, design: .rounded))
                        .foregroundColor(Pulse.textPrimary)
                    Text(sleepDebt <= 0 ? Tr.t("ahead") : Tr.t("to catch up"))
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.textTertiary)
                }
            }

            // Mini sparkline of last 7 days
            HStack(alignment: .bottom, spacing: 3) {
                ForEach(recentSleep.suffix(7), id: \.day) { entry in
                    VStack(spacing: 2) {
                        RoundedRectangle(cornerRadius: 2)
                            .fill(barColor(for: entry.hours))
                            .frame(width: 18, height: max(4, CGFloat(entry.hours / 12.0) * 40))

                        Text(entry.day)
                            .font(.pulse(.caption))
                            .foregroundColor(Pulse.textTertiary)
                    }
                }
                Spacer()
            }

            // Target line label
            HStack(spacing: 4) {
                Rectangle()
                    .fill(Pulse.positive.opacity(0.4))
                    .frame(width: 12, height: 1)
                Text("8h goal")
                    .font(.pulse(.caption))
                    .foregroundColor(Pulse.textTertiary)
            }

            if recentSleep.count < 7 {
                Text("Early estimate · \(recentSleep.count) nights of data")
                    .font(.pulse(.caption))
                    .foregroundColor(Pulse.textSecondary)
            }

            Text(recommendation)
                .font(.pulse(.caption))
                .foregroundColor(Pulse.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
                .lineSpacing(2)
        }
        .payaCard(padding: 14)
    }

    // MARK: - Compute

    private func compute() {
        let store = BiometricStore.shared
        let history = store.history.suffix(14)

        guard !history.isEmpty else {
            loaded = true
            return
        }

        _ = Calendar.current
        let formatter = DateFormatter()
        formatter.dateFormat = "EEE"

        var debt: Double = 0
        var entries: [(day: String, hours: Double)] = []

        // Only nights with a real reading count. A nil night used to be coerced
        // to 0h (= 8h of phantom debt), and < 3h is almost always a partial
        // night (watch off), not real sleep.
        let nights = history.filter { ($0.sleepHours ?? 0) >= 3 }
        for (index, summary) in nights.enumerated() {
            let hours = summary.sleepHours ?? 0
            let deficit = targetHours - hours

            // Decay: older nights contribute less (half-life ~5 days)
            let daysAgo = Double(nights.count - 1 - index)
            let weight = pow(0.87, daysAgo) // ~50% decay at 5 days

            debt += deficit * weight

            let dayLabel = formatter.string(from: summary.date)
            entries.append((day: dayLabel, hours: hours))
        }

        sleepDebt = max(-5, debt)  // cap surplus to avoid noise
        recentSleep = entries
        loaded = true
    }

    // MARK: - Presentation

    /// Calm colours only: green when rested, amber for a little behind, blue when well behind. Never red.
    private var debtColor: Color {
        if sleepDebt <= 0 { return Pulse.positive }
        if sleepDebt < 3 { return Pulse.nutrition }
        return Pulse.hydration
    }

    private var debtTextColor: Color { Pulse.text(on: debtColor) }

    private var debtLabel: String {
        if sleepDebt <= 0 { return Tr.t("Well rested") }
        if sleepDebt < 3 { return Tr.t("A little behind") }
        if sleepDebt < 5 { return Tr.t("Behind. Sleep helps most") }
        return Tr.t("Well behind. Rest is part of training")
    }

    private var recommendation: String {
        if sleepDebt <= 0 {
            return Tr.t("You are at or above your sleep target. Steady sleep helps you adapt to training.")
        }
        if sleepDebt < 3 {
            return Tr.t("An extra 30 minutes tonight can close this gap. Try skipping caffeine after 2pm.")
        }
        if sleepDebt < 5 {
            return Tr.t("Consider a lighter session and an earlier night until you catch up.")
        }
        return Tr.t("Consider a lighter week and aim for 9 hours a night for the next 3 days.")
    }

    private func barColor(for hours: Double) -> Color {
        if hours >= 7 { return Pulse.positive }
        if hours >= 6 { return Pulse.nutrition }
        return Pulse.hydration
    }
}
