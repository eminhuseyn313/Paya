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


// MARK: - S10 (Dec 24 sweep): pick Apple Watch, iPhone, Fitbit… per number

extension SourcePrefs {
    /// The numbers a person can pin to one device.
    static let pickable: [BiometricType] = [.steps, .restingHR, .hrv, .activeEnergy, .weight]

    private static func key(_ t: BiometricType) -> String { "source_pick_v1_\(t.rawValue)" }

    /// nil = automatic (every device, as before).
    static func preferred(_ t: BiometricType) -> BiometricSource? {
        UserDefaults.standard.string(forKey: key(t)).flatMap(BiometricSource.init(rawValue:))
    }
    static func setPreferred(_ s: BiometricSource?, for t: BiometricType) {
        if let s { UserDefaults.standard.set(s.rawValue, forKey: key(t)) } else { UserDefaults.standard.removeObject(forKey: key(t)) }
    }

    /// Keeps only the chosen device's samples, but never empties a number: if that device sent nothing, all stay.
    static func pick(_ xs: [BiometricSample], _ t: BiometricType) -> [BiometricSample] {
        guard let p = preferred(t) else { return xs }
        let only = xs.filter { $0.source == p }
        return only.isEmpty ? xs : only
    }
}
