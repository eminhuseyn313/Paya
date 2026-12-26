import SwiftUI
import SwiftData
import Charts

// MARK: - Condition insights: Health-tab summary card + detail sheet
//
// One card (not ten). It shows the single most important finding, or how close the
// nearest analysis is to having enough data, and opens a sheet with all ten analyses.
// Every insight shows its sample size, p / CI and a plain confidence label, says
// "association, not proof", and where it touches symptoms or medication it says to
// discuss it with a clinician. Nothing here changes a score, alert or dose.

struct ConditionInsightsCard: View {
    @Environment(AppState.self) private var appState
    @Environment(\.modelContext) private var modelContext
    @State private var store = ConditionInsightsStore.shared
    @State private var showDetail = false

    private func tint(_ t: CITone) -> Color {
        switch t {
        case .info: return Pulse.ai
        case .positive: return Pulse.positive
        case .caution: return Pulse.warning
        }
    }

    var body: some View {
        Button {
            Haptics.light()
            showDetail = true
        } label: {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    Image(systemName: "stethoscope").foregroundColor(Pulse.vitals)
                    Text("Condition insights")
                        .font(.pulse(size: 13, weight: .bold)).foregroundColor(Pulse.vitalsText)
                        .textCase(.uppercase)
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.pulse(.caption)).foregroundColor(Pulse.textTertiary)
                }
                content
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .frame(minHeight: 44)
            .payaCard(padding: 14)
        }
        .buttonStyle(PulsePress())
        .sheet(isPresented: $showDetail) {
            ConditionInsightsSheet(store: store, sexRaw: appState.profile.sexRaw)
        }
        .task {
            await store.refresh(context: modelContext, sexRaw: appState.profile.sexRaw)
        }
    }

    @ViewBuilder
    private var content: some View {
        if let s = store.snapshot {
            if let h = s.headline {
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: h.kind.icon).foregroundColor(tint(h.tone)).font(.pulse(.bodySm))
                    VStack(alignment: .leading, spacing: 4) {
                        Text(verbatim: h.headline)
                            .font(.pulse(size: 15, weight: .semibold))
                            .foregroundColor(Pulse.textPrimary)
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)
                        if let c = h.confidence {
                            Text(verbatim: c)
                                .font(.pulse(.caption)).foregroundColor(Pulse.textTertiary)
                                .multilineTextAlignment(.leading)
                        }
                        if h.discuss {
                            Text(verbatim: CIFmt.discussLine)
                                .font(.pulse(.caption)).foregroundColor(Pulse.warning)
                        }
                    }
                }
            } else if let c = s.closestToReady, case .collecting(let have, let need, _) = c.status {
                VStack(alignment: .leading, spacing: 6) {
                    Text(verbatim: c.kind.title)
                        .font(.pulse(size: 15, weight: .semibold)).foregroundColor(Pulse.textPrimary)
                    Text(verbatim: c.headline)
                        .font(.pulse(.caption)).foregroundColor(Pulse.textSecondary)
                    ProgressView(value: Double(min(have, need)), total: Double(max(need, 1))).tint(Pulse.vitals)
                    Text("Paya checks 10 flare and treatment patterns once there is enough of your own data.")
                        .font(.pulse(.caption)).foregroundColor(Pulse.textTertiary)
                }
            } else {
                Text("No clear patterns yet. Keep logging - Paya looks for links between sleep, medication timing, weather, food, load and your flares.")
                    .font(.pulse(.caption)).foregroundColor(Pulse.textSecondary)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
        } else {
            Text("Looking for patterns in your flare data...")
                .font(.pulse(.caption)).foregroundColor(Pulse.textSecondary)
        }
    }
}

// MARK: - Detail sheet

struct ConditionInsightsSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    let store: ConditionInsightsStore
    let sexRaw: String

    @State private var startedExperiments: Set<String> = []
    @State private var illnessCount = 0

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    if let s = store.snapshot {
                        // Findings only; anything still collecting data is a single row (brief rule 7).
                        ForEach(CIKind.allCases) { kind in
                            let ready = s.items(for: kind).filter { if case .collecting = $0.status { return false } else { return true } }
                            if !ready.isEmpty || kind == .illness { section(kind, items: ready) }
                        }
                        let waiting = CIKind.allCases.flatMap { s.items(for: $0) }.filter { if case .collecting = $0.status { return true } else { return false } }.count
                        if waiting > 0 {
                            HStack(spacing: 12) {
                                Image(systemName: "hourglass").foregroundColor(Pulse.textSecondary)
                                Text(verbatim: Tr.f("%lld studies in progress", waiting))
                                    .font(.pulse(size: 15, weight: .semibold)).foregroundColor(Pulse.textPrimary)
                                Spacer()
                            }
                            .frame(minHeight: 44)
                            .pulseSurface()
                        }
                    } else {
                        ProgressView().padding(.top, 40)
                    }
                    Text("These are patterns in your own data. They show association, not proof of cause, and they are not a diagnosis. Wearable and self-reported numbers are approximate. Never change a medication or dose because of this page.")
                        .font(.pulse(.caption)).foregroundColor(Pulse.textTertiary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 8)
                }
                .padding(16)
            }
            .background(Pulse.canvasFallback.ignoresSafeArea())
            .navigationTitle("Condition insights")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(Tr.t("Close")) { Haptics.light(); dismiss() }
                        .frame(minHeight: 44)
                }
            }
            .onAppear { illnessCount = ConditionInsightsStore.illnessDayCount(context: modelContext) }
        }
    }

    // MARK: Section

    private func section(_ kind: CIKind, items: [CIItem]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: kind.icon).foregroundColor(Pulse.vitals)
                Text(verbatim: kind.title).font(.pulse(size: 15, weight: .semibold)).foregroundColor(Pulse.textPrimary)
                Spacer()
            }
            ForEach(items) { item in row(item) }
            if kind == .illness { illnessControls }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .payaCard(padding: 14)
    }

    @ViewBuilder
    private func row(_ item: CIItem) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            if case .collecting(let have, let need, _) = item.status {
                Text(verbatim: item.headline).font(.pulse(.caption)).foregroundColor(Pulse.textPrimary)
                ProgressView(value: Double(min(have, need)), total: Double(max(need, 1))).tint(Pulse.vitals)
                if let d = item.detail {
                    Text(verbatim: d).font(.pulse(.caption)).foregroundColor(Pulse.textTertiary)
                }
            } else {
                Text(verbatim: item.headline)
                    .font(.pulse(.caption))
                    .foregroundColor(item.tone == .caution ? Pulse.warning : (item.tone == .positive ? Pulse.positive : Pulse.textPrimary))
                    .fixedSize(horizontal: false, vertical: true)
                if let d = item.detail {
                    Text(verbatim: d).font(.pulse(.caption)).foregroundColor(Pulse.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if let spark = item.spark, spark.count >= 3 { sparkline(spark) }
                if let a = item.advice {
                    Text(verbatim: a).font(.pulse(.caption)).foregroundColor(Pulse.positive)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if item.discuss {
                    Text(verbatim: CIFmt.discussLine)
                        .font(.pulse(.caption)).foregroundColor(Pulse.warning)
                }
                if let e = item.experiment { experimentButton(item, e) }
                HStack(spacing: 6) {
                    if let c = item.confidence {
                        Text(verbatim: c)
                            .font(.pulse(size: 13, weight: .bold)).foregroundColor(Pulse.aiText)
                            .padding(.horizontal, 8).padding(.vertical, 3)
                            .background(Pulse.ai.opacity(0.14)).clipShape(Capsule())
                    }
                }
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Pulse.surfaceElevatedFallback)
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    private func sparkline(_ v: [Double]) -> some View {
        Chart(Array(v.enumerated()), id: \.offset) { i, y in
            LineMark(x: .value("Day", i), y: .value("Minutes", y)).foregroundStyle(Pulse.vitals)
            PointMark(x: .value("Day", i), y: .value("Minutes", y)).foregroundStyle(Pulse.vitals).symbolSize(14)
        }
        .chartXAxis(.hidden)
        .chartYScale(domain: .automatic(includesZero: true))
        .frame(height: 70)
    }

    private func experimentButton(_ item: CIItem, _ e: CIExperiment) -> some View {
        let started = startedExperiments.contains(item.id)
        return Button {
            Haptics.success()
            ConditionInsightsStore.startExperiment(e, context: modelContext)
            startedExperiments.insert(item.id)
        } label: {
            HStack(spacing: 6) {
                Image(systemName: started ? "checkmark.circle.fill" : "flask.fill")
                Text(verbatim: started ? Tr.t("Experiment started") : e.title)
                    .font(.pulse(.caption))
            }
            .foregroundColor(started ? Pulse.positive : Pulse.textPrimary)
            .padding(.horizontal, 12)
            .frame(minHeight: 44)
            .background(Pulse.ai.opacity(0.16))
            .clipShape(Capsule())
        }
        .buttonStyle(PulsePress())
        .disabled(started)
    }

    // MARK: Illness logging

    private var illnessControls: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Have a cold, flu or other infection? Mark it so those days are left out of Paya's other pattern checks.")
                .font(.pulse(.caption)).foregroundColor(Pulse.textTertiary)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 8) {
                illnessButton(Tr.t("Unwell today"), icon: "thermometer.medium") { mark(true, 1) }
                illnessButton(Tr.t("Last 3 days"), icon: "calendar") { mark(true, 3) }
                if illnessCount > 0 {
                    illnessButton(Tr.t("Clear marks"), icon: "xmark.circle") { mark(false, ConditionDataGatherer.windowDays) }
                }
            }
            if illnessCount > 0 {
                Text(verbatim: Tr.f("%lld days marked as illness", illnessCount))
                    .font(.pulse(.caption)).foregroundColor(Pulse.textTertiary)
            }
        }
    }

    private func illnessButton(_ title: String, icon: String, action: @escaping () -> Void) -> some View {
        Button {
            Haptics.light()
            action()
        } label: {
            HStack(spacing: 4) {
                Image(systemName: icon).font(.pulse(.caption))
                Text(verbatim: title).font(.pulse(.caption))
            }
            .foregroundColor(Pulse.textPrimary)
            .padding(.horizontal, 10)
            .frame(minHeight: 44)
            .background(Pulse.vitals.opacity(0.16))
            .clipShape(Capsule())
        }
        .buttonStyle(PulsePress())
    }

    private func mark(_ on: Bool, _ days: Int) {
        ConditionInsightsStore.setIllness(on, days: days, context: modelContext)
        illnessCount = ConditionInsightsStore.illnessDayCount(context: modelContext)
        Task { await store.refresh(context: modelContext, sexRaw: sexRaw, force: true) }
    }
}
