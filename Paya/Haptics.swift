import UIKit

/// One place for every haptic in the app, so the feel is consistent and a single
/// switch (Settings → Haptics) can turn them all off. Generators are kept alive and
/// prepared so the first tap after a pause isn't late.
enum Haptics {
    private static let lightGen = UIImpactFeedbackGenerator(style: .light)
    private static let mediumGen = UIImpactFeedbackGenerator(style: .medium)
    private static let heavyGen = UIImpactFeedbackGenerator(style: .heavy)
    private static let softGen = UIImpactFeedbackGenerator(style: .soft)
    private static let rigidGen = UIImpactFeedbackGenerator(style: .rigid)
    private static let selectionGen = UISelectionFeedbackGenerator()
    private static let notifyGen = UINotificationFeedbackGenerator()

    static var isEnabled: Bool {
        UserDefaults.standard.object(forKey: "hapticsEnabled") as? Bool ?? true
    }

    static func light() { guard isEnabled else { return }; lightGen.impactOccurred() }
    static func medium() { guard isEnabled else { return }; mediumGen.impactOccurred() }
    static func heavy() { guard isEnabled else { return }; heavyGen.impactOccurred() }
    static func soft() { guard isEnabled else { return }; softGen.impactOccurred() }
    static func rigid() { guard isEnabled else { return }; rigidGen.impactOccurred() }
    static func select() { guard isEnabled else { return }; selectionGen.selectionChanged() }
    static func success() { guard isEnabled else { return }; notifyGen.notificationOccurred(.success) }
    static func warning() { guard isEnabled else { return }; notifyGen.notificationOccurred(.warning) }
    static func error() { guard isEnabled else { return }; notifyGen.notificationOccurred(.error) }

    /// Call when a screen with rapid taps appears (e.g. an active workout).
    static func prepare() {
        guard isEnabled else { return }
        lightGen.prepare(); mediumGen.prepare(); notifyGen.prepare()
    }
}
