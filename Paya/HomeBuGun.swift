import SwiftUI

// "Bu gün" home pieces: three status rows and the quick-log row.
// Everything here reads numbers passed in by the Home screen (one source per number).

/// One status line: icon tile, title, sub-line, trailing chip.
struct PStatusRow: View {
    let icon: String
    let tint: Color
    let title: String
    let sub: String
    var chip: String? = nil
    var chipGood: Bool = true
    /// nil = purely informational row: no chevron, not tappable.
    var action: (() -> Void)? = nil

    var body: some View {
        if let action { Button(action: action) { content }.buttonStyle(.plain) } else { content }
    }

    private var content: some View {
            HStack(spacing: 12) {
                Image(systemName: icon)
                    .font(.pulse(size: 17, weight: .semibold))
                    .foregroundColor(tint)
                    .frame(width: 40, height: 40)
                    .background(Pulse.surfaceFallback)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: title)
                        .font(.pulse(size: 16, weight: .semibold))
                        .foregroundColor(Pulse.textPrimary)
                        .lineLimit(1).minimumScaleFactor(0.8)
                    Text(verbatim: sub)
                        .font(.pulse(size: 13))
                        .foregroundColor(Pulse.textSecondary)
                        .lineLimit(2)
                }
                Spacer(minLength: 0)
                if let chip {
                    Text(verbatim: chip)
                        .font(.pulse(size: 13, weight: .semibold))
                        .foregroundColor(chipGood ? Pulse.positive : Pulse.warning)
                        .padding(.horizontal, 10).padding(.vertical, 4)
                        .background((chipGood ? Pulse.positive : Pulse.warning).opacity(0.14))
                        .clipShape(Capsule())
                } else if action != nil {
                    Image(systemName: "chevron.right")
                        .font(.pulse(size: 13, weight: .bold))
                        .foregroundColor(Pulse.textTertiary)
                }
            }
            .frame(minHeight: 56)
            .contentShape(Rectangle())
    }
}

/// Sleep, protein and steps in one card.
struct HomeStatusRows: View {
    let sleepHours: Double?
    let sleepNormalHours: Double?
    let protein: Double
    let proteinTarget: Double
    let caloriesLeft: Int?
    let steps: Int?
    let stepsNormal: Int?
    var onSleep: () -> Void = {}
    var onFood: () -> Void = {}
    var onSteps: () -> Void = {}

    private func spaced(_ n: Int) -> String {
        let f = NumberFormatter()
        f.numberStyle = .decimal
        f.groupingSeparator = " "
        f.usesGroupingSeparator = true
        return f.string(from: NSNumber(value: n)) ?? "\(n)"
    }

    private var sleepTitle: String {
        guard let h = sleepHours, h > 0 else { return Tr.t("No sleep data yet") }
        return Tr.f("%@ sleep", DurationText.hm(h))
    }
    private var sleepSub: String {
        guard let h = sleepHours, h > 0 else { return Tr.t("Wear your watch tonight") }
        if let n = sleepNormalHours, n > 0 {
            let d = h - n
            if abs(d) < 0.25 { return Tr.t("Same as your week average") }
            return d > 0 ? Tr.f("%@ more than your week average", DurationText.hm(d))
                         : Tr.f("%@ less than your week average", DurationText.hm(-d))
        }
        return Tr.t("Last night")
    }

    var body: some View {
        VStack(spacing: 0) {
            PStatusRow(icon: "moon.stars.fill", tint: Pulse.recovery,
                       title: sleepTitle, sub: sleepSub,
                       chip: (sleepHours ?? 0) >= 7 ? Tr.t("Good") : nil, action: onSleep)
            Divider().overlay(Color.white.opacity(0.06))
            PStatusRow(icon: "fork.knife", tint: Pulse.nutrition,
                       title: Tr.f("%lld / %lld g protein", Int(protein), Int(proteinTarget)),
                       sub: caloriesLeft.map { $0 >= 0 ? Tr.f("%lld kcal left", $0) : Tr.t("Calorie goal reached") } ?? Tr.t("Tap to log a meal"),
                       chip: proteinTarget > 0 && protein >= proteinTarget ? Tr.t("Goal reached") : nil, action: onFood)
            Divider().overlay(Color.white.opacity(0.06))
            PStatusRow(icon: "figure.walk", tint: Pulse.positive,
                       title: steps.map { Tr.f("%@ steps", spaced($0)) } ?? Tr.t("No step data yet"),
                       sub: stepsNormal.map { Tr.f("Your usual day: %@", spaced($0)) } ?? Tr.t("From Apple Health"),
                       chip: nil, action: onSteps)
        }
        .padding(.horizontal, 16).padding(.vertical, 4)
        .pulseSurface(padding: 0)
    }
}

/// "Qeyd et": one-tap tiles. Which tiles and in what order comes from the adaptive composer.
struct HomeQuickLog: View {
    var kinds: [QuickKind] = [.food, .water, .weight, .feel]
    var more: [QuickKind] = []
    var onFood: () -> Void
    var onWater: () -> Void
    var onWeight: () -> Void
    var onFeel: () -> Void
    @State private var showMore = false

    private func tile(_ icon: String, _ label: String, _ tint: Color, _ action: @escaping () -> Void) -> some View {
        Button(action: { Haptics.light(); action() }) {
            VStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.pulse(size: 20, weight: .semibold))
                    .foregroundColor(tint)
                Text(verbatim: label)
                    .font(.pulse(size: 13, weight: .semibold))
                    .foregroundColor(Pulse.textPrimary)
                    .lineLimit(1).minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity, minHeight: 64)
            .background(Pulse.surfaceFallback)
            .clipShape(RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(PulsePress())
        .accessibilityLabel(label)
    }

    @ViewBuilder
    private func tile(for k: QuickKind) -> some View {
        switch k {
        case .food:   tile("fork.knife", Tr.t("Meal tile"), Pulse.nutrition) { BehaviourLog.record("quickLog", "food"); onFood() }
        case .water:  tile("drop.fill", Tr.t("Water"), Pulse.hydration) { BehaviourLog.record("quickLog", "water"); onWater() }
        case .weight: tile("scalemass.fill", Tr.t("Weight"), Pulse.recovery) { BehaviourLog.record("quickLog", "weight"); onWeight() }
        case .feel:   tile("face.smiling", Tr.t("Feeling"), Pulse.ai) { BehaviourLog.record("quickLog", "feel"); onFeel() }
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(verbatim: Tr.t("Log"))
                .font(.pulse(size: 13, weight: .semibold))
                .foregroundColor(Pulse.textSecondary)
                .padding(.horizontal, 4)
            HStack(spacing: 10) {
                ForEach(kinds, id: \.self) { tile(for: $0) }
                if !more.isEmpty && !showMore {
                    tile("ellipsis", Tr.t("More"), Pulse.textSecondary) { withAnimation { showMore = true } }
                }
            }
            if showMore && !more.isEmpty {
                HStack(spacing: 10) { ForEach(more, id: \.self) { tile(for: $0) } }
            }
        }
    }
}
