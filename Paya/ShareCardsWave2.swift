import SwiftUI

// Wave 2: cards for other moments. 20 texts from my body, 35 gym bingo, 33 patch notes,
// 36 guess my number, 18 ready battery, 13 sleep strip, 15 plate sticker, 12 walk as a journey.
// Funny lines are templates: each line is used only when its own data is true.

enum ShareCardsWave2 {

    static var cards: [ShareCardSpec] { [
        ShareCardSpec(id: "20", name: Tr.t("Texts from my body"), wave: 2, needs: [.sleep]) { s, d, _ in s == .a ? texts20A(d) : texts20B(d) },
        ShareCardSpec(id: "35", name: Tr.t("Gym bingo"), wave: 2, needs: [.week]) { s, d, _ in s == .a ? bingo35A(d) : bingo35B(d) },
        ShareCardSpec(id: "33", name: Tr.t("Patch notes"), wave: 2, needs: [.week]) { s, d, _ in s == .a ? patch33A(d) : patch33B(d) },
        ShareCardSpec(id: "36", name: Tr.t("Guess my number"), wave: 2, needs: [.steps]) { s, d, _ in s == .a ? guess36A(d) : guess36B(d) },
        ShareCardSpec(id: "18", name: Tr.t("Ready battery"), wave: 2, needs: [.readiness]) { s, d, _ in s == .a ? battery18A(d) : battery18B(d) },
        ShareCardSpec(id: "13", name: Tr.t("Sleep strip"), wave: 2, needs: [.sleep]) { s, d, _ in s == .a ? sleep13A(d) : sleep13B(d) },
        ShareCardSpec(id: "15", name: Tr.t("Plate sticker"), wave: 2, needs: [.food], usesPhoto: true) { s, d, p in s == .a ? plate15A(d, p) : plate15B(d, p) },
        ShareCardSpec(id: "12", name: Tr.t("Walk as a journey"), wave: 2, needs: [.steps]) { s, d, _ in s == .a ? walk12A(d) : walk12B(d) },
    ] }

    // MARK: helpers

    static func hm(_ h: Double) -> String { String(format: "%dh %02dm", Int(h), Int((h - Double(Int(h))) * 60 + 0.5) % 60) }

    // MARK: 20 Texts from my body: every bubble comes from the user's own data

    static func bubbles(_ d: ShareCardData) -> [(from: String, text: String)] {
        var b: [(String, String)] = []
        if let h = d.sleepHours { b.append((Tr.t("My sleep"), Tr.f("we slept %@", d.hideNumbers ? "–" : hm(h)))) }
        if let c = d.restingHRChange, c >= 3 { b.append((Tr.t("My heart"), Tr.f("resting heart rate is up %@", d.n("\(Int(c.rounded()))")))) }
        else if let c = d.restingHRChange, c <= -3 { b.append((Tr.t("My heart"), Tr.t("resting heart rate is down. thanks."))) }
        if d.hasWorkout, d.volumeKg > 0 { b.append((Tr.t("My legs"), d.title.lowercased().contains("leg") ? Tr.t("and you did LEG DAY??") : Tr.t("so we are lifting today?"))) }
        if d.lateCaffeine { b.append((Tr.t("My sleep"), Tr.t("that coffee after 3pm. we noticed."))) }
        if !d.lateSnacks.isEmpty { b.append((Tr.t("My stomach"), Tr.t("midnight snack. bold."))) }
        if let st = d.stepsToday, st >= 10000 { b.append((Tr.t("My feet"), Tr.t("10,000 steps. we are tired but proud."))) }
        return b
    }

    static func texts20A(_ d: ShareCardData) -> AnyView {
        let bs = bubbles(d)
        return scCard(Tr.t("Texts from my body"), bg: scBG(Color(hex: "101820"))) {
            VStack(alignment: .leading, spacing: 10) {
                Spacer()
                ForEach(Array(bs.prefix(4).enumerated()), id: \.offset) { i, m in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(m.from.uppercased()).font(SC.mono(11)).opacity(0.5)
                        Text(m.text).font(SC.body(16)).padding(.horizontal, 12).padding(.vertical, 8)
                            .background(Color.white.opacity(0.14)).clipShape(RoundedRectangle(cornerRadius: 16))
                    }.frame(maxWidth: .infinity, alignment: .leading)
                    if i < 3 {
                        Text(["ok", "…", "fine.", "noted"][i % 4]).font(SC.body(15)).foregroundColor(SC.ink)
                            .padding(.horizontal, 12).padding(.vertical, 8).background(SC.lime)
                            .clipShape(RoundedRectangle(cornerRadius: 16)).frame(maxWidth: .infinity, alignment: .trailing)
                    }
                }
                HStack(spacing: 4) { ForEach(0..<3, id: \.self) { _ in Circle().fill(Color.white.opacity(0.5)).frame(width: 7, height: 7) } }
                    .padding(10).background(Color.white.opacity(0.14)).clipShape(Capsule())
                Spacer()
            }.foregroundColor(.white)
        }
    }

    static func texts20B(_ d: ShareCardData) -> AnyView {
        let bs = bubbles(d)
        return scCard(Tr.t("Texts from my body"), bg: scBG([Color(hex: "1F6F78"), Color(hex: "0D3B44")])) {
            VStack(spacing: 8) {
                Text(d.weekday + " " + d.dateText).font(SC.mono(12)).opacity(0.8).padding(.top, 10)
                Text(String(format: "%02d:00", d.hour)).font(SC.big(64))
                ForEach(Array(bs.prefix(4).enumerated()), id: \.offset) { _, m in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(m.from).font(.system(size: 13, weight: .bold))
                        Text(m.text).font(.system(size: 14))
                    }
                    .frame(maxWidth: .infinity, alignment: .leading).padding(12)
                    .background(.white.opacity(0.2)).clipShape(RoundedRectangle(cornerRadius: 18))
                }
                Spacer()
            }.foregroundColor(.white)
        }
    }

    // MARK: 35 Gym bingo: squares are only things Paya can check

    static func bingoSquares(_ d: ShareCardData) -> [(String, Bool)] {
        let steps10 = d.weekStepDays.contains { ($0 ?? 0) >= 10000 }
        let slept8 = d.weekSleep.contains { ($0 ?? 0) >= 8 }
        return [
            (Tr.t("Trained today"), d.hasWorkout), (Tr.t("Leg day"), d.title.lowercased().contains("leg")),
            (Tr.t("10k steps"), steps10), (Tr.t("Slept 8h"), slept8),
            (Tr.t("Hit protein"), d.weekProteinHitDays > 0), (Tr.t("New PR"), !d.prs.isEmpty),
            (Tr.t("Gym before 8"), d.hasWorkout && d.hour < 8), (Tr.t("3 workouts"), d.weekSessions >= 3),
            (Tr.t("5 çay"), d.teaPeakDay >= 5), (Tr.t("Midnight snack"), !d.lateSnacks.isEmpty),
            (Tr.t("No 4pm coffee"), !d.lateCaffeine), (Tr.t("Streak 4 weeks"), d.streakWeeks >= 4),
            (Tr.t("60+ minutes"), d.durationSec >= 3600), (Tr.t("Heavy day"), d.volumeKg >= 8000),
            (Tr.t("Logged food"), d.weekFoodDays >= 3), (Tr.t("Evening lift"), d.hasWorkout && d.hour >= 18),
        ]
    }
    static func bingoRow(_ sq: [(String, Bool)]) -> Int? {
        for r in 0..<4 where (0..<4).allSatisfy({ sq[r * 4 + $0].1 }) { return r + 1 }
        return nil
    }

    static func bingo35A(_ d: ShareCardData) -> AnyView {
        let sq = bingoSquares(d); let done = sq.filter { $0.1 }.count
        return scCard(Tr.t("Gym bingo"), bg: scBG(SC.ink)) {
            VStack(spacing: 12) {
                Spacer()
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 4), spacing: 6) {
                    ForEach(Array(sq.enumerated()), id: \.offset) { _, s in
                        Text(s.0).font(.system(size: 10, weight: .bold)).multilineTextAlignment(.center).minimumScaleFactor(0.7)
                            .frame(maxWidth: .infinity).frame(height: 64).padding(2)
                            .background(s.1 ? SC.lime : Color.white.opacity(0.08))
                            .foregroundColor(s.1 ? SC.ink : .white.opacity(0.6)).clipShape(RoundedRectangle(cornerRadius: 10))
                    }
                }
                Text(Tr.f("%@ of 16 done", d.n("\(done)"))).font(SC.big(26)).foregroundColor(.white)
                if let r = bingoRow(sq) { Text(Tr.f("Row %lld complete", r)).font(SC.mono(12)).foregroundColor(SC.lime) }
                Spacer()
            }
        }
    }

    static func bingo35B(_ d: ShareCardData) -> AnyView {
        let sq = bingoSquares(d); let done = sq.filter { $0.1 }.count
        return scCard(Tr.t("Gym bingo"), dark: false, bg: scBG(SC.paper)) {
            VStack(spacing: 12) {
                Text("P A Y A").font(SC.big(30)).foregroundColor(SC.ink).padding(.top, 6)
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: 4), spacing: 4) {
                    ForEach(Array(sq.enumerated()), id: \.offset) { _, s in
                        ZStack {
                            Rectangle().stroke(SC.ink.opacity(0.5), lineWidth: 1)
                            if s.1 { Circle().fill(SC.coral.opacity(0.75)).padding(6) }
                            Text(s.0).font(.system(size: 9, weight: .bold)).multilineTextAlignment(.center).padding(2).foregroundColor(SC.ink)
                        }.frame(height: 64)
                    }
                }
                Text(Tr.f("%@ of 16 done", d.n("\(done)"))).font(SC.big(22)).foregroundColor(SC.ink)
                Spacer()
            }
        }
    }

    // MARK: 33 Patch notes

    static func patchLines(_ d: ShareCardData) -> (new: [String], fixed: [String], issues: [String]) {
        var n: [String] = [], f: [String] = [], i: [String] = []
        if let p = d.prs.first { n.append(Tr.f("New personal best: %@", p.name)) }
        if d.teaGlassesMonth > 0 { n.append(Tr.t("Çay tracking added")) }
        if d.weekProteinHitDays > 0 { f.append(Tr.f("Protein target met on %@ days", d.n("\(d.weekProteinHitDays)"))) }
        if d.weekStepDays.contains(where: { ($0 ?? 0) >= 8000 }) { f.append(Tr.t("Steps above 8,000 restored")) }
        if d.weekSessions >= 3 { f.append(Tr.t("Training streak stabilised")) }
        if d.lateCaffeine { i.append(Tr.t("Late coffee after 3pm")) }
        if !d.lateSnacks.isEmpty { i.append(Tr.f("Midnight snacks: %@", d.n("\(d.lateSnacks.count)"))) }
        if i.isEmpty { i.append(Tr.t("None found this week")) }
        if n.isEmpty { n.append(Tr.t("Showed up again")) }
        if f.isEmpty { f.append(Tr.t("Consistency improvements")) }
        return (n, f, i)
    }

    static func patch33A(_ d: ShareCardData) -> AnyView {
        let p = patchLines(d)
        func block(_ title: String, _ items: [String]) -> some View {
            VStack(alignment: .leading, spacing: 3) {
                Text("## \(title)").foregroundColor(Color(hex: "7CFF9B"))
                ForEach(items, id: \.self) { Text("  + \($0)") }
            }
        }
        return scCard(Tr.t("Patch notes"), bg: scBG(Color(hex: "0A0F0C"))) {
            VStack(alignment: .leading, spacing: 14) {
                Spacer()
                Text("paya --release week-\(d.weekNumber)").font(SC.mono(13)).foregroundColor(.white.opacity(0.6))
                block("NEW", p.new); block("FIXED", p.fixed); block("KNOWN ISSUES", p.issues)
                Spacer()
            }.font(SC.mono(13)).foregroundColor(Color(hex: "B8FFC9")).frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    static func patch33B(_ d: ShareCardData) -> AnyView {
        let p = patchLines(d)
        return scCard(Tr.t("Patch notes"), dark: false, bg: scBG(Color(hex: "F2F2F7"))) {
            VStack(alignment: .leading, spacing: 10) {
                Spacer()
                HStack(spacing: 12) {
                    RoundedRectangle(cornerRadius: 14).fill(SC.coral).frame(width: 58, height: 58).overlay(Text("p").font(SC.big(32)).foregroundColor(.white))
                    VStack(alignment: .leading) { Text("Paya").font(.system(size: 20, weight: .bold)); Text("Version \(d.weekNumber).0").font(.system(size: 13)).foregroundColor(.gray) }
                }
                Text(Tr.t("What's New")).font(.system(size: 22, weight: .bold))
                ForEach(p.new + p.fixed + p.issues, id: \.self) { Text("• \($0)").font(.system(size: 14)) }
                Spacer()
            }.foregroundColor(SC.ink).frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    // MARK: 36 Guess my number (the quiz sticker is Instagram's own)

    static func guess36A(_ d: ShareCardData) -> AnyView {
        scCard(Tr.t("Guess my number"), dark: false, bg: scBG(Color(hex: "FF8A3D"))) {
            VStack(spacing: 18) {
                Spacer()
                Text(Tr.t("How many steps did I walk this week?")).font(SC.big(32)).multilineTextAlignment(.center)
                RoundedRectangle(cornerRadius: 18).strokeBorder(SC.ink, style: StrokeStyle(lineWidth: 2.5, dash: [8, 6]))
                    .frame(height: 130).overlay(Text(Tr.t("Add Instagram's quiz sticker here")).font(SC.mono(12)))
                Spacer()
            }.foregroundColor(SC.ink)
        }
    }

    static func guess36B(_ d: ShareCardData) -> AnyView {
        scCard(Tr.t("Guess my number"), bg: scBG(SC.ink)) {
            VStack(spacing: 10) {
                Spacer()
                Text(Tr.t("The answer")).font(SC.mono(13)).foregroundColor(SC.lime)
                Text(d.n((d.weekSteps ?? 0).formatted())).font(SC.big(70)).foregroundColor(.white).minimumScaleFactor(0.5)
                Text(Tr.t("steps in 7 days")).font(SC.body(16)).foregroundColor(.white.opacity(0.7))
                Spacer()
            }
        }
    }

    // MARK: 18 Ready battery

    static func battery18A(_ d: ShareCardData) -> AnyView {
        let r = Double(d.readiness ?? 0) / 100
        return scCard(Tr.t("Ready battery"), bg: scBG(SC.ink)) {
            VStack(spacing: 16) {
                Spacer()
                ZStack(alignment: .bottom) {
                    RoundedRectangle(cornerRadius: 26).stroke(.white, lineWidth: 5).frame(width: 150, height: 250)
                    RoundedRectangle(cornerRadius: 20).fill(SC.lime).frame(width: 132, height: 232 * r).padding(.bottom, 9)
                }
                Text(d.hideNumbers ? Tr.t("Ready") : "\(d.readiness ?? 0)% " + Tr.t("Ready")).font(SC.big(34)).foregroundColor(.white)
                Spacer()
            }
        }
    }

    static func battery18B(_ d: ShareCardData) -> AnyView {
        let r = Double(d.readiness ?? 0) / 100
        return scCard(Tr.t("Ready battery"), dark: false, bg: scBG(SC.paper)) {
            VStack(spacing: 4) {
                Spacer()
                ZStack {
                    Circle().trim(from: 0.5, to: 1).stroke(SC.ink.opacity(0.12), style: StrokeStyle(lineWidth: 26, lineCap: .round)).frame(width: 260, height: 260)
                    Circle().trim(from: 0.5, to: 0.5 + 0.5 * r).stroke(SC.lime, style: StrokeStyle(lineWidth: 26, lineCap: .round)).frame(width: 260, height: 260)
                    Text(d.n("\(d.readiness ?? 0)")).font(SC.big(72)).foregroundColor(SC.ink).offset(y: -40)
                }.frame(height: 150)
                Text(Tr.t("Ready")).font(SC.big(26)).foregroundColor(SC.ink)
                Spacer()
            }
        }
    }

    // MARK: 13 Sleep strip (Apple Health gives stage totals, not a minute-by-minute graph)

    static func sleep13A(_ d: ShareCardData) -> AnyView {
        let h = d.sleepHours ?? 0
        let deep = d.deepHours ?? 0, rem = d.remHours ?? 0, core = max(0, h - deep - rem)
        return scCard(Tr.t("Sleep strip"), bg: scBG(Color(hex: "14122B"))) {
            VStack(alignment: .leading, spacing: 14) {
                Spacer()
                Text(d.hideNumbers ? "–" : hm(h)).font(SC.big(60)).foregroundColor(.white)
                Text(Tr.t("asleep")).font(SC.mono(12)).foregroundColor(.white.opacity(0.6))
                GeometryReader { g in
                    HStack(spacing: 2) {
                        seg(deep, h, g.size.width, Color(hex: "5B3FD1")); seg(core, h, g.size.width, Color(hex: "8F7BFF")); seg(rem, h, g.size.width, Color(hex: "C7BBFF"))
                    }
                }.frame(height: 56)
                HStack(spacing: 14) {
                    legend("Deep", deep, "5B3FD1", d); legend("Core", core, "8F7BFF", d); legend("REM", rem, "C7BBFF", d)
                }
                Spacer()
            }.frame(maxWidth: .infinity, alignment: .leading)
        }
    }
    private static func seg(_ v: Double, _ total: Double, _ w: CGFloat, _ c: Color) -> some View {
        RoundedRectangle(cornerRadius: 6).fill(c).frame(width: max(2, w * CGFloat(v / max(total, 0.01))))
    }
    private static func legend(_ n: String, _ h: Double, _ hex: String, _ d: ShareCardData) -> some View {
        VStack(alignment: .leading) {
            HStack(spacing: 4) { Circle().fill(Color(hex: hex)).frame(width: 8, height: 8); Text(Tr.t(n)).font(SC.mono(11)) }
            Text(d.hideNumbers ? "–" : hm(h)).font(SC.body(14))
        }.foregroundColor(.white.opacity(0.8))
    }

    static func sleep13B(_ d: ShareCardData) -> AnyView {
        let h = d.sleepHours ?? 0
        let deep = (d.deepHours ?? 0) / max(h, 0.01), rem = (d.remHours ?? 0) / max(h, 0.01)
        return scCard(Tr.t("Sleep strip"), dark: false, bg: scBG(Color(hex: "D9D2FF"))) {
            VStack(spacing: 14) {
                Spacer()
                ZStack {
                    Circle().stroke(Color(hex: "8F7BFF"), lineWidth: 34).frame(width: 220)
                    Circle().trim(from: 0, to: deep).stroke(Color(hex: "3A2A9E"), lineWidth: 34).frame(width: 220).rotationEffect(.degrees(-90))
                    Circle().trim(from: deep, to: min(1, deep + rem)).stroke(Color(hex: "F6F3FF"), lineWidth: 34).frame(width: 220).rotationEffect(.degrees(-90))
                    VStack { Text(d.hideNumbers ? "–" : hm(h)).font(SC.big(34)); Text(Tr.t("asleep")).font(SC.mono(11)) }
                }
                Spacer()
            }.foregroundColor(SC.ink)
        }
    }

    // MARK: 15 Plate sticker

    static func plate15A(_ d: ShareCardData, _ photo: UIImage?) -> AnyView {
        scCard(Tr.t("Plate sticker"), bg: AnyView(SCPhoto(image: photo, tint: SC.coral)), grain: false) {
            VStack {
                Spacer()
                macroBlock(d).padding(14).background(.black.opacity(0.55)).clipShape(RoundedRectangle(cornerRadius: 18))
            }
        }
    }
    static func plate15B(_ d: ShareCardData, _ photo: UIImage?) -> AnyView {
        scCard(Tr.t("Plate sticker"), dark: false, bg: scBG(SC.paper)) {
            VStack(spacing: 14) {
                Spacer()
                SCPhoto(image: photo, tint: SC.coral).frame(width: 220, height: 220).clipShape(Circle())
                macroBar(d).foregroundColor(SC.ink)
                Spacer()
            }
        }
    }
    private static func macroBlock(_ d: ShareCardData) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(d.n("\(Int(d.calories ?? 0))") + " kcal").font(SC.big(30))
            HStack(spacing: 16) {
                VStack(alignment: .leading) { Text(Tr.t("PROTEIN")).font(SC.mono(11)); Text(d.n("\(Int(d.proteinG ?? 0)) g")).font(SC.big(20)) }
                VStack(alignment: .leading) { Text(Tr.t("CARBS")).font(SC.mono(11)); Text(d.n("\(Int(d.carbsG ?? 0)) g")).font(SC.big(20)) }
                VStack(alignment: .leading) { Text(Tr.t("FAT")).font(SC.mono(11)); Text(d.n("\(Int(d.fatG ?? 0)) g")).font(SC.big(20)) }
            }
            if let p = d.proteinG, let t = d.proteinTargetG, p >= t * 0.9 { Text(Tr.t("Protein goal hit")).font(SC.mono(11)).foregroundColor(SC.lime) }
        }.foregroundColor(.white)
    }
    private static func macroBar(_ d: ShareCardData) -> some View {
        let p = (d.proteinG ?? 0) * 4, c = (d.carbsG ?? 0) * 4, f = (d.fatG ?? 0) * 9, t = max(p + c + f, 1)
        return VStack(spacing: 6) {
            GeometryReader { g in HStack(spacing: 2) {
                Rectangle().fill(SC.coral).frame(width: g.size.width * CGFloat(p / t))
                Rectangle().fill(SC.lime).frame(width: g.size.width * CGFloat(c / t))
                Rectangle().fill(Color(hex: "7CC4FF")).frame(width: g.size.width * CGFloat(f / t))
            }.clipShape(Capsule()) }.frame(height: 16)
            Text(d.n("\(Int(d.calories ?? 0))") + " kcal · P " + d.n("\(Int(d.proteinG ?? 0))") + " C " + d.n("\(Int(d.carbsG ?? 0))") + " F " + d.n("\(Int(d.fatG ?? 0))")).font(SC.mono(12))
        }
    }

    // MARK: 12 Walk as a journey (steps x 0.75 m, shown as approximate)

    static let routes: [(from: String, to: String, km: Double, stops: [String])] = [
        ("Baku", "Ganja", 365, ["Baku", "Shamakhi", "Yevlakh", "Ganja"]),
        ("Baku", "Sheki", 320, ["Baku", "Shamakhi", "Gabala", "Sheki"]),
        ("Baku", "Lankaran", 265, ["Baku", "Salyan", "Astara", "Lankaran"]),
    ]
    static func routeProgress(_ d: ShareCardData) -> (route: Int, km: Double, pct: Double) {
        let km = Double(d.weekSteps ?? 0) * 0.75 / 1000
        let r = routes.enumerated().min { abs($0.element.km - km * 4) < abs($1.element.km - km * 4) }?.offset ?? 0
        return (r, km, min(1, km / routes[r].km))
    }

    static func walk12A(_ d: ShareCardData) -> AnyView {
        let p = routeProgress(d); let r = routes[p.route]
        return scCard(Tr.t("Walk as a journey"), bg: scBG(Color(hex: "0F2A24"))) {
            VStack(spacing: 18) {
                Spacer()
                Text("\(r.from) → \(r.to)").font(SC.big(30)).foregroundColor(.white)
                GeometryReader { g in
                    ZStack(alignment: .leading) {
                        Capsule().fill(.white.opacity(0.15)).frame(height: 8)
                        Capsule().fill(SC.lime).frame(width: g.size.width * CGFloat(p.pct), height: 8)
                        Circle().fill(SC.coral).frame(width: 22, height: 22).offset(x: max(0, g.size.width * CGFloat(p.pct) - 11))
                    }.frame(maxHeight: .infinity)
                }.frame(height: 30)
                Text(d.hideNumbers ? "–" : "≈ \(Int(p.km.rounded())) km " + Tr.t("this week")).font(SC.big(26)).foregroundColor(SC.lime)
                Text(Tr.t("Estimate from steps")).font(SC.mono(11)).foregroundColor(.white.opacity(0.5))
                Spacer()
            }
        }
    }

    static func walk12B(_ d: ShareCardData) -> AnyView {
        let p = routeProgress(d); let r = routes[p.route]
        return scCard(Tr.t("Walk as a journey"), dark: false, bg: scBG(SC.paper)) {
            HStack(spacing: 18) {
                ZStack(alignment: .top) {
                    Rectangle().fill(SC.ink.opacity(0.15)).frame(width: 6)
                    GeometryReader { g in Rectangle().fill(SC.coral).frame(width: 6, height: g.size.height * CGFloat(p.pct)).frame(maxWidth: .infinity) }
                }.frame(width: 20).padding(.vertical, 20)
                VStack(alignment: .leading) {
                    ForEach(Array(r.stops.enumerated()), id: \.offset) { i, s in
                        Text(s).font(SC.big(22)); if i < r.stops.count - 1 { Spacer() }
                    }
                }.padding(.vertical, 14).foregroundColor(SC.ink)
                Spacer()
            }
            .overlay(alignment: .bottomTrailing) { Text(d.hideNumbers ? "–" : "≈ \(Int(p.km.rounded())) km").font(SC.big(26)).foregroundColor(SC.ink) }
        }
    }
}
