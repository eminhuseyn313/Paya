import SwiftUI
import SwiftData
import UserNotifications

@main
struct PayaApp: App {

    @State private var appState = AppState()
    /// In-app language choice ("system" follows the phone). Applied live through the
    /// SwiftUI locale; also written to AppleLanguages so system-rendered text follows
    /// after the next launch.
    @AppStorage("paya_language") private var language = "system"

    init() {
        // UI tests only (launch argument -PayaUITest; never set for real users): fresh state, fake Health.
        UITestMode.resetIfAsked()
        UITestMode.prepareHealth()
        UITestMode.scheduleFakeSyncIfAsked()
        UITestMode.scheduleLockTapsIfAsked()
        HealthMonitor.start()   // crash and freeze black box (see HealthMonitor.swift)
        // Set before launch finishes, so a notification button pressed while Paya is closed
        // (dose "I took it", water) reaches the delegate when iOS wakes the app in the background.
        UNUserNotificationCenter.current().delegate = PayaNotificationDelegate.shared
        // Backlog U6: region entry for the gym can wake the app while closed; the delegate must exist.
        GymArrival.shared.wake()
        // Owner Dec 25: new HRV / resting HR / sleep in Apple Health refreshes today's Hazırlıq in the
        // background. Registered here (not in .task) so a background wake also has the observers.
        ReadinessPrecompute.startObserving()
        // Backlog NC (Dec 26): new sleep and workouts in Apple Health wake Paya so notifications fit what you do.
        NotificationEvents.startObserving()
        // QA Dec 31: start the Watch link at launch, not only when the first screen appears, so a set
        // or check-in sent while iOS wakes Paya in the background is not missed. Safe to call twice
        // (ContentView calls it again): it only sets the delegate and activates the same WCSession.
        WatchSessionManager.shared.activate()
        // Emin Dec 25: Turkish and Russian removed. Anyone who had picked them goes back to the phone's language
        // (Azerbaijani if the phone is Azerbaijani, otherwise English).
        let d = UserDefaults.standard
        if let l = d.string(forKey: "paya_language"), l == "tr" || l == "ru" {
            d.set("system", forKey: "paya_language")
            d.removeObject(forKey: "AppleLanguages")
        }
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                // Jan 1 2027: after switching language in Settings, cards kept the old language until a restart
                // (SwiftUI skips cards whose inputs didn't change). A new id rebuilds every screen in the new language.
                .id(language)
                .environment(appState)
                .environment(\.locale, (language == "en" || language == "az") ? Locale(identifier: language) : Locale.autoupdatingCurrent)
                // simultaneousGesture (not onTapGesture): a window-level tap
                // recognizer competed with UIKit-backed controls such as the
                // Sign in with Apple button and intermittently swallowed taps.
                .simultaneousGesture(
                    TapGesture().onEnded {
                        UIApplication.shared.sendAction(
                            #selector(UIResponder.resignFirstResponder),
                            to: nil, from: nil, for: nil
                        )
                    }
                )
                .noopLiftImportHandler()   // Noop D13: Hevy / Strong CSV shared to Paya (file URLs only)
                .wave3LinkHandler()        // backlog wave 3: partner sets + friend's plan links
                .doseLifecycle()           // backlog wave 2: dose card, Lock Screen widget and dose reminders on time
                .nfcExerciseSheet()        // N16: a tapped machine sticker opens that exercise
                // The three handlers above present sheets of their own: give those sheets the same
                // AppState and language as the app (they sit outside ContentView's environment).
                .environment(appState)
                .environment(\.locale, language == "system" ? Locale.autoupdatingCurrent : Locale(identifier: language))
                .onOpenURL { url in
                    if NFCInbox.receive(url) { return }          // N16: paya://nfc/exercise sticker taps
                    if CrewInviteInbox.receive(url) { return }   // backlog wave 1: paya://crew/join invite links
                    if Wave3Inbox.receive(url) { return }        // backlog wave 3: paya://partner and paya://plan links
                    // Supabase auth callback: paya://auth/callback#access_token=...
                    if url.scheme == "paya" && url.host == "auth" {
                        Task {
                            await SupabaseClient.shared.handleAuthCallback(url: url)
                        }
                    }
                }
                .task {
                    UNUserNotificationCenter.current().delegate = PayaNotificationDelegate.shared
                    PayaNotificationDelegate.registerActionCategories()
                    // Re-schedule training reminders on every launch so they persist
                    // across app updates and settings changes.
                    // Never show the system permission prompt at launch — the user
                    // hasn't seen any value yet. It's requested after their first
                    // finished workout (or from Settings). Here we only re-schedule
                    // if they've already answered.
                    let notifStatus = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
                    if appState.profile.reminderEnabled, notifStatus != .notDetermined {
                        await NotificationManager.shared.scheduleTrainingReminders(
                            at: appState.profile.reminderTime,
                            profile: appState.profile,
                            context: ModelContext(SharedModelContainer.shared)
                        )
                        await NotificationManager.shared.scheduleWeeklyReview(profile: appState.profile)
                    }
                    if notifStatus != .notDetermined {
                        await NotificationManager.shared.scheduleMonthlyRecap(
                            profile: appState.profile,
                            context: ModelContext(SharedModelContainer.shared)
                        )
                    }
                    // Morning Brief: start listening for new sleep in Apple Health (does nothing while off).
                    MorningBrief.shared.startObserving()
                    ReadinessPrecompute.liveAppState = appState
                    ReadinessPrecompute.scheduleNext()
                    StepMilestoneObserver.start()
                    InactivityNudge.startObserving()

                    // Check momentum streak badges
                    MomentumEngine.grantBadges(context: ModelContext(SharedModelContainer.shared))

                    // StoreKit: load product, verify entitlements, listen for updates
                    await PurchaseManager.shared.configure()
                }
        }
        .modelContainer(SharedModelContainer.shared)
        // Owner Dec 25: iOS wakes Paya about hourly to have today's Hazırlıq ready before the app opens.
        .backgroundTask(.appRefresh(ReadinessPrecompute.taskID)) {
            await ReadinessPrecompute.backgroundRefresh()
        }
    }
}
