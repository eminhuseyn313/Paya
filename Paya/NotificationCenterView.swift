import SwiftUI
import SwiftData

/// Bildirişlər, rebuilt to "Mən B · Bento" → Bildirişlər (docs/mocks/men.html, page `notif`):
/// "Bu gün" and "Əvvəlki" groups of tiles (time on top, title), one "Hamısını təmizlə" button,
/// and the empty state. Kept from before: category icon, message line, unread dot, tap to open,
/// 14-day clean-up and mark-all-read on open.
struct NotificationCenterView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \NotificationRecord.createdAt, order: .reverse) private var allRecords: [NotificationRecord]

    let profileId: UUID
    let onOpen: (NotificationRecord) -> Void

    private var records: [NotificationRecord] {
        allRecords.filter { $0.profileId == profileId }
    }

    private var today: [NotificationRecord] {
        records.filter { Calendar.current.isDateInToday($0.createdAt) }
    }

    private var earlier: [NotificationRecord] {
        records.filter { !Calendar.current.isDateInToday($0.createdAt) }
    }

    var body: some View {
        NavigationStack {
            Group {
                if records.isEmpty {
                    emptyState
                } else {
                    SPage {
                        if !today.isEmpty { notificationSection(Tr.t("Today"), records: today, todayGroup: true) }
                        if !earlier.isEmpty { notificationSection(Tr.t("Earlier"), records: earlier, todayGroup: false) }
                        BentoGrid {
                            SCTA(title: Tr.t("Clear all"), icon: "trash", primary: false) {
                                for r in records { try? NotificationCenterStore.delete(r, context: modelContext) }
                                Haptics.light()
                            }
                        }
                    }
                }
            }
            .background(Pulse.canvasFallback.ignoresSafeArea())
            .navigationTitle(Tr.t("Notifications"))
            .navigationBarTitleDisplayMode(.inline)
            .onAppear {
                // Old alerts clean themselves up: anything over 14 days goes,
                // everything seen here counts as read.
                let cutoff = Calendar.current.date(byAdding: .day, value: -14, to: .now) ?? .now
                for r in records where r.createdAt < cutoff {
                    try? NotificationCenterStore.delete(r, context: modelContext)
                }
                try? NotificationCenterStore.markAllRead(profileId: profileId, context: modelContext)
            }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(Tr.t("Close")) { dismiss() }
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    private var emptyState: some View {
        VStack(spacing: 12) {
            Image(systemName: "bell")
                .font(.pulse(size: 32, weight: .semibold))
                .foregroundColor(Pulse.textTertiary)
            Text(verbatim: Tr.t("Nothing new yet"))
                .font(.pulse(size: 17, weight: .bold))
                .foregroundColor(Pulse.textPrimary)
            Text(verbatim: Tr.t("Paya keeps training, food and recovery news here"))
                .font(.pulse(size: 13))
                .foregroundColor(Pulse.textSecondary)
                .multilineTextAlignment(.center)
        }
        .padding(.vertical, 32)
        .padding(.horizontal, 16)
        .frame(maxWidth: .infinity)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Pulse.surfaceFallback))
        .padding(16)
        .frame(maxHeight: .infinity, alignment: .top)
    }

    @ViewBuilder
    private func notificationSection(_ title: String, records: [NotificationRecord], todayGroup: Bool) -> some View {
        SGroup(label: title) {
            ForEach(records, id: \.id) { record in
                Button {
                    try? NotificationCenterStore.markRead(record, context: modelContext)
                    dismiss()
                    onOpen(record)
                } label: {
                    NotificationCard(record: record, time: todayGroup ? SFormat.clock(record.createdAt) : SFormat.dayMonth(record.createdAt))
                }
                .buttonStyle(PulsePress())
            }
        }
    }
}

struct NotificationBellButton: View {
    let unreadCount: Int
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack(alignment: .topTrailing) {
                Image(systemName: unreadCount > 0 ? "bell.badge.fill" : "bell.fill")
                    .font(.title3)
                    .foregroundColor(Pulse.textTertiary)
                    .frame(width: 44, height: 44)
                    .background(Pulse.surfaceFallback)
                    .clipShape(Circle())
                if unreadCount > 0 {
                    Text(unreadCount > 99 ? "99+" : "\(unreadCount)")
                        .font(.pulse(size: 13, weight: .bold))
                        .foregroundColor(Pulse.onFill)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 2)
                        .background(Pulse.hydration)
                        .clipShape(Capsule())
                        .offset(x: 6, y: -4)
                }
            }
        }
        .accessibilityLabel(unreadCount == 0 ? "Notifications" : "Notifications, \(unreadCount) unread")
    }
}

/// One notification tile: time on top, category icon, title, one line of the message, unread dot.
private struct NotificationCard: View {
    let record: NotificationRecord
    let time: String

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top) {
                Text(verbatim: time)
                    .font(.pulse(size: 20, weight: .heavy, design: .rounded))
                    .monospacedDigit()
                    .foregroundColor(Pulse.textPrimary)
                    .lineLimit(1).minimumScaleFactor(0.7)
                Spacer(minLength: 4)
                if record.readAt == nil {
                    Circle()
                        .fill(record.category.color)
                        .frame(width: 8, height: 8)
                        .padding(.top, 8)
                        .accessibilityLabel(Tr.t("New"))
                }
            }
            SIcon(symbol: record.category.symbol, tint: record.category.color)
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: record.title)
                    .font(.pulse(size: 15, weight: record.readAt == nil ? .bold : .semibold))
                    .foregroundColor(Pulse.textPrimary)
                    .multilineTextAlignment(.leading)
                    .lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true)
                if !record.message.isEmpty {
                    Text(verbatim: record.message)
                        .font(.pulse(size: 13, weight: .semibold))
                        .foregroundColor(Pulse.textSecondary)
                        .multilineTextAlignment(.leading)
                        .lineLimit(2)
                }
            }
            Spacer(minLength: 0)
        }
        .sTileChrome()
        .accessibilityElement(children: .combine)
    }
}

private extension NotificationCategory {
    var symbol: String {
        switch self {
        case .training: return "dumbbell.fill"
        case .meal: return "fork.knife"
        case .supplement: return "pills.fill"
        case .hydration: return "drop.fill"
        case .recovery: return "moon.stars.fill"
        case .weighIn: return "scalemass.fill"
        case .milestone: return "trophy.fill"
        case .flareRisk: return "flame.fill"
        case .restTimer: return "timer"
        case .medication: return "cross.vial.fill"
        case .eyeCare: return "eye.fill"
        case .circadian: return "sun.max.fill"
        case .postWorkoutNutrition: return "fork.knife.circle.fill"
        case .weeklyDigest: return "doc.text.magnifyingglass"
        case .dailyBriefing: return "sparkles"
        }
    }
    var color: Color {
        switch self {
        case .training: return Pulse.hydration
        case .meal: return .orange
        case .supplement: return .purple
        case .hydration: return .cyan
        case .recovery: return .indigo
        case .weighIn: return .teal
        case .milestone: return Pulse.warning
        case .flareRisk: return Pulse.hydration
        case .restTimer: return .green
        case .medication: return Pulse.critical
        case .eyeCare: return Color(hex: "0EA5E9")
        case .circadian: return Color(hex: "D97706")
        case .postWorkoutNutrition: return Pulse.positive
        case .weeklyDigest: return Pulse.hydration
        case .dailyBriefing: return Pulse.ai
        }
    }
}
