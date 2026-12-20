import SwiftUI

// MARK: - Card Info Button
//
// Every health/performance card computes something from real data, but
// showing a number with no explanation of what it means or why it moved is
// exactly the kind of "just a chart" experience that makes people stop
// trusting an app's numbers. Drop this into any card's header — it's a
// lightweight, always-available "explain this" affordance for cards that
// don't warrant a full custom detail sheet the way Readiness/Flare Risk do.

struct CardInfoButton: View {
    let title: String
    let explanation: String
    @State private var showing = false

    var body: some View {
        Button {
            showing = true
        } label: {
            Image(systemName: "info.circle")
                .font(.pulse(.caption))
                .foregroundColor(Pulse.textTertiary)
        }
        .buttonStyle(PulsePress())
        .sheet(isPresented: $showing) {
            NavigationStack {
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        Text(Tr.t(title))
                            .font(.pulse(size: 20, weight: .bold))
                        Text(Tr.t(explanation))
                            .font(.pulse(.bodySm))
                            .foregroundColor(Pulse.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(20)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button(Tr.t("Close")) { showing = false }
                    }
                }
            }
            .presentationDetents([.medium])
        }
    }
}
