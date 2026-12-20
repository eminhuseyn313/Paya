import SwiftUI
import SwiftData

// MARK: - Pulse Dashboard (Home)
//
// Order: greeting, Today hero (rings + one decision line), ONE main action,
// optional next-step card (warning / check-in / weekly review), coach card
// (+ Ask Paya), this week + weekly streak, 2x2 vital tiles, stress, "More".
// Building blocks live in HomeComponents.swift.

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
    @State private var showMorningBrief = false
    @State private var adaptiveTick = 0
    @State private var foodDaysCache = 0
    @State private var showSetup = false
    @State private var showKnowsYou = false
    @State private var brief = MorningBrief.shared
    @State private var weeklyStreak: Int = 0

    private var readinessScore: Int {
        viewModel.readiness?.score ?? viewModel.recoveryScore ?? 0
    }

    /// True only when a real readiness/recovery value exists. `readinessScore`
    /// coerces nil to 0, so every "is it low/high" check MUST gate on this
    /// first — otherwise a user with no data reads as a score of 0.
    private var hasReadiness: Bool {
        viewModel.readiness != nil || viewModel.recoveryScore != nil
    }


    private var readinessBand: String {
        hasReadiness ? Pulse.state(.recovery, Double(readinessScore)).label : Tr.t("No data yet")
    }

    private var stateColor: Color {
        if !hasReadiness { return Pulse.textTertiary }
        return Pulse.scoreTint(.recovery, Double(readinessScore))
    }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var showWeeklyReview = false
    @State private var showTrainingCalendar = false
    @State private var showWeekSheet = false
    @AppStorage("home_more_expanded") private var moreExpanded = false

    // MARK: - One next action
    // Home answers one question first — "what should I do right now?" — with a
    // single card, in priority order: a health warning, then the morning
    // check-in, then today's training/rest focus. Everything else is one tap
    // away under "More for today" (progressive disclosure, as Oura's Today tab
    // and WHOOP's tiered home do) instead of stacking ten cards.

    private enum NextAction { case flare, checkIn, weekly, focus }

    private var flareNeeded: Bool {
        TodayState.isFlare(assessment: viewModel.flareAssessment,
                           forecast: viewModel.flareForecast,
                           enabled: appState.flareEngineEnabled && AdaptiveStore.flareAllowed(isFlareDay: appState.isFlareDay))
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
            checkInCard
        case .weekly:
            WeeklyReviewCard { showWeeklyReview = true }
        case .focus:
            EmptyView()
        }
    }

    private var checkInCard: some View {
        HeroInsight(
            emoji: "☀️",
            headline: Tr.t("Start your day"),
            detail: Tr.t("A quick check-in helps personalize your training intensity and recovery recommendations."),
            accentColor: Pulse.nutrition,
            action: { showCheckIn = true }
        )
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
                .pulseCard(tint: Pulse.ai, radius: 24, padding: 0)
            }
            .buttonStyle(PulsePress())
            .accessibilityLabel("More for today")
            .accessibilityValue(moreExpanded ? "Expanded" : "Collapsed")
            .accessibilityHint("Shows insights, daily actions and health shortcuts")

            if moreExpanded {
                VStack(spacing: Pulse.homeGap) {
                    if nextAction != .focus { nextActionCard }
                    if DailyConsultant.shared.isOn && !brief.status.showsHero {
                        DailyCoachCard(holdBack: flareNeeded)
                    }
                    HomeCoachCard(text: coachText) { showAskPaya = true }
                    StressCard()
                    if nextAction != .checkIn && appState.morningCheckInEnabled && !viewModel.hasCheckedInToday {
                        checkInCard
                    }
                    DailyActionCard()
                    LifestyleInsightsCard()
                    healthSummaryEntry
                    ShareCardsRow()
                }
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
    }

    // MARK: - Coach text (always names one of the user's numbers, or is hidden)

    private var coachText: String? {
        guard hasReadiness, let report = viewModel.readiness else { return nil }
        _ = report
        return Tr.f("Recovery is %lld (%@)", readinessScore, readinessBand)
    }

    private var weekDoneCount: Int { viewModel.thisWeekSessions }
    private var weekPlannedCount: Int { max(1, viewModel.thisWeekPossibleSessions) }

    private var lastWorkoutText: String? {
        guard viewModel.lastSessionDaysAgo != nil else { return nil }
        return lastSessionLabel
    }

    var body: some View {
        NavigationStack {
            ZStack {
                // ━━━ Atmospheric Background ━━━
                atmosphericBackground

                ScrollView(showsIndicators: false) {
                    VStack(spacing: Pulse.homeGap) {

                        Group {
                            // 1. Greeting

                            // 2. Today's call (the only verdict in the app). The rings are gone:
                            // recovery lives inside "Why" on the call card.
                            greetingBar.padding(.top, 0)
                            .onChange(of: viewModel.readiness?.score, initial: true) { _, _ in
                                // Same readiness feeds the one shared verdict (also published from Health).
                                if let r = viewModel.readiness {
                                    appState.publishToday(readiness: .some(TodayState.Readiness(band: r.band)),
                                                          deloadActive: DeloadEngine.isDeloadActive)
                                }
                            }

                        }

                        // The adaptive composer decides which cards appear, in which order, and why.
                        ForEach(Array(adaptiveSlots.enumerated()), id: \.offset) { _, item in
                            slotView(item)
                        }

                        // 8. Everything else, one tap deeper (coach, stress, daily actions, sharing)
                        moreToday

                        Spacer().frame(height: 56)
                    }
                    .padding(.horizontal, 20)
                }
                .contentMargins(.bottom, 20, for: .scrollContent)   // keeps the last card clear of the tab bar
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
                        recommendation: Tr.t("Limited biometric history — check back tomorrow for a baseline-relative score."),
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
            .sheet(isPresented: $showMorningBrief) { MorningBriefView() }
            .sheet(isPresented: $showWeeklyReview) { WeeklyReviewView() }
            .sheet(isPresented: $showTrainingCalendar) { TrainingCalendarSheet() }
            .sheet(isPresented: $showWeekSheet) { WeekSheet() }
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
        .onChange(of: appState.dataRefreshTrigger) { _, _ in loadData(); refreshAdaptiveCache() }
        .onReceive(NotificationCenter.default.publisher(for: .adaptiveChanged)) { _ in adaptiveTick += 1; loadData() }
        .fullScreenCover(isPresented: $showSetup) {
            AdaptiveSetupView { showSetup = false; adaptiveTick += 1 }
                .environment(appState)
        }
        .sheet(isPresented: $showKnowsYou) {
            KnowsYouView { adaptiveTick += 1; loadData() }
        }
        .task {
            refreshAdaptiveCache()
            if AdaptiveStore.needsSetup { showSetup = true }
            if let p = AdaptiveStore.current(), AdaptiveStore.personaName.isEmpty {
                AdaptiveLearner.learn(now: .now, profile: p, events: BehaviourLog.all(), lateMin: RemoteConfig.current.lateWorkoutMin ?? 6)
                adaptiveTick += 1
            }
            await RemoteConfig.refreshIfStale()
            adaptiveTick += 1
        }
        .onChange(of: flareNeeded) { _, now in appState.publishToday(flare: now) }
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
            Text("Paya reads your sleep, heart rate, heart rate variability, steps, weight and workouts to personalize training, recovery and nutrition. It writes back only your weight and completed workouts. Your data stays on your device and is never sold.")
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
                            .foregroundColor(Pulse.aiText)
                    }

                    VStack(alignment: .leading, spacing: 2) {
                        Text(greetingText)
                            .font(.pulse(size: 15, weight: .medium))
                            .foregroundColor(Pulse.textTertiary)
                        HStack(spacing: 8) {
                            Text(appState.profile.name.isEmpty ? "Athlete" : appState.profile.name.components(separatedBy: " ").first ?? "Athlete")
                                .font(.pulse(size: 26, weight: .bold, design: .rounded))
                                .foregroundColor(Pulse.textPrimary)

                        }
                    }
                }
            }
            .buttonStyle(PulsePress())
            .accessibilityLabel("Profile and switch profile")

            Spacer()

            // One entry to every coach and Q&A: "Ask"
            Button { showAskPaya = true } label: {
                HStack(spacing: 6) {
                    Image(systemName: "sparkles").font(.pulse(size: 14, weight: .semibold))
                    Text(verbatim: Tr.t("Ask")).font(.pulse(size: 15, weight: .semibold))
                }
                .foregroundColor(Pulse.aiText)
                .padding(.horizontal, 14)
                .frame(minHeight: 44)
                .background(Pulse.ai.opacity(0.14))
                .clipShape(Capsule())
            }
            .accessibilityLabel(Tr.t("Ask"))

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
                        Circle()
                            .fill(Pulse.hydration)
                            .frame(width: 10, height: 10)
                            .offset(x: -8, y: 8)
                    }
                }
            }
            .accessibilityLabel(unreadNotificationCount > 0 ? Tr.f("Notifications, %lld unread", unreadNotificationCount) : Tr.t("Notifications"))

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


    // MARK: - ONE main action

    private var primaryAction: some View {
        let running = appState.isSessionActive
        let day = todayTrainingDay
        let isTrainingToday = day != nil || appState.isTrainingDay
        return VStack(spacing: 4) {
            if running {
                HomePrimaryButton(
                    title: appState.activeSessionLabel.isEmpty
                        ? Tr.t("Resume workout")
                        : Tr.f("Resume %@", DayText.name(appState.activeSessionLabel)),
                    icon: "play.fill", tint: Pulse.energy
                ) { selectedTab = 1 }
            } else if let day {
                HomePrimaryButton(title: Tr.f("Start %@", Tr.t(day.name)), icon: "figure.strengthtraining.traditional", tint: Pulse.energy) {
                    selectedTab = 1
                }
            } else if isTrainingToday {
                HomePrimaryButton(title: Tr.t("Start training"), icon: "figure.strengthtraining.traditional", tint: Pulse.energy) {
                    selectedTab = 1
                }
            } else {
                HomePrimaryButton(title: Tr.t("Log food"), icon: "fork.knife", tint: Pulse.nutrition) {
                    showFoodQuickPicker = true
                }
                // One line instead of "No session planned" + a separate "Train anyway".
                HomeLinkButton(title: appState.todayState.planLine) { showAdHocPicker = true }
            }
        }
        .confirmationDialog("Pick a session", isPresented: $showAdHocPicker) {
            let days = TrainingDayStore.allSnapshots(context: modelContext)
            ForEach(days, id: \.code) { d in
                Button("\(d.name) — \(d.focus)") {
                    selectedTab = 1
                }
            }
        }
    }

    // MARK: - Adaptive layer

    private var adaptiveProfile: AdaptiveProfile {
        _ = adaptiveTick
        if let p = AdaptiveStore.current() { return p }
        // Before setup: behave like the classic Home (nothing hidden).
        var legacy = AdaptiveProfile(goal: .strength, level: .advanced, days: appState.profile.trainingDays,
                                     food: .daily, createdAt: .distantPast)
        legacy.appleHealth = true
        return legacy
    }

    private var hasWatchData: Bool {
        let cutoff = Date().addingTimeInterval(-3 * 86_400)
        return BiometricStore.shared.history.contains {
            $0.date >= cutoff && ($0.restingHR != nil || $0.hrv != nil || ($0.sleepHours ?? 0) > 0)
        }
    }

    private var adaptiveCall: AdaptiveCall {
        switch appState.todayState.call {
        case .push: return .push
        case .asPlanned: return .asPlanned
        case .easy: return .easy
        case .rest: return .rest
        }
    }

    private func refreshAdaptiveCache() {
        let w = DayTotals.week(context: modelContext, proteinTarget: Double(appState.profile.proteinTargetG),
                               plannedPerWeek: adaptiveProfile.weeklyPlanned)
        foodDaysCache = w.loggedFoodDays
    }

    private var adaptiveInputs: AdaptiveInputs {
        _ = adaptiveTick
        let now = Date()
        let call = adaptiveCall
        let events = BehaviourLog.all()
        let unused = Set(AdaptiveLearner.defaultQuick.filter {
            BehaviourLog.count(events, kind: "quickLog", id: $0, lastDays: 14, now: now) == 0
        })
        let learnedOrder: [String]? = LearnedRules.isActive("quickLogOrder")
            ? AdaptiveLearner.quickOrderByUse(events: events, now: now) : nil
        let p = adaptiveProfile
        var i = AdaptiveInputs(now: now, profile: p, call: call, hasWatchData: hasWatchData,
                               foodDaysLast7: foodDaysCache, checkedInToday: viewModel.hasCheckedInToday,
                               trainedToday: appState.todayState.trainedToday, daysSinceWorkout: viewModel.lastSessionDaysAgo)
        i.inviteDismissals = AdaptiveState.inviteDismissals
        i.inviteShownLast7Days = AdaptiveState.inviteShownLast7Days
        i.lessonShownToday = AdaptiveState.lessonShownToday()
        i.quickOrder = learnedOrder
        let rc = RemoteConfig.current
        i.disabledSlots = Set(rc.disabledSlots ?? [])
        i.tip = RemoteTips.pick(rc.tips ?? [], profile: p, now: now, dismissed: RemoteConfig.dismissedTips)
        // A new learner has no history: do not hide tiles in the first 14 days.
        i.quickUnused14 = (p.isLearning(now: now) || events.isEmpty) ? [] : unused
        if let persona = Persona(rawValue: AdaptiveStore.personaName) { i = persona.inputs(now: now, real: i) }
        return i
    }

    private var adaptiveSlots: [SlotItem] { AdaptiveComposer.compose(adaptiveInputs) }

    @ViewBuilder
    private func slotView(_ item: SlotItem) -> some View {
        switch item.slot {
        case .checkInPrompt:
            VStack(spacing: 6) { checkInCard; AdaptiveWhyLine(text: item.why) }
        case .call:
            VStack(spacing: 8) {
                if adaptiveProfile.isLearning(now: .now) {
                    HStack(spacing: 6) {
                        Image(systemName: "brain.head.profile").font(.pulse(size: 12))
                        Text(verbatim: Tr.t("Paya is learning")).font(.pulse(size: 12, weight: .semibold))
                    }
                    .foregroundColor(Pulse.ai)
                    .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 4)
                }
                TodayVerdictCard()
                if DailyConsultant.shared.isOn && brief.status.showsHero {
                    MorningBriefHeroCard { showMorningBrief = true }
                }
                Text(verbatim: rt(AdaptiveCopy.call(adaptiveCall, level: adaptiveProfile.level)))
                    .font(.pulse(size: 13)).foregroundColor(Pulse.textSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 4)
                if let fresh = LearnedRules.freshChange(now: .now) {
                    Button { showKnowsYou = true } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "sparkles")
                            Text(verbatim: Tr.t(fresh.change)).lineLimit(2)
                            Spacer(minLength: 0)
                            Text(verbatim: Tr.t("Why?")).underline()
                        }
                        .font(.pulse(size: 13, weight: .semibold)).foregroundColor(Pulse.warning)
                        .frame(minHeight: 44)
                    }.buttonStyle(.plain)
                }
                AdaptiveWhyLine(text: item.why)
            }
        case .workoutButton:
            primaryAction
        case .remainingToday:
            adaptiveRemaining
        case .statusRows(let kinds):
            if kinds == [.firstWeeks] {
                AdaptiveFirstWeeksCard(startedAt: adaptiveProfile.createdAt)
            } else {
                VStack(spacing: 6) { adaptiveStatusRows(kinds); AdaptiveWhyLine(text: item.why) }
            }
        case .tip(let t):
            AdaptiveTipCard(tip: t) { adaptiveTick += 1 }
        case .teaching:
            AdaptiveLessonCard { AdaptiveState.markLessonDone(); adaptiveTick += 1 }
        case .quickLog(let shown, let more):
            HomeQuickLog(
                kinds: shown, more: more,
                onFood: { showFoodQuickPicker = true },
                onWater: {
                    _ = WaterStore.addWater(250, context: modelContext)
                    Haptics.light()
                    appState.dataRefreshTrigger = UUID()
                },
                onWeight: { showWeightEntry = true },
                onFeel: { showCheckIn = true }
            )
        case .weeklyCheckIn:
            AdaptiveWeeklyCheckInCard(goal: adaptiveProfile.goal)
        case .dataInvite(let kind):
            AdaptiveDataInviteCard(kind: kind) {
                UserDefaults.standard.removeObject(forKey: "healthPrimerAccepted")
                showHealthPrimer = true
                AdaptiveState.markInviteShown(); adaptiveTick += 1
            } onDismiss: {
                AdaptiveState.dismissInvite(); AdaptiveState.markInviteShown(); adaptiveTick += 1
            }
            .onAppear { AdaptiveState.markInviteShown() }
        case .weekStrip:
            VStack(spacing: 8) {
                AdaptiveLevelUpCard(profile: adaptiveProfile) { adaptiveTick += 1 }
                HomeWeekCard(days: weekDayStatuses, done: weekDoneCount, planned: weekPlannedCount,
                             weeklyStreak: weeklyStreak, lastWorkout: lastWorkoutText, onOpen: { showWeekSheet = true })
                AdaptiveWeekNote(profile: adaptiveProfile, doneThisWeek: weekDoneCount)
            }
        case .weekFirst:
            Button { showWeekSheet = true } label: {
                HStack {
                    Image(systemName: "calendar").foregroundColor(Pulse.ai)
                    Text(verbatim: Tr.t("Your week")).font(.pulse(size: 16, weight: .semibold)).foregroundColor(Pulse.textPrimary)
                    Spacer()
                    Image(systemName: "chevron.right").foregroundColor(Pulse.textTertiary)
                }
                .frame(minHeight: 56).padding(.horizontal, 16).pulseSurface(padding: 0)
            }.buttonStyle(.plain)
        case .windDown:
            let tomorrow = Calendar.current.date(byAdding: .day, value: 1, to: .now) ?? .now
            AdaptiveWindDownCard(tomorrowTrains: adaptiveProfile.days.contains(Calendar.current.component(.weekday, from: tomorrow)))
        }
    }

    private var adaptiveRemaining: some View {
        let protein = viewModel.todaysNutrition?.totalProtein ?? 0
        let target = viewModel.todaysNutrition?.proteinTarget ?? appState.profile.proteinTargetG
        let left = max(0, Int(Double(target) - protein))
        return VStack(spacing: 0) {
            PStatusRow(icon: "fork.knife", tint: Pulse.nutrition,
                       title: left > 0 ? Tr.f("%lld g protein left today", left) : Tr.t("Protein goal reached"),
                       sub: Tr.t("Tap to log a meal"), action: { showFoodQuickPicker = true })
        }
        .padding(.horizontal, 16).padding(.vertical, 4)
        .pulseSurface(padding: 0)
    }

    private func adaptiveStatusRows(_ kinds: [StatusKind]) -> some View {
        // Sleep / protein / steps keep their existing wording; calories and weight are added.
        let all = homeStatusRowsParts()
        return VStack(spacing: 0) {
            ForEach(Array(kinds.enumerated()), id: \.offset) { idx, k in
                if idx > 0 { Divider().overlay(Color.white.opacity(0.06)) }
                switch k {
                case .sleep: all.sleep
                case .protein: all.protein
                case .steps: all.steps
                case .calories: all.calories
                case .weight: all.weight
                case .firstWeeks: EmptyView()
                }
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 4)
        .pulseSurface(padding: 0)
    }

    private struct StatusParts { let sleep: PStatusRow; let protein: PStatusRow; let steps: PStatusRow; let calories: PStatusRow; let weight: PStatusRow }

    private func homeStatusRowsParts() -> StatusParts {
        let protein = viewModel.todaysNutrition?.totalProtein ?? 0
        let proteinTarget = Double(viewModel.todaysNutrition?.proteinTarget ?? appState.profile.proteinTargetG)
        let calories = viewModel.todaysNutrition?.totalCalories ?? 0
        let calorieTarget = viewModel.todaysNutrition?.calorieTarget
            ?? (appState.isTrainingDay ? appState.profile.trainingDayCalories : appState.profile.restDayCalories)
        let left: Int? = calorieTarget > 0 ? Int(Double(calorieTarget) - calories) : nil
        let h = viewModel.appleHealthSleep ?? 0
        let past = BiometricStore.shared.history.filter { !Calendar.current.isDateInToday($0.date) }.sorted { $0.date > $1.date }.prefix(14)
        let sl = past.compactMap { $0.sleepHours }.filter { $0 > 0 }
        let usualSleep: Double? = sl.count >= 4 ? sl.reduce(0, +) / Double(sl.count) : nil
        var sleepSub = Tr.t("Last night")
        if h > 0, let n = usualSleep {
            let d = h - n
            sleepSub = abs(d) < 0.25 ? Tr.t("Same as your week average")
                : (d > 0 ? Tr.f("%@ more than your week average", DurationText.hm(d)) : Tr.f("%@ less than your week average", DurationText.hm(-d)))
        }
        let st = past.compactMap { $0.steps }.filter { $0 > 0 }
        let usualSteps: Int? = st.count >= 4 ? st.reduce(0, +) / st.count : nil
        let lastWeight = BiometricStore.shared.history.sorted { $0.date > $1.date }.compactMap { $0.weight }.first(where: { $0 > 0 })
        return StatusParts(
            sleep: PStatusRow(icon: "moon.stars.fill", tint: Pulse.recovery,
                              title: h > 0 ? Tr.f("%@ sleep", DurationText.hm(h)) : Tr.t("No sleep data yet"),
                              sub: h > 0 ? sleepSub : Tr.t("Wear your watch tonight"),
                              chip: h >= 7 ? Tr.t("Good") : nil, action: { selectedTab = 3 }),
            protein: PStatusRow(icon: "fork.knife", tint: Pulse.nutrition,
                                title: Tr.f("%lld / %lld g protein", Int(protein), Int(proteinTarget)),
                                sub: Tr.t("Tap to log a meal"),
                                chip: proteinTarget > 0 && protein >= proteinTarget ? Tr.t("Goal reached") : nil, action: { selectedTab = 2 }),
            steps: PStatusRow(icon: "figure.walk", tint: Pulse.positive,
                              title: viewModel.appleHealthSteps.map { Tr.f("%lld steps", $0) } ?? Tr.t("No step data yet"),
                              sub: usualSteps.map { Tr.f("Your usual day: %@", "\($0)") } ?? Tr.t("From Apple Health"),
                              action: { selectedTab = 3 }),
            calories: PStatusRow(icon: "flame.fill", tint: Pulse.nutrition,
                                 title: left.map { $0 >= 0 ? Tr.f("%lld kcal left", $0) : Tr.t("Calorie goal reached") } ?? Tr.t("Tap to log a meal"),
                                 sub: Tr.f("Target %lld kcal", Int(calorieTarget)), action: { selectedTab = 2 }),
            weight: PStatusRow(icon: "scalemass.fill", tint: Pulse.recovery,
                               title: lastWeight.map { Tr.f("%@ kg", String(format: "%.1f", $0)) } ?? Tr.t("No weight yet"),
                               sub: Tr.t("Tap to log your weight"), action: { showWeightEntry = true })
        )
    }

    // MARK: - Vitals grid (tinted tiles, 2 columns)

    private var homeStatusRows: some View {
        let protein = viewModel.todaysNutrition?.totalProtein ?? 0
        let proteinTarget = viewModel.todaysNutrition?.proteinTarget ?? appState.profile.proteinTargetG
        let calories = viewModel.todaysNutrition?.totalCalories ?? 0
        let calorieTarget = viewModel.todaysNutrition?.calorieTarget
            ?? (appState.isTrainingDay ? appState.profile.trainingDayCalories : appState.profile.restDayCalories)
        // "Usual" = average of the last 14 days, excluding today (needs 4+ days).
        let past = BiometricStore.shared.history
            .filter { !Calendar.current.isDateInToday($0.date) }
            .sorted { $0.date > $1.date }
            .prefix(14)
        let sleeps = past.compactMap { $0.sleepHours }.filter { $0 > 0 }
        let stepsList = past.compactMap { $0.steps }.filter { $0 > 0 }
        let sleepUsual: Double? = sleeps.count >= 4 ? sleeps.reduce(0, +) / Double(sleeps.count) : nil
        let stepsUsual: Int? = stepsList.count >= 4 ? stepsList.reduce(0, +) / stepsList.count : nil
        return HomeStatusRows(
            sleepHours: viewModel.appleHealthSleep,
            sleepNormalHours: sleepUsual,
            protein: protein,
            proteinTarget: Double(proteinTarget),
            caloriesLeft: calorieTarget > 0 ? Int(Double(calorieTarget) - calories) : nil,
            steps: viewModel.appleHealthSteps,
            stepsNormal: stepsUsual,
            onSleep: { selectedTab = 3 },
            onFood: { selectedTab = 2 },
            onSteps: { selectedTab = 3 }
        )
    }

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

    // MARK: - Flare Alert

    private func flareAlert(_ assessment: FlareRiskAssessment, forecast: FlareForecastEngine.Forecast?) -> some View {
        // Today's level can legitimately be .low while the forecast is
        // worsening — the card's headline and color should track whichever
        // is more urgent, not just today's snapshot, or the leading-
        // indicator case would show as a bland "low risk" card.
        let isForecastLed = assessment.level == .low && forecast?.trajectory == .worsening
        let color = assessment.level == .high ? Pulse.hydration
            : (assessment.level == .low && isForecastLed) ? Pulse.warning
            : Pulse.warning

        return Button { showFlareRiskDetail = true } label: {
            HStack(spacing: 12) {
                Image(systemName: isForecastLed ? "chart.line.uptrend.xyaxis" : "exclamationmark.triangle.fill")
                    .font(.pulse(size: 20))
                    .foregroundColor(color)

                VStack(alignment: .leading, spacing: 2) {
                    Text((isForecastLed ? Tr.t("A flare may be more likely soon") : Tr.t("A flare may be more likely today"))
                         + (assessment.confidence == .learning ? " · " + Tr.t("early estimate") : ""))
                        .font(.pulse(size: 15, weight: .bold))
                        .foregroundColor(Pulse.textPrimary)
                    Text(isForecastLed
                         ? (forecast?.summary ?? "")
                         : (assessment.recommendation.components(separatedBy: ".").first ?? ""))
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.textSecondary)
                        .lineLimit(2)
                }

                Spacer()

                Image(systemName: "chevron.right")
                    .font(.pulse(size: 13, weight: .bold))
                    .foregroundColor(Pulse.textTertiary)
            }
            .pulseSurfaceGlow(
                color: color,
                padding: 16
            )
        }
        .buttonStyle(PulsePress())
    }

    // MARK: - Week data (filled by loadData)

    @State private var weekDayStatuses: [WeekDayStatus] = []

    // MARK: - Helpers

    private var lastSessionLabel: String {
        guard let days = viewModel.lastSessionDaysAgo else { return "—" }
        if days == 0 { return Tr.t("Today") }
        if days == 1 { return Tr.t("Yesterday") }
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
        // Only recent alerts light the dot; anything older than 3 days is stale.
        let cutoff = Calendar.current.date(byAdding: .day, value: -3, to: .now) ?? .now
        return notificationRecords.filter { $0.profileId == profileId && $0.readAt == nil && $0.createdAt >= cutoff }.count
    }

    // MARK: - Health Summary Entry
    //
    // One consolidated card: the most urgent warning, plus up to two nudges.
    // (The old "Complete your Health Journey" banner is gone from Home.)
    @ViewBuilder
    private var healthSummaryEntry: some View {
        if let profile = ProfileStore.current(context: modelContext), profile.healthJourneyCompleted {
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
                        HStack(spacing: 10) {
                            Image(systemName: "heart.text.clipboard")
                                .font(.pulse(size: 16, weight: .semibold))
                                .foregroundColor(accentColor)
                                .frame(width: 36, height: 36)
                                .background(accentColor.opacity(0.12))
                                .clipShape(RoundedRectangle(cornerRadius: 8))

                            VStack(alignment: .leading, spacing: 2) {
                                Text("Health")
                                    .font(.pulse(size: 15, weight: .bold))
                                    .foregroundColor(Pulse.textPrimary)
                                Text(topWarning.map { $0.title } ?? Tr.f("%lld personalized rules active", report.totalCount))
                                    .font(.pulse(.caption))
                                    .foregroundColor(Pulse.textSecondary)
                                    .lineLimit(2)
                            }

                            Spacer()

                            Image(systemName: "chevron.right")
                                .font(.pulse(size: 13, weight: .bold))
                                .foregroundColor(Pulse.textTertiary)
                        }
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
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
                                            .font(.pulse(.caption))
                                            .foregroundColor(Pulse.aiText)
                                        Spacer()
                                    }
                                    .frame(minHeight: 44)
                                    .contentShape(Rectangle())
                                }
                            }
                        }
                    }
                }
                .pulseCard(tint: accentColor, radius: 24, padding: 14)
            }
        }
    }

    private func nudgeCard(_ nudge: HealthNudgeEngine.Nudge) -> some View {
        let accentColor = nudgeColor(nudge.priority)

        return HStack(alignment: .top, spacing: 12) {
            Image(systemName: nudge.icon)
                .font(.pulse(size: 15, weight: .semibold))
                .foregroundColor(accentColor)
                .frame(width: 32, height: 32)
                .background(accentColor.opacity(0.12))
                .clipShape(RoundedRectangle(cornerRadius: 8))

            VStack(alignment: .leading, spacing: 4) {
                Text(nudge.title)
                    .font(.pulse(size: 15, weight: .bold))
                    .foregroundColor(Pulse.textPrimary)

                Text(nudge.detail)
                    .font(.pulse(.caption))
                    .foregroundColor(Pulse.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)

                if let actionLabel = nudge.actionLabel {
                    Button {
                        handleNudgeAction(nudge.action)
                    } label: {
                        Text(actionLabel)
                            .font(.pulse(size: 13, weight: .bold))
                            .foregroundColor(accentColor)
                            .frame(minHeight: 44, alignment: .leading)
                            .contentShape(Rectangle())
                    }
                }
            }

            Spacer(minLength: 0)
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Pulse.surfaceFallback)
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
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
        appState.publishToday(restDay: todayTrainingDay == nil && !appState.isTrainingDay)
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
                // Sleep score + Effort score use the same maths as the Home hero
                // (TodayRingsHero.load in PulseKit.swift).
                var watchSleepScore: Int? = nil
                let bio = BiometricStore.shared.today
                let sleepTotal = bio?.sleepHours ?? 0
                if sleepTotal > 0 {
                    var sc = Int((100 * min(1, sleepTotal / 8)).rounded())
                    if let deep = bio?.sleepDeep, let rem = bio?.sleepREM {
                        sc = Int((60 * min(1, sleepTotal / 8) + 20 * min(1, (deep / sleepTotal) / 0.15) + 20 * min(1, (rem / sleepTotal) / 0.22)).rounded())
                    }
                    watchSleepScore = sc
                }
                let effortSince = Calendar.current.date(byAdding: .day, value: -1, to: Date()) ?? Date()
                let effortSessions = (try? modelContext.fetch(FetchDescriptor<TrainingSession>(
                    predicate: #Predicate { $0.date >= effortSince }))) ?? []
                let watchEffort = StrainEngine.today(sessions: effortSessions, readiness: readiness.score).score
                WatchSessionManager.shared.pushReadiness(
                    score: readiness.score,
                    band: readiness.band.rawValue,
                    recommendation: readiness.recommendation,
                    sleepScore: watchSleepScore,
                    effortScore: watchEffort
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
                    title: Tr.t("Training day"),
                    body: Tr.t("Your planned session is ready when you are."),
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
            let widgetExtras = WidgetSnapshotWriter.trainingExtras(
                context: modelContext,
                todayCode: todayDay?.code,
                completedSessionDates: viewModel.allCompletedSessions.map(\.date)
            )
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
                nextExercises: exerciseNames,
                exerciseCount: widgetExtras.exerciseCount,
                weekWorkoutsDone: widgetExtras.weekDone,
                weekWorkoutsPlanned: widgetExtras.weekPlanned
            )

            // Week day statuses (Mon–Sun) + weekly streak
            let streakCalendar = Calendar.current
            let completed = viewModel.allCompletedSessions
            let weekCalendar = Calendar(identifier: .iso8601)
            let todayWeekday = weekCalendar.component(.weekday, from: Date())
            let mondayOffset = (todayWeekday + 5) % 7
            guard let monday = weekCalendar.date(byAdding: .day, value: -mondayOffset, to: streakCalendar.startOfDay(for: Date())) else { return }
            let dayLabels = Tr.t("M,T,W,T,F,S,S").components(separatedBy: ",")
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

            // Weekly streak: consecutive weeks that hit the planned number of
            // workout days. Rest days never break it. The current week counts
            // once its goal is hit, and never breaks the streak before then.
            let planned = max(1, viewModel.thisWeekPossibleSessions)
            func workoutDays(from start: Date) -> Int {
                var n = 0
                for i in 0..<7 {
                    guard let d = streakCalendar.date(byAdding: .day, value: i, to: start) else { continue }
                    if completed.contains(where: { streakCalendar.isDate($0.date, inSameDayAs: d) }) { n += 1 }
                }
                return n
            }
            var weeks = workoutDays(from: monday) >= planned ? 1 : 0
            for back in 1...26 {
                guard let start = streakCalendar.date(byAdding: .day, value: -7 * back, to: monday) else { break }
                if workoutDays(from: start) >= planned { weeks += 1 } else { break }
            }
            weeklyStreak = weeks
        }
    }
}