import Foundation

/// Jan 2 2027 (Emin's pick 12A, "Hide until they work"): promises the app can't keep yet stay out of sight.
/// Pure, tested in tools/persona_logic_test.
nonisolated enum PublicFeatureGate {
    /// "1, 3 and 5 friends unlock Pro" and its reward steps: only while paid Pro is on (today Pro is free for all).
    /// Inviting friends keeps working either way.
    static func showsInviteReward(paidProEnabled: Bool) -> Bool { paidProEnabled }

    /// App blocking needs Apple's Family Controls approval. Until then the rows are called "Workout Focus",
    /// the part that works now; "Block apps" wording only once blocking is approved.
    static func focusRowIsBlocking(familyControlsApproved: Bool) -> Bool { familyControlsApproved }
}
