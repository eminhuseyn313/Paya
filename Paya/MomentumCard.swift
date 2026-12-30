import SwiftUI
import SwiftData

// MARK: - Momentum Card
//
// Dashboard card showing habit streak progress. Unlike Duolingo
// streaks that punish with resets, Paya's momentum system awards
// permanent badges at 21 and 66 days. Missing a day resets the
// active counter but never revokes earned badges.

struct MomentumCard: View {

    @Environment(\.modelContext) private var modelContext
    @State private var streaks: [MomentumStreak] = []

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Image(systemName: "flame.fill")
                    .foregroundColor(Pulse.nutrition)
                    .font(.pulse(.caption))
                Text("Momentum")
                    .font(.pulse(size: 15, weight: .semibold))
                Spacer()

                let activeCount = streaks.filter { $0.currentStreak > 0 }.count
                if activeCount > 0 {
                    Text(verbatim: NCopy.f("%lld active", "%lld aktiv", activeCount))
                        .font(.pulse(size: 13, weight: .bold))
                        .foregroundColor(Pulse.positive)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(Pulse.positive.opacity(0.1))
                        .clipShape(Capsule())
                }
            }

            ForEach(streaks) { streak in
                streakRow(streak)
            }

            // Milestone legend
            HStack(spacing: 12) {
                legendItem(icon: "checkmark.seal.fill", label: NCopy.t("21 days: habit formed", "21 gün: vərdiş formalaşdı"), color: "F59E0B")
                legendItem(icon: "star.circle.fill", label: NCopy.t("66 days: automatic", "66 gün: avtomatik"), color: "8B5CF6")
            }
            .padding(.top, 2)

            HStack(spacing: 4) {
                Image(systemName: "book.closed.fill")
                    .font(.pulse(.caption))
                Text(verbatim: NCopy.t("66 days: Lally et al. 2010", "66 gün: Lally və b., 2010"))
                    .font(.pulse(.caption))
            }
            .foregroundColor(Pulse.textTertiary)
        }
        .payaCard(padding: 14)
        .onAppear {
            streaks = MomentumEngine.computeStreaks(context: modelContext)
            MomentumEngine.grantBadges(context: modelContext)
        }
    }

    @ViewBuilder
    private func streakRow(_ streak: MomentumStreak) -> some View {
        HStack(spacing: 10) {
            // Icon with today-done indicator
            ZStack(alignment: .bottomTrailing) {
                ZStack {
                    Circle()
                        .fill(Color(hex: streak.habit.colorHex).opacity(0.15))
                        .frame(width: 32, height: 32)
                    Image(systemName: streak.habit.icon)
                        .font(.pulse(size: 13))
                        .foregroundColor(Color(hex: streak.habit.colorHex))
                }
                if streak.todayDone {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.positive)
                        .background(Circle().fill(.background).frame(width: 13, height: 13))
                        .offset(x: 2, y: 2)
                }
            }

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 4) {
                    Text(Tr.t(streak.habit.label))
                        .font(.pulse(.caption))
                    if streak.hasPermanentBadge {
                        Image(systemName: "star.circle.fill")
                            .font(.pulse(.caption))
                            .foregroundColor(Pulse.ai)
                    } else if streak.hasFormedHabit {
                        Image(systemName: "checkmark.seal.fill")
                            .font(.pulse(.caption))
                            .foregroundColor(Pulse.nutrition)
                    }
                }

                // Streak text
                if streak.currentStreak > 0 {
                    Text(verbatim: NCopy.f("%lld days in a row", "%lld gün ardıcıl", streak.currentStreak))
                        .font(.pulse(.caption))
                        .foregroundColor(Color(hex: streak.habit.colorHex))
                } else {
                    Text(streak.todayDone ? "Started today" : "Not active")
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.textTertiary)
                }
            }

            Spacer()

            // Progress to next milestone
            let target = streak.currentStreak < 21 ? 21 : 66
            let progress = min(1.0, Double(streak.currentStreak) / Double(target))

            VStack(spacing: 2) {
                ZStack {
                    Circle()
                        .stroke(Color(.tertiarySystemFill), lineWidth: 3)
                        .frame(width: 28, height: 28)
                    Circle()
                        .trim(from: 0, to: progress)
                        .stroke(
                            Color(hex: streak.habit.colorHex),
                            style: StrokeStyle(lineWidth: 3, lineCap: .round)
                        )
                        .frame(width: 28, height: 28)
                        .rotationEffect(.degrees(-90))
                    Text("\(streak.currentStreak)")
                        .font(.pulse(size: 13, weight: .bold, design: .rounded))
                }
                Text(verbatim: NCopy.f("/%lld d", "/%lld gün", target))
                    .font(.pulse(.caption))
                    .foregroundColor(Pulse.textTertiary)
            }
        }
        .padding(.vertical, 2)
    }

    @ViewBuilder
    private func legendItem(icon: String, label: String, color: String) -> some View {
        HStack(spacing: 3) {
            Image(systemName: icon)
                .font(.pulse(.caption))
                .foregroundColor(Color(hex: color))
            Text(label)
                .font(.pulse(.caption))
                .foregroundColor(Pulse.textTertiary)
        }
    }
}
