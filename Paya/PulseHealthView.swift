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
    @State private var showSymptomDiet = false
    @State private var showReadinessDetail = false
    @State private var showAppleHealth = false
    @State private var whyItem: WhyItem? = nil
    @State private var hasAppeared = false
    @State private var readinessReport: ReadinessEngine.Report? = nil
    @State private var narrative: DailyNarrativeEngine.Narrative? = nil
    @State private var narrativeLoading = true
    @State private var showTrendJournal = false
    @State private var showRecap = false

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

        if let sleep = vm.applHealthSleepHours {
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
                    VStack(spacing: 24) {

                        // ━━━ 1. Hero action: log how you feel (+ last night's sleep) ━━━
                        checkInHero(proxy: proxy)

                        // ━━━ 1b. Daily health consultant: the opt-in switch, or today's feedback ━━━
                        DailyConsultantEntry()

                        // ━━━ 1c. The ONE call for today. Every other card shows data only. ━━━
                        TodayVerdictCard()

                        // ━━━ 2. Sleep, then stress, then recovery ━━━
                        VStack(spacing: 16) {
                            SleepScoreCard()
                            StressCard()
                        }

                        if hasAnyWellnessInput {
                            wellnessHero
                        } else {
                            wellnessEmptyHero
                        }

                        // ━━━ 3. The one insight worth reading (synthesis layer) ━━━
                        // Proactive care-team prompt only appears when data warrants it.
                        VStack(spacing: 12) {
                            CareTeamPromptCard()
                            NarrativeCard(narrative: narrative, isLoading: narrativeLoading)
                            // Same verdict as Home, in one line (never a second opinion).
                            if appState.todayState.flare {
                                Text(appState.todayState.planLine)
                                    .font(.pulse(.footnote))
                                    .foregroundColor(Pulse.textSecondary)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(.horizontal, 4)
                            }
                        }

                        // ━━━ 4. Glance (vitals) → check in → everything else folded ━━━
                        vitalsSection
                        logTodaySection
                            .id("healthCheckIn")
                        moreSections

                        // Floating tab bar (~96pt) must never cover the last card.
                        ShareCardsRow()
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                }
                .scrollDismissesKeyboard(.interactively)
                .contentMargins(.bottom, Pulse.tabBarClearance, for: .scrollContent)   // last card always clear of the tab bar
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(.hidden, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Text("Health")
                        .font(.pulse(size: 17, weight: .bold, design: .rounded))
                        .foregroundColor(Pulse.textPrimary)
                }
            }
        }
        .onAppear {
            vm.bodyWeightKg = appState.profile.currentWeightKg
            vm.load(context: modelContext)
            notesText = vm.todaysLog?.notes ?? ""
            Task {
                await vm.loadHealthKitData()
                // Load BiometricStore for proper ReadinessEngine scoring
                // (shares the singleton with dashboard, so no duplicate fetch)
                let store = BiometricStore.shared
                if store.history.isEmpty {
                    await store.loadHistory(daysBack: 30)
                }
                readinessReport = ReadinessEngine.compute(store: store, context: modelContext)
                publishReadiness()
                await loadNarrative(store: store)
            }
            withAnimation(.easeOut(duration: 0.6).delay(0.1)) { hasAppeared = true }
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
            Circle()
                .fill(Pulse.ai.opacity(0.03))
                .frame(width: 300, height: 300)
                .blur(radius: 70)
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
                ToolbarItem(placement: .topBarLeading) {
                    Button("Done") { showAppleHealth = false }
                        .foregroundColor(Pulse.textSecondary)
                }
            }
        }
    }

    // MARK: - Hero action

    private func checkInHero(proxy: ScrollViewProxy) -> some View {
        let sleepLine: String = {
            if let h = vm.applHealthSleepHours {
                return Tr.f("You slept %@ h last night", String(format: "%.1f", h))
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
                if let report = readinessReport {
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
        if let sleep = vm.applHealthSleepHours {
            rows.append((Tr.t("Sleep"), Tr.f("%@ h last night", String(format: "%.1f", sleep))))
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
                return SourceState(label: Tr.f("Last reading %@", ts.formatted(date: .omitted, time: .shortened)),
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
            rows.append((Tr.t("Last watch reading"), "\(day) · \(freshest.formatted(date: .omitted, time: .shortened))"))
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
                    freshness: HealthFreshness.label(for: vm.restingHRTimestamp),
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
        }
    }

    // MARK: - Log today (the inputs touched daily)

    private var logTodaySection: some View {
        return VStack(alignment: .leading, spacing: 12) {
            sectionHeader("Check in today", icon: "square.and.pencil", color: Pulse.ai)

            SleepTrackerCard(vm: vm, appState: appState, modelContext: modelContext)
            JointPainCard(vm: vm, appState: appState, modelContext: modelContext)
            if appState.flareEngineEnabled {
                FlareDayToggle(vm: vm, appState: appState, modelContext: modelContext)
            }
        }
    }

    // MARK: - Everything else, one row per area

    private var moreSections: some View {
        // Cumulative metrics: today's running total is not compared with full
        // days, so the caption shows the user's typical full-day average instead.
        let stepsSeries = VitalSeries.make(history: history, sampleDate: nil, partialToday: true, floor: 500) { $0.steps.map(Double.init) }
        let energySeries = VitalSeries.make(history: history, sampleDate: nil, partialToday: true, floor: 25) { $0.activeEnergy }
        let profile = ProfileStore.current(context: modelContext)
        return VStack(alignment: .leading, spacing: 10) {
            PulseCollapsible(title: "Sleep", icon: "bed.double.fill", color: Pulse.ai) {
                // Stage chart + past nights (tap to open), then the smart alarm card
                SleepHypnogramCard()
                SmartAlarmCard()
                // Sleep debt — accumulated deficit with decay model
                // (Van Dongen 2003), grounded in NSF 7-9h recommendation
                SleepDebtCard()
            }

            PulseCollapsible(title: "Movement", icon: "figure.walk", color: Pulse.energy) {
                moreLink("See all", icon: "list.bullet") { showHealthActivities = true }
            LazyVGrid(columns: tileColumns, spacing: 12) {
                HealthVitalTile(
                    icon: "figure.walk", label: "Steps",
                    value: vm.applHealthSteps.map { $0 >= 10_000 ? compact(Double($0)) : "\($0)" }, unit: "", color: Pulse.energy,
                    series: stepsSeries,
                    freshness: vm.applHealthSteps == nil ? nil : Tr.t("Today"),
                    caption: stepsSeries?.baseline.map { Tr.f("Avg %@ / day", compact($0)) },
                    action: {
                        whyItem = tileWhy(
                            title: Tr.t("Steps"), valueText: vm.applHealthSteps.map { "\($0)" } ?? "—",
                            freshness: vm.applHealthSteps == nil ? nil : Tr.t("Today"), series: stepsSeries,
                            format: { compact($0) },
                            meaning: "Steps so far today. Your usual is a full-day average, so it is normal to be below it until evening.")
                    })

                HealthVitalTile(
                    icon: "flame.fill", label: "Burned",
                    value: vm.applHealthEnergyBurned.map { "\(Int($0))" }, unit: "kcal", color: Pulse.energy,
                    series: energySeries,
                    freshness: vm.applHealthEnergyBurned == nil ? nil : (vm.energyIsEstimate ? Tr.t("Estimate from steps") : Tr.t("Today")),
                    caption: energySeries?.baseline.map { Tr.f("Avg %@ / day", compact($0)) },
                    action: {
                        whyItem = tileWhy(
                            title: Tr.t("Burned"), valueText: vm.applHealthEnergyBurned.map { "\(Int($0)) kcal" } ?? "—",
                            freshness: vm.applHealthEnergyBurned == nil ? nil : Tr.t("Today"), series: energySeries,
                            format: { compact($0) + " kcal" },
                            meaning: "Active calories burned so far today, not including resting metabolism.")
                    })
            }

                WeeklyHealthGoalsCard(modelContext: modelContext)
                MindfulMinutesCard()
                OutdoorTimeCard()
                HealthActivitiesCard(onOpen: { showHealthActivities = true })
            }

            PulseCollapsible(title: "Body", icon: "figure.arms.open", color: Pulse.warning) {
                BloodPressureCard()
                // Cycle-aware adaptation — menstrual phase × training/nutrition
                // (McNulty 2020, Oosthuyse 2010, Hewett 2007, Barr 1995)
                CycleAwareCard(sexRaw: appState.profile.sexRaw)
                BathroomTrackingCard()
                NotesCard(vm: vm, notesText: $notesText, modelContext: modelContext)
            }

            PulseCollapsible(title: "Food plan", icon: "leaf.fill", color: Pulse.nutrition) {
            // Quick-access: AI diet plan — surfaced here so it's not buried
            if profile?.healthJourneyCompleted == true {
                Button { showSymptomDiet = true } label: {
                    HStack(spacing: 10) {
                        Image(systemName: "leaf.fill")
                            .font(.pulse(.bodySm))
                            .foregroundColor(Pulse.nutrition)
                        Text("Your diet plan")
                            .font(.pulse(size: 15, weight: .semibold))
                            .foregroundColor(Pulse.textPrimary)
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.pulse(.caption))
                            .foregroundColor(Pulse.textTertiary)
                    }
                    .padding(.horizontal, 14)
                    .frame(minHeight: 48)
                    .background(Pulse.nutrition.opacity(0.08))
                    .clipShape(RoundedRectangle(cornerRadius: 14))
                    .overlay(
                        RoundedRectangle(cornerRadius: 14)
                            .stroke(Pulse.nutrition.opacity(0.14), lineWidth: 0.5)
                    )
                    .contentShape(Rectangle())
                }
                .buttonStyle(PulsePress())
            }

                // AI diet plan — symptom-driven anti-inflammatory guidance
                if let profile {
                    SymptomDietCard(profile: profile, onOpen: { showSymptomDiet = true })
                }
                // CGM glucose response — post-meal curves, food rankings,
                // pre-workout glucose × performance (Zeevi 2015, Battelino 2019,
                // Cockcroft 2020, Monnier 2003, Danne 2017)
                GlucoseInsightsCard()
                // Chrononutrition — meal timing × sleep/HRV correlations
                // (Crispim 2011, St-Onge 2016, Iao 2021, Wirth 2020)
                ChronoNutritionCard()
                // Digestive patterns — food → gut outcome lag mapping
                // (Koloski 2019, Böhn 2013, Lewis & Heaton 1997)
                DigestivePatternCard()
                if FeatureFlags.externalAI {
                    SupplementAdviceCard(vm: vm, apiKey: appState.anthropicAPIKey, condition: profile?.chronicCondition ?? .rheumatoidArthritis)
                        .requiresPro()
                }
            }

            PulseCollapsible(title: "Health notes", icon: "cross.case.fill", color: Pulse.critical) {
                moreLink("Trend journal", icon: "book.fill") { showTrendJournal = true }
                moreLink("My week", icon: "square.and.arrow.up") { showRecap = true }
                FlareRiskFactorsCard()
                MedicalDisclaimerFooter(kind: .flare)
                ConditionInsightsCard()
                SymptomLogCard()
                MedicationsCard()
                SorenessCorrelationCard()
                    .requiresPro()
                // Closed-loop tracking — did what you tried actually work.
                ExperimentsCard()
            }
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
        let hDescriptor = FetchDescriptor<HealthLog>(
            predicate: #Predicate<HealthLog> { $0.profileId == pid },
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
        let assessment = appState.flareEngineEnabled
            ? FlareDetectionEngine.shared.assess(biometrics: store, healthLogs: healthLogs, recentSessions: recentSessions, medications: medications, medicationDoseLogs: doseLogs)
            : nil
        let forecast = assessment.flatMap { FlareForecastEngine.forecast(biometrics: store, todayAssessment: $0) }
        let wellness = await WellnessCorrelationEngine.analyzeToday(context: modelContext)
        // Same rule Home uses, so the two tabs can never give opposite advice.
        appState.publishToday(flare: TodayState.isFlare(assessment: assessment, forecast: forecast,
                                                         enabled: appState.flareEngineEnabled))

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
            .overlay(alignment: .bottom) { Rectangle().fill(Color.white.opacity(0.10)).frame(height: 1) }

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
