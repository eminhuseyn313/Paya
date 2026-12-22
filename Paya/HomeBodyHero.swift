import SwiftUI
import SwiftData

/// Home hero (final brief H3): ONE body, three views of the same week.
/// Həftə = work this week vs the good range, Bərpa = how rested each muscle is, Bu gün = what today's session hit.
/// Shows Emin's own front/back render (assets emin-front-cut / emin-back-cut); falls back to the app's
/// body artwork if those images are missing (see docs/H3_ASSETS.md).
struct HomeBodyHero: View {
    @Environment(AppState.self) private var appState
    @Query(sort: \TrainingSession.date, order: .reverse) private var sessions: [TrainingSession]
    @State private var mode: Mode = .week
    @State private var front = true
    @State private var picked: BodyRegion?

    enum Mode: String, CaseIterable { case week = "Week", recovery = "Recovery", today = "Today"
        var title: String { Tr.t(rawValue) } }

    private let goodLow = 10.0, goodHigh = 20.0

    private var weekSets: [BodyRegion: Double] {
        let start = Calendar.current.dateInterval(of: .weekOfYear, for: .now)?.start ?? .now
        var out: [BodyRegion: Double] = [:]
        for s in sessions where s.date >= start {
            for (r, v) in MuscleWork.sets(for: s) { out[r, default: 0] += v }
        }
        return out
    }

    private var lastWorked: [BodyRegion: Date] {
        var out: [BodyRegion: Date] = [:]
        for s in sessions.prefix(40) {
            for (r, v) in MuscleWork.sets(for: s) where v > 0 && out[r] == nil { out[r] = s.date }
        }
        return out
    }

    /// Large muscles need about 72 h, small ones about 48 h (x1.2 after a hard session of 6+ sets).
    private func recoveryHours(_ r: BodyRegion) -> Double {
        switch r {
        case .quads, .back, .glutes, .hamstrings, .chest, .lowerBack: return 72
        default: return 48
        }
    }

    private func recovery(_ r: BodyRegion) -> Double? {
        guard let d = lastWorked[r] else { return nil }
        let hours = Date.now.timeIntervalSince(d) / 3600
        let hard = (sessions.first { $0.date == d }.map { (MuscleWork.sets(for: $0)[r] ?? 0) >= 6 }) ?? false
        let need = recoveryHours(r) * (hard ? 1.2 : 1.0)
        return min(100, max(0, hours / need * 100))
    }

    /// Number shown on each muscle: sets this week (Həftə), % rested (Bərpa), nothing for Bu gün.
    private func chipText(_ r: BodyRegion) -> String? {
        switch mode {
        case .week: return "\(Int((weekSets[r] ?? 0).rounded()))"
        case .recovery: return recovery(r).map { "\(Int($0.rounded()))" }
        case .today: return nil
        }
    }

    /// Where each chip sits on the own render, in its 564 x 1008 space.
    private func ownChipSpot(_ r: BodyRegion, front: Bool) -> CGPoint? {
        if front {
            switch r {
            case .chest: return CGPoint(x: 282, y: 292)
            case .frontDelts: return CGPoint(x: 175, y: 262)
            case .biceps: return CGPoint(x: 166, y: 364)
            case .abs: return CGPoint(x: 282, y: 392)
            case .quads: return CGPoint(x: 236, y: 590)
            default: return nil
            }
        } else {
            switch r {
            case .back: return CGPoint(x: 282, y: 320)
            case .rearDelts: return CGPoint(x: 177, y: 262)
            case .triceps: return CGPoint(x: 166, y: 360)
            case .lowerBack: return CGPoint(x: 282, y: 430)
            case .glutes: return CGPoint(x: 282, y: 538)
            case .hamstrings: return CGPoint(x: 236, y: 665)
            case .calves: return CGPoint(x: 226, y: 812)
            default: return nil
            }
        }
    }

    /// Where each chip sits, in the artwork's 400 x 850 space.
    private func chipSpot(_ r: BodyRegion, front: Bool) -> CGPoint? {
        if front {
            switch r {
            case .chest: return CGPoint(x: 200, y: 138)
            case .frontDelts: return CGPoint(x: 126, y: 140)
            case .biceps: return CGPoint(x: 112, y: 205)
            case .abs: return CGPoint(x: 200, y: 210)
            case .quads: return CGPoint(x: 172, y: 350)
            default: return nil
            }
        } else {
            switch r {
            case .back: return CGPoint(x: 200, y: 185)
            case .rearDelts: return CGPoint(x: 126, y: 140)
            case .triceps: return CGPoint(x: 112, y: 205)
            case .lowerBack: return CGPoint(x: 200, y: 270)
            case .glutes: return CGPoint(x: 200, y: 330)
            case .hamstrings: return CGPoint(x: 168, y: 440)
            case .calves: return CGPoint(x: 156, y: 585)
            default: return nil
            }
        }
    }

    private let figureH: CGFloat = 360
    private var ownArt: Bool { BodyArt.ownAvailable }
    private var figureW: CGFloat { ownArt ? figureH * BodyArt.ownSize.width / BodyArt.ownSize.height : figureH * 160 / 340 }

    /// Chip position in the figure's own points.
    private func chipPoint(_ r: BodyRegion) -> CGPoint? {
        if ownArt {
            return ownChipSpot(r, front: front).map { CGPoint(x: $0.x * figureW / BodyArt.ownSize.width, y: $0.y * figureH / BodyArt.ownSize.height) }
        }
        return chipSpot(r, front: front).map { CGPoint(x: $0.x * figureW / 400, y: $0.y * figureH / 850) }
    }

    private var chips: some View {
        ZStack {
            ForEach(BodyRegion.allCases) { r in
                if let spot = chipPoint(r), let t = chipText(r) {
                    Button { picked = r; Haptics.select() } label: {
                        Text(verbatim: t)
                            .font(.pulse(size: 12, weight: .bold, design: .rounded)).monospacedDigit()
                            .foregroundColor(.black)
                            .padding(.horizontal, 6).frame(minWidth: 22, minHeight: 22)
                            .background(Capsule().fill(Color.white.opacity(0.92)))
                            .frame(minWidth: 44, minHeight: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .position(x: spot.x, y: spot.y)
                }
            }
        }
        .frame(width: figureW, height: figureH)
    }

    private var colors: [BodyRegion: Color] {
        var map: [BodyRegion: Color] = [:]
        switch mode {
        case .week:
            for r in BodyRegion.allCases {
                let v = weekSets[r] ?? 0
                map[r] = v >= goodHigh ? Pulse.critical : v >= goodLow ? Pulse.positive : (v > 0 ? Pulse.warning : Color.white.opacity(0.18))
            }
        case .recovery:
            for r in BodyRegion.allCases {
                if let p = recovery(r) { map[r] = p >= 90 ? Pulse.positive : p >= 55 ? Pulse.warning : Pulse.critical }
                else { map[r] = Color.white.opacity(0.18) }
            }
        case .today:
            let today = sessions.filter { Calendar.current.isDateInToday($0.date) }
            var hit: [BodyRegion: Double] = [:]
            for s in today { for (r, v) in MuscleWork.sets(for: s) { hit[r, default: 0] += v } }
            for r in BodyRegion.allCases { map[r] = hit[r] != nil ? Pulse.energy : Color.white.opacity(0.18) }
        }
        return map
    }

    /// The one muscle worth a word: the furthest under the good range this week.
    private var signal: (BodyRegion, Int)? {
        let candidates = BodyRegion.allCases.filter { $0 != .neck && $0 != .forearms }
        guard let worst = candidates.min(by: { (weekSets[$0] ?? 0) < (weekSets[$1] ?? 0) }) else { return nil }
        let v = Int((weekSets[worst] ?? 0).rounded())
        return v < Int(goodLow) ? (worst, v) : nil
    }

    var body: some View {
        VStack(spacing: 12) {
            Picker("", selection: $mode) {
                ForEach(Mode.allCases, id: \.self) { Text($0.title).tag($0) }
            }
            .pickerStyle(.segmented)

            ZStack(alignment: .topTrailing) {
                ZStack {
                    BodyFigure(isFront: front, regionColors: colors, fillOpacity: 0.85, height: figureH,
                               onTapRegion: { r in picked = r; Haptics.select() }, art: .own)
                    if !BodyModel3D.isAvailable { chips }
                }
                .frame(maxWidth: .infinity)
                Button {
                    withAnimation(.easeInOut(duration: 0.25)) { front.toggle() }
                } label: {
                    Label(Tr.t(front ? "Front" : "Back"), systemImage: "arrow.triangle.2.circlepath")
                        .font(.pulse(size: 13, weight: .semibold)).foregroundColor(Pulse.textSecondary)
                        .padding(.horizontal, 12).frame(minHeight: 44)
                        .background(Capsule().fill(Pulse.surfaceFallback))
                }
                .buttonStyle(.plain)
            }

            legend

            if let (r, v) = signal, mode == .week {
                Button { picked = r } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "arrow.up.right.circle.fill").foregroundColor(Pulse.warning)
                        Text(verbatim: Tr.f("%@ is behind · %lld / %lld–%lld", Tr.t(r.displayName), v, Int(goodLow), Int(goodHigh)))
                            .font(.pulse(size: 14, weight: .semibold)).foregroundColor(Pulse.textPrimary).lineLimit(1)
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right").font(.pulse(size: 12)).foregroundColor(Pulse.textTertiary)
                    }
                    .frame(minHeight: 44)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 22).fill(Pulse.surfaceFallback))
        .sheet(item: $picked) { r in HomeMuscleSheet(region: r, sets: weekSets[r] ?? 0, recovery: recovery(r),
                                                     last: lastWorked[r], low: goodLow, high: goodHigh) }
    }

    private var legend: some View {
        HStack(spacing: 14) {
            switch mode {
            case .week:
                dot(Pulse.warning, "Little"); dot(Pulse.positive, "Good"); dot(Pulse.critical, "A lot")
            case .recovery:
                dot(Pulse.critical, "Resting"); dot(Pulse.warning, "Tired"); dot(Pulse.positive, "Ready")
            case .today:
                dot(Pulse.energy, "Worked today")
            }
        }
        .font(.pulse(size: 13)).foregroundColor(Pulse.textSecondary)
    }

    private func dot(_ c: Color, _ t: String) -> some View {
        HStack(spacing: 5) { Circle().fill(c).frame(width: 8, height: 8); Text(Tr.t(t)) }
    }
}

extension BodyRegion: Identifiable { var id: String { rawValue } }

/// Tap a muscle: sets this week vs range, how rested it is, when it was last trained, and one action.
struct HomeMuscleSheet: View {
    @Environment(\.dismiss) private var dismiss
    let region: BodyRegion
    let sets: Double
    let recovery: Double?
    let last: Date?
    let low: Double
    let high: Double

    private func row(_ title: String, _ value: String) -> some View {
        HStack {
            Text(verbatim: title).font(.pulse(size: 16)).foregroundColor(Pulse.textSecondary)
            Spacer()
            Text(verbatim: value).font(.pulse(size: 16, weight: .bold, design: .rounded)).foregroundColor(Pulse.textPrimary)
        }
        .frame(minHeight: 48)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(verbatim: Tr.t(region.displayName)).font(.pulse(size: 22, weight: .bold, design: .rounded)).foregroundColor(Pulse.textPrimary)
                Spacer()
                Button(Tr.t("Close")) { dismiss() }.frame(minHeight: 44)
            }
            row(Tr.t("This week"), Tr.f("%lld / %lld–%lld", Int(sets.rounded()), Int(low), Int(high)))
            Divider().overlay(Color.white.opacity(0.06))
            row(Tr.t("Rested"), recovery.map { "\(Int($0.rounded())) %" } ?? "—")
            Divider().overlay(Color.white.opacity(0.06))
            row(Tr.t("Last trained"), last.map { $0.formatted(.relative(presentation: .named)) } ?? "—")
            Text(verbatim: sets < low ? Tr.f("Add %@ to your plan this week", Tr.t(region.displayName).lowercased())
                                      : sets >= high ? Tr.f("Ease off %@ this week", Tr.t(region.displayName).lowercased())
                                                     : Tr.t("This muscle is in the good range"))
                .font(.pulse(size: 15, weight: .semibold)).foregroundColor(Pulse.aiText).padding(.top, 8)
            Spacer()
        }
        .padding(20)
        .background(Pulse.canvasFallback.ignoresSafeArea())
        .presentationDetents([.medium])
    }
}
