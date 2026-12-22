import SwiftUI

/// "Mən": one page behind the avatar. A bento of tiles that open the pages that already exist.
struct MeHubView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(AppState.self) private var appState

    private enum Page: String, Identifiable {
        case coach, journey, profile, knows, settings, strap
        var id: String { rawValue }
    }
    @State private var page: Page?

    private func tile(_ icon: String, _ title: String, _ sub: String, tint: Color, wide: Bool = false, _ p: Page) -> some View {
        Button { page = p } label: {
            VStack(alignment: .leading, spacing: 8) {
                Image(systemName: icon)
                    .font(.pulse(size: 20, weight: .semibold)).foregroundColor(tint)
                    .frame(width: 44, height: 44)
                    .background(tint.opacity(0.14), in: Circle())
                Text(verbatim: title).font(.pulse(size: 17, weight: .bold)).foregroundColor(Pulse.textPrimary).lineLimit(1)
                Text(verbatim: sub).font(.pulse(size: 13)).foregroundColor(Pulse.textSecondary).lineLimit(1)
            }
            .frame(maxWidth: .infinity, minHeight: 120, alignment: .leading)
            .padding(16)
            .background(RoundedRectangle(cornerRadius: 20).fill(Pulse.surfaceFallback))
        }
        .buttonStyle(PulsePress())
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 12) {
                    tile("sparkles", Tr.t("Virtual coach"), Tr.t("Ask about your training"), tint: Pulse.aiText, .coach)
                    HStack(spacing: 12) {
                        tile("flag.checkered", Tr.t("My journey"), Tr.t("Strength, muscles, milestones"), tint: Pulse.energy, .journey)
                        tile("person.fill", Tr.t("Profile"), Tr.t("Goal and targets"), tint: Pulse.recovery, .profile)
                    }
                    HStack(spacing: 12) {
                        tile("brain.head.profile", Tr.t("How Paya knows you"), Tr.t("What Paya learned"), tint: Pulse.ai, .knows)
                        tile("heart.circle", Tr.t("Heart-rate strap"), Tr.t("Connect a strap"), tint: Pulse.hydration, .strap)
                    }
                    tile("gearshape.fill", Tr.t("Settings"), Tr.t("Units, reminders, data"), tint: Pulse.textSecondary, .settings)
                }
                .padding(16)
            }
            .background(Pulse.canvasFallback.ignoresSafeArea())
            .navigationTitle(Tr.t("Me"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { Button(Tr.t("Close")) { dismiss() } }
            }
            .sheet(item: $page) { p in
                switch p {
                case .coach: AskPayaView()
                case .journey: MyJourneyView()
                case .profile: ProfileSwitcherView()
                case .knows: KnowsYouView { }
                case .settings: SettingsView()
                case .strap: NavigationStack { HeartRateMonitorView() }
                }
            }
        }
    }
}
