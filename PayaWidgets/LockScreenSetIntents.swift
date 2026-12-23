import AppIntents
import Foundation

// MARK: - Lock Screen / Dynamic Island set controls (backlog wave 1, item 2 · approved by Emin Dec 23)
// Widget-side declaration. Execution happens in the app (Paya/LockScreenSetIntents.swift);
// this copy exists so Button(intent:) compiles. Kept identical to the app copy.

extension Notification.Name {
    static let payaLockAdjustLoad = Notification.Name("payaLockAdjustLoad")
    static let payaLockAdjustReps = Notification.Name("payaLockAdjustReps")
    static let payaLockAddRest = Notification.Name("payaLockAddRest")
    static let payaLockSkipRest = Notification.Name("payaLockSkipRest")
}

struct AdjustSetLoadIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "Change set weight"
    static var isDiscoverable: Bool = false
    @Parameter(title: "Steps") var steps: Int
    init() { self.steps = 1 }
    init(steps: Int) { self.steps = steps }
    func perform() async throws -> some IntentResult {
        let s = steps
        await MainActor.run { NotificationCenter.default.post(name: .payaLockAdjustLoad, object: nil, userInfo: ["steps": s]) }
        return .result()
    }
}

struct AdjustSetRepsIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "Change set reps"
    static var isDiscoverable: Bool = false
    @Parameter(title: "Change") var delta: Int
    init() { self.delta = 1 }
    init(delta: Int) { self.delta = delta }
    func perform() async throws -> some IntentResult {
        let d = delta
        await MainActor.run { NotificationCenter.default.post(name: .payaLockAdjustReps, object: nil, userInfo: ["delta": d]) }
        return .result()
    }
}

struct AddRestTimeIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "Add rest time"
    static var isDiscoverable: Bool = false
    @Parameter(title: "Seconds") var seconds: Int
    init() { self.seconds = 15 }
    init(seconds: Int) { self.seconds = seconds }
    func perform() async throws -> some IntentResult {
        let s = seconds
        await MainActor.run { NotificationCenter.default.post(name: .payaLockAddRest, object: nil, userInfo: ["seconds": s]) }
        return .result()
    }
}

struct SkipRestIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "Skip rest"
    static var isDiscoverable: Bool = false
    func perform() async throws -> some IntentResult {
        await MainActor.run { NotificationCenter.default.post(name: .payaLockSkipRest, object: nil) }
        return .result()
    }
}
