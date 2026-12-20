import Foundation

// MARK: - Data source switches (Fitbit data arrives through Apple Health, tagged by source)

enum SourcePrefs {
    /// Apple Health switch from setup / "How Paya knows you". On before setup, so nobody loses data by upgrading.
    /// When off, nothing is read from Health and every card that needs it shows less.
    static var appleHealthOn: Bool {
        guard AdaptiveStore.personaName.isEmpty, let p = AdaptiveStore.loadReal(), p.setupDone else { return true }
        return p.appleHealth
    }

    /// A source is on unless the person turned it off in setup or "How Paya knows you".
    /// Before setup nothing is excluded, so nobody loses data by upgrading.
    static func isOn(_ source: BiometricSource) -> Bool {
        guard source == .fitbit, let p = AdaptiveStore.loadReal(), p.setupDone else { return true }
        return p.fitbit
    }
}

extension AdaptiveStore {
    /// Flare tracking is opt-in. When it is off, the flare chip, the pain input and the flare
    /// reason in today's call stay hidden, unless the person has flagged a flare day themselves.
    static func flareAllowed(isFlareDay: Bool) -> Bool {
        if isFlareDay { return true }
        guard let p = current(), p.setupDone else { return true }   // before setup: unchanged
        return p.trackFlare
    }
}
