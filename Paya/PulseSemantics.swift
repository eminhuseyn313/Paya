import SwiftUI

// MARK: - Shared meaning of numbers (10_DECISIONS section C, B.1, F.1)
//
// One place that turns a score into a word, a colour and an icon.
// No card keeps its own thresholds. The watch and widgets cannot import this file:
// they copy the same switch with the comment "mirror of Paya/PulseSemantics.swift".
//
// Pure logic lives in the first half so it can be tested without UIKit.

enum PulseMetric { case sleep, recovery, effort, bodyStress, load }

struct PulseState {
    let label: String      // already passed through Tr.t
    let color: Color       // fills, dots, rings (recovery ring), icons
    let textColor: Color   // for the label TEXT on tint (text-on-tint variant)
    let icon: String       // SF Symbol, always shown with the word
    let sentence: String?  // one plain sentence, nil if none
}

extension Pulse {
    /// THE only place that turns a number into a word, colour and icon.
    /// value: sleep 0-100, recovery 0-100, effort 0-100 (use effortChip for the plan range),
    /// bodyStress 0-100, load = ACWR ratio.
    static func state(_ metric: PulseMetric, _ value: Double) -> PulseState {
        switch metric {
        case .sleep:
            switch value {
            case 85...: return PulseState(label: Tr.t("Great"), color: positive, textColor: positive, icon: "checkmark.circle.fill", sentence: Tr.t("Slept well. Train as planned."))
            case 70..<85: return PulseState(label: Tr.t("Good"), color: recovery, textColor: recovery, icon: "checkmark.circle", sentence: Tr.t("A decent night."))
            case 50..<70: return PulseState(label: Tr.t("Fair"), color: warning, textColor: warning, icon: "minus.circle", sentence: Tr.t("A bit short. A steady day works."))
            default: return PulseState(label: Tr.t("Short"), color: hydration, textColor: hydrationText, icon: "moon.zzz", sentence: Tr.t("Short night. Consider a lighter session and an earlier night."))
            }
        case .recovery:
            switch value {
            case 80...: return PulseState(label: Tr.t("Ready"), color: positive, textColor: positive, icon: "checkmark.circle.fill", sentence: Tr.t("Ready to train. Go with your plan."))
            case 60..<80: return PulseState(label: Tr.t("Good"), color: recovery, textColor: recovery, icon: "checkmark.circle", sentence: Tr.t("Good to go. Train as planned."))
            case 40..<60: return PulseState(label: Tr.t("Take it easier"), color: warning, textColor: warning, icon: "arrow.down.right.circle", sentence: Tr.t("Take it a bit easier today."))
            default: return PulseState(label: Tr.t("Low"), color: hydration, textColor: hydrationText, icon: "moon.zzz", sentence: Tr.t("Easy day suggested. Rest is part of training."))
            }
        case .effort:
            return PulseState(label: Tr.t("Effort"), color: energy, textColor: energyText, icon: "bolt.fill", sentence: nil)
        case .bodyStress:
            switch value {
            case ..<35: return PulseState(label: Tr.t("Calm"), color: recovery, textColor: recovery, icon: "leaf", sentence: nil)
            case 35..<65: return PulseState(label: Tr.t("Normal"), color: textSecondary, textColor: textSecondary, icon: "circle", sentence: nil)
            default: return PulseState(label: Tr.t("Elevated"), color: warning, textColor: warning, icon: "arrow.up.circle", sentence: Tr.t("Take it easy, breathe, sleep well."))
            }
        case .load:
            switch value {
            case ..<0.8: return PulseState(label: Tr.t("Light"), color: hydration, textColor: hydrationText, icon: "arrow.down.circle", sentence: Tr.t("Room to do a bit more if you feel good."))
            case 0.8..<1.3: return PulseState(label: Tr.t("Steady"), color: positive, textColor: positive, icon: "checkmark.circle", sentence: Tr.t("Your load is building steadily. Keep going."))
            case 1.3..<1.5: return PulseState(label: Tr.t("Building fast"), color: warning, textColor: warning, icon: "arrow.up.circle", sentence: Tr.t("Load is building fast. Consider an easier day."))
            default: return PulseState(label: Tr.t("Big jump"), color: warning, textColor: warning, icon: "exclamationmark.triangle", sentence: Tr.t("That is a big jump this week. Consider a lighter week."))
            }
        }
    }

    /// Convenience: colour only.
    static func scoreTint(_ metric: PulseMetric, _ value: Double) -> Color { state(metric, value).color }

    /// Effort vs today's plan. plan = Pulse.effortPlan(recovery:acwr:)
    static func effortChip(effort: Double, plan: (word: String, low: Int, high: Int)) -> PulseState {
        if effort > Double(plan.high) { return PulseState(label: Tr.t("Above today's plan"), color: warning, textColor: warning, icon: "arrow.up.circle", sentence: nil) }
        if effort >= Double(plan.low) { return PulseState(label: Tr.t("On plan"), color: positive, textColor: positive, icon: "checkmark.circle.fill", sentence: nil) }
        return PulseState(label: Tr.t("Room for more"), color: textSecondary, textColor: textSecondary, icon: "circle", sentence: nil)
    }

    /// Today's plan words + range. Drops one band when ACWR > 1.3. Top is always 70.
    static func effortPlan(recovery: Double, acwr: Double?) -> (word: String, low: Int, high: Int) {
        var band = recovery >= 60 ? 0 : (recovery >= 40 ? 1 : 2)
        if let a = acwr, a > 1.3 { band = min(2, band + 1) }
        switch band {
        case 0:  return (Tr.t("steady"), 40, 70)
        case 1:  return (Tr.t("easy"), 25, 55)
        default: return (Tr.t("light"), 0, 30)
        }
    }

    /// Helper for text on tint: the lighter "Text" variant for ai/energy/vitals/hydration/critical,
    /// every other colour unchanged.
    static func text(on c: Color) -> Color {
        if c == ai { return aiText }; if c == energy { return energyText }; if c == vitals { return vitalsText }
        if c == hydration { return hydrationText }; if c == critical { return criticalText }
        return c
    }

    // MARK: Sleep score (B.1). The ONE copy. Cards and the Home hero both call this.

    /// Sleep score 0-100 (whole number, no "%"). Duration is worth 80 points (7-9 h is full).
    /// Deep and REM stages are worth 10 points each. Without stages (or under 4 h of sleep)
    /// the score is duration only and capped at 90: show the caption "Based on sleep time only".
    /// hours = total sleep in hours. deepPct / remPct = share of total sleep, 0-100 (nil if unknown).
    static func sleepScore(hours h: Double, deepPct: Double? = nil, remPct: Double? = nil) -> Int {
        guard h > 0 else { return 0 }
        let durPct: Double
        if h >= 7 && h <= 9 { durPct = 100 }
        else if h < 7 { durPct = max(0, 100 - 25 * (7 - h)) }
        else { durPct = max(0, 100 - 10 * (h - 9)) }
        if let d = deepPct, let r = remPct, h >= 4 {
            let durPts = 0.8 * durPct
            let deepPts = 10 * min(1, max(0, (d - 5) / (13 - 5)))
            let remPts = 10 * min(1, max(0, (r - 8) / (18 - 8)))
            return Int((durPts + deepPts + remPts).rounded())
        }
        return Int(min(90, durPct * 0.9).rounded())
    }

    /// True when `sleepScore` had no stage data (caller shows "Based on sleep time only").
    static func sleepScoreIsDurationOnly(hours h: Double, deepPct: Double?, remPct: Double?) -> Bool {
        !(deepPct != nil && remPct != nil && h >= 4)
    }

    // MARK: Positive framing (F.1 #9)

    /// "+12%" for a gain, nil for a loss or no change, so callers cannot lead with a negative number.
    /// Usage: `if let t = Pulse.positiveDelta(pct) { Text(t) }`
    static func positiveDelta(_ v: Double) -> String? {
        guard v.isFinite, v > 0 else { return nil }
        let r = Int(v.rounded())
        guard r > 0 else { return nil }
        return "+\(r)%"
    }
}

// MARK: - Haptic map (F.1 #6). One helper; `warning` only for errors.

enum PulseHaptics {
    /// Light tap: buttons, toggles.
    static func tap() { Haptics.light() }
    /// Selection change: pickers, steppers.
    static func select() { Haptics.select() }
    /// Done: set logged, workout saved, goal reached.
    static func success() { Haptics.success() }
    /// Errors only.
    static func warning() { Haptics.warning() }
}

// MARK: - Live numbers (F.1 #2)

extension View {
    /// Rolling-digit transition for live numbers (timer, set values, ring numbers).
    /// Skipped when Reduce Motion is on.
    @ViewBuilder
    func pulseNumericTransition() -> some View {
        if UIAccessibility.isReduceMotionEnabled {
            self
        } else {
            self.contentTransition(.numericText())
        }
    }
}
