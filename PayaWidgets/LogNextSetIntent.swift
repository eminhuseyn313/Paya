import AppIntents
import Foundation

// Widget-side declaration of the Live Activity button intent. Execution happens in the
// app (see Paya/LogNextSetIntent.swift); this copy exists so Button(intent:) can compile.
// Kept deliberately identical — same cross-target duplication convention as the
// activity attributes.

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
