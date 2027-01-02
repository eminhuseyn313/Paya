import Foundation

// MARK: - Condition gate (Jan 2 2027)
// Emin: "yesterday my friend's phone ... it was mentioned that Flare, it was specified for me because I have
// rheumatoid arthritis ... we should consider all such cases in the whole application."
// Paya was first built for Emin (rheumatoid arthritis). Everything condition-specific (flare risk and forecast,
// flare-day logging, joint pain and morning stiffness, pre-flare alerts, condition insights, doctor-report
// wording) now shows only when the person said so. Nothing is removed: turn it on in setup
// ("Add more about me"), Settings > Health profile, or How Paya knows you > "Track pain or a condition".
// Pure Foundation, so tools/persona_logic_test checks it on Linux.
enum ConditionGate {
    nonisolated static let profileKey = "conditionGate.profile_v1"
    nonisolated static let trackKey = "conditionGate.track_v1"
    nonisolated(unsafe) static var defaults: UserDefaults = .standard

    /// The health profile says there is a condition: the inflammatory switch, or any condition picked in
    /// the health journey.
    nonisolated static func profileHasCondition(_ inflammatory: Bool, conditions: [String]) -> Bool {
        inflammatory || !conditions.filter { !$0.isEmpty }.isEmpty
    }

    nonisolated static func rememberProfile(_ on: Bool) { defaults.set(on, forKey: profileKey) }
    nonisolated static func rememberTracking(_ on: Bool) { defaults.set(on, forKey: trackKey) }

    /// The one rule. `profileHasCondition` is the live profile value when known.
    nonisolated static func isOn(profileHasCondition: Bool? = nil) -> Bool {
        let profile = profileHasCondition ?? defaults.bool(forKey: profileKey)
        return profile || defaults.bool(forKey: trackKey)
    }

    /// For code without the app state (background refresh, widgets, engines). Off until the person opts in.
    nonisolated static var isOnNow: Bool { isOn() }
}
