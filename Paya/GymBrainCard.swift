import SwiftUI
import SwiftData
import Charts

// MARK: - Gym brain: Progress-tab summary card + detail sheet
//
// One card (not four) on the Progress tab. It shows the single best insight, or a
// "collecting data" progress state, and opens a sheet with the four analyses:
// Performance Index, recovery -> performance, why a lift stalled, pain patterns.
// Every insight shows its sample size and a plain confidence label. Everything is
// an association in the user's own data, never proof of cause.

struct GymBrainSummaryCard: View {
    @Environment(AppState.self) private var appState
    @Environment(\.modelContext) private var modelContext
    let sessionCount: Int
    @State private var store = GymBrainStore.shared
    @State private var showDetail = false

    private func tint(_ t: GymBrainStore.Tone) -> Color {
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
                    Image(systemName: "brain.head.profile").foregroundColor(Pulse.ai)
                    Text("Gym brain")
                        .font(.pulse(size: 13, weight: .bold)).foregroundColor(Pulse.aiText)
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
            GymBrainDetailSheet(store: store)
        }
        .task(id: sessionCount) {
            await store.refresh(context: modelContext, profile: appState.profile, force: true)
        }
    }

    @ViewBuilder
    private var content: some View {
        if let s = store.snapshot {
            if let h = store.headline {
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: h.icon).foregroundColor(tint(h.tone)).font(.pulse(.bodySm))
                    VStack(alignment: .leading, spacing: 4) {
                        Text(verbatim: h.text)
                            .font(.pulse(size: 15, weight: .semibold))
                            .foregroundColor(Pulse.textPrimary)
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)
                        Text(verbatim: h.detail)
                            .font(.pulse(.caption)).foregroundColor(Pulse.textTertiary)
                    }
                }
            } else if case .collecting(let have, let need) = s.pi.state {
                collectingRow(have: have, need: need)
            } else {
                Text("No clear patterns yet. Keep logging - Gym brain looks for links between recovery, food, pain and your lifts.")
                    .font(.pulse(.caption)).foregroundColor(Pulse.textSecondary)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
        } else {
            Text("Looking for patterns in your training...")
                .font(.pulse(.caption)).foregroundColor(Pulse.textSecondary)
        }
    }

    private func collectingRow(have: Int, need: Int) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(verbatim: Tr.f("Collecting data (%lld of %lld sessions)", have, need))
                .font(.pulse(size: 15, weight: .semibold)).foregroundColor(Pulse.textPrimary)
            ProgressView(value: Double(min(have, need)), total: Double(need))
                .tint(Pulse.ai)
            Text("Needs about 4 weeks of training to learn what moves your lifts.")
                .font(.pulse(.caption)).foregroundColor(Pulse.textTertiary)
        }
    }
}

// MARK: - Detail sheet

struct GymBrainDetailSheet: View {
    @Environment(\.dismiss) private var dismiss
    let store: GymBrainStore

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    if let s = store.snapshot {
                        piSection(s)
                        recoverySection(s)
                        plateauSection(s)
                        painSection(s)
                    } else {
                        TimedSpinner()
                    }
                    Text("These are patterns in your own data. They show association, not proof of cause.")
                        .font(.pulse(.caption)).foregroundColor(Pulse.textTertiary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 8)
                }
                .padding(16)
            }
            .background(Pulse.canvasFallback.ignoresSafeArea())
            .navigationTitle("Gym brain")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(Tr.t("Close")) { Haptics.light(); dismiss() }
                        .frame(minHeight: 44)
                }
            }
        }
    }

    // MARK: Shared bits

    private func header(_ icon: String, _ color: Color, _ title: LocalizedStringKey, n: Int? = nil) -> some View {
        HStack(spacing: 8) {
            Image(systemName: icon).foregroundColor(color)
            Text(title).font(.pulse(size: 15, weight: .semibold)).foregroundColor(Pulse.textPrimary)
            Spacer()
            if let n { Text(verbatim: Tr.f("n = %lld", n)).font(.pulse(.caption)).foregroundColor(Pulse.textTertiary) }
        }
    }

    private func collecting(_ have: Int, _ need: Int) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(verbatim: Tr.f("Collecting data (%lld of %lld sessions)", have, need))
                .font(.pulse(.caption)).foregroundColor(Pulse.textPrimary)
            ProgressView(value: Double(min(have, need)), total: Double(max(need, 1))).tint(Pulse.ai)
        }
    }

    private func insightRow(_ text: String, detail: String, color: Color = Pulse.textPrimary) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(verbatim: text).font(.pulse(.caption)).foregroundColor(Pulse.text(on: color))
                .fixedSize(horizontal: false, vertical: true)
            Text(verbatim: detail).font(.pulse(.caption)).foregroundColor(Pulse.textTertiary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: 0. Performance Index

    @ViewBuilder
    private func piSection(_ s: GymBrainStore.Snapshot) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            header("gauge.with.dots.needle.67percent", Pulse.positive, "Performance Index", n: s.pi.n)
            Text("How each session compares with your own recent norm (100 = typical for you), from estimated one-rep max adjusted for effort.")
                .font(.pulse(.caption)).foregroundColor(Pulse.textTertiary)
            switch s.pi.state {
            case .collecting(let have, let need):
                collecting(have, need)
            case .ready:
                if let last = s.pi.sessions.last {
                    let pct = Int(last.percent.rounded())
                    Text(verbatim: pct >= 0 ? Tr.f("Last session: +%lld%% vs your norm", pct) : Tr.f("Last session: %lld%% vs your norm", pct))
                        .font(.pulse(.caption))
                        .foregroundColor(pct >= 0 ? Pulse.positive : Pulse.warning)
                }
                Chart(s.pi.sessions.suffix(30)) { p in
                    LineMark(x: .value("Date", p.date), y: .value("PI", p.pi * 100))
                        .foregroundStyle(Pulse.positive)
                    PointMark(x: .value("Date", p.date), y: .value("PI", p.pi * 100))
                        .foregroundStyle(Pulse.positive).symbolSize(18)
                    RuleMark(y: .value("Norm", 100)).foregroundStyle(Pulse.textTertiary)
                        .lineStyle(StrokeStyle(lineWidth: 0.5, dash: [3]))
                }
                .chartYScale(domain: .automatic(includesZero: false))
                .frame(height: 110)
            }
        }
        .payaCard(padding: 14)
    }

    // MARK: 1. Recovery -> performance

    @ViewBuilder
    private func recoverySection(_ s: GymBrainStore.Snapshot) -> some View {
        let r = s.recovery
        VStack(alignment: .leading, spacing: 10) {
            header("waveform.path.ecg", Pulse.ai, "Recovery and your lifts", n: r.n > 0 ? r.n : nil)
            switch r.state {
            case .collecting(let have, let need):
                collecting(have, need)
            case .needsMoreRecoveryData(let have):
                Text(verbatim: Tr.f("Collecting data (%lld of %lld sessions with recovery data)", have, RecoveryPerformanceEngine.minPerArm * 2))
                    .font(.pulse(.caption)).foregroundColor(Pulse.textSecondary)
            case .ready:
                if r.surfaced.isEmpty {
                    Text("No recovery signal predicts your lifting reliably yet. That is common - it often means your performance is steady across normal recovery swings.")
                        .font(.pulse(.caption)).foregroundColor(Pulse.textSecondary)
                }
                ForEach(r.surfaced) { f in
                    insightRow(f.message,
                               detail: Tr.f("%@ - %lld sessions - %@", f.context.label, f.n, f.confidence),
                               color: Pulse.textPrimary)
                }
                if let note = r.sleepProbeNote {
                    insightRow(note, detail: Tr.t("Tested, no reliable link"), color: Pulse.textSecondary)
                }
                let nulls = r.noEffect.map { $0.context.label }
                if !nulls.isEmpty {
                    Text(verbatim: Tr.f("No reliable link found for: %@.", nulls.joined(separator: ", ")))
                        .font(.pulse(.caption)).foregroundColor(Pulse.textTertiary)
                }
                if !r.weightSuggestions.isEmpty { weightsBlock(r.weightSuggestions) }
            }
        }
        .payaCard(padding: 14)
    }

    private func weightsBlock(_ w: [RecoveryPerformanceEngine.WeightSuggestion]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Suggested recovery weighting for you")
                .font(.pulse(.caption)).foregroundColor(Pulse.textSecondary)
            ForEach(w) { row in
                HStack {
                    Text(verbatim: Tr.t(row.component)).font(.pulse(.caption)).foregroundColor(Pulse.textPrimary)
                    Spacer()
                    Text(verbatim: "\(row.currentPct)% > \(row.suggestedPct)%")
                        .font(.pulse(.caption).monospacedDigit())
                        .foregroundColor(row.suggestedPct > row.currentPct ? Pulse.positive
                                         : (row.suggestedPct < row.currentPct ? Pulse.warning : Pulse.textTertiary))
                }
            }
            Text("Suggestion only. Your recovery score is not changed.")
                .font(.pulse(.caption)).foregroundColor(Pulse.textTertiary)
        }
        .padding(10)
        .background(Pulse.surfaceElevatedFallback)
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    // MARK: 2. Plateau why

    @ViewBuilder
    private func plateauSection(_ s: GymBrainStore.Snapshot) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            header("arrow.trianglehead.2.clockwise", Pulse.warning, "Why a lift stalled")
            if s.plateau.isEmpty {
                Text("No stalled lifts right now. If one stalls for 3 sessions, the most likely causes appear here with a fix.")
                    .font(.pulse(.caption)).foregroundColor(Pulse.textSecondary)
            }
            ForEach(s.plateau) { d in
                VStack(alignment: .leading, spacing: 6) {
                    Text(verbatim: d.exerciseName).font(.pulse(size: 13, weight: .bold)).foregroundColor(Pulse.textPrimary)
                    if d.causes.isEmpty {
                        Text("Nothing obvious in your food, volume, recovery or effort data. A variation of the same movement for a few weeks is the usual next step.")
                            .font(.pulse(.caption)).foregroundColor(Pulse.textSecondary)
                    } else {
                        Text("Most likely causes, in order")
                            .font(.pulse(.caption)).foregroundColor(Pulse.textTertiary)
                            .textCase(.uppercase)
                    }
                    ForEach(Array(d.causes.enumerated()), id: \.element.id) { idx, c in
                        VStack(alignment: .leading, spacing: 3) {
                            Text(verbatim: "\(idx + 1). \(c.title)")
                                .font(.pulse(.caption)).foregroundColor(Pulse.warning)
                            Text(verbatim: c.evidence).font(.pulse(.caption)).foregroundColor(Pulse.textSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                            Text(verbatim: Tr.f("Try: %@", c.fix)).font(.pulse(.caption)).foregroundColor(Pulse.positive)
                                .fixedSize(horizontal: false, vertical: true)
                            Text(verbatim: Tr.f("%lld %@ · %@", c.n, Tr.t(c.nUnit), d.confidence))
                                .font(.pulse(.caption)).foregroundColor(Pulse.textTertiary)
                        }
                    }
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Pulse.surfaceElevatedFallback)
                .clipShape(RoundedRectangle(cornerRadius: 12))
            }
        }
        .payaCard(padding: 14)
    }

    // MARK: 3. Pain attribution

    @ViewBuilder
    private func painSection(_ s: GymBrainStore.Snapshot) -> some View {
        let p = s.pain
        VStack(alignment: .leading, spacing: 10) {
            header("cross.case.fill", Pulse.vitals, "Pain patterns", n: p.painEventCount > 0 ? p.painEventCount : nil)
            switch p.state {
            case .noPainLogged:
                Text("No pain logged. If you log pain after training, Gym brain checks which exercise it tends to follow.")   // Jan 2 2027: not only joints
                    .font(.pulse(.caption)).foregroundColor(Pulse.textSecondary)
            case .collecting(let best):
                Text(verbatim: Tr.f("Collecting data (%lld of %lld sessions of the same exercise)", best, PainAttributionEngine.minExposures))
                    .font(.pulse(.caption)).foregroundColor(Pulse.textSecondary)
            case .ready:
                ForEach(p.findings.prefix(3)) { f in
                    VStack(alignment: .leading, spacing: 5) {
                        Text(verbatim: f.message).font(.pulse(.caption)).foregroundColor(Pulse.textPrimary)
                            .fixedSize(horizontal: false, vertical: true)
                        if let sub = f.substitute {
                            Text(verbatim: Tr.f("Consider swapping for: %@ - it loads the %@ differently.", sub, f.region.label))
                                .font(.pulse(.caption)).foregroundColor(Pulse.positive)
                        } else {
                            Text("Consider a lower-load variation of this movement.")
                                .font(.pulse(.caption)).foregroundColor(Pulse.positive)
                        }
                        Text(verbatim: Tr.f("%lld sessions · %@", f.exposures, f.confidence))
                            .font(.pulse(.caption)).foregroundColor(Pulse.textTertiary)
                    }
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Pulse.surfaceElevatedFallback)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                }
                Text("Rule of thumb: mild pain during training is only acceptable if it has settled by the next morning. If it has not, back off that movement.")
                    .font(.pulse(.caption)).foregroundColor(Pulse.textSecondary)
                Text("Pain that lingers or wakes you at night is worth a chat with your doctor or coach.")
                    .font(.pulse(.caption)).foregroundColor(Pulse.warning)
            }
            Text("Based on your joint-pain and symptom logs (soreness from training is ignored). Left and right sides are not recorded, so the match is by timing only.")
                .font(.pulse(.caption)).foregroundColor(Pulse.textTertiary)
        }
        .payaCard(padding: 14)
    }
}
