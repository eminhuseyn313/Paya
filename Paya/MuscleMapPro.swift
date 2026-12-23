import SwiftUI

// MARK: - Muscle Map Pro
//
// Front + back body figure tinted by ONE calm violet ramp (Pulse.ai, no red).
// Labels are NOT drawn on the figure (they were unreadable). Instead a ranked
// list of the top 6 muscles sits below as 44pt chips with name + sets.
// Non-colour cue: every chip and legend swatch carries 1-3 filled bars.
// Reuses BodyFigureView (anatomy asset + per-region overlays + tap hit-testing).

struct MuscleMapPro: View {
    enum Mode { case week, today }

    /// Muscle group (e.g. "Chest", "Back", "Shoulders") -> 0...1.
    let intensity: [String: Double]
    var mode: Mode = .week
    /// Optional real numbers: sets this week (or exercises today) per muscle group.
    var sets: [String: Int] = [:]
    /// Optional last-trained date per muscle group.
    var lastTrained: [String: Date] = [:]
    var figureHeight: CGFloat = 210
    /// Optional per-figure overlay (e.g. warning dots). Parameter = isFront.
    var figureOverlay: ((Bool) -> AnyView)? = nil
    var onSelect: (String) -> Void = { _ in }

    @State private var selected: String? = nil

    // MARK: Data

    private var ranked: [(group: String, value: Double)] {
        intensity
            .filter { $0.value > 0 }
            .sorted { a, b in
                if a.value != b.value { return a.value > b.value }
                return a.key < b.key
            }
            .map { (group: $0.key, value: $0.value) }
    }

    private var topSix: [(group: String, value: Double)] { Array(ranked.prefix(6)) }

    private func level(_ v: Double) -> Int { v >= 0.67 ? 3 : (v >= 0.34 ? 2 : 1) }

    private func ramp(_ v: Double) -> Color {
        Pulse.ai.opacity(0.28 + 0.72 * min(1, max(0, v)))
    }

    private func name(_ group: String) -> String { MuscleNames.display(group) }

    private func count(_ group: String) -> Int { sets[group] ?? 0 }

    private var regionColors: [BodyRegion: Color] {
        var levels: [BodyRegion: Double] = [:]
        for (g, v) in intensity where v > 0 {
            for r in MuscleActivationEngine.regions(for: g) {
                levels[r] = max(levels[r] ?? 0, v)
            }
        }
        let focus: Set<BodyRegion> = selected.map { Set(MuscleActivationEngine.regions(for: $0)) } ?? []
        var out: [BodyRegion: Color] = [:]
        for (r, v) in levels {
            if selected != nil && !focus.contains(r) {
                out[r] = Pulse.ai.opacity(0.14 + 0.2 * v)
            } else {
                out[r] = ramp(selected != nil ? 1.0 : v)
            }
        }
        return out
    }

    private func group(for region: BodyRegion) -> String? {
        intensity
            .filter { $0.value > 0 && MuscleActivationEngine.regions(for: $0.key).contains(region) }
            .max { $0.value < $1.value }?.key
    }

    private func select(_ g: String?) {
        withAnimation(.easeOut(duration: 0.2)) {
            selected = (g == selected) ? nil : g
        }
        if let g = selected { onSelect(g) }
    }

    private var summary: String {
        let parts = topSix.map { item -> String in
            let n = count(item.group)
            if n > 0 {
                return mode == .week
                    ? "\(name(item.group)) \(Tr.f("%d sets", n))"
                    : "\(name(item.group)) \(Tr.f("%d exercises", n))"
            }
            return name(item.group)
        }
        return parts.joined(separator: ", ")
    }

    // MARK: Body

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            figures
            legend
            if !topSix.isEmpty { chips }
            if let g = selected { detail(for: g) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var figures: some View {
        HStack(spacing: 28) {
            Spacer(minLength: 0)
            figure(isFront: true, caption: "Front")
            figure(isFront: false, caption: "Back")
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: summary))
    }

    private func figure(isFront: Bool, caption: String) -> some View {
        VStack(spacing: 4) {
            ZStack {
                BodyFigureView(isFront: isFront, regionColors: regionColors, fillOpacity: 1.0,
                               height: figureHeight,
                               onTapRegion: { region in select(group(for: region)) },
                               art: .own)
                if let figureOverlay { figureOverlay(isFront) }
            }
            Text(Tr.t(caption))
                .font(.pulse(size: 13, weight: .medium))
                .foregroundColor(Pulse.textTertiary)
        }
    }

    private var legend: some View {
        HStack(spacing: 8) {
            Text(Tr.t("Less"))
                .font(.pulse(size: 13, weight: .medium))
                .foregroundColor(Pulse.textSecondary)
            ForEach([0.2, 0.5, 0.85], id: \.self) { v in
                HStack(spacing: 4) {
                    RoundedRectangle(cornerRadius: 4)
                        .fill(ramp(v))
                        .frame(width: 22, height: 14)
                    IntensityBars(level: level(v), tint: Pulse.aiText)
                }
            }
            Text(Tr.t("More"))
                .font(.pulse(size: 13, weight: .medium))
                .foregroundColor(Pulse.textSecondary)
            Spacer(minLength: 0)
        }
        .accessibilityHidden(true)
    }

    private var chips: some View {
        FlowLayout(spacing: 8) {
            ForEach(topSix, id: \.group) { item in
                chip(item.group, item.value)
            }
        }
    }

    private func chip(_ g: String, _ v: Double) -> some View {
        let isOn = selected == g
        let n = count(g)
        return Button { select(g) } label: {
            HStack(spacing: 6) {
                Text(verbatim: name(g))
                    .font(.pulse(size: 14, weight: .semibold))
                    .foregroundColor(Pulse.textPrimary)
                    .lineLimit(1)
                if n > 0 {
                    Text(verbatim: "\(n)")
                        .font(.pulse(size: 14, weight: .bold))
                        .foregroundColor(Pulse.aiText)
                }
                IntensityBars(level: level(v), tint: Pulse.aiText)
            }
            .padding(.horizontal, 12)
            .frame(minHeight: 44)
            .background(
                RoundedRectangle(cornerRadius: 22)
                    .fill(isOn ? Pulse.ai.opacity(0.28) : Color.white.opacity(0.07))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 22)
                    .stroke(isOn ? Pulse.aiText : Color.white.opacity(0.14), lineWidth: isOn ? 2 : 1)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(verbatim: n > 0
            ? "\(name(g)), \(mode == .week ? Tr.f("%d sets", n) : Tr.f("%d exercises", n))"
            : name(g)))
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }

    private func detail(for g: String) -> some View {
        let v = intensity[g] ?? 0
        let n = count(g)
        return VStack(alignment: .leading, spacing: 4) {
            Text(verbatim: name(g))
                .font(.pulse(size: 16, weight: .bold))
                .foregroundColor(Pulse.textPrimary)
            if n > 0 {
                Text(verbatim: mode == .week ? Tr.f("%d sets this week", n) : Tr.f("%d exercises today", n))
                    .font(.pulse(size: 14, weight: .semibold))
                    .foregroundColor(Pulse.aiText)
            }
            if mode == .week, let d = lastTrained[g] {
                Text(verbatim: lastTrainedText(d))
                    .font(.pulse(size: 13, weight: .medium))
                    .foregroundColor(Pulse.textSecondary)
            }
            Text(verbatim: sentence(v))
                .font(.pulse(size: 13))
                .foregroundColor(Pulse.textTertiary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 14).fill(Pulse.ai.opacity(0.12)))
        .accessibilityElement(children: .combine)
    }

    private func sentence(_ v: Double) -> String {
        if mode == .today { return Tr.t("This muscle is in today's plan.") }
        if v >= 0.67 { return Tr.t("Well covered this week.") }
        if v >= 0.34 { return Tr.t("Steady work. Keep it going.") }
        return Tr.t("A light touch so far this week.")
    }

    private func lastTrainedText(_ d: Date) -> String {
        let cal = Calendar.current
        let days = cal.dateComponents([.day], from: cal.startOfDay(for: d), to: cal.startOfDay(for: Date())).day ?? 0
        if days <= 0 { return Tr.t("Last trained today") }
        if days == 1 { return Tr.t("Last trained yesterday") }
        return Tr.f("Last trained %d days ago", days)
    }
}

/// Three small bars, 1-3 filled. The non-colour cue for intensity.
private struct IntensityBars: View {
    let level: Int
    let tint: Color
    var body: some View {
        HStack(spacing: 2) {
            ForEach(1...3, id: \.self) { i in
                Capsule()
                    .fill(i <= level ? tint : tint.opacity(0.22))
                    .frame(width: 4, height: 6 + CGFloat(i) * 3)
            }
        }
        .frame(height: 15, alignment: .bottom)
        .accessibilityHidden(true)
    }
}
