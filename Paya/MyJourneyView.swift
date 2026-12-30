import SwiftUI
import SwiftData

// MARK: - Train > My journey
//
// "Am I growing?" for any user. Words first, small charts second, no red, no jargon,
// never a bare negative number first. Built on the phone from the logs (works offline).
// The maths and the sentences are in JourneyEngine.swift. Spec: docs/design/22_morning_brief_spec.md section 3.3 and 7.

struct MyJourneyView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(AppState.self) private var appState
    @Environment(\.dismiss) private var dismiss

    @State private var summary: JourneySummary?
    @State private var sessions: [TrainingSession] = []
    @State private var showRoadmap = false

    private var useLbs: Bool { appState.profile.prefersLbs }
    private var unit: String { WeightUnit.label(useLbs) }

    private func weight(_ kg: Double) -> String { WeightUnit.text(kg: kg, useLbs: useLbs) + " " + unit }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if let s = summary {
                        // S6 (FIXES-23DEC §6): rebuilt to the Mən B · Mənim yolum mock: one hero line, then
                        // grouped rows. Every section of the old screen is still here, in the same order.
                        pathHero(s)
                        if let next = s.next { pathGroup(NCopy.t("Next milestone", "Növbəti mərhələ")) { nextRow(next) } }
                        if !s.lifts.isEmpty {
                            pathGroup(NCopy.t("Strength", "Güc")) { ForEach(Array(s.lifts.enumerated()), id: \.offset) { i, l in if i > 0 { rowDivider }; liftRow(l) } }
                        }
                        if !s.muscles.isEmpty {
                            pathGroup(NCopy.t("Muscles", "Əzələlər")) { ForEach(Array(s.muscles.enumerated()), id: \.offset) { i, m in if i > 0 { rowDivider }; muscleRow(m) } }
                        }
                        if !sessions.isEmpty { PRTimelineCard(sessions: sessions) }
                        pathGroup(NCopy.t("Consistency", "Ardıcıllıq")) { consistencyRow(s.consistency) }
                        if let w = s.bodyWeight {
                            pathGroup(NCopy.t("Body weight", "Bədən çəkisi")) {
                                Text(verbatim: JourneyCopy.weightLine(w, amount: weight(w.changeKg), Tr.t))
                                    .font(.pulse(size: 15, weight: .semibold)).foregroundColor(Pulse.textPrimary)
                                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                            }
                        }
                        if !s.reached.isEmpty {
                            pathGroup(NCopy.t("Milestones reached", "Çatılan mərhələlər")) {
                                ForEach(Array(s.reached.enumerated()), id: \.offset) { i, m in
                                    if i > 0 { rowDivider }
                                    HStack(spacing: 10) {
                                        Image(systemName: "checkmark.circle.fill").foregroundColor(Pulse.positive).accessibilityHidden(true)
                                        Text(verbatim: JourneyCopy.milestoneTitle(m, Tr.t)).font(.pulse(size: 15)).foregroundColor(Pulse.textPrimary)
                                        Spacer(minLength: 0)
                                    }
                                    .frame(minHeight: 44)
                                }
                            }
                        }
                        pathGroup("") {
                            Button { Haptics.select(); showRoadmap = true } label: {
                                HStack(spacing: 10) {
                                    Image(systemName: "map").foregroundColor(Pulse.hydration)
                                    Text("Gym roadmap").font(.pulse(size: 15, weight: .semibold)).foregroundColor(Pulse.textPrimary)
                                    Spacer()
                                    Image(systemName: "chevron.right").font(.pulse(size: 13)).foregroundColor(Pulse.textTertiary)
                                }
                                .frame(minHeight: 44)
                            }
                            .buttonStyle(.plain)
                        }
                        Text(verbatim: NCopy.t("Estimated one-rep max, warm-up sets not counted. Muscles: average of the last 4 weeks. An estimate, not medical.",
                                               "Təxmini bir təkrar maksimumu, qızınma setləri sayılmır. Əzələlər: son 4 həftənin ortalaması. Təxmindir, tibbi deyil."))
                            .font(.pulse(.caption)).foregroundColor(Pulse.textSecondary)
                    } else {
                        ProgressView().frame(maxWidth: .infinity, minHeight: 120)
                    }
                }
                .padding(20)
            }
            .background(Pulse.canvasFallback.ignoresSafeArea())
            .navigationTitle("My journey")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() }.frame(minHeight: 44) }
            }
            .sheet(isPresented: $showRoadmap) { GymRoadmapSheet() }
        }
        .presentationDetents([.large])
        .task { load() }
        .onChange(of: appState.dataRefreshTrigger) { _, _ in load() }
    }

    private func load() {
        let raw = MyJourneyData.raw(context: modelContext, goal: appState.profile.goal)
        summary = JourneyEngine.build(raw)
        let pid = ActiveProfile.id
        sessions = (try? modelContext.fetch(FetchDescriptor<TrainingSession>(
            predicate: #Predicate<TrainingSession> { $0.profileId == pid && $0.isCompleted == true }))) ?? []
    }

    // MARK: S6 mock pieces (Mən B · Mənim yolum)

    private var rowDivider: some View { Divider().overlay(Pulse.ink.opacity(0.06)) }

    private func pathGroup<C: View>(_ title: String, @ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            if !title.isEmpty {
                Text(verbatim: title).font(.pulse(size: 13, weight: .semibold)).foregroundColor(Pulse.textSecondary).padding(.leading, 4)
            }
            VStack(alignment: .leading, spacing: 0) { content() }
                .padding(.horizontal, 14).padding(.vertical, 4)
                .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Pulse.ink.opacity(0.05)))
        }
    }

    private func pathHero(_ s: JourneySummary) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(verbatim: NCopy.t("Your path", "Sənin yolun")).font(.pulse(size: 13, weight: .bold)).foregroundColor(Pulse.ai)
            Text(verbatim: JourneyCopy.coachLine(s, Tr.t))
                .font(.pulse(size: 16, weight: .semibold)).foregroundColor(Pulse.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Pulse.ai.opacity(0.12)))
        .accessibilityElement(children: .combine)
    }

    private func nextRow(_ m: JourneyMilestone) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(verbatim: JourneyCopy.milestoneTitle(m, Tr.t)).font(.pulse(size: 15, weight: .bold)).foregroundColor(Pulse.textPrimary)
                Spacer()
                Text(verbatim: "\(m.value) / \(m.target)").font(.pulse(size: 13)).foregroundColor(Pulse.textSecondary).monospacedDigit()
            }
            ProgressView(value: m.progress).tint(Pulse.energy)
        }
        .padding(.vertical, 12)
        .accessibilityElement(children: .combine)
    }

    private func liftRow(_ l: JourneyLift) -> some View {
        let word: String = {
            switch l.trend {
            case .up: return NCopy.t("rising", "qalxır")
            case .steady: return NCopy.t("steady", "sabit")
            case .lower: return NCopy.t("a bit lower", "bir az aşağı")
            case .new: return NCopy.t("new", "yeni")
            case .idle: return NCopy.t("paused", "dayanıb")
            }
        }()
        let tint: Color = l.trend == .up ? Pulse.positive : (l.trend == .idle || l.trend == .lower ? Pulse.warning : Pulse.textSecondary)
        return HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: Tr.exercise(l.name)).font(.pulse(size: 15, weight: .semibold)).foregroundColor(Pulse.textPrimary).lineLimit(1)
                Text(verbatim: NCopy.t("est. 1-rep max · ", "təxmini 1 təkrar maks. · ") + word).font(.pulse(size: 13)).foregroundColor(Pulse.textSecondary)
            }
            Spacer(minLength: 6)
            JourneyLine(points: l.points, tint: tint).frame(width: 54, height: 22).accessibilityHidden(true)
            Text(verbatim: weight(l.e1rmKg)).font(.pulse(size: 15, weight: .bold)).foregroundColor(tint).monospacedDigit()
        }
        .frame(minHeight: 52)
        .accessibilityElement(children: .combine)
    }

    private func muscleRow(_ m: JourneyMuscle) -> some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: Tr.t(m.group)).font(.pulse(size: 15, weight: .semibold)).foregroundColor(Pulse.textPrimary)
                Text(verbatim: NCopy.f("%lld sets a week · good: %lld–%lld", "həftədə %lld set · yaxşı: %lld–%lld", m.sets, m.low, m.high))
                    .font(.pulse(size: 13)).foregroundColor(Pulse.textSecondary)
            }
            Spacer()
            Text(verbatim: JourneyCopy.zoneWords(m.zone, Tr.t)).font(.pulse(size: 15, weight: .semibold)).foregroundColor(zoneTint(m.zone))
        }
        .frame(minHeight: 52)
        .accessibilityElement(children: .combine)
    }

    private func consistencyRow(_ c: JourneyConsistency) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(verbatim: NCopy.f("Trained in %lld of the last 8 weeks", "Son 8 həftənin %lld-də məşq etdin", c.weeksTrainedOf8))
                .font(.pulse(size: 15, weight: .semibold)).foregroundColor(Pulse.textPrimary)
            HStack(spacing: 8) {
                ForEach(Array(c.weekBars.enumerated()), id: \.offset) { _, d in
                    Circle().fill(d > 0 ? Pulse.positive : Pulse.ink.opacity(0.12)).frame(width: 18, height: 18)
                }
            }
            .accessibilityHidden(true)
            Text(verbatim: JourneyCopy.runWords(c.run, Tr.t)).font(.pulse(size: 13)).foregroundColor(Pulse.textSecondary)
        }
        .padding(.vertical, 12)
        .accessibilityElement(children: .combine)
    }

    // MARK: Coach line

    private func coachCard(_ s: JourneySummary) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            PulseCapsLabel(title: Tr.t("Your journey"), icon: "figure.strengthtraining.traditional", tint: Pulse.ai)
            Text(verbatim: JourneyCopy.coachLine(s, Tr.t))
                .font(.pulse(size: 20, weight: .bold, design: .rounded)).foregroundColor(Pulse.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .pulseCard(tint: Pulse.ai, radius: 24, padding: 16)
        .accessibilityElement(children: .combine)
    }

    // MARK: Next milestone (the one hero)

    private func nextCard(_ m: JourneyMilestone) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            PulseCapsLabel(title: Tr.t("Next milestone"), icon: "flag.checkered", tint: Pulse.energy)
            Text(verbatim: JourneyCopy.milestoneTitle(m, Tr.t))
                .font(.pulse(size: 20, weight: .bold, design: .rounded)).foregroundColor(Pulse.textPrimary)
            ProgressView(value: m.progress).tint(Pulse.energy)
            Text(verbatim: Tr.f("%lld of %lld", m.value, m.target))
                .font(.pulse(.bodySm)).foregroundColor(Pulse.textSecondary)
        }
        .pulseCard(tint: Pulse.energy, radius: 24, padding: 16)
        .accessibilityElement(children: .combine)
    }

    // MARK: Strength

    private func strengthCard(_ lifts: [JourneyLift]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            PulseCapsLabel(title: Tr.t("Strength"), icon: "dumbbell", tint: Pulse.energy)
            ForEach(Array(lifts.enumerated()), id: \.offset) { _, l in
                VStack(alignment: .leading, spacing: 6) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(verbatim: Tr.exercise(l.name)).font(.pulse(size: 17, weight: .semibold)).foregroundColor(Pulse.textPrimary)
                        Spacer()
                        Text(verbatim: weight(l.e1rmKg)).font(.pulse(.bodySm)).foregroundColor(Pulse.textSecondary)
                    }
                    Text(verbatim: JourneyCopy.trendWords(l, Tr.t))
                        .font(.pulse(.bodySm)).foregroundColor(l.trend == .up ? Pulse.positive : Pulse.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                    JourneyLine(points: l.points, tint: Pulse.energy)
                        .frame(height: 36)
                        .accessibilityHidden(true)
                }
                .accessibilityElement(children: .combine)
            }
            Text("Estimated one-rep max. Warm-up sets are not counted.")
                .font(.pulse(.caption)).foregroundColor(Pulse.textSecondary)
        }
        .pulseCard(tint: Pulse.energy, radius: 24, padding: 16)
    }

    // MARK: Muscles

    private func zoneTint(_ z: JourneyZone) -> Color {
        switch z {
        case .roomToAdd: return Pulse.textTertiary
        case .building: return Pulse.recovery
        case .inRange: return Pulse.positive
        case .aLot: return Pulse.warning
        }
    }

    private func musclesCard(_ muscles: [JourneyMuscle]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            PulseCapsLabel(title: Tr.t("Muscles"), icon: "figure.arms.open", tint: Pulse.recovery)
            ForEach(Array(muscles.enumerated()), id: \.offset) { _, m in
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text(verbatim: Tr.t(m.group)).font(.pulse(size: 17, weight: .semibold)).foregroundColor(Pulse.textPrimary)
                        Spacer()
                        Text(verbatim: JourneyCopy.zoneWords(m.zone, Tr.t))
                            .font(.pulse(size: 15, weight: .semibold)).foregroundColor(zoneTint(m.zone))
                    }
                    GeometryReader { geo in
                        let top = Double(max(1, m.high + 4))
                        ZStack(alignment: .leading) {
                            Capsule().fill(Pulse.ink.opacity(0.08))
                            Capsule().fill(Pulse.recovery.opacity(0.18))
                                .frame(width: geo.size.width * CGFloat(Double(m.high - m.low) / top))
                                .offset(x: geo.size.width * CGFloat(Double(m.low) / top))
                            Capsule().fill(zoneTint(m.zone))
                                .frame(width: max(8, geo.size.width * CGFloat(min(1, Double(m.sets) / top))))
                        }
                    }
                    .frame(height: 8)
                    .accessibilityHidden(true)
                    Text(verbatim: Tr.f("%lld sets a week. Good range: %lld to %lld.", m.sets, m.low, m.high))
                        .font(.pulse(.caption)).foregroundColor(Pulse.textSecondary)
                }
                .accessibilityElement(children: .combine)
            }
            Text("Average over the last 4 weeks.")
                .font(.pulse(.caption)).foregroundColor(Pulse.textSecondary)
        }
        .pulseCard(tint: Pulse.recovery, radius: 24, padding: 16)
    }

    // MARK: Consistency

    private func consistencyCard(_ c: JourneyConsistency) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            PulseCapsLabel(title: Tr.t("Consistency"), icon: "calendar", tint: Pulse.positive)
            Text(verbatim: JourneyCopy.runWords(c.run, Tr.t))
                .font(.pulse(size: 20, weight: .bold, design: .rounded)).foregroundColor(Pulse.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
            HStack(alignment: .bottom, spacing: 6) {
                let top = CGFloat(max(1, c.weekBars.max() ?? 1))
                ForEach(Array(c.weekBars.enumerated()), id: \.offset) { _, d in
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .fill(d > 0 ? Pulse.positive : Pulse.ink.opacity(0.10))
                        .frame(maxWidth: .infinity)
                        .frame(height: d > 0 ? max(10, 48 * CGFloat(d) / top) : 6)
                }
            }
            .frame(height: 48, alignment: .bottom)
            .accessibilityHidden(true)
            Text(verbatim: Tr.f("Trained in %lld of the last 8 weeks.", c.weeksTrainedOf8))
                .font(.pulse(.bodySm)).foregroundColor(Pulse.textSecondary)
        }
        .pulseCard(tint: Pulse.positive, radius: 24, padding: 16)
        .accessibilityElement(children: .combine)
    }

    // MARK: Body weight

    private func bodyWeightCard(_ w: JourneyBodyWeight) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            PulseCapsLabel(title: Tr.t("Body weight"), icon: "scalemass", tint: Pulse.hydration)
            Text(verbatim: JourneyCopy.weightLine(w, amount: weight(w.changeKg), Tr.t))
                .font(.pulse(size: 17, weight: .semibold)).foregroundColor(Pulse.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
            if w.points.count >= 2 {
                JourneyLine(points: w.points.map { Optional($0) }, tint: Pulse.hydration)
                    .frame(height: 36)
                    .accessibilityHidden(true)
            }
        }
        .pulseCard(tint: Pulse.hydration, radius: 24, padding: 16)
        .accessibilityElement(children: .combine)
    }

    // MARK: Milestones reached

    private func milestonesCard(_ list: [JourneyMilestone]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            PulseCapsLabel(title: Tr.t("Milestones reached"), icon: "rosette", tint: Pulse.nutrition)
            ForEach(Array(list.enumerated()), id: \.offset) { _, m in
                HStack(spacing: 10) {
                    Image(systemName: "checkmark.circle.fill").foregroundColor(Pulse.positive).accessibilityHidden(true)
                    Text(verbatim: JourneyCopy.milestoneTitle(m, Tr.t))
                        .font(.pulse(.body)).foregroundColor(Pulse.textPrimary)
                }
                .frame(minHeight: 32)
            }
        }
        .pulseCard(tint: Pulse.nutrition, radius: 24, padding: 16)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Tiny line chart (oldest left, newest right; gaps are skipped)

struct JourneyLine: View {
    let points: [Double?]
    let tint: Color

    var body: some View {
        GeometryReader { geo in
            let vals = points.compactMap { $0 }
            let lo = vals.min() ?? 0, hi = vals.max() ?? 1
            let span = max(hi - lo, 0.0001)
            let n = max(points.count - 1, 1)
            let pts: [CGPoint] = points.enumerated().compactMap { i, v in
                guard let v else { return nil }
                let x = geo.size.width * CGFloat(i) / CGFloat(n)
                let y = geo.size.height * (1 - CGFloat((v - lo) / span) * 0.8 - 0.1)
                return CGPoint(x: x, y: y)
            }
            ZStack {
                Path { p in
                    for (i, pt) in pts.enumerated() { i == 0 ? p.move(to: pt) : p.addLine(to: pt) }
                }
                .stroke(tint, style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
                if let last = pts.last {
                    Circle().fill(tint).frame(width: 8, height: 8).position(last)
                }
            }
        }
    }
}

// MARK: - The quiet row on the Train tab

struct MyJourneyRow: View {
    var onOpen: () -> Void

    var body: some View {
        Button { Haptics.select(); onOpen() } label: {
            HStack(spacing: 12) {
                Image(systemName: "chart.line.uptrend.xyaxis")
                    .font(.pulse(size: 20, weight: .semibold)).foregroundColor(Pulse.aiText)
                    .frame(width: 32).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text("My journey").font(.pulse(size: 17, weight: .semibold)).foregroundColor(Pulse.textPrimary)
                    Text("See how you are growing").font(.pulse(.bodySm)).foregroundColor(Pulse.textSecondary)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.pulse(size: 13, weight: .semibold)).foregroundColor(Pulse.textTertiary)
                    .accessibilityHidden(true)
            }
            .frame(minHeight: 44)
            .pulseCard(tint: Pulse.ai, radius: 20, padding: 14)
            .contentShape(Rectangle())
        }
        .buttonStyle(PulsePress())
        .accessibilityElement(children: .combine)
        .accessibilityHint(Text("Opens your progress over time"))
    }
}
