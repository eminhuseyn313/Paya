import SwiftUI

// MARK: - What's New
//
// Shown once after an update, never on a fresh install (onboarding marks it seen).
// Rules: max 4 short pages, one icon + one headline + one sentence each,
// a Skip at all times, one primary button. Bump `releaseId` and edit `pages`
// for every release that has something worth saying.
enum WhatsNew {

    static let releaseId = "2026-12-a"
    private static let key = "paya_whatsnew_seen_release"

    struct Page: Identifiable {
        let id = UUID()
        let icon: String
        let title: String
        let text: String
    }

    static let pages: [Page] = [
        Page(icon: "rectangle.compress.vertical",
             title: "A calmer workout screen",
             text: "Less text while you rest. Skip stays locked until you're ready."),
        Page(icon: "lightbulb.fill",
             title: "Suggestions for your goal",
             text: "See what to add, cut or swap, based on your goal and your last week."),
        Page(icon: "figure.arms.open",
             title: "See the muscles",
             text: "Tap the body icon on any exercise to see main and helper muscles."),
        Page(icon: "chart.line.uptrend.xyaxis",
             title: "Your last 4 weeks",
             text: "Estimated strength change per muscle. A hint of growth, not a size measurement."),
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
                .foregroundColor(Pulse.ai)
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
                Text(LocalizedStringKey(isLast ? "Got it" : "Next"))
                    .font(.pulse(size: 17, weight: .bold))
                    .foregroundColor(.white)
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
