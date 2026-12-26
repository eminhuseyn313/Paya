import SwiftUI

/// Five rings under the body (final brief H3): Məşq, Bərpa, Zülal, Su, Addım. Every ring is a button.
struct HomeRingsRow: View {
    struct Ring: Identifiable {
        let id: String
        let icon: String
        let title: String
        let value: String
        let progress: Double
        let tint: Color
        let action: () -> Void
        /// Optional second action, offered on long press (e.g. Water: tap adds 250 ml, long press opens the details).
        var longPress: (() -> Void)? = nil
    }
    let rings: [Ring]

    var body: some View {
        HStack(spacing: 6) {
            ForEach(rings) { r in
                Button { r.action(); Haptics.light() } label: {
                    VStack(spacing: 6) {
                        ZStack {
                            Circle().stroke(r.tint.opacity(0.18), lineWidth: 5)
                            Circle().trim(from: 0, to: max(0.02, min(1, r.progress)))
                                .stroke(r.tint, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                                .rotationEffect(.degrees(-90))
                            Image(systemName: r.icon).font(.pulse(size: 14, weight: .semibold)).foregroundColor(r.tint)
                        }
                        .frame(width: 46, height: 46)
                        Text(verbatim: r.value)
                            .font(.pulse(size: 13, weight: .bold, design: .rounded)).monospacedDigit()
                            .foregroundColor(Pulse.textPrimary).lineLimit(1).minimumScaleFactor(0.7)
                        Text(verbatim: r.title)
                            .font(.pulse(size: 12)).foregroundColor(Pulse.textSecondary).lineLimit(1)
                    }
                    .frame(maxWidth: .infinity, minHeight: 88)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .contextMenu {
                    if let more = r.longPress {
                        Button { more() } label: { Label(Tr.t("Details"), systemImage: "info.circle") }
                    }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(verbatim: "\(r.title) \(r.value)"))
                .accessibilityActions {
                    if let more = r.longPress { Button(Tr.t("Details")) { more() } }
                }
            }
        }
        .padding(.vertical, 6).padding(.horizontal, 8)
        .background(RoundedRectangle(cornerRadius: 22).fill(Pulse.surfaceFallback))
    }
}
