import ActivityKit
import Foundation

// MARK: - Live Activity Manager
//
// Drives the Lock Screen / Dynamic Island tracker during an active training
// session — current exercise, set progress, and rest timer, glanceable
// without unlocking into the app. Mirrors WatchSessionManager's
// push-a-snapshot pattern: TrainViewModel already computes exactly this
// data for the watch app on every state change, so this just forwards the
// same information to ActivityKit.

@MainActor
final class LiveActivityManager {
    static let shared = LiveActivityManager()

    private var activity: Activity<PayaSessionActivityAttributes>?

    var isRunning: Bool { activity != nil }

    private init() {}

    func start(sessionLabel: String, colorHex: String, initialState: PayaSessionActivityAttributes.ContentState) {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        // After a failed request, wait 30 s before trying again (updates used to retry it every time).
        if let t = lastFailure, Date().timeIntervalSince(t) < 30 { return }
        end()

        let attributes = PayaSessionActivityAttributes(sessionLabel: sessionLabel, colorHex: colorHex)
        do {
            activity = try Activity.request(
                attributes: attributes,
                content: .init(state: initialState, staleDate: nil)
            )
        } catch {
            activity = nil
            lastFailure = .now
        }
    }

    func update(_ state: PayaSessionActivityAttributes.ContentState) {
        guard let activity else { return }
        // One update at a time, in order: separate Tasks could finish out of order and leave an
        // old rest time or set on the lock screen.
        let previous = pendingUpdate
        pendingUpdate = Task {
            await previous?.value
            guard !Task.isCancelled else { return }   // Dec 27: ended meanwhile
            await activity.update(.init(state: state, staleDate: nil))
        }
    }

    private var pendingUpdate: Task<Void, Never>?
    private var lastFailure: Date?

    /// Dec 27 (Emin: "I cancelled session but in lock screen it shows it"): only the activity this run of the
    /// app started was ended. One left over from before the app was closed (or a second one started after a
    /// restart) stayed on the lock screen. Now every Paya workout activity is ended, and a queued update is dropped.
    func end() {
        pendingUpdate?.cancel()
        pendingUpdate = nil
        let mine = activity
        self.activity = nil
        // Dec 30 (Emin at the gym: "lock screen set management is not here at all"): the list of activities
        // to end is taken NOW. It used to be read inside the Task, which ran after start() had already
        // requested the new workout activity, so the brand-new lock screen card was ended at once.
        let leftovers = Activity<PayaSessionActivityAttributes>.activities.filter { $0.id != mine?.id }
        guard mine != nil || !leftovers.isEmpty else { return }
        Task {
            if let mine {
                await mine.end(.init(state: mine.content.state, staleDate: nil), dismissalPolicy: .immediate)
            }
            for a in leftovers {
                await a.end(nil, dismissalPolicy: .immediate)
            }
        }
    }

    /// At launch: no workout to resume means any workout activity on the lock screen is left over. End it.
    func endLeftoversIfNoSession() {
        guard !ActiveSessionStore.hasPendingSession, activity == nil else { return }
        guard !Activity<PayaSessionActivityAttributes>.activities.isEmpty else { return }
        end()
    }
}
