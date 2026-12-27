import SwiftUI

/// Backlog W2 B (Emin, 24 Dec): "Yol zolağı" — one bar from your first weight to your goal weight,
/// how far you've come (always said as progress, never as a minus number), and when you reach it
/// at today's pace (same trend as the calorie engine, via ProjectionEngine).
/// Hidden until there are 2 weigh-ins and a goal that differs from today's weight.
struct GoalPathCard: View {
    @Environment(AppState.self) private var appState
    let logs: [BodyWeightLog]          // oldest first
    var onTap: () -> Void = {}

    private var goal: Double { appState.profile.bodyWeightGoalKg }

    var body: some View {
        if let start = logs.first?.weightKg, let now = logs.last?.weightKg, logs.count >= 2,
           abs(start - goal) >= 0.5 {
            let total = abs(start - goal)
            let towardGoal = (start > goal) ? (start - now) : (now - start)
            let done = min(1, max(0, towardGoal / total))
            let unit = NCopy.t("kg", "kq")
            Button(action: onTap) {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text(verbatim: "\(fmt(start)) \(unit)")
                            .font(.pulse(size: 17, weight: .bold, design: .rounded)).foregroundColor(Pulse.textPrimary)
                        Spacer()
                        Text(verbatim: "\(fmt(goal)) \(unit)")
                            .font(.pulse(size: 17, weight: .bold, design: .rounded)).foregroundColor(Pulse.positive)
                    }
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule().fill(Pulse.track)
                            Capsule().fill(Pulse.positive).frame(width: max(12, geo.size.width * done))
                        }
                    }
                    .frame(height: 12)
                    HStack {
                        Text(verbatim: towardGoal > 0.05
                             ? NCopy.f("%@ kg done", "%@ kq getdi", fmt(towardGoal))
                             : NCopy.t("Your path starts here", "Yol buradan başlayır"))
                            .font(.pulse(size: 13, weight: .semibold)).foregroundColor(Pulse.textSecondary)
                        Spacer()
                        if let eta = etaText(now: now) {
                            Text(verbatim: eta).font(.pulse(size: 15, weight: .bold, design: .rounded))
                                .foregroundColor(Pulse.textPrimary)
                        }
                    }
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 22).fill(Pulse.surfaceFallback))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(verbatim: NCopy.t("Path to goal weight", "Hədəf çəkiyə yol")))
        }
    }

    /// "~12 mart" when the trend moves toward the goal and gets there within two years; else nil.
    private func etaText(now: Double) -> String? {
        if abs(now - goal) < 0.3 { return NCopy.t("Goal reached", "Hədəfdəsən") }
        guard let p = ProjectionEngine.weightProjection(logs: logs), abs(p.weeklyRateKg) >= 0.05 else { return nil }
        let needed = goal - now
        guard needed.sign == p.weeklyRateKg.sign else { return nil }
        let weeks = needed / p.weeklyRateKg
        guard weeks > 0, weeks < 104,
              let date = Calendar.current.date(byAdding: .day, value: Int((weeks * 7).rounded()), to: Date()) else { return nil }
        let f = DateFormatter()
        f.locale = Locale(identifier: NCopy.t("en_US", "az_AZ"))
        f.setLocalizedDateFormatFromTemplate("dMMMM")
        return "~" + f.string(from: date)
    }

    private func fmt(_ v: Double) -> String {
        let s = num1(v)
        let t = (s.hasSuffix(".0") || s.hasSuffix(",0")) ? String(s.dropLast(2)) : s
        return NCopy.t(t, t.replacingOccurrences(of: ".", with: ","))
    }
}
