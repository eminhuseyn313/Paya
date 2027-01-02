import SwiftUI
import SwiftData

// MARK: - Pulse Health View
//
// Design personality: CALM · INTELLIGENT · ANALYTICAL
//
// Information hierarchy (one scroll, no tabs):
//   1. Hero        readiness ring + one-line "what to do" + a single data-source chip
//   2. Insight     the daily narrative (synthesis of every engine)
//   3. Sections    Vitals · Sleep · Activity · Body · Nutrition & plan · Conditions
//                  Each section leads with live-state tiles / the one input people
//                  touch daily; everything else sits one tap deeper in a labelled
//                  "details" group, so no capability is removed.
//
// Benchmarks: Oura (Today -> Vitals drill-down, score first), Apple Health Summary
// (labelled sections with "Show all"), Athlytic/Whoop (value + delta vs personal
// baseline), Cal AI (single clear primary per screen).

struct PulseHealthView: View {

    @Environment(AppState.self) private var appState
    @Environment(\.modelContext) private var modelContext
    @State private var vm = HealthViewModel()
    @State private var notesText: String = ""
    @State private var showHealthActivities = false
    @State private var showBodyMeasures = false
    @State private var showSymptomDiet = false
    @State private var showReadinessDetail = false
    @State private var showAppleHealth = false
    @State private var whyItem: WhyItem? = nil
    @State private var lastHeavyLoad = Date.distantPast
    @State private var hasAppeared = false
    @State private var readinessReport: ReadinessEngine.Report? = nil
    @State private var narrative: DailyNarrativeEngine.Narrative? = nil
    @State private var narrativeLoading = true
    @State private var showTrendJournal = false
    @State private var showRecap = false
    // Sağlamlıq E
    @State private var eSheet: HealthESheet? = nil
    @State private var showWhyE = false
    @State private var showWhyNote = false
    @State private var showCheckIn = false
    @State private var showMorningNote = false
    // Jan 2 2027: read live from the store (was a copy taken before the reload finished, so it kept
    // yesterday's or a half-synced night).
    private var sleepSummary: DailySummary? { BiometricStore.shared.today }
    @State private var stressToday: Int? = nil
    @State private var adviceFeedback: String? = nil
    // Sağlamlıq E row sheets (Hərəkət, Bədən, Vəziyyət jurnalı, Cihazlar, Ekspertlər)
    @State private var eDetail: HealthEDetail? = nil
    @State private var trendCount = 0

    // Wellness composite score — integrates biometrics when available.
    //
    // Scoring architecture (matches Oura's readiness logic):
    // - Recovery score (from ReadinessEngine / HRV+HR+sleep composite): 60% weight
    // - Subjective inputs (pain, energy): 20% weight
    // - Sleep hours (NSF 7–9h adult recommendation): 20% weight
    //
    // When no wearable data exists, falls back to manual-only scoring
    // so the ring is never empty for users without an Apple Watch.
    private var wellnessScore: CGFloat {
        // Weighted average over ONLY the inputs that actually exist — a missing
        // input is dropped and the remaining weights renormalized, never
        // replaced by an assumed "neutral 50/60".
        var parts: [(score: CGFloat, weight: CGFloat)] = []

        // Prefer ReadinessEngine (z-score based) over simple recovery score
        if let recovery = readinessReport?.score ?? vm.recoveryScore {
            parts.append((CGFloat(recovery), 0.6))
        }

        if let sleep = SleepSource.lastNight(fallback: vm.applHealthSleepHours) {
            let sleepScore: CGFloat = switch sleep {
                case 7...9:  100
                case 6..<7:  75 + CGFloat(sleep - 6) * 25
                case 9..<10: 100 - CGFloat(sleep - 9) * 25
                default:     max(30, 75 - abs(CGFloat(sleep) - 8) * 15)
            }
            parts.append((sleepScore, 0.2))
        }

        if hasManualWellnessInput {
            var subjective: CGFloat = 60  // centre of the pain/energy scale
            if let pain = vm.todaysLog?.jointPainLevel, pain > 0 {
                subjective -= CGFloat(pain) * 6  // pain is a strong negative
            }
            if let energy = vm.todaysLog?.energyLevel {
                subjective += CGFloat(energy - 2) * 10  // energy 1=−10, 2=0, 3=+10
            }
            parts.append((max(0, min(100, subjective)), 0.2))
        }

        let totalWeight = parts.reduce(0) { $0 + $1.weight }
        guard totalWeight > 0 else { return 0 }
        return max(0, min(100, parts.reduce(0) { $0 + $1.score * $1.weight } / totalWeight))
    }

    /// HealthLog rows are auto-created with defaults (pain 0, energy "ok"), so
    /// their mere existence is NOT input. Treat it as logged only when the
    /// user moved a value off the default.
    private var hasManualWellnessInput: Bool {
        guard let log = vm.todaysLog else { return false }
        return log.jointPainLevel > 0 || log.energyLevel != 2
    }

    /// Whether the score is driven by real biometric data vs manual-only
    private var hasBiometricScore: Bool {
        readinessReport != nil || vm.recoveryScore != nil
    }

    /// True only when at least one real input exists — otherwise the ring
    /// must not invent a score.
    private var hasAnyWellnessInput: Bool {
        hasBiometricScore || vm.applHealthSleepHours != nil || hasManualWellnessInput
    }

    /// Number of independent inputs behind the score (for the early-estimate tag).
    private var wellnessInputCount: Int {
        (hasBiometricScore ? 1 : 0) + (vm.applHealthSleepHours != nil ? 1 : 0) + (hasManualWellnessInput ? 1 : 0)
    }

    /// One decision per screen: when the flare forecast / flare risk is pointing
    /// toward a flare, the hero follows that more cautious signal.
    private var flareCaution: Bool {
        guard let n = narrative else { return false }
        return ([n.headline] + n.supporting).contains { $0.source == "Flare forecast" || $0.source == "Flare risk" }
    }

    private var wellnessColor: Color {
        if !hasAnyWellnessInput { return Pulse.textTertiary }
        if flareCaution && wellnessScore >= 50 { return Pulse.recovery }
        if wellnessScore >= 75 { return Pulse.positive }
        if wellnessScore >= 50 { return Pulse.recovery }
        if wellnessScore >= 30 { return Pulse.warning }
        return Pulse.hydration
    }

    private var wellnessLabel: String {
        if !hasAnyWellnessInput { return Tr.t("No data yet") }
        if flareCaution && wellnessScore >= 50 { return Tr.t("Take it easier") }
        if wellnessScore >= 75 { return "Thriving" }
        if wellnessScore >= 50 { return "Balanced" }
        if wellnessScore >= 30 { return Tr.t("Take it easier") }
        return "Low"
    }

    var body: some View {
        NavigationStack {
            ZStack {
                healthBackground

                ScrollViewReader { proxy in
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 0) {   // Dec 30 spacing rule: gap only below views that show
                        Group {

                        // ━━━ Sağlamlıq E: header · hero (Hazırlıq + Yuxu/Bərpa/Stress) · vitals · check-in · advice · rows ━━━
                        eHeader

                        HealthHeroCard(
                            // QA Dec 31: no real input → the hint in place of the zone word (the ring number
                            // itself is drawn by HealthHeroCard in HealthEParts.swift, outside this fix).
                            score: appState.todayState.score,
                            word: appState.todayState.hasReadinessData ? appState.todayState.scoreWord : TodayState.noDataLine,
                            callWord: appState.todayState.call.word,
                            sleepScore: eSleepScore, sleepText: eSleepText,
                            recovery: readinessReport?.score ?? vm.recoveryScore,
                            stress: stressToday,
                            onWhy: { showWhyE = true },
                            onSleep: { eSheet = .sleep },
                            onRecovery: { if readinessReport != nil { showReadinessDetail = true } else { showWhyE = true } },
                            onStress: { eSheet = .stress },
                            hasData: appState.todayState.hasReadinessData)   // QA Dec 31

                        HealthVitalsRow(usual: eVitals.usual, total: eVitals.total, action: { eSheet = .vitals })

                        // Proactive care-team prompt only appears when data warrants it.
                        CareTeamPromptCard()

                        logTodaySection
                            .id("healthCheckIn")

                        DosesTodayCard()   // backlog wave 2: supplements and medicines (Emin: inside Sağlamlıq)

                        HealthAdviceRow(line: eAdviceLine,
                                        onOpen: { eSheet = .advice },
                                        onRefresh: { Task { await loadNarrative(store: BiometricStore.shared) } },
                                        menu: { adviceMenu })

                        eRows

                        HealthReturnedCards()   // Dec 24 "everything": habits, sleep stages (+ fold-out)

                        // Dec 30 (Emin, "5- yes"): "Təxmindir, tibbi məsləhət deyil" lives in the Niyə info sheet
                        // (TodayWhySheet) and in Settings, not as a footer under the last card.
                                            }
                        .homeSlot()
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                }
.safeAreaInset(edge: .bottom, spacing: 0) { Color.clear.frame(height: 28) }
                .scrollDismissesKeyboard(.interactively)
                // Dec 30 (Emin: empty area at the bottom of Sağlamlıq): the tab bar already reserves its space, so this
                // extra 124 pt left a big hole under the last card. Same 28 pt as Əsas, Məşq and Qidalanma now.
                // Dec 27 (backlog): pull down to refresh Health data and the health feedback card.
                .refreshable {
                    await vm.loadHealthKitData()
                    readinessReport = ReadinessEngine.compute(store: BiometricStore.shared, context: modelContext)
                    publishReadiness()
                    NotificationCenter.default.post(name: .payaHealthPulledToRefresh, object: nil)
                }
                }
            }
            .toolbar(.hidden, for: .navigationBar)
        }
        .sheet(item: $eSheet) { which in
            // Taps inside these sheets (tile "why", Apple Health, activities, measures) open on top.
            eSheetView(which)
                .sheet(item: $whyItem) { item in WhySheet(item: item).presentationDetents([.medium, .large]) }
                .sheet(isPresented: $showAppleHealth) { appleHealthSheet }
                .sheet(isPresented: $showHealthActivities) { HealthActivitiesView() }
                .sheet(isPresented: $showBodyMeasures) { BodyMeasuresView() }
                .sheet(isPresented: $showTrendJournal, onDismiss: loadTrendCount) { TrendJournalView() }
                .sheet(item: $eDetail) { d in eDetailView(d) }
        }
        .sheet(isPresented: $showWhyE) {
            TodayWhySheet(showNote: $showWhyNote)
                .presentationDetents([.medium, .large])
                .sheet(isPresented: $showWhyNote) { MorningBriefView() }
        }
        .sheet(isPresented: $showCheckIn) { DailyCheckInView(onDone: { vm.load(context: modelContext) }) }
        .sheet(isPresented: $showMorningNote) { MorningBriefView() }
        // Jan 2 2027: Apple Health got new samples (e.g. a Fitbit sync): redraw sleep, readiness and the rest.
        .onReceive(NotificationCenter.default.publisher(for: .healthDataChanged)) { _ in
            Task {
                await vm.loadHealthKitData()
                readinessReport = ReadinessEngine.compute(store: BiometricStore.shared, context: modelContext)
                publishReadiness()
            }
        }
        .onAppear {
            vm.bodyWeightKg = appState.profile.currentWeightKg
            WatchSessionManager.shared.refreshWearSignal()   // Dec 30: also finds other watches' heart rate (background query)
            vm.load(context: modelContext)
            notesText = vm.todaysLog?.notes ?? ""
            // The heavy part runs at most once every 20 s (tab switching used to redo all of it each time).
            guard Date().timeIntervalSince(lastHeavyLoad) > 90 else {   // data changes reload via dataRefreshTrigger
                withAnimation(.easeOut(duration: 0.6).delay(0.1)) { hasAppeared = true }
                return
            }
            lastHeavyLoad = .now
            Task {
                // Let the tab finish opening first: the heavy chain below runs on the main actor.
                try? await Task.sleep(nanoseconds: 400_000_000)
                await vm.loadHealthKitData()
                // Load BiometricStore for proper ReadinessEngine scoring
                // (shares the singleton with dashboard, so no duplicate fetch)
                let store = BiometricStore.shared
                // Jan 2 2027: reload when older than a minute, not only when empty, so new Health data shows.
                await store.refreshIfStale(daysBack: 30, maxAge: 60)
                readinessReport = ReadinessEngine.compute(store: store, context: modelContext)
                publishReadiness()
                await loadNarrative(store: store)
            }
            withAnimation(.easeOut(duration: 0.6).delay(0.1)) { hasAppeared = true }
            stressToday = StressEngine.read().value
            loadTrendCount()
        }
        .onChange(of: appState.dataRefreshTrigger) { _, _ in
            vm.load(context: modelContext)
            Task {
                await vm.loadHealthKitData()
                readinessReport = ReadinessEngine.compute(store: BiometricStore.shared, context: modelContext)
                publishReadiness()
            }
        }
        .sheet(isPresented: $showTrendJournal) { TrendJournalView() }
        .sheet(isPresented: $showRecap) { WeeklyHealthRecapView(history: history, workouts: workoutsThisWeek()) }
        .sheet(isPresented: $showHealthActivities) { HealthActivitiesView() }
        .sheet(isPresented: $showBodyMeasures) { BodyMeasuresView() }
        .sheet(isPresented: $showAppleHealth) { appleHealthSheet }
        .sheet(item: $whyItem) { item in
            WhySheet(item: item).presentationDetents([.medium, .large])
        }
        .sheet(isPresented: $showSymptomDiet) {
            if let profile = ProfileStore.current(context: modelContext) {
                SymptomDietPlanView(profile: profile)
            }
        }
        .sheet(isPresented: $showReadinessDetail) {
            if let report = readinessReport {
                ReadinessDetailView(report: report)
            }
        }
    }

    // MARK: - Background

    private var healthBackground: some View {
        ZStack {
            PulseTabGlow(tint: Pulse.ai)
            // Calm wellness glow
            BreathingOrb(color: wellnessColor, size: 280)
                .offset(y: -220)
                .opacity(0.4)
            // Soft glow as a gradient: a live blur filter on a full-screen layer is costly while scrolling.
            Circle()
                .fill(RadialGradient(colors: [Pulse.ai.opacity(0.03), Pulse.ai.opacity(0)], center: .center, startRadius: 0, endRadius: 150))
                .frame(width: 300, height: 300)
                .offset(x: 120, y: 300)
        }
    }

    private var appleHealthSheet: some View {
        NavigationStack {
            ZStack {
                Pulse.canvasFallback.ignoresSafeArea()
                ScrollView(showsIndicators: false) {
                    AppleHealthCard(vm: vm)
                        .padding(16)
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(.hidden, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Text("Apple Health")
                        .font(.pulse(size: 17, weight: .bold, design: .rounded))
                        .foregroundColor(Pulse.textPrimary)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button(Tr.t("Close")) { showAppleHealth = false }
                        .foregroundColor(Pulse.textSecondary)
                }
            }
        }
    }

    // MARK: - Hero action

    private func checkInHero(proxy: ScrollViewProxy) -> some View {
        let sleepLine: String = {
            if let h = SleepSource.lastNight(fallback: vm.applHealthSleepHours) {
                return Tr.f("You slept %@ last night", DurationText.hm(h))
            }
            return Tr.t("Add last night's sleep to see your score")
        }()
        return VStack(alignment: .leading, spacing: 12) {
            Text(verbatim: sleepLine)
                .font(.pulse(size: 15, weight: .semibold, design: .rounded))
                .foregroundColor(Pulse.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
            Button {
                Haptics.medium()
                withAnimation(Pulse.Motion.standard) { proxy.scrollTo("healthCheckIn", anchor: .top) }
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "square.and.pencil")
                        .font(.pulse(size: 15, weight: .bold))
                    Text("Log how you feel")
                        .font(.pulse(size: 16, weight: .bold, design: .rounded))
                }
                .foregroundColor(Pulse.onFill)
                .frame(maxWidth: .infinity, minHeight: 52)
                .background(Pulse.ai, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .contentShape(Rectangle())
            }
            .buttonStyle(PulsePrimaryPress())
        }
        .pulseCard(tint: Pulse.ai, radius: 24, padding: 16)
    }

    // MARK: - Hero

    private var wellnessHero: some View {
        HStack(alignment: .center, spacing: 18) {
            Button {
                if readinessReport != nil { showReadinessDetail = true }
            } label: {
                ZStack {
                    PulseRing(
                        progress: hasAnyWellnessInput ? wellnessScore / 100 : 0,
                        size: 112,
                        lineWidth: 11,
                        color: wellnessColor,
                        showGlow: hasAnyWellnessInput
                    )
                    Text(hasAnyWellnessInput ? "\(Int(wellnessScore))" : "—")
                        .font(.pulse(size: 36, weight: .black, design: .rounded))
                        .foregroundColor(Pulse.textPrimary)
                        .monospacedDigit()
                        .contentTransition(.numericText())
                }
            }
            .buttonStyle(PulsePress())
            .accessibilityLabel(hasAnyWellnessInput
                ? Tr.f("Recovery %lld, %@", Int(wellnessScore), Tr.t(wellnessLabel))
                : Tr.t("No data yet"))

            VStack(alignment: .leading, spacing: 4) {
                Text(verbatim: Tr.t(wellnessLabel))
                    .font(.pulse(size: 20, weight: .bold, design: .rounded))
                    .foregroundColor(Pulse.text(on: wellnessColor))
                if readinessReport != nil {
                    Button { showReadinessDetail = true } label: {
                        Text(verbatim: Tr.t("Sleep, heart rate variability and resting heart rate vs your norm"))
                            .font(.pulse(.caption))
                            .foregroundColor(Pulse.textSecondary)
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)
                    }
                    .buttonStyle(.plain)
                } else if !hasAnyWellnessInput {
                    Text("Wear your watch or log a check-in to get a score.")
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Text(Tr.t("Estimate, not medical."))
                    .font(.pulse(.caption))
                    .foregroundColor(Pulse.textSecondary)
                Button {
                    whyItem = scoreWhy()
                    Haptics.light()
                } label: {
                    Text("How this score is made")
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.hydrationText)
                        .frame(minHeight: 44)
                }
                dataSourceChip
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 8)
        .opacity(hasAppeared ? 1 : 0)
        .scaleEffect(hasAppeared ? 1 : 0.95)
    }

    /// No data yet: no giant empty ring. One calm line; the single hero action
    /// is the "Log how you feel" card above.
    private var wellnessEmptyHero: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(verbatim: Tr.t("No data yet"))
                .font(.pulse(size: 20, weight: .bold, design: .rounded))
                .foregroundColor(Pulse.textPrimary)
            Text(verbatim: Tr.t("Wear your watch or log a check-in to get a score."))
                .font(.pulse(size: 15, weight: .medium))
                .foregroundColor(Pulse.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 4)
        .opacity(hasAppeared ? 1 : 0)
    }

    /// What goes into the score, moved out of the hero (was three tiny
    /// grey sentences) into one tap-to-read sheet.
    private func scoreWhy() -> WhyItem {
        var rows: [(label: String, text: String)] = []
        if let recovery = readinessReport?.score ?? vm.recoveryScore {
            rows.append((Tr.t("Recovery"), Tr.f("%lld / 100 from heart rate variability, resting heart rate and sleep", recovery)))
        }
        if let sleep = SleepSource.lastNight(fallback: vm.applHealthSleepHours) {
            rows.append((Tr.t("Sleep"), Tr.f("%@ last night", DurationText.hm(sleep))))
        }
        if hasManualWellnessInput, let log = vm.todaysLog {
            let energy = ["Low", "OK", "High"][max(0, min(2, log.energyLevel - 1))]
            rows.append((Tr.t("Logged today"), Tr.f("Pain %lld/10 · Energy %@", log.jointPainLevel, Tr.t(energy))))
        }
        rows.append((Tr.t("Weighting"),
                     Tr.t("Recovery counts most (60%), sleep and what you log 20% each. Missing inputs are left out and the rest re-weighted.")))

        var note: String? = nil
        if !hasAnyWellnessInput {
            note = Tr.t("Appears after about 7 days of Apple Watch data, or once you log pain or energy today.")
        } else if let n = readinessReport?.earlyEstimateNote {
            note = Tr.t(n)
        } else if wellnessInputCount < 2 {
            note = Tr.f("Early estimate · based on %lld of 3 inputs", wellnessInputCount)
        } else if !hasBiometricScore && !vm.hasWearableData && vm.healthKitAuthorized {
            note = Tr.t("Based on manual logs only — connect a wearable for biometric-driven scoring")
        }
        return WhyItem(
            title: Tr.t("How this score is made"),
            value: hasAnyWellnessInput ? "\(Int(wellnessScore)) · \(Tr.t(wellnessLabel))" : "—",
            rows: rows,
            note: note
        )
    }

    // MARK: - Data source chip

    private struct SourceState {
        let label: String
        let icon: String
        let color: Color
        let live: Bool
    }

    /// Single compact status. Wording separates "paired/connected" from
    /// "actually worn" (a watch that is paired but off the wrist produces no
    /// readings) — see WatchSessionManager.wearState.
    private var sourceState: SourceState {
        // Read each @Observable singleton directly (computed passthroughs
        // on LiveHRManager would not trigger SwiftUI updates).
        let watch = WatchSessionManager.shared
        let ble = BLEHeartRateManager.shared
        let hasBLE = ble.currentBPM != nil
        let hasWatchHR: Bool = {
            guard watch.watchHeartRate != nil, let ts = watch.watchHeartRateTimestamp else { return false }
            return Date().timeIntervalSince(ts) < 30
        }()
        if hasBLE || hasWatchHR {
            return SourceState(label: Tr.f("Live · %@", hasBLE ? "BLE" : "Watch"),
                               icon: "waveform.path.ecg", color: Pulse.positive, live: true)
        }
        // Dec 30 (wife's Amazfit): another watch's heart rate in Apple Health counts as a source,
        // instead of "No watch".
        if watch.wearState != .worn, let name = watch.otherWearableName, let ts = watch.otherWearableDate,
           Date().timeIntervalSince(ts) < 12 * 3600 {
            return SourceState(label: NCopy.f("%@ · last reading %@", "%@ · son ölçmə %@", name, ts.clock24),
                               icon: "heart.fill", color: Pulse.recovery, live: false)
        }
        guard watch.hasActivated else {
            return SourceState(label: Tr.t("Checking…"), icon: "applewatch", color: Pulse.textSecondary, live: false)
        }
        switch watch.wearState {
        case .worn:
            return SourceState(label: Tr.t("Watch on wrist"), icon: "applewatch", color: Pulse.recovery, live: false)
        case .noWatch:
            return SourceState(label: Tr.t("No watch"), icon: "applewatch.slash", color: Pulse.textSecondary, live: false)
        case .unknown:
            return SourceState(label: Tr.t("Checking…"), icon: "applewatch", color: Pulse.textSecondary, live: false)
        case .notWorn:
            // Only call it "not worn" after 12 h with nothing; before that show the last reading.
            if let ts = watch.watchHeartRateTimestamp, Date().timeIntervalSince(ts) < 12 * 3600 {
                return SourceState(label: Tr.f("Last reading %@", ts.clock24),
                                   icon: "applewatch", color: Pulse.textSecondary, live: false)
            }
            return SourceState(label: watch.isWatchAppInstalled ? Tr.t("Watch not worn") : Tr.t("Watch paired"),
                               icon: "applewatch.slash", color: Pulse.textSecondary, live: false)
        }
    }

    private var dataSourceChip: some View {
        let s = sourceState
        return Button {
            whyItem = sourceWhy(s)
            Haptics.light()
        } label: {
            HStack(spacing: 6) {
                if s.live {
                    Circle().fill(s.color).frame(width: 7, height: 7)
                }
                Image(systemName: s.icon)
                    .font(.pulse(.caption))
                Text(s.label)
                    .font(.pulse(.caption))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .foregroundColor(s.color)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(Capsule().fill(s.color.opacity(0.12)))
            .frame(minHeight: 44, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(s.label)
        .accessibilityHint(Tr.t("Shows data source details"))
    }

    /// The long explanations that used to sit in the banner now live here.
    private func sourceWhy(_ s: SourceState) -> WhyItem {
        let watch = WatchSessionManager.shared
        var rows: [(label: String, text: String)] = []
        rows.append((Tr.t("Status"), s.live
            ? Tr.t("Live heart rate is streaming right now.")
            : (watch.hasActivated ? watch.connectionLabel : Tr.t("Checking…"))))
        let freshest = [watch.lastWatchSampleDate, watch.watchHeartRateTimestamp].compactMap { $0 }.max()
        if let freshest, let day = HealthFreshness.label(for: freshest) {
            rows.append((Tr.t("Last watch reading"), "\(day) · \(freshest.clock24)"))
        }
        let note: String? = (!watch.isConnected && !s.live)
            ? Tr.t("Connect Apple Watch or BLE HR monitor for real-time data")
            : nil
        return WhyItem(title: Tr.t("Data source"), value: s.label, rows: rows, note: note)
    }

    // MARK: - Section scaffolding

    private func sectionHeader(_ title: String, icon: String, color: Color,
                               actionLabel: String? = nil, action: (() -> Void)? = nil) -> some View {
        HStack(spacing: 8) {
            Image(systemName: icon)
                .font(.pulse(size: 13, weight: .bold))
                .foregroundColor(color)
                .frame(width: 28, height: 28)
                .background(color.opacity(0.14))
                .clipShape(Circle())
            Text(verbatim: Tr.t(title))
                .font(.pulse(size: 18, weight: .bold, design: .rounded))
                .foregroundColor(Pulse.textPrimary)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 8)
            if let action, let actionLabel {
                Button {
                    Haptics.light()
                    action()
                } label: {
                    HStack(spacing: 3) {
                        Text(verbatim: Tr.t(actionLabel))
                            .font(.pulse(.caption))
                        Image(systemName: "chevron.right")
                            .font(.pulse(size: 13, weight: .bold))
                    }
                    .foregroundColor(Pulse.textSecondary)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
    }

    private let tileColumns = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]

    // MARK: - Metric tile helpers

    private var history: [DailySummary] { BiometricStore.shared.history }

    private func workoutsThisWeek() -> Int {
        let pid = ActiveProfile.id
        let from = Calendar.current.date(byAdding: .day, value: -7, to: Date()) ?? Date()
        let d = FetchDescriptor<TrainingSession>(predicate: #Predicate<TrainingSession> { $0.profileId == pid && $0.isCompleted == true && $0.date >= from })
        return (try? modelContext.fetchCount(d)) ?? 0
    }

    private func compact(_ n: Double) -> String {
        n >= 1000 ? String(format: "%.1fk", n / 1000) : String(format: "%.0f", n)
    }

    private func tileWhy(title: String, valueText: String, freshness: String?, series: VitalSeries?,
                         format: (Double) -> String, meaning: String) -> WhyItem {
        var rows: [(label: String, text: String)] = []
        if let f = freshness { rows.append((Tr.t("Updated"), f)) }
        if let b = series?.baseline, let band = series?.band {
            rows.append((Tr.t("Your usual"),
                         Tr.f("%@ · average of your previous %lld days, usual range ±%@",
                              format(b), series?.baselineDays ?? 0, format(band))))
        } else {
            rows.append((Tr.t("Your usual"),
                         Tr.f("Learning your usual — %lld of 7 days", series?.baselineDays ?? 0)))
        }
        rows.append((Tr.t("Source"), Tr.t("Apple Health (Apple Watch or iPhone)")))
        rows.append((Tr.t("What it means"), Tr.t(meaning)))
        return WhyItem(title: title, value: valueText, rows: rows,
                       note: Tr.t("Compared with your own history, not a population average."))
    }

    // MARK: - Vitals

    private var vitalsSection: some View {
        let hrSeries = VitalSeries.make(history: history, sampleDate: vm.restingHRTimestamp, floor: 1) { $0.restingHR }
        let hrvSeries = VitalSeries.make(history: history, sampleDate: vm.hrvTimestamp, floor: 2) { $0.hrv }
        let spo2Series = VitalSeries.make(history: history, sampleDate: vm.bloodOxygenTimestamp, floor: 0.5) { $0.bloodOxygen }
        let respSeries = VitalSeries.make(history: history, sampleDate: vm.respiratoryRateTimestamp, floor: 0.5) { $0.respiratoryRate }

        let ble = BLEHeartRateManager.shared
        let watch = WatchSessionManager.shared
        let liveBPM: Int? = ble.currentBPM ?? {
            if let bpm = watch.watchHeartRate, let ts = watch.watchHeartRateTimestamp,
               Date().timeIntervalSince(ts) < 30 { return bpm }
            return nil
        }()

        // Only readings outside your usual range get rows; normal ones fold into one line.
        func off(_ cur: Double?, _ ser: VitalSeries?) -> Bool {
            guard let c = cur, let b = ser?.baseline, let band = ser?.band else { return false }
            return abs(c - b) > band
        }
        var offNames: [String] = []
        if off(vm.applHealthRestingHR.map(Double.init), hrSeries) { offNames.append(Tr.t("Resting heart rate")) }
        if off(vm.applHealthHRV, hrvSeries) { offNames.append(Tr.t("Heart recovery")) }
        if off(vm.applHealthBloodOxygen, spo2Series) { offNames.append(Tr.t("Blood oxygen")) }
        if off(vm.applHealthRespiratoryRate, respSeries) { offNames.append(Tr.t("Breathing")) }
        let allUsual = offNames.isEmpty
        return VStack(alignment: .leading, spacing: 12) {
            sectionHeader("Vitals", icon: "waveform.path.ecg", color: Pulse.vitals,
                          actionLabel: Tr.t("See all"), action: { showAppleHealth = true })

            Text(verbatim: allUsual
                 ? Tr.t("Heart, breathing and blood oxygen are all usual")
                 : Tr.f("%lld readings are not usual: %@", offNames.count, offNames.joined(separator: ", ")))
                .font(.pulse(size: 14, weight: .semibold))
                .foregroundColor(allUsual ? Pulse.positive : Pulse.warning)

            // The numbers always show, even when everything is usual (no empty tiles).
            HStack(spacing: 10) {
                ForEach([(Tr.t("Heart"), vm.applHealthRestingHR.map { "\($0) " + Tr.t("bpm") }),
                         (Tr.t("Breathing"), vm.applHealthRespiratoryRate.map { String(format: "%.0f ", $0) + Tr.t("/min") }),
                         (Tr.t("Oxygen"), vm.applHealthBloodOxygen.map { String(format: "%.0f%%", $0) })], id: \.0) { item in
                    VStack(spacing: 2) {
                        Text(verbatim: item.1 ?? "–").font(.pulse(size: 17, weight: .bold, design: .rounded)).foregroundColor(Pulse.textPrimary)
                        Text(verbatim: item.0).font(.pulse(size: 13)).foregroundColor(Pulse.textSecondary)
                    }
                    .frame(maxWidth: .infinity, minHeight: 56)
                    .pulseSurface(padding: 6)
                }
            }

            if !allUsual || liveBPM != nil || !vm.healthKitAuthorized {
            LazyVGrid(columns: tileColumns, spacing: 12) {
                if let bpm = liveBPM {
                    HealthVitalTile(
                        icon: "heart.fill", label: "Live", value: "\(bpm)", unit: "bpm",
                        color: LiveHRManager.shared.zone(for: bpm)?.color ?? Pulse.vitals,
                        freshness: Tr.t("Live"), freshnessIsLive: true,
                        caption: ble.currentBPM != nil ? "BLE" : "Watch",
                        action: {
                            whyItem = WhyItem(
                                title: Tr.t("Live"), value: "\(bpm) bpm",
                                rows: [(Tr.t("Source"), ble.currentBPM != nil ? "BLE" : "Watch")],
                                note: Tr.t("Live heart rate is streaming right now."))
                        })
                }

                HealthVitalTile(
                    icon: "heart.fill", label: "Rest HR",
                    value: vm.applHealthRestingHR.map { "\($0)" }, unit: "bpm", color: Pulse.vitals,
                    current: vm.applHealthRestingHR.map(Double.init), series: hrSeries,
                    // Lower than your own baseline = better recovered; a sustained rise
                    // can flag strain or illness (Buchheit 2014, Front Physiol 5:73).
                    polarity: .lowerBetter, deltaFormat: "%+.0f bpm",
                    // Dec 30: say when the value is worked out from plain readings (Amazfit and others).
                    freshness: vm.restingHRIsEstimate
                        ? [HealthFreshness.label(for: vm.restingHRTimestamp), NCopy.t("estimate", "təxmini")].compactMap { $0 }.joined(separator: " · ")
                        : HealthFreshness.label(for: vm.restingHRTimestamp),
                    showsClock: !HealthFreshness.isToday(vm.restingHRTimestamp),
                    action: {
                        whyItem = tileWhy(
                            title: Tr.t("Rest HR"), valueText: vm.applHealthRestingHR.map { "\($0) bpm" } ?? "—",
                            freshness: HealthFreshness.label(for: vm.restingHRTimestamp), series: hrSeries,
                            format: { String(format: "%.0f bpm", $0) },
                            meaning: Tr.t("Lower than your usual generally means better recovery; a rise of several beats can signal strain or illness."))
                    })

                HealthVitalTile(
                    icon: "waveform.path.ecg", label: Tr.t("Heart recovery"),
                    value: vm.applHealthHRV.map { String(format: "%.0f", $0) }, unit: "ms", color: Pulse.recovery,
                    current: vm.applHealthHRV, series: hrvSeries,
                    // Higher than own baseline = better autonomic recovery
                    // (Plews et al. 2013; Shaffer & Ginsberg 2017).
                    polarity: .higherBetter, deltaFormat: "%+.0f ms",
                    freshness: HealthFreshness.label(for: vm.hrvTimestamp),
                    showsClock: !HealthFreshness.isToday(vm.hrvTimestamp),
                    action: {
                        whyItem = tileWhy(
                            title: Tr.t("Heart rate variability"), valueText: vm.applHealthHRV.map { String(format: "%.0f ms", $0) } ?? "—",
                            freshness: HealthFreshness.label(for: vm.hrvTimestamp), series: hrvSeries,
                            format: { String(format: "%.0f ms", $0) },
                            meaning: Tr.t("Higher than your usual generally means your body is recovering well. It varies a lot day to day, so watch the trend."))
                    })

                HealthVitalTile(
                    icon: "lungs.fill", label: "SpO₂",
                    value: vm.applHealthBloodOxygen.map { String(format: "%.0f", $0) }, unit: "%", color: Pulse.hydration,
                    current: vm.applHealthBloodOxygen, series: spo2Series,
                    polarity: .higherBetter, deltaFormat: "%+.1f%%",
                    freshness: HealthFreshness.label(for: vm.bloodOxygenTimestamp),
                    showsClock: !HealthFreshness.isToday(vm.bloodOxygenTimestamp),
                    action: {
                        whyItem = tileWhy(
                            title: Tr.t("SpO₂"), valueText: vm.applHealthBloodOxygen.map { String(format: "%.0f%%", $0) } ?? "—",
                            freshness: HealthFreshness.label(for: vm.bloodOxygenTimestamp), series: spo2Series,
                            format: { String(format: "%.1f%%", $0) },
                            // Normal resting saturation 94–98%+ (O'Driscoll et al. 2017, BTS guideline).
                            meaning: Tr.t("Blood oxygen at rest is usually 95–100%. Wrist readings are estimates, not a medical measurement."))
                    })

                HealthVitalTile(
                    icon: "wind", label: "Resp",
                    value: vm.applHealthRespiratoryRate.map { String(format: "%.0f", $0) }, unit: "/min", color: Pulse.positive,
                    current: vm.applHealthRespiratoryRate, series: respSeries,
                    polarity: .neutral, deltaFormat: "%+.1f /min",
                    freshness: HealthFreshness.label(for: vm.respiratoryRateTimestamp),
                    showsClock: !HealthFreshness.isToday(vm.respiratoryRateTimestamp),
                    action: {
                        whyItem = tileWhy(
                            title: Tr.t("Resp"), valueText: vm.applHealthRespiratoryRate.map { String(format: "%.0f /min", $0) } ?? "—",
                            freshness: HealthFreshness.label(for: vm.respiratoryRateTimestamp), series: respSeries,
                            format: { String(format: "%.1f /min", $0) },
                            // Normal adult respiratory rate 12–20 breaths/min (Barrett et al. 2012).
                            meaning: Tr.t("Adults usually breathe 12–20 times a minute at rest. A clear rise above your usual can be an early sign of illness."))
                    })
            }
            }

            if !vm.healthKitAuthorized {
                PulseEmptyState(
                    icon: "heart.text.square",
                    title: Tr.t("No health data yet"),
                    message: Tr.t("Connect Apple Health and these tiles fill in by themselves."),
                    ctaLabel: Tr.t("Connect Apple Health"),
                    ctaIcon: "heart.fill",
                    accentColor: Pulse.vitals,
                    action: { showAppleHealth = true }
                )
                .pulseCard(tint: Pulse.vitals, radius: 24, padding: 12)
            }

            // One stress card only (StressCard at the top). The 30-day AllostasisCard was a second,
            // contradicting stress number and is no longer shown.
            StressByHourCard()
        }
    }

    // MARK: - Log today (the inputs touched daily)

    private var logTodaySection: some View {
        return VStack(alignment: .leading, spacing: 12) {
            sectionHeader("Check in today", icon: "square.and.pencil", color: Pulse.ai)

            if AdaptiveStore.flareAllowed(isFlareDay: appState.isFlareDay) {
                JointPainCard(vm: vm, appState: appState, modelContext: modelContext)
            }
            if appState.flareEngineEnabled && AdaptiveStore.flareAllowed(isFlareDay: appState.isFlareDay) {
                FlareDayToggle(vm: vm, appState: appState, modelContext: modelContext)
            }
            TrainLinkRow(icon: "pencil", tint: Color(hex: "A594F9"), title: Tr.t("How do you feel?"),
                         value: Tr.t("write")) { showCheckIn = true }
        }
    }

    // MARK: - Everything else, one row per area

    // MARK: - Sağlamlıq E pieces

    private var eHeader: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(Tr.t("Health"))
                .font(.pulse(size: 30, weight: .heavy, design: .rounded))
                .foregroundColor(Pulse.textPrimary)
            Spacer()
            Text(verbatim: {
                let lang = UserDefaults.standard.string(forKey: "paya_language") ?? "system"
                let loc = lang == "system" ? Locale.autoupdatingCurrent : Locale(identifier: lang)
                return Date().formatted(Date.FormatStyle(locale: loc).day().month(.abbreviated))
            }())
            .font(.pulse(size: 14)).foregroundColor(Pulse.textSecondary)
            Menu {
                Button { showAppleHealth = true } label: { Label(Tr.t("Apple Health"), systemImage: "heart.fill") }
                Button { showTrendJournal = true } label: { Label(Tr.t("Trend journal"), systemImage: "book.fill") }
                Button { showRecap = true } label: { Label(Tr.t("My week"), systemImage: "calendar") }
                Button { showBodyMeasures = true } label: { Label(Tr.t("Body measurements"), systemImage: "scalemass.fill") }
                Button { showHealthActivities = true } label: { Label(Tr.t("Health activities"), systemImage: "list.bullet") }
                Button { showSymptomDiet = true } label: { Label(Tr.t("Symptom diet"), systemImage: "heart.text.square") }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.pulse(size: 18, weight: .bold)).foregroundColor(Pulse.textPrimary)
                    .frame(width: 44, height: 44)
                    .background(Circle().fill(Pulse.ink.opacity(0.08)))
            }
            .accessibilityLabel(Text(Tr.t("More")))
        }
        .padding(.top, 4)
    }

    /// Sleep is shown once (Emin, 22 Dec): the Yuxu ring with the score and "6 s 5 dəq" under it.
    private var eSleepScore: Int? {
        guard let s = sleepSummary, let h = s.sleepHours, h > 0 else { return nil }
        let deep = s.sleepDeep.map { $0 / h * 100 }
        let rem = s.sleepREM.map { $0 / h * 100 }
        return Pulse.sleepScore(hours: h, deepPct: deep, remPct: rem)
    }

    private var eSleepText: String? {
        if let h = sleepSummary?.sleepHours, h > 0 { return DurationText.hm(h) }
        if let h = vm.applHealthSleepHours, h > 0 { return DurationText.hm(h) }
        return nil
    }

    /// Heart, breathing and oxygen: how many are inside your usual range, out of those with data.
    private var eVitals: (usual: Int, total: Int) {
        let hr = VitalSeries.make(history: history, sampleDate: vm.restingHRTimestamp, floor: 1) { $0.restingHR }
        let spo2 = VitalSeries.make(history: history, sampleDate: vm.bloodOxygenTimestamp, floor: 0.5) { $0.bloodOxygen }
        let resp = VitalSeries.make(history: history, sampleDate: vm.respiratoryRateTimestamp, floor: 0.5) { $0.respiratoryRate }
        let checks: [(Double?, VitalSeries?)] = [(vm.applHealthRestingHR.map(Double.init), hr),
                                                  (vm.applHealthRespiratoryRate, resp),
                                                  (vm.applHealthBloodOxygen, spo2)]
        var usual = 0, total = 0
        for (cur, ser) in checks {
            guard let c = cur else { continue }
            total += 1
            if let b = ser?.baseline, let band = ser?.band { if abs(c - b) <= band { usual += 1 } } else { usual += 1 }
        }
        return (usual, total)
    }

    /// The advice line always follows today's call, so it can never contradict the verdict.
    private var eAdviceLine: String { appState.todayState.call.sentence }

    @ViewBuilder private var adviceMenu: some View {
        if DailyConsultant.shared.isOn {
            Button { showMorningNote = true } label: { Label(Tr.t("Today's AI note"), systemImage: "sparkles") }
        }
        Button { showWhyE = true } label: { Label(Tr.t("Why?"), systemImage: "questionmark.circle") }
        Button { adviceFeedback = "useful"; BehaviourLog.record("healthAdvice", "useful") } label: {
            Label(Tr.t("Useful"), systemImage: adviceFeedback == "useful" ? "hand.thumbsup.fill" : "hand.thumbsup")
        }
        Button { adviceFeedback = "notUseful"; BehaviourLog.record("healthAdvice", "notUseful") } label: {
            Label(Tr.t("Not useful"), systemImage: adviceFeedback == "notUseful" ? "hand.thumbsdown.fill" : "hand.thumbsdown")
        }
    }

    /// Rows: Hərəkət, Bədən, Vəziyyət jurnalı, Cihazlar və xatırlatmalar, Ekspertlər (sleep lives in the Yuxu ring).
    private var eRows: some View {
        TrainRowGroup {   // Dec 30: one card with hairlines, not 6 look-alike cards
            TrainLinkRow(icon: "figure.walk", tint: Color(hex: "FF7A45"), title: Tr.t("Movement"),
                         value: vm.applHealthSteps.map { HS.num($0) }, grouped: true) { eSheet = .movement }
            TrainLinkRow(icon: "figure.arms.open", tint: Color(hex: "2DD4BF"), title: Tr.t("Body"),
                         value: hasAnyWellnessInput ? "\(Int(wellnessScore))" : nil, grouped: true) { eSheet = .body }
            TrainLinkRow(icon: "book.fill", tint: Color(hex: "F5B544"), title: Tr.t("Journal"),   // Jan 2 2027 (expert review): a plain name for everyone
                         value: trendCount > 0 ? "\(trendCount)" : nil, grouped: true) { eSheet = .condition }
            TrainLinkRow(icon: "applewatch", tint: Color(hex: "60A5FA"), title: Tr.t("Devices and reminders"),
                         value: HSDevices.count > 0 ? "\(HSDevices.count)" : nil, grouped: true) { eSheet = .devices }
            TrainLinkRow(icon: "person.2.fill", tint: Pulse.textSecondary, title: Tr.t("Experts, questions and your week"), grouped: true) { eSheet = .experts }
            // Dec 27 (Emin's pick 2 B): "Səviyyən" = you compared with people your age, from cards Paya already has.
            TrainLinkRow(icon: "chart.bar.xaxis", tint: Pulse.positive,
                         title: NCopy.t("Where you stand", "Səviyyən"), grouped: true) { eSheet = .standing }
        }
    }

    @ViewBuilder
    private func eSheetView(_ which: HealthESheet) -> some View {
        switch which {
        case .sleep:
            NutritionCardSheet(title: Tr.t("Sleep")) {
                SleepScoreCard()
                SleepTrackerCard(vm: vm, appState: appState, modelContext: modelContext)
                sleepContent
            }
        case .stress:
            NutritionCardSheet(title: Tr.t("Body stress")) { StressCard() }
        case .vitals:
            NutritionCardSheet(title: Tr.t("Vitals")) { vitalsSection }
        case .movement:
            HSSheet(title: Tr.t("Movement")) { movementContent }
        case .body:
            HSSheet(title: Tr.t("Body")) { bodyContent }
        case .condition:
            HSSheet(title: Tr.t("Journal")) { conditionContent }
        case .devices:
            HSSheet(title: Tr.t("Devices and reminders")) { devicesContent }
        case .experts:
            HSSheet(title: Tr.t("Experts, questions and your week")) { expertsContent }
        case .standing:
            NutritionCardSheet(title: NCopy.t("Compared with your age", "Yaşıdlarınla müqayisə")) {
                FitnessAgeCard()
                BiologicalAgeCard()
                VO2MaxCard()
            }
        case .advice:
            NutritionCardSheet(title: Tr.t("Today's advice")) {
                Text(verbatim: appState.todayState.call.sentence)
                    .font(.pulse(size: 17, weight: .semibold)).foregroundColor(Pulse.textPrimary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                VStack(spacing: 8) {
                    adviceFact("moon.fill", Tr.t("Sleep"), eSleepText ?? "—")
                    adviceFact("figure.walk", Tr.t("Steps"), vm.applHealthSteps.map { $0.formatted() } ?? "—")
                    adviceFact("heart.fill", Tr.t("Recovery"), (readinessReport?.score ?? vm.recoveryScore).map { "\($0)" } ?? "—")
                }
                if let n = narrative {
                    ForEach([n.headline] + n.supporting) { point in
                        Label { Text(verbatim: point.text).font(.pulse(size: 15)).foregroundColor(Pulse.textPrimary) }
                            icon: { Image(systemName: point.icon).foregroundColor(Color(hex: point.colorHex)) }
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
        }
    }

    private func adviceFact(_ icon: String, _ title: String, _ value: String) -> some View {
        HStack {
            Label(title, systemImage: icon).font(.pulse(size: 15)).foregroundColor(Pulse.textSecondary)
            Spacer()
            Text(verbatim: value).font(.pulse(size: 15, weight: .semibold)).foregroundColor(Pulse.textPrimary).monospacedDigit()
        }
        .padding(.horizontal, 14).frame(minHeight: 48)
        .pulseSurface(padding: 0)
    }

    private var moreSections: some View {
        VStack(alignment: .leading, spacing: 10) {
            PulseCollapsible(title: "Sleep", icon: "bed.double.fill", color: Pulse.ai) { sleepContent }
            PulseCollapsible(title: "Movement", icon: "figure.walk", color: Pulse.energy) { movementContent }
            PulseCollapsible(title: "Body", icon: "figure.arms.open", color: Pulse.warning) { bodyContent }
            PulseCollapsible(title: "Journal", icon: "cross.case.fill", color: Pulse.critical) { conditionContent }
            PulseCollapsible(title: "Devices and reminders", icon: "applewatch", color: Pulse.recovery) { devicesContent }
        }
    }

    @ViewBuilder private var sleepContent: some View {
                // Stage chart + past nights (tap to open), then the smart alarm card
                SleepHypnogramCard()
                SmartAlarmCard()
                // Sleep debt — accumulated deficit with decay model
                // (Van Dongen 2003), grounded in NSF 7-9h recommendation
                SleepDebtCard()
                SleepTargetCard()
                }

    // MARK: Hərəkət (mock: two tiles, then one list)

    @ViewBuilder private var movementContent: some View {
        // Cumulative metrics: today's running total is not compared with full
        // days, so the caption shows the user's typical full-day average instead.
        let stepsSeries = VitalSeries.make(history: history, sampleDate: nil, partialToday: true, floor: 500) { $0.steps.map(Double.init) }
        let energySeries = VitalSeries.make(history: history, sampleDate: nil, partialToday: true, floor: 25) { $0.activeEnergy }
        HStack(spacing: 10) {
            HSTile(label: Tr.t("Steps"),
                   value: vm.applHealthSteps.map { HS.num($0) } ?? "—",
                   caption: stepsSeries?.baseline.map { Tr.f("Avg %@ / day", hsCompact($0)) },
                   action: {
                       whyItem = tileWhy(
                           title: Tr.t("Steps"), valueText: vm.applHealthSteps.map { HS.num($0) } ?? "—",
                           freshness: vm.applHealthSteps == nil ? nil : Tr.t("Today"), series: stepsSeries,
                           format: { hsCompact($0) },
                           meaning: "Steps so far today. Your usual is a full-day average, so it is normal to be below it until evening.")
                   })
            // "≈" marks calories estimated from steps (no watch energy today).
            HSTile(label: Tr.t("Active calories"),
                   value: vm.applHealthEnergyBurned.map { (vm.energyIsEstimate ? "≈" : "") + HS.num($0) } ?? "—",
                   caption: Tr.t("kcal") + (energySeries?.baseline.map { " · " + Tr.f("Avg %@ / day", hsCompact($0)) } ?? ""),
                   action: {
                       whyItem = tileWhy(
                           title: Tr.t("Burned"), valueText: vm.applHealthEnergyBurned.map { "\(HS.num($0)) \(Tr.t("kcal"))" } ?? "—",
                           freshness: vm.applHealthEnergyBurned == nil ? nil : (vm.energyIsEstimate ? Tr.t("Estimate from steps") : Tr.t("Today")),
                           series: energySeries,
                           format: { hsCompact($0) + " " + Tr.t("kcal") },
                           meaning: "Active calories burned so far today, not including resting metabolism.")
                   })
        }
        HSList {
            HSGoalsRow(modelContext: modelContext)
            HSDivider()
            HSMindfulRow()
            HSDivider()
            HSOutdoorRow()
            HSDivider()
            HSActivitiesRow(onOpen: { showHealthActivities = true })
        }
    }

    /// "12,9k" with the app's decimal mark.
    private func hsCompact(_ n: Double) -> String {
        n >= 1000 ? HS.num(n / 1000, digits: 1) + "k" : HS.num(n)
    }

    // MARK: Bədən (mock: Çiçəklənir ring, list, notes)

    @ViewBuilder private var bodyContent: some View {
        Button { Haptics.select(); eDetail = .flourish } label: {
            HStack(spacing: 16) {
                HealthGlowRing(progress: hasAnyWellnessInput ? Double(wellnessScore) / 100 : 0,
                               c1: wellnessColor, c2: wellnessColor, size: 72,
                               label: hasAnyWellnessInput ? "\(Int(wellnessScore))" : "—", lineWidth: 8)
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: Tr.t(wellnessLabel))
                        .font(.pulse(size: 16, weight: .semibold)).foregroundColor(Pulse.textPrimary)
                    Text(verbatim: Tr.t("How this score is worked out"))
                        .font(.pulse(size: 13)).foregroundColor(HS.tx2)
                }
                Spacer(minLength: 4)
                Image(systemName: "chevron.right").font(.pulse(size: 13, weight: .bold)).foregroundColor(HS.tx3)
            }
            .padding(16)
            .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(HS.card))
            .contentShape(Rectangle())
        }
        .buttonStyle(PulsePress())

        HSList {
            HSRow(icon: "scalemass.fill", tint: HS.teal, title: Tr.t("Body measurements"), sub: weightText,
                  action: { showBodyMeasures = true })
            HSDivider()
            HSBloodPressureRow()
            HSDivider()
            HSBathroomRow()
        }

        // Cycle-aware adaptation — menstrual phase × training/nutrition
        // (McNulty 2020, Oosthuyse 2010, Hewett 2007, Barr 1995). Shows only when cycle data exists.
        CycleAwareCard(sexRaw: appState.profile.sexRaw)

        TextField(text: $notesText,
                  prompt: Text(verbatim: Tr.t("Symptoms, thoughts, observations")).foregroundColor(HS.tx3),
                  axis: .vertical) { Text(Tr.t("Notes")) }
            .font(.pulse(size: 16)).foregroundColor(Pulse.textPrimary)
            .lineLimit(4...8)
            .padding(12)
            .frame(minHeight: 110, alignment: .topLeading)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(HS.chip))
            .onChange(of: notesText) { _, val in vm.updateNotes(val, context: modelContext) }
        HSButton(title: Tr.t("Save note"), primary: false) {
            vm.updateNotes(notesText, context: modelContext)
            UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        }
    }

    private var weightText: String {
        let kg = appState.profile.currentWeightKg
        let lbs = appState.profile.prefersLbs
        return HS.num(lbs ? kg * WeightUnit.lbPerKg : kg, digits: 1) + " " + WeightUnit.label(lbs)
    }

    /// "Bu bal necə hesablanır": the parts behind the body score.
    @ViewBuilder private var flourishContent: some View {
        HStack {
            Spacer()
            HealthGlowRing(progress: hasAnyWellnessInput ? Double(wellnessScore) / 100 : 0,
                           c1: wellnessColor, c2: wellnessColor, size: 110,
                           label: hasAnyWellnessInput ? "\(Int(wellnessScore))" : "—")
            Spacer()
        }
        HSList {
            HSRow(title: Tr.t("Recovery"), value: (readinessReport?.score ?? vm.recoveryScore).map { "\($0)" } ?? "—", chevron: false)
            HSDivider()
            HSRow(title: Tr.t("Sleep"), value: eSleepText ?? "—", chevron: false)
            HSDivider()
            HSRow(title: Tr.t("Heart recovery"), value: vm.applHealthHRV.map { HS.num($0) + " ms" } ?? "—", chevron: false)
            HSDivider()
            HSRow(title: Tr.t("Resting heart rate"), value: vm.applHealthRestingHR.map { "\($0) " + Tr.t("bpm") } ?? "—", chevron: false)
            if hasManualWellnessInput, let log = vm.todaysLog {
                HSDivider()
                HSRow(title: Tr.t("Pain"), value: "\(log.jointPainLevel)/10", chevron: false)
                HSDivider()
                HSRow(title: Tr.t("Energy"), value: "\(log.energyLevel)/3", chevron: false)
            }
        }
        Text(verbatim: Tr.t("Recovery 60% · Sleep 20% · Feeling 20%"))
            .font(.pulse(size: 13)).foregroundColor(HS.tx2)
            .frame(maxWidth: .infinity)
    }

    // MARK: Vəziyyət jurnalı (mock: Trend jurnalı, Mənim həftəm, Vəziyyət təhlili, Yeni qeyd)

    @ViewBuilder private var conditionContent: some View {
        HSList {
            HSRow(icon: "book.fill", tint: HS.food, title: Tr.t("Trend journal"),
                  sub: Tr.f("%lld entries", trendCount), action: { showTrendJournal = true })
            HSDivider()
            HSRow(icon: "calendar", tint: HS.blue, title: Tr.t("My week"), action: { eDetail = .recap })
            if appState.flareEngineEnabled {   // Jan 2 2027: condition-only (ConditionGate)
                HSDivider()
                HSRow(icon: "chart.line.uptrend.xyaxis", tint: HS.teal, title: Tr.t("Condition analysis"),
                      action: { eDetail = .conditionInsights })
            }
        }
        HSList {
            if AdaptiveStore.flareAllowed(isFlareDay: appState.isFlareDay) {
                HSRow(icon: "flame.fill", tint: HS.bad, title: Tr.t("Flare risk"), action: { eDetail = .flareRisk })
                HSDivider()
            }
            HSRow(icon: "list.bullet.clipboard", tint: HS.purple, title: Tr.t("Symptoms"), action: { eDetail = .symptoms })
            HSDivider()
            HSRow(icon: "pills.fill", tint: HS.blue, title: Tr.t("Medications"), action: { eDetail = .medications })
            HSDivider()
            HSRow(icon: "figure.strengthtraining.traditional", tint: HS.accent, title: Tr.t("Soreness and training"),
                  action: { eDetail = .soreness })
            HSDivider()
            // Closed-loop tracking — did what you tried actually work.
            HSRow(icon: "flask.fill", tint: HS.good, title: Tr.t("Experiments"), action: { eDetail = .experiments })
        }
        HSButton(title: Tr.t("New entry"), icon: "pencil") { eDetail = .checkIn }
    }

    private func loadTrendCount() {
        trendCount = NarrativeHistoryStore.recent(days: 60, context: modelContext).count
    }

    // MARK: Cihazlar və xatırlatmalar (mock: devices, reminders)

    @ViewBuilder private var devicesContent: some View {
        HSLabel(Tr.t("Devices"))
        HSList {
            HSRow(icon: "applewatch", tint: HS.blue, title: "Apple Watch",
                  sub: HSDevices.watchOn ? Tr.t("Connected") : Tr.t("Not connected"),
                  subColor: HSDevices.watchOn ? HS.good : HS.tx2, chevron: false,
                  action: { showAppleHealth = true }) {
                HSChip(label: HSDevices.watchOn ? Tr.t("Manage") : Tr.t("Connect")) { showAppleHealth = true }
            }
            HSDivider()
            HSRow(icon: "figure.walk.motion", tint: HS.teal, title: "Fitbit",
                  sub: HSDevices.fitbitOn ? Tr.t("Connected") : Tr.t("Not connected"),
                  subColor: HSDevices.fitbitOn ? HS.good : HS.tx2, chevron: false,
                  action: { eDetail = .connectWearable }) {
                HSChip(label: HSDevices.fitbitOn ? Tr.t("Manage") : Tr.t("Connect")) { eDetail = .connectWearable }
            }
            HSDivider()
            NavigationLink { HeartRateMonitorView() } label: {
                HSRow(icon: "heart.circle", tint: Pulse.hydration, title: Tr.t("Heart Rate Monitor"),
                      sub: HSDevices.strapName ?? Tr.t("Add a heart-rate strap"),
                      subColor: HSDevices.strapName != nil ? HS.good : HS.tx2)
            }
            .buttonStyle(.plain)
        }

        HSLabel(Tr.t("Reminders"))
        HSList {
            reminderToggle(.hydration, Tr.t("Hydration reminders"))
            HSDivider()
            reminderToggle(.recovery, Tr.t("Recovery prompts"))
            if AdaptiveStore.flareAllowed(isFlareDay: appState.isFlareDay) {
                HSDivider()
                reminderToggle(.flareRisk, Tr.t("Flare-risk alerts"))
            }
        }

        HSLabel(Tr.t("More"))
        HSList {
            HSRow(icon: "sparkles", tint: HS.accent, title: Tr.t("Daily health consultant"),
                  sub: DailyConsultant.shared.isOn ? Tr.t("On") : Tr.t("Off"), action: { eDetail = .consultant })
            HSDivider()
            HSRow(icon: "checkmark.circle", tint: HS.good, title: Tr.t("Today's action"), action: { eDetail = .dailyAction })
            HSDivider()
            NavigationLink { FocusModeSettingsView() } label: {
                HSRow(icon: "moon.fill", tint: Pulse.aiText, title: Tr.t("Focus mode during workouts"),
                      sub: (FocusModeManager.shared.isEnabled || UserDefaults.standard.bool(forKey: "paya_fitness_focus_set")) ? Tr.t("On") : Tr.t("Off"))
            }
            .buttonStyle(.plain)
        }
    }

    private func reminderToggle(_ c: NotificationCategory, _ title: String) -> some View {
        HSToggleRow(title: title, isOn: Binding(
            get: { appState.profile.notificationCategoryEnabled[c.rawValue] ?? false },
            set: { appState.profile.notificationCategoryEnabled[c.rawValue] = $0 }))
    }

    // MARK: Ekspertlər, suallar və həftən (mock: four rows)

    @ViewBuilder private var expertsContent: some View {
        HSList {
            HSRow(icon: "person.2.fill", tint: HS.tx2, title: Tr.t("Experts"),
                  sub: DailyConsultant.shared.isOn ? Tr.t("On") : Tr.t("Off"), action: { eDetail = .consultant })
            HSDivider()
            HSRow(icon: "questionmark.bubble", tint: HS.tx2, title: Tr.t("Questions"), action: { eDetail = .ask })
            HSDivider()
            HSRow(icon: "calendar", tint: HS.tx2, title: Tr.t("My week"), action: { eDetail = .recap })
            HSDivider()
            HSRow(icon: "square.and.arrow.up", tint: HS.tx2, title: Tr.t("Share cards"), action: { eDetail = .share })
            HSDivider()
            HSRow(icon: "book.fill", tint: HS.tx2, title: Tr.t("Trend journal"),
                  sub: Tr.f("%lld entries", trendCount), action: { showTrendJournal = true })
        }
    }

    /// Cards that open one level deeper from the row sheets.
    @ViewBuilder private func eDetailView(_ d: HealthEDetail) -> some View {
        switch d {
        case .flourish:
            HSSheet(title: Tr.t(wellnessLabel)) { flourishContent }
                .presentationDetents([.medium, .large])
        case .conditionInsights:
            HSSheet(title: Tr.t("Condition analysis")) { ConditionInsightsCard() }
        case .flareRisk:
            HSSheet(title: Tr.t("Flare risk")) {
                FlareRiskFactorsCard()
                MedicalDisclaimerFooter(kind: .flare)
            }
        case .symptoms:
            HSSheet(title: Tr.t("Symptoms")) { SymptomLogCard() }
        case .medications:
            HSSheet(title: Tr.t("Medications")) { MedicationsCard() }
        case .soreness:
            HSSheet(title: Tr.t("Soreness and training")) { SorenessCorrelationCard().requiresPro() }
        case .experiments:
            HSSheet(title: Tr.t("Experiments")) { ExperimentsCard() }
        case .consultant:
            HSSheet(title: Tr.t("Experts")) { DailyConsultantEntry() }
        case .dailyAction:
            HSSheet(title: Tr.t("Today's action")) { DailyActionCard() }
        case .ask:
            AskPayaView()
        case .share:
            ShareCardsSheet()
        case .recap:
            WeeklyHealthRecapView(history: history, workouts: workoutsThisWeek())
        case .checkIn:
            DailyCheckInView(onDone: { vm.load(context: modelContext) })
        case .connectWearable:
            ConnectWearableView(biometrics: BiometricStore.shared)
        }
    }

    private func moreLink(_ title: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: icon).font(.pulse(.caption))
                Text(verbatim: Tr.t(title)).font(.pulse(.caption))
                Spacer()
                Image(systemName: "chevron.right").font(.pulse(size: 13, weight: .bold))
            }
            .foregroundColor(Pulse.hydrationText)
            .padding(.horizontal, 12)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(PulsePress())
    }

    // MARK: - Narrative Loading

    /// Synthesizes the signal engines already used individually below into
    /// one ranked narrative — see DailyNarrativeEngine. Runs after the
    /// screen's own biometric load so BiometricStore is already warm (no
    /// duplicate HealthKit fetch), and after readinessReport is set so this
    /// doesn't race it for the same store.
    /// Readiness band and lighter-week state feed the one shared verdict.
    private func publishReadiness() {
        let d = DeloadEngine.evaluate(context: modelContext)
        appState.publishToday(readiness: .some(readinessReport.map { TodayState.Readiness(band: $0.band) }),
                              deloadDue: d.isDue, deloadActive: DeloadEngine.isDeloadActive)
    }

    private func loadNarrative(store: BiometricStore) async {
        let pid = ActiveProfile.id
        let logWindow = Calendar.current.date(byAdding: .day, value: -120, to: .now) ?? .distantPast
        let hDescriptor = FetchDescriptor<HealthLog>(
            predicate: #Predicate<HealthLog> { $0.profileId == pid && $0.date >= logWindow },
            sortBy: [SortDescriptor(\.date, order: .reverse)]
        )
        let healthLogs = (try? modelContext.fetch(hDescriptor)) ?? []
        let chronicWindowStart = Calendar.current.date(byAdding: .day, value: -28, to: .now) ?? .now
        let sessionDescriptor = FetchDescriptor<TrainingSession>(
            predicate: #Predicate<TrainingSession> { $0.profileId == pid && $0.date >= chronicWindowStart }
        )
        let recentSessions = (try? modelContext.fetch(sessionDescriptor)) ?? []
        let medications = (try? modelContext.fetch(FetchDescriptor<Medication>(
            predicate: #Predicate<Medication> { $0.profileId == pid }
        ))) ?? []
        let doseLogs = (try? modelContext.fetch(FetchDescriptor<MedicationDoseLog>(
            predicate: #Predicate<MedicationDoseLog> { $0.profileId == pid }
        ))) ?? []
        // Dec 27 (freezes): this chain runs on the main thread (SwiftData models can't leave it safely yet).
        // Giving the screen a turn between the heavy steps keeps taps and scrolling answering.
        try? await Task.sleep(nanoseconds: 16_000_000)   // one frame
        let assessment = (appState.flareEngineEnabled && AdaptiveStore.flareAllowed(isFlareDay: appState.isFlareDay))
            ? FlareDetectionEngine.shared.assess(biometrics: store, healthLogs: healthLogs, recentSessions: recentSessions, medications: medications, medicationDoseLogs: doseLogs)
            : nil
        let forecast = assessment.flatMap { FlareForecastEngine.forecast(biometrics: store, todayAssessment: $0) }
        try? await Task.sleep(nanoseconds: 16_000_000)   // one frame
        let wellness = await WellnessCorrelationEngine.analyzeToday(context: modelContext)
        try? await Task.sleep(nanoseconds: 16_000_000)   // one frame
        // Same rule Home uses, so the two tabs can never give opposite advice.
        appState.publishToday(flare: TodayState.isFlare(assessment: assessment, forecast: forecast,
                                                         enabled: appState.flareEngineEnabled && AdaptiveStore.flareAllowed(isFlareDay: appState.isFlareDay)))

        narrative = await DailyNarrativeEngine.build(
            context: modelContext,
            sexRaw: appState.profile.sexRaw,
            flareAssessment: assessment,
            flareForecast: forecast,
            wellnessInsights: wellness
        )
        narrativeLoading = false
    }

}

/// Sheets of Sağlamlıq E.
enum HealthESheet: String, Identifiable {
    case sleep, stress, vitals, movement, body, condition, devices, experts, advice, standing
    var id: String { rawValue }
}

/// Cards one level below the Sağlamlıq E row sheets.
enum HealthEDetail: String, Identifiable {
    case flourish, conditionInsights, flareRisk, symptoms, medications, soreness, experiments,
         consultant, dailyAction, ask, share, recap, checkIn, connectWearable
    var id: String { rawValue }
}

// MARK: - Pulse Collapsible (dark-themed)

struct PulseCollapsible<Content: View>: View {
    let title: String
    let icon: String
    let color: Color
    @ViewBuilder let content: () -> Content
    @State private var isExpanded = false

    var body: some View {
        // Header is the only card; opened content sits below it as its own cards
        // (no cards inside cards, no tinted container).
        VStack(spacing: 12) {
            Button {
                withAnimation(Pulse.Motion.standard) { isExpanded.toggle() }
                Haptics.light()
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: icon)
                        .font(.pulse(.caption))
                        .foregroundColor(color)
                        .frame(width: 28, height: 28)
                        .background(color.opacity(0.12))
                        .clipShape(Circle())

                    Text(verbatim: Tr.t(title))
                        .font(.pulse(size: 15, weight: .semibold))
                        .foregroundColor(Pulse.textPrimary)

                    Spacer()

                    Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                        .font(.pulse(size: 13, weight: .bold))
                        .foregroundColor(Pulse.textTertiary)
                }
                .frame(minHeight: 44)
                .padding(.vertical, 2)
                .padding(.horizontal, 4)
                .contentShape(Rectangle())
            }
            .buttonStyle(PulsePress(scale: 0.99))
            // Plain list row (not a card): a thin line below, so sections read as one list.
            .overlay(alignment: .bottom) { Rectangle().fill(Pulse.ink.opacity(0.10)).frame(height: 1) }

            if isExpanded {
                VStack(spacing: 12) {
                    content()
                }
                .transition(.asymmetric(
                    insertion: .opacity.combined(with: .scale(scale: 0.95, anchor: .top)),
                    removal: .opacity
                ))
            }
        }
    }
}
