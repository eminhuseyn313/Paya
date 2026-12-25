import SwiftUI

// Wave 3 (part 1): small funny cards about the week. 22 report card, 23 sleep bank, 24 cay counter,
// 25 strength stock, 26 sleep forecast, 27 sleep animal, 28 heartbeat counter, 30 snack confession,
// 34 sleep boarding pass, 38 body dashboard.

enum ShareCardsWave3 {

    static var cards: [ShareCardSpec] { [
        ShareCardSpec(id: "22", name: Tr.t("Weekly report card"), wave: 3, needs: [.stats]) { s, d, _ in s == .a ? report22A(d) : report22B(d) },
        ShareCardSpec(id: "23", name: Tr.t("Sleep bank"), wave: 3, needs: [.stats]) { s, d, _ in s == .a ? bank23A(d) : bank23B(d) },
        ShareCardSpec(id: "24", name: Tr.t("Çay counter"), wave: 3, needs: [.drinks]) { s, d, _ in s == .a ? cay24A(d) : cay24B(d) },
        ShareCardSpec(id: "25", name: Tr.t("Strength stock"), wave: 3, needs: [.workout]) { s, d, _ in s == .a ? stock25A(d) : stock25B(d) },
        ShareCardSpec(id: "26", name: Tr.t("Sleep forecast"), wave: 3, needs: [.sleep]) { s, d, _ in s == .a ? fore26A(d) : fore26B(d) },
        ShareCardSpec(id: "27", name: Tr.t("Sleep animal"), wave: 3, needs: [.sleep]) { s, d, _ in s == .a ? animal27A(d) : animal27B(d) },
        ShareCardSpec(id: "28", name: Tr.t("Heartbeat counter"), wave: 3, needs: [.workout, .hr]) { s, d, _ in s == .a ? beats28A(d) : beats28B(d) },
        ShareCardSpec(id: "30", name: Tr.t("Snack confession"), wave: 3, needs: [.lateFood]) { s, d, _ in s == .a ? snack30A(d) : snack30B(d) },
        ShareCardSpec(id: "34", name: Tr.t("Sleep boarding pass"), wave: 3, needs: [.sleep]) { s, d, _ in s == .a ? pass34A(d) : pass34B(d) },
        ShareCardSpec(id: "38", name: Tr.t("Body dashboard"), wave: 3, needs: [.sleep, .readiness]) { s, d, _ in s == .a ? dash38A(d) : dash38B(d) },
    ] }

    // Percentage to grade (one table for everything)
    static func grade(_ pct: Double) -> String {
        switch pct {
        case 0.97...: return "A+"
        case 0.92...: return "A"
        case 0.88...: return "A−"
        case 0.82...: return "B+"
        case 0.75...: return "B"
        case 0.68...: return "B−"
        case 0.60...: return "C+"
        case 0.50...: return "C"
        default: return "D"
        }
    }
    static func weekGrades(_ d: ShareCardData) -> [(String, Double)] {
        var g: [(String, Double)] = [(Tr.t("Training"), min(1, Double(d.weekSessions) / 3))]
        let steps = d.weekStepDays.compactMap { $0 }
        if steps.count >= 3 { g.append((Tr.t("Steps"), min(1, Double(steps.reduce(0, +)) / Double(steps.count) / 8000))) }
        if d.weekFoodDays >= 2 { g.append((Tr.t("Protein"), Double(d.weekProteinHitDays) / Double(d.weekFoodDays))) }
        let sl = d.weekSleep.compactMap { $0 }
        if sl.count >= 3 { g.append((Tr.t("Sleep"), min(1, sl.reduce(0, +) / Double(sl.count) / d.sleepTargetHours))) }
        if !d.lateSnacks.isEmpty { g.append((Tr.t("Late snacks"), max(0.4, 1 - 0.2 * Double(d.lateSnacks.count)))) }
        return g
    }

    // MARK: 22 Weekly report card

    static func report22A(_ d: ShareCardData) -> AnyView {
        let g = weekGrades(d)
        return scCard(Tr.t("Weekly report card"), dark: false, bg: scBG(Color(hex: "F7F1DF"))) {
            VStack(alignment: .leading, spacing: 12) {
                Spacer()
                Text(Tr.t("Report card")).font(SC.serif(34)).foregroundColor(SC.ink)
                ForEach(Array(g.enumerated()), id: \.offset) { _, row in
                    HStack { Text(row.0).font(SC.body(18)); Spacer()
                        Text(d.hideNumbers ? "–" : grade(row.1)).font(SC.big(20)).frame(width: 52, height: 52)
                            .overlay(Circle().stroke(SC.coral, lineWidth: 3)) }
                }
                Text(comment(g)).font(SC.hand(20)).foregroundColor(SC.coral)
                Spacer()
            }.foregroundColor(SC.ink)
        }
    }
    static func comment(_ g: [(String, Double)]) -> String {
        guard let worst = g.min(by: { $0.1 < $1.1 }), let best = g.max(by: { $0.1 < $1.1 }) else { return "" }
        return worst.1 >= 0.9 ? Tr.t("Excellent week. Keep it up.") : Tr.f("Great %@. See me about %@.", best.0.lowercased(), worst.0.lowercased())
    }

    static func report22B(_ d: ShareCardData) -> AnyView {
        let g = weekGrades(d); let good = g.filter { $0.1 >= 0.75 }.count
        return scCard(Tr.t("Weekly report card"), dark: false, bg: scBG(Color(hex: "FBFAF2")), grain: false) {
            VStack(alignment: .leading, spacing: 10) {
                Spacer()
                ForEach(Array(g.enumerated()), id: \.offset) { _, row in
                    HStack { Image(systemName: row.1 >= 0.75 ? "checkmark" : "xmark").foregroundColor(SC.coral).font(.system(size: 20, weight: .bold))
                        Text(row.0).font(SC.hand(22)) ; Spacer() }
                    Divider().overlay(Color.blue.opacity(0.3))
                }
                Text("\(d.n("\(good)"))/\(g.count)").font(SC.big(60)).foregroundColor(SC.coral).rotationEffect(.degrees(-8))
                Text(comment(g)).font(SC.hand(20)).foregroundColor(SC.coral)
                Spacer()
            }.foregroundColor(SC.ink)
        }
    }

    // MARK: 23 Sleep bank

    static func bank23A(_ d: ShareCardData) -> AnyView {
        let nights = d.weekSleep.enumerated().compactMap { i, v in v.map { (i, $0) } }
        let deltas = nights.map { $0.1 - d.sleepTargetHours }
        let balance = deltas.reduce(0, +)
        return scCard(Tr.t("Sleep bank"), dark: false, bg: scBG(Color(hex: "EAF1F4"))) {
            VStack(alignment: .leading, spacing: 8) {
                Spacer()
                Text(Tr.t("SLEEP ACCOUNT")).font(SC.mono(13))
                ForEach(Array(deltas.enumerated()), id: \.offset) { i, x in
                    HStack { Text(Tr.f("Night %lld", i + 1)).font(SC.mono(12)); Spacer()
                        Text(d.hideNumbers ? "–" : String(format: "%+.1f h", x)).font(SC.mono(13)).foregroundColor(x >= 0 ? Color(hex: "1E8E4E") : Color(hex: "C0392B")) }
                    Divider()
                }
                HStack { Text(Tr.t("BALANCE")).font(SC.mono(13)); Spacer(); Text(d.hideNumbers ? "–" : String(format: "%+.1f h", balance)).font(SC.big(26)) }
                Spacer()
            }.foregroundColor(SC.ink)
        }
    }

    static func bank23B(_ d: ShareCardData) -> AnyView {
        let bal = d.weekSleep.compactMap { $0 }.map { $0 - d.sleepTargetHours }.reduce(0, +)
        return scCard(Tr.t("Sleep bank"), dark: false, bg: scBG(Color(hex: "E8E3D8"))) {
            VStack(spacing: 10) {
                Spacer()
                Text(bal >= 0 ? "APPROVED" : "DECLINED").font(SC.big(40))
                Text(bal >= 0 ? Tr.t("Sleep balance: in credit") : Tr.t("Insufficient sleep")).font(SC.mono(14))
                Text(d.hideNumbers ? "–" : String(format: "%+.1f h", bal)).font(SC.mono(22))
                Spacer()
            }.foregroundColor(SC.ink)
        }
    }

    // MARK: 24 Cay counter

    static func cay24A(_ d: ShareCardData) -> AnyView {
        scCard(Tr.t("Çay counter"), bg: scBG(Color(hex: "3B2314"))) {
            VStack(spacing: 14) {
                Spacer()
                Text(d.n("\(d.teaGlassesMonth)")).font(SC.big(88)).foregroundColor(Color(hex: "FFB347"))
                Text(Tr.t("glasses of çay this month")).font(SC.body(16)).foregroundColor(.white.opacity(0.8))
                LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 8), spacing: 6) {
                    ForEach(0..<min(d.teaGlassesMonth, 40), id: \.self) { _ in Image(systemName: "cup.and.saucer.fill").foregroundColor(Color(hex: "FFB347")).font(.system(size: 18)) }
                }
                if d.teaPeakDay > 0 { Text(Tr.f("Best day: %@ glasses", d.n("\(d.teaPeakDay)"))).font(SC.mono(12)).foregroundColor(.white.opacity(0.7)) }
                Spacer()
            }
        }
    }
    static func cay24B(_ d: ShareCardData) -> AnyView {
        scCard(Tr.t("Çay counter"), dark: false, bg: scBG(Color(hex: "F2E3CF"))) {
            VStack(spacing: 14) {
                Spacer()
                SCArt(name: "cay_teapot", fallback: "🫖", size: 190, glow: Color(hex: "B3541E"))
                Text(Tr.f("%@ glasses", d.n("\(d.teaGlassesMonth)"))).font(SC.big(34)).foregroundColor(SC.ink)
                Text(tally(d.teaGlassesMonth)).font(SC.big(24)).foregroundColor(SC.ink.opacity(0.6)).multilineTextAlignment(.center)
                Spacer()
            }
        }
    }
    static func tally(_ n: Int) -> String { String(repeating: "||||/ ", count: min(n, 40) / 5) + String(repeating: "|", count: min(n, 40) % 5) }

    // MARK: 25 Strength stock

    static func stock25A(_ d: ShareCardData) -> AnyView {
        let h = d.e1rmHistory
        let change = h.flatMap { v in v.values.first.map { ($0 > 0) ? (v.values.last! - $0) / $0 * 100 : 0 } } ?? 0  // preflight-ok: values.first exists so last exists
        return scCard(Tr.t("Strength stock"), bg: scBG(Color(hex: "07130E"))) {
            VStack(alignment: .leading, spacing: 10) {
                Spacer()
                Text(stockHeadline(d, change)).font(SC.big(28)).foregroundColor(Color(hex: "5CF2A0"))
                Text(h?.lift ?? "").font(SC.mono(12)).foregroundColor(.white.opacity(0.6))
                if let h { SCLine(values: h.values, color: Color(hex: "5CF2A0"), fill: true).frame(height: 170)
                    HStack { tile(Tr.t("OPEN"), d.v(h.values.first ?? 0)); tile(Tr.t("HIGH"), d.v(h.values.max() ?? 0)); tile(Tr.t("NOW"), d.v(h.values.last ?? 0)) } }
                Spacer()
            }
        }
    }
    static func stockHeadline(_ d: ShareCardData, _ change: Double) -> String {
        let who = d.name.isEmpty ? "ME" : d.name.uppercased()
        let arrow = change >= 0 ? "▲" : "▼"
        return who + "  " + arrow + d.n(String(format: " %.1f%%", abs(change)))
    }
    static func stock25B(_ d: ShareCardData) -> AnyView {
        let vals = Array((d.e1rmHistory?.values ?? []).suffix(12))
        let hi = max(vals.max() ?? 1, 1)
        return scCard(Tr.t("Strength stock"), dark: false, bg: scBG(SC.paper)) {
            VStack(alignment: .leading, spacing: 12) {
                Spacer()
                Text(Tr.t("Q4 EARNINGS REPORT")).font(SC.mono(12)).foregroundColor(SC.coral)
                HStack(alignment: .center, spacing: 5) {
                    ForEach(Array(vals.enumerated()), id: \.offset) { i, v in
                        let up = i == 0 || v >= vals[i - 1]
                        Capsule().fill(up ? Color(hex: "1E8E4E") : SC.coral).frame(width: 12, height: max(10, CGFloat(v / hi) * 130))
                    }
                }.frame(height: 140, alignment: .bottom)
                Text("“" + Tr.t("We are pleased with our lifts.") + "”").font(SC.serif(18)).italic().foregroundColor(SC.ink)
                Spacer()
            }
        }
    }
    private static func tile(_ l: String, _ v: String) -> some View {
        VStack(alignment: .leading) { Text(l).font(SC.mono(11)).opacity(0.6); Text(v).font(SC.big(18)) }.foregroundColor(.white).frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: 26 Sleep forecast (weather words come from the sleep itself)

    static func mood(_ h: Double) -> (word: String, icon: String) {
        h >= 7.5 ? (Tr.t("Clear"), "sun.max.fill") : h >= 6.5 ? (Tr.t("Partly cloudy"), "cloud.sun.fill") : h >= 5.5 ? (Tr.t("Cloudy"), "cloud.fill") : (Tr.t("Foggy"), "cloud.fog.fill")
    }
    static func forecastArt(_ symbol: String) -> String {
        switch symbol {
        case "sun.max.fill": return "wx_clear"
        case "cloud.sun.fill": return "wx_partly"
        case "cloud.fill": return "wx_cloudy"
        default: return "wx_fog"
        }
    }
    static func forecastEmoji(_ symbol: String) -> String {
        switch symbol {
        case "sun.max.fill": return "☀️"
        case "cloud.sun.fill": return "⛅️"
        case "cloud.fill": return "☁️"
        default: return "🌫️"
        }
    }
    static func fore26A(_ d: ShareCardData) -> AnyView {
        let m = mood(d.sleepHours ?? 0)
        return scCard(Tr.t("Sleep forecast"), bg: scBG([Color(hex: "2B5FA8"), Color(hex: "0E2347")])) {
            VStack(spacing: 8) {
                Spacer()
                SCArt(name: forecastArt(m.icon), fallback: forecastEmoji(m.icon), size: 120, glow: .white)
                Text(d.hideNumbers ? m.word : "\(Int(((d.sleepHours ?? 0) / d.sleepTargetHours * 100).rounded()))°").font(SC.big(80))
                Text(m.word).font(SC.big(22))
                HStack(spacing: 10) {
                    SCTile(label: Tr.t("Slept"), value: d.hideNumbers ? "–" : hmm(d.sleepHours ?? 0), tint: .white)
                    if let r = d.restingHR { SCTile(label: Tr.t("Resting"), value: d.n("\(Int(r)) bpm"), tint: .white) }
                }.padding(.top, 8)
                Spacer()
            }.foregroundColor(.white)
        }
    }
    static func fore26B(_ d: ShareCardData) -> AnyView {
        let days = Tr.t("M,T,W,T,F,S,S").components(separatedBy: ",")
        return scCard(Tr.t("Sleep forecast"), bg: scBG([Color(hex: "2B5FA8"), Color(hex: "0E2347")])) {
            VStack(spacing: 6) {
                Spacer()
                ForEach(Array(d.weekSleep.enumerated()), id: \.offset) { i, v in
                    HStack {
                        Text(days[i % 7]).font(SC.mono(13)).frame(width: 26, alignment: .leading)
                        if let v { Image(systemName: mood(v).icon).symbolRenderingMode(.multicolor); Text(mood(v).word).font(SC.body(15)); Spacer(); Text(d.hideNumbers ? "–" : hmm(v)).font(SC.mono(13)) }
                        else { Text("–").font(SC.body(15)); Spacer() }
                    }.padding(.vertical, 6); Divider().overlay(.white.opacity(0.2))
                }
                Spacer()
            }.foregroundColor(.white)
        }
    }
    static func hmm(_ h: Double) -> String { ShareCardsWave2.hm(h) }

    // MARK: 27 Sleep animal (rule table)

    static func animal(_ d: ShareCardData) -> (name: String, icon: String) {
        let h = d.sleepHours ?? 0
        if (d.awakenings ?? 0) >= 4 || (d.wasoMin ?? 0) >= 45 { return (Tr.t("Dolphin"), "sleep_dolphin") }
        if h >= 8.5 { return (Tr.t("Koala"), "sleep_koala") }
        if h < 6 { return (Tr.t("Owl"), "sleep_owl") }
        if h >= 7.5 { return (Tr.t("Bear"), "sleep_bear") }
        return (Tr.t("Cat"), "sleep_cat")
    }
    static func animalFor(_ v: Double?, _ d: ShareCardData) -> (name: String, icon: String) {
        guard let v else { return (Tr.t("No data"), "") }
        var t = d; t.sleepHours = v; t.awakenings = nil; t.wasoMin = nil
        return animal(t)
    }
    static func animal27A(_ d: ShareCardData) -> AnyView {
        let a = animal(d)
        return scCard(Tr.t("Sleep animal"), bg: scBG(Color(hex: "1B2540"))) {
            VStack(spacing: 14) {
                Spacer()
                Text(Tr.t("Last night I slept like a")).font(SC.mono(12)).opacity(0.7)
                SCArt(name: a.icon, fallback: "😴", size: 190, glow: SC.lime)
                Text(a.name).font(SC.big(56))
                HStack(spacing: 16) {
                    SCTile(label: Tr.t("Asleep"), value: d.hideNumbers ? "–" : hmm(d.sleepHours ?? 0))
                    if let w = d.awakenings { SCTile(label: Tr.t("Wake-ups"), value: d.n("\(w)")) }
                }
                Spacer()
            }.foregroundColor(.white)
        }
    }
    static func animal27B(_ d: ShareCardData) -> AnyView {
        scCard(Tr.t("Sleep animal"), dark: false, bg: scBG(Color(hex: "E9E3FF"))) {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 2), spacing: 12) {
                ForEach(Array(d.weekSleep.suffix(6).enumerated()), id: \.offset) { _, v in
                    let a = animalFor(v, d)
                    VStack(spacing: 6) { Group { if !a.icon.isEmpty, UIImage(named: a.icon) != nil { Image(a.icon).resizable().scaledToFit() } else { Text("–") } }.frame(width: 58, height: 58); Text(a.name).font(SC.big(16)) }
                        .frame(maxWidth: .infinity).padding(.vertical, 18).background(.white.opacity(0.7)).clipShape(RoundedRectangle(cornerRadius: 16))
                }
            }.foregroundColor(SC.ink)
        }
    }

    // MARK: 28 Heartbeat counter (beats = sum of bpm x minutes, approximate)

    static func beats(_ d: ShareCardData) -> Int {
        guard !d.hrSeries.isEmpty else { return 0 }
        let mins = Double(d.durationSec) / 60
        return Int((d.hrSeries.reduce(0, +) / Double(d.hrSeries.count)) * mins)
    }
    static func beats28A(_ d: ShareCardData) -> AnyView {
        scCard(Tr.t("Heartbeat counter"), bg: scBG(Color(hex: "C62828"))) {
            VStack(spacing: 14) {
                Spacer()
                Text(d.n(beats(d).formatted())).font(SC.big(64)).minimumScaleFactor(0.5)
                Text(Tr.t("heartbeats during this workout")).font(SC.body(16)).opacity(0.9)
                SCLine(values: d.hrSeries, color: .white, width: 2.5).frame(height: 70)
                Text(Tr.t("Approximate")).font(SC.mono(11)).opacity(0.7)
                Spacer()
            }.foregroundColor(.white)
        }
    }
    static func beats28B(_ d: ShareCardData) -> AnyView {
        let digits = Array(d.hideNumbers ? "––––" : String(beats(d)))
        return scCard(Tr.t("Heartbeat counter"), bg: scBG(SC.ink)) {
            VStack(spacing: 14) {
                Spacer()
                HStack(spacing: 4) {
                    ForEach(Array(digits.enumerated()), id: \.offset) { _, c in
                        Text(String(c)).font(.system(size: 52, weight: .bold, design: .monospaced)).frame(width: 44, height: 74)
                            .background(Color(hex: "1D1F25")).foregroundColor(.white).clipShape(RoundedRectangle(cornerRadius: 8))
                    }
                }
                Text(Tr.t("beats in this workout (approx.)")).font(SC.mono(12)).foregroundColor(.white.opacity(0.7))
                Spacer()
            }
        }
    }

    // MARK: 30 Snack confession

    static func snack30A(_ d: ShareCardData) -> AnyView {
        scCard(Tr.t("Snack confession"), dark: false, bg: scBG(Color(hex: "FBF6E6"))) {
            VStack(alignment: .leading, spacing: 10) {
                Spacer()
                Text(Tr.t("Dear diary,")).font(SC.hand(26))
                Text(Tr.f("this week: %@ midnight snacks. %@", d.n("\(d.lateSnacks.count)"), d.lateSnacks.prefix(3).joined(separator: ", "))).font(SC.hand(22))
                Text(Tr.t("No regrets.")).font(SC.hand(30)).foregroundColor(Color(hex: "C62828")).rotationEffect(.degrees(-4))
                Spacer()
            }.foregroundColor(SC.ink).frame(maxWidth: .infinity, alignment: .leading)
        }
    }
    static func snack30B(_ d: ShareCardData) -> AnyView {
        scCard(Tr.t("Snack confession"), dark: false, bg: scBG(Color(hex: "D9DEE3"))) {
            VStack(spacing: 8) {
                Spacer()
                Text(Tr.t("THE USUAL SUSPECTS")).font(SC.mono(14)).foregroundColor(SC.ink)
                HStack(alignment: .bottom, spacing: 10) {
                    ForEach(Array(d.lateSnacks.prefix(3).enumerated()), id: \.offset) { i, s in
                        VStack { Image(systemName: "person.fill").font(.system(size: CGFloat(60 + i * 8))); Text(s).font(SC.mono(11)).lineLimit(2).multilineTextAlignment(.center) }
                            .frame(maxWidth: .infinity).foregroundColor(SC.ink)
                    }
                }
                Spacer()
            }
        }
    }

    // MARK: 34 Sleep boarding pass (Apple Health gives us flight time and wake-ups, not clock times)

    static func pass34A(_ d: ShareCardData) -> AnyView {
        scCard(Tr.t("Sleep boarding pass"), dark: false, bg: scBG(Color(hex: "D6E4F0"))) {
            VStack(spacing: 14) {
                Spacer()
                HStack { Text("BED").font(SC.big(40)); Spacer(); Image(systemName: "airplane"); Spacer(); Text("ZZZ").font(SC.big(40)) }
                Divider()
                HStack { info(Tr.t("FLIGHT"), d.hideNumbers ? "–" : hmm(d.sleepHours ?? 0)); info(Tr.t("TURBULENCE"), d.n("\(d.awakenings ?? 0)")); info(Tr.t("DELAY"), d.n("\(Int(d.wasoMin ?? 0)) min")) }
                HStack(spacing: 2) { ForEach(0..<34, id: \.self) { i in Rectangle().frame(width: CGFloat(1 + (i * 5) % 3), height: 36) } }
                Spacer()
            }.foregroundColor(SC.ink)
        }
    }
    static func pass34B(_ d: ShareCardData) -> AnyView {
        scCard(Tr.t("Sleep boarding pass"), bg: scBG(Color(hex: "15171C"))) {
            VStack(alignment: .leading, spacing: 8) {
                Spacer()
                Text(Tr.t("DEPARTURES")).font(SC.mono(14)).foregroundColor(Color(hex: "FFB84D"))
                row(Tr.t("SLEEP"), d.hideNumbers ? "–" : hmm(d.sleepHours ?? 0), Tr.t("LANDED"))
                if let w = d.awakenings { row(Tr.t("WAKE-UPS"), d.n("\(w)"), w <= 1 ? Tr.t("SMOOTH") : Tr.t("LIVELY")) }
                if let x = d.deepHours { row(Tr.t("DEEP"), d.hideNumbers ? "–" : hmm(x), Tr.t("ON TIME")) }
                if let x = d.remHours { row(Tr.t("REM"), d.hideNumbers ? "–" : hmm(x), Tr.t("ON TIME")) }
                Spacer()
            }.frame(maxWidth: .infinity, alignment: .leading)
        }
    }
    private static func info(_ l: String, _ v: String) -> some View { VStack(alignment: .leading) { Text(l).font(SC.mono(11)).opacity(0.6); Text(v).font(SC.big(18)) }.frame(maxWidth: .infinity, alignment: .leading) }
    private static func row(_ a: String, _ b: String, _ c: String) -> some View {
        HStack { Text(a).frame(width: 90, alignment: .leading); Text(b).frame(width: 80, alignment: .leading); Spacer(); Text(c).foregroundColor(Color(hex: "5CF2A0")) }
            .font(SC.mono(14)).foregroundColor(Color(hex: "FFB84D")).padding(.vertical, 6).background(Color.white.opacity(0.05))
    }

    // MARK: 38 Body dashboard (lights glow only when true)

    /// Positive lights: each one glows when that part of your day went well. Unknown parts are left out.
    static func lights(_ d: ShareCardData) -> [(String, Bool)] {
        var l: [(String, Bool)] = []
        if let c = d.restingHRChange { l.append((Tr.t("Calm heart"), c < 3)) }
        if d.has(.food) { l.append((Tr.t("Smart caffeine"), !d.lateCaffeine)) }
        if let w = d.waterMl { l.append((Tr.t("Hydrated"), w >= 1500)) }
        if let h = d.sleepHours { l.append((Tr.t("Slept well"), h >= 6.5)) }
        return l
    }
    static func dash38A(_ d: ShareCardData) -> AnyView {
        scCard(Tr.t("Body dashboard"), bg: scBG(Color(hex: "0B0D12"))) {
            VStack(spacing: 18) {
                Spacer()
                HStack(spacing: 14) {
                    gauge(Tr.t("SLEEP"), min(1, (d.sleepHours ?? 0) / d.sleepTargetHours), SC.lime)
                    gauge(Tr.t("READY"), Double(d.readiness ?? 0) / 100, Color(hex: "7CC4FF"))
                }
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                    ForEach(Array(lights(d).enumerated()), id: \.offset) { _, l in
                        Label(l.0, systemImage: l.1 ? "checkmark.circle.fill" : "circle").font(SC.mono(12)).lineLimit(1).minimumScaleFactor(0.7).frame(maxWidth: .infinity).padding(10)
                            .foregroundColor(l.1 ? SC.lime : .white.opacity(0.35))
                            .background(l.1 ? SC.lime.opacity(0.16) : Color.white.opacity(0.05)).clipShape(RoundedRectangle(cornerRadius: 12))
                    }
                }
                Spacer()
            }.foregroundColor(.white)
        }
    }
    static func dash38B(_ d: ShareCardData) -> AnyView {
        let r = Double(d.readiness ?? 0) / 100
        return scCard(Tr.t("Body dashboard"), bg: scBG(Color(hex: "0B0D12"))) {
            VStack(spacing: 6) {
                Spacer()
                ZStack {
                    Circle().trim(from: 0.15, to: 0.85).stroke(Color.white.opacity(0.12), style: StrokeStyle(lineWidth: 22, lineCap: .round)).frame(width: 250).rotationEffect(.degrees(90))
                    Circle().trim(from: 0.15, to: 0.15 + 0.7 * r).stroke(SC.lime, style: StrokeStyle(lineWidth: 22, lineCap: .round)).frame(width: 250).rotationEffect(.degrees(90))
                    Text(d.n("\(d.readiness ?? 0)")).font(SC.big(80)).foregroundColor(.white)
                }
                Text(Tr.f("Cruising at %@", d.n("\(d.readiness ?? 0)"))).font(SC.big(22)).foregroundColor(.white)
                Spacer()
            }
        }
    }
    private static func gauge(_ l: String, _ v: Double, _ c: Color) -> some View {
        VStack {
            ZStack { Circle().stroke(Color.white.opacity(0.1), lineWidth: 12); Circle().trim(from: 0, to: v).stroke(c, style: StrokeStyle(lineWidth: 12, lineCap: .round)).rotationEffect(.degrees(-90)) }.frame(width: 120, height: 120)
            Text(l).font(SC.mono(11))
        }.frame(maxWidth: .infinity)
    }
}
