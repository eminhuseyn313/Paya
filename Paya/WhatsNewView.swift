import SwiftUI

// MARK: - What's New
//
// Shown once after an update, never on a fresh install (onboarding marks it seen).
// Rules: max 4 short pages, one icon + one headline + one sentence each,
// a Skip at all times, one primary button. Bump `releaseId` and edit `pages`
// for every release that has something worth saying.
enum WhatsNew {

    static let releaseId = "2026-12-b"
    private static let key = "paya_whatsnew_seen_release"

    struct Page: Identifiable {
        let id = UUID()
        let icon: String
        let title: String
        let text: String
        let whereText: String      // exactly where to find it
        var tab: Int? = nil        // tab to open when "Show me" is tapped
    }

    /// Jan 2 2027 (expert review): the Watch page showed to people without an Apple Watch.
    @MainActor static var pages: [Page] {
        allPages.filter { $0.icon != "applewatch" || WatchSessionManager.shared.isWatchPaired }
    }

    private static let allPages: [Page] = [
        Page(icon: "sparkles",
             title: Tr.t("AI check-up for your program"),
             text: Tr.t("Finds lifts ready for more weight and muscles that need more work."),
             whereText: Tr.t("Train tab, top menu, Program check-up"), tab: 1),
        Page(icon: "fork.knife",
             title: Tr.t("A smarter Food tab"),
             text: Tr.t("Close-the-gap ideas, favorites, and AI estimates for recipes and restaurant dishes."),
             whereText: Tr.t("Food tab, the + More button"), tab: 2),
        Page(icon: "square.and.arrow.up",
             title: Tr.t("20 share designs"),
             text: Tr.t("Tap Surprise me to get a fresh design every time you share a workout."),
             whereText: Tr.t("Finish a workout, then Share"), tab: 1),
        Page(icon: "figure.arms.open",
             title: Tr.t("Pick exercises by muscle"),
             text: Tr.t("Tap a muscle on the body to see exercises for it, then add one."),
             whereText: Tr.t("Train tab, edit a day, Add exercise, Body"), tab: 1),
        Page(icon: "applewatch",
             title: Tr.t("Your watch learns your exercises"),
             text: Tr.t("After a few sets it can tell which exercise you are doing and offer to switch."),
             whereText: Tr.t("Start a workout on Apple Watch")),
    ]

    static func shouldPresent() -> Bool {
        UserDefaults.standard.string(forKey: key) != releaseId
    }

    static func markSeen() {
        UserDefaults.standard.set(releaseId, forKey: key)
    }
}

struct WhatsNewView: View {
    @Environment(\.dismiss) private var dismiss
    var onShow: (Int) -> Void = { _ in }
    @State private var index = 0

    private var isLast: Bool { index == WhatsNew.pages.count - 1 }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Spacer()
                Button("Skip") { finish() }
                    .font(.pulse(size: 15, weight: .semibold))
                    .foregroundColor(Pulse.textSecondary)
                    .frame(minWidth: 60, minHeight: 44)
                    .opacity(isLast ? 0 : 1)
            }
            .padding(.horizontal, 12)

            Text("What's new")
                .font(.pulse(size: 13, weight: .bold))
                .foregroundColor(Pulse.aiText)
                .textCase(.uppercase)

            TabView(selection: $index) {
                ForEach(Array(WhatsNew.pages.enumerated()), id: \.offset) { i, page in
                    VStack(spacing: 20) {
                        Spacer()
                        Image(systemName: page.icon)
                            .font(.system(size: 72, weight: .semibold))
                            .foregroundColor(Pulse.ai)
                            .frame(height: 100)
                        Text(verbatim: Tr.t(page.title))
                            .font(.pulse(size: 26, weight: .bold, design: .rounded))
                            .multilineTextAlignment(.center)
                        Text(verbatim: Tr.t(page.text))
                            .font(.pulse(size: 17))
                            .foregroundColor(Pulse.textSecondary)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                        Label(Tr.t(page.whereText), systemImage: "mappin.and.ellipse")
                            .font(.pulse(.caption))
                            .foregroundColor(Pulse.aiText)
                            .multilineTextAlignment(.center)
                        if let tab = page.tab {
                            Button {
                                WhatsNew.markSeen()
                                dismiss()
                                onShow(tab)
                            } label: {
                                Text(Tr.t("Show me"))
                                    .font(.pulse(size: 15, weight: .semibold))
                                    .padding(.horizontal, 18).frame(minHeight: 44)
                                    .overlay(Capsule().stroke(Pulse.ai, lineWidth: 1.5))
                            }
                            .foregroundColor(Pulse.aiText)
                        }
                        Spacer()
                    }
                    .padding(.horizontal, 32)
                    .tag(i)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .always))

            Button {
                if isLast { finish() } else {
                    withAnimation { index += 1 }
                    Haptics.light()
                }
            } label: {
                Text(LocalizedStringKey(isLast ? Tr.t("Got it") : "Next"))
                    .font(.pulse(size: 17, weight: .bold))
                    .foregroundColor(Pulse.onFill)
                    .frame(maxWidth: .infinity, minHeight: 54)
                    .background(Pulse.ai)
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
            .buttonStyle(PulsePress())
            .padding(.horizontal, 24)
            .padding(.bottom, 24)
        }
        .background(Pulse.canvasFallback.ignoresSafeArea())
        .interactiveDismissDisabled(false)
        .onDisappear { WhatsNew.markSeen() }
    }

    private func finish() {
        WhatsNew.markSeen()
        dismiss()
    }
}
