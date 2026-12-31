import AppIntents
import Foundation

// MARK: - Live Activity "Log set" button
// A LiveActivityIntent runs in the APP's process when its button is tapped on the Lock
// Screen / Dynamic Island. The same declaration also lives in PayaWidgets (the widget
// target needs the type to render Button(intent:)). This file is the executing copy;
// it just tells the live Train screen to log the next set so rest-timer, PR and watch
// logic stay in one place (TrainViewModel.logNextSetFromActivity).

extension Notification.Name {
    static let payaLogNextSetFromActivity = Notification.Name("payaLogNextSetFromActivity")
}

struct LogNextSetIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "Log next set"
    static var description = IntentDescription("Marks the current set of your active workout as done.")

    func perform() async throws -> some IntentResult {
        await MainActor.run {
            // QA Dec 31: if the app was killed, the Train screen is not listening yet. The tap is
            // written down first, and the Train screen logs it once it has restored the workout.
            PendingLockScreenSets.add()
            NotificationCenter.default.post(name: .payaLogNextSetFromActivity, object: nil)
        }
        return .result()
    }
}

/// QA Dec 31: Lock Screen "Log set" taps waiting for the Train screen (kept in UserDefaults, so a tap
/// made while the app was killed or opened on Home is not lost). The Train screen takes them all.
enum PendingLockScreenSets {
    private static let key = "paya_pending_lock_screen_sets"

    static func add() {
        var list = (UserDefaults.standard.array(forKey: key) as? [Double]) ?? []
        list.append(Date().timeIntervalSince1970)
        UserDefaults.standard.set(Array(list.suffix(50)), forKey: key)
    }

    /// Removes and returns the waiting taps, oldest first.
    static func takeAll() -> [Date] {
        guard let list = UserDefaults.standard.array(forKey: key) as? [Double], !list.isEmpty else { return [] }
        UserDefaults.standard.removeObject(forKey: key)
        return list.sorted().map { Date(timeIntervalSince1970: $0) }
    }
}
