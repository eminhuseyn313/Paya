import SwiftUI
import SwiftData

// MARK: - Pulse Dashboard
//
// A radically different home screen. Not a card dump — a living health canvas.
//
// Architecture:
// ┌──────────────────────────────────────┐
// │  Atmospheric Background (ambient)    │  Gradient + breathing orb
// ├──────────────────────────────────────┤
// │  Greeting + Controls (minimal)       │  Name + 2 icons
// ├──────────────────────────────────────┤
// │  HERO: Readiness Ring + Score        │  The ONE thing — large, central
// │  + Band label + insight line         │
// ├──────────────────────────────────────┤
// │  Vitals Orbs (horizontal scroll)     │  Protein · Cal · Water · Weight · HR
// ├──────────────────────────────────────┤
// │  Hero Insight Card                   │  Context-aware "one big thing"
// ├──────────────────────────────────────┤
// │  Today's Focus (training/rest)       │  What to do — one CTA
// ├──────────────────────────────────────┤
// │  Week Pulse (compact)                │  3/3 sessions · 7.1t volume
// ├──────────────────────────────────────┤
// │  Quick Actions (chips)               │  Log food · Check in · Start session
// └──────────────────────────────────────┘
//
// Design principles:
// 1. Hero-first: Readiness score dominates — understood in <3 seconds
// 2. Atmospheric: Dark canvas with ambient glow reflecting state
// 3. Organic: Circles, arcs, orbs — no rectangular grid
// 4. Motion: Ring fills, numbers count, orb breathes
// 5. Progressive: Tap anything for detail sheets

struct WeekDayStatus: Identifiable {
    let id: Int
    let label: String
    let trained: Bool
    let isToday: Bool
    let isFuture: Bool

    var dotColor: Color {
        if trained { return Pulse.positive }
        if isToday { return Pulse.energy }
        if isFuture { return .white }
        return .white
    }
}

struct PulseDashboardView: View {

    @State private var showHealthPrimer = false
    @Environment(\.scenePhase) private var scenePhase
    @Environment(AppState.self) private var appState
    @Environment(\.modelContext) private var modelContext

    @State private var viewModel = DashboardViewModel()
    @State private var showWeightEntry = false
    @State private var weightInput = ""
    @State private var showSettings = false
    @State private var showProfileSwitcher = false
    @State private var showNotifications = false
    @State private var showCheckIn = false
    @State private var showFlareRiskDetail = false
    @State private var showReadinessDetail = false
    @State private var showAdHocPicker = false
    @State private var todaysPicture: DayOverview? = nil
    @Query private var notificationRecords: [NotificationRecord]
    @Binding var selectedTab: Int
    @State private var lastLoadTime: Date = .distantPast
    @State private var hasAppeared = false
    @State private var todayTrainingDay: DaySnapshot? = nil
    @State private var showWaterSheet = false
    @State private var showHealthJourney = false
    @State private var showHealthProfileSummary = false
    @State private var showFoodQuickPicker = false
    @State private var showAskPaya = false
    @State private var trainingStreak: Int = 0

    private var readinessScore: Int {
        viewModel.readiness?.score ?? viewModel.recoveryScore ?? 0
    }

    /// True only when a real readiness/recovery value exists. `readinessScore`
    /// coerces nil to 0, so every "is it low/high" check MUST gate on this
    /// first — otherwise a user with no data reads as "Recovery day / 0".
    private var hasReadiness: Bool {
        viewModel.readiness != nil || viewModel.recoveryScore != nil
    }

    /// Qualifier shown under the score when it rests on thin data.
    private var readinessEarlyNote: String? {
        if let report = viewModel.readiness { return report.earlyEstimateNote }
        if viewModel.recoveryScore != nil {
            return Tr.t("Early estimate · no personal baseline yet")
        }
        return nil
    }

    private var readinessBand: String {
        Tr.t(viewModel.readiness?.band.rawValue ?? (readinessScore >= 80 ? "Primed" : readinessScore >= 60 ? "Steady" : readinessScore >= 40 ? "Caution" : "Recover"))
    }

    private var stateColor: Color {
        if !hasReadiness { return Pulse.textTertiary }
        if readinessScore >= 80 { return Pulse.positive }
        if readinessScore >= 60 { return Pulse.recovery }
        if readinessScore >= 40 { return Pulse.warning }
        return Pulse.critical
    }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var whyItem: WhyItem?
    @State private var showWeeklyReview = false
    @State private var showTrainingCalendar = false
    @AppStorage("home_more_expanded") private var moreExpanded = false

    // MARK: - One next action
    // Home answers one question first — "what should I do right now?" — with a
    // single card, in priority order: a health warning, then the morning
    // check-in, then today's training/rest focus. Everything else is one tap
    // away under "More for today" (progressive disclosure, as Oura's Today tab
    // and WHOOP's tiered home do) instead of stacking ten cards.

    private enum NextAction { case flare, checkIn, weekly, focus }

    private var flareNeeded: Bool {
        guard appState.flareEngineEnabled, let a = viewModel.flareAssessment else { return false }
        return a.level != .low || viewModel.flareForecast?.trajectory == .worsening
    }

    private var checkInDue: Bool {
        appState.morningCheckInEnabled && !viewModel.hasCheckedInToday
            && Calendar.current.component(.hour, from: .now) < 12
    }

    private var nextAction: NextAction {
        if flareNeeded { return .flare }
        if checkInDue { return .checkIn }
        if WeeklyReviewEngine.isDue { return .weekly }
        return .focus
    }

    @ViewBuilder
    private var nextActionCard: some View {
        switch nextAction {
        case .flare:
            if let assessment = viewModel.flareAssessment {
                flareAlert(assessment, forecast: viewModel.flareForecast)
            }
        case .checkIn:
            heroInsightCard
        case .weekly:
            WeeklyReviewCard { showWeeklyReview = true }
        case .focus:
            todayFocus
        }
    }

    private var moreToday: some View {
        VStack(spacing: 16) {
            Button {
                withAnimation(Pulse.Motion.standard) { moreExpanded.toggle() }
                Haptics.select()
            } label: {
                HStack {
                    Text("More for today")
                        .font(.pulse(size: 15, weight: .semibold, design: .rounded))
                        .foregroundColor(Pulse.textPrimary)
                    Spacer()
                    Image(systemName: "chevron.down")
                        .font(.pulse(size: 13, weight: .bold))
                        .foregroundColor(Pulse.textSecondary)
                        .rotationEffect(.degrees(moreExpanded ? 180 : 0))
                }
                .padding(.horizontal, 16)
                .frame(minHeight: 52)
                .background(RoundedRectangle(cornerRadius: Pulse.Radius.sm).fill(Pulse.surfaceFallback))
            }
            .buttonStyle(PulsePress())
            .accessibilityLabel("More for today")
            .accessibilityValue(moreExpanded ? "Expanded" : "Collapsed")
            .accessibilityHint("Shows insights, daily actions and health shortcuts")

            if moreExpanded {
                VStack(spacing: 24) {
                    if nextAction != .weekly { WeeklyReviewCard { showWeeklyReview = true } }
                    if nextAction != .checkIn { heroInsightCard }
                    todayFocus
                    // One data-backed "why" from the user's own patterns
                    DailyWhyCard()
                    DailyActionCard()
                    LifestyleInsightsCard()
                    healthSummaryEntry
                }
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
    }

    var body: some View {
        NavigationStack {
            ZStack {
                // ━━━ Atmospheric Background ━━━
                atmosphericBackground

                ScrollView(showsIndicators: false) {
                    VStack(spacing: 24) {

                        Group {
                            // 1. Greeting
                            greetingBar
                                .padding(.top, 8)

                            // 2. Score + one sentence. Details are one tap away.
                            TodayRingsHero(
                                readiness: hasReadiness ? readinessScore : nil,
                                band: readinessBand,
                                onRecovery: { showReadinessDetail = true }
                            )

                            // 2b. Virtual Coach: one sentence of advice
                            CoachChipCard(text: viewModel.readiness?.recommendation ?? "Check in with how you feel, then pick today's plan.")

                            if nextAction == .flare { nextActionCard }
                        }

                        // 3. Today's workout
                        todayWorkoutCard

                        // 4. Today's numbers, always visible: strain, sleep, stress
                        Group {
                            StressCard()
                        }

                        Group {
                            // 5. Vitals at a glance
                            vitalsGrid

                            if nextAction == .checkIn || nextAction == .weekly { nextActionCard }

                            // 6. Consistency + fast logging
                            weekPulse
                            quickActions

                            // 7. Everything else, one tap deeper
                            moreToday
                        }

                        Spacer().frame(height: 56)
                    }
                    .padding(.horizontal, 20)
                }
                // Scroll-edge protection: content scrolls under the status
                // bar (navigationBarHidden removes the normal opaque nav-bar
                // backing that would otherwise sit behind it), so without
                // this a scrolled-up row — e.g. the readiness driver strip's
                // "Resting HR" label — renders directly under the clock/
                // signal icons with no legibility protection. Pinned outside
                // the ScrollView so it stays put regardless of scroll offset.
                VStack {
                    LinearGradient(
                        colors: [Pulse.canvasFallback, Pulse.canvasFallback.opacity(0)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                    .frame(height: 50)
                    .ignoresSafeArea(edges: .top)
                    .allowsHitTesting(false)
                    Spacer()
                }
            }
            .navigationBarHidden(true)
            .sheet(isPresented: $showSettings) { SettingsView() }
            .sheet(isPresented: $showProfileSwitcher) { ProfileSwitcherView() }
            .sheet(isPresented: $showNotifications) {
                if let profileId = appState.currentProfileId {
                    NotificationCenterView(profileId: profileId) { record in
                        routeNotification(category: record.category, destination: record.destination)
                    }
                }
            }
            .sheet(isPresented: $showCheckIn) {
                DailyCheckInView(onDone: { loadData() })
            }
            .sheet(isPresented: $showFlareRiskDetail) {
                if let assessment = viewModel.flareAssessment {
                    FlareRiskDetailView(assessment: assessment, forecast: viewModel.flareForecast)
                }
            }
            .sheet(isPresented: $showReadinessDetail) {
                if let readiness = viewModel.readiness {
                    ReadinessDetailView(report: readiness)
                } else if let score = viewModel.recoveryScore {
                    ReadinessDetailView(report: ReadinessEngine.Report(
                        score: score,
                        band: score >= 80 ? .primed : score >= 60 ? .steady : score >= 40 ? .caution : .recover,
                        drivers: [],
                        recommendation: "Limited biometric history — check back tomorrow for a baseline-relative score.",
                        journeyNotes: []
                    ))
                } else {
                    ReadinessEmptySheet()
                }
            }
            .sheet(isPresented: $showWeightEntry) {
                DashboardView.WeightEntrySheet(
                    weightInput: $weightInput,
                    onSave: {
                        if let kg = Double(weightInput) {
                            Task {
                                await viewModel.logWeight(kg, context: modelContext, appState: appState)
                                weightInput = ""
                                showWeightEntry = false
                            }
                        }
                    },
                    onCancel: {
                        weightInput = ""
                        showWeightEntry = false
                    }
                )
            }
            .sheet(isPresented: $showAskPaya) {
                AskPayaView()
            }
            .sheet(isPresented: $showWeeklyReview) { WeeklyReviewView() }
            .sheet(isPresented: $showTrainingCalendar) { TrainingCalendarSheet() }
            .sheet(item: $whyItem) { item in
                WhySheet(item: item).presentationDetents([.medium, .large])
            }
            .sheet(isPresented: $showWaterSheet) {
                WaterQuickSheet()
                    .presentationDetents([.medium, .large])
            }
            .sheet(isPresented: $showFoodQuickPicker) {
                FoodQuickPickerSheet { action in
                    showFoodQuickPicker = false
                    appState.pendingNutritionAction = action
                    // Small delay so the sheet dismiss animation completes
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                        selectedTab = 2
                    }
                }
                .presentationDetents([.medium])
            }
            .fullScreenCover(isPresented: $showHealthJourney) {
                if let profile = ProfileStore.current(context: modelContext) {
                    HealthJourneyView(profile: profile)
                }
            }
            .sheet(isPresented: $showHealthProfileSummary) {
                if let profile = ProfileStore.current(context: modelContext) {
                    HealthProfileSummaryView(profile: profile) {
                        showHealthJourney = true
                    }
                }
            }
        }
        .onAppear {
            loadData()
            withAnimation(.easeOut(duration: 0.8).delay(0.1)) {
                hasAppeared = true
            }
        }
        .onChange(of: appState.dataRefreshTrigger) { _, _ in loadData() }
        .onChange(of: appState.pendingNotificationRoute) { _, route in handlePendingRoute(route) }
        .onAppear { handlePendingRoute(appState.pendingNotificationRoute) }
        // Coming back to the app re-pushes the readiness score (and the rest of the
        // watch snapshot) so the watch, complication and Home never drift apart.
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { loadData() }
        }
        .task {
            // Explain before the system Health prompt (App Review expects clear
            // purpose text, and users accept far more often with context).
            guard !UserDefaults.standard.bool(forKey: "healthPrimerAccepted") else { return }
            // Offer at most once per day — "Not now" must not nag on every tab switch.
            let today = Calendar.current.startOfDay(for: .now).timeIntervalSince1970
            guard UserDefaults.standard.double(forKey: "healthPrimerLastOffered") < today else { return }
            try? await Task.sleep(nanoseconds: 1_200_000_000)
            UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: "healthPrimerLastOffered")
            showHealthPrimer = true
        }
        .alert("Connect Apple Health?", isPresented: $showHealthPrimer) {
            Button("Continue") {
                UserDefaults.standard.set(true, forKey: "healthPrimerAccepted")
                loadData()
            }
            Button("Not now", role: .cancel) {}
        } message: {
            Text("Paya reads your sleep, heart rate, HRV, steps, weight and workouts to personalize training, recovery and nutrition. It writes back only your weight and completed workouts. Your data stays on your device and is never sold.")
        }
    }

    // MARK: - Atmospheric Background

    private var atmosphericBackground: some View {
        ZStack {
            // Base canvas
            PulseTabGlow(tint: stateColor)

            // State-responsive ambient glow
            BreathingOrb(color: stateColor, size: 300)
                .offset(y: -200)
                .opacity(0.6)

            // Secondary ambient
            Circle()
                .fill(Pulse.hydration.opacity(0.04))
                .frame(width: 400, height: 400)
                .blur(radius: 80)
                .offset(x: 150, y: 300)
        }
    }

    // MARK: - Greeting Bar

    private var greetingBar: some View {
        HStack {
            // Tappable profile avatar — opens profile editor
            Button { showProfileSwitcher = true } label: {
                HStack(spacing: 12) {
                    ZStack {
                        Circle()
                            .fill(Pulse.ai.opacity(0.15))
                            .frame(width: 44, height: 44)
                        Text(profileInitials)
                            .font(.pulse(size: 16, weight: .bold, design: .rounded))
                            .foregroundColor(Pulse.ai)
                    }

                    VStack(alignment: .leading, spacing: 2) {
                        Text(greetingText)
                            .font(.pulse(size: 14, weight: .medium))
                            .foregroundColor(Pulse.textTertiary)
                        HStack(spacing: 8) {
                            Text(appState.profile.name.isEmpty ? "Athlete" : appState.profile.name.components(separatedBy: " ").first ?? "Athlete")
                                .font(.pulse(size: 26, weight: .bold, design: .rounded))
                                .foregroundColor(Pulse.textPrimary)

                            if trainingStreak >= 2 {
                                HStack(spacing: 3) {
                                    Image(systemName: "flame.fill")
                                        .font(.pulse(size: 10))
                                    Text("\(trainingStreak)")
                                        .font(.pulse(size: 11, weight: .black, design: .rounded))
                                }
                                .foregroundColor(Pulse.energy)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 3)
                                .background(Pulse.energy.opacity(0.12))
                                .clipShape(Capsule())
                            }
                        }
                    }
                }
            }
            .buttonStyle(PulsePress())
            .accessibilityLabel("Profile and switch profile")

            Spacer()

            // Notification bell
            Button { showNotifications = true } label: {
                ZStack(alignment: .topTrailing) {
                    Image(systemName: "bell.fill")
                        .font(.pulse(size: 16))
                        .foregroundColor(Pulse.textSecondary)
                        .frame(width: 44, height: 44)
                        .background(Pulse.surfaceFallback)
                        .clipShape(Circle())

                    if unreadNotificationCount > 0 {
                        Text("\(min(unreadNotificationCount, 99))")
                            .font(.pulse(size: 9, weight: .bold))
                            .foregroundColor(.white)
                            .padding(.horizontal, 4)
                            .padding(.vertical, 1)
                            .background(Pulse.critical)
                            .clipShape(Capsule())
                            .offset(x: 4, y: -2)
                    }
                }
            }
            .accessibilityLabel(unreadNotificationCount > 0 ? "Notifications, \(unreadNotificationCount) unread" : "Notifications")

            // Settings
            Button { showSettings = true } label: {
                Image(systemName: "gearshape.fill")
                    .font(.pulse(size: 16))
                    .foregroundColor(Pulse.textSecondary)
                    .frame(width: 44, height: 44)
                    .background(Pulse.surfaceFallback)
                    .clipShape(Circle())
            }
            .accessibilityLabel("Settings")
        }
    }

    // MARK: - Hero Readiness

    private var heroReadiness: some View {
        HStack(alignment: .center, spacing: 18) {
            Button { showReadinessDetail = true } label: {
                ZStack {
                    PulseRing(
                        progress: hasReadiness ? CGFloat(readinessScore) / 100.0 : 0,
                        size: 112,
                        lineWidth: 11,
                        color: hasReadiness ? stateColor : Pulse.textTertiary.opacity(0.3),
                        showGlow: hasReadiness
                    )
                    if hasReadiness {
                        PulseCounter(
                            value: readinessScore,
                            font: .pulse(size: 38, weight: .bold, design: .rounded),
                            color: stateColor
                        )
                    } else {
                        Image(systemName: "heart.text.square")
                            .font(.pulse(size: 24))
                            .foregroundColor(Pulse.textTertiary)
                    }
                }
            }
            .buttonStyle(PulsePress())
            .accessibilityLabel(hasReadiness
                ? "Readiness \(readinessScore), \(readinessBand)"
                : "Readiness not available yet")
            .accessibilityHint("Opens the readiness breakdown")

            VStack(alignment: .leading, spacing: 6) {
                GlossaryLabel(text: Tr.t("Readiness"), termId: "readiness", color: Pulse.textSecondary)
                if hasReadiness {
                    Text(readinessBand)
                        .font(.pulse(size: 20, weight: .bold, design: .rounded))
                        .foregroundColor(stateColor)
                    if let drivers = viewModel.readiness?.drivers, !drivers.isEmpty {
                        heldBackLine(drivers: drivers)
                    }
                    Button { whyItem = heroWhy() } label: {
                        Text("Why this number?")
                            .font(.pulse(size: 13, weight: .semibold))
                            .foregroundColor(Pulse.hydration)
                            .frame(minHeight: 36)
                    }
                } else {
                    Text("Wear your watch or log a check-in to get a score.")
                        .font(.pulse(size: 13, weight: .medium))
                        .foregroundColor(Pulse.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 0)
        }
        .opacity(hasAppeared ? 1 : 0)
        .scaleEffect(hasAppeared || reduceMotion ? 1 : 0.95)
    }

    // MARK: - Today's workout

    private var todayWorkoutCard: some View {
        let day = todayTrainingDay
        let running = appState.isSessionActive
        let title = running ? Tr.t("Workout in progress") : (day.map { Tr.t($0.name) } ?? Tr.t("Rest day"))
        let detail = running ? appState.activeSessionLabel : (day.map { Tr.t($0.focus) } ?? Tr.t("Recover and eat well."))
        return Button {
            Haptics.light()
            selectedTab = 1
        } label: {
            HStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(verbatim: title)
                        .font(.pulse(size: 17, weight: .bold, design: .rounded))
                        .foregroundColor(Pulse.textPrimary)
                    if !detail.isEmpty {
                        Text(verbatim: detail)
                            .font(.pulse(size: 13))
                            .foregroundColor(Pulse.textSecondary)
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)
                    }
                }
                Spacer(minLength: 8)
                if running || day != nil {
                    Text(running ? "Resume" : "Start")
                        .font(.pulse(size: 15, weight: .bold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 20)
                        .frame(minHeight: 44)
                        .background(Pulse.energy)
                        .clipShape(Capsule())
                }
            }
            .pulseCard(tint: Pulse.energy, radius: 24, padding: 16)
            .contentShape(Rectangle())
        }
        .buttonStyle(PulsePress())
    }

    // MARK: - Vitals grid (tinted tiles, 2 columns)

    private var vitalsGrid: some View {
        let protein = viewModel.todaysNutrition?.totalProtein ?? 0
        let proteinTarget = viewModel.todaysNutrition?.proteinTarget ?? appState.profile.proteinTargetG
        let calories = viewModel.todaysNutrition?.totalCalories ?? 0
        let calorieTarget = viewModel.todaysNutrition?.calorieTarget
            ?? (appState.isTrainingDay ? appState.profile.trainingDayCalories : appState.profile.restDayCalories)
        let waterMl = WaterStore.todayTotal(context: modelContext)
        let waterTarget = Double(WaterStore.dailyTargetMl)
        let cols = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]
        return VStack(alignment: .leading, spacing: 12) {
            PulseCapsLabel(title: Tr.t("Today"), icon: "sun.max.fill")
                .padding(.horizontal, 4)
            LazyVGrid(columns: cols, spacing: 12) {
                PulseVitalTile(title: Tr.t("Protein"), icon: "fork.knife", value: "\(Int(protein))", unit: "g",
                               detail: Tr.f("of %lld g", Int(proteinTarget)), tint: Pulse.nutrition,
                               progress: proteinTarget > 0 ? protein / proteinTarget : 0,
                               action: { showFoodQuickPicker = true })
                PulseVitalTile(title: Tr.t("Calories"), icon: "flame.fill", value: "\(Int(calories))", unit: "kcal",
                               detail: Tr.f("of %lld", Int(calorieTarget)), tint: Pulse.energy,
                               progress: calorieTarget > 0 ? calories / calorieTarget : 0,
                               action: { showFoodQuickPicker = true })
                PulseVitalTile(title: Tr.t("Water"), icon: "drop.fill",
                               value: waterMl >= 1000 ? String(format: "%.1f", Double(waterMl) / 1000) : "\(waterMl)",
                               unit: waterMl >= 1000 ? "L" : "ml",
                               detail: Tr.f("of %lld ml", Int(waterTarget)), tint: Pulse.hydration,
                               progress: waterTarget > 0 ? Double(waterMl) / waterTarget : 0,
                               action: { showWaterSheet = true })
                PulseVitalTile(title: Tr.t("Weight"), icon: "scalemass.fill",
                               value: viewModel.latestWeight.map { String(format: "%.1f", $0) } ?? "–",
                               unit: "kg", detail: Tr.t("Tap to log"), tint: Pulse.recovery,
                               action: { showWeightEntry = true })
            }
        }
    }

    // MARK: - Why this number?

    private func heroWhy() -> WhyItem {
        let watch = WatchSessionManager.shared
        var rows: [(label: String, text: String)] = [
            ("How it's calculated", "Today's HRV, resting heart rate and sleep are compared with your own recent baseline, not with other people. Training load and your check-in then adjust the result."),
            ("What it's based on", readinessEarlyNote ?? (hasReadiness ? "Enough history for a full baseline." : "Not enough data yet.")),
            ("Latest watch data", watch.hasActivated ? watch.connectionLabel : "No watch connection detected."),
        ]
        if let d = viewModel.readiness?.drivers, !d.isEmpty {
            rows.append(("Each signal", d.map { "\(Tr.t($0.label)) \(Int($0.score))" }.joined(separator: " · ")))
        }
        return WhyItem(
            title: "Readiness",
            value: hasReadiness ? "\(readinessScore) · \(readinessBand)" : "Not available yet",
            rows: rows,
            note: "A wellness estimate, not a medical measurement. The weighting of each signal is a design choice, not a clinical standard."
        )
    }

    private func whyDate(_ d: Date?) -> String {
        guard let d else { return Tr.t("date unknown") }
        return d.formatted(date: .abbreviated, time: .shortened)
    }

    // MARK: - Held-back line
    // Replaces the four-bar driver strip (10–11 pt text, ~5 numbers competing
    // with the score). One glanceable sentence says what matters; the full
    // breakdown is one tap away in the readiness sheet.

    private func heldBackLine(drivers: [ReadinessEngine.Driver]) -> some View {
        let low = drivers.filter { $0.score < 70 }.sorted { $0.score < $1.score }.prefix(2).map { Tr.t($0.label) }
        let advice = viewModel.readiness?.recommendation.components(separatedBy: ".").first ?? ""
        let cause = low.isEmpty ? "" : Tr.f("Held back by %@", low.joined(separator: Tr.t(" and ")))
        return Text(verbatim: [cause, Tr.t(advice)].filter { !$0.isEmpty }.joined(separator: ". "))
            .font(.pulse(size: 13, weight: .medium))
            .foregroundColor(Pulse.textSecondary)
            .fixedSize(horizontal: false, vertical: true)
            .multilineTextAlignment(.leading)
    }

    // MARK: - Readiness Driver Strip

    /// Compact horizontal factor bars showing what's driving the readiness score.
    /// Each driver shows icon + label + mini progress bar + score.
    /// Inspired by Oura's contributing-factor breakdown.
    @ViewBuilder
    private func readinessDriverStrip(drivers: [ReadinessEngine.Driver]) -> some View {
        VStack(spacing: 6) {
            ForEach(drivers.prefix(4)) { driver in
                HStack(spacing: 8) {
                    // Semantic icon per driver type
                    Image(systemName: driverIcon(for: driver.id))
                        .font(.pulse(size: 10, weight: .semibold))
                        .foregroundColor(driverColor(for: driver.id))
                        .frame(width: 14)

                    Text(driver.label)
                        .font(.pulse(size: 11, weight: .medium))
                        .foregroundColor(Pulse.textSecondary)
                        .frame(width: 72, alignment: .leading)

                    // Mini progress bar — score 0-100 mapped to fill
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            RoundedRectangle(cornerRadius: 2)
                                .fill(Pulse.surfaceFallback)
                                .frame(height: 4)

                            RoundedRectangle(cornerRadius: 2)
                                .fill(driverBarColor(score: driver.score))
                                .frame(width: geo.size.width * CGFloat(min(driver.score, 100) / 100.0), height: 4)
                        }
                    }
                    .frame(height: 4)

                    Text("\(Int(driver.score))")
                        .font(.pulse(size: 10, weight: .bold, design: .rounded))
                        .foregroundColor(driverBarColor(score: driver.score))
                        .monospacedDigit()
                        .frame(width: 24, alignment: .trailing)
                }
            }
        }
        .padding(.horizontal, 24)
        .padding(.top, 4)
    }

    private func driverIcon(for id: String) -> String {
        switch id {
        case "hrv":     return "waveform.path.ecg"
        case "rhr":     return "heart.fill"
        case "sleep":   return "moon.fill"
        case "load":    return "figure.strengthtraining.traditional"
        case "checkin": return "face.smiling"
        default:        return "circle.fill"
        }
    }

    private func driverColor(for id: String) -> Color {
        switch id {
        case "hrv":     return Pulse.recovery
        case "rhr":     return Pulse.vitals
        case "sleep":   return Pulse.ai
        case "load":    return Pulse.energy
        case "checkin": return Pulse.positive
        default:        return Pulse.textSecondary
        }
    }

    /// Bar fill color based on individual driver score.
    /// Green ≥ 70, amber 40–69, red < 40 — matches readiness band thresholds
    /// shifted down slightly for individual components.
    private func driverBarColor(score: Double) -> Color {
        if score >= 70 { return Pulse.positive }
        if score >= 40 { return Pulse.warning }
        return Pulse.critical
    }

    // MARK: - Watch Connection Pill

    @ViewBuilder
    private var watchConnectionPill: some View {
        // Read directly from source @Observable singletons — LiveHRManager's
        // computed properties don't propagate observation to the BLE/Watch
        // objects they delegate to.
        let watch = WatchSessionManager.shared
        let ble = BLEHeartRateManager.shared
        let hasBLE = ble.currentBPM != nil
        let hasWatchHR: Bool = {
            guard let _ = watch.watchHeartRate,
                  let ts = watch.watchHeartRateTimestamp else { return false }
            return Date().timeIntervalSince(ts) < 30
        }()
        let isLive = hasBLE || hasWatchHR

        if watch.hasActivated {
            HStack(spacing: 8) {
                // Connection dot — green when reachable, amber when paired but not on wrist
                Circle()
                    .fill(watch.wearState == .worn ? Pulse.positive : (watch.isConnected ? Pulse.warning : Pulse.textTertiary))
                    .frame(width: 6, height: 6)

                Image(systemName: watch.wearState == .worn ? "applewatch" : "applewatch.slash")
                    .font(.pulse(size: 11))
                    .foregroundColor(watch.wearState == .worn ? Pulse.positive : Pulse.textTertiary)

                Text(watch.connectionLabel)
                    .font(.pulse(size: 11, weight: .medium))
                    .foregroundColor(Pulse.textSecondary)

                // Live HR source indicator
                if isLive {
                    Spacer(minLength: 4)
                    LiveHRPill()
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(
                Capsule()
                    .fill(Pulse.surfaceFallback)
                    .overlay(
                        Capsule()
                            .stroke(
                                (watch.wearState == .worn ? Pulse.positive : Pulse.textTertiary).opacity(0.15),
                                lineWidth: 0.5
                            )
                    )
            )
        }
    }

    // MARK: - Vitals Orbs

    private func progressColor(_ progress: Double) -> Color {
        if progress <= 0 { return Pulse.textTertiary }   // nothing logged yet is neutral, not "failing"
        let hour = Calendar.current.component(.hour, from: Date())
        let dayFraction = max(0.3, Double(hour) / 24.0)
        let adjusted = progress / dayFraction
        if adjusted >= 0.8 { return Pulse.positive }
        if adjusted >= 0.5 { return Pulse.warning }
        return Pulse.critical
    }

    private var vitalsOrbs: some View {
        let protein = viewModel.todaysNutrition?.totalProtein ?? 0
        let proteinTarget = viewModel.todaysNutrition?.proteinTarget ?? appState.profile.proteinTargetG
        let calories = viewModel.todaysNutrition?.totalCalories ?? 0
        // No hardcoded 2200 fallback: use the user's own configured target.
        let calorieTarget = viewModel.todaysNutrition?.calorieTarget
            ?? (appState.isTrainingDay ? appState.profile.trainingDayCalories : appState.profile.restDayCalories)
        let waterMl = WaterStore.todayTotal(context: modelContext)
        let waterTarget: Double = Double(WaterStore.dailyTargetMl)
        let proteinProgress = proteinTarget > 0 ? protein / proteinTarget : 0
        let calorieProgress = calorieTarget > 0 ? calories / calorieTarget : 0
        let waterProgress = waterTarget > 0 ? Double(waterMl) / waterTarget : 0

        return ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                MetricOrb(
                    value: "\(Int(protein))",
                    unit: "g",
                    label: "Protein",
                    color: progressColor(proteinProgress),
                    progress: proteinProgress,
                    action: { showFoodQuickPicker = true },
                    onWhy: {
                        whyItem = WhyItem(title: "Protein today", value: Tr.f("%lld g of %lld g", Int(protein), Int(proteinTarget)),
                            rows: [("Source", "The meals and snacks you've logged today."),
                                   ("Target", Tr.f("%lld g, set from your goal and body weight during setup. Change it in your profile.", Int(proteinTarget)))],
                            note: "Food database and photo entries are estimates, so totals can be off by a margin.")
                    }
                )

                MetricOrb(
                    value: "\(Int(calories))",
                    unit: "kcal",
                    label: "Calories",
                    color: progressColor(calorieProgress),
                    progress: calorieProgress,
                    action: { showFoodQuickPicker = true },
                    onWhy: {
                        whyItem = WhyItem(title: "Calories today", value: Tr.f("%lld of %lld kcal", Int(calories), Int(calorieTarget)),
                            rows: [("Source", "The meals and snacks you've logged today."),
                                   ("Target", Tr.f("%lld kcal for %@, from your goal and body stats during setup.", Int(calorieTarget), Tr.t(appState.isTrainingDay ? "a training day" : "a rest day")))],
                            note: "Calorie counts from food databases are estimates.")
                    }
                )

                MetricOrb(
                    value: waterMl >= 1000 ? String(format: "%.1f", Double(waterMl) / 1000) : "\(waterMl)",
                    unit: waterMl >= 1000 ? "L" : "ml",
                    label: "Water",
                    color: progressColor(waterProgress),
                    progress: waterProgress,
                    action: { showWaterSheet = true },
                    onWhy: {
                        whyItem = WhyItem(title: "Water today", value: Tr.f("%lld of %lld ml", waterMl, Int(waterTarget)),
                            rows: [("Source", "Drinks you've logged in Paya, including ones added from your Apple Watch."),
                                   ("Target", Tr.f("%lld ml per day.", Int(waterTarget)))],
                            note: "Paya only counts what you log. It can't see water you drink without logging it.")
                    }
                )

                MetricOrb(
                    value: viewModel.latestWeight.map { String(format: "%.1f", $0) } ?? "—",
                    unit: "kg",
                    label: "Weight",
                    color: Pulse.recovery,
                    action: { showWeightEntry = true },
                    onWhy: {
                        let src: String
                        switch viewModel.latestWeightSource {
                        case .appleHealth: src = "Apple Health (e.g. a smart scale)"
                        case .manual: src = "You entered it manually"
                        default: src = "No weight recorded yet"
                        }
                        whyItem = WhyItem(title: "Weight", value: viewModel.latestWeight.map { String(format: "%.1f kg", $0) } ?? "No weight yet",
                            rows: [("Source", src), ("Recorded", whyDate(viewModel.latestWeightDate))],
                            note: "Day-to-day weight moves with water and food. Look at the trend, not a single reading.")
                    }
                )

                // Live HR (BLE/Watch) takes priority over resting HR from HealthKit.
                // Read directly from source @Observable — LiveHRManager's computed
                // properties don't propagate observation across object boundaries.
                if let liveBPM = BLEHeartRateManager.shared.currentBPM {
                    MetricOrb(
                        value: "\(liveBPM)",
                        unit: "bpm",
                        label: "♥ Live",
                        color: LiveHRManager.shared.zone(for: liveBPM)?.color ?? Pulse.vitals,
                        progress: min(Double(liveBPM) / 200.0, 1.0),
                        action: { selectedTab = 3 }
                    )
                } else if let watchBPM = WatchSessionManager.shared.watchHeartRate,
                          let ts = WatchSessionManager.shared.watchHeartRateTimestamp,
                          Date().timeIntervalSince(ts) < 30 {
                    MetricOrb(
                        value: "\(watchBPM)",
                        unit: "bpm",
                        label: "♥ Watch",
                        color: LiveHRManager.shared.zone(for: watchBPM)?.color ?? Pulse.vitals,
                        progress: min(Double(watchBPM) / 200.0, 1.0),
                        action: { selectedTab = 3 }
                    )
                } else if let hr = viewModel.appleHealthHR {
                    MetricOrb(
                        value: "\(hr)",
                        unit: "bpm",
                        label: viewModel.appleHealthHRIsResting ? "Resting HR" : "Last HR",
                        color: Pulse.vitals,
                        // Inverted: lower resting HR = better (Reimers et al. 2013).
                        // Only meaningful for a true RESTING reading — a latest-sample
                        // fallback is activity-influenced, so no ring rather than a made-up one.
                        progress: viewModel.appleHealthHRIsResting
                            ? 1.0 - max(0, min((Double(hr) - 45) / 55, 1.0))
                            : nil,
                        action: { selectedTab = 3 },
                        freshness: viewModel.appleHealthHRDate.map {
                            let m = max(1, Int(Date().timeIntervalSince($0) / 60))
                            return m < 60 ? Tr.f("%lldm ago", m) : Tr.f("%lldh ago", m / 60)
                        },
                        onWhy: {
                            whyItem = WhyItem(title: viewModel.appleHealthHRIsResting ? "Resting heart rate" : "Last heart rate",
                                value: "\(hr) " + Tr.t("bpm"),
                                rows: [("Source", viewModel.appleHealthHRIsResting
                                    ? "Apple Health's resting heart rate, calculated by your Apple Watch."
                                    : "The most recent heart-rate reading in Apple Health (not a resting value)."),
                                       ("Recorded", whyDate(viewModel.appleHealthHRDate))],
                                note: viewModel.appleHealthHRIsResting ? nil : "Only shown if it's under 3 hours old.")
                        }
                    )
                }
            }
            .padding(.horizontal, 4)
            .padding(.vertical, 14)
        }
        .scrollClipDisabled()
        .opacity(hasAppeared ? 1 : 0)
        .offset(y: hasAppeared ? 0 : 20)
    }

    // MARK: - Hero Insight

    private var heroInsightCard: some View {
        Group {
            let hour = Calendar.current.component(.hour, from: .now)

            if appState.morningCheckInEnabled && !viewModel.hasCheckedInToday && hour < 12 {
                HeroInsight(
                    emoji: "☀️",
                    headline: "Start your day",
                    detail: "A quick check-in helps personalize your training intensity and recovery recommendations.",
                    accentColor: Pulse.nutrition,
                    action: { showCheckIn = true }
                )
            } else if let sleep = viewModel.appleHealthSleep, hour < 10 {
                HeroInsight(
                    emoji: sleep >= 7 ? "😴" : "⚡",
                    headline: sleep >= 7 ? "Solid recovery base" : "Light sleep — go easier today",
                    detail: Tr.f("%.1f hours of sleep. %@", sleep,
                                 Tr.t(sleep >= 7 ? "Your body had time to recover. Push if readiness agrees." : "Below 7h — consider reducing volume ~20%.")),
                    accentColor: sleep >= 7 ? Pulse.recovery : Pulse.warning
                )
            } else if let lastSession = viewModel.lastSession,
                      Calendar.current.isDateInToday(lastSession.date),
                      lastSession.isCompleted {
                let duration = Int(lastSession.durationMinutes)
                let exerciseCount = lastSession.exercises.count
                HeroInsight(
                    emoji: "🏋️",
                    headline: "Session complete",
                    detail: Tr.f("%lld exercises in %lld min. Great work — check your trends to see progress.", exerciseCount, duration),
                    accentColor: Pulse.positive,
                    action: { selectedTab = 4 }
                )
            } else if hasReadiness && readinessScore >= 80 {
                HeroInsight(
                    emoji: "🟢",
                    headline: "You're ready to push",
                    detail: "Readiness is high. Your body is primed for progression — consider adding intensity or volume.",
                    accentColor: Pulse.positive
                )
            } else if hasReadiness && readinessScore < 40 {
                HeroInsight(
                    emoji: "🔴",
                    headline: "Recovery needs attention",
                    detail: "Low readiness score. Consider a rest day or light mobility work. Your body is asking for time.",
                    accentColor: Pulse.critical
                )
            } else {
                HeroInsight(
                    emoji: "💪",
                    headline: appState.isTrainingDay ? "Training day" : "Rest & recover",
                    detail: appState.isTrainingDay
                        ? "Your session is ready. Warm up before lifting to reduce injury risk."
                        : "Recovery + nutrition focus today. Protein front-loading optimizes repair.",
                    accentColor: appState.isTrainingDay ? Pulse.energy : Pulse.recovery,
                    action: appState.isTrainingDay ? { selectedTab = 1 } : nil
                )
            }
        }
    }

    // MARK: - Flare Alert

    private func flareAlert(_ assessment: FlareRiskAssessment, forecast: FlareForecastEngine.Forecast?) -> some View {
        // Today's level can legitimately be .low while the forecast is
        // worsening — the card's headline and color should track whichever
        // is more urgent, not just today's snapshot, or the leading-
        // indicator case would show as a bland "low risk" card.
        let isForecastLed = assessment.level == .low && forecast?.trajectory == .worsening
        let color = assessment.level == .high ? Pulse.critical
            : (assessment.level == .low && isForecastLed) ? Pulse.warning
            : Pulse.warning

        return Button { showFlareRiskDetail = true } label: {
            HStack(spacing: 12) {
                Image(systemName: isForecastLed ? "chart.line.uptrend.xyaxis" : "exclamationmark.triangle.fill")
                    .font(.pulse(size: 20))
                    .foregroundColor(color)

                VStack(alignment: .leading, spacing: 2) {
                    Text((isForecastLed ? Tr.t("Flare risk rising") : Tr.f("Flare risk: %@", Tr.t(assessment.level.displayName)))
                         + (assessment.confidence == .learning ? " · " + Tr.t("early estimate") : ""))
                        .font(.pulse(size: 14, weight: .bold))
                        .foregroundColor(Pulse.textPrimary)
                    Text(isForecastLed
                         ? (forecast?.summary ?? "")
                         : (assessment.recommendation.components(separatedBy: ".").first ?? ""))
                        .font(.pulse(size: 12))
                        .foregroundColor(Pulse.textSecondary)
                        .lineLimit(2)
                }

                Spacer()

                Image(systemName: "chevron.right")
                    .font(.pulse(size: 11, weight: .bold))
                    .foregroundColor(Pulse.textTertiary)
            }
            .pulseSurfaceGlow(
                color: color,
                padding: 16
            )
        }
        .buttonStyle(PulsePress())
    }

    // MARK: - Today's Focus

    private var todayFocus: some View {
        Group {
            if appState.isTrainingDay {
                Button { selectedTab = 1 } label: {
                    HStack(spacing: 16) {
                        ZStack {
                            Circle()
                                .fill(Pulse.energy.opacity(0.15))
                                .frame(width: 52, height: 52)
                            Image(systemName: "figure.strengthtraining.traditional")
                                .font(.pulse(size: 22))
                                .foregroundColor(Pulse.energy)
                        }

                        VStack(alignment: .leading, spacing: 4) {
                            Text("Start training")
                                .font(.pulse(size: 17, weight: .bold, design: .rounded))
                                .foregroundColor(Pulse.textPrimary)
                            if let dayName = todayTrainingDay?.name {
                                Text(dayName)
                                    .font(.pulse(size: 13, weight: .medium))
                                    .foregroundColor(Pulse.textSecondary)
                            }
                        }

                        Spacer()

                        Image(systemName: "arrow.right.circle.fill")
                            .font(.pulse(size: 28))
                            .foregroundColor(Pulse.energy)
                    }
                    .pulseSurfaceGlow(color: Pulse.energy, padding: 16)
                }
                .buttonStyle(PulsePress())
            } else {
                VStack(spacing: 0) {
                    HStack(spacing: 16) {
                        ZStack {
                            Circle()
                                .fill(Pulse.recovery.opacity(0.15))
                                .frame(width: 52, height: 52)
                            Image(systemName: "leaf.fill")
                                .font(.pulse(size: 22))
                                .foregroundColor(Pulse.recovery)
                        }

                        VStack(alignment: .leading, spacing: 4) {
                            Text("Rest day")
                                .font(.pulse(size: 17, weight: .bold, design: .rounded))
                                .foregroundColor(Pulse.textPrimary)
                            Text("Recovery + nutrition focus")
                                .font(.pulse(size: 13, weight: .medium))
                                .foregroundColor(Pulse.textSecondary)
                        }

                        Spacer()

                        Button {
                            showAdHocPicker = true
                        } label: {
                            Text("Train anyway")
                                .font(.pulse(size: 12, weight: .semibold))
                                .foregroundColor(Pulse.energy)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                                .background(Pulse.energy.opacity(0.12))
                                .clipShape(Capsule())
                        }
                    }
                }
                .pulseSurfaceGlow(color: Pulse.recovery, padding: 16)
                .confirmationDialog("Pick a session", isPresented: $showAdHocPicker) {
                    let days = TrainingDayStore.allSnapshots(context: modelContext)
                    ForEach(days, id: \.code) { day in
                        Button("\(day.name) — \(day.focus)") {
                            selectedTab = 1
                        }
                    }
                }
            }
        }
    }

    // MARK: - Week Pulse

    @State private var weekDayStatuses: [WeekDayStatus] = []

    private var weekPulse: some View {
        VStack(spacing: 12) {
            // Tap the header or the card to open the full month calendar.
            Button { showTrainingCalendar = true; Haptics.light() } label: {
                HStack {
                    PulseSectionHeader(title: "This week", icon: "calendar")
                    Spacer()
                    Text("Month")
                        .font(.pulse(size: 12, weight: .semibold))
                        .foregroundColor(Pulse.textTertiary)
                    Image(systemName: "chevron.right")
                        .font(.pulse(size: 11, weight: .bold))
                        .foregroundColor(Pulse.textTertiary)
                }
            }
            .buttonStyle(.plain)
            .accessibilityHint("Opens the full training calendar")

            VStack(spacing: 14) {
                // Day-by-day dot strip (Mon–Sun)
                if !weekDayStatuses.isEmpty {
                    HStack(spacing: 0) {
                        ForEach(weekDayStatuses) { day in
                            VStack(spacing: 6) {
                                Text(day.label)
                                    .font(.pulse(size: 9, weight: .bold))
                                    .foregroundColor(day.isToday ? Pulse.textPrimary : Pulse.textTertiary)

                                ZStack {
                                    Circle()
                                        .fill(day.dotColor.opacity(day.isToday ? 0.2 : 0.1))
                                        .frame(width: 28, height: 28)

                                    if day.trained {
                                        Image(systemName: "checkmark")
                                            .font(.pulse(size: 10, weight: .black))
                                            .foregroundColor(Pulse.positive)
                                    } else if day.isToday {
                                        Circle()
                                            .fill(Pulse.energy)
                                            .frame(width: 6, height: 6)
                                    } else if day.isFuture {
                                        Circle()
                                            .stroke(Color.white.opacity(0.08), lineWidth: 1)
                                            .frame(width: 28, height: 28)
                                    }
                                }

                                if day.isToday {
                                    Capsule()
                                        .fill(Pulse.energy)
                                        .frame(width: 12, height: 2)
                                } else {
                                    Spacer().frame(height: 2)
                                }
                            }
                            .frame(maxWidth: .infinity)
                        }
                    }
                }

                // Stats row
                HStack(spacing: 0) {
                    weekStat(
                        value: "\(viewModel.thisWeekSessions)/\(viewModel.thisWeekPossibleSessions)",
                        label: "Sessions",
                        color: Pulse.energy
                    )
                    Divider()
                        .frame(height: 30)
                        .overlay(Color.white.opacity(0.1))
                    weekStat(
                        value: viewModel.thisWeekVolume > 0 ? String(format: "%.1ft", viewModel.thisWeekVolume / 1000) : "—",
                        label: "Volume",
                        color: Pulse.positive
                    )
                    Divider()
                        .frame(height: 30)
                        .overlay(Color.white.opacity(0.1))
                    weekStat(
                        value: lastSessionLabel,
                        label: "Last session",
                        color: Pulse.recovery
                    )
                }
            }
            .pulseSurface(padding: 16)
        }
    }

    private func weekStat(value: String, label: String, color: Color) -> some View {
        VStack(spacing: 4) {
            Text(value)
                .font(.pulse(size: 18, weight: .bold, design: .rounded))
                .foregroundColor(color)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(label)
                .font(.pulse(size: 10, weight: .medium))
                .foregroundColor(Pulse.textTertiary)
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: - Quick Actions

    private var quickActions: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                PulseChip(icon: "fork.knife", label: "Log food", color: Pulse.nutrition) {
                    showFoodQuickPicker = true
                }
                PulseChip(icon: "drop.fill", label: "Water", color: Pulse.hydration) {
                    showWaterSheet = true
                }
                if appState.morningCheckInEnabled && !viewModel.hasCheckedInToday {
                    PulseChip(icon: "sun.max.fill", label: "Check in", color: Pulse.nutrition) {
                        showCheckIn = true
                    }
                }
                PulseChip(icon: "chart.line.uptrend.xyaxis", label: "Insights", color: Pulse.ai) {
                    selectedTab = 4
                }
                if FeatureFlags.externalAI {
                    PulseChip(icon: "sparkles", label: "Ask Paya", color: Pulse.ai) {
                        showAskPaya = true
                    }
                }
            }
            .padding(.horizontal, 20)
        }
        .padding(.horizontal, -20)
    }

    // MARK: - Helpers

    private var lastSessionLabel: String {
        guard let days = viewModel.lastSessionDaysAgo else { return "—" }
        if days == 0 { return "Today" }
        if days == 1 { return "Yesterday" }
        return Tr.f("%lldd ago", days)
    }

    private var profileInitials: String {
        let name = appState.profile.name
        let parts = name.components(separatedBy: " ").filter { !$0.isEmpty }
        if parts.isEmpty { return "P" }
        if parts.count == 1 { return String(parts[0].prefix(1)).uppercased() }
        return (String(parts[0].prefix(1)) + String(parts[1].prefix(1))).uppercased()
    }

    private var greetingText: String {
        let hour = Calendar.current.component(.hour, from: .now)
        if hour < 12 { return Tr.t("Good morning,") }
        if hour < 17 { return Tr.t("Good afternoon,") }
        return Tr.t("Good evening,")
    }

    private var unreadNotificationCount: Int {
        guard let profileId = appState.currentProfileId else { return 0 }
        return notificationRecords.filter { $0.profileId == profileId && $0.readAt == nil }.count
    }

    // MARK: - Health Journey Banner

    private func healthJourneyBanner(profile: PersonProfile) -> some View {
        Button {
            showHealthJourney = true
        } label: {
            HStack(spacing: 14) {
                ZStack {
                    Circle()
                        .fill(Pulse.ai.opacity(0.15))
                        .frame(width: 44, height: 44)
                    Image(systemName: "heart.text.clipboard.fill")
                        .font(.pulse(size: 20))
                        .foregroundColor(Pulse.ai)
                }

                VStack(alignment: .leading, spacing: 3) {
                    Text("Complete your Health Journey")
                        .font(.subheadline.weight(.bold))
                        .foregroundColor(Pulse.textPrimary)
                    Text("Personalize nutrition, exercise & supplement safety")
                        .font(.caption2)
                        .foregroundColor(Pulse.textSecondary)
                }

                Spacer()

                Image(systemName: "chevron.right")
                    .font(.caption.weight(.bold))
                    .foregroundColor(Pulse.ai)
            }
            .pulseSurfaceGlow(color: Pulse.ai, radius: 16, padding: 14)
        }
        .buttonStyle(.plain)
    }

    // MARK: - Health Summary Entry
    //
    // Single consolidated entry point — was up to 3 separate full-width
    // cards (journey banner, contraindication badge, up to 2 nudge cards)
    // stacked back to back, all routine/informational and all competing for
    // the same visual weight as the flare alert above. Now one card: a
    // header that surfaces the single most urgent thing (top contraindication
    // warning, or a completion prompt), with nudges as compact rows inside
    // the same card instead of their own separate one.
    @ViewBuilder
    private var healthSummaryEntry: some View {
        if let profile = ProfileStore.current(context: modelContext) {
            if !profile.healthJourneyCompleted {
                healthJourneyBanner(profile: profile)
            } else {
                let report = HealthContraindicationEngine.generate(for: profile)
                let topWarning = report.allWarnings.sorted(by: { $0.severity > $1.severity }).first
                let nudges = HealthNudgeEngine.generate(profile: profile, context: modelContext)
                let visibleNudges = Array(nudges.prefix(2))
                let extraCount = nudges.count - visibleNudges.count
                let accentColor: Color = {
                    switch topWarning?.severity {
                    case .critical: return Pulse.critical
                    case .warning:  return Pulse.warning
                    case .caution:  return Pulse.warning
                    default:        return Pulse.ai
                    }
                }()

                if !report.isEmpty || !visibleNudges.isEmpty {
                    VStack(spacing: 0) {
                        Button {
                            showHealthProfileSummary = true
                        } label: {
                            VStack(spacing: 8) {
                                HStack(spacing: 10) {
                                    Image(systemName: "heart.text.clipboard")
                                        .font(.pulse(size: 16, weight: .semibold))
                                        .foregroundColor(accentColor)
                                        .frame(width: 32, height: 32)
                                        .background(accentColor.opacity(0.12))
                                        .clipShape(RoundedRectangle(cornerRadius: 8))

                                    VStack(alignment: .leading, spacing: 2) {
                                        Text("Health")
                                            .font(.pulse(size: 12, weight: .bold))
                                            .foregroundColor(Pulse.textPrimary)
                                        Text(topWarning.map { $0.title } ?? Tr.f("%lld personalized rules active", report.totalCount))
                                            .font(.pulse(size: 10))
                                            .foregroundColor(Pulse.textTertiary)
                                            .lineLimit(2)
                                    }

                                    Spacer()

                                    Image(systemName: "chevron.right")
                                        .font(.pulse(size: 10, weight: .bold))
                                        .foregroundColor(Pulse.textTertiary)
                                }
                            }
                        }
                        .buttonStyle(.plain)

                        if !visibleNudges.isEmpty {
                            Divider().padding(.vertical, 8)
                            VStack(spacing: 8) {
                                ForEach(visibleNudges) { nudge in
                                    nudgeCard(nudge)
                                }
                                if extraCount > 0 {
                                    Button {
                                        selectedTab = 3 // Health tab
                                    } label: {
                                        HStack {
                                            Text("+\(extraCount) more insight\(extraCount == 1 ? "" : "s")")
                                                .font(.pulse(size: 11, weight: .semibold))
                                                .foregroundColor(Pulse.ai)
                                            Spacer()
                                        }
                                    }
                                }
                            }
                        }
                    }
                    .padding(12)
                    .background(
                        RoundedRectangle(cornerRadius: 14)
                            .fill(Pulse.surfaceFallback)
                            .overlay(
                                RoundedRectangle(cornerRadius: 14)
                                    .stroke(accentColor.opacity(0.1), lineWidth: 1)
                            )
                    )
                }
            }
        }
    }

    private func nudgeCard(_ nudge: HealthNudgeEngine.Nudge) -> some View {
        let accentColor = nudgeColor(nudge.priority)

        return HStack(alignment: .top, spacing: 12) {
            // Icon
            Image(systemName: nudge.icon)
                .font(.pulse(size: 14, weight: .semibold))
                .foregroundColor(accentColor)
                .frame(width: 30, height: 30)
                .background(accentColor.opacity(0.12))
                .clipShape(RoundedRectangle(cornerRadius: 8))

            // Content
            VStack(alignment: .leading, spacing: 4) {
                Text(nudge.title)
                    .font(.pulse(size: 13, weight: .bold))
                    .foregroundColor(Pulse.textPrimary)

                Text(nudge.detail)
                    .font(.pulse(size: 11.5))
                    .foregroundColor(Pulse.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)

                if let actionLabel = nudge.actionLabel {
                    Button {
                        handleNudgeAction(nudge.action)
                    } label: {
                        Text(actionLabel)
                            .font(.pulse(size: 11, weight: .bold))
                            .foregroundColor(accentColor)
                    }
                    .padding(.top, 2)
                }
            }

            Spacer(minLength: 0)
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(Pulse.surfaceFallback)
                .overlay(
                    RoundedRectangle(cornerRadius: 12)
                        .stroke(accentColor.opacity(0.15), lineWidth: 0.5)
                )
        )
    }

    private func handleNudgeAction(_ action: HealthNudgeEngine.Nudge.Action) {
        switch action {
        case .none:
            break
        case .switchTab(let tab):
            selectedTab = tab
        case .openSheet(let sheet):
            switch sheet {
            case .water:    showWaterSheet = true
            case .food:     showFoodQuickPicker = true
            case .training: selectedTab = 1
            case .checkIn:  showCheckIn = true
            }
        }
    }

    private func nudgeColor(_ priority: HealthNudgeEngine.Nudge.Priority) -> Color {
        switch priority {
        case .urgent: return Pulse.critical
        case .high:   return Pulse.warning
        case .medium: return Pulse.ai
        case .low:    return Pulse.recovery
        }
    }

    /// One router for both the in-app notification list and system notification taps,
    /// so every notification lands on the thing it is about.
    private func routeNotification(category: NotificationCategory?, destination: NotificationDestination?) {
        switch category {
        case .weeklyDigest: selectedTab = 0; showWeeklyReview = true; return
        case .flareRisk:
            selectedTab = 0
            if viewModel.flareAssessment != nil { showFlareRiskDetail = true }
            return
        case .recovery:
            selectedTab = 0
            if viewModel.readiness != nil { showReadinessDetail = true }
            return
        case .hydration: selectedTab = 0; showWaterSheet = true; return
        case .weighIn: selectedTab = 0; showWeightEntry = true; return
        case .meal: selectedTab = 0; showFoodQuickPicker = true; return
        case .medication, .supplement: selectedTab = 3; return
        default: break
        }
        switch destination {
        case .home: selectedTab = 0
        case .train: selectedTab = 1
        case .nutrition: selectedTab = 2
        case .health: selectedTab = 3
        case .progress: selectedTab = 4
        case .settings: showSettings = true
        case .none: break
        }
    }

    private func handlePendingRoute(_ route: String?) {
        guard let route else { return }
        appState.pendingNotificationRoute = nil
        // Give Home a moment to finish loading the data the detail sheets need.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
            switch route {
            case "weeklyReview": routeNotification(category: .weeklyDigest, destination: nil)
            case "flare": routeNotification(category: .flareRisk, destination: nil)
            case "recovery": routeNotification(category: .recovery, destination: nil)
            case "water": routeNotification(category: .hydration, destination: nil)
            case "weight": routeNotification(category: .weighIn, destination: nil)
            case "food": routeNotification(category: .meal, destination: nil)
            default: break
            }
        }
    }

    private func loadData() {
        let now = Date()
        guard now.timeIntervalSince(lastLoadTime) > 15 else { return }
        lastLoadTime = now

        viewModel.load(context: modelContext)
        todayTrainingDay = TrainingDayStore.today(context: modelContext)
        Task {
            todaysPicture = await viewModel.loadDashboardSnapshot(context: modelContext, profile: appState.profile)
            if appState.flareEngineEnabled,
               appState.profile.preFlareAlertsEnabled,
               let assessment = viewModel.flareAssessment {
                // Forecast-led case: today's assessed level can be .low
                // while the trend is worsening — schedulePreFlareAlert only
                // fires at .elevated+, so without this override the entire
                // point of the forecast (catching risk BEFORE today's score
                // reflects it) would never reach a notification, only
                // whoever happens to open the app.
                let isForecastLed = assessment.level == .low && viewModel.flareForecast?.trajectory == .worsening
                let effectiveLevel = isForecastLed ? .elevated : assessment.level
                let effectiveRecommendation = isForecastLed
                    ? (viewModel.flareForecast?.summary ?? assessment.recommendation)
                    : assessment.recommendation

                await NotificationManager.shared.schedulePreFlareAlert(
                    riskLevel: effectiveLevel,
                    recommendation: effectiveRecommendation,
                    context: modelContext,
                    profile: appState.profile
                )
            }
            // Daily briefing — one synthesized morning notification instead
            // of scattered pings. Guarded first so the narrative synthesis
            // (4 concurrent engines) only actually runs once per day, not
            // on every dashboard load.
            if !NotificationManager.shared.hasScheduledDailyBriefingToday() {
                let wellness = await WellnessCorrelationEngine.analyzeToday(context: modelContext)
                if let narrative = await DailyNarrativeEngine.build(
                    context: modelContext,
                    sexRaw: appState.profile.sexRaw,
                    flareAssessment: viewModel.flareAssessment,
                    flareForecast: viewModel.flareForecast,
                    wellnessInsights: wellness
                ) {
                    WatchHealthPush.cacheBriefing(narrative.headline.text)
                    WatchHealthPush.pushFlareAndBriefing(
                        assessment: viewModel.flareAssessment,
                        forecast: viewModel.flareForecast,
                        flareEnabled: appState.flareEngineEnabled,
                        weightKg: viewModel.latestWeight
                    )
                    await NotificationManager.shared.scheduleDailyBriefing(
                        headline: narrative.headline.text,
                        context: modelContext,
                        profile: appState.profile
                    )
                    NarrativeHistoryStore.record(headline: narrative.headline, context: modelContext)
                }
            }
            if let readiness = viewModel.readiness {
                NotificationManager.shared.scheduleRecoveryPrompt(
                    score: readiness.score,
                    bandLabel: readiness.band.rawValue,
                    drivers: readiness.drivers,
                    context: modelContext,
                    profile: appState.profile
                )
                // Push the phone's baseline-relative score to the watch so
                // it doesn't have to guess from population-average thresholds
                WatchSessionManager.shared.pushReadiness(
                    score: readiness.score,
                    band: readiness.band.rawValue,
                    recommendation: readiness.recommendation
                )
            }
            WatchHealthPush.pushFlareAndBriefing(
                assessment: viewModel.flareAssessment,
                forecast: viewModel.flareForecast,
                flareEnabled: appState.flareEngineEnabled,
                weightKg: viewModel.latestWeight,
                sleepHours: viewModel.appleHealthSleep,
                hrvMs: viewModel.appleHealthHRV,
                restingHR: viewModel.appleHealthHRIsResting ? viewModel.appleHealthHR : nil
            )
            WatchHealthPush.pushQuickMeals(context: modelContext)
            if appState.isTrainingDay {
                let day = Calendar.current.startOfDay(for: Date()).timeIntervalSince1970
                NotificationManager.shared.recordInInbox(
                    category: .training,
                    title: "Training day",
                    body: "Your planned session is ready when you are.",
                    destination: .train,
                    deduplicationKey: "training_day_\(Int(day))",
                    context: modelContext
                )
            }
            await MilestoneEngine.checkDailyMilestones(context: modelContext, profile: appState.profile)
            AchievementEngine.evaluate(sessions: viewModel.allCompletedSessions, context: modelContext)
            LifestyleReminderScheduler.evaluate(profile: appState.profile, context: modelContext)
            await WeeklyDigestEngine.evaluateAndDeliver(userProfile: appState.profile, context: modelContext, apiKey: appState.anthropicAPIKey)
            await EnvironmentalReadingCapture.captureIfNeeded(context: modelContext)

            TrainingDayStore.seedIfNeeded(context: modelContext)
            let todayDay = TrainingDayStore.today(context: modelContext)
            let exerciseNames: [String]? = todayDay.flatMap { day in
                let sessionType = SessionType(rawValue: day.code) ?? .a
                let exercises = ProgramData.exercises(for: sessionType)
                return exercises.prefix(5).map(\.name)
            }
            WidgetSnapshotWriter.write(
                recoveryScore: viewModel.readiness?.score,
                recoveryBand: viewModel.readiness?.band.rawValue,
                trainingDayLabel: todayDay?.name,
                isTrainingDay: appState.isTrainingDay,
                waterMl: WaterStore.todayTotal(context: modelContext),
                waterTargetMl: WaterStore.dailyTargetMl,
                proteinG: viewModel.todaysNutrition?.totalProtein ?? 0,
                proteinTargetG: viewModel.todaysNutrition?.proteinTarget ?? 0,
                calories: viewModel.todaysNutrition?.totalCalories ?? 0,
                calorieTarget: viewModel.todaysNutrition?.calorieTarget ?? 0,
                nextExercises: exerciseNames
            )

            // Training streak: consecutive days with completed sessions ending today or yesterday
            let streakCalendar = Calendar.current
            let streakToday = streakCalendar.startOfDay(for: Date())
            let completed = viewModel.allCompletedSessions
            var streak = 0
            for dayOffset in 0...30 {
                guard let checkDay = streakCalendar.date(byAdding: .day, value: -dayOffset, to: streakToday) else { break }
                if completed.contains(where: { streakCalendar.isDate($0.date, inSameDayAs: checkDay) }) {
                    streak += 1
                } else if dayOffset == 0 {
                    continue
                } else {
                    break
                }
            }
            trainingStreak = streak

            // Week day statuses (Mon–Sun)
            let weekCalendar = Calendar(identifier: .iso8601)
            let todayWeekday = weekCalendar.component(.weekday, from: Date())
            let mondayOffset = (todayWeekday + 5) % 7
            guard let monday = weekCalendar.date(byAdding: .day, value: -mondayOffset, to: streakCalendar.startOfDay(for: Date())) else { return }
            let dayLabels = ["M", "T", "W", "T", "F", "S", "S"]
            var statuses: [WeekDayStatus] = []
            for i in 0..<7 {
                guard let day = streakCalendar.date(byAdding: .day, value: i, to: monday) else { continue }
                let dayStart = streakCalendar.startOfDay(for: day)
                let isToday = streakCalendar.isDateInToday(day)
                let isFuture = day > Date()
                let trained = completed.contains(where: { streakCalendar.isDate($0.date, inSameDayAs: dayStart) })
                statuses.append(WeekDayStatus(id: i, label: dayLabels[i], trained: trained, isToday: isToday, isFuture: isFuture && !isToday))
            }
            weekDayStatuses = statuses
        }
    }
}
