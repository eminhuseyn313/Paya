import SwiftUI
import SwiftData
import UserNotifications

struct ContentView: View {

    @Environment(AppState.self) private var appState
    @Environment(\.modelContext) private var modelContext
    @Environment(\.scenePhase) private var scenePhase
    @State private var selectedTab = 0
    @State private var needsOnboarding = false
    @State private var isRestoringFromCloud = false
    @State private var restoreIsSlow = false
    @State private var showWhatsNew = false
    // QA Dec 31: account questions after sign-in and the new-password prompt after a reset link.
    @State private var showAccountChoice = false     // item 8: a different account signed in
    @State private var showBackupChoice = false      // item 5: phone data + an existing cloud backup
    @State private var showNewPassword = false       // item 6: reset link signed in, set a new password
    @State private var recoveryPassword = ""
    @State private var recoveryDone = false
    @State private var recoveryError: String? = nil

    private var client = SupabaseClient.shared

    // QA Dec 31: the account questions and the new-password prompt sit on top of the main content,
    // in their own small expression (keeps the type-checker fast).
    var body: some View {
        rootContent
            // QA Dec 31 (item 8): a different account signed in. Its data is not removed without asking.
            .confirmationDialog(Tr.t("This is a different account. Data on this phone belongs to the other account. Remove it from this phone?"),
                                isPresented: $showAccountChoice, titleVisibility: .visible) {
                Button(Tr.t("Remove"), role: .destructive) {
                    guard let uid = client.userId?.uuidString else { return }
                    removeLocalDataForNewAccount()
                    UserDefaults.standard.set(uid, forKey: Self.lastUserKey)
                    afterSignIn(uid: uid, offerBackupChoice: false)
                }
                Button(Tr.t("Keep and add to this account")) {
                    guard let uid = client.userId?.uuidString else { return }
                    UserDefaults.standard.set(uid, forKey: Self.lastUserKey)
                    afterSignIn(uid: uid, offerBackupChoice: true)
                }
                // Later: nothing changes and nothing is backed up; the question comes back on the next launch.
                Button(Tr.t("Later"), role: .cancel) {}
            }
            // QA Dec 31 (item 5): guest data on the phone, and the account already has a backup.
            .confirmationDialog(Tr.t("This account has a backup"), isPresented: $showBackupChoice,
                                titleVisibility: .visible) {
                Button(Tr.t("Restore my backup")) { restoreBackupIntoPhone() }
                Button(Tr.t("Keep this phone's data"), role: .cancel) {}
            } message: {
                Text(verbatim: Tr.t("Restoring adds your backup to this phone. Nothing on this phone is deleted."))
            }
            // QA Dec 31 (item 6): the reset link signed you in; now set the new password (Settings strings).
            .alert(Tr.t("Change Password"), isPresented: $showNewPassword) {
                SecureField(Tr.t("New password (min 8 chars)"), text: $recoveryPassword)
                Button(Tr.t("Later"), role: .cancel) {
                    recoveryPassword = ""
                    client.clearPasswordRecovery()
                }
                Button(Tr.t("Update")) { submitRecoveryPassword() }
                    .disabled(recoveryPassword.count < 8)
            } message: {
                Text(verbatim: Tr.t("Enter a new password for your account."))
            }
            .alert(Tr.t("Password Updated"), isPresented: $recoveryDone) {
                Button(Tr.t("OK"), role: .cancel) {}
            } message: {
                Text(verbatim: Tr.t("Your password has been changed successfully."))
            }
            .alert(Tr.t("Change Password"), isPresented: recoveryErrorShown) {
                Button(Tr.t("OK"), role: .cancel) {}
            } message: {
                Text(verbatim: recoveryError ?? "")
            }
            .onChange(of: client.passwordRecoveryPending) { _, _ in presentPasswordPromptIfFree() }
            .onChange(of: showAccountChoice) { _, open in if !open { presentPasswordPromptIfFree() } }
            .onChange(of: showBackupChoice) { _, open in if !open { presentPasswordPromptIfFree() } }
    }

    // QA Dec 31 (item 6)
    private var recoveryErrorShown: Binding<Bool> {
        Binding(get: { recoveryError != nil }, set: { if !$0 { recoveryError = nil } })
    }

    private func submitRecoveryPassword() {
        let pw = recoveryPassword
        recoveryPassword = ""
        client.clearPasswordRecovery()
        Task {
            do {
                try await client.updatePassword(newPassword: pw)
                recoveryDone = true
            } catch {
                recoveryError = error.localizedDescription
            }
        }
    }

    private var rootContent: some View {
        @Bindable var state = appState
        return Group {
            switch client.authState {
            case .unknown:
                // Stored token exists but is expired and being refreshed —
                // an async gap of a few hundred ms on a normal launch.
                // Gating on `isSignedIn` directly (which starts false) used
                // to show the full sign-in screen for that gap, then swap to
                // the home screen the instant the refresh resolved — read as
                // "login page flashes then home opens with no action."
                // Neutral splash instead, so there's no incorrect screen to
                // flash away from.
                launchSplash
            case .signedOut:
                // Auth gate: user must sign in before using the app.
                // Data stays local-first — the account is for cloud backup
                // and identity, not a prerequisite for local storage.
                AuthGateView()
            case .signedIn, .guest:
                // .guest = local-only mode, all features work, no cloud sync.
                // User can create an account later from Settings.
                if isRestoringFromCloud {
                    restoringView
                } else if needsOnboarding {
                    OnboardingView(onComplete: {
                        WhatsNew.markSeen()   // fresh install: nothing is "new"
                        needsOnboarding = false
                    })
                } else {
                    mainTabs(state: state)
                        // UI tests only: open the exercise library straight away (Jan 2 crash tests).
                        .sheet(isPresented: .constant(UITestMode.openScreen == "library")) { ExerciseLibraryView() }
                        // UI tests only: a hidden line the tests read to explain a failed check.
                        .overlay(alignment: .topLeading) {
                            if UITestMode.isOn {
                                Text(verbatim: UITestMode.debugLine(context: modelContext, appState: appState))
                                    .font(.system(size: 1)).opacity(0.02)
                                    .accessibilityIdentifier("uitest.debug")
                                    .allowsHitTesting(false)
                            }
                        }
                        .onAppear {
                            UITestMode.seedIfAsked(context: modelContext)   // UI tests only (-PayaUITestSeed)
                            UITestMode.applyPersonaIfAsked(context: modelContext, appState: appState)   // UI tests only
                            if WhatsNew.shouldPresent() { showWhatsNew = true }
                            // The 4-week Check-up no longer opens by itself on launch (owner, 23 Dec).
                            // It is prepared quietly in the background; Home shows a small
                            // "Check-up ready" pill at most once a day when there is something new.
                            refreshCheckup()
                        }
                        .sheet(isPresented: $showWhatsNew) { WhatsNewView(onShow: { selectedTab = $0 }) }
                        // A finished workout is saved before the session ends: refresh the Check-up then.
                        .onChange(of: appState.isSessionActive) { _, active in
                            if !active {
                                refreshCheckup()
                                // QA Dec 31: back up after a workout (at most every 6 h), once the summary screens settle.
                                Task {
                                    try? await Task.sleep(for: .seconds(20))
                                    AutoBackup.runIfDue(context: modelContext, sessionActive: appState.isSessionActive,
                                                        busy: isRestoringFromCloud, inBackground: false)
                                }
                            }
                        }
                }
            }
        }
        // S-13: hide health screens in the app-switcher snapshot.
        .overlay {
            if scenePhase != .active {
                ZStack {
                    Pulse.canvasFallback.ignoresSafeArea()
                    PayaMark(size: 84)
                }
                .transition(.identity)
            }
        }
        .onAppear {
            bootstrapProfiles()
            // The repairs and the dedup read the whole history. They run just after the first
            // screen is drawn (see below), so opening the app is no longer held up by them.
            WatchSessionManager.shared.activate()
            WatchSessionManager.shared.onWaterAdded = { ml in
                let total = WaterStore.addWater(ml, context: modelContext)
                WatchSessionManager.shared.pushWaterTotal(total)
            }
            WatchSessionManager.shared.onCheckInReceived = { energy, soreness, hasSymptom in
                let pid = ActiveProfile.id
                let today = Calendar.current.startOfDay(for: .now)
                let desc = FetchDescriptor<DailyCheckIn>(
                    predicate: #Predicate<DailyCheckIn> { $0.profileId == pid && $0.date >= today }
                )
                let existing = (try? modelContext.fetch(desc))?.first
                if existing == nil {
                    let checkIn = DailyCheckIn(
                        date: today,
                        soreness: soreness,
                        energy: energy,
                        symptomTags: hasSymptom ? ["feeling_unwell"] : []
                    )
                    checkIn.profileId = pid
                    modelContext.insert(checkIn)
                    try? modelContext.save()
                    appState.dataRefreshTrigger = UUID()
                }
            }
            WatchSessionManager.shared.onOfflineSessionReceived = { payload in
                TrainViewModel.importOfflineSession(payload, context: modelContext)
                appState.dataRefreshTrigger = UUID()
            }
            WatchSessionManager.shared.onMedTaken = { id in
                WatchHealthPush.handleMedTaken(id: id, context: modelContext)
            }
            WatchSessionManager.shared.onMealRequested = { id in
                WatchHealthPush.handleMealRequested(id: id, context: modelContext)
                WatchHealthPush.pushQuickMeals(context: modelContext)
                appState.dataRefreshTrigger = UUID()
            }
            WatchSessionManager.shared.onWeightRequested = { kg in
                WatchHealthPush.handleWeightRequested(kg: kg, context: modelContext)
                appState.dataRefreshTrigger = UUID()
            }
            #if DEBUG
            TodayState.debugVerify()
            #endif
            applyPendingIntentNavigation()
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(700))   // let the first screen draw
                LostExerciseRepair.repairIfNeeded(context: modelContext)
                await Task.yield()
                ProgramDensityCorrection.correctIfNeeded(context: modelContext)
                RepTargetNormalization.normalizeIfNeeded(context: modelContext)
                PendingExerciseAddition.applyIfNeeded(context: modelContext)
                DemoSeedCleanup.removeIfNeeded(context: modelContext)
                await Task.yield()   // keep the main thread free between launch repairs
                SessionDedup.run(context: modelContext)   // merge copies of the same workout before anything is counted
                OneTimeDataFixes.run(context: modelContext)   // owner-approved one-time corrections
                await Task.yield()   // keep the main thread free between launch repairs
                WatchHealthPush.pushMeds(context: modelContext)
                WatchHealthPush.pushQuickMeals(context: modelContext)
                refreshWatchPlan()
                WatchSessionManager.shared.pushWaterTotal(WaterStore.todayTotal(context: modelContext))
                appState.dataRefreshTrigger = UUID()
                await ExternalWorkoutImporter.importRecent(context: modelContext)
            }

            // If the app was killed with an active session, restore AppState
            // so the FloatingSessionBar appears even before the user opens
            // the Train tab (where full VM restoration happens).
            if let snapshot = ActiveSessionStore.load(),
               Date().timeIntervalSince(snapshot.startTime) < snapshot.restoreWindow {
                appState.isSessionActive = true
                appState.sessionStartTime = snapshot.startTime
                appState.isSessionPaused = snapshot.isPaused
                // QA Dec 31: the floating bar subtracts pauses; give it the saved paused time too.
                appState.sessionPausedElapsed = snapshot.pausedElapsed
                appState.sessionPauseStartedAt = snapshot.isPaused ? (snapshot.pauseStartedAt ?? Date()) : nil
                appState.activeSessionLabel = snapshot.sessionLabel
                let completed = snapshot.exercises.reduce(0) { $0 + $1.sets.filter(\.isCompleted).count }
                let total = snapshot.exercises.reduce(0) { $0 + $1.sets.count }
                appState.completedSetsInSession = completed
                appState.totalSetsInSession = total
            }
        }
        .onChange(of: scenePhase) { _, newPhase in
            switch newPhase {
            case .active:
                HealthMonitor.setClean(false); HealthMonitor.note("active")
                LiveActivityManager.shared.endLeftoversIfNoSession()   // Dec 27: a cancelled workout stayed on the lock screen
                applyPendingIntentNavigation()
                refreshCheckup()   // cheap when nothing changed (once a day / new workout)
                AppleEffortSync.run(context: modelContext)   // N12: effort into Apple Fitness (once per session)
                // Jan 2 2027: watch Apple Health for new samples (another app's sync, e.g. Fitbit) while Paya is open.
                if UserDefaults.standard.bool(forKey: "healthPrimerAccepted") {
                    BiometricStore.shared.startLiveUpdates()
                    // Observers may not fire for data that arrived while Paya was closed: one reload a few
                    // seconds after opening picks up the latest sync and tells every screen.
                    BiometricStore.shared.scheduleLiveRefresh()
                }
                // Morning Brief: look for fresh sleep every time the app opens (does nothing while off).
                Task { await MorningBrief.shared.refresh(.foreground) }
                // Dec 30 (Emin: "Gym Duo app açılanda yüklənməmiş olur"): Home is a lazy list, so the Gym Duo card
                // only started loading when it scrolled into view. Load it as soon as the app is open.
                if client.authState == .signedIn { Task { await CrewService.shared.warmUp(context: modelContext) } }
                // Re-check Pro access on every foreground — catches cases where
                // the developer email check didn't fire during initial launch
                PurchaseManager.shared.checkDeveloperAccess()
                refreshWatchPlan()
                WatchHealthPush.pushMeds(context: modelContext)
                Task { await InactivityNudge.refresh(profile: appState.profile) }
                Task { await NotificationEvents.refresh(.foreground) }   // Backlog NC
                WatchSessionManager.shared.refreshStatus()   // re-check paired / worn state
                retryRestoreIfNeeded()   // QA Dec 31: a reinstall restore that failed offline gets one more try
                Task {
                    // Refresh the monthly recap count, only if the user already answered the permission prompt.
                    let status = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
                    if status != .notDetermined {
                        await NotificationManager.shared.scheduleMonthlyRecap(profile: appState.profile, context: modelContext)
                    }
                }
            case .background:
                HealthMonitor.note("background"); HealthMonitor.setClean(true)
                // Tell the active session (if any) to persist immediately
                NotificationCenter.default.post(name: .payaWillBackground, object: nil)
                // Backlog NC 6/9/15/17: you may have just logged food or supplements: re-check those reminders.
                NotificationEvents.foodChecks(context: modelContext)
                LifestyleReminderScheduler.evaluate(profile: appState.profile, context: modelContext)
                // QA Dec 31: cloud backup used to run only from the Settings button. Now also when the app
                // goes to the background (signed in, no workout running, at most every 6 h).
                AutoBackup.runIfDue(context: modelContext, sessionActive: appState.isSessionActive,
                                    busy: isRestoringFromCloud, inBackground: true)
            default:
                break
            }
        }
        .celebrationPendingPresenter()
        .onChange(of: appState.dataRefreshTrigger) { _, _ in
            Task { await ExternalWorkoutImporter.importRecent(context: modelContext) }
            refreshCheckup()   // e.g. a workout that arrived from the watch
        }
        .onReceive(NotificationCenter.default.publisher(for: PayaNotificationDelegate.didNavigateNotification)) { _ in
            applyPendingIntentNavigation()
        }
        .onChange(of: client.authState) { oldValue, newValue in
            // One Supabase account per device: wipe local data on every
            // sign-out (including account deletion, which also calls
            // signOut()) so a different account signing in later never
            // inherits the previous person's local health data. Only fires
            // on a real signedIn→signedOut transition, not on launch's
            // unknown→signedOut resolution (nothing to wipe there anyway).
            // Data-loss fix: the cloud has no restore path yet, so wiping on
            // every sign-out destroyed the user's only copy. Now local data is
            // kept on sign-out and wiped only when a DIFFERENT account signs
            // in on this device (the original isolation goal).
            if newValue == .signedIn, let uid = client.userId?.uuidString {
                handleSignedIn(uid: uid)   // QA Dec 31: asks before removing another account's data
            }
        }
        .task {
            // Already signed in at launch (no authState transition to observe).
            if client.authState == .signedIn {
                if let uid = client.userId?.uuidString,
                   let last = UserDefaults.standard.string(forKey: Self.lastUserKey), last != uid {
                    // QA Dec 31: the different-account question was left open last time: ask again.
                    handleSignedIn(uid: uid)
                } else {
                    // Users signed in before the different-account check shipped
                    // never had this key written — record it now.
                    if let uid = client.userId?.uuidString,
                       UserDefaults.standard.string(forKey: Self.lastUserKey) == nil {
                        UserDefaults.standard.set(uid, forKey: Self.lastUserKey)
                    }
                    runCloudRestore()
                    Task { await CrewService.shared.warmUp(context: modelContext) }   // Dec 30: Gym Duo ready before Home shows it
                }
            }
            presentPasswordPromptIfFree()
        }
    }

    /// Prepares the Check-up result in the background (see CheckupDigest). Never opens a sheet.
    private func refreshCheckup() {
        guard !needsOnboarding, !isRestoringFromCloud else { return }
        CheckupDigest.shared.warmUp()
        Task {
            try? await Task.sleep(for: .seconds(2))   // let launch work (dedup, imports) finish first
            await CheckupDigest.shared.refreshIfNeeded(context: modelContext, appState: appState)
        }
    }

    // MARK: - QA Dec 31: sign-in, account choice, restore retry

    private static let lastUserKey = "paya_last_signed_in_user"
    private static let restoreRetryKey = "paya_restore_retry_user"

    private var hasLocalProfiles: Bool {
        ((try? modelContext.fetchCount(FetchDescriptor<PersonProfile>())) ?? 0) > 0
    }

    /// Item 8: one Supabase account per phone, but another account's data is never removed without asking.
    private func handleSignedIn(uid: String) {
        let last = UserDefaults.standard.string(forKey: Self.lastUserKey)
        if let last, last != uid {
            if hasLocalProfiles {
                showAccountChoice = true   // Remove / Keep and add / Later; the key is written only after a choice
                return
            }
            removeLocalDataForNewAccount()   // nothing of the other account's left: same as before
        }
        UserDefaults.standard.set(uid, forKey: Self.lastUserKey)
        // Item 5: first account on this phone (e.g. guest first, then signed in) may already have a backup.
        afterSignIn(uid: uid, offerBackupChoice: last == nil)
    }

    private func afterSignIn(uid: String, offerBackupChoice: Bool) {
        runCloudRestore()
        Task { await CrewService.shared.warmUp(context: modelContext) }   // Dec 30: Gym Duo ready before Home shows it
        if offerBackupChoice { Task { await offerBackupChoiceIfNeeded(uid: uid) } }
    }

    private func removeLocalDataForNewAccount() {
        LocalDataWiper.wipeAll(context: modelContext)
        UserDefaults.standard.removeObject(forKey: Self.restoreRetryKey)
        // New person on this device: reset in-memory profile and
        // show onboarding (restore flips it off if the account has cloud data).
        appState.profile = UserProfile()
        needsOnboarding = true
    }

    /// Item 5: the phone has its own profile AND the account's backup has a profile this phone does not
    /// have: ask once (per account) whether to merge the backup in. A light read: profile rows only.
    private func offerBackupChoiceIfNeeded(uid: String) async {
        let askedKey = "paya_backup_choice_asked_\(uid)"
        guard !UserDefaults.standard.bool(forKey: askedKey) else { return }
        let local = Set(ProfileStore.all(context: modelContext).map(\.id))
        guard !local.isEmpty,
              let rows = try? await client.fetchRaw(table: "profiles", query: "user_id=eq.\(uid)&limit=50") else { return }
        let remoteIds = rows.compactMap { ($0["id"] as? String).flatMap(UUID.init(uuidString:)) }
        guard remoteIds.contains(where: { !local.contains($0) }) else { return }
        UserDefaults.standard.set(true, forKey: askedKey)
        guard client.userId?.uuidString == uid, !isRestoringFromCloud else { return }
        showBackupChoice = true
    }

    /// "Restore my backup": adds the backup's missing rows (CloudRestore never deletes local rows),
    /// then shows the backup's profile.
    private func restoreBackupIntoPhone() {
        guard !isRestoringFromCloud else { return }
        isRestoringFromCloud = true
        Task {
            let before = Set(ProfileStore.all(context: modelContext).map(\.id))
            let result = await CloudRestore.restore(context: modelContext)
            showRestoredProfile(before: before, result: result)
            isRestoringFromCloud = false
            appState.dataRefreshTrigger = UUID()
        }
    }

    /// After a merge restore, make a profile that came from the backup the active one.
    private func showRestoredProfile(before: Set<UUID>, result: CloudRestore.Result) {
        guard result.profiles > 0,
              let p = ProfileStore.all(context: modelContext)
                .filter({ !before.contains($0.id) })
                .sorted(by: { $0.name < $1.name }).first else { return }
        ProfileStore.setCurrent(p)
        appState.syncFromPersonProfile(p)
        needsOnboarding = false
    }

    /// Item 7: reinstall while offline. The restore failed on the network and the user set up fresh;
    /// while that new profile has no workouts yet, try the restore once more on the next foreground.
    private func retryRestoreIfNeeded() {
        guard client.authState == .signedIn, let uid = client.userId?.uuidString,
              UserDefaults.standard.string(forKey: Self.restoreRetryKey) == uid,
              !isRestoringFromCloud, !showAccountChoice else { return }
        UserDefaults.standard.removeObject(forKey: Self.restoreRetryKey)   // once
        let workouts = (try? modelContext.fetchCount(FetchDescriptor<TrainingSession>())) ?? 1
        guard workouts == 0 else { return }   // already training on the fresh profile: leave it alone
        guard hasLocalProfiles else { runCloudRestore(markRetry: false); return }
        isRestoringFromCloud = true
        Task {
            let before = Set(ProfileStore.all(context: modelContext).map(\.id))
            let result = await CloudRestore.restore(context: modelContext)
            showRestoredProfile(before: before, result: result)
            isRestoringFromCloud = false
            appState.dataRefreshTrigger = UUID()
        }
    }

    /// Item 6: show the new-password prompt when no other question is on screen.
    private func presentPasswordPromptIfFree() {
        guard client.passwordRecoveryPending, client.isSignedIn,
              !showAccountChoice, !showBackupChoice, !showNewPassword else { return }
        showNewPassword = true
    }

    /// Fresh install / new device: pull the user's data from Supabase before
    /// onboarding is shown. No-op when local profiles exist. Failures are
    /// non-fatal and leave local data untouched.
    private func runCloudRestore(markRetry: Bool = true) {
        guard !isRestoringFromCloud else { return }
        let hasLocal = ((try? modelContext.fetchCount(FetchDescriptor<PersonProfile>())) ?? 0) > 0
        guard !hasLocal else { return }
        isRestoringFromCloud = true
        restoreIsSlow = false
        // Never leave the user staring at a spinner: after 20 s offer a way forward.
        Task {
            try? await Task.sleep(for: .seconds(20))
            if isRestoringFromCloud { restoreIsSlow = true }
        }
        Task {
            let result = await CloudRestore.restoreIfNeeded(context: modelContext)
            // QA Dec 31 (item 7): nothing came back because the phone was offline: try once more later.
            if markRetry, result.profiles == 0, result.networkFailed, let uid = client.userId?.uuidString {
                UserDefaults.standard.set(uid, forKey: Self.restoreRetryKey)
            }
            // Applies even if the user already chose to continue, as long as they
            // haven't finished onboarding — restored data should win over a blank start.
            if let profile = result.restoredProfile ?? ProfileStore.current(context: modelContext),
               result.profiles > 0, needsOnboarding || isRestoringFromCloud {
                appState.syncFromPersonProfile(profile)
                needsOnboarding = false
            }
            isRestoringFromCloud = false
            restoreIsSlow = false
        }
    }

    private var restoringView: some View {
        ZStack {
            Pulse.canvasFallback.ignoresSafeArea()
            VStack(spacing: 18) {
                PayaMark(size: 84)
                ProgressView().tint(Pulse.hydration)
                Text("Restoring your data…")
                    .font(.system(size: 17, weight: .semibold, design: .rounded))
                    .foregroundColor(Pulse.textPrimary)
                Text("Bringing back your workouts, meals and settings from your account backup.")
                    .font(.pulse(.caption))
                    .foregroundColor(Pulse.textTertiary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 40)
                if restoreIsSlow {
                    Text("This is taking longer than usual. Check your connection — or continue and set up fresh. Your cloud backup is still there.")
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.textTertiary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 36)
                    Button("Continue without restoring") {
                        isRestoringFromCloud = false
                        restoreIsSlow = false
                    }
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                    .foregroundColor(Pulse.hydrationText)
                    .frame(minHeight: 44)
                }
            }
        }
    }

    /// Shown only for the brief `.unknown` auth window on launch (expired
    /// token being refreshed) — deliberately neutral, matching the app's
    /// own dark canvas so it reads as a beat of loading, not as a screen.
    private var launchSplash: some View {
        ZStack {
            Pulse.canvasFallback.ignoresSafeArea()
            PayaMark(size: 96)
        }
    }

    /// Dec 25: the five tabs on their own so mainTabs type-checks fast (0.74 s before).
    private var tabs: some View {
        TabView(selection: $selectedTab) {
            PulseDashboardView(selectedTab: $selectedTab)
                .tabItem {
                    Label("Home", systemImage: "house.fill")
                }
                .tag(0)

            PulseTrainView()
                .tabItem {
                    Label("Train", systemImage: "dumbbell.fill")
                }
                .tag(1)

            PulseNutritionView()
                .tabItem {
                    Label("Nutrition", systemImage: "leaf.fill")
                }
                .tag(2)

            PulseHealthView()
                .tabItem {
                    Label("Health", systemImage: "heart.fill")
                }
                .tag(3)

            PulseProgressView()
                .tabItem {
                    Label("Progress", systemImage: "chart.bar.fill")
                }
                .tag(4)
        }
        .tint(Pulse.hydration)
        // Owner decision: the tab bar stays visible (and full-size) during workouts.
        .modifier(KeepTabBarFullSize())
        .toolbarBackground(Pulse.surfaceElevatedFallback, for: .tabBar)
        .toolbarBackground(.visible, for: .tabBar)
        .onChange(of: appState.requestedTab) { _, t in
            guard let t else { return }
            selectedTab = t
            appState.requestedTab = nil
        }
        .onChange(of: selectedTab) { old, new in
            guard old != new else { return }
            HealthMonitor.note("tab \(new)")
            appState.activeTab = new
            Haptics.light()
        }
    }

    @ViewBuilder
    private func mainTabs(state: AppState) -> some View {
        ZStack(alignment: .top) {

            // The session bar sits ABOVE the tabs in a VStack, so tab content starts
            // below it (an overlay slid over the first card on every tab).
            VStack(spacing: 0) {
                if appState.isSessionActive && selectedTab != 1 && selectedTab != 0 {   // Home has its own Resume button
                    FloatingSessionBar(
                        appState: state,
                        selectedTab: $selectedTab
                    )
                    .padding(.top, 4)
                    .padding(.bottom, 6)
                    .transition(.move(edge: .top).combined(with: .opacity))
                }

            tabs
            }
            .background(Pulse.canvasFallback.ignoresSafeArea(edges: .top))
            .animation(.spring(response: 0.4), value: appState.isSessionActive)

            MilestoneToastOverlay()
                .zIndex(200)
        }
    }

    /// App Intents (Siri/Shortcuts) run outside the view hierarchy, so
    /// "open today's workout" leaves a UserDefaults flag here instead of
    /// holding a Binding — this reads and clears it whenever the app
    /// becomes active.
    /// Keeps the watch's offline plan current without the Train tab being
    /// opened. Throttled; skipped while a session is running.
    private func refreshWatchPlan() {
        guard !ActiveSessionStore.hasPendingSession else { return }
        let key = "paya_watch_plan_pushed_at"
        let last = UserDefaults.standard.double(forKey: key)
        guard Date().timeIntervalSince1970 - last > 30 * 60 else { return }
        UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: key)
        // Heavy (loads training history on the main thread): wait until the app
        // has finished launching and the first screen is interactive.
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(8))
            guard !ActiveSessionStore.hasPendingSession else { return }
            let vm = TrainViewModel(appState: appState)
            vm.configure(context: modelContext)
            WatchSessionManager.shared.pushPlan(dayName: vm.selectedDay.name, colorHex: vm.selectedDay.colorHex, exercises: vm.watchPlanPayload())
        }
    }

    private func applyPendingIntentNavigation() {
        let key = PayaIntentNavigation.requestedTabKey
        if UserDefaults.standard.object(forKey: key) != nil {
            let tab = UserDefaults.standard.integer(forKey: key)
            UserDefaults.standard.removeObject(forKey: key)
            selectedTab = tab
        }
        if let route = UserDefaults.standard.string(forKey: "paya_pending_notification_route") {
            UserDefaults.standard.removeObject(forKey: "paya_pending_notification_route")
            // Routes that open a sheet live on Home.
            if route != "home" || selectedTab != 0 { selectedTab = 0 }
            appState.pendingNotificationRoute = route
        }
    }

    private func bootstrapProfiles() {
        let existing = ProfileStore.all(context: modelContext)

        // Fresh device (no profiles, empty legacy name) → onboarding
        if existing.isEmpty && appState.profile.name.isEmpty {
            needsOnboarding = true
            return
        }

        ProfileStore.migrateIfNeeded(context: modelContext, legacy: appState.profile)
        guard let current = ProfileStore.current(context: modelContext) else {
            needsOnboarding = true
            return
        }
        appState.syncFromPersonProfile(current)

        // One-time adoption of pre-Phase-2 data into the migrated profile
        let pid = current.id
        TrainingDayStore.adoptOrphans(to: pid, context: modelContext)
        CustomSessionStore.adoptOrphans(to: pid, context: modelContext)
        UserSupplementStore.adoptOrphans(to: pid, context: modelContext)

        let sessions = FetchDescriptor<TrainingSession>(predicate: #Predicate { $0.profileId == nil })
        for s in (try? modelContext.fetch(sessions)) ?? [] { s.profileId = pid }
        let health = FetchDescriptor<HealthLog>(predicate: #Predicate { $0.profileId == nil })
        for h in (try? modelContext.fetch(health)) ?? [] { h.profileId = pid }
        let nutrition = FetchDescriptor<NutritionLog>(predicate: #Predicate { $0.profileId == nil })
        for n in (try? modelContext.fetch(nutrition)) ?? [] { n.profileId = pid }
        let weights = FetchDescriptor<BodyWeightLog>(predicate: #Predicate { $0.profileId == nil })
        for w in (try? modelContext.fetch(weights)) ?? [] { w.profileId = pid }
        try? modelContext.save()
    }
}


/// Keeps the tab bar full-size on iOS 26+. Older iOS already does this.
private struct KeepTabBarFullSize: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            content.tabBarMinimizeBehavior(.never)
        } else {
            content
        }
    }
}


// MARK: - QA Dec 31: automatic cloud backup

/// Backs up after a workout and when the app goes to the background. Rules: signed in (not guest),
/// the phone's data belongs to this account (no open "different account" question), no workout
/// running, at most one try every 6 hours. Runs as a Task, so the screen is never held up waiting.
enum AutoBackup {
    private static let triedKey = "paya_auto_backup_tried_at"
    private static var backgroundTask: UIBackgroundTaskIdentifier = .invalid

    static func runIfDue(context: ModelContext, sessionActive: Bool, busy: Bool, inBackground: Bool) {
        let client = SupabaseClient.shared
        guard client.authState == .signedIn, client.isSignedIn, let uid = client.userId?.uuidString,
              UserDefaults.standard.string(forKey: "paya_last_signed_in_user") == uid,
              !sessionActive, !ActiveSessionStore.hasPendingSession, !busy, !client.isSyncing else { return }
        let now = Date().timeIntervalSince1970
        guard now - UserDefaults.standard.double(forKey: triedKey) >= 6 * 3600 else { return }
        UserDefaults.standard.set(now, forKey: triedKey)
        // Going to the background: ask iOS for a little time so the upload can finish.
        if inBackground, backgroundTask == .invalid {
            backgroundTask = UIApplication.shared.beginBackgroundTask(withName: "PayaBackup") {
                AutoBackup.endBackgroundTime()
            }
        }
        Task {
            do { try await SyncManager.shared.syncAll(context: context) }
            catch { DebugLog.log("sync", "Auto backup: \(error.localizedDescription)") }
            AutoBackup.endBackgroundTime()
        }
    }

    private static func endBackgroundTime() {
        guard backgroundTask != .invalid else { return }
        UIApplication.shared.endBackgroundTask(backgroundTask)
        backgroundTask = .invalid
    }
}
