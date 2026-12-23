import ActivityKit
import AppIntents
import Foundation
import SwiftData

// MARK: - Dose reminder on the Lock Screen and Dynamic Island (backlog wave 2, item 3)
// A dose that is due shows as a capsule in the Dynamic Island and a card on the Lock Screen
// with one "Take" button. While a workout Live Activity runs, the workout keeps the island
// and the dose waits. iOS only lets the app start a Live Activity while it is open, so the
// card appears the next time Paya is opened after a dose falls due (the existing reminder
// notification still fires on time). The contract is duplicated in PayaWidgets, as with the
// workout activity.

nonisolated struct DoseActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var slotId: String
        var name: String
        var dose: String
        var timeText: String
        var colorHex: String
        var taken: Bool
        var takenAt: Date?
    }
    var kind: String
}

struct TakeDoseIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "Take dose"
    static var isDiscoverable: Bool = false
    @Parameter(title: "Dose") var slotId: String
    init() { self.slotId = "" }
    init(slotId: String) { self.slotId = slotId }

    @MainActor
    func perform() async throws -> some IntentResult {
        let context = ModelContext(SharedModelContainer.shared)
        if let slot = DoseStore.slots(context: context).first(where: { $0.id == slotId && $0.state != .taken }) {
            DoseStore.take(slot, context: context)
            NotificationCenter.default.post(name: .payaDoseTakenFromActivity, object: nil)
        }
        return .result()
    }
}

extension Notification.Name {
    static let payaDoseTakenFromActivity = Notification.Name("payaDoseTakenFromActivity")
}

@MainActor
enum DoseLiveActivity {
    private static var activity: Activity<DoseActivityAttributes>? {
        Activity<DoseActivityAttributes>.activities.first
    }

    /// Shows the due dose, marks it taken, or ends the card. Call on app open and after any take.
    static func refresh(context: ModelContext) {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        let slots = DoseStore.slots(context: context)
        let due = slots.first { $0.state == .due && !$0.time.isEmpty }

        if let current = activity {
            let st = current.content.state
            if let due, due.id == st.slotId { return }
            if !st.taken, slots.first(where: { $0.id == st.slotId })?.state == .taken {
                // Show the tick for a moment, then let iOS remove it.
                var done = st; done.taken = true; done.takenAt = .now
                Task {
                    await current.update(ActivityContent(state: done, staleDate: nil))
                    await current.end(ActivityContent(state: done, staleDate: nil), dismissalPolicy: .after(.now.addingTimeInterval(60)))
                }
                return
            }
            if due == nil || due?.id != st.slotId {
                Task { await current.end(nil, dismissalPolicy: .immediate) }
            }
        }
        // The workout keeps the island while it runs.
        guard let due, !LiveActivityManager.shared.isRunning else { return }
        let state = DoseActivityAttributes.ContentState(slotId: due.id, name: due.name, dose: due.dose,
                                                        timeText: due.when.isWorkout ? due.when.title : due.time,
                                                        colorHex: due.colorHex, taken: false, takenAt: nil)
        _ = try? Activity.request(attributes: DoseActivityAttributes(kind: due.kind.rawValue),
                                  content: ActivityContent(state: state, staleDate: Calendar.current.date(byAdding: .hour, value: 6, to: .now)))
    }
}
