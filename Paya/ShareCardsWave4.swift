import SwiftUI

// Wave 4: 14 weekly recap, 19 player card, 11 your year in Paya.
// (Two-profile cards 6, 17, 29 are not here: each profile's data lives on its own phone, so Paya
// cannot show both sides. They stay hidden. See docs/BACKLOG.md.)

enum ShareCardsWave4 {

    static var cards: [ShareCardSpec] { [
        ShareCardSpec(id: "14", name: Tr.t("Weekly recap"), wave: 4, needs: [.week]) { s, d, _ in s == .a ? recap14A(d) : recap14B(d) },
        ShareCardSpec(id: "19", name: Tr.t("Player card"), wave: 4, needs: [.stats], usesPhoto: true) { s, d, p in s == .a ? player19A(d, p) : player19B(d) },
        ShareCardSpec(id: "11", name: Tr.t("Your 2026 in Paya"), wave: 4, needs: [.lifetime], extra: { d in
            let m = Calendar.current.component(.month, from: Date()); return (m == 12 || m == 1) && d.yearSessions >= 5
        }) { s, d, _ in s == .a ? year11A(d) : year11B(d) },
    ] }

    // MARK: 14 Weekly recap

    static func recap14A(_ d: ShareCardData) -> AnyView {
        let sl = d.weekSleep.compactMap { $0 }
        return scCard(Tr.t("Weekly recap"), bg: scBG(SC.ink)) {
            VStack(spacing: 10) {
                Spacer()
                Text(Tr.f("WEEK %lld", d.weekNumber)).font(SC.mono(12)).foregroundColor(SC.lime)
                HStack(spacing: 10) { SCTile(label: Tr.t("Sessions"), value: d.n("\(d.weekSessions)")); SCTile(label: Tr.t("Volume"), value: d.n(d.tonnes(d.weekVolumeKg) + " t"), tint: SC.coral) }
                HStack(spacing: 10) {
                    SCTile(label: Tr.t("Steps"), value: d.n((d.weekSteps ?? 0).formatted()), tint: Color(hex: "7CC4FF"))
                    if !sl.isEmpty { SCTile(label: Tr.t("Sleep avg"), value: d.hideNumbers ? "–" : ShareCardsWave2.hm(sl.reduce(0, +) / Double(sl.count)), tint: Color(hex: "8F7BFF")) }
                }
                if d.streakWeeks > 1 { SCTile(label: Tr.t("Streak"), value: Tr.f("%@ weeks", d.n("\(d.streakWeeks)")), tint: SC.lime) }
                Spacer()
            }
        }
    }

    static func recap14B(_ d: ShareCardData) -> AnyView {
        scCard(Tr.t("Weekly recap"), dark: false, bg: scBG(SC.paper)) {
            VStack(alignment: .leading, spacing: 10) {
                Spacer()
                Text(Tr.f("Week %lld", d.weekNumber)).font(SC.serif(20)).italic().foregroundColor(SC.coral)
                Text(Tr.f("%@ sessions.", d.n("\(d.weekSessions)"))).font(SC.serif(48))
                Text(Tr.f("%@ tonnes lifted.", d.tonnes(d.weekVolumeKg))).font(SC.serif(34))
                if let s = d.weekSteps, s > 0 { Text(Tr.f("%@ steps.", d.n(s.formatted()))).font(SC.serif(34)) }
                Spacer()
            }.foregroundColor(SC.ink).frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    // MARK: 19 Player card. Each stat 0-99 from one written formula (stable week to week)
    //   STR  = 40 + weekly tonnes x 3          END = 40 + sessions x 15 + longest session minutes / 6
    //   STP  = avg daily steps / 12,000 x 99    SLP = avg sleep / target x 99
    //   FUEL = protein-goal days / food days x 99   HAB = streak weeks x 10 + sessions x 15

    static func stats(_ d: ShareCardData) -> [(String, Int)] {
        func cap(_ x: Double) -> Int { max(0, min(99, Int(x.rounded()))) }
        var out: [(String, Int)] = [("STR", cap(40 + d.weekVolumeKg / 1000 * 3)),
                                    ("END", cap(40 + Double(d.weekSessions) * 15 + Double(d.durationSec) / 60 / 6)),
                                    ("HAB", cap(Double(d.streakWeeks) * 10 + Double(d.weekSessions) * 15))]
        let st = d.weekStepDays.compactMap { $0 }
        if st.count >= 3 { out.append(("STP", cap(Double(st.reduce(0, +)) / Double(st.count) / 12000 * 99))) }
        let sl = d.weekSleep.compactMap { $0 }
        if sl.count >= 3 { out.append(("SLP", cap(sl.reduce(0, +) / Double(sl.count) / d.sleepTargetHours * 99))) }
        if d.weekFoodDays >= 2 { out.append(("FUEL", cap(Double(d.weekProteinHitDays) / Double(d.weekFoodDays) * 99))) }
        return out
    }
    static func overall(_ s: [(String, Int)]) -> Int { s.isEmpty ? 0 : s.map { $0.1 }.reduce(0, +) / s.count }

    static func player19A(_ d: ShareCardData, _ photo: UIImage?) -> AnyView {
        let s = stats(d)
        return scCard(Tr.t("Player card"), bg: scBG([Color(hex: "C8A24A"), Color(hex: "7A5C1B")], .topLeading, .bottomTrailing)) {
            VStack(spacing: 8) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading) { Text(d.n("\(overall(s))")).font(SC.big(56)); Text(d.name.uppercased()).font(SC.mono(11)) }
                    Spacer()
                    SCPhoto(image: photo, tint: .white, scrim: false).frame(width: 130, height: 140).clipShape(RoundedRectangle(cornerRadius: 12))
                }
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 4) {
                    ForEach(Array(s.enumerated()), id: \.offset) { _, x in
                        HStack { Text(d.n("\(x.1)")).font(SC.big(22)); Text(x.0).font(SC.mono(13)); Spacer() }
                    }
                }
                Spacer()
            }.foregroundColor(Color(hex: "2B1D05"))
        }
    }

    static func player19B(_ d: ShareCardData) -> AnyView {
        let s = stats(d); let weakest = s.min { $0.1 < $1.1 }
        return scCard(Tr.t("Player card"), bg: scBG(Color(hex: "3A2D0E"))) {
            VStack(alignment: .leading, spacing: 10) {
                Spacer()
                ForEach(Array(s.enumerated()), id: \.offset) { _, x in
                    HStack { Text(x.0).font(SC.mono(13)).frame(width: 44, alignment: .leading)
                        GeometryReader { g in Capsule().fill(Color(hex: "C8A24A")).frame(width: g.size.width * CGFloat(x.1) / 99) }.frame(height: 12)
                        Text(d.n("\(x.1)")).font(SC.mono(13)).frame(width: 30, alignment: .trailing) }
                }
                if let w = weakest { Text(Tr.f("Next to work on: %@", w.0)).font(SC.mono(12)).foregroundColor(SC.lime) }
                Spacer()
            }.foregroundColor(.white)
        }
    }

    // MARK: 11 Your 2026 in Paya (shown only in December and January)

    static func year11A(_ d: ShareCardData) -> AnyView {
        scCard(Tr.f("Your %lld in Paya", d.year), bg: scBG(SC.ink)) {
            VStack(spacing: 12) {
                Spacer()
                Text("\(d.year)").font(.system(size: 96, weight: .black, design: .rounded)).foregroundColor(SC.lime)
                Text(Tr.t("in Paya")).font(SC.mono(14)).foregroundColor(SC.lime)
                HStack(spacing: 10) { SCTile(label: Tr.t("Workouts"), value: d.n("\(d.yearSessions)")); SCTile(label: Tr.t("Tonnes"), value: d.n(d.tonnes(d.yearVolumeKg)), tint: SC.coral) }
                if let t = d.yearTopLift { SCTile(label: Tr.t("Top lift"), value: d.n("\(t.name) \(Int(t.kg)) kg"), tint: SC.lime) }
                Spacer()
            }
        }
    }

    static func year11B(_ d: ShareCardData) -> AnyView {
        let label = ShareCardsWave1.labelFor(d).label
        return scCard(Tr.f("Your %lld in Paya", d.year), dark: false, bg: scBG(SC.lime)) {
            VStack(spacing: 14) {
                Spacer()
                SCHero(emoji: "⏱️", size: 64, glow: SC.ink)
                Text(Tr.t("You were")).font(SC.mono(13))
                Text(label).font(SC.big(40)).multilineTextAlignment(.center)
                if d.streakWeeks > 1 { Text(Tr.f("Longest streak: %@ weeks", d.n("\(d.streakWeeks)"))).font(SC.body(15)) }
                Spacer()
            }.foregroundColor(SC.ink)
        }
    }
}

// Wave 5: 8 muscle map (bars per muscle), 10 moving story (a 3-frame storyboard).

enum ShareCardsWave5 {

    static var cards: [ShareCardSpec] { [
        ShareCardSpec(id: "8", name: Tr.t("Muscle map"), wave: 5, needs: [.workout], extra: { !$0.muscleSets.isEmpty }) { s, d, _ in s == .a ? muscle8A(d) : muscle8B(d) },
        ShareCardSpec(id: "44", name: Tr.t("Protein today"), wave: 5, needs: [.food], extra: { ($0.proteinG ?? 0) > 0 }) { s, d, _ in s == .a ? protein44A(d) : protein44B(d) },
        ShareCardSpec(id: "10", name: Tr.t("Moving story"), wave: 5, needs: [.workout, .hr]) { s, d, _ in s == .a ? story10A(d) : story10B(d) },
    ] }

    // MARK: 44 Protein today (grams vs your own target; shown only when food was logged)

    static func proteinShare(_ d: ShareCardData) -> Double {
        guard let p = d.proteinG, let t = d.proteinTargetG, t > 0 else { return 0 }
        return min(1, p / t)
    }
    static func protein44A(_ d: ShareCardData) -> AnyView {
        let r = proteinShare(d)
        return scCard(Tr.t("Protein today"), bg: scBG(SC.ink)) {
            VStack(spacing: 14) {
                Spacer()
                ZStack {
                    Circle().stroke(Color.white.opacity(0.12), lineWidth: 22).frame(width: 230)
                    Circle().trim(from: 0, to: r).stroke(SC.lime, style: StrokeStyle(lineWidth: 22, lineCap: .round)).frame(width: 230).rotationEffect(.degrees(-90))
                    VStack { Text(d.n("\(Int(d.proteinG ?? 0))")).font(SC.big(64)).foregroundColor(.white); Text(Tr.t("g protein")).font(SC.mono(12)).foregroundColor(SC.lime) }
                }
                if let t = d.proteinTargetG { Text(d.hideNumbers ? Tr.t("Goal") : Tr.f("of %@ g goal", "\(Int(t))")).font(SC.body(16)).foregroundColor(.white.opacity(0.75)) }
                Spacer()
            }
        }
    }
    static func protein44B(_ d: ShareCardData) -> AnyView {
        let r = proteinShare(d)
        return scCard(Tr.t("Protein today"), dark: false, bg: scBG(SC.coral)) {
            VStack(alignment: .leading, spacing: 12) {
                Spacer()
                Text(r >= 1 ? Tr.t("Protein goal: done.") : r >= 0.75 ? Tr.t("Protein goal: almost.") : Tr.t("Protein goal: in progress.")).font(SC.big(34)).foregroundColor(SC.ink)
                GeometryReader { g in
                    ZStack(alignment: .leading) {
                        Capsule().fill(SC.ink.opacity(0.15))
                        Capsule().fill(SC.ink).frame(width: g.size.width * CGFloat(r))
                    }
                }.frame(height: 22)
                Text(d.n("\(Int(d.proteinG ?? 0)) g")).font(SC.big(48)).foregroundColor(SC.ink)
                Spacer()
            }
        }
    }

    // MARK: 8 Muscle map: sets per muscle. (A body drawing is not built; bars show the same thing.)

    static func muscle8A(_ d: ShareCardData) -> AnyView {
        let hi = Double(d.muscleSets.map { $0.sets }.max() ?? 1)
        return scCard(Tr.t("Muscle map"), bg: scBG(SC.ink)) {
            VStack(alignment: .leading, spacing: 8) {
                // Backlog S4 (Dec 18 "8 has no body drawing"): a front figure lit by today's sets.
                SCBodyFigure(sets: d.muscleSets, hot: SC.lime)
                    .frame(maxWidth: .infinity).frame(height: 300)
                Text(Tr.t("SETS PER MUSCLE")).font(SC.mono(12)).foregroundColor(SC.lime)
                ForEach(Array(d.muscleSets.prefix(5).enumerated()), id: \.offset) { _, m in
                    HStack {
                        Text(m.muscle).font(SC.body(14)).frame(width: 96, alignment: .leading).lineLimit(1)
                        GeometryReader { g in Capsule().fill(SC.lime.opacity(0.35 + 0.65 * Double(m.sets) / hi)).frame(width: g.size.width * CGFloat(Double(m.sets) / hi)) }.frame(height: 14)
                        Text(d.n("\(m.sets)")).font(SC.mono(12)).frame(width: 26)
                    }
                }
                Spacer()
            }.foregroundColor(.white)
        }
    }
    static func muscle8B(_ d: ShareCardData) -> AnyView {
        let hi = Double(d.muscleSets.map { $0.sets }.max() ?? 1)
        return scCard(Tr.t("Muscle map"), dark: false, bg: scBG(SC.paper)) {
            VStack(spacing: 10) {
                Spacer()
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                    ForEach(Array(d.muscleSets.prefix(8).enumerated()), id: \.offset) { _, m in
                        VStack { Text(m.muscle).font(SC.body(14)); Text(d.n("\(m.sets)")).font(SC.big(26)) }
                            .frame(maxWidth: .infinity).padding(.vertical, 14).foregroundColor(SC.ink)
                            .background(SC.coral.opacity(0.2 + 0.7 * Double(m.sets) / hi)).clipShape(RoundedRectangle(cornerRadius: 12))
                    }
                }
                Spacer()
            }
        }
    }

    // MARK: 10 Moving story. The finished frame (A) and a storyboard (B). The MP4 export is not built.

    static func story10A(_ d: ShareCardData) -> AnyView { ShareCardsWave1.hr2A(d) }

    static func story10B(_ d: ShareCardData) -> AnyView {
        let n = d.hrSeries.count
        let parts: [(String, [Double])] = [(Tr.t("Warm-up"), Array(d.hrSeries.prefix(n / 3))),
                                           (Tr.t("Peak"), Array(d.hrSeries.dropFirst(n / 3).prefix(n / 3))),
                                           (Tr.t("Cool-down"), Array(d.hrSeries.suffix(n - 2 * (n / 3))))]
        return scCard(Tr.t("Moving story"), bg: scBG(SC.ink)) {
            VStack(spacing: 10) {
                Spacer()
                ForEach(Array(parts.enumerated()), id: \.offset) { _, p in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(p.0.uppercased()).font(SC.mono(11)).foregroundColor(SC.lime)
                        SCLine(values: p.1, zoneColors: true, maxHR: max(190, Double(d.peakHR ?? 190))).frame(height: 70)
                        if let m = p.1.max() { Text(d.n("\(Int(m)) bpm")).font(SC.mono(11)).foregroundColor(.white.opacity(0.7)) }
                    }.padding(10).background(Color.white.opacity(0.06)).clipShape(RoundedRectangle(cornerRadius: 12))
                }
                Spacer()
            }
        }
    }
}


// MARK: - S4 body figure for share card 8 (simple shapes, no photo, works for anyone)

struct SCBodyFigure: View {
    let sets: [(muscle: String, sets: Int)]
    let hot: Color

    private func level(_ keys: [String]) -> Double {
        let hi = Double(max(1, sets.map(\.sets).max() ?? 1))
        let n = sets.filter { m in keys.contains { m.muscle.lowercased().contains($0) } }.map(\.sets).reduce(0, +)
        return min(1, Double(n) / hi)
    }
    private func fill(_ keys: [String]) -> Color {
        let l = level(keys)
        return l > 0 ? hot.opacity(0.35 + 0.65 * l) : Color.white.opacity(0.10)
    }

    var body: some View {
        let chest = fill(["chest", "pec", "sinə"]), sh = fill(["shoulder", "delt", "çiyin"])
        let arms = fill(["bicep", "tricep", "forearm", "arm", "biseps", "triseps", "qol"])
        let core = fill(["ab", "core", "oblique", "qarın"]), back = fill(["back", "lat", "trap", "bel", "kürək"])
        let legs = fill(["leg", "quad", "hamstring", "glute", "calf", "calves", "ayaq", "bud", "baldır"])
        return GeometryReader { g in
            let w = g.size.width, h = g.size.height, cx = w / 2, u = h / 10
            ZStack {
                Circle().fill(Color.white.opacity(0.14)).frame(width: u * 1.1, height: u * 1.1).position(x: cx, y: u * 0.7)
                Capsule().fill(back).frame(width: u * 3.6, height: u * 3.0).position(x: cx, y: u * 2.9)
                RoundedRectangle(cornerRadius: u * 0.4).fill(chest).frame(width: u * 2.6, height: u * 1.2).position(x: cx, y: u * 2.2)
                Circle().fill(sh).frame(width: u * 1.0).position(x: cx - u * 1.75, y: u * 1.75)
                Circle().fill(sh).frame(width: u * 1.0).position(x: cx + u * 1.75, y: u * 1.75)
                Capsule().fill(arms).frame(width: u * 0.7, height: u * 2.8).position(x: cx - u * 2.15, y: u * 3.4)
                Capsule().fill(arms).frame(width: u * 0.7, height: u * 2.8).position(x: cx + u * 2.15, y: u * 3.4)
                RoundedRectangle(cornerRadius: u * 0.3).fill(core).frame(width: u * 1.8, height: u * 1.7).position(x: cx, y: u * 3.75)
                Capsule().fill(legs).frame(width: u * 0.95, height: u * 4.6).position(x: cx - u * 0.6, y: u * 7.2)
                Capsule().fill(legs).frame(width: u * 0.95, height: u * 4.6).position(x: cx + u * 0.6, y: u * 7.2)
            }
        }
        .accessibilityHidden(true)
    }
}
