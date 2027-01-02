import SwiftUI
import SwiftData

// MARK: - Pulse Dashboard (Home)
//
// Order (brief 3.1): greeting + Ask, today's call (the only verdict), three status rows,
// quick log, this week + streak. Nothing else. The adaptive composer orders the slots.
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
    @State private var ringKind: HomeRingKind?
    @State private var showMeHub = false
    @State private var showNotifications = false
    @State private var showCheckIn = false
    @State private var showFlareRiskDetail = false
    @State private var showReadinessDetail = false
    @State private var showAdHocPicker = false
    @State private var todaysPicture: DayOverview? = nil
    @Query private var notificationRecords: [NotificationRecord]
    @Binding var selectedTab: Int
    @State private var lastLoadTime: Date = .distantPast
    /// QA Dec 31: the profile Home last loaded for; a different one skips the 15 s / 5 min throttles.
    @State private var loadedProfileKey: String? = nil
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
    @State private var memo = HomeMemo()
    @State private var showSetup = false
    @State private var showKnowsYou = false
    @State private var brief = MorningBrief.shared
    @State private var weeklyStreak: Int = 0
    @State private var streakFrozen = false   // backlog U4 A: a short week was saved this month
    @State var showEndOfDay = false
    @State var showMoreToday = false   // S9
    @State var homeStress: AllostasisEngine.AllostasisReport? = nil
    @State private var waterTodayMl = 0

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
    @State private var showCheckup = false

    private var flareNeeded: Bool {
        TodayState.isFlare(assessment: viewModel.flareAssessment,
                           forecast: viewModel.flareForecast,
                           enabled: appState.flareEngineEnabled && AdaptiveStore.flareAllowed(isFlareDay: appState.isFlareDay))
    }

    private var checkInDue: Bool {
        appState.morningCheckInEnabled && !viewModel.hasCheckedInToday
            && Calendar.current.component(.hour, from: .now) < 12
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

    // MARK: - Coach text (always names one of the user's numbers, or is hidden)


    private var weekDoneCount: Int { viewModel.thisWeekSessions }
    private var weekPlannedCount: Int { max(1, viewModel.thisWeekPossibleSessions) }

    /// QA Dec 31: "Workout 0/1" for someone with no plan was a made-up goal. No plan: the workouts done
    /// this week alone, or "—" when there are none; with a plan, "done/planned" as before.
    private var weekWorkoutText: String {
        guard viewModel.hasTrainingPlan else { return weekDoneCount > 0 ? "\(weekDoneCount)" : "—" }
        return "\(weekDoneCount)/\(weekPlannedCount)"
    }

    private var weekWorkoutProgress: Double {
        viewModel.hasTrainingPlan ? Double(weekDoneCount) / Double(max(1, weekPlannedCount)) : 0
    }

    private var lastWorkoutText: String? {
        guard viewModel.lastSessionDaysAgo != nil else { return nil }
        return lastSessionLabel
    }

    // Dec 25: body split in three parts (home stack, sheets, lifecycle) so the compiler
    // type-checks smaller expressions (it took 0.94 s as one).
    var body: some View {
        NavigationStack {
            homeSheets(homeStack)
        }
        .onAppear {
            loadData()
            withAnimation(.easeOut(duration: 0.8).delay(0.1)) {
                hasAppeared = true
            }
        }
        // The water total was read from the database on every redraw of Home; now once per change.
        .task { waterTodayMl = WaterStore.todayTotal(context: modelContext) }
        .onChange(of: appState.dataRefreshTrigger) { _, _ in
            waterTodayMl = WaterStore.todayTotal(context: modelContext)
            loadData(); refreshAdaptiveCache()
        }
        .onReceive(NotificationCenter.default.publisher(for: .adaptiveChanged)) { _ in adaptiveTick += 1; loadData() }
        // Jan 2 2027: new Apple Health samples (e.g. a Fitbit sync raised last night's sleep) rebuild Home at once.
        .onReceive(NotificationCenter.default.publisher(for: .healthDataChanged)) { _ in loadData(force: true) }
        .fullScreenCover(isPresented: $showSetup) {
            AdaptiveSetupView {
                showSetup = false; adaptiveTick += 1
                // QA Dec 31: the Apple Health explainer comes only after the first-launch setup has closed.
                Task {
                    try? await Task.sleep(nanoseconds: 900_000_000)
                    offerHealthPrimerIfDue(checkSetup: false)
                }
            }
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
            try? await Task.sleep(nanoseconds: 1_200_000_000)
            offerHealthPrimerIfDue(checkSetup: true)
        }
        // QA Dec 31 (App Review 5.1.1): one button that leads to Apple's own Health prompt, where the person
        // can still say no. The old "Not now" before Apple's prompt is gone (owner: decide by best practice).
        .alert("Connect Apple Health?", isPresented: $showHealthPrimer) {
            Button("Continue") {
                // QA Dec 31: stamped here, when the alert really appeared and was answered.
                UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: "healthPrimerLastOffered")
                UserDefaults.standard.set(true, forKey: "healthPrimerAccepted")
                loadData()
            }
        } message: {
            Text("Paya reads your sleep, heart rate, heart rate variability, steps, weight and workouts to personalize training, recovery and nutrition. It writes back only your weight and completed workouts. Your data stays on your device and is never sold.")
        }
    }

    /// QA Dec 31: shows the Apple Health explainer when it is due: not yet accepted, not offered today, and
    /// never together with the first-launch setup screen (that one is shown first; its close calls this again).
    private func offerHealthPrimerIfDue(checkSetup: Bool) {
        guard !UserDefaults.standard.bool(forKey: "healthPrimerAccepted") else { return }
        guard !showSetup, !(checkSetup && AdaptiveStore.needsSetup) else { return }
        let today = Calendar.current.startOfDay(for: .now).timeIntervalSince1970
        guard UserDefaults.standard.double(forKey: "healthPrimerLastOffered") < today else { return }
        showHealthPrimer = true
    }

    private var homeStack: some View {
        ZStack {
            // ━━━ Atmospheric Background ━━━
            atmosphericBackground

            ScrollView(showsIndicators: false) {
                LazyVStack(spacing: 0) {   // Dec 30: gaps come from .homeSlot(), so hidden cards leave no hole

                    VStack(spacing: 0) {
                        // 1. Greeting (Dec 30: the dose card sits in the same block, so a hidden one adds no gap)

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

                        // Backlog T5 · Home A (Emin, 24 Dec): a dose due now sits on top; hidden otherwise.
                        HomeDoseDueCard()
                    }
                    .homeSlot()

                    // ━━━ H3 · Tək bədən (Emin picked 22 Dec), top to bottom as the prototype ━━━
                    if adaptiveProfile.isLearning(now: .now) { learningPill.homeSlot() }
                    // 4-week Check-up made in the background: a small pill, at most once a day.
                    CheckupReadyPill { showCheckup = true }.homeSlot()
                    // Hero card: Hazırlıq · seriya · Mərhələ, switch, body, legend, signal, five rings.
                    // Dec 30 (Emin, Home B): body left, today's numbers right (sleep added), one "+ Əlavə et".
                    VStack(spacing: 0) {
                        HomeBodyHero(top: AnyView(heroChips), side: AnyView(homeStatColumn), addActions: homeAddActions)
                        IllnessWatchCard()
                    }
                    .homeSlot()
                    // Same Hazırlıq number as the hero (it printed the raw engine score: "Hazırlıq 80" next to the hero's 40).
                    // Dec 30: the walk / start button belongs to the load card above it (12 pt), not a floating item.
                    // Dec 30 (Emin, Hədəf kartı B · "Bir sətir, kiçik halqa"): on a rest call the walk is a small pill
                    // at the end of the load row and "Train anyway" is the link under it; other days keep the big button.
                    VStack(spacing: HomeSpace.attached) {
                        ReadinessLoadRing(readiness: hasReadiness && appState.hasFreshToday ? appState.todayState.score : nil,
                                          accessory: isRestCall ? AnyView(walkPill) : nil)   // Noop D8
                        primaryAction
                    }
                    .homeSlot()
                    // Backlog wave 4 · 4A: the week strip with day status + Start (keeps everything HomeWeekCard showed).
                    WeekPlanStripCard(lastWorkout: lastWorkoutText, onOpen: { showWeekSheet = true }, onStart: { selectedTab = 1 }).homeSlot()
                    WeekReviewCard(readiness: hasReadiness && appState.hasFreshToday ? appState.todayState.score : nil).homeSlot()   // Noop D16 · G3 B (same number as the load ring)
                    AdaptiveLevelUpCard(profile: adaptiveProfile) { adaptiveTick += 1 }.homeSlot()
                    FriendStatusStrip().homeSlot()   // backlog wave 4 · 1A: who trains today (shows only with a crew)
                    // Backlog GG 11A (Dec 26): carousel; first card is the Gym Duo card (3A duel / 3B board), unchanged,
                    // then one card per group challenge, then "+ New challenge".
                    // Dec 30: Gym Duo back as its own card (it disappeared inside the carousel), then group challenges.
                    CrewHomeCard().homeSlot()
                    ChallengeCarousel().homeSlot()
                    WeeklyDuelCard().homeSlot()      // backlog wave 4 · 2A: weekly duel, % of own goal (shows only with a crew)
                    homeTiles.homeSlot()
                    // Dec 30 (Emin, "Plus düymələri: Bir düymə"): the Log row (Yemək · Çəki · Su · Hiss) is inside "+ Əlavə et" on the body card.
                    homeList.homeSlot()

                    // Brought back on Emin's "Do all" (24 Dec): the daily "why" pattern card and the
                    // Share cards row, as they were on Home before 20 Dec. Nothing else moved.
                    DailyWhyCard().homeSlot()
                    ShareCardsRow().homeSlot()
                    HomeReturnedCards().homeSlot()   // Dec 24 "everything": hidden cards back (repeats in a fold-out)

                    // Cards the adaptive composer still adds on some days (tips, lessons, invites,
                    // weekly check-in, first weeks). Everything else above is fixed, as in the prototype.
                    ForEach(Array(adaptiveSlots.enumerated()), id: \.offset) { _, item in
                        if Self.keepsOwnCard(item.slot) { slotView(item).homeSlot() }
                    }

                    // One gentle check-in prompt (before noon, once a day). Everything that used to hide
                    // under "More for today" now lives on its own tab (brief section 5).
                    if checkInDue { checkInCard.homeSlot() }

                    Spacer().frame(height: 16)   // Dec 30: the inset and margins below already clear the tab bar
                }
                .padding(.horizontal, HomeSpace.edge)
            }
.safeAreaInset(edge: .bottom, spacing: 0) { Color.clear.frame(height: 28) }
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
    }

    private func homeSheets<Content: View>(_ content: Content) -> some View {
        content
        .sheet(isPresented: $showSettings) { SettingsView() }
        .sheet(isPresented: $showProfileSwitcher) { ProfileSwitcherView() }
        .sheet(isPresented: $showMeHub) { MeHubView() }
    .sheet(item: $ringKind) { kind in ringSheet(kind) }
        .sheet(isPresented: $showNotifications) {
            if let profileId = appState.currentProfileId {
                NotificationCenterView(profileId: profileId) { record in
                    routeNotification(category: record.category, destination: record.destination)
                }
            } else {
                // QA Dec 31: no current profile → a short line and Close, never a blank sheet.
                HomeEmptyCover { showNotifications = false }
            }
        }
        .sheet(isPresented: $showCheckIn) {
            DailyCheckInView(onDone: { loadData(force: true) })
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
        .sheet(isPresented: $showTrainingCalendar) {
            // backlog wave 3 · 7A (Emin hasn't decided yet): flip HomeCalendarChoice.iconCalendar to go back.
            if HomeCalendarChoice.iconCalendar { MonthIconCalendarView() } else { TrainingCalendarSheet() }
        }
        .sheet(isPresented: $showWeekSheet) { WeekSheet(onClose: { showWeekSheet = false }) }
        .sheet(isPresented: $showCheckup) { ProgramCheckupView() }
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
            } else {
                // QA Dec 31: a full-screen cover with nothing in it had no way out. Now a line and Close.
                HomeEmptyCover { showHealthJourney = false }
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
            // Soft glow as a gradient: a live blur filter on a full-screen layer is costly while scrolling.
            Circle()
                .fill(RadialGradient(colors: [Pulse.hydration.opacity(0.04), Pulse.hydration.opacity(0)], center: .center, startRadius: 0, endRadius: 200))
                .frame(width: 400, height: 400)
                .offset(x: 150, y: 300)
        }
    }

    // MARK: - Five rings (brief H3)

    private var homeRings: some View {
        let protein = viewModel.todaysNutrition?.totalProtein ?? 0
        let proteinTarget = Double(max(1, viewModel.todaysNutrition?.proteinTarget ?? appState.profile.proteinTargetG))
        let water = Double(waterTodayMl)
        let steps = Double(viewModel.appleHealthSteps ?? 0)
        let rec = Double(appState.todayState.score)
        let recHasData = appState.todayState.hasReadinessData   // QA Dec 31: no input → "—", not a made-up 72/75
        return HomeRingsRow(rings: [
            .init(id: "train", icon: "dumbbell.fill", title: Tr.t("Workout"),
                  value: weekWorkoutText, progress: weekWorkoutProgress,   // QA Dec 31
                  tint: Pulse.energy, action: { ringKind = HomeRingKind(id: "train") }),
            .init(id: "rec", icon: "heart.fill", title: Tr.t("Recovery"),
                  value: recHasData ? "\(Int(rec))" : "—", progress: recHasData ? rec / 100 : 0,
                  tint: Pulse.recovery, action: { ringKind = HomeRingKind(id: "rec") }),
            .init(id: "protein", icon: "fork.knife", title: Tr.t("Protein"),
                  value: "\(Int(protein))", progress: protein / proteinTarget,
                  tint: Pulse.nutrition, action: { ringKind = HomeRingKind(id: "protein") }),
            .init(id: "water", icon: "drop.fill", title: Tr.t("Water"),
                  value: num1(water / 1000), progress: water / waterGoalMl,   // QA Dec 31: the user's goal, not 2.5 L
                  tint: Pulse.hydration,
                  // Owner (22 Dec): one tap adds 250 ml again; the water details stay on long press.
                  action: {
                      waterTodayMl = WaterStore.addWater(250, context: modelContext)
                      appState.dataRefreshTrigger = UUID()
                  },
                  longPress: { ringKind = HomeRingKind(id: "water") }),
            .init(id: "steps", icon: "figure.walk", title: Tr.t("Steps"),
                  value: steps > 0 ? "\(Int(steps))" : "—", progress: steps / 10000,
                  tint: Pulse.positive, action: { ringKind = HomeRingKind(id: "steps") })
        ])
    }

    /// QA Dec 31: the user's daily water goal in ml (never 0, so progress never divides by zero).
    private var waterGoalMl: Double { Double(max(250, WaterStore.dailyTargetMl)) }

    /// Home B column: Hazırlıq, Yuxu, Məşq, Zülal, Su, Addım. Same taps as the rings; sleep opens Sağlamlıq.
    private var homeStatColumn: some View {
        let protein = viewModel.todaysNutrition?.totalProtein ?? 0
        let proteinTarget = Double(max(1, viewModel.todaysNutrition?.proteinTarget ?? appState.profile.proteinTargetG))
        let water = Double(waterTodayMl)
        let steps = Double(viewModel.appleHealthSteps ?? 0)
        let score = appState.todayState.score
        let ready = appState.hasFreshToday
        // QA Dec 31: a finished verdict with no real input (no check-in, Health or training) shows "—" and a hint.
        let noData = ready && !appState.todayState.hasReadinessData
        let readyTint = ready && !noData ? Pulse.scoreTint(.recovery, Double(score)) : Pulse.textTertiary
        let sleep = SleepSource.lastNight(fallback: viewModel.appleHealthSleep)
        return HomeStatColumn(stats: [
            .init(id: "rec", icon: "heart.fill", title: NCopy.t("Readiness", "Hazırlıq"),
                  value: noData ? "—" : (ready ? "\(score)" : "…"),
                  sub: noData ? TodayState.noDataLine : (ready ? appState.todayState.scoreWord : nil), subBelow: true,
                  progress: ready && !noData ? Double(score) / 100 : 0, tint: readyTint, learning: true,
                  action: { showReadinessDetail = true }),
            .init(id: "sleep", icon: "moon.stars.fill", title: NCopy.t("Sleep", "Yuxu"),
                  // "8:45 saat" fits the tile ("8 saat 45 dəq" was cut).
                  value: sleep.map { h in let m = Int((h * 60).rounded()); return String(format: "%d:%02d", m / 60, m % 60) } ?? "—",
                  sub: sleep == nil ? nil : NCopy.t("h", "saat"), progress: (sleep ?? 0) / 8,
                  tint: Color(hex: "6366F1"), action: { selectedTab = 3 }),
            .init(id: "train", icon: "dumbbell.fill", title: Tr.t("Workout"),
                  value: weekWorkoutText, sub: Tr.t("this week"), subBelow: true,   // QA Dec 31
                  progress: weekWorkoutProgress,
                  tint: Pulse.energy, action: { ringKind = HomeRingKind(id: "train") }),
            .init(id: "protein", icon: "fork.knife", title: Tr.t("Protein"),
                  value: "\(Int(protein))", sub: "/ \(Int(proteinTarget)) " + NCopy.t("g", "q"),
                  progress: protein / proteinTarget, tint: Pulse.nutrition,
                  action: { ringKind = HomeRingKind(id: "protein") }),
            .init(id: "water", icon: "drop.fill", title: Tr.t("Water"),
                  // QA Dec 31: the user's goal (WaterStore.dailyTargetMl, same as Qida and Sağlamlıq), not 2.5 L.
                  value: num1(water / 1000), sub: "/ " + num1(waterGoalMl / 1000) + " L", progress: water / waterGoalMl, tint: Pulse.hydration,
                  // Owner (22 Dec): one tap adds 250 ml; details on long press.
                  action: {
                      waterTodayMl = WaterStore.addWater(250, context: modelContext)
                      appState.dataRefreshTrigger = UUID()
                  },
                  longPress: { ringKind = HomeRingKind(id: "water") }),
            .init(id: "steps", icon: "figure.walk", title: Tr.t("Steps"),
                  value: steps > 0 ? "\(Int(steps))" : "—", progress: steps / 10000,
                  tint: Pulse.positive, action: { ringKind = HomeRingKind(id: "steps") })
        ])
    }

    /// Everything the old Log row and the "+" chips did, behind one "+ Əlavə et".
    private var homeAddActions: [HomeAddAction] {
        [
            .init(id: "food", icon: "fork.knife", title: Tr.t("Meal tile")) { BehaviourLog.record("quickLog", "food"); showFoodQuickPicker = true },
            .init(id: "water", icon: "drop.fill", title: Tr.t("Add 250 ml")) {
                BehaviourLog.record("quickLog", "water")
                waterTodayMl = WaterStore.addWater(250, context: modelContext)
                Haptics.light()
                appState.dataRefreshTrigger = UUID()
            },
            .init(id: "weight", icon: "scalemass.fill", title: Tr.t("Weight")) { BehaviourLog.record("quickLog", "weight"); showWeightEntry = true },
            .init(id: "feel", icon: "face.smiling", title: Tr.t("Feeling")) { BehaviourLog.record("quickLog", "feel"); showCheckIn = true }
        ]
    }

    /// One detail sheet per ring (kart pəncərəsi A · Halqa): ring, number, one line, one hero action.
    @ViewBuilder
    private func ringSheet(_ kind: HomeRingKind) -> some View {
        let protein = viewModel.todaysNutrition?.totalProtein ?? 0
        let proteinTarget = Double(max(1, viewModel.todaysNutrition?.proteinTarget ?? appState.profile.proteinTargetG))
        let water = Double(waterTodayMl)
        let steps = Double(viewModel.appleHealthSteps ?? 0)
        let rec = Double(appState.todayState.score)
        let recHasData = appState.todayState.hasReadinessData   // QA Dec 31: no real input → "—" and the hint
        switch kind.id {
        case "train":
            RingDetailSheet(title: Tr.t("Workout"), icon: "dumbbell.fill", tint: Pulse.energy,
                            value: weekWorkoutText, unit: Tr.t("this week"),   // QA Dec 31
                            progress: weekWorkoutProgress,
                            line: Tr.t("Workouts done against your plan this week."),
                            actionTitle: Tr.t("Open Workout"), action: { selectedTab = 1 })
        case "rec":
            RingDetailSheet(title: Tr.t("Recovery"), icon: "heart.fill", tint: Pulse.recovery,
                            value: recHasData ? "\(Int(rec))" : "—", unit: recHasData ? appState.todayState.scoreWord : "",
                            progress: recHasData ? rec / 100 : 0,
                            line: recHasData ? Tr.t("Your readiness today, from recovery, sleep and training load.") : TodayState.noDataLine,
                            actionTitle: Tr.t("Why this number?"), action: { showReadinessDetail = true })
        case "protein":
            RingDetailSheet(title: Tr.t("Protein"), icon: "fork.knife", tint: Pulse.nutrition,
                            value: "\(Int(protein))", unit: Tr.f("of %lld g", Int(proteinTarget)), progress: protein / proteinTarget,
                            line: Tr.t("Protein helps muscles repair after training."),
                            actionTitle: Tr.t("Add food"), action: { showFoodQuickPicker = true })
        case "water":
            RingDetailSheet(title: Tr.t("Water"), icon: "drop.fill", tint: Pulse.hydration,
                            value: num1(water / 1000), unit: Tr.t("litres"), progress: water / waterGoalMl,
                            // QA Dec 31: names the user's own goal; the old sentence stays for the 2.5 L default.
                            line: WaterStore.dailyTargetMl == 2500
                                ? Tr.t("About 2.5 litres a day keeps energy steady.")
                                : Tr.f("About %@ litres a day keeps energy steady.", num1(waterGoalMl / 1000)),
                            actionTitle: Tr.t("Add 250 ml"), action: {
                                waterTodayMl = WaterStore.addWater(250, context: modelContext)
                                appState.dataRefreshTrigger = UUID()
                            })
        default:
            RingDetailSheet(title: Tr.t("Steps"), icon: "figure.walk", tint: Pulse.positive,
                            value: steps > 0 ? "\(Int(steps))" : "—", unit: Tr.t("steps"), progress: steps / 10000,
                            line: Tr.t("A daily goal of 10 000 steps keeps recovery easy."),
                            actionTitle: Tr.t("Open Health"), action: { selectedTab = 3 },
                            source: stepsSourceLine)
        }
    }

    // MARK: - Greeting Bar

    private var greetingBar: some View {
        HStack {
            // Tappable profile avatar — opens profile editor
            Button { showMeHub = true } label: {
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

                    if hasUnreadNotifications {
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

    /// Rest call with a session planned: the walk shows as a pill in the load row (Hədəf kartı B).
    private var isRestCall: Bool {
        !appState.isSessionActive && appState.todayState.call == .rest
            && (todayTrainingDay != nil || appState.isTrainingDay)
    }

    private var walkPill: some View {
        Button { Haptics.light(); selectedTab = 1 } label: {
            Label(NCopy.t("15 min", "15 dəq"), systemImage: "figure.walk")
                .font(.pulse(size: 15, weight: .bold)).lineLimit(1)
                .foregroundColor(Pulse.onFill)
                .padding(.horizontal, 14).frame(minHeight: 44)
                .background(Capsule().fill(Pulse.positive))
        }
        .buttonStyle(PulsePress())
        .accessibilityLabel(Tr.t("15 min walk"))
    }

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
            } else if appState.todayState.call == .rest && (day != nil || isTrainingToday) {
                // One call everywhere: under 50 the hero is a short walk (now the pill in the load row above);
                // the planned session stays one tap away.
                HomeLinkButton(title: day.map { Tr.f("Train anyway: %@", Tr.t($0.name)) } ?? Tr.t("Train anyway")) {
                    selectedTab = 1
                }
            } else if let day {
                HomePrimaryButton(title: Tr.f("Start %@", DayText.name(day.name)), icon: "figure.strengthtraining.traditional", tint: Pulse.energy) {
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
                // Dec 26 (Emin #6: text and training days were wrong): the plan sentence said "take it easy"
                // but tapping it opened a list of workouts. Now the sentence is a quiet caption and the
                // link says what it does.
                Text(verbatim: appState.todayState.planLine)
                    .font(.pulse(size: 13)).foregroundColor(Pulse.textSecondary)
                    .multilineTextAlignment(.center).frame(maxWidth: .infinity)
                // Dec 27 (Emin: iOS 26 draws a confirmation dialog as a big pill popover): a native menu instead.
                Menu {
                    Section(NCopy.t("Which workout?", "Hansı məşq?")) {
                        ForEach(TrainingDayStore.allSnapshots(context: modelContext), id: \.code) { d in
                            Button(DayText.name(d.name) + (d.focus.isEmpty ? "" : " · " + DayText.focus(d.focus))) {
                                // Dec 26: open the day that was picked (it only switched tabs before).
                                UserDefaults.standard.set(d.code, forKey: TrainViewModel.openDayKey)
                                NotificationCenter.default.post(name: .payaOpenTrainDay, object: nil)
                                selectedTab = 1
                            }
                        }
                    }
                } label: {
                    Text(verbatim: Tr.t("Train anyway"))
                        .font(.pulse(size: 15, weight: .semibold))
                        .foregroundColor(Pulse.text(on: Pulse.energy))
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .contentShape(Rectangle())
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

    /// Reference-type memo (mutating it inside body does not trigger a redraw).
    private final class HomeMemo {
        var inputsKey = ""
        var unused: Set<String> = []
        var learnedOrder: [String]? = nil
        var eventsEmpty = true
        var recordKey = ""
        var record: String? = nil
    }

    private var adaptiveInputs: AdaptiveInputs {
        _ = adaptiveTick
        let now = Date()
        let call = adaptiveCall
        // BehaviourLog is a JSON decode from UserDefaults: do it once per change / minute, not on every redraw.
        let memoKey = "\(adaptiveTick)-\(appState.dataRefreshTrigger)-\(Int(now.timeIntervalSince1970 / 60))"
        if memo.inputsKey != memoKey {
            let events = BehaviourLog.all()
            memo.unused = Set(AdaptiveLearner.defaultQuick.filter {
                BehaviourLog.count(events, kind: "quickLog", id: $0, lastDays: 14, now: now) == 0
            })
            memo.learnedOrder = LearnedRules.isActive("quickLogOrder")
                ? AdaptiveLearner.quickOrderByUse(events: events, now: now) : nil
            memo.eventsEmpty = events.isEmpty
            memo.inputsKey = memoKey
        }
        let unused = memo.unused
        let learnedOrder = memo.learnedOrder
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
        i.quickUnused14 = (p.isLearning(now: now) || memo.eventsEmpty) ? [] : unused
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
                        Image(systemName: "brain.head.profile").font(.pulse(size: 13))
                        Text(verbatim: Tr.t("Paya is learning")).font(.pulse(size: 13, weight: .semibold))
                    }
                    .foregroundColor(Pulse.ai)
                    .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 4)
                }
                TodayVerdictCard()
                if let fresh = LearnedRules.freshChange(now: .now) {
                    Button { showKnowsYou = true } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "sparkles")
                            Text(verbatim: Tr.t(fresh.change)).lineLimit(1)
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
                    waterTodayMl = WaterStore.addWater(250, context: modelContext)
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
                if idx > 0 { Divider().overlay(Pulse.ink.opacity(0.06)) }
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
        let h = SleepSource.lastNight(fallback: viewModel.appleHealthSleep) ?? 0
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
                               title: lastWeight.map { Tr.f("%@ kg", num1($0)) } ?? Tr.t("No weight yet"),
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
            sleepHours: SleepSource.lastNight(fallback: viewModel.appleHealthSleep),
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
        let waterMl = waterTodayMl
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
                               value: waterMl >= 1000 ? num1(Double(waterMl) / 1000) : "\(waterMl)",
                               unit: waterMl >= 1000 ? "L" : "ml",
                               detail: Tr.f("of %lld ml", Int(waterTarget)), tint: Pulse.hydration,
                               progress: waterTarget > 0 ? Double(waterMl) / waterTarget : 0,
                               action: { showWaterSheet = true })
                PulseVitalTile(title: Tr.t("Weight"), icon: "scalemass.fill",
                               value: viewModel.latestWeight.map { num1($0) } ?? "–",
                               unit: "kg", detail: Tr.t("Tap to log"), tint: Pulse.recovery,
                               action: { showWeightEntry = true })
            }
        }
    }

    // MARK: - Flare Alert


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
        if hour >= 5 && hour < 12 { return Tr.t("Good morning,") }
        if hour >= 12 && hour < 18 { return Tr.t("Good afternoon,") }
        return Tr.t("Good evening,")
    }

    private var hasUnreadNotifications: Bool { unreadNotificationCount > 0 }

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

    private func loadData(force forceRequested: Bool = false) {
        let now = Date()
        // QA Dec 31: a profile switch (ProfileSwitcherView / Settings → syncFromPersonProfile bumps
        // dataRefreshTrigger) must reload Home and rebuild the verdict at once, not after 15 s / 5 min.
        let profileKey = ActiveProfile.id?.uuidString ?? "none"
        let profileChanged = loadedProfileKey.map { $0 != profileKey } ?? false
        loadedProfileKey = profileKey
        let force = forceRequested || profileChanged
        guard force || now.timeIntervalSince(lastLoadTime) > 15 else { return }
        lastLoadTime = now
        // The verdict is rebuilt at most every 5 minutes (or after a check-in): opening the app twice shows the same number.
        let rebuildVerdict = force || appState.todayBuiltAt.map { now.timeIntervalSince($0) > 300 } ?? true

        viewModel.load(context: modelContext)
        todayTrainingDay = TrainingDayStore.today(context: modelContext)
        appState.publishToday(restDay: todayTrainingDay == nil && !appState.isTrainingDay)
        if rebuildVerdict { appState.beginTodayLoad() }
        Task {
            todaysPicture = await viewModel.loadDashboardSnapshot(context: modelContext, profile: appState.profile)
            // Owner Dec 25 (80 → 40 jump): every input of today's Hazırlıq lands at once, then is stored for the next open.
            if rebuildVerdict {
                appState.applyFreshToday(TodayStateBuilder.build(
                    base: appState.todayState, viewModel: viewModel, context: modelContext,
                    flareEnabled: appState.flareEngineEnabled, isFlareDay: appState.isFlareDay))
            }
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
                let effortPid = ActiveProfile.id   // QA Dec 31: only this profile's workouts
                let effortSessions = (try? modelContext.fetch(FetchDescriptor<TrainingSession>(
                    predicate: #Predicate { $0.date >= effortSince && $0.profileId == effortPid }))) ?? []
                let watchEffort = StrainEngine.today(sessions: effortSessions, readiness: readiness.score).score
                // Dec 30 (Watch audit): the watch shows the SAME Hazırlıq number and advice as the phone
                // (it used to get the engine's raw score and its own sentence, so the two could disagree).
                let fresh = appState.hasFreshToday
                let watchScore = fresh ? appState.todayState.score : readiness.score
                WatchSessionManager.shared.pushReadiness(
                    score: watchScore,
                    // QA Dec 31: the same (translated) word Home shows for this number, not the engine's English band.
                    band: fresh ? appState.todayState.scoreWord : TodayState.word(for: watchScore),
                    recommendation: fresh ? appState.todayState.call.sentence : readiness.recommendation,
                    sleepScore: watchSleepScore,
                    effortScore: watchEffort
                )
            }
            WatchHealthPush.pushFlareAndBriefing(
                assessment: viewModel.flareAssessment,
                forecast: viewModel.flareForecast,
                flareEnabled: appState.flareEngineEnabled,
                weightKg: viewModel.latestWeight,
                sleepHours: SleepSource.lastNight(fallback: viewModel.appleHealthSleep),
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
                let trained = completed.contains(where: { GymWeek.isGym($0) && streakCalendar.isDate($0.date, inSameDayAs: dayStart) })
                statuses.append(WeekDayStatus(id: i, label: dayLabels[i], trained: trained, isToday: isToday, isFuture: isFuture && !isToday))
            }
            weekDayStatuses = statuses

            // Weekly streak: consecutive weeks that hit the planned number of
            // workout days. Rest days never break it. The current week counts
            // once its goal is hit, and never breaks the streak before then.
            let planned = max(1, viewModel.thisWeekPossibleSessions)
            let weeks = GymWeek.streak(completed, planned: planned, recordGoal: true)
            weeklyStreak = weeks
            streakFrozen = GymWeek.freezeUsedThisMonth(completed, planned: planned)
        }
    }
}
/// Which Home ring detail sheet is open.
struct HomeRingKind: Identifiable { let id: String }


// MARK: - H3 Home pieces (prototype home-options/h2.js + homex.js)

extension PulseDashboardView {
    /// Adaptive cards that have no place in the fixed H3 layout and stay as their own card.
    static func keepsOwnCard(_ slot: Slot) -> Bool {
        switch slot {
        // Dec 31 (Emin: "İki dəfə düşüb günə başla"): the check-in prompt is the fixed card at the bottom of Home
        // (checkInDue); the composer's copy drew a second "Gününə başla" with a floating "Niyə?" between them.
        case .tip, .teaching, .weeklyCheckIn, .dataInvite: return true
        case .statusRows(let kinds): return kinds == [.firstWeeks]
        default: return false
        }
    }

    /// "Paya öyrənir" pill (header row 3 of the brief).
    var learningPill: some View {
        Button { showKnowsYou = true } label: {
            HStack(spacing: 6) {
                Image(systemName: "brain.head.profile").font(.pulse(size: 12))
                Text(verbatim: Tr.t("Paya is learning")).font(.pulse(size: 13, weight: .semibold))
            }
            .foregroundColor(Pulse.aiText)
            .padding(.horizontal, 12).frame(minHeight: 32)
            .background(Capsule().fill(Pulse.ai.opacity(0.14)))
        }
        .buttonStyle(.plain)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Workouts done in total → Mərhələ (milestones 10 / 25 / 50 / 75 / 100 / 150, Mənim yolum).
    private var stageNumber: Int {
        // Same count and same steps as Mənim yolum (gym days, JourneyEngine.sessionSteps).
        let cal = Calendar.current
        let total = Set(viewModel.allCompletedSessions.filter { GymWeek.isGym($0) }.map { cal.startOfDay(for: $0.date) }).count
        return JourneyEngine.sessionSteps.filter { total >= $0 }.count
    }

    /// Hero row: Hazırlıq ring (→ Niyə), week streak (→ Bu həftə), Mərhələ (→ Mən / Mənim yolum).
    var heroTopRow: some View {
        let score = appState.todayState.score
        // No finished verdict for today yet: a neutral "…", never a number that then jumps (owner Dec 25).
        let ready = appState.hasFreshToday
        // QA Dec 31: finished, but no real input (no check-in, Health or training): "—" and a hint, not 72/75.
        let noData = ready && !appState.todayState.hasReadinessData
        let tint = ready && !noData ? Pulse.scoreTint(.recovery, Double(score)) : Pulse.textTertiary
        return HStack(spacing: 8) {
            Button { showReadinessDetail = true } label: {
                HStack(spacing: 8) {
                    ZStack {
                        Circle().stroke(Pulse.ink.opacity(0.08), lineWidth: 5)
                        Circle().trim(from: 0, to: ready && !noData ? Double(score) / 100 : 0)
                            .stroke(tint, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                            .rotationEffect(.degrees(-90))
                        Text(verbatim: noData ? "—" : (ready ? "\(score)" : "…")).font(.pulse(size: 13, weight: .heavy, design: .rounded)).monospacedDigit()
                            .foregroundColor(Pulse.textPrimary)
                    }
                    .frame(width: 40, height: 40)
                    .noopLearningRing([.hrv, .restingHR, .sleepHours], size: 40, toggleOnTap: false)   // Noop D1
                    // Backlog BF (Dec 24): the ring's number is named, so "46" isn't a mystery.
                    VStack(alignment: .leading, spacing: 0) {
                        Text(verbatim: NCopy.t("Readiness", "Hazırlıq"))
                            .font(.pulse(size: 13, weight: .semibold)).foregroundColor(Pulse.textSecondary)
                        Text(verbatim: noData ? TodayState.noDataLine : (ready ? appState.todayState.scoreWord : "…"))
                            .font(.pulse(size: 15, weight: .bold)).foregroundColor(tint).lineLimit(1)
                            .minimumScaleFactor(0.8)
                            .fixedSize(horizontal: true, vertical: false)   // Dec 30: "Bərpa g…" was cut; the chips give way
                    }
                    .layoutPriority(1)
                }
                .frame(minHeight: 44)
            }
            .buttonStyle(.plain)
            Spacer(minLength: 4)
            heroChips
        }
    }

    /// Week streak (→ Bu həftə) and Mərhələ (→ Mən). Home B shows them next to "+ Əlavə et".
    var heroChips: some View {
        HStack(spacing: 8) {
            Button { showWeekSheet = true } label: {
                HStack(spacing: 4) {
                    Image(systemName: "flame.fill").foregroundColor(Pulse.energy)
                    Text(verbatim: "\(weeklyStreak)").monospacedDigit()
                    if streakFrozen {
                        Image(systemName: "snowflake").foregroundColor(Pulse.hydration)
                            .accessibilityLabel(Text(verbatim: NCopy.t("protected this month", "bu ay qorundu")))
                    }
                }
                .font(.pulse(size: 14, weight: .bold)).foregroundColor(Pulse.textPrimary)
                .padding(.horizontal, 11).frame(minHeight: 32)
                .background(Capsule().fill(Pulse.ink.opacity(0.08)))
                .frame(minHeight: 44)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Tr.f("%lld week streak", weeklyStreak))
            Button { showMeHub = true } label: {
                HStack(spacing: 4) {
                    Image(systemName: "flag.checkered").foregroundColor(Pulse.energy)
                    Text(verbatim: Tr.f("Stage %lld", stageNumber))
                }
                .font(.pulse(size: 14, weight: .bold)).foregroundColor(Color(hex: "FF9A6E"))
                .padding(.horizontal, 11).frame(minHeight: 32)
                .background(Capsule().fill(Pulse.energy.opacity(0.16)))
                .frame(minHeight: 44)
            }
            .buttonStyle(.plain)
        }
    }

    private func tile(_ title: String, _ value: String, _ sub: String?, _ tint: Color, _ action: @escaping () -> Void) -> some View {
        Button { Haptics.light(); action() } label: {
            VStack(alignment: .leading, spacing: 4) {
                Text(verbatim: title).font(.pulse(size: 13, weight: .semibold)).foregroundColor(Pulse.textSecondary)
                Text(verbatim: value).font(.pulse(size: 22, weight: .heavy, design: .rounded)).monospacedDigit()
                    .foregroundColor(tint).lineLimit(1).minimumScaleFactor(0.6)
                if let sub {
                    Text(verbatim: sub).font(.pulse(size: 13)).foregroundColor(Pulse.textTertiary).lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, minHeight: 92, alignment: .leading)
            .padding(HomeSpace.cardPadding)
            .background(RoundedRectangle(cornerRadius: 20).fill(Pulse.surfaceFallback))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    /// "+23 kq" from the month's progress line, "Yeni" when the line has no gain number, "–" without a record.
    private func recordValue(_ line: String?) -> String {
        guard let line else { return "–" }
        if let r = line.range(of: #"\+\s?\d+"#, options: .regularExpression) {
            return Tr.f("%@ kg", String(line[r]).replacingOccurrences(of: " ", with: ""))
        }
        return Tr.t("New")
    }

    /// Çəki · Rekord · Alovlanma · Stress (brief rows 10, 14, 15, 16).
    var homeTiles: some View {
        let w = viewModel.latestWeight
        var wSub: String? = nil
        if let d = viewModel.latestWeightDate, !Calendar.current.isDateInToday(d) {
            wSub = d.formatted(.dateTime.day().month(.abbreviated))
        }
        // Two months of sessions were fetched + looped on every redraw; now once per data change.
        let recKey = "\(adaptiveTick)-\(appState.dataRefreshTrigger)-\(adaptiveProfile.level)"
        if memo.recordKey != recKey {
            memo.record = AdaptiveProgress.line(context: modelContext, level: adaptiveProfile.level)
            memo.recordKey = recKey
        }
        let record = memo.record
        let flare = viewModel.flareForecast?.level ?? viewModel.flareAssessment?.level
        // Dec 30 (Emin, "Əsas · 4 kart: B · Bir zolaq, 4 halqa", Whoop/Oura): one card with four 64 pt rings
        // instead of four tall tiles (~130 pt high instead of ~380). Same four values, same taps.
        let recordName: String? = record.map { line in
            let full = (line.components(separatedBy: ":").first ?? line).trimmingCharacters(in: .whitespaces)
            return full.count > 10 ? (full.components(separatedBy: " ").first ?? full) : full
        }
        let recordFull: String = record.map { ($0.components(separatedBy: ":").first ?? $0) + (adaptiveProfile.level == .advanced ? " · " + Tr.t("est. max") : "") } ?? ""
        // Jan 2 2027 (persona check, lb users): weight and record were always in kg on Home.
        let lbs = appState.profile.prefersLbs
        let recordNumber: String = {
            guard let line = record, let r = line.range(of: #"\+\s?\d+"#, options: .regularExpression) else { return record == nil ? "–" : Tr.t("New") }
            let kgText = String(line[r]).replacingOccurrences(of: " ", with: "")
            guard lbs, let kg = Double(kgText.dropFirst()) else { return kgText }
            return "+" + WeightUnit.text(WeightUnit.tidy(WeightUnit.lb(fromKg: kg)).rounded())
        }()
        let flareScore = viewModel.flareAssessment?.score
        return HStack(alignment: .top, spacing: 4) {
            HomeRingColumn(kind: .neutral, fill: 1, center: w.map { num1(WeightUnit.display($0, useLbs: lbs)) } ?? "–",
                           unit: w == nil ? nil : WeightUnit.label(lbs),
                           centerColor: Pulse.textPrimary, label: Tr.t("Weight"), sub: wSub ?? NCopy.t("Today", "Bu gün"),
                           subColor: Pulse.textSecondary,
                           a11y: Tr.t("Weight") + ", " + (w.map { num1(WeightUnit.display($0, useLbs: lbs)) + " " + WeightUnit.label(lbs) } ?? "–")) { showWeightEntry = true }
            HomeRingColumn(kind: .solid(Color(hex: "F5B544")), fill: record == nil ? 0 : 1, center: recordNumber,
                           unit: recordNumber.hasPrefix("+") ? WeightUnit.label(lbs) : nil,
                           centerColor: Color(hex: "F5B544"), label: Tr.t("Record"), sub: recordName ?? "–",
                           subColor: Pulse.textSecondary,
                           a11y: Tr.t("Record") + ", " + recordValue(record) + (recordFull.isEmpty ? "" : ", " + recordFull)) { selectedTab = 4 }
            // Jan 2 2027: the flare ring only for people who said they have a condition (ConditionGate).
            if appState.flareEngineEnabled {
                HomeRingColumn(kind: .solid(Pulse.energy), fill: Double(flareScore ?? 0) / 100, center: flareScore.map { "\($0)" } ?? "–",
                               unit: nil, centerColor: Pulse.textPrimary, label: NCopy.t("Flare risk", "Kəskinləşmə"), sub: flare?.displayName ?? "–",
                               subColor: flare == .high || flare == .elevated ? Pulse.critical : Color(hex: "F5B544"),
                               a11y: Tr.t("Flare risk") + ", " + (flare?.displayName ?? "–") + (flareScore.map { " · \($0)" } ?? "")) { showFlareRiskDetail = true }
            }
            if let st = homeStress {
                HomeRingColumn(kind: .solid(Pulse.ai), fill: Double(st.score) / 100, center: "\(st.score)", unit: nil,
                               centerColor: Pulse.textPrimary, label: Tr.t("Stress"), sub: Tr.t(st.band.rawValue),
                               subColor: Pulse.aiText,
                               a11y: Tr.t("Stress") + ", " + Tr.t(st.band.rawValue) + " · \(st.score)") { selectedTab = 3 }
            } else {
                // Without data: dashed ring, a watch in the middle and "Saatı qoş" (was "–" + a long sentence).
                HomeRingColumn(kind: .dashed, fill: 0, center: nil, unit: nil, centerColor: Pulse.hydration,
                               label: Tr.t("Stress"), sub: NCopy.t("Connect watch", "Saatı qoş"), subColor: Pulse.hydrationText,
                               a11y: Tr.t("Stress") + ", " + NCopy.t("Needs watch data", "Saat məlumatı lazımdır")) { selectedTab = 3 }
            }
        }
        .padding(.top, 16).padding(.bottom, 14).padding(.horizontal, 6)
        .frame(maxWidth: .infinity)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Pulse.surfaceFallback))
        .task { if homeStress == nil { homeStress = await AllostasisEngine.compute() } }
    }

    private func listRow(_ icon: String, _ tint: Color, _ title: String, _ trailing: String? = nil) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon).font(.pulse(size: 15, weight: .semibold)).foregroundColor(tint)
                .frame(width: 34, height: 34).background(RoundedRectangle(cornerRadius: 10).fill(tint.opacity(0.14)))
            Text(verbatim: title).font(.pulse(size: 16, weight: .semibold)).foregroundColor(Pulse.textPrimary)
            Spacer()
            if let trailing { Text(verbatim: trailing).font(.pulse(size: 14)).foregroundColor(Pulse.textTertiary) }
            Image(systemName: "chevron.right").font(.pulse(size: 12, weight: .semibold)).foregroundColor(Pulse.textTertiary)
        }
        .frame(minHeight: 52).contentShape(Rectangle())
    }

    /// Virtual məşqçi · Günün sonu · Niyə bunlar · Daha çox (brief rows 17, 19, 8, 20).
    var homeList: some View {
        VStack(spacing: 0) {
            Button { showAskPaya = true } label: { listRow("sparkles", Pulse.ai, Tr.t("Virtual coach")) }.buttonStyle(.plain)
            Divider().overlay(Pulse.ink.opacity(0.06))
            Button { showEndOfDay = true } label: {
                listRow("moon.fill", Pulse.ai, Tr.t("End of day"), eodReady ? NCopy.t("Ready", "Hazırdır") : NCopy.t("Ready at 21:00", "21:00-da hazır olur"))
            }.buttonStyle(.plain)
            Divider().overlay(Pulse.ink.opacity(0.06))
            Button { showKnowsYou = true } label: { listRow("info.circle", Pulse.textSecondary, Tr.t("Why these")) }.buttonStyle(.plain)
            Divider().overlay(Pulse.ink.opacity(0.06))
            // S9 (FIXES-23DEC §6): "Daha çox" opens a sheet of rows like the H3 mock (was a menu); same 5 items.
            Button { showMoreToday = true } label: { listRow("plus", Pulse.textSecondary, Tr.t("More")) }.buttonStyle(.plain)
        }
        .padding(.horizontal, 16).padding(.vertical, 4)
        .background(RoundedRectangle(cornerRadius: 20).fill(Pulse.surfaceFallback))
        .sheet(isPresented: $showMoreToday) {
            MoreTodaySheet { pick in
                showMoreToday = false
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
                    switch pick {
                    case 0: showMorningBrief = true
                    case 1: showWeeklyReview = true
                    case 2: showHealthJourney = true
                    case 3: showTrainingCalendar = true
                    default: selectedTab = 4
                    }
                }
            }
        }
        .sheet(isPresented: $showEndOfDay) {
            let tomorrow = Calendar.current.date(byAdding: .day, value: 1, to: .now) ?? .now
            VStack(spacing: 14) {
                if !eodReady {
                    // S9: before 21:00 the sheet says when it is ready, like the mock.
                    VStack(spacing: 6) {
                        Image(systemName: "moon.stars.fill").font(.system(size: 36)).foregroundColor(Pulse.ai)
                        Text(verbatim: NCopy.t("Ready at 21:00", "21:00-da hazır olur")).font(.pulse(size: 17, weight: .bold)).foregroundColor(Pulse.textPrimary)
                        Text(verbatim: NCopy.t("A summary of your day and one step for tomorrow", "Günün xülasəsi və sabah üçün bir addım"))
                            .font(.pulse(size: 14)).foregroundColor(Pulse.textSecondary).multilineTextAlignment(.center)
                    }
                    .padding(20).frame(maxWidth: .infinity)
                    .background(RoundedRectangle(cornerRadius: 20).fill(Pulse.surfaceFallback))
                }
                AdaptiveWindDownCard(tomorrowTrains: adaptiveProfile.days.contains(Calendar.current.component(.weekday, from: tomorrow)))
                Spacer()
            }
            .padding(20)
            .background(Pulse.canvasFallback.ignoresSafeArea())
            .presentationDetents([.medium])
        }
    }
}

/// Which calendar Home's "This week" card opens. true = the new icon calendar (wave 3 · 7A, the previous
/// calendar is a tap away from its toolbar); false = the previous calendar straight away.
enum HomeCalendarChoice {
    static let iconCalendar = true
}


// Backlog S1 (Dec 24 sweep): the steps number says where it comes from.
extension PulseDashboardView {
    var stepsSourceLine: String {
        guard let o = BiometricStore.shared.signalOrigins[.steps] else {
            return NCopy.t("Source: Apple Health", "Mənbə: Apple Health")
        }
        let f = DateFormatter(); f.dateFormat = "HH:mm"
        return NCopy.f("Source: %@ · updated %@", "Mənbə: %@ · yeniləndi %@", o.source.displayName, f.string(from: o.lastDate))
    }
}


// S9: end of day is ready from 21:00.
extension PulseDashboardView {
    var eodReady: Bool { Calendar.current.component(.hour, from: Date()) >= 21 }
}

/// S9: "Bu gün üçün daha çox", rows like the H3 mock.
struct MoreTodaySheet: View {
    let open: (Int) -> Void
    var body: some View {
        let items: [(String, String)] = [("sunrise", Tr.t("Start your day")), ("calendar", Tr.t("Week review")),
                                         ("bed.double", Tr.t("Sleep and lifestyle")), ("calendar.badge.clock", Tr.t("Training calendar")),
                                         ("chart.line.uptrend.xyaxis", Tr.t("Trends"))]
        VStack(alignment: .leading, spacing: 12) {
            Text(verbatim: NCopy.t("More for today", "Bu gün üçün daha çox")).font(.pulse(size: 20, weight: .bold)).foregroundColor(Pulse.textPrimary)
            VStack(spacing: 0) {
                ForEach(Array(items.enumerated()), id: \.offset) { i, it in
                    if i > 0 { Divider().overlay(Pulse.ink.opacity(0.06)) }
                    Button { open(i) } label: {
                        HStack(spacing: 12) {
                            Image(systemName: it.0).foregroundColor(Pulse.textSecondary).frame(width: 24)
                            Text(verbatim: it.1).font(.pulse(size: 15, weight: .semibold)).foregroundColor(Pulse.textPrimary)
                            Spacer()
                            Image(systemName: "chevron.right").font(.pulse(size: 12, weight: .semibold)).foregroundColor(Pulse.textTertiary)
                        }
                        .frame(minHeight: 52).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 16).padding(.vertical, 4)
            .background(RoundedRectangle(cornerRadius: 20).fill(Pulse.surfaceFallback))
            Spacer(minLength: 0)
        }
        .padding(20)
        .background(Pulse.canvasFallback.ignoresSafeArea())
        .presentationDetents([.medium])
    }
}

/// QA Dec 31: shown in place of a Home sheet or full-screen cover whose data isn't there (no current
/// profile), so it is never blank and always has a Close button.
private struct HomeEmptyCover: View {
    let onClose: () -> Void

    var body: some View {
        VStack(spacing: 16) {
            Spacer()
            Image(systemName: "person.crop.circle.badge.questionmark")
                .font(.pulse(size: 44)).foregroundColor(Pulse.textTertiary)
            Text(verbatim: Tr.t("No data yet"))
                .font(.pulse(size: 17, weight: .semibold)).foregroundColor(Pulse.textPrimary)
            Button { onClose() } label: {
                Text(verbatim: Tr.t("Close"))
                    .font(.pulse(size: 17, weight: .bold)).foregroundColor(Pulse.textPrimary)
                    .frame(minWidth: 120, minHeight: 44)
                    .background(Capsule().fill(Pulse.ink.opacity(0.08)))
            }
            .buttonStyle(.plain)
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Pulse.canvasFallback.ignoresSafeArea())
    }
}
