import SwiftUI
import SwiftData

/// Home hero (final brief H3): ONE body, three views of the same week.
/// Həftə = work this week vs the good range, Bərpa = how rested each muscle is, Bu gün = what today's session hit.
/// Shows the person's OWN front/back body picture (BodyPictureStore, made in BodyPictureWizard); falls back
/// to the app's body artwork when they have none, with a small "+ Öz şəklini qoy" chip under the body.
struct HomeBodyHero: View {
    @Environment(AppState.self) private var appState
    // QA Dec 31: only the active profile's workouts of the last 60 days (Home shows this week, today and
    // muscle recovery of a few days). The filter is rebuilt each time Home re-creates this view, which it
    // does after a profile switch (syncFromPersonProfile bumps dataRefreshTrigger).
    @Query(filter: HomeBodyHero.activeProfileRecent(), sort: \TrainingSession.date, order: .reverse)
    private var sessions: [TrainingSession]

    /// QA Dec 31: values captured in local lets first, same profile filter as the other fetches in the app.
    private static func activeProfileRecent() -> Predicate<TrainingSession> {
        let pid = ActiveProfile.id
        let cal = Calendar.current
        let from = cal.date(byAdding: .day, value: -60, to: cal.startOfDay(for: .now)) ?? .distantPast
        return #Predicate<TrainingSession> { $0.profileId == pid && $0.date >= from }
    }
    @State private var mode: Mode = .week
    @State private var front = true
    @State private var picked: BodyRegion?
    /// H3: Hazırlıq row above the switch and the five rings under the body live inside this card.
    var top: AnyView? = nil
    var footer: AnyView? = nil
    /// Dec 30 (Emin, Home B): when set, the body sits on the left and this column of today's numbers on the
    /// right; `top` (streak · Mərhələ) moves under them next to one "+ Əlavə et" with `addActions`.
    var side: AnyView? = nil
    var addActions: [HomeAddAction] = []
    private var compact: Bool { side != nil }
    /// Bərpa proqnozu: hours ahead (0...48) the body is shown at in Recovery mode.
    @State private var forecastHours: Double = 0
    /// Dec 27: the body breathes only for 6 s after Home opens or the view changes.
    @State private var pulseOn = true
    /// Front/back 3D turn angle (own render).
    @State private var turn: Double = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase

    enum Mode: String, CaseIterable { case week = "Last 7 days", recovery = "Recovery", today = "Today"
        var title: String { Tr.t(rawValue) } }

    @State private var addToSession: TrainingSession?
    @State private var askSetless: TrainingSession?   // backlog S11
    @State private var showBodyWizard = false

    /// Gym workouts of the last 7 days that came without sets (Apple Fitness strength): the body can't fill in until exercises are added.
    private var setlessGym: TrainingSession? {
        let from = Calendar.current.date(byAdding: .day, value: -7, to: .now) ?? .now
        return sessions.first { $0.date >= from && GymWeek.isGym($0) && MuscleWork.sets(for: $0).isEmpty }
    }

    private let goodLow = 10.0, goodHigh = 20.0

    /// The muscle maths reads every set of the last sessions. The figure breathes several times a second
    /// and asked for it on every frame, which froze the Home tab. It is worked out once per data change
    /// (and once per day) and the frames only read the result.
    private final class Memo {
        var key = ""
        var weekSets: [BodyRegion: Double] = [:]
        var lastWorked: [BodyRegion: Date] = [:]
        var hard: [BodyRegion: Bool] = [:]
        var today: Set<BodyRegion> = []
    }
    @State private var memo = Memo()

    private var memoized: Memo {
        let day = Calendar.current.startOfDay(for: .now).timeIntervalSince1970
        let key = "\(sessions.count)|\(appState.dataRefreshTrigger)|\(day)"
        if memo.key == key { return memo }
        let start = Calendar.current.date(byAdding: .day, value: -7, to: Calendar.current.startOfDay(for: .now)) ?? .now
        var week: [BodyRegion: Double] = [:]
        var last: [BodyRegion: Date] = [:]
        var hard: [BodyRegion: Bool] = [:]
        var todayRegions: Set<BodyRegion> = []
        for (i, s) in sessions.enumerated() {
            if Calendar.current.isDateInToday(s.date) { todayRegions.formUnion(MuscleWork.sets(for: s).keys) }
            let sets = (i < 40 || (s.date >= start && GymWeek.isGym(s))) ? MuscleWork.sets(for: s) : [:]
            if s.date >= start && GymWeek.isGym(s) { for (r, v) in sets { week[r, default: 0] += v } }
            if i < 40 { for (r, v) in sets where v > 0 && last[r] == nil { last[r] = s.date; hard[r] = v >= 6 } }
            if i >= 40 && s.date < start { break }
        }
        memo.today = todayRegions; memo.key = key; memo.weekSets = week; memo.lastWorked = last; memo.hard = hard
        return memo
    }

    /// Same start as the week numbers (memoized): the last 7 days before today, and today.
    private var weekStart: Date {
        Calendar.current.date(byAdding: .day, value: -7, to: Calendar.current.startOfDay(for: .now)) ?? .now
    }

    private var weekSets: [BodyRegion: Double] { memoized.weekSets }
    private var lastWorked: [BodyRegion: Date] { memoized.lastWorked }

    /// Large muscles need about 72 h, small ones about 48 h (x1.2 after a hard session of 6+ sets).
    private func recoveryHours(_ r: BodyRegion) -> Double {
        switch r {
        case .quads, .back, .glutes, .hamstrings, .chest, .lowerBack: return 72
        default: return 48
        }
    }

    private func recovery(_ r: BodyRegion, plus extraHours: Double = 0) -> Double? {
        guard let d = lastWorked[r] else { return nil }
        let hours = Date.now.timeIntervalSince(d) / 3600 + extraHours
        return min(100, max(0, hours / recoveryNeed(r, last: d) * 100))
    }

    private func recoveryNeed(_ r: BodyRegion, last d: Date) -> Double {
        let hard = memoized.hard[r] ?? false
        return recoveryHours(r) * (hard ? 1.2 : 1.0)
    }

    /// Recovery as shown on the body: now, or `forecastHours` ahead when the forecast slider is moved.
    private func shownRecovery(_ r: BodyRegion) -> Double? { recovery(r, plus: forecastHours) }

    /// Hours until the muscle is fully recovered (0 = recovered). nil = no recent workout.
    private func hoursToRecovered(_ r: BodyRegion) -> Int? {
        guard let d = lastWorked[r] else { return nil }
        let left = recoveryNeed(r, last: d) - Date.now.timeIntervalSince(d) / 3600
        return max(0, Int(left.rounded(.up)))
    }

    /// Dec 30: when the muscle is fully rested = last workout + the hours it needs (was "now + hours left",
    /// which showed odd minutes like 20:43, the time the sheet was opened).
    private func readyAt(_ r: BodyRegion) -> Date? {
        guard let d = lastWorked[r] else { return nil }
        let at = d.addingTimeInterval(recoveryNeed(r, last: d) * 3600)
        return at > .now ? at : nil
    }

    /// Number shown on each muscle: sets this week (Həftə), % rested (Bərpa), nothing for Bu gün.
    private func chipText(_ r: BodyRegion) -> String? {
        switch mode {
        case .week:   // backlog BF: a "0" label hid the muscle and said nothing; muscles with no sets get none
            let n = Int((weekSets[r] ?? 0).rounded())
            return n > 0 ? "\(n)" : nil
        case .recovery: return shownRecovery(r).map { "\(Int($0.rounded()))" }
        case .today: return nil
        }
    }

    /// Ring around a chip's number (own render): sets vs the top of the good range, or % rested.
    private func chipProgress(_ r: BodyRegion) -> Double {
        switch mode {
        case .week: return min(1, (weekSets[r] ?? 0) / goodHigh)
        case .recovery: return (shownRecovery(r) ?? 100) / 100
        case .today: return 0
        }
    }

    /// Own render: how strong each muscle glows. Həftə = load vs the good range, Bərpa = how tired, Bu gün = full.
    private var levels: [BodyRegion: Double] {
        var map: [BodyRegion: Double] = [:]
        for r in BodyRegion.allCases {
            switch mode {
            case .week: map[r] = min(1, (weekSets[r] ?? 0) / goodHigh)
            case .recovery: map[r] = 0.5 + 0.5 * (100 - (shownRecovery(r) ?? 100)) / 100
            case .today: map[r] = 1
            }
        }
        return map
    }

    /// Muscles that pulse slowly: still recovering (Həftə, Bərpa) or worked today (Bu gün).
    private var pulsing: Set<BodyRegion> {
        guard ownArt else { return [] }
        switch mode {
        case .week, .recovery:
            return Set(BodyRegion.allCases.filter { (shownRecovery($0) ?? 100) < 100 })
        case .today:
            return memoized.today
        }
    }

    /// Where each chip sits on the own render, in its 564 x 1008 space (prototype H3 spots, else the muscle's centre).
    private func ownChipSpot(_ r: BodyRegion, front: Bool) -> CGPoint? {
        if front {
            switch r {
            case .chest: return CGPoint(x: 282, y: 282)
            case .frontDelts: return CGPoint(x: 150, y: 250)
            case .biceps: return CGPoint(x: 158, y: 372)
            case .abs: return CGPoint(x: 282, y: 420)
            case .quads: return CGPoint(x: 234, y: 687)
            default: return nil
            }
        } else {
            switch r {
            case .back: return CGPoint(x: 282, y: 330)
            case .rearDelts: return CGPoint(x: 158, y: 252)
            case .triceps: return CGPoint(x: 156, y: 362)
            case .lowerBack: return CGPoint(x: 283, y: 418)
            case .glutes: return CGPoint(x: 282, y: 510)
            case .hamstrings: return CGPoint(x: 240, y: 640)
            case .calves: return CGPoint(x: 227, y: 770)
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

    private var ownArt: Bool { BodyArt.ownAvailable }
    /// Prototype H3 shows the body 235 pt wide (420 pt tall); the old artwork keeps 360 pt.
    private var figureH: CGFloat { compact ? (ownArt ? 330 : 300) : (ownArt ? 420 : 360) }
    private var figureW: CGFloat { ownArt ? figureH * BodyArt.ownSize.width / BodyArt.ownSize.height : figureH * 160 / 340 }

    /// Chip position in the figure's own points.
    private func chipPoint(_ r: BodyRegion) -> CGPoint? {
        if ownArt {
            // Backlog Z1 A: the label follows the muscle onto this person's joints.
            return ownChipSpot(r, front: front)
                .map { BodyFit.shared.map($0, region: r, front: front) }
                .map { CGPoint(x: $0.x * figureW / BodyArt.ownSize.width, y: $0.y * figureH / BodyArt.ownSize.height) }
        }
        return chipSpot(r, front: front).map { CGPoint(x: $0.x * figureW / 400, y: $0.y * figureH / 850) }
    }

    /// Backlog BF (Dec 24): on the own picture the labels sit BESIDE the body, joined to their muscle by a
    /// thin line, so they never cover the muscle. Left or right by where the muscle is; stacked 30 pt apart.
    private var chipLayout: [BodyRegion: (muscle: CGPoint, label: CGPoint)] {
        var out: [BodyRegion: (muscle: CGPoint, label: CGPoint)] = [:]
        let items = BodyRegion.allCases.compactMap { r -> (BodyRegion, CGPoint)? in
            guard let p = chipPoint(r), chipText(r) != nil else { return nil }
            return (r, p)
        }
        for leftSide in [true, false] {
            let side = items.filter { item in
                let rel = item.1.x / max(1, figureW)
                if rel < 0.45 { return leftSide }
                if rel > 0.55 { return !leftSide }
                return leftSide == (item.0 == .abs || item.0 == .lowerBack || item.0 == .glutes)   // centre muscles split
            }.sorted { $0.1.y < $1.1.y }
            var lastY = -CGFloat.infinity
            for (r, p) in side {
                let y = max(p.y, lastY + 30)
                lastY = y
                out[r] = (p, CGPoint(x: leftSide ? -26 : figureW + 26, y: y))
            }
        }
        return out
    }

    /// Dec 30 (Emin's screenshot: "11" sat on the chest, 12/11/15 crowded the shoulder): where chips sit on the
    /// muscle itself, a chip that would touch one above it moves down until the two no longer overlap.
    private var spreadChipSpots: [BodyRegion: CGPoint] {
        let items = BodyRegion.allCases.compactMap { r -> (BodyRegion, CGPoint)? in
            guard let p = chipPoint(r), chipText(r) != nil else { return nil }
            return (r, p)
        }.sorted { $0.1.y < $1.1.y }
        var placed: [(BodyRegion, CGPoint)] = []
        for (r, p) in items {
            var y = p.y
            var tries = 0
            while tries < 8, placed.contains(where: { abs($0.1.x - p.x) < 50 && abs($0.1.y - y) < 28 }) {
                y += 28
                tries += 1
            }
            placed.append((r, CGPoint(x: p.x, y: min(y, figureH - 14))))
        }
        return Dictionary(placed, uniquingKeysWith: { a, _ in a })
    }

    private var chips: some View {
        // Home B: the column of numbers sits where the side labels went, so labels stay on their muscle.
        let layout = ownArt && !compact ? chipLayout : [:]
        let spread = layout.isEmpty ? spreadChipSpots : [:]
        return ZStack {
            if ownArt && !compact {
                Path { path in
                    for (_, v) in layout {
                        path.move(to: v.muscle)
                        path.addLine(to: CGPoint(x: v.label.x + (v.label.x < 0 ? 14 : -14), y: v.label.y))
                    }
                }
                .stroke(Pulse.textTertiary.opacity(0.7), lineWidth: 1)
                .allowsHitTesting(false)
                ForEach(Array(layout.keys), id: \.self) { r in
                    if let v = layout[r] {
                        Circle().fill(colors[r] ?? Self.protoGrey).frame(width: 6, height: 6)
                            .position(x: v.muscle.x, y: v.muscle.y).allowsHitTesting(false)
                    }
                }
            }
            ForEach(BodyRegion.allCases) { r in
                if let spot0 = chipPoint(r), let t = chipText(r) {
                    let spot = layout[r]?.label ?? spread[r] ?? spot0
                    Button { picked = r; Haptics.select() } label: {
                        if ownArt {
                            // Prototype H3 chip: dark pill, status-coloured border and number.
                            let c = colors[r] ?? Self.protoGrey
                            HStack(spacing: 4) {
                                ZStack {   // A · ring: progress of this muscle
                                    Circle().stroke(Pulse.ink.opacity(0.15), lineWidth: 2.5)
                                    Circle().trim(from: 0, to: chipProgress(r))
                                        .stroke(c, style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                                        .rotationEffect(.degrees(-90))
                                }
                                .frame(width: 12, height: 12)
                                Text(verbatim: t)
                                    .font(.pulse(size: 13, weight: .heavy, design: .rounded)).monospacedDigit()
                                    .foregroundColor(c)
                            }
                                .padding(.leading, 5).padding(.trailing, 7).frame(minWidth: 30, minHeight: 24)
                                .background(Capsule().fill(Color(red: 11/255, green: 14/255, blue: 20/255).opacity(0.82)))
                                .overlay(Capsule().stroke(c, lineWidth: 1.5))
                                .frame(minWidth: 44, minHeight: 44)
                                .contentShape(Rectangle())
                        } else {
                            Text(verbatim: t)
                                .font(.pulse(size: 12, weight: .bold, design: .rounded)).monospacedDigit()
                                .foregroundColor(.black)
                                .padding(.horizontal, 6).frame(minWidth: 22, minHeight: 22)
                                .background(Capsule().fill(Color.white.opacity(0.92)))
                                .frame(minWidth: 44, minHeight: 44)
                                .contentShape(Rectangle())
                        }
                    }
                    .buttonStyle(.plain)
                    .position(x: spot.x, y: spot.y)
                }
            }
        }
        .frame(width: figureW, height: figureH)
    }

    // Prototype H3 palette (home-options/h2.js): çox / dincəlir, yaxşı / hazır, az, yorğun, Bu gün.
    static let protoRed = Color(hex: "F87171"), protoGreen = Color(hex: "4ADE80"), protoGrey = Color(hex: "9AA1AE")
    static let protoAmber = Color(hex: "FBBF24"), protoToday = Color(hex: "FF6A3D")

    /// Own render: muscles under the good range are drawn softer (prototype "az").
    private var weak: Set<BodyRegion> {
        guard ownArt, mode == .week else { return [] }
        return Set(BodyRegion.allCases.filter { (weekSets[$0] ?? 0) < goodLow })
    }

    private var colors: [BodyRegion: Color] {
        if ownArt { return ownColors }
        var map: [BodyRegion: Color] = [:]
        switch mode {
        case .week:
            for r in BodyRegion.allCases {
                // Rounded like the number on screen; 20 of 10–20 is still good (Emin's pick A, Dec 23).
                let v = (weekSets[r] ?? 0).rounded()
                map[r] = v > goodHigh ? Pulse.critical : v >= goodLow ? Pulse.positive : (v > 0 ? Pulse.warning : Pulse.ink.opacity(0.18))
            }
        case .recovery:
            for r in BodyRegion.allCases {
                if let p = shownRecovery(r) { map[r] = p >= 90 ? Pulse.positive : p >= 55 ? Pulse.warning : Pulse.critical }
                else { map[r] = Pulse.ink.opacity(0.18) }
            }
        case .today:
            let today = sessions.filter { Calendar.current.isDateInToday($0.date) }
            var hit: [BodyRegion: Double] = [:]
            for s in today { for (r, v) in MuscleWork.sets(for: s) { hit[r, default: 0] += v } }
            for r in BodyRegion.allCases { map[r] = hit[r] != nil ? Pulse.energy : Pulse.ink.opacity(0.18) }
        }
        return map
    }

    /// Same thresholds as `colors`, prototype colours. Muscles with nothing to show are left grey (not lit).
    private var ownColors: [BodyRegion: Color] {
        var map: [BodyRegion: Color] = [:]
        switch mode {
        case .week:
            for r in BodyRegion.allCases {
                let v = (weekSets[r] ?? 0).rounded()
                map[r] = v > goodHigh ? Self.protoRed : v >= goodLow ? Self.protoGreen : Self.protoGrey
            }
        case .recovery:
            for r in BodyRegion.allCases {
                if let p = shownRecovery(r) { map[r] = p >= 90 ? Self.protoGreen : p >= 55 ? Self.protoAmber : Self.protoRed }
            }
        case .today:
            let today = sessions.filter { Calendar.current.isDateInToday($0.date) }
            for s in today { for (r, _) in MuscleWork.sets(for: s) { map[r] = Self.protoToday } }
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
            if compact {
                HStack(alignment: .top, spacing: 10) {
                    VStack(spacing: 4) {
                        figureView
                        flipButton
                    }
                    .frame(width: figureW + 12)
                    if let side { side.frame(maxWidth: .infinity) }
                }
                modePicker
            } else {
                if let top { top }
                modePicker
                ZStack(alignment: .topTrailing) {
                    figureView
                        .frame(maxWidth: .infinity)
                    flipButton
                }
            }

            if !ownArt && !compact {
                // No own body picture yet: one small way in to make it (Home B: inside "+ Əlavə et").
                Button { showBodyWizard = true; Haptics.select() } label: {
                    Label(BodyPictureText.addOwn, systemImage: "plus")
                        .font(.pulse(size: 13, weight: .semibold)).foregroundColor(Pulse.energy)
                        .padding(.horizontal, 14).frame(minHeight: 32)
                        .background(Capsule().fill(Pulse.energy.opacity(0.14)))
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }

            legend

            if mode == .recovery { forecastSlider }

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
            if !compact, let s = setlessGym {
                Button { addToSession = s; Haptics.select() } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "plus.circle.fill").foregroundColor(Pulse.energy)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(verbatim: Tr.f("Strength · %lld min · no sets logged", s.durationMinutes))
                                .font(.pulse(size: 14, weight: .semibold)).foregroundColor(Pulse.textPrimary).lineLimit(1)
                            Text(Tr.t("Add exercises")).font(.pulse(size: 13)).foregroundColor(Pulse.energy)
                        }
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right").font(.pulse(size: 12)).foregroundColor(Pulse.textTertiary)
                    }
                    .frame(minHeight: 44)
                }
                .buttonStyle(.plain)
            }
            if compact { addRow }
            if let footer { footer }
        }
        .sheet(item: $addToSession) { s in SessionEditView(session: s) }
        // Backlog S11 (FIXES-23DEC §7): an Apple Fitness strength workout with no sets asks once which exercises it was.
        .sheet(item: $askSetless) { s in
            SetlessAskSheet(session: s) { open in askSetless = nil; if open { DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { addToSession = s } } }
        }
        .task(id: setlessGym?.id) {
            guard let s = setlessGym, Date().timeIntervalSince(s.date) < 2 * 86_400, !SetlessAskSheet.wasAsked(s) else { return }
            try? await Task.sleep(nanoseconds: 1_200_000_000)
            SetlessAskSheet.markAsked(s)
            askSetless = s
        }
        .sheet(isPresented: $showBodyWizard) { BodyPictureWizard() }
        .padding(16)
        .background(heroBackground)
        .sheet(item: $picked) { r in HomeMuscleSheet(region: r, sets: weekSets[r] ?? 0, recovery: recovery(r),
                                                     last: lastWorked[r], low: goodLow, high: goodHigh,
                                                     hoursLeft: hoursToRecovered(r), readyAt: readyAt(r),
                                                     days: MuscleWork.breakdown(sessions, region: r, from: weekStart, useLbs: appState.profile.prefersLbs)) }
        .task(id: mode) {
            pulseOn = true
            try? await Task.sleep(nanoseconds: 6_000_000_000)
            pulseOn = false
        }
    }

    private var modePicker: some View {
        Picker("", selection: $mode) {
            ForEach(Mode.allCases, id: \.self) { Text($0.title).tag($0) }
        }
        .pickerStyle(.segmented)
        .task { await BodyFit.shared.ensure() }   // backlog Z1 A: joints for pictures saved before this update
    }

    private var flipButton: some View {
        Button {
            flip()
        } label: {
            Label(Tr.t(front ? "Front" : "Back"), systemImage: "arrow.triangle.2.circlepath")
                .font(.pulse(size: 13, weight: .semibold)).foregroundColor(Pulse.textSecondary)
                .padding(.horizontal, 12).frame(minHeight: 44)
                .background(Capsule().fill(Pulse.surfaceFallback))
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder private var figureView: some View {
        ZStack {
            if ownArt { depthLight }
            // Dec 27 (Emin: "qarın geri qalır button 10-15 saniyə latency ilə işləyir"): the body redrew
            // 8 times a second for as long as any muscle was recovering (almost always), which kept the
            // main thread busy and made taps wait. Now it breathes for 6 s after Home opens or the view
            // changes, then stays still; colours are worked out once per redraw, not per frame.
            let frameColors = colors, frameWeak = weak, framePulsing = pulsing, frameLevels = levels
            let animate = !framePulsing.isEmpty && !reduceMotion && scenePhase == .active && picked == nil && pulseOn
            ZStack {
                // A · Canlı bədən: recovering muscles pulse slowly (paused with Reduce Motion).
                TimelineView(.animation(minimumInterval: 1.0 / 8.0, paused: !animate)) { tl in
                    let wave = animate ? 0.72 + 0.28 * (0.5 + 0.5 * sin(tl.date.timeIntervalSinceReferenceDate * 2.4)) : 1.0
                    BodyFigure(isFront: front, regionColors: frameColors, fillOpacity: 0.85, height: figureH,
                               onTapRegion: { r in picked = r; Haptics.select() }, art: .own, weakRegions: frameWeak,
                               regionLevels: Self.pulse(frameLevels, framePulsing, wave))
                        .shadow(color: ownArt ? Color(hex: "60A5FA").opacity(0.18) : .clear, radius: 12)
                }
                if !BodyModel3D.isAvailable { chips }
            }
            .rotation3DEffect(.degrees(turn), axis: (x: 0, y: 1, z: 0), perspective: 0.55)
        }
    }

    /// Home B: streak · Mərhələ on the left, one "+ Əlavə et" on the right. The dot shows a workout still without sets.
    private var addRow: some View {
        HStack(spacing: 8) {
            if let top { top }
            Spacer(minLength: 4)
            Menu {
                if let s = setlessGym {
                    Button { addToSession = s; Haptics.select() } label: {
                        Label(Tr.f("Strength · %lld min · no sets logged", s.durationMinutes), systemImage: "dumbbell.fill")
                    }
                }
                ForEach(addActions) { a in
                    Button { a.run() } label: { Label(a.title, systemImage: a.icon) }
                }
                if !ownArt {
                    Button { showBodyWizard = true; Haptics.select() } label: { Label(BodyPictureText.addOwn, systemImage: "person.crop.rectangle") }
                }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "plus").font(.pulse(size: 15, weight: .bold))
                    Text(verbatim: NCopy.t("Add", "Əlavə et")).font(.pulse(size: 15, weight: .semibold))
                }
                .foregroundColor(.white)
                .padding(.horizontal, 16).frame(minHeight: 44)
                .background(Capsule().fill(Pulse.energy))
                .overlay(alignment: .topTrailing) {
                    if setlessGym != nil {
                        Circle().fill(Pulse.warning).frame(width: 10, height: 10)
                            .overlay(Circle().stroke(Color.white, lineWidth: 1.5)).offset(x: 2, y: -2)
                    }
                }
            }
            .accessibilityLabel(Text(verbatim: NCopy.t("Add", "Əlavə et")))
        }
    }

    /// Glow levels with the slow pulse applied to the muscles in `pulsing`.
    static func pulse(_ levels: [BodyRegion: Double], _ p: Set<BodyRegion>, _ wave: Double) -> [BodyRegion: Double] {
        guard !p.isEmpty, wave < 1 else { return levels }
        var out = levels
        for r in p { out[r] = (out[r] ?? 1) * wave }
        return out
    }

    private func pulsedLevels(_ wave: Double) -> [BodyRegion: Double] {
        let p = pulsing
        guard !p.isEmpty, !reduceMotion else { return levels }
        var out = levels
        for r in p { out[r] = (out[r] ?? 1) * wave }
        return out
    }

    /// A · Front/back as a 3D turn: rotate to the edge, swap side, rotate in. Plain swap with Reduce Motion or the old artwork.
    private func flip() {
        guard ownArt, !reduceMotion else {
            withAnimation(.easeInOut(duration: 0.25)) { front.toggle() }
            return
        }
        withAnimation(.easeIn(duration: 0.2)) { turn = 90 } completion: {
            front.toggle()
            turn = -90
            withAnimation(.easeOut(duration: 0.32)) { turn = 0 }
        }
    }

    /// A · depth: soft light behind the body and a shadow under the feet.
    private var depthLight: some View {
        ZStack {
            Circle()
                .fill(RadialGradient(colors: [Color(hex: "2DD4BF").opacity(0.20), .clear], center: .center, startRadius: 0, endRadius: 150))
                .frame(width: compact ? 200 : 300, height: compact ? 200 : 300)
                .offset(y: -40)
            Ellipse()
                .fill(RadialGradient(colors: [Color.black.opacity(0.6), .clear], center: .center, startRadius: 0, endRadius: 85))
                .frame(width: compact ? 120 : 170, height: 22)
                .offset(y: figureH / 2 - 8)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// B's recovery forecast inside Bərpa: slide up to +48 h to see which muscles will be ready.
    private var forecastSlider: some View {
        VStack(spacing: 2) {
            HStack {
                Text(Tr.t("Recovery forecast"))
                    .font(.pulse(size: 13, weight: .semibold)).foregroundColor(Pulse.textSecondary)
                Spacer()
                Text(verbatim: forecastHours == 0 ? Tr.t("now") : "+" + Tr.f("%lld h", Int(forecastHours)))
                    .font(.pulse(size: 15, weight: .bold, design: .rounded)).monospacedDigit()
                    .foregroundColor(Color(hex: "2DD4BF"))
            }
            Slider(value: $forecastHours, in: 0...48, step: 6)
                .tint(Color(hex: "2DD4BF"))
                .frame(minHeight: 44)
                .accessibilityLabel(Tr.t("Recovery forecast"))
                .accessibilityValue(forecastHours == 0 ? Tr.t("now") : "+" + Tr.f("%lld h", Int(forecastHours)))
        }
        .padding(.horizontal, 12).padding(.vertical, 6)
        .background(RoundedRectangle(cornerRadius: 16).fill(Pulse.ink.opacity(0.05)))
    }

    /// Prototype H3 card: soft teal glow behind the body (homex.css .hxhero). Old look when the own render is missing.
    @ViewBuilder private var heroBackground: some View {
        if ownArt {
            RoundedRectangle(cornerRadius: 26).fill(
                EllipticalGradient(stops: [.init(color: Color.adaptive(dark: "173235", light: "D6F1EE"), location: 0),
                                           .init(color: Color.adaptive(dark: "12161F", light: "ECF2F4"), location: 0.55),
                                           .init(color: Color.adaptive(dark: "0F1219", light: "F4F5F8"), location: 1)],
                                   center: UnitPoint(x: 0.5, y: 0.42), startRadiusFraction: 0, endRadiusFraction: 0.6))
        } else {
            RoundedRectangle(cornerRadius: 22).fill(Pulse.surfaceFallback)
        }
    }

    private var legend: some View {
        HStack(spacing: 14) {
            switch mode {
            case .week:
                if ownArt {
                    dot(Self.protoRed, "A lot"); dot(Self.protoGreen, "Good"); dot(Self.protoGrey, "Little")
                } else {
                    dot(Pulse.warning, "Little"); dot(Pulse.positive, "Good"); dot(Pulse.critical, "A lot")
                }
            case .recovery:
                if ownArt {
                    dot(Self.protoGreen, "Ready"); dot(Self.protoAmber, "Tired"); dot(Self.protoRed, "Resting")
                } else {
                    dot(Pulse.critical, "Resting"); dot(Pulse.warning, "Tired"); dot(Pulse.positive, "Ready")
                }
            case .today:
                dot(ownArt ? Self.protoToday : Pulse.energy, "Worked today")
            }
        }
        .font(.pulse(size: 13)).foregroundColor(Pulse.textSecondary)
    }

    private func dot(_ c: Color, _ t: String) -> some View {
        HStack(spacing: 5) { Circle().fill(c).frame(width: 8, height: 8); Text(Tr.t(t)) }
    }
}

extension BodyRegion: Identifiable { var id: String { rawValue } }

/// Tap a muscle (option B, docs/mocks/next6.html #v-b): two bars, sets of the last 7 days vs the good range
/// and how rested it is, then one action. Small sheet so the body stays visible.
struct HomeMuscleSheet: View {
    @Environment(\.dismiss) private var dismiss
    let region: BodyRegion
    let sets: Double
    let recovery: Double?
    let last: Date?
    let low: Double
    let high: Double
    /// Hours until fully recovered (0 = recovered, nil = no recent workout).
    var hoursLeft: Int? = nil
    /// Last workout + recovery hours (HomeBodyHero.readyAt). nil once recovered.
    var readyAt: Date? = nil
    /// The workouts and sets behind the week number, newest first (MuscleWork.breakdown).
    var days: [MuscleDay] = []
    @State private var showPicker = false

    private var name: String { Tr.t(region.displayName) }
    private var setsInt: Int { Int(sets.rounded()) }
    private var setsUnit: String { DeepL10n.t("sets", az: "set", tr: "set", ru: "подх.") }

    /// Bar 1 scale: a little past the top of the good range (or past the value if higher).
    private var scaleMax: Double { max(high * 1.2, sets * 1.05, 1) }

    /// Same thresholds as the body's Bərpa colours.
    private var recoveryColor: Color {
        guard let p = recovery else { return Pulse.ink.opacity(0.18) }
        return p >= 90 ? HomeBodyHero.protoGreen : p >= 55 ? HomeBodyHero.protoAmber : HomeBodyHero.protoRed
    }

    /// The whole number on screen. Colour and action follow it, so "10 / 10–20" is never called "add more".
    private var shownSets: Double { Double(setsInt) }

    private var setsColor: Color {
        shownSets > high ? HomeBodyHero.protoRed : shownSets >= low ? HomeBodyHero.protoGreen : HomeBodyHero.protoGrey
    }

    /// Never "100 %" while hours of recovery are still left (99.6 % used to round up next to "1 h").
    private var recoveryText: String {
        guard let r = recovery else { return "—" }
        var v = Int(r.rounded())
        if (hoursLeft ?? 0) > 0 { v = min(v, 99) }
        return "\(v) %"
    }

    private var fullRecoveryText: String {
        guard let h = hoursLeft else { return "—" }
        return h > 0 ? Tr.t("Full recovery in") + " " + Tr.f("%lld h", h) : Tr.t("Recovered")
    }

    /// Expected time the muscle is fully rested (same calc as `hoursLeft`). nil once recovered.
    private var recoveredAt: Date? {
        if let readyAt { return readyAt }
        guard let h = hoursLeft, h > 0 else { return nil }
        return Date.now.addingTimeInterval(Double(h) * 3600)
    }

    /// "Yesterday 19:10" / "Today 08:30" / "Tomorrow 13:00", else weekday and time.
    private func when(_ d: Date) -> String {
        let cal = Calendar.current
        let time = d.formatted(date: .omitted, time: .shortened)
        if cal.isDateInToday(d) { return DeepL10n.t("Today", az: "Bu gün", tr: "Bugün", ru: "Сегодня") + " " + time }
        if cal.isDateInYesterday(d) { return DeepL10n.t("Yesterday", az: "Dünən", tr: "Dün", ru: "Вчера") + " " + time }
        if cal.isDateInTomorrow(d) { return DeepL10n.t("Tomorrow", az: "Sabah", tr: "Yarın", ru: "Завтра") + " " + time }
        // Dec 30 (Emin's screenshot "2 yan, Ş., 20:43"): the full weekday within a week, no abbreviations.
        if let days = cal.dateComponents([.day], from: cal.startOfDay(for: .now), to: cal.startOfDay(for: d)).day,
           abs(days) < 7 {
            let idx = (cal.component(.weekday, from: d) + 5) % 7
            let names = ProgressC3L10n.weekdayFull
            if idx >= 0 && idx < names.count { return names[idx] + " " + time }
        }
        return "\(cal.component(.day, from: d)) " + ProgressC3L10n.monthName(d) + " " + time
    }

    private enum Action { case add, ease, good }
    /// Same cut-offs as the body's Həftə colours (red from `high`), on the number shown.
    private var action: Action { shownSets < low ? .add : shownSets > high ? .ease : .good }
    private var actionText: String {
        switch action {
        case .add: return Tr.f("Add %@ to your plan this week", name.lowercased())
        case .ease: return Tr.f("Ease off %@ this week", name.lowercased())
        case .good: return Tr.t("This muscle is in the good range")
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: HomeSpace.cardGap) {
                HStack {
                    Text(verbatim: name).font(.pulse(size: 22, weight: .bold, design: .rounded)).foregroundColor(Pulse.textPrimary)
                    Spacer()
                    Button(Tr.t("Close")) { dismiss() }.frame(minHeight: 44)
                }
                // Dec 30 (Emin's pick C · İki kart + gün xətti): sets and recovery side by side, then the
                // workouts behind the number. The old bars are kept below (unused) for reference.
                statTiles
                if !days.isEmpty { dayLine }
                actionButton
                // Gym Guide 3A (Emin: "Əzələyə toxun: A 3 tab"): warm-up, exercises and stretches for this muscle.
                MuscleMovesTabs(region: region).padding(.top, 4)
            }
            .padding(.horizontal, HomeSpace.edge).padding(.top, 16).padding(.bottom, 12)
        }
        .background(Pulse.canvasFallback.ignoresSafeArea())
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    // MARK: C · two tiles

    private func ring(_ value: Double, _ color: Color, _ label: String) -> some View {
        ZStack {
            Circle().stroke(Pulse.ink.opacity(0.12), lineWidth: 5)
            Circle().trim(from: 0, to: CGFloat(min(1, max(0, value))))
                .stroke(color, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                .rotationEffect(.degrees(-90))
            Text(verbatim: label)
                .font(.pulse(size: label.count > 3 ? 13 : 17, weight: .bold, design: .rounded)).monospacedDigit()
                .foregroundColor(Pulse.textPrimary)
                .lineLimit(1).minimumScaleFactor(0.7)
                .padding(.horizontal, 4)
        }
        .frame(width: 52, height: 52)
    }

    private func tile<Right: View>(_ title: String, @ViewBuilder content: () -> Right) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(verbatim: title).font(.pulse(size: 13)).foregroundColor(Pulse.textSecondary).lineLimit(1)
            content()
        }
        .padding(HomeSpace.cardPadding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Pulse.surfaceFallback))
    }

    private var statTiles: some View {
        HStack(alignment: .top, spacing: HomeSpace.gridGap) {
            tile(DeepL10n.t("Sets · 7 days", az: "Set · 7 gün", tr: "Set · 7 gün", ru: "Подходы · 7 дн.")) {
                HStack(spacing: 12) {
                    ring(shownSets / max(1, high), setsColor, "\(setsInt)")
                    VStack(alignment: .leading, spacing: 2) {
                        Text(verbatim: "\(Int(low))–\(Int(high))").font(.pulse(size: 15, weight: .semibold)).monospacedDigit()
                            .foregroundColor(Pulse.textPrimary)
                        Text(verbatim: NCopy.t("good", "yaxşı")).font(.pulse(size: 13)).foregroundColor(Pulse.textSecondary)
                    }
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(DeepL10n.t("Sets · last 7 days", az: "Set · son 7 gün", tr: "Set · son 7 gün", ru: "Подходы · 7 дней"))
            .accessibilityValue("\(setsInt) / \(Int(low))–\(Int(high)) " + setsUnit)

            tile(Tr.t("Recovery")) {
                if recovery == nil && last == nil {
                    // Dec 27: say it in words instead of dashes.
                    Text(verbatim: NCopy.t("Not trained recently, fully rested", "Son vaxtlar işlənməyib, tam dincdir"))
                        .font(.pulse(size: 13)).foregroundColor(Pulse.textSecondary).lineLimit(3)
                        .frame(minHeight: 52, alignment: .leading)
                } else {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 12) {
                            ring((recovery ?? 0) / 100, recoveryColor, recoveryText.replacingOccurrences(of: " ", with: ""))
                            VStack(alignment: .leading, spacing: 2) {
                                if let at = recoveredAt {
                                    Text(verbatim: NCopy.t("Ready", "Hazır")).font(.pulse(size: 13)).foregroundColor(Pulse.textSecondary)
                                    Text(verbatim: when(at)).font(.pulse(size: 13, weight: .semibold)).foregroundColor(Pulse.textPrimary)
                                        .lineLimit(2).minimumScaleFactor(0.85)
                                } else {
                                    Text(Tr.t("Recovered")).font(.pulse(size: 13, weight: .semibold)).foregroundColor(Pulse.textPrimary)
                                }
                            }
                        }
                        if (hoursLeft ?? 0) > 0 {
                            Text(verbatim: fullRecoveryText).font(.pulse(size: 13)).monospacedDigit()
                                .foregroundColor(Pulse.textSecondary).lineLimit(2)
                        }
                        // "Son məşq" stays when the day line can't show it (last workout older than 7 days).
                        if days.isEmpty, let last {
                            Text(verbatim: Tr.t("Last trained") + ": " + when(last)).font(.pulse(size: 13))
                                .foregroundColor(Pulse.textSecondary).lineLimit(2)
                        }
                    }
                }
            }
            .accessibilityElement(children: .combine)
        }
    }

    // MARK: C · the workouts behind the number

    private var dayLine: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(days.enumerated()), id: \.element.id) { i, day in
                HStack(alignment: .top, spacing: 12) {
                    VStack(spacing: 0) {
                        Circle().fill(i == 0 ? Pulse.energy : Pulse.textTertiary).frame(width: 12, height: 12).padding(.top, 2)
                        if i < days.count - 1 {
                            Rectangle().fill(Pulse.ink.opacity(0.14)).frame(width: 2).frame(maxHeight: .infinity)
                        }
                    }
                    .frame(width: 12)
                    VStack(alignment: .leading, spacing: 8) {
                        Text(verbatim: when(day.date)).font(.pulse(size: 13, weight: .semibold)).foregroundColor(Pulse.textSecondary)
                        ForEach(day.items) { item in setRow(item) }
                    }
                    .padding(.bottom, i < days.count - 1 ? 16 : 0)
                }
            }
        }
        .accessibilityElement(children: .contain)
    }

    private func setRow(_ item: MuscleSetItem) -> some View {
        let lib = ExerciseLibraryMatcher.match(name: item.name)
        let hasPicture = lib?.thumbnailURL != nil || lib?.localIllustrationAssetName != nil
        return HStack(spacing: 12) {
            Exercise3DThumbnail(name: lib?.name ?? item.name, hasPicture: hasPicture) {
                if hasPicture {
                    CachedAsyncImage(url: lib?.thumbnailURL, contentMode: .fill, targetSize: CGSize(width: 96, height: 96),
                                     localAssetName: lib?.localIllustrationAssetName)
                } else {
                    MusclePlaceholder(muscle: lib?.primaryMuscles.first ?? "", iconSize: 20)
                }
            }
            .frame(width: 48, height: 48)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(verbatim: Tr.exercise(item.name)).font(.pulse(size: 15, weight: .semibold))
                        .foregroundColor(Pulse.textPrimary).lineLimit(1).minimumScaleFactor(0.85)
                    Text(verbatim: MuscleWork.pointsText(item.points)).font(.pulse(size: 14, weight: .bold, design: .rounded))
                        .monospacedDigit().foregroundColor(HomeBodyHero.protoGreen)
                }
                Text(verbatim: item.sets.joined(separator: " · ")).font(.pulse(size: 13)).monospacedDigit()
                    .foregroundColor(Pulse.textSecondary).lineLimit(2)
            }
            Spacer(minLength: 0)
        }
        .frame(minHeight: 52)
        .accessibilityElement(children: .combine)
    }

    // MARK: Bar 1 · sets of the last 7 days vs the good range

    private var setsBand: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text(verbatim: DeepL10n.t("Sets · last 7 days", az: "Set · son 7 gün", tr: "Set · son 7 gün", ru: "Подходы · 7 дней"))
                    .font(.pulse(size: 14)).foregroundColor(Pulse.textSecondary)
                Spacer(minLength: 8)
                Text(verbatim: "\(setsInt)").font(.pulse(size: 20, weight: .bold, design: .rounded)).monospacedDigit()
                    .foregroundColor(Pulse.textPrimary)
                Text(verbatim: "/ \(Int(low))–\(Int(high)) " + setsUnit).font(.pulse(size: 14)).monospacedDigit()
                    .foregroundColor(Pulse.textSecondary)
            }
            GeometryReader { g in
                let w = g.size.width
                let x0 = w * CGFloat(low / scaleMax)
                let x1 = w * CGFloat(high / scaleMax)
                let mx = min(max(w * CGFloat(sets / scaleMax), 5), w - 5)
                ZStack(alignment: .leading) {
                    Capsule().fill(Pulse.ink.opacity(0.08))
                    Rectangle().fill(HomeBodyHero.protoGreen.opacity(0.32))
                        .frame(width: max(0, x1 - x0)).offset(x: x0)
                    Capsule().fill(setsColor).frame(width: 4, height: 18)
                        .overlay(Capsule().stroke(Color.black.opacity(0.4), lineWidth: 1))
                        .offset(x: mx - 2)
                }
                .frame(height: 10)
                .frame(maxHeight: .infinity)
            }
            .frame(height: 18)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(DeepL10n.t("Sets · last 7 days", az: "Set · son 7 gün", tr: "Set · son 7 gün", ru: "Подходы · 7 дней"))
        .accessibilityValue("\(setsInt) / \(Int(low))–\(Int(high)) " + setsUnit)
    }

    // MARK: Bar 2 · recovery

    @ViewBuilder private var recoveryBand: some View {
        if recovery == nil && last == nil {
            // Dec 27 (Emin's screenshot: "Bərpa — · —", "Son məşq —"): say it in words instead of dashes.
            HStack(spacing: 8) {
                Image(systemName: "moon.zzz").foregroundColor(Pulse.textSecondary)
                Text(verbatim: NCopy.t("Not trained recently, fully rested", "Son vaxtlar işlənməyib, tam dincdir"))
                    .font(.pulse(size: 15)).foregroundColor(Pulse.textSecondary)
            }
            .frame(minHeight: 44)
        } else {
            recoveryBars
        }
    }

    private var recoveryBars: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text(Tr.t("Recovery")).font(.pulse(size: 14)).foregroundColor(Pulse.textSecondary)
                Spacer(minLength: 8)
                Text(verbatim: recoveryText).font(.pulse(size: 20, weight: .bold, design: .rounded)).monospacedDigit()
                    .foregroundColor(Pulse.textPrimary)
                Text(verbatim: "· " + fullRecoveryText).font(.pulse(size: 14)).monospacedDigit()
                    .foregroundColor(Pulse.textSecondary).lineLimit(1).minimumScaleFactor(0.8)
            }
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(Pulse.ink.opacity(0.08))
                    Capsule().fill(recoveryColor)
                        .frame(width: g.size.width * CGFloat(min(100, max(0, recovery ?? 0)) / 100))
                }
            }
            .frame(height: 10)
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(Tr.t("Last trained")).font(.pulse(size: 13)).foregroundColor(Pulse.textTertiary)
                    Text(verbatim: last.map { when($0) } ?? "—").font(.pulse(size: 13, weight: .semibold)).foregroundColor(Pulse.textPrimary)
                }
                Spacer(minLength: 8)
                if let at = recoveredAt {
                    VStack(alignment: .trailing, spacing: 1) {
                        Text(verbatim: DeepL10n.t("Recovered by", az: "Bərpa olunacaq", tr: "Toparlanma", ru: "Восстановится"))
                            .font(.pulse(size: 13)).foregroundColor(Pulse.textTertiary)
                        Text(verbatim: when(at)).font(.pulse(size: 13, weight: .semibold)).foregroundColor(Pulse.textPrimary)
                    }
                }
            }
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: Action

    @ViewBuilder private var actionButton: some View {
        if action == .good {
            // Status, not a task: nothing to change in the plan.
            Label(actionText, systemImage: "checkmark.circle.fill")
                .font(.pulse(size: 15, weight: .semibold)).foregroundColor(HomeBodyHero.protoGreen)
                .frame(maxWidth: .infinity, minHeight: 48)
                .background(Capsule().fill(Pulse.ink.opacity(0.06)))
        } else {
            Button {
                Haptics.select()
                // Dec 27 (Emin): open the exercise list filtered to this muscle and add from there,
                // instead of jumping to the Məşq tab.
                showPicker = true
            } label: {
                HStack(spacing: 6) {
                    Text(verbatim: actionText).lineLimit(2).multilineTextAlignment(.center)
                    Image(systemName: "chevron.right").font(.pulse(size: 12, weight: .semibold))
                }
                .font(.pulse(size: 15, weight: .semibold)).foregroundColor(Pulse.aiText)
                .frame(maxWidth: .infinity, minHeight: 48)
                .padding(.horizontal, 12)
                .background(Capsule().fill(Pulse.ink.opacity(0.06)))
                .overlay(Capsule().stroke(Pulse.aiText.opacity(0.35), lineWidth: 1))
            }
            .buttonStyle(.plain)
            .sheet(isPresented: $showPicker) { MuscleExercisePickerSheet(region: region) }
        }
    }
}
