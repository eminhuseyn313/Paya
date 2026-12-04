//
//  PayaWatchApp.swift
//  PayaWatch Watch App
//
//  Created by Emin Huseynzade on 20.07.26.
//

import SwiftUI
import HealthKit
import WatchKit

/// Receives `HKHealthStore.startWatchApp(with:)` from the iPhone: the system launches this app
/// in the foreground and hands over the workout configuration, so the strength workout (and its
/// continuous heart-rate recording) starts the moment the phone session starts.
final class PayaWatchAppDelegate: NSObject, WKApplicationDelegate {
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
