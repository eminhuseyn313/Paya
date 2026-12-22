import SwiftUI
import SwiftData

// Achievements card: a quiet summary on the Progress tab (progress bar, the
// few most recent badges, the next goal) that opens a full sheet listing every
// badge — earned ones with their date, locked ones with exactly what unlocks
// them. Tap-through replaces the old tiny 7–9pt grid.
struct TrophyCaseCard: View {

    @Query(sort: \Achievement.earnedAt, order: .reverse)
    private var allAchievements: [Achievement]

    private var achievements: [Achievement] {
        allAchievements.filter { $0.profileId == ActiveProfile.id }
    }

    @State private var showAll = false

    private var total: Int { AchievementEngine.allBadges.count }
    private var nextUnearned: AchievementEngine.Badge? {
        let earned = Set(achievements.map(\.key))
        return AchievementEngine.allBadges.first { !earned.contains($0.key) }
    }

    var body: some View {
        Button {
            Haptics.light()
            showAll = true
        } label: {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 8) {
                    Image(systemName: "trophy.fill")
                        .foregroundColor(Pulse.nutrition)
                    Text(Tr.t("Achievements"))
                        .font(.pulse(size: 15, weight: .semibold))
                        .foregroundColor(Pulse.textPrimary)
                    Spacer()
                    Text(Tr.t("See all"))
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.hydrationText)
                    Image(systemName: "chevron.right")
                        .font(.pulse(size: 13, weight: .bold))
                        .foregroundColor(Pulse.hydration)
                }

                // Progress
                VStack(alignment: .leading, spacing: 6) {
                    Text(Tr.f("%lld of %lld badges earned", achievements.count, total))
                        .font(.pulse(size: 13, weight: .semibold))
                        .foregroundColor(Pulse.textSecondary)
                    ProgressView(value: Double(achievements.count), total: Double(max(total, 1)))
                        .tint(Pulse.nutrition)
                }

                if achievements.isEmpty {
                    Text(Tr.t("Complete sessions, hit targets, and stay consistent to earn badges."))
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.textSecondary)
                } else {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 14) {
                            ForEach(achievements.prefix(8)) { badge in
                                BadgeCell(icon: badge.icon, title: badge.title,
                                          colorHex: badge.colorHex, locked: false)
                            }
                        }
                    }
                    .allowsHitTesting(false)
                }

                if let next = nextUnearned {
                    HStack(spacing: 10) {
                        Image(systemName: "lock.fill")
                            .font(.pulse(.caption))
                            .foregroundColor(Pulse.textTertiary)
                            .frame(width: 32, height: 32)
                            .background(Pulse.surfaceElevatedFallback)
                            .clipShape(Circle())
                        VStack(alignment: .leading, spacing: 2) {
                            Text(Tr.f("Next: %@", Tr.t(next.title)))
                                .font(.pulse(size: 13, weight: .semibold))
                                .foregroundColor(Pulse.textPrimary)
                            Text(Tr.t(next.subtitle))
                                .font(.pulse(.caption))
                                .foregroundColor(Pulse.textSecondary)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(10)
                    .background(Pulse.surfaceElevatedFallback)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .payaCard(padding: 14)

.frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
}
        .buttonStyle(PulsePress())
        .sheet(isPresented: $showAll) {
            AchievementsSheet(earned: achievements)
        }
    }
}

private struct BadgeCell: View {
    let icon: String
    let title: String
    let colorHex: String
    let locked: Bool

    var body: some View {
        VStack(spacing: 6) {
            ZStack {
                Circle()
                    .fill(locked ? Pulse.surfaceElevatedFallback : Color(hex: colorHex).opacity(0.16))
                    .frame(width: 56, height: 56)
                Image(systemName: locked ? "lock.fill" : icon)
                    .font(.title3)
                    .foregroundColor(locked ? Pulse.textTertiary : Color(hex: colorHex))
            }
            Text(title)
                .font(.pulse(.caption))
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .frame(width: 72)
                .foregroundColor(locked ? Pulse.textTertiary : Pulse.textPrimary)
        }
    }
}

private struct AchievementsSheet: View {
    @Environment(\.dismiss) private var dismiss
    let earned: [Achievement]

    private var earnedByKey: [String: Achievement] {
        Dictionary(earned.map { ($0.key, $0) }, uniquingKeysWith: { a, _ in a })
    }
    private var categories: [String] {
        var seen: [String] = []
        for b in AchievementEngine.allBadges where !seen.contains(b.category) { seen.append(b.category) }
        return seen
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    Text(Tr.f("%lld of %lld earned", earned.count, AchievementEngine.allBadges.count))
                        .font(.pulse(.bodySm))
                        .foregroundColor(Pulse.textSecondary)

                    ForEach(categories, id: \.self) { cat in
                        VStack(alignment: .leading, spacing: 10) {
                            Text(cat.capitalized)
                                .font(.pulse(.headline))
                                .foregroundColor(Pulse.textPrimary)
                            ForEach(AchievementEngine.allBadges.filter { $0.category == cat }, id: \.key) { badge in
                                let got = earnedByKey[badge.key]
                                HStack(spacing: 12) {
                                    BadgeCell(icon: badge.icon, title: "", colorHex: badge.colorHex, locked: got == nil)
                                        .frame(width: 56)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(Tr.t(badge.title))
                                            .font(.pulse(size: 15, weight: .semibold))
                                            .foregroundColor(got == nil ? Pulse.textSecondary : Pulse.textPrimary)
                                        Text(Tr.t(badge.subtitle))
                                            .font(.pulse(.caption))
                                            .foregroundColor(Pulse.textSecondary)
                                        if let got {
                                            Text(Tr.f("Earned %@", got.earnedAt.formatted(date: .abbreviated, time: .omitted)))
                                                .font(.pulse(.caption))
                                                .foregroundColor(Pulse.positive)
                                        } else {
                                            Text(Tr.t("Locked"))
                                                .font(.pulse(.caption))
                                                .foregroundColor(Pulse.textTertiary)
                                        }
                                    }
                                    Spacer(minLength: 0)
                                }
                                .padding(10)
                                .background(Pulse.surfaceElevatedFallback.opacity(got == nil ? 0.5 : 1))
                                .clipShape(RoundedRectangle(cornerRadius: 14))
                            }
                        }
                    }
                }
                .padding(16)
            }
            .background(Pulse.canvasFallback.ignoresSafeArea())
            .navigationTitle("Achievements")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(Tr.t("Close")) { dismiss() }
                }
            }
        }
    }
}
