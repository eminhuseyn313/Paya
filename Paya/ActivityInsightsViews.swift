import SwiftUI
import Charts

// MARK: - Insights tab
//
// Two cards: what this activity means for the user's chosen goal, and
// personal bests and trends for this activity type. Both are wrapped in the
// app's existing `.requiresPro()` blur so the owner can decide whether they
// stay premium (see report); the map, stats and splits are never gated.

struct ActivityInsightsTab: View {
    let detail: ActivityDetail
    let summaries: [ActivitySummary]
    let sessions: [TrainingSession]
    let goal: TrainingGoal

    var body: some View {
        let maxHR = Double(LiveHRManager.shared.maxHR)
        VStack(spacing: 14) {
            GoalInsightCard(insight: ActivityInsightsEngine.goalInsight(goal: goal, current: detail, sessions: sessions, maxHR: maxHR))
                .requiresPro()
            ActivityRecordsCard(detail: detail, summaries: summaries, sessions: sessions)
                .requiresPro()
        }
    }
}

struct GoalInsightCard: View {
    let insight: GoalInsight

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: insight.goal.icon).foregroundColor(insight.goal.color)
                Text("What this means for your goal")
                    .font(.pulse(size: 14, weight: .semibold)).foregroundColor(Pulse.textPrimary)
                Spacer()
            }
            HStack(spacing: 6) {
                Text(insight.goal.displayName)
                    .font(.pulse(size: 10, weight: .bold)).foregroundColor(insight.goal.color)
                    .padding(.horizontal, 8).padding(.vertical, 3)
                    .background(insight.goal.color.opacity(0.14)).clipShape(Capsule())
                Text(insight.headline)
                    .font(.pulse(size: 15, weight: .bold)).foregroundColor(Pulse.textPrimary)
            }

            if let minutes = insight.weekMinutes, let target = insight.weekTarget {
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text("Last 7 days of cardio").font(.pulse(size: 11)).foregroundColor(Pulse.textTertiary)
                        Spacer()
                        Text("\(minutes) / \(target) min").font(.pulse(size: 11, weight: .semibold)).foregroundColor(Pulse.textSecondary).monospacedDigit()
                    }
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule().fill(Color.white.opacity(0.08))
                            Capsule().fill(minutes >= target ? Pulse.positive : insight.goal.color)
                                .frame(width: geo.size.width * min(1, Double(minutes) / Double(max(1, target))))
                        }
                    }
                    .frame(height: 6)
                    Text("Moderate-equivalent minutes (WHO: hard minutes count double)")
                        .font(.pulse(size: 9)).foregroundColor(Pulse.textTertiary)
                }
            }

            VStack(alignment: .leading, spacing: 10) {
                ForEach(insight.recommendations) { r in
                    HStack(alignment: .top, spacing: 10) {
                        Image(systemName: r.icon)
                            .font(.pulse(size: 13, weight: .semibold))
                            .foregroundColor(r.tone == .caution ? Pulse.warning : (r.tone == .good ? Pulse.positive : Pulse.textSecondary))
                            .frame(width: 20)
                        Text(r.text)
                            .font(.pulse(size: 13)).foregroundColor(Pulse.textPrimary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }

            Text("Sources: \(insight.sources) General wellness guidance based on associations in research, not medical advice.")
                .font(.pulse(size: 9)).foregroundColor(Pulse.textTertiary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .payaCard(padding: 16)
    }
}

struct ActivityRecordsCard: View {
    let detail: ActivityDetail
    let summaries: [ActivitySummary]
    let sessions: [TrainingSession]

    var body: some View {
        let kind = detail.kind
        let bars = ActivityInsightsEngine.weeklyDistance(kind: kind, summaries: summaries)
        let hasBars = bars.contains { $0.distanceMeters > 0 }
        let records = ActivityInsightsEngine.records(kind: kind, current: detail, summaries: summaries)
        let streak = ActivityInsightsEngine.activeDayStreak(sessions: sessions)

        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Your \(kind.plural)").font(.pulse(size: 14, weight: .semibold)).foregroundColor(Pulse.textPrimary)
                Spacer()
                if streak >= 2 {
                    Label("\(streak)-day streak", systemImage: "flame.fill")
                        .font(.pulse(size: 11, weight: .bold)).foregroundColor(Pulse.energy)
                }
            }

            if hasBars {
                Text("Weekly distance, last 8 weeks").font(.pulse(size: 11)).foregroundColor(Pulse.textTertiary)
                Chart(bars) { b in
                    BarMark(x: .value("Week", b.weekStart, unit: .weekOfYear),
                            y: .value("Distance", b.distanceMeters / ActivityUnits.unitLength))
                        .foregroundStyle(kind.color.gradient)
                        .cornerRadius(3)
                }
                .chartXAxis {
                    AxisMarks(values: .stride(by: .weekOfYear, count: 2)) { _ in
                        AxisValueLabel(format: .dateTime.day().month(.abbreviated))
                    }
                }
                .frame(height: 110)
            }

            if records.isEmpty {
                Text("Personal bests appear once Paya has read a few of your \(kind.plural) with a route. Past activities from the last 4 months are added automatically.")
                    .font(.pulse(size: 12)).foregroundColor(Pulse.textTertiary)
            } else {
                VStack(spacing: 8) {
                    ForEach(records) { r in
                        HStack {
                            Text(r.label).font(.pulse(size: 13)).foregroundColor(Pulse.textSecondary)
                            Spacer()
                            if r.isCurrent {
                                Text("THIS ONE")
                                    .font(.pulse(size: 9, weight: .black)).foregroundColor(.black)
                                    .padding(.horizontal, 6).padding(.vertical, 2)
                                    .background(Capsule().fill(Pulse.nutrition))
                            }
                            Text(r.value).font(.pulse(size: 14, weight: .bold, design: .rounded)).monospacedDigit().foregroundColor(Pulse.textPrimary)
                        }
                    }
                }
                Text("Best efforts are the fastest stretch of the route, found by sliding a window along your GPS track. Only activities Paya has read are compared.")
                    .font(.pulse(size: 9)).foregroundColor(Pulse.textTertiary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .payaCard(padding: 16)
    }
}

// MARK: - Share card (rendered with ImageRenderer, plain values only)

struct ActivityShareCard: View {
    let title: String
    let dateText: String
    let kind: ActivityKind
    let distance: String
    let distanceUnit: String
    let stats: [(String, String)]
    let map: UIImage?

    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(red: 0.03, green: 0.04, blue: 0.08), Color(red: 0.05, green: 0.07, blue: 0.14)],
                           startPoint: .top, endPoint: .bottom)
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text("PAYA").font(.system(size: 15, weight: .heavy, design: .rounded)).tracking(4).foregroundColor(.white)
                    Spacer()
                    Image(systemName: kind.icon).foregroundColor(kind.color)
                }
                if let map {
                    Image(uiImage: map).resizable().scaledToFill()
                        .frame(width: 320, height: 300).clipShape(RoundedRectangle(cornerRadius: 18))
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.system(size: 20, weight: .bold)).foregroundColor(.white)
                    Text(dateText).font(.system(size: 12)).foregroundColor(.white.opacity(0.55))
                }
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(distance).font(.system(size: 54, weight: .heavy, design: .rounded)).foregroundColor(.white)
                    Text(distanceUnit).font(.system(size: 18, weight: .semibold)).foregroundColor(.white.opacity(0.6))
                }
                HStack(spacing: 20) {
                    ForEach(Array(stats.enumerated()), id: \.offset) { _, s in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(s.1).font(.system(size: 18, weight: .bold, design: .rounded)).foregroundColor(.white)
                            Text(s.0).font(.system(size: 11)).foregroundColor(.white.opacity(0.55))
                        }
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(20)
        }
        .frame(width: 360, height: 640)
    }
}
