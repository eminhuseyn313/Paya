import SwiftUI
import SwiftData

// MARK: - Gym extras: one Progress-tab card + detail sheet
//
// Seven further Gym-brain insights behind ONE card (deficit guard, protein, fatigue
// drift, caffeine, soreness-gated retraining, rest vs rep drop-off, time of day).
// The card shows the single most important confirmed finding, or a "collecting data"
// summary; the sheet lists every analysis with its sample size, a plain confidence
// label, the research it rests on, and any "try it for a week" experiment.
// Everything is an association in the user's own data, never proof of cause.

struct GymExtrasCard: View {
    @Environment(AppState.self) private var appState
    @Environment(\.modelContext) private var modelContext
    let sessionCount: Int
    @State private var store = GymExtrasStore.shared
    @State private var showDetail = false

    var body: some View {
        Button {
            Haptics.light()
            showDetail = true
        } label: {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    Image(systemName: "sparkle.magnifyingglass").foregroundColor(Pulse.ai)
                    Text("Gym extras")
                        .font(.pulse(size: 13, weight: .bold)).foregroundColor(Pulse.aiText)
                        .textCase(.uppercase)
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.pulse(size: 13, weight: .semibold)).foregroundColor(Pulse.textTertiary)
                }
                content
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .frame(minHeight: 44)
            .payaCard(padding: 14)
        }
        .buttonStyle(PulsePress())
        .sheet(isPresented: $showDetail) {
            GymExtrasDetailSheet(store: store)
        }
        .task(id: sessionCount) {
            await store.refresh(context: modelContext, profile: appState.profile, force: true)
        }
    }

    @ViewBuilder
    private var content: some View {
        if let s = store.snapshot {
            if let top = store.topFinding {
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: top.kind.icon).foregroundColor(Pulse.warning).font(.pulse(.bodySm))
                    VStack(alignment: .leading, spacing: 4) {
                        Text(verbatim: top.headline)
                            .font(.pulse(size: 15, weight: .semibold))
                            .foregroundColor(Pulse.textPrimary)
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)
                        Text(verbatim: Tr.f("%lld %@ · %@", top.n, top.nUnit, top.confidence))
                            .font(.pulse(.caption)).foregroundColor(Pulse.textTertiary)
                        if store.findingCount > 1 {
                            Text(verbatim: Tr.f("+%lld more in the details", store.findingCount - 1))
                                .font(.pulse(.caption)).foregroundColor(Pulse.aiText)
                        }
                    }
                }
            } else {
                VStack(alignment: .leading, spacing: 4) {
                    Text(verbatim: Tr.f("%lld of %lld insights are still collecting data", store.collectingCount, s.insights.count))
                        .font(.pulse(size: 15, weight: .semibold)).foregroundColor(Pulse.textPrimary)
                    Text("Deficit, protein, fatigue, caffeine, soreness, rest and time of day - each switches on when your own data is enough to say something reliable.")
                        .font(.pulse(.caption)).foregroundColor(Pulse.textTertiary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        } else {
            Text("Looking for patterns in your training...")
                .font(.pulse(.caption)).foregroundColor(Pulse.textSecondary)
        }
    }
}

// MARK: - Detail sheet

struct GymExtrasDetailSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    let store: GymExtrasStore
    @State private var startedExperiments: Set<String> = []

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    if let s = store.snapshot {
                        ForEach(s.insights) { insight in
                            section(insight)
                        }
                    } else {
                        ProgressView().padding(.top, 40)
                    }
                    Text("These are patterns in your own data. They show association, not proof of cause, and only appear when the sample is large enough and the pattern repeats.")
                        .font(.pulse(.caption)).foregroundColor(Pulse.textTertiary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 8)
                }
                .padding(16)
            }
            .background(Pulse.canvasFallback.ignoresSafeArea())
            .navigationTitle("Gym extras")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { Haptics.light(); dismiss() }
                        .frame(minHeight: 44)
                }
            }
        }
    }

    // MARK: One insight

    private func tint(_ i: GymExtraInsight) -> Color {
        switch i.status {
        case .finding: return Pulse.warning
        case .noEffect: return Pulse.positive
        case .collecting, .notTracked: return Pulse.textTertiary
        }
    }

    @ViewBuilder
    private func section(_ i: GymExtraInsight) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: i.kind.icon).foregroundColor(tint(i))
                Text(verbatim: i.kind.title)
                    .font(.pulse(size: 15, weight: .semibold)).foregroundColor(Pulse.textPrimary)
                Spacer()
                if i.n > 0 {
                    Text(verbatim: Tr.f("n = %lld", i.n)).font(.pulse(.caption)).foregroundColor(Pulse.textTertiary)
                }
            }

            switch i.status {
            case .collecting(let have, let need, _):
                VStack(alignment: .leading, spacing: 6) {
                    Text(verbatim: i.headline)
                        .font(.pulse(size: 13, weight: .semibold)).foregroundColor(Pulse.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                    ProgressView(value: Double(min(have, need)), total: Double(max(need, 1))).tint(Pulse.ai)
                }
            case .notTracked:
                Label("Not tracked yet", systemImage: "clock.badge.questionmark")
                    .font(.pulse(size: 13, weight: .semibold)).foregroundColor(Pulse.textSecondary)
                Text(verbatim: i.headline)
                    .font(.pulse(.caption)).foregroundColor(Pulse.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            case .noEffect:
                Text(verbatim: i.headline)
                    .font(.pulse(.caption)).foregroundColor(Pulse.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                if let d = i.detail { detailLine(d) }
                Text(verbatim: Tr.f("Tested, no reliable link - %lld %@", i.n, i.nUnit))
                    .font(.pulse(.caption)).foregroundColor(Pulse.textTertiary)
            case .finding:
                Text(verbatim: i.headline)
                    .font(.pulse(size: 13, weight: .semibold)).foregroundColor(Pulse.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                if let d = i.detail { detailLine(d) }
                ForEach(i.lines, id: \.self) { line in
                    Text(verbatim: line).font(.pulse(.caption)).foregroundColor(Pulse.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if let s = i.suggestion {
                    Text(verbatim: Tr.f("Try: %@", s))
                        .font(.pulse(.caption)).foregroundColor(Pulse.positive)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Text(verbatim: Tr.f("%lld %@ · %@", i.n, i.nUnit, i.confidence))
                    .font(.pulse(.caption)).foregroundColor(Pulse.textTertiary)
                if let exp = i.experiment { experimentButton(i, exp) }
            }

            if !i.evidence.isEmpty {
                Text(verbatim: i.evidence)
                    .font(.pulse(.caption)).foregroundColor(Pulse.textTertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .payaCard(padding: 14)
    }

    private func detailLine(_ text: String) -> some View {
        Text(verbatim: text).font(.pulse(.caption)).foregroundColor(Pulse.textSecondary)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func experimentButton(_ i: GymExtraInsight, _ exp: GymExperimentOffer) -> some View {
        let started = startedExperiments.contains(i.id)
        return Button {
            guard !started else { return }
            startedExperiments.insert(i.id)
            Haptics.success()
            ExperimentStore.add(title: exp.title,
                                metric: ExperimentMetric(rawValue: exp.metricRaw) ?? .sleepHours,
                                startDate: .now, notes: exp.notes, context: modelContext)
        } label: {
            Label(started ? "Experiment started" : "Try it for a week",
                  systemImage: started ? "checkmark.circle.fill" : "flask.fill")
                .font(.pulse(size: 13, weight: .semibold))
                .foregroundColor(started ? Pulse.positive : Pulse.ai)
                .padding(.horizontal, 12)
                .frame(minHeight: 44)
        }
        .buttonStyle(PulsePress())
    }
}
