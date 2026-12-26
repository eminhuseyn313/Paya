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
            NotificationCenter.default.post(name: .payaLogNextSetFromActivity, object: nil)
        }
        return .result()
    }
}
