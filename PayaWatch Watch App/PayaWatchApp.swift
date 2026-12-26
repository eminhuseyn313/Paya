//
//  PayaWatchApp.swift
//  PayaWatch Watch App
//
//  Created by Emin Huseynzade on 20.07.26.
//

import SwiftUI
import HealthKit
import WatchKit
import UserNotifications

/// Receives `HKHealthStore.startWatchApp(with:)` from the iPhone: the system launches this app
/// in the foreground and hands over the workout configuration, so the strength workout (and its
/// continuous heart-rate recording) starts the moment the phone session starts.
final class PayaWatchAppDelegate: NSObject, WKApplicationDelegate, UNUserNotificationCenterDelegate {
    func applicationDidFinishLaunching() {
        UNUserNotificationCenter.current().delegate = self
        StressBreathNudge.shared.start()   // Noop D12: does nothing unless the user turned nudges on
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                                withCompletionHandler completionHandler: @escaping () -> Void) {
        if response.notification.request.content.categoryIdentifier == StressBreathNudge.category {
            if response.actionIdentifier == "later" {
                StressBreathNudge.snooze()
            } else {
                NotificationCenter.default.post(name: StressBreathNudge.openBreathe, object: nil)
            }
        }
        completionHandler()
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        // Only the breathing nudge shows while the app is open; everything else behaves as before.
        completionHandler(notification.request.content.categoryIdentifier == StressBreathNudge.category ? [.banner, .sound] : [])
    }

    func handle(_ workoutConfiguration: HKWorkoutConfiguration) {
        Task { @MainActor in
            WatchConnectivityManager.shared.activate()
            WatchConnectivityManager.shared.startPhoneLaunchedWorkout()
        }
    }
}

@main
struct PayaWatch_Watch_AppApp: App {
    @WKApplicationDelegateAdaptor(PayaWatchAppDelegate.self) private var appDelegate

    var body: some Scene {
        WindowGroup {
            ContentView()
        }
    }
}
