import SwiftUI
import SwiftData

struct TrainingInsightsCard: View {

    var sessions: [TrainingSession]
    @Environment(\.modelContext) private var modelContext
    @State private var insights: [TrainingInsight] = []
    @State private var showAll = false

    private var displayInsights: [TrainingInsight] {
        showAll ? insights : Array(insights.prefix(3))
    }

    // Dec 26: an empty Group never fires onAppear/task, so this card never loaded and stayed hidden.
    // A zero-height placeholder shows until the first load; then the card shows or hides as before.
    @State var didAppearOnce = false

    var body: some View {
        Group {
            if !didAppearOnce { Color.clear.frame(height: 0) } else if !insights.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Image(systemName: "sparkles")
                            .foregroundColor(Pulse.ai)
                        Text("Insights")
                            .font(.subheadline.weight(.semibold))
                        Spacer()
                        Text("\(insights.count)")
                            .font(.pulse(.caption))
                            .foregroundColor(Pulse.aiText)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 2)
                            .background(Pulse.ai.opacity(0.12))
                            .clipShape(Capsule())
                    }

                    ForEach(displayInsights) { insight in
                        HStack(alignment: .top, spacing: 10) {
                            ZStack {
                                Circle()
                                    .fill(Color(hex: insight.colorHex).opacity(0.12))
                                    .frame(width: 32, height: 32)
                                Image(systemName: insight.icon)
                                    .font(.pulse(size: 13))
                                    .foregroundColor(Color(hex: insight.colorHex))
                            }

                            VStack(alignment: .leading, spacing: 2) {
                                Text(insight.title)
                                    .font(.pulse(.caption))
                                    .foregroundColor(Pulse.textPrimary)
                                Text(insight.detail)
                                    .font(.pulse(.caption))
                                    .foregroundColor(Pulse.textTertiary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }

                    if insights.count > 3 {
                        Button {
                            withAnimation(.easeInOut(duration: 0.2)) { showAll.toggle() }
                        } label: {
                            HStack {
                                Text(showAll ? "Show less" : "Show \(insights.count - 3) more")
                                    .font(.pulse(.caption))
                                Image(systemName: showAll ? "chevron.up" : "chevron.down")
                                    .font(.pulse(.caption))
                            }
                            .foregroundColor(Pulse.aiText)
                            .frame(maxWidth: .infinity)
                            .padding(.top, 4)
                        }
                    }
                }
                .payaCard(padding: 14)
            }
        }
        .task { try? await Task.sleep(nanoseconds: 150_000_000); guard !Task.isCancelled else { return }; loadInsights(); didAppearOnce = true }
    }

    private func loadInsights() {
        insights = TrainingInsightsEngine.generate(sessions: sessions, context: modelContext)
    }
}
