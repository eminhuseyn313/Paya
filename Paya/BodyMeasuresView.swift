import SwiftUI
import SwiftData

/// Sağlamlıq › Bədən ölçüləri: weight, composition, measurements and photos.
/// Moved here from the old Progress "Body" pane (brief section 5: weight, measurements and photos live under Health).
struct BodyMeasuresView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @State private var viewModel = ProgressViewModel()
    @State private var bodySignals: [WellnessCorrelationEngine.Insight] = []
    @State private var showBodyTracking = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 12) {
                    ProgressWeightChart(vm: viewModel)
                    BodyCompositionCard()
                    BodyRecompCard()
                    VO2MaxCard()
                    BodyScanRow()   // N19: shoulder-to-hip scan with the camera
                    if !bodySignals.isEmpty { BodySignalsCard(insights: bodySignals) }
                    Button { showBodyTracking = true } label: {
                        HStack(spacing: 12) {
                            Image(systemName: "ruler.fill").foregroundColor(Pulse.ai)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(Tr.t("Body Tracking")).font(.pulse(size: 16, weight: .semibold)).foregroundColor(Pulse.textPrimary)
                                Text(Tr.t("Measurements & progress photos")).font(.pulse(size: 13)).foregroundColor(Pulse.textSecondary)
                            }
                            Spacer()
                            Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundColor(Pulse.textTertiary)
                        }
                        .frame(minHeight: 44)
                        .pulseSurface()
                    }
                    .buttonStyle(.plain)
                }
                .padding(16)
            }
            .background(Pulse.canvasFallback.ignoresSafeArea())
            .navigationTitle(Tr.t("Body measurements"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button(Tr.t("Close")) { dismiss() } } }
            .sheet(isPresented: $showBodyTracking) { BodyMetricsView() }   // backlog wave 1; BodyTrackingView opens from its Photos tile
            .task {
                viewModel.loadAll(context: modelContext)
                bodySignals = await WellnessCorrelationEngine.analyzeToday(context: modelContext)
            }
        }
    }
}
