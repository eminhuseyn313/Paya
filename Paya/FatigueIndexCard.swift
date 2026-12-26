import SwiftUI

struct FatigueIndexCard: View {

    var sessions: [TrainingSession]

    @State private var fatigueScore: Int = 0
    @State private var trend: FatigueTrend? = nil
    @State private var factors: [FatigueFactor] = []

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if fatigueScore > 0 {
                HStack {
                    Image(systemName: "battery.75percent")
                        .foregroundColor(fatigueColor)
                    Text("Fatigue Index")
                        .font(.pulse(size: 15, weight: .semibold))
                        .foregroundColor(Pulse.textPrimary)
                    Spacer()
                    Text(verbatim: Tr.t(fatigueLabel))
                        .font(.pulse(size: 13, weight: .bold))
                        .foregroundColor(Color.white)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(fatigueColor)
                        .clipShape(Capsule())
                }

                HStack(spacing: 16) {
                    ZStack {
                        Circle()
                            .stroke(Pulse.surfaceFallback, lineWidth: 6)
                            .frame(width: 56, height: 56)
                        Circle()
                            .trim(from: 0, to: CGFloat(fatigueScore) / 100)
                            .stroke(fatigueColor, style: StrokeStyle(lineWidth: 6, lineCap: .round))
                            .frame(width: 56, height: 56)
                            .rotationEffect(.degrees(-90))
                        VStack(spacing: 0) {
                            Text("\(fatigueScore)")
                                .font(.pulse(size: 18, weight: .bold, design: .rounded))
                                .foregroundColor(Pulse.textPrimary)
                            Text("/100")
                                .font(.pulse(.caption))
                                .foregroundColor(Pulse.textTertiary)
                        }
                    }

                    VStack(alignment: .leading, spacing: 6) {
                        ForEach(factors) { factor in
                            HStack(spacing: 6) {
                                Image(systemName: factor.icon)
                                    .font(.pulse(.caption))
                                    .foregroundColor(factor.color)
                                    .frame(width: 14)
                                Text(factor.text)
                                    .font(.pulse(.caption))
                                    .foregroundColor(Pulse.textPrimary)
                                    .lineLimit(1)
                            }
                        }
                    }
                }

                if let trend {
                    HStack(spacing: 6) {
                        Image(systemName: trend.icon)
                            .font(.pulse(size: 13, weight: .bold))
                        Text(verbatim: Tr.t(trend.message))
                            .font(.pulse(.caption))
                    }
                    .foregroundColor(trend.color)
                } else {
                    // No prior week logged → no trend to claim.
                    Text(verbatim: Tr.f("Early estimate · %@ — trend needs a prior week of sessions", thisWeekCountLabel))
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.textTertiary)
                }

                Text("Accumulated training stress from volume, frequency, and RPE over the past 7 days. Above 70 suggests a deload may help.")
                    .font(.pulse(.caption))
                    .foregroundColor(Pulse.textTertiary)
            } else {
                // Empty state — no recent sessions
                HStack {
                    Image(systemName: "battery.75percent")
                        .foregroundColor(Pulse.textTertiary)
                    Text("Fatigue Index")
                        .font(.pulse(size: 15, weight: .semibold))
                        .foregroundColor(Pulse.textPrimary)
                    Spacer()
                    Text("No data")
                        .font(.pulse(size: 13, weight: .bold))
                        .foregroundColor(Pulse.ink)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(Pulse.textTertiary)
                        .clipShape(Capsule())
                }

                HStack(spacing: 12) {
                    ZStack {
                        Circle()
                            .stroke(Pulse.surfaceFallback, lineWidth: 6)
                            .frame(width: 56, height: 56)
                        VStack(spacing: 0) {
                            Text("—")
                                .font(.pulse(size: 18, weight: .bold, design: .rounded))
                                .foregroundColor(Pulse.textTertiary)
                        }
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        Text("No sessions in the last 7 days")
                            .font(.pulse(.caption))
                            .foregroundColor(Pulse.textPrimary)
                        Text("Log a workout to see this — fatigue is estimated from your recent volume, frequency and RPE.")
                            .font(.pulse(.caption))
                            .foregroundColor(Pulse.textTertiary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
        .payaCard(padding: 14)
        .onAppear { compute() }
    }

    private var thisWeekCountLabel: String {
        let n = sessions.filter { GymWeek.isGym($0) && $0.date >= Calendar.current.date(byAdding: .day, value: -7, to: Date())! }.count
        return Tr.f(n == 1 ? "%lld session" : "%lld sessions", n)
    }

    private var fatigueColor: Color {
        if fatigueScore >= 70 { return Pulse.warning }
        if fatigueScore >= 45 { return Pulse.nutrition }
        return Pulse.positive
    }

    private var fatigueLabel: String {
        if fatigueScore >= 70 { return "High" }
        if fatigueScore >= 45 { return "Moderate" }
        return "Low"
    }

    private func compute() {
        let calendar = Calendar.current
        let sevenDaysAgo = calendar.date(byAdding: .day, value: -7, to: Date())!
        let fourteenDaysAgo = calendar.date(byAdding: .day, value: -14, to: Date())!

        let thisWeek = sessions.filter { GymWeek.isGym($0) && $0.date >= sevenDaysAgo }   // gym workouts only, walks are not fatigue
        let lastWeek = sessions.filter { GymWeek.isGym($0) && $0.date >= fourteenDaysAgo && $0.date < sevenDaysAgo }

        guard !thisWeek.isEmpty else { return }

        var score: Double = 0
        var factorList: [FatigueFactor] = []

        let sessionCount = thisWeek.count
        let frequencyScore = min(30, Double(sessionCount) * 6)
        score += frequencyScore
        if sessionCount >= 5 {
            factorList.append(FatigueFactor(icon: "calendar", text: Tr.f("%lld gym workouts in 7 days", sessionCount), color: Pulse.warning))
        } else if sessionCount >= 3 {
            factorList.append(FatigueFactor(icon: "calendar", text: Tr.f("%lld gym workouts in 7 days", sessionCount), color: Pulse.nutrition))
        }

        let totalVolume = thisWeek.reduce(0.0) { total, session in
            total + session.exercises.reduce(0.0) { t, ex in
                t + ex.sets.filter(\.isCompleted).reduce(0.0) { $0 + $1.volumeKg }
            }
        }
        let volumeScore = min(30, totalVolume / 1000)
        score += volumeScore
        if totalVolume > 10000 {
            factorList.append(FatigueFactor(icon: "scalemass.fill", text: Tr.f("%@ total volume", VolumeText.text(kg: totalVolume, useLbs: false)), color: Pulse.nutrition))
        }

        let rpes = thisWeek.compactMap(\.subjectiveRPE)
        if !rpes.isEmpty {
            let avgRPE = Double(rpes.reduce(0, +)) / Double(rpes.count)
            let rpeScore = max(0, (avgRPE - 6) * 10)
            score += rpeScore
            if avgRPE >= 8.5 {
                factorList.append(FatigueFactor(icon: "flame.fill", text: Tr.f("Avg RPE %.1f (high)", avgRPE), color: Pulse.warning))
            } else if avgRPE >= 7 {
                factorList.append(FatigueFactor(icon: "flame", text: Tr.f("Avg RPE %.1f", avgRPE), color: Pulse.nutrition))
            }
        }

        let consecutiveDays = countConsecutiveTrainingDays(sessions: thisWeek)
        if consecutiveDays >= 3 {
            score += Double(consecutiveDays) * 3
            factorList.append(FatigueFactor(icon: "arrow.right.arrow.left", text: Tr.f("%lld consecutive training days", consecutiveDays), color: Pulse.warning))
        }

        fatigueScore = min(100, Int(score))
        factors = Array(factorList.prefix(4))

        guard !lastWeek.isEmpty else { trend = nil; return }
        let lastWeekScore = computeScore(for: lastWeek)
        if fatigueScore > lastWeekScore + 15 {
            trend = .rising
        } else if fatigueScore < lastWeekScore - 15 {
            trend = .dropping
        } else {
            trend = .stable
        }
    }

    private func computeScore(for weekSessions: [TrainingSession]) -> Int {
        let count = weekSessions.count
        let vol = weekSessions.reduce(0.0) { total, session in
            total + session.exercises.reduce(0.0) { t, ex in
                t + ex.sets.filter(\.isCompleted).reduce(0.0) { $0 + $1.volumeKg }
            }
        }
        return min(100, Int(Double(count) * 6 + vol / 1000))
    }

    private func countConsecutiveTrainingDays(sessions: [TrainingSession]) -> Int {
        let calendar = Calendar.current
        let dates = Set(sessions.map { calendar.startOfDay(for: $0.date) })
        var maxStreak = 0
        var current = 0
        for dayOffset in (0..<7).reversed() {
            let day = calendar.date(byAdding: .day, value: -dayOffset, to: calendar.startOfDay(for: Date()))!
            if dates.contains(day) {
                current += 1
                maxStreak = max(maxStreak, current)
            } else {
                current = 0
            }
        }
        return maxStreak
    }
}

private struct FatigueFactor: Identifiable {
    let icon: String
    let text: String
    let color: Color
    var id: String { text }
}

private enum FatigueTrend {
    case rising, stable, dropping

    var icon: String {
        switch self {
        case .rising: return "arrow.up.right"
        case .stable: return "arrow.right"
        case .dropping: return "arrow.down.right"
        }
    }

    var message: String {
        switch self {
        case .rising: return "Fatigue rising vs last week — consider lighter sessions"
        case .stable: return "Same as last week"
        case .dropping: return "Fatigue dropping — good recovery trend"
        }
    }

    var color: Color {
        switch self {
        case .rising: return Pulse.warning
        case .stable: return Pulse.nutrition
        case .dropping: return Pulse.positive
        }
    }
}
