import SwiftUI
import SwiftData

// MARK: - Session Verdict Card
//
// Plain-language layer on top of the raw post-workout numbers. All logic lives in
// SessionVerdictEngine (pure); this file only gathers inputs (saved session or the
// live view model, the previous same-day session, deload state) and draws the result.

enum SessionVerdictBuilder {

    // MARK: Snapshots

    static func snapshot(of session: TrainingSession, maxHR: Int) -> SessionVerdictEngine.SessionSnap {
        // SwiftData relationship arrays are unordered — sort to the order performed.
        let exercises: [SessionVerdictEngine.ExerciseSnap] = session.exercises
            .sorted { $0.orderIndex < $1.orderIndex }
            .compactMap { e in
                let sets = e.sets
                    .sorted { $0.setNumber < $1.setNumber }
                    .filter { $0.isCompleted && $0.reps > 0 && $0.countsAsWork }
                    .map { SessionVerdictEngine.SetSnap(weightKg: $0.weightKg, reps: $0.totalReps, rpe: $0.rpe,
                                                        volumeKg: $0.volumeKg, e1RMKg: $0.e1RMKg) }
                return sets.isEmpty ? nil : SessionVerdictEngine.ExerciseSnap(
                    name: e.exerciseName, muscleGroup: e.muscleGroup, sets: sets)
            }
        var zones: [Int]? = nil
        if let samples = session.hrSamples, !samples.isEmpty {
            zones = SessionStrainCalculator.computeStrain(
                hrSamples: samples, intervalSeconds: session.hrSampleIntervalSeconds,
                maxHR: maxHR, restingHR: 60
            ).timeInZoneSeconds
        }
        return SessionVerdictEngine.SessionSnap(
            exercises: exercises, trimp: session.sessionTrimpScore, peakHR: session.sessionPeakHR,
            avgHR: session.sessionAvgHR, hrRecovery60: session.hrRecovery60, zoneSeconds: zones)
    }

    static func snapshot(of vm: TrainViewModel, strain: SessionStrainCalculator.StrainReport?) -> SessionVerdictEngine.SessionSnap {
        // Same ordering rule as TrainViewModel.completeSession: by first completed set.
        let states = vm.exerciseStates.values
            .filter { $0.sets.contains { $0.isCompleted && $0.reps > 0 } }
            .sorted { ($0.firstCompletedAt ?? .distantFuture) < ($1.firstCompletedAt ?? .distantFuture) }
        let exercises = states.map { st in
            SessionVerdictEngine.ExerciseSnap(
                name: st.definition.name,
                muscleGroup: st.definition.muscleGroup,
                sets: st.sets.sorted { $0.setNumber < $1.setNumber }
                    .filter { $0.isCompleted && $0.reps > 0 && !$0.isWarmup }
                    .map { SessionVerdictEngine.SetSnap(weightKg: $0.weightKg, reps: $0.reps, rpe: $0.rpe,
                                                        volumeKg: vm.setVolume($0, definition: st.definition)) })
        }
        let series = vm.currentHRSeries
        let samples = series.samples
        let hasHR = (strain?.trimpScore ?? 0) > 0
        return SessionVerdictEngine.SessionSnap(
            exercises: exercises,
            trimp: hasHR ? strain?.trimpScore : nil,
            peakHR: strain?.peakHR, avgHR: strain?.avgHR,
            hrRecovery60: SessionStrainCalculator.hrRecovery60(
                samples: samples, intervalSeconds: series.intervalSeconds),
            zoneSeconds: hasHR ? strain?.timeInZoneSeconds : nil)
    }

    // MARK: Context

    /// Previous completed session with the same day code, plus recent TRIMP baseline.
    @MainActor
    static func history(sessionType: String, before date: Date, excluding id: UUID?,
                        context: ModelContext, maxHR: Int) -> (previous: SessionVerdictEngine.SessionSnap?, trimps: [Double]) {
        let pid = ActiveProfile.id
        var descriptor = FetchDescriptor<TrainingSession>(
            predicate: #Predicate { $0.profileId == pid && $0.isCompleted == true && $0.date < date },
            sortBy: [SortDescriptor(\.date, order: .reverse)]
        )
        descriptor.fetchLimit = 40
        let all = ((try? context.fetch(descriptor)) ?? []).filter { $0.id != id }
        let prev = all.first { $0.sessionType == sessionType && $0.sourceRaw == "app" }
            .map { snapshot(of: $0, maxHR: maxHR) }
        let trimps = all.compactMap { $0.sessionTrimpScore }.filter { $0 > 0 }.prefix(5)
        return (prev, Array(trimps))
    }

    @MainActor
    static func deload(context: ModelContext) -> (due: Bool, weeks: Int) {
        let s = DeloadEngine.evaluate(context: context)
        return (s.isDue && !DeloadEngine.isDeloadActive, s.weeksTrained)
    }
}

struct SessionVerdictCard: View {

    enum Source {
        case saved(TrainingSession)
        case live(TrainViewModel, SessionStrainCalculator.StrainReport?)
    }

    let source: Source

    @Environment(\.modelContext) private var modelContext
    @Environment(AppState.self) private var appState
    @State private var verdict: SessionVerdictEngine.Verdict?
    @State private var effortLine: String?
    /// Set when no verdict can be formed; the card then explains why instead of staying blank.
    @State private var fallbackReason: String?

    init(session: TrainingSession) { source = .saved(session) }
    init(vm: TrainViewModel, strain: SessionStrainCalculator.StrainReport?) { source = .live(vm, strain) }

    /// Changes when the heart-rate data behind the live verdict changes (HealthKit resolves later).
    private var taskKey: Int {
        switch source {
        case .saved(let s): return Int((s.sessionTrimpScore ?? 0) * 10) &+ (s.hrSamples?.count ?? 0)
        case .live(let vm, let strain):
            return Int((strain?.trimpScore ?? 0) * 10) &+ (strain?.peakHR ?? 0) &+ vm.currentHRSeries.coveredBuckets
        }
    }

    // NOTE: the old body was `Group { if let v = verdict { ... } }.task { compute() }`. While
    // `verdict` was nil that Group was an EmptyView, and SwiftUI never runs .task/.onAppear on an
    // empty view -- so compute() never ran and the card stayed blank forever. The body now always
    // renders something (placeholder / fallback / verdict).
    var body: some View {
        VStack(spacing: 0) {
            if let v = verdict {
                content(v)
            } else if let reason = fallbackReason {
                fallbackCard(reason)
            } else {
                placeholderCard
            }
        }
        .task(id: taskKey) {
            compute()
            if case .saved(let s) = source {
                let before = s.sessionTrimpScore
                await HRSeriesService.refineSaved(s, context: modelContext)
                if s.sessionTrimpScore != before { compute() }
            }
        }
    }

    private var placeholderCard: some View {
        HStack(spacing: 10) {
            ProgressView().tint(Pulse.textTertiary)
            Text("Reading your session…")
                .font(.pulse(size: 13))
                .foregroundColor(Pulse.textTertiary)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .payaCard(padding: 14)
    }

    private func fallbackCard(_ reason: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "text.badge.checkmark").foregroundColor(Pulse.textTertiary)
                Text("SESSION VERDICT")
                    .font(.pulse(.micro))
                    .tracking(1.2)
                    .foregroundColor(Pulse.textTertiary)
                Spacer(minLength: 0)
            }
            Text("Not enough data for a verdict yet")
                .font(.pulse(size: 16, weight: .bold, design: .rounded))
                .foregroundColor(Pulse.textPrimary)
            Text(reason)
                .font(.pulse(size: 13))
                .foregroundColor(Pulse.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .payaCard(padding: 14)
    }

    // MARK: Compute

    @MainActor
    private func compute() {
        let maxHR = LiveHRManager.shared.maxHR
        let current: SessionVerdictEngine.SessionSnap
        let hist: (previous: SessionVerdictEngine.SessionSnap?, trimps: [Double])
        switch source {
        case .saved(let s):
            current = SessionVerdictBuilder.snapshot(of: s, maxHR: maxHR)
            if SetEffortSettings.isEnabled {
                effortLine = SetEffortCheck.summaryLine(kinds: SetEffortHistory.kinds(sessionId: s.id))
            }
            hist = SessionVerdictBuilder.history(sessionType: s.sessionType, before: s.date, excluding: s.id,
                                                 context: modelContext, maxHR: maxHR)
        case .live(let vm, let strain):
            current = SessionVerdictBuilder.snapshot(of: vm, strain: strain)
            effortLine = SetEffortCheck.summaryLine(vm.sessionEffortResults())
            vm.recordEffortHistory()
            hist = SessionVerdictBuilder.history(sessionType: vm.selectedDay.code, before: Date(), excluding: nil,
                                                 context: modelContext, maxHR: maxHR)
        }
        guard current.totalSets > 0 else {
            verdict = nil
            fallbackReason = Tr.t("No completed sets were logged in this session, so there is nothing to compare yet. Log at least one set and the verdict will appear.")
            return
        }
        fallbackReason = nil
        let d = SessionVerdictBuilder.deload(context: modelContext)
        verdict = SessionVerdictEngine.verdict(
            current: current, previous: hist.previous,
            context: .init(deloadDue: d.due, weeksTrained: d.weeks, recentTrimps: hist.trimps,
                           useLbs: appState.profile.prefersLbs))
    }

    // MARK: Drawing

    private func tint(_ v: SessionVerdictEngine.Verdict) -> Color {
        switch v.kind {
        case .moreWork: return Pulse.positive
        case .similar: return Pulse.hydration
        case .lighter: return Pulse.ai
        case .baseline: return Pulse.hydration
        }
    }

    private func icon(_ m: SessionVerdictEngine.Metric) -> String {
        switch m {
        case .volume: return "scalemass.fill"
        case .trimp: return "heart.fill"
        case .zones: return "chart.bar.fill"
        case .hrRecovery: return "arrow.down.heart.fill"
        case .effort: return "gauge.with.dots.needle.67percent"
        case .progress: return "arrow.up.right"
        }
    }

    @ViewBuilder
    private func content(_ v: SessionVerdictEngine.Verdict) -> some View {
        let accent = tint(v)
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 6) {
                Image(systemName: "text.badge.checkmark")
                    .foregroundColor(accent)
                Text("SESSION VERDICT")
                    .font(.pulse(.micro))
                    .tracking(1.2)
                    .foregroundColor(Pulse.textTertiary)
                Spacer(minLength: 0)
            }

            Text(v.headline)
                .font(.pulse(size: 18, weight: .bold, design: .rounded))
                .foregroundColor(Pulse.textPrimary)
                .fixedSize(horizontal: false, vertical: true)

            if !v.bullets.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(v.bullets) { b in
                        HStack(alignment: .top, spacing: 10) {
                            Image(systemName: icon(b.metric))
                                .font(.pulse(.caption))
                                .foregroundColor(accent)
                                .frame(width: 20, height: 20)
                            Text(b.text)
                                .font(.pulse(size: 13))
                                .foregroundColor(Pulse.textSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            help(b.metric)
                        }
                    }
                }
            }

            if let line = effortLine {
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: "checkmark.seal.fill")
                        .font(.pulse(.caption))
                        .foregroundColor(accent)
                        .frame(width: 20, height: 20)
                    Text(line)
                        .font(.pulse(size: 13))
                        .foregroundColor(Pulse.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    CardInfoButton(title: Tr.t("How is this measured?"), explanation: SetEffortCheck.howItIsMeasured)
                        .padding(.top, 2)
                }
            }

            // Metrics shown elsewhere on the screen that have no bullet of their own.
            let extra = v.metrics.filter { m in !v.bullets.contains { $0.metric == m } }
            if !extra.isEmpty {
                FlowLayout(spacing: 6) {
                    ForEach(extra, id: \.self) { m in
                        let e = SessionVerdictEngine.explanation(for: m)
                        HStack(spacing: 4) {
                            Text(e.title)
                                .font(.pulse(.caption))
                                .foregroundColor(Pulse.textSecondary)
                            CardInfoButton(title: e.title, explanation: e.body)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Pulse.surfaceElevatedFallback)
                        .clipShape(Capsule())
                    }
                }
            }

            HStack(alignment: .top, spacing: 8) {
                Image(systemName: "arrow.forward.circle.fill")
                    .foregroundColor(accent)
                    .font(.pulse(size: 15))
                Text(v.nextStep)
                    .font(.pulse(size: 13, weight: .semibold))
                    .foregroundColor(Pulse.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(12)
            .background(accent.opacity(0.12))
            .clipShape(RoundedRectangle(cornerRadius: 12))

            if let note = v.dataNote {
                HStack(alignment: .top, spacing: 6) {
                    Image(systemName: "info.circle")
                        .font(.pulse(.caption))
                    Text(note)
                        .font(.pulse(.caption))
                        .fixedSize(horizontal: false, vertical: true)
                }
                .foregroundColor(Pulse.textTertiary)
            }

            Text("These notes describe patterns in your own logged data; they are not medical advice and do not prove cause and effect.")
                .font(.pulse(.caption))
                .foregroundColor(Pulse.textTertiary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .payaCard(padding: 14)
    }

    private func help(_ m: SessionVerdictEngine.Metric) -> some View {
        let e = SessionVerdictEngine.explanation(for: m)
        return CardInfoButton(title: e.title, explanation: e.body)
            .padding(.top, 2)
    }
}
