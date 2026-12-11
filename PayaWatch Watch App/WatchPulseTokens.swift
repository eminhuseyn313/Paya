import SwiftUI

// Pulse design tokens for watchOS. Mirror of the phone's design system
// (Paya/PulseDesignSystem.swift, Paya/PulseSemantics.swift), because the watch
// target does not see the iOS app's types. Decisions: docs/design/10_DECISIONS.md.
// Keep the values below in step with the phone.

enum WatchPulse {
    static let canvas = Color(red: 0.04, green: 0.055, blue: 0.1)
    static let surface = Color(red: 0.08, green: 0.095, blue: 0.14)
    static let surfaceElevated = Color(red: 0.12, green: 0.135, blue: 0.18)

    // Text. Nothing readable goes below tertiary (62%).
    static let textPrimary = Color.white
    static let textSecondary = Color.white.opacity(0.78)
    static let textTertiary = Color.white.opacity(0.62)
    /// Disabled / decoration only. Never use for information.
    static let textDisabled = Color.white.opacity(0.40)

    // Fills, rings, icons (same hex as the phone).
    static let positive = Color(hex: "4AE68A")
    static let warning = Color(hex: "FFB547")
    /// Hard errors, delete, user-entered symptoms ONLY. Never for a wellness score.
    static let critical = Color(hex: "FF5A5A")
    static let energy = Color(hex: "FF6B3D")
    static let hydration = Color(hex: "4A9BFF")
    static let vitals = Color(hex: "FF5A8A")
    static let recovery = Color(hex: "3DD6C8")
    static let ai = Color(hex: "8B7BF7")

    // Lighter variants for TEXT that names a metric (7:1 on a 12% tint).
    static let aiText = Color(hex: "B8AEFF")
    static let energyText = Color(hex: "FF8A63")
    static let vitalsText = Color(hex: "FF7FA5")
    static let hydrationText = Color(hex: "78B4FF")
    static let criticalText = Color(hex: "FF8080")
    /// Text on a solid bright fill (buttons, chips).
    static let onFill = Color(hex: "0A0E1A")

    /// Text colour to use when `c` is a fill colour and the text sits on a tint of it.
    static func text(on c: Color) -> Color {
        if c == ai { return aiText }
        if c == energy { return energyText }
        if c == vitals { return vitalsText }
        if c == hydration { return hydrationText }
        if c == critical { return criticalText }
        return c
    }
}

// MARK: - Type scale (mirror of PulseType; floor is 13pt, nothing smaller)

enum WatchType {
    case numeral, title, headline, body, bodySm, caption, label, micro
}

extension Font {
    /// Size-based entry point. Safety net: floor 13pt; under 15pt the weight is at least semibold;
    /// 15-16pt at least medium. Dynamic Type aware, capped tightly so the small display holds.
    static func pulse(size rawSize: CGFloat, weight rawWeight: Font.Weight = .regular, design: Font.Design = .default) -> Font {
        let size = max(rawSize, 13)
        var weight = rawWeight
        let light: [Font.Weight] = [.ultraLight, .thin, .light, .regular]
        if size < 15, light.contains(weight) || weight == .medium { weight = .semibold }
        else if size < 17, light.contains(weight) { weight = .medium }
        let scaled = UIFontMetrics(forTextStyle: size >= 24 ? .title2 : .footnote).scaledValue(for: size)
        let cap: CGFloat = size >= 30 ? 1.1 : 1.25
        return .system(size: min(scaled, size * cap), weight: weight, design: design)
    }

    /// Named tokens, same names as the phone's `Font.pulse(_ t: PulseType)`.
    static func pulse(_ t: WatchType) -> Font {
        switch t {
        case .title:    return pulse(size: 28, weight: .bold, design: .rounded)
        case .numeral:  return pulse(size: 22, weight: .bold, design: .rounded).monospacedDigit()
        case .headline: return pulse(size: 20, weight: .semibold)
        case .body:     return pulse(size: 17, weight: .regular)
        case .bodySm:   return pulse(size: 15, weight: .medium)
        case .caption, .label, .micro: return pulse(size: 13, weight: .semibold)
        }
    }
}

// MARK: - Shared state (mirror of Paya/PulseSemantics.swift: bands, words, hex, icon)
// The word, colour and icon are always shown together. Colour is never the only signal.
// No red for any wellness state.

struct WatchState {
    let label: String
    let color: Color       // fills, rings, icons
    let textColor: Color   // label text on a tint
    let icon: String       // SF Symbol
    let sentence: String?

    /// Recovery 0-100. 80+ Ready, 60-79 Good, 40-59 Take it easier, 0-39 Low.
    static func recovery(_ value: Double) -> WatchState {
        switch value {
        case 80...:
            return WatchState(label: String(localized: "Ready"), color: WatchPulse.positive, textColor: WatchPulse.positive, icon: "checkmark.circle.fill", sentence: String(localized: "Ready to train. Go with your plan."))
        case 60..<80:
            return WatchState(label: String(localized: "Good"), color: WatchPulse.recovery, textColor: WatchPulse.recovery, icon: "checkmark.circle", sentence: String(localized: "Good to go. Train as planned."))
        case 40..<60:
            return WatchState(label: String(localized: "Take it easier"), color: WatchPulse.warning, textColor: WatchPulse.warning, icon: "arrow.down.right.circle", sentence: String(localized: "Take it a bit easier today."))
        default:
            return WatchState(label: String(localized: "Low"), color: WatchPulse.hydration, textColor: WatchPulse.hydrationText, icon: "moon.zzz", sentence: String(localized: "Easy day suggested. Rest is part of training."))
        }
    }

    /// Sleep 0-100. 85+ Great, 70-84 Good, 50-69 Fair, below Short.
    static func sleep(_ value: Double) -> WatchState {
        switch value {
        case 85...:
            return WatchState(label: String(localized: "Great"), color: WatchPulse.positive, textColor: WatchPulse.positive, icon: "checkmark.circle.fill", sentence: nil)
        case 70..<85:
            return WatchState(label: String(localized: "Good"), color: WatchPulse.recovery, textColor: WatchPulse.recovery, icon: "checkmark.circle", sentence: nil)
        case 50..<70:
            return WatchState(label: String(localized: "Fair"), color: WatchPulse.warning, textColor: WatchPulse.warning, icon: "minus.circle", sentence: nil)
        default:
            return WatchState(label: String(localized: "Short"), color: WatchPulse.hydration, textColor: WatchPulse.hydrationText, icon: "moon.zzz", sentence: nil)
        }
    }

    /// Words for the old engine band names the phone may still send. Used only when no score is at hand.
    static func recoveryScore(forLegacyBand band: String?) -> Double? {
        switch band?.lowercased() {
        case "primed", "ready": return 85
        case "steady", "good": return 70
        case "caution", "go easier", "take it easier": return 50
        case "recover", "recovery", "low": return 20
        default: return nil
        }
    }
}
