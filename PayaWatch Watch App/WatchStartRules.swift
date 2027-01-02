import Foundation

/// Jan 2 2027 (Emin: "I started the session in phone, but it doesn't start in Apple Watch... when I click on
/// Start Workout in Apple Watch, it doesn't start. Just same buttons again and again.")
/// The rules that decide when the Watch starts its workout. Pure (no HealthKit, no WatchConnectivity),
/// so tools/watch_logic_test checks them on Linux.
enum WatchStartRules {

    /// What the Watch does after "Start workout · With iPhone", once it knows whether the phone started.
    enum AfterPhoneAsk: Equatable {
        /// The phone started (or was already running) its session: the Watch workout runs linked to it.
        case linkedToPhone
        /// The phone couldn't start (not reachable, Paya closed, not on Train): today's plan runs on the Watch.
        case watchPlan
        /// No plan on the Watch yet: a plain strength workout (heart rate, calories) still starts.
        case watchOnly
    }

    /// Old behaviour: a "no" from the phone only changed a small subtitle and nothing started.
    /// Now every tap ends in a running workout.
    static func afterPhoneAsk(reachable: Bool, phoneReply: String?, hasPlan: Bool) -> AfterPhoneAsk {
        if reachable, phoneReply == "started" { return .linkedToPhone }
        return hasPlan ? .watchPlan : .watchOnly
    }

    /// One start at a time. Phone start used to call start twice within a second (startWatchApp's launch
    /// and the replayed phone context); the second HealthKit session failed and its error switched the
    /// screen back to the start buttons while the first kept running out of sight.
    static func mayStart(workoutActive: Bool, starting: Bool) -> Bool {
        !workoutActive && !starting
    }

    /// The phone says its session is running. Start (or retry) the Watch workout when none is running,
    /// none is starting, the person didn't just end it on the Watch, and the last try is 30 s old or more.
    /// Old rule: only on the first "running" context, so one failed start never came back.
    static func shouldAutoStart(phoneSessionActive: Bool, workoutActive: Bool, starting: Bool,
                                endedOnWatch: Bool, secondsSinceLastTry: TimeInterval?) -> Bool {
        guard phoneSessionActive, !endedOnWatch, mayStart(workoutActive: workoutActive, starting: starting) else { return false }
        guard let s = secondsSinceLastTry else { return true }
        return s >= 30
    }

    /// A Watch-only plan session that has no HealthKit workout behind it (the start failed or the workout
    /// stopped) is stuck: it blocked new starts and made the Watch ignore the phone. Release it.
    static func offlineSessionIsStuck(offlineActive: Bool, workoutActive: Bool, starting: Bool) -> Bool {
        offlineActive && !workoutActive && !starting
    }

    /// Only the failure of the session we are using counts. A second, refused session must not end the first.
    static func failureCounts(failedIsCurrent: Bool) -> Bool { failedIsCurrent }
}
