import SwiftUI

/// Kart pəncərəsi A · Halqa: every card detail opens the same way. One ring, one number, one short line,
/// one hero action. Used by the Home rings; any card can reuse it.
struct RingDetailSheet: View {
    @Environment(\.dismiss) private var dismiss
    let title: String
    let icon: String
    let tint: Color
    let value: String
    let unit: String
    let progress: Double
    let line: String
    let actionTitle: String
    let action: () -> Void
    /// Backlog S1: where the number comes from (device + last reading), shown under the ring.
    var source: String? = nil

    var body: some View {
        VStack(spacing: 18) {
            HStack {
                Label(title, systemImage: icon).font(.pulse(size: 17, weight: .bold, design: .rounded)).foregroundColor(Pulse.textPrimary)
                Spacer()
                Button(Tr.t("Close")) { dismiss() }.frame(minWidth: 44, minHeight: 44)
            }
            ZStack {
                Circle().stroke(tint.opacity(0.18), lineWidth: 16)
                Circle().trim(from: 0, to: max(0.02, min(1, progress)))
                    .stroke(tint, style: StrokeStyle(lineWidth: 16, lineCap: .round)).rotationEffect(.degrees(-90))
                VStack(spacing: 2) {
                    Text(verbatim: value).font(.pulse(size: 40, weight: .heavy, design: .rounded)).foregroundColor(Pulse.textPrimary)
                        .minimumScaleFactor(0.5).lineLimit(1)
                    if !unit.isEmpty { Text(verbatim: unit).font(.pulse(size: 13)).foregroundColor(Pulse.textSecondary) }
                }.padding(28)
            }
            .frame(width: 190, height: 190)
            Text(verbatim: line).font(.pulse(size: 15)).foregroundColor(Pulse.textSecondary).multilineTextAlignment(.center)
            if let source {
                Label(source, systemImage: "info.circle")
                    .font(.pulse(size: 13)).foregroundColor(Pulse.textTertiary)
            }
            Button { dismiss(); DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { action() } } label: {
                Text(verbatim: actionTitle).font(.pulse(size: 16, weight: .bold, design: .rounded)).foregroundColor(.black)
                    .frame(maxWidth: .infinity, minHeight: 52)
                    .background(RoundedRectangle(cornerRadius: 18).fill(tint))
            }
            .buttonStyle(.plain)
            Spacer(minLength: 0)
        }
        .padding(20)
        .background(Pulse.canvasFallback.ignoresSafeArea())
        .presentationDetents([.medium])
        .presentationDragIndicator(.visible)
    }
}
