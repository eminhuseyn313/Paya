import SwiftUI
import SwiftData

// MARK: - Sleep & lifestyle: Home summary card + detail sheet
//
// One summary card (not nine) in Home's "More for today". It shows the single most useful
// line (an alcohol recovery expectation, a short-night snack plan, a scale-noise note, a
// training load suggestion, or the strongest confirmed pattern) plus the three composite
// scores, and opens a sheet with all nine insights. Every insight shows its n, a plain-language
// confidence label, and says it is an association in your own data, not proof of cause.

struct LifestyleInsightsCard: View {
    @Environment(AppState.self) private var appState
    @Environment(\.modelContext) private var modelContext
    @State private var store = LifestyleInsightsStore.shared
    @State private var showDetail = false

    var body: some View {
        Button {
            Haptics.light()
            showDetail = true
        } label: {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 8) {
                    Image(systemName: "moon.zzz.fill").foregroundColor(Pulse.ai)
                    Text("Sleep & lifestyle")
                        .font(.pulse(size: 13, weight: .bold)).foregroundColor(Pulse.aiText)
                        .textCase(.uppercase)
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.pulse(.caption)).foregroundColor(Pulse.textTertiary)
                }
                content
                if let s = store.snapshot {
                    HStack(spacing: 8) {
                        ScoreChip(title: "Fuel", value: s.fuel.value, suffix: "")
                        ScoreChip(title: "Sleep debt", value: s.sleepDebt.value, suffix: "%")
                        ScoreChip(title: "Habits", value: s.habit.value, suffix: "")
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .frame(minHeight: 44)
            .payaCard(padding: 14)
        }
        .buttonStyle(PulsePress())
        .sheet(isPresented: $showDetail) {
            LifestyleInsightsSheet(store: store)
        }
        .task {
            await store.refresh(context: modelContext, profile: appState.profile)
        }
    }

    @ViewBuilder
    private var content: some View {
        if let s = store.snapshot {
            if let h = store.headline {
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: h.icon)
                        .foregroundColor(h.caution ? Pulse.warning : Pulse.ai).font(.pulse(.bodySm))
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
            } else {
                VStack(alignment: .leading, spacing: 6) {
                    Text(verbatim: Tr.f("Collecting data (%lld of %lld days)", min(s.spanDays, 28), 28))
                        .font(.pulse(size: 15, weight: .semibold)).foregroundColor(Pulse.textPrimary)
                    ProgressView(value: Double(min(s.spanDays, 28)), total: 28).tint(Pulse.ai)
                    Text("Nine sleep and lifestyle questions are tested on your own logs. Patterns start to appear after a few weeks.")
                        .font(.pulse(.caption)).foregroundColor(Pulse.textTertiary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        } else {
            Text("Looking for patterns in your sleep and routine...")
                .font(.pulse(.caption)).foregroundColor(Pulse.textSecondary)
        }
    }
}

private struct ScoreChip: View {
    let title: LocalizedStringKey
    let value: Int?
    let suffix: String

    var body: some View {
        VStack(spacing: 2) {
            Text(verbatim: value.map { "\($0)\(suffix)" } ?? "-")
                .font(.system(.headline, design: .rounded).monospacedDigit())
                .foregroundColor(value.map(scoreColor) ?? Pulse.textTertiary)
            Text(title).font(.pulse(.caption)).foregroundColor(Pulse.textTertiary)
                .lineLimit(1).minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
        .background(Pulse.surfaceElevatedFallback)
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }
}

private func scoreColor(_ v: Int) -> Color {
    v >= 75 ? Pulse.positive : (v >= 50 ? Pulse.warning : Pulse.hydration)
}

// MARK: - Detail sheet

struct LifestyleInsightsSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(AppState.self) private var appState
    @Environment(\.modelContext) private var modelContext
    let store: LifestyleInsightsStore
    @State private var openScore: ScoreKind?
    @State private var started: Set<String> = []

    enum ScoreKind: String { case fuel, sleepDebt, habit }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    if let s = store.snapshot {
                        scores(s)
                        // Only findings that passed the bar get a card. Everything still collecting
                        // data is one row; sources and method sit behind "How it works".
                        ForEach(order(s.insights).filter { if case .surfaced = $0.state { return true } else { return false } }) { ins in
                            InsightCard(insight: ins, snapshot: s, started: $started)
                        }
                        let waiting = s.insights.filter { if case .collecting = $0.state { return true } else { return false } }.count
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
                        DisclosureGroup {
                            VStack(alignment: .leading, spacing: 8) {
                                ForEach(s.insights) { ins in
                                    Text(verbatim: Tr.f("Association, not cause. Source: %@", ins.kind.source))
                                        .font(.pulse(size: 13)).foregroundColor(Pulse.textSecondary)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                            }
                            .padding(.top, 6)
                        } label: {
                            Text(verbatim: Tr.t("How it works and sources"))
                                .font(.pulse(size: 15, weight: .semibold)).foregroundColor(Pulse.textPrimary)
                        }
                        .pulseSurface()
                    } else {
                        ProgressView().padding(.top, 40)
                    }
                    Text("These are patterns in your own data. They show association, not proof of cause. Nothing here changes your readiness score, calorie targets or plan.")
                        .font(.pulse(.caption)).foregroundColor(Pulse.textTertiary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 8)
                }
                .padding(16)
            }
            .background(Pulse.canvasFallback.ignoresSafeArea())
            .navigationTitle("Sleep & lifestyle")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(Tr.t("Close")) { Haptics.light(); dismiss() }
                        .frame(minHeight: 44)
                }
            }
            .task { markRunning() }
        }
    }

    private func order(_ list: [LifestyleInsight]) -> [LifestyleInsight] {
        func rank(_ i: LifestyleInsight) -> Int {
            switch i.state {
            case .surfaced: return 0
            case .noEffect: return 1
            case .collecting: return 2
            case .notApplicable: return 3
            }
        }
        return list.sorted { a, b in
            rank(a) != rank(b) ? rank(a) < rank(b) : a.magnitude > b.magnitude
        }
    }

    private func markRunning() {
        for e in ExperimentStore.active(context: modelContext) { started.insert(e.title) }
    }

    // MARK: Scores

    @ViewBuilder
    private func scores(_ s: LifestyleSnapshot) -> some View {
        VStack(spacing: 10) {
            HStack(spacing: 8) {
                scoreTile(.fuel, "Fuel score", s.fuel, suffix: "")
                scoreTile(.sleepDebt, "Sleep-Debt Impact", s.sleepDebt, suffix: "%")
                scoreTile(.habit, "Habit Momentum", s.habit, suffix: "")
            }
            if let open = openScore {
                let sc = open == .fuel ? s.fuel : (open == .sleepDebt ? s.sleepDebt : s.habit)
                scoreDetail(open, sc)
            }
        }
    }

    private func scoreTile(_ kind: ScoreKind, _ title: LocalizedStringKey, _ sc: LifestyleScore, suffix: String) -> some View {
        Button {
            Haptics.select()
            withAnimation(Pulse.Motion.standard) { openScore = (openScore == kind) ? nil : kind }
        } label: {
            VStack(spacing: 4) {
                Text(verbatim: sc.value.map { "\($0)\(suffix)" } ?? "-")
                    .font(.system(.title2, design: .rounded).weight(.bold).monospacedDigit())
                    .foregroundColor(sc.value.map(scoreColor) ?? Pulse.textTertiary)
                Text(title)
                    .font(.pulse(.caption)).foregroundColor(Pulse.textSecondary)
                    .multilineTextAlignment(.center)
                    .lineLimit(2).minimumScaleFactor(0.85)
            }
            .frame(maxWidth: .infinity, minHeight: 72)
            .padding(.vertical, 6)
            .payaCard(padding: 6)
            .overlay(
                RoundedRectangle(cornerRadius: 16)
                    .stroke(openScore == kind ? Pulse.ai : Color.clear, lineWidth: 1.5))

.frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
}
        .buttonStyle(PulsePress())
    }

    @ViewBuilder
    private func scoreDetail(_ kind: ScoreKind, _ sc: LifestyleScore) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            switch kind {
            case .fuel:
                Text("Fuel score").font(.pulse(size: 15, weight: .semibold)).foregroundColor(Pulse.textPrimary)
                Text("How well yesterday's eating and drinking set you up to train today (0-100).")
                    .font(.pulse(.caption)).foregroundColor(Pulse.textTertiary)
            case .sleepDebt:
                Text("Sleep-Debt Impact").font(.pulse(size: 15, weight: .semibold)).foregroundColor(Pulse.textPrimary)
                Text("Expected performance today as a % of your normal sessions, learned from your own sleep and lifts.")
                    .font(.pulse(.caption)).foregroundColor(Pulse.textTertiary)
            case .habit:
                Text("Habit Momentum").font(.pulse(size: 15, weight: .semibold)).foregroundColor(Pulse.textPrimary)
                Text("Logging consistency, workouts, bedtime regularity and how fast you restart after a miss (0-100).")
                    .font(.pulse(.caption)).foregroundColor(Pulse.textTertiary)
            }
            ForEach(sc.parts) { p in
                VStack(alignment: .leading, spacing: 3) {
                    HStack {
                        Text(verbatim: Tr.t(p.name)).font(.pulse(.caption)).foregroundColor(Pulse.textPrimary)
                        Spacer()
                        if p.weightPct > 0 {
                            Text(verbatim: "\(p.weightPct)%").font(.pulse(.caption)).foregroundColor(Pulse.textTertiary)
                        }
                    }
                    ProgressView(value: p.fraction).tint(scoreColor(Int(p.fraction * 100)))
                    Text(verbatim: p.detail).font(.pulse(.caption)).foregroundColor(Pulse.textSecondary)
                }
            }
            if let note = sc.note {
                Text(verbatim: note).font(.pulse(.caption)).foregroundColor(sc.modifier < 0 ? Pulse.warning : Pulse.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if kind != .sleepDebt || sc.value != nil {
                Text("Weights are Paya's own estimate, not a published formula.")
                    .font(.pulse(.caption)).foregroundColor(Pulse.textTertiary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .payaCard(padding: 14)
    }
}

// MARK: - One insight

private struct InsightCard: View {
    @Environment(\.modelContext) private var modelContext
    let insight: LifestyleInsight
    let snapshot: LifestyleSnapshot
    @Binding var started: Set<String>
    @State private var drinks = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: insight.kind.icon).foregroundColor(Pulse.ai)
                Text(verbatim: Tr.t(insight.kind.title))
                    .font(.pulse(size: 15, weight: .semibold)).foregroundColor(Pulse.textPrimary)
                Spacer()
                if insight.n > 0, !isCollecting {
                    Text(verbatim: Tr.f("n = %lld", insight.n)).font(.pulse(.caption)).foregroundColor(Pulse.textTertiary)
                }
            }

            if insight.kind == .eveningIntake, case .interpretWithCare(let m) = snapshot.weighIn {
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "scalemass.fill").foregroundColor(Pulse.warning).font(.pulse(.caption))
                    Text(verbatim: m).font(.pulse(.caption)).foregroundColor(Pulse.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(10)
                .background(Pulse.surfaceElevatedFallback)
                .clipShape(RoundedRectangle(cornerRadius: 12))
            }
            if insight.kind == .alcohol, let note = snapshot.alcoholNote {
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "calendar.badge.clock").foregroundColor(Pulse.warning).font(.pulse(.caption))
                    Text(verbatim: note).font(.pulse(.caption)).foregroundColor(Pulse.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(10)
                .background(Pulse.surfaceElevatedFallback)
                .clipShape(RoundedRectangle(cornerRadius: 12))
            }

            switch insight.state {
            case .collecting(let have, let need, let unit):
                VStack(alignment: .leading, spacing: 6) {
                    Text(verbatim: Tr.f("Collecting data (%lld of %lld %@)", have, need, unit))
                        .font(.pulse(.caption)).foregroundColor(Pulse.textPrimary)
                    ProgressView(value: Double(min(have, need)), total: Double(max(need, 1))).tint(Pulse.ai)
                }
            case .notApplicable(let msg):
                Text(verbatim: msg).font(.pulse(.caption)).foregroundColor(Pulse.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            case .noEffect:
                Text("Tested on your data: no reliable link found. That is common, and it means this is not something to chase for now.")
                    .font(.pulse(.caption)).foregroundColor(Pulse.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                if let a = insight.action { actionBlock(a) }
            case .surfaced:
                if let h = insight.headline {
                    Text(verbatim: h).font(.pulse(.caption)).foregroundColor(Pulse.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                ForEach(insight.details, id: \.self) { d in
                    Text(verbatim: d).font(.pulse(.caption)).foregroundColor(Pulse.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Text(verbatim: Tr.f("Based on %lld days or sessions", insight.n))
                    .font(.pulse(size: 13)).foregroundColor(Pulse.textSecondary)
                if let a = insight.action { actionBlock(a) }
            }

            if insight.kind == .alcohol { drinkLogger }

        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .payaCard(padding: 14)
        .onAppear {
            if insight.kind == .alcohol, let log = BehaviorStore.todaysLog(context: modelContext) { drinks = log.alcoholDrinks }
        }
    }

    private var isCollecting: Bool { if case .collecting = insight.state { return true } else { return false } }

    // MARK: Action

    private func actionBlock(_ a: LifestyleAction) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(verbatim: Tr.t(a.title))
                .font(.pulse(.caption)).foregroundColor(Pulse.textTertiary).textCase(.uppercase)
            ForEach(a.lines, id: \.self) { line in
                Text(verbatim: line).font(.pulse(.caption)).foregroundColor(Pulse.positive)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let e = a.experiment {
                let isOn = started.contains(e.title)
                Button {
                    guard !isOn else { return }
                    Haptics.success()
                    started.insert(e.title)
                    ExperimentStore.add(title: e.title, metric: e.metric, startDate: .now, notes: e.notes, context: modelContext)
                } label: {
                    Label(isOn ? Tr.t("Experiment started") : Tr.t("Start this experiment"),
                          systemImage: isOn ? "checkmark.circle.fill" : "flask.fill")
                        .font(.pulse(.caption))
                        .foregroundColor(isOn ? Pulse.positive : Pulse.ai)
                        .frame(minHeight: 44, alignment: .leading)
                }
                .buttonStyle(PulsePress())
                .disabled(isOn)
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Pulse.surfaceElevatedFallback)
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    // MARK: Optional drink count (enables the dose check)

    private var drinkLogger: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text("Drinks today (optional)").font(.pulse(.caption)).foregroundColor(Pulse.textPrimary)
                Text("A count lets Paya check whether more drinks mean a bigger drop.")
                    .font(.pulse(.caption)).foregroundColor(Pulse.textTertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer()
            Stepper(value: Binding(get: { drinks }, set: { setDrinks($0) }), in: 0...12) {
                Text(verbatim: "\(drinks)").font(.pulse(.bodySm).monospacedDigit()).foregroundColor(Pulse.textPrimary)
            }
            .labelsHidden()
            .frame(minHeight: 44)
            Text(verbatim: "\(drinks)").font(.pulse(.bodySm).monospacedDigit()).foregroundColor(Pulse.textPrimary)
                .frame(minWidth: 24)
        }
    }

    private func setDrinks(_ n: Int) {
        drinks = n
        Haptics.select()
        let log: BehaviorLog
        if let existing = BehaviorStore.todaysLog(context: modelContext) {
            log = existing
        } else {
            log = BehaviorLog()
            modelContext.insert(log)
        }
        log.alcoholDrinks = n
        if n > 0, !log.tagIds.contains("alcohol") { log.tagIds.append("alcohol") }
        try? modelContext.save()
    }
}
