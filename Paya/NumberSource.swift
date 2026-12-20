import SwiftUI

/// Tap a number to see where it comes from, when it was updated and what it means.
/// Use: `Text("63").numberSource(title:, source:, updated:, meaning:)`.
struct NumberSourceInfo: Identifiable {
    let id = UUID()
    let title: String
    let source: String
    var updated: String? = nil
    let meaning: String
}

private struct NumberSourceModifier: ViewModifier {
    let info: NumberSourceInfo
    @State private var show = false
    func body(content: Content) -> some View {
        content
            .contentShape(Rectangle())
            .onTapGesture { show = true; Haptics.light() }
            .accessibilityHint(Tr.t("Shows where this number comes from"))
            .sheet(isPresented: $show) {
                VStack(alignment: .leading, spacing: 14) {
                    Text(verbatim: info.title).font(.pulse(size: 20, weight: .bold)).foregroundColor(Pulse.textPrimary)
                    row(Tr.t("Source"), info.source)
                    if let u = info.updated { row(Tr.t("Updated"), u) }
                    row(Tr.t("What it means"), info.meaning)
                    Spacer(minLength: 0)
                }
                .padding(20)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Pulse.canvasFallback.ignoresSafeArea())
                .presentationDetents([.medium])
            }
    }
    private func row(_ k: String, _ v: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(verbatim: k).font(.pulse(size: 13, weight: .semibold)).foregroundColor(Pulse.textSecondary)
            Text(verbatim: v).font(.pulse(size: 16)).foregroundColor(Pulse.textPrimary).fixedSize(horizontal: false, vertical: true)
        }
    }
}

extension View {
    func numberSource(title: String, source: String, updated: String? = nil, meaning: String) -> some View {
        modifier(NumberSourceModifier(info: NumberSourceInfo(title: title, source: source, updated: updated, meaning: meaning)))
    }
}

/// A spinner that never spins forever: after 2 seconds it becomes a plain message.
struct TimedSpinner: View {
    var message: String = Tr.t("Nothing to show yet. Check back after a few more days of data.")
    @State private var timedOut = false

    var body: some View {
        Group {
            if timedOut {
                Text(verbatim: message)
                    .font(.pulse(size: 15))
                    .foregroundColor(Pulse.textSecondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 24)
            } else {
                ProgressView()
            }
        }
        .padding(.top, 40)
        .task {
            try? await Task.sleep(nanoseconds: 2_000_000_000)
            timedOut = true
        }
    }
}
