import Foundation
import SwiftData
import UserNotifications

// MARK: - Notification Tap Routing
//
// Every local notification this app schedules now stamps
// content.userInfo["destination"] with a NotificationDestination raw value
// (see NotificationManager, LifestyleReminderScheduler, MilestoneEngine,
// RestTimer, StepMilestoneObserver). Without a UNUserNotificationCenter
// delegate, none of that mattered — tapping ANY system notification just
// launched the app to whatever tab was already showing, with no routing at
// all. This delegate reads that tag on tap and reuses the exact same
// UserDefaults bridge PayaIntentNavigation already built for Siri Shortcuts
// (ContentView's applyPendingIntentNavigation reads the same key), so a
// notification tap now jumps to the right tab the same way "open today's
// workout" does.
//
// Also handles foreground presentation: without willPresent returning a
// non-empty option set, a notification that fires while the app is already
// open is delivered silently — no banner, no sound — which looks
// indistinguishable from the notification just not working.

final class PayaNotificationDelegate: NSObject, UNUserNotificationCenterDelegate {
    static let shared = PayaNotificationDelegate()
    static let didNavigateNotification = Notification.Name("payaNotificationDidNavigate")

    static let hydrationCategoryId = "hydration_actions"
    static let addWater250Action = "add_water_250"
    static let addWater500Action = "add_water_500"
    static let addCoffeeAction = "add_coffee"
    static let addTeaAction = "add_tea"
    static let openDrinksAction = "open_drinks"

    static func registerActionCategories() {
        let add250 = UNNotificationAction(
            identifier: addWater250Action,
            title: NCopy.t("💧 250 ml water", "💧 250 ml su"),
            options: []
        )
        let add500 = UNNotificationAction(
            identifier: addWater500Action,
            title: NCopy.t("💧 500 ml water", "💧 500 ml su"),
            options: []
        )
        let addCoffee = UNNotificationAction(
            identifier: addCoffeeAction,
            title: NCopy.t("☕ Coffee", "☕ Qəhvə"),
            options: []
        )
        let openDrinks = UNNotificationAction(
            identifier: openDrinksAction,
            title: NCopy.t("More drinks", "Başqa içəcəklər"),
            options: [.foreground]
        )
        let hydrationCategory = UNNotificationCategory(
            identifier: hydrationCategoryId,
            actions: [add250, add500, addCoffee, openDrinks],
            intentIdentifiers: [],
            options: []
        )
        UNUserNotificationCenter.current().setNotificationCategories(Set([hydrationCategory, DoseReminders.category, ChallengeAlerts.category] + NCopy.categories))
    }

    static func route(forIdentifier id: String) -> String? {
        if id.hasPrefix("weekly_review") { return "weeklyReview" }
        if id.hasPrefix("preflare_alert_") { return "flare" }
        if id.hasPrefix("recovery_prompt_") { return "recovery" }
        if id.hasPrefix("lifestyle_water") { return "water" }
        if id.hasPrefix("lifestyle_weigh") { return "weight" }
        if id.hasPrefix("lifestyle_meal") { return "food" }
        if id.hasPrefix("daily_briefing_") { return "home" }
        return nil
    }

    private static let destinationToTab: [NotificationDestination: Int] = [
        .home: 0, .train: 1, .nutrition: 2, .health: 3, .progress: 4,
        .settings: 0   // no dedicated tab — Settings is a sheet off Home
    ]

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        // Always show notifications even when app is foregrounded —
        // silencing threads made it look like notifications weren't working.
        completionHandler([.banner, .sound])
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        // Dose reminder buttons ("I took it", "In 10 min"): handled without opening the app.
        if DoseReminders.handle(response, done: completionHandler) { return }
        // Backlog GG 10A: "Clap" / "Start" on the overtake alert.
        if ChallengeAlerts.handle(response, done: completionHandler) { return }
        switch response.actionIdentifier {
        case Self.addWater250Action:
            addWaterInBackground(ml: 250, drinkType: .water)
        case Self.addWater500Action:
            addWaterInBackground(ml: 500, drinkType: .water)
        case Self.addCoffeeAction:
            addWaterInBackground(ml: 250, drinkType: .coffee)
        case Self.openDrinksAction:
            UserDefaults.standard.set(2, forKey: PayaIntentNavigation.requestedTabKey)
        default:
            break
        }

        if let raw = response.notification.request.content.userInfo["destination"] as? String,
           let destination = NotificationDestination(rawValue: raw),
           let tab = Self.destinationToTab[destination] {
            UserDefaults.standard.set(tab, forKey: PayaIntentNavigation.requestedTabKey)
        }
        // Deep-link target, derived from the request identifier, so a tap opens the
        // specific screen (weekly review, water sheet, flare detail…) and not just a tab.
        if let route = Self.route(forIdentifier: response.notification.request.identifier) {
            UserDefaults.standard.set(route, forKey: "paya_pending_notification_route")
        }
        DispatchQueue.main.async {
            NotificationCenter.default.post(name: Self.didNavigateNotification, object: nil)
        }
        completionHandler()
    }

    private func addWaterInBackground(ml: Int, drinkType: DrinkType) {
        Task { @MainActor in
            let context = ModelContext(SharedModelContainer.shared)
            WaterStore.addWater(ml, drinkType: drinkType, context: context)
        }
    }
}
