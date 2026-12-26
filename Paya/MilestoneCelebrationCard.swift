import SwiftUI
import SwiftData

// MARK: - Milestone Celebration Card
// Surfaces recent achievements with celebration UI and shareable
// summary cards. Builds on the existing Achievement model and
// AchievementEngine — this card adds the delight layer that was
// missing: confetti-style visuals and a "share your win" flow.
//
// Research grounding: Hamari et al. (2014) meta-analysis found
// gamification improves engagement when it includes achievement
// recognition AND social proof. Variable reward timing (not every
// session) increases dopamine response (Schultz 1997).
//
// The card shows achievements earned in the last 7 days with
// celebration styling, plus a share button that generates a
// rendered summary card for iMessage/Instagram Stories.

struct MilestoneCelebrationCard: View {

    @Environment(\.modelContext) private var modelContext

    @State private var recentAchievements: [Achievement] = []
    @State private var showShareSheet = false
    @State private var shareImage: UIImage?

    // Dec 26: an empty Group never fires onAppear/task, so this card never loaded and stayed hidden.
    // A zero-height placeholder shows until the first load; then the card shows or hides as before.
    @State var didAppearOnce = false

    var body: some View {
        Group {
            if !didAppearOnce { Color.clear.frame(height: 0) } else if !recentAchievements.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Image(systemName: "trophy.fill")
                            .foregroundColor(Pulse.nutrition)
                        Text("Recent wins")
                            .font(.pulse(size: 15, weight: .semibold, design: .rounded))
                            .foregroundColor(Pulse.textPrimary)
                        Spacer()
                        Text("\(recentAchievements.count) new")
                            .font(.pulse(size: 13, weight: .bold))
                            .foregroundColor(Pulse.nutrition)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(Pulse.nutrition.opacity(0.1))
                            .clipShape(Capsule())
                    }

                    ForEach(recentAchievements) { achievement in
                        achievementRow(achievement)
                    }

                    // Share summary button
                    Button {
                        shareImage = renderShareCard()
                        showShareSheet = true
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "square.and.arrow.up")
                                .font(.pulse(size: 13, weight: .bold))
                            Text("Share your wins")
                                .font(.pulse(size: 13, weight: .bold))
                        }
                        .foregroundColor(Pulse.nutrition)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .background(Pulse.nutrition.opacity(0.1))
                        .clipShape(RoundedRectangle(cornerRadius: 8))

.frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
}
                }
                .payaCard(padding: 14)
                .sheet(isPresented: $showShareSheet) {
                    if let image = shareImage {
                        ShareSheet(items: [image])
                    }
                }
            }
        }
        .task { try? await Task.sleep(nanoseconds: 150_000_000); guard !Task.isCancelled else { return }; loadRecent(); didAppearOnce = true }
    }

    private func achievementRow(_ achievement: Achievement) -> some View {
        HStack(spacing: 10) {
            ZStack {
                Circle()
                    .fill(Color(hex: achievement.colorHex).opacity(0.15))
                    .frame(width: 36, height: 36)
                Image(systemName: achievement.icon)
                    .font(.pulse(size: 15))
                    .foregroundColor(Color(hex: achievement.colorHex))
            }

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(achievement.title)
                        .font(.pulse(size: 13, weight: .bold))
                    if isNew(achievement) {
                        Text("NEW")
                            .font(.pulse(size: 13, weight: .black))
                            .foregroundColor(Pulse.onFill)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Pulse.energy)
                            .clipShape(Capsule())
                    }
                }
                Text(achievement.subtitle)
                    .font(.pulse(.caption))
                    .foregroundColor(Pulse.textTertiary)
            }

            Spacer(minLength: 0)

            Text(daysSince(achievement.earnedAt))
                .font(.pulse(.caption))
                .foregroundColor(Pulse.textTertiary)
        }
        .padding(8)
        .background(Color(hex: achievement.colorHex).opacity(0.04))
        .clipShape(RoundedRectangle(cornerRadius: 10))
    }

    private func isNew(_ achievement: Achievement) -> Bool {
        Calendar.current.dateComponents([.day], from: achievement.earnedAt, to: Date()).day ?? 99 <= 1
    }

    private func daysSince(_ date: Date) -> String {
        let days = Calendar.current.dateComponents([.day], from: date, to: Date()).day ?? 0
        if days == 0 { return "Today" }
        if days == 1 { return "Yesterday" }
        return "\(days)d ago"
    }

    private func loadRecent() {
        let pid = ActiveProfile.id
        let sevenDaysAgo = Calendar.current.date(byAdding: .day, value: -7, to: Date())!
        let descriptor = FetchDescriptor<Achievement>(
            predicate: #Predicate<Achievement> {
                $0.profileId == pid && $0.earnedAt >= sevenDaysAgo
            },
            sortBy: [SortDescriptor(\.earnedAt, order: .reverse)]
        )
        recentAchievements = (try? modelContext.fetch(descriptor)) ?? []
    }

    // MARK: - Render Share Card

    @MainActor
    private func renderShareCard() -> UIImage {
        let width: CGFloat = 400

        let view = VStack(spacing: 0) {
            // Header
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Paya")
                        .font(.pulse(size: 24, weight: .black))
                    Text("\(recentAchievements.count) achievements unlocked")
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.textTertiary)
                }
                Spacer()
                Image(systemName: "trophy.fill")
                    .font(.pulse(size: 30))
                    .foregroundColor(Pulse.warning)
            }
            .padding(20)

            // Achievement list
            VStack(spacing: 8) {
                ForEach(recentAchievements) { a in
                    HStack(spacing: 10) {
                        Image(systemName: a.icon)
                            .font(.pulse(size: 16))
                            .foregroundColor(Color(hex: a.colorHex))
                            .frame(width: 24)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(a.title)
                                .font(.pulse(size: 13, weight: .bold))
                            Text(a.subtitle)
                                .font(.pulse(.caption))
                                .foregroundColor(Pulse.textTertiary)
                        }
                        Spacer()
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 20)
        }
        .frame(width: width)
        .background(Pulse.canvasFallback)
        .clipShape(RoundedRectangle(cornerRadius: 16))

        let renderer = ImageRenderer(content: view)
        renderer.scale = 3
        return renderer.uiImage ?? UIImage()
    }
}

// MARK: - UIKit Share Sheet

struct ShareSheet: UIViewControllerRepresentable {
    var items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}
