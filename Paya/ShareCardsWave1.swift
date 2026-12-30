import SwiftUI

// Wave 1: small post-workout cards. 1 stats sticker, 2 heart-rate signature, 3 "I lifted a...",
// 4 new PR, 5 receipt, 7 session label, 9 week strip, 16 milestones.

enum ShareCardsWave1 {

    static var cards: [ShareCardSpec] { [
        ShareCardSpec(id: "1", name: Tr.t("Stats sticker"), wave: 1, needs: [.workout], usesPhoto: true) { s, d, p in s == .a ? stats1A(d, p) : stats1B(d, p) },
        ShareCardSpec(id: "3", name: Tr.t("I lifted a..."), wave: 1, needs: [.workout]) { s, d, _ in s == .a ? lifted3A(d) : lifted3B(d) },
        ShareCardSpec(id: "4", name: Tr.t("New PR"), wave: 1, needs: [.workout], prOnly: true) { s, d, _ in s == .a ? pr4A(d) : pr4B(d) },
        ShareCardSpec(id: "5", name: Tr.t("Workout receipt"), wave: 1, needs: [.workout], usesPhoto: true) { s, d, p in s == .a ? receipt5A(d) : receipt5B(d, p) },
        ShareCardSpec(id: "9", name: Tr.t("This week"), wave: 1, needs: [.week]) { s, d, _ in s == .a ? week9A(d) : week9B(d) },
        ShareCardSpec(id: "7", name: Tr.t("Session label"), wave: 1, needs: [.workout]) { s, d, _ in s == .a ? label7A(d) : label7B(d) },
        ShareCardSpec(id: "2", name: Tr.t("Heart-rate signature"), wave: 1, needs: [.workout, .hr]) { s, d, _ in s == .a ? hr2A(d) : hr2B(d) },
        ShareCardSpec(id: "16", name: Tr.t("Milestone"), wave: 2, needs: [.lifetime], milestoneOnly: true) { s, d, _ in s == .a ? mile16A(d) : mile16B(d) },
    ] }

    // MARK: 1 Stats sticker (over the user's photo; with no photo it is a transparent sticker)

    static func stats1A(_ d: ShareCardData, _ photo: UIImage?) -> AnyView {
        scCard(Tr.t("Stats sticker"), bg: AnyView(photoBG(photo)), grain: false) {
            VStack {
                Spacer()
                VStack(alignment: .leading, spacing: 8) {
                    Text(d.title).font(SC.big(22))
                    HStack(spacing: 14) {
                        stat(d.clock, Tr.t("time")); stat(d.v(d.volumeKg), "kg")
                        if let a = d.avgHR { stat(d.n("\(a)"), Tr.t("avg bpm")) }
                        if let k = d.peakHR { stat(d.n("\(k)"), Tr.t("peak")) }
                    }
                    if d.has(.hr) { SCLine(values: d.hrSeries, zoneColors: true, maxHR: max(190, Double(d.peakHR ?? 190))).frame(height: 34) }
                }
                .foregroundColor(.white).padding(14)
                .background(.black.opacity(photo == nil ? 0.0 : 0.45)).clipShape(RoundedRectangle(cornerRadius: 16))
            }
        }
    }

    static func stats1B(_ d: ShareCardData, _ photo: UIImage?) -> AnyView {
        scCard(Tr.t("Stats sticker"), bg: AnyView(photoBG(photo)), grain: false) {
            VStack(spacing: 4) {
                Spacer()
                Text(d.tonnes(d.volumeKg)).font(SC.big(96)).minimumScaleFactor(0.5)
                Text(Tr.t("tonnes lifted")).font(SC.mono(13))
                Text("\(d.clock)" + (d.avgHR.map { " · " + d.n("\($0)") + " bpm" } ?? "")).font(SC.body(15)).opacity(0.85)
                Spacer().frame(height: 20)
            }
            .foregroundColor(.white).shadow(color: .black.opacity(0.5), radius: 8)
        }
    }

    // MARK: 3 I lifted a...

    private static let things: [(name: String, plural: String, kg: Double)] = [
        ("car", "cars", 1500), ("city bus", "city buses", 12000), ("grand piano", "grand pianos", 300),
        ("horse", "horses", 500), ("elephant", "elephants", 5000), ("fridge", "fridges", 80)
    ]
    /// Picks the object that gives a round, readable count (1...24).
    static func pickThing(_ kg: Double) -> (name: String, plural: String, count: Int)? {
        var best: (String, String, Int, Double)?
        for t in things {
            let c = kg / t.kg
            guard c >= 1, c <= 24 else { continue }
            let n = Int(c.rounded()); let err = abs(c - Double(n)) / c
            if best == nil || err < best!.3 { best = (t.name, t.plural, n, err) }
        }
        return best.map { ($0.0, $0.1, $0.2) }
    }

    static func lifted3A(_ d: ShareCardData) -> AnyView {
        let t = pickThing(d.volumeKg)
        return scCard(Tr.t("I lifted a..."), dark: false, bg: scBG(SC.coral)) {
            VStack(spacing: 14) {
                Spacer()
                Text(t.map { Tr.f("I lifted %lld %@", $0.count, $0.count == 1 ? $0.name : $0.plural) } ?? Tr.t("I lifted a lot"))
                    .font(SC.big(36)).multilineTextAlignment(.center).foregroundColor(SC.ink)
                if let t, !d.hideNumbers {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 4), spacing: HomeSpace.gridGap) {
                        ForEach(0..<t.count, id: \.self) { _ in Image(systemName: "car.fill").font(.system(size: 30)).foregroundColor(SC.ink) }
                    }
                }
                Text("\(d.v(d.volumeKg)) kg").font(SC.mono(14)).foregroundColor(SC.ink.opacity(0.7))
                Spacer()
            }
        }
    }

    static func lifted3B(_ d: ShareCardData) -> AnyView {
        let t = pickThing(d.volumeKg)
        return scCard(Tr.t("I lifted a..."), dark: false, bg: scBG(SC.paper)) {
            VStack(spacing: 10) {
                Spacer()
                SCArt(name: "lift_bus", fallback: "🚌", size: 190, glow: SC.coral)
                Text("\(d.v(d.volumeKg)) kg").font(SC.big(44)).foregroundColor(SC.ink)
                Text(t.map { "≈ \($0.count) \($0.count == 1 ? $0.name : $0.plural)" } ?? "")
                    .font(SC.mono(15)).foregroundColor(SC.ink.opacity(0.7))
                Spacer()
            }
        }
    }

    // MARK: 4 New PR

    static func pr4A(_ d: ShareCardData) -> AnyView {
        let p = d.prs.max { $0.newKg < $1.newKg }
        return scCard(Tr.t("New PR"), bg: scBG(SC.ink)) {
            VStack(alignment: .leading, spacing: 10) {
                Spacer()
                Text(Tr.t("NEW PERSONAL BEST")).font(SC.mono(12)).foregroundColor(SC.lime)
                Text(p?.name ?? "").font(SC.big(22)).foregroundColor(.white)
                Text(d.v(p?.newKg ?? 0)).font(SC.big(120)).foregroundColor(SC.lime).minimumScaleFactor(0.5)
                Text(Tr.f("was %@ kg", d.v(p?.oldKg ?? 0))).font(SC.body(16)).foregroundColor(.white.opacity(0.7))
                if let p, p.trend.count > 2 { SCLine(values: p.trend, fill: true).frame(height: 60) }
                Spacer()
            }.frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    static func pr4B(_ d: ShareCardData) -> AnyView {
        let p = d.prs.max { $0.newKg < $1.newKg }
        return scCard(Tr.t("New PR"), dark: false, bg: scBG(SC.paper)) {
            VStack(spacing: 12) {
                Spacer()
                ZStack {
                    Circle().fill(SC.lime).frame(width: 190, height: 190)
                    Circle().stroke(SC.ink, lineWidth: 4).frame(width: 170, height: 170)
                    VStack { Image(systemName: "medal.fill").font(.system(size: 32)); Text(d.v(p?.newKg ?? 0)).font(SC.big(56)); Text("kg").font(SC.mono(13)) }
                        .foregroundColor(SC.ink)
                }
                Text(p?.name ?? "").font(SC.big(24)).foregroundColor(SC.ink)
                Spacer()
            }
        }
    }

    // MARK: 5 Receipt

    static func receipt5A(_ d: ShareCardData) -> AnyView { receiptBody(d, tilted: false, photo: nil) }
    static func receipt5B(_ d: ShareCardData, _ photo: UIImage?) -> AnyView { receiptBody(d, tilted: true, photo: photo) }

    private static func receiptBody(_ d: ShareCardData, tilted: Bool, photo: UIImage?) -> AnyView {
        let lines = Array(d.exerciseLines.prefix(tilted ? 6 : 10))
        let sum = d.exerciseLines.reduce(0) { $0 + $1.total }
        let paper = VStack(alignment: .leading, spacing: 5) {
            Text("PAYA").font(SC.mono(18)).frame(maxWidth: .infinity)
            Text(d.dateText.uppercased()).font(SC.mono(11)).frame(maxWidth: .infinity)
            Divider().overlay(SC.ink)
            ForEach(lines) { l in
                HStack {
                    Text("\(l.name) \(l.sets)x\(d.n("\(l.reps)")) @\(d.v(l.kg))").lineLimit(1)
                    Spacer(minLength: 4)
                    Text(d.n(Int(l.total).formatted()))
                }.font(SC.mono(tilted ? 9 : 11))
            }
            if d.exerciseLines.count > lines.count { Text("+ \(d.exerciseLines.count - lines.count) …").font(SC.mono(11)) }
            Divider().overlay(SC.ink)
            HStack { Text("TOTAL KG"); Spacer(); Text(d.n(Int(sum).formatted())) }.font(SC.mono(13))
            HStack { Text("TIME"); Spacer(); Text(d.clock) }.font(SC.mono(11))
            if let a = d.avgHR { HStack { Text("AVG BPM"); Spacer(); Text(d.n("\(a)")) }.font(SC.mono(11)) }
            HStack(spacing: 2) { ForEach(0..<30, id: \.self) { i in Rectangle().fill(SC.ink).frame(width: CGFloat(1 + (i * 7) % 3), height: 26) } }.frame(maxWidth: .infinity)
            Text("PAID IN SWEAT").font(SC.mono(12)).frame(maxWidth: .infinity)
        }
        .foregroundColor(SC.ink).padding(16)
        .background(Color(hex: "FBFAF5")).shadow(color: .black.opacity(0.25), radius: 8, y: 4)
        return scCard(Tr.t("Workout receipt"), dark: false, bg: tilted ? AnyView(photoBG(photo, tint: SC.coral)) : scBG(Color(hex: "D9D4C7")), grain: !tilted) {
            if tilted { paper.scaleEffect(0.82).rotationEffect(.degrees(-5)) } else { paper }
        }
    }

    // MARK: 9 Week strip

    static func week9A(_ d: ShareCardData) -> AnyView {
        let names = Tr.t("M,T,W,T,F,S,S").components(separatedBy: ",")
        return scCard(Tr.t("This week"), dark: false, bg: scBG(SC.lime)) {
            VStack(spacing: 18) {
                Spacer()
                HStack(spacing: 8) {
                    ForEach(0..<7, id: \.self) { i in
                        VStack(spacing: 6) {
                            Circle().fill(d.weekDays[i] ? SC.ink : SC.ink.opacity(0.12)).frame(width: 36, height: 36)
                            Text(names[i]).font(SC.mono(11))
                        }
                    }
                }
                Text(Tr.f("%@ workouts this week", d.n("\(d.weekSessions)"))).font(SC.big(30)).multilineTextAlignment(.center)
                if d.streakWeeks > 1 { Text(Tr.f("%@ weeks in a row", d.n("\(d.streakWeeks)"))).font(SC.mono(14)) }
                Spacer()
            }.foregroundColor(SC.ink)
        }
    }

    static func week9B(_ d: ShareCardData) -> AnyView {
        scCard(Tr.t("This month"), bg: scBG(SC.ink)) {
            VStack(spacing: 14) {
                Spacer()
                Text(d.monthName.uppercased()).font(SC.mono(13)).foregroundColor(SC.lime)
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 7), spacing: 6) {
                    ForEach(1...max(28, d.daysInMonth), id: \.self) { day in
                        RoundedRectangle(cornerRadius: 6).fill(d.monthTrained.contains(day) ? SC.lime : Color.white.opacity(0.08))
                            .frame(height: 34)
                            .overlay(Text("\(day)").font(SC.mono(11)).foregroundColor(d.monthTrained.contains(day) ? SC.ink : .white.opacity(0.4)))
                    }
                }
                Text(Tr.f("%@ sessions", d.n("\(d.monthTrained.count)"))).font(SC.big(28)).foregroundColor(.white)
                if d.longestRunDays > 1 { Text(Tr.f("Longest run: %@ days", d.n("\(d.longestRunDays)"))).font(SC.mono(12)).foregroundColor(.white.opacity(0.7)) }
                Spacer()
            }
        }
    }

    // MARK: 7 Session label

    /// Rule table. Reasons come from the user's own numbers, nothing else.
    static func labelFor(_ d: ShareCardData) -> (label: String, reasons: [String]) {
        let mins = max(1, d.durationSec / 60)
        let setsPerMin = Double(d.sets) / Double(mins)
        var reasons: [String] = []
        if d.volumeKg > 8000 { reasons.append(Tr.t("High volume")) }
        if mins >= 70 { reasons.append(Tr.t("Long session")) }
        if let r = d.restRatio, r < 70 { reasons.append(Tr.t("Short rests")) }
        if let r = d.restRatio, r > 150 { reasons.append(Tr.t("Long rests")) }
        if !d.prs.isEmpty { reasons.append(Tr.t("New record")) }
        if setsPerMin > 0.45 { reasons.append(Tr.t("Fast pace")) }
        let label: String
        if !d.prs.isEmpty { label = Tr.t("The Record Breaker") }
        else if d.volumeKg > 8000 && mins >= 60 { label = Tr.t("The Grinder") }
        else if let r = d.restRatio, r < 70 { label = Tr.t("The Sprinter") }
        else if let r = d.restRatio, r > 150 { label = Tr.t("The Technician") }
        else if d.hour < 8 { label = Tr.t("The Early Lifter") }
        else if d.hour >= 20 { label = Tr.t("The Night Shift") }
        else { label = Tr.t("The Steady One") }
        return (label, Array(reasons.prefix(3)))
    }
    static let allLabels = ["The Record Breaker", "The Grinder", "The Sprinter", "The Technician", "The Early Lifter", "The Night Shift", "The Steady One"]

    static func label7A(_ d: ShareCardData) -> AnyView {
        let l = labelFor(d)
        return scCard(Tr.t("Session label"), bg: scBG(Color(hex: "5B3FD1"))) {
            VStack(alignment: .leading, spacing: 12) {
                Spacer()
                Text(Tr.t("TODAY YOU WERE")).font(SC.mono(12)).opacity(0.7)
                Text(l.label).font(SC.big(44)).minimumScaleFactor(0.6)
                ForEach(l.reasons, id: \.self) { r in Label(r, systemImage: "checkmark.circle.fill").font(SC.body(16)) }
                Spacer()
            }.foregroundColor(.white).frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    static func label7B(_ d: ShareCardData) -> AnyView {
        let l = labelFor(d)
        return scCard(Tr.t("Session label"), dark: false, bg: scBG(SC.paper)) {
            VStack(spacing: 10) {
                Spacer()
                ForEach(allLabels, id: \.self) { name in
                    let on = Tr.t(name) == l.label
                    Text(Tr.t(name)).font(SC.big(18)).frame(maxWidth: .infinity).padding(.vertical, 12)
                        .background(on ? SC.lime : SC.ink.opacity(0.06)).foregroundColor(SC.ink)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                        .overlay(RoundedRectangle(cornerRadius: 12).stroke(SC.ink, lineWidth: on ? 3 : 0))
                }
                Spacer()
            }
        }
    }

    // MARK: 2 Heart-rate signature

    static func hr2A(_ d: ShareCardData) -> AnyView {
        scCard(Tr.t("Heart-rate signature"), bg: scBG(SC.ink)) {
            VStack(alignment: .leading, spacing: 12) {
                Spacer()
                Text(d.title.uppercased()).font(SC.mono(12)).foregroundColor(.white.opacity(0.7))
                SCLine(values: d.hrSeries, width: 3.5, zoneColors: true, maxHR: max(190, Double(d.peakHR ?? 190))).frame(height: 220)
                if d.zoneMinutes.count == 5 {
                    HStack(spacing: 4) {
                        ForEach(0..<5, id: \.self) { i in
                            RoundedRectangle(cornerRadius: 3).fill(SC.zones[i])
                                .frame(width: max(6, 300 * CGFloat(d.zoneMinutes[i] / max(1, d.zoneMinutes.reduce(0, +)))), height: 10)
                        }
                    }
                    HStack { ForEach(0..<5, id: \.self) { i in Text("Z\(i + 1) " + d.n("\(Int(d.zoneMinutes[i].rounded()))")).font(SC.mono(11)).foregroundColor(.white.opacity(0.7)); if i < 4 { Spacer() } } }
                }
                HStack(spacing: 16) {
                    if let a = d.avgHR { stat(d.n("\(a)"), Tr.t("avg bpm")) }
                    if let k = d.peakHR { stat(d.n("\(k)"), Tr.t("peak")) }
                    stat(d.clock, Tr.t("time"))
                }.foregroundColor(.white)
                Spacer()
            }
        }
    }

    static func hr2B(_ d: ShareCardData) -> AnyView {
        scCard(Tr.t("Heart-rate signature"), dark: false, bg: scBG(Color(hex: "FFD9E2")), grain: false) {
            VStack(spacing: 12) {
                Spacer()
                ZStack {
                    Canvas { ctx, size in
                        var p = Path()
                        stride(from: 0, through: size.width, by: 12).forEach { x in p.move(to: CGPoint(x: x, y: 0)); p.addLine(to: CGPoint(x: x, y: size.height)) }
                        stride(from: 0, through: size.height, by: 12).forEach { y in p.move(to: CGPoint(x: 0, y: y)); p.addLine(to: CGPoint(x: size.width, y: y)) }
                        ctx.stroke(p, with: .color(Color(hex: "FF7FA0").opacity(0.45)), lineWidth: 0.6)
                    }
                    SCLine(values: d.hrSeries, color: SC.ink, width: 2.5).padding(8)
                }.frame(height: 240).background(Color.white.opacity(0.5)).clipShape(RoundedRectangle(cornerRadius: 8))
                Text(d.title).font(SC.big(22)).foregroundColor(SC.ink)
                if let a = d.avgHR { Text("\(d.n("\(a)")) bpm avg · \(d.clock)").font(SC.mono(12)).foregroundColor(SC.ink.opacity(0.7)) }
                Spacer()
            }
        }
    }

    // MARK: 16 Milestones (only on milestone days)

    static func milestone(_ d: ShareCardData) -> (kind: Int, value: Int)? {
        let counts = [10, 25, 50, 100, 150, 200, 250, 300, 400, 500, 750, 1000]
        if counts.contains(d.lifetimeSessions) { return (0, d.lifetimeSessions) }
        let t = Int(d.lifetimeVolumeKg / 1000)
        let tonnes = [10, 25, 50, 100, 250, 500, 1000]
        if let m = tonnes.last(where: { t >= $0 }), d.lifetimeVolumeKg - d.volumeKg < Double(m) * 1000 { return (1, m) }
        return nil
    }

    static func mile16A(_ d: ShareCardData) -> AnyView {
        let m = milestone(d)
        return scCard(Tr.t("Milestone"), bg: scBG(SC.ink)) {
            VStack(spacing: 14) {
                Spacer()
                ZStack {
                    ForEach(0..<100, id: \.self) { i in
                        Capsule().fill(i < min(100, m?.value ?? 0) ? SC.lime : Color.white.opacity(0.15))
                            .frame(width: 3, height: 14).offset(y: -105).rotationEffect(.degrees(Double(i) * 3.6))
                    }
                    VStack { Text("\(m?.kind == 0 ? m?.value ?? 0 : d.lifetimeSessions)").font(SC.big(64)).foregroundColor(.white)
                        Text(Tr.t("workouts")).font(SC.mono(13)).foregroundColor(SC.lime) }
                }.frame(height: 240)
                Spacer()
            }
        }
    }

    static func mile16B(_ d: ShareCardData) -> AnyView {
        let t = Int(d.lifetimeVolumeKg / 1000)
        let thing = pickThing(d.lifetimeVolumeKg)
        return scCard(Tr.t("Milestone"), dark: false, bg: scBG(SC.coral)) {
            VStack(spacing: 12) {
                Spacer()
                VStack(spacing: 3) { ForEach(0..<5, id: \.self) { i in Capsule().fill(SC.ink).frame(width: CGFloat(150 - i * 14), height: 16) } }
                Text("\(d.n("\(t)")) t").font(SC.big(72)).foregroundColor(SC.ink)
                Text(Tr.t("lifted in total")).font(SC.mono(13)).foregroundColor(SC.ink)
                if let thing { Text("≈ \(thing.count) \(thing.count == 1 ? thing.name : thing.plural)").font(SC.body(16)).foregroundColor(SC.ink.opacity(0.8)) }
                Spacer()
            }
        }
    }

    // MARK: shared bits

    private static func stat(_ v: String, _ l: String) -> some View {
        VStack(alignment: .leading, spacing: 1) { Text(v).font(SC.big(22)); Text(l.uppercased()).font(SC.mono(11)).opacity(0.7) }
    }
    static func photoBG(_ photo: UIImage?, tint: Color = .black) -> some View {
        SCPhoto(image: photo, tint: tint)
    }
}
