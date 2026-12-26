import SwiftUI

// MARK: - Wave 6: 100 cards = 10 numbers x 10 layouts
//
// Every card shows ONE real number from ShareCardData (hidden when Paya does not have it)
// in one of ten layouts. Style A = dark, style B = light. Ids 200...299.

enum ShareCardsWave6 {
    struct Stat {
        let key: String
        let title: String
        let emoji: String
        let need: ShareCardNeed
        let value: (ShareCardData) -> String
        let unit: String
        let progress: (ShareCardData) -> Double   // 0...1 for ring / bar layouts
        let tint: Color
    }

    static var stats: [Stat] { [
        Stat(key: "volume", title: Tr.t("Total lifted"), emoji: "🏋️", need: .workout,
             value: { $0.tonnes($0.volumeKg) }, unit: "t", progress: { min(1, $0.volumeKg / 10000) }, tint: SC.lime),
        Stat(key: "sets", title: Tr.t("Sets"), emoji: "🔁", need: .workout,
             value: { $0.n("\($0.sets)") }, unit: "", progress: { min(1, Double($0.sets) / 30) }, tint: SC.coral),
        Stat(key: "reps", title: Tr.t("Reps"), emoji: "💥", need: .workout,
             value: { $0.n("\($0.reps)") }, unit: "", progress: { min(1, Double($0.reps) / 300) }, tint: SC.z4),
        Stat(key: "time", title: Tr.t("Time"), emoji: "⏱️", need: .workout,
             value: { $0.clock }, unit: "", progress: { min(1, Double($0.durationSec) / 5400) }, tint: SC.z12),
        Stat(key: "streak", title: Tr.t("Week streak"), emoji: "🔥", need: .lifetime,
             value: { $0.n("\($0.streakWeeks)") }, unit: Tr.t("weeks"), progress: { min(1, Double($0.streakWeeks) / 12) }, tint: SC.coral),
        Stat(key: "week", title: Tr.t("This week"), emoji: "📅", need: .week,
             value: { $0.n("\($0.weekSessions)") }, unit: Tr.t("workouts"), progress: { min(1, Double($0.weekSessions) / 5) }, tint: SC.lime),
        Stat(key: "total", title: Tr.t("All workouts"), emoji: "🏆", need: .lifetime,
             value: { $0.n("\($0.lifetimeSessions)") }, unit: "", progress: { min(1, Double($0.lifetimeSessions) / 100) }, tint: SC.z4),
        Stat(key: "steps", title: Tr.t("Steps"), emoji: "👟", need: .steps,
             value: { $0.n("\($0.stepsToday ?? $0.weekSteps ?? 0)") }, unit: "", progress: { min(1, Double($0.stepsToday ?? 0) / 10000) }, tint: SC.z3),
        Stat(key: "sleep", title: Tr.t("Sleep"), emoji: "😴", need: .sleep,
             value: { $0.v($0.sleepHours ?? 0, 1) }, unit: Tr.t("h"), progress: { min(1, ($0.sleepHours ?? 0) / max(1, $0.sleepTargetHours)) }, tint: SC.z12),
        Stat(key: "protein", title: Tr.t("Protein"), emoji: "🥩", need: .food,
             value: { $0.v($0.proteinG ?? 0) }, unit: "g", progress: { min(1, ($0.proteinG ?? 0) / max(1, $0.proteinTargetG ?? 150)) }, tint: SC.coral),
    ] }

    /// The six ids that were empty in the old list (6, 17, 29, 31, 40, 43), rebuilt in the S1 look:
    /// one number, one picture, dark or light. Each only shows when Paya has the number.
    static var gapCards: [ShareCardSpec] {
        func spec(_ id: String, _ st: Stat, layout: Int, need: ShareCardNeed, extra: @escaping (ShareCardData) -> Bool) -> ShareCardSpec {
            var sp = ShareCardSpec(id: id, name: st.title, wave: 6, needs: [need]) { style, d, _ in card(st, layout, style, d) }
            sp.extra = extra
            return sp
        }
        return [
            spec("6", Stat(key: "rest", title: Tr.t("Rest between sets"), emoji: "⏳", need: .workout,
                           value: { $0.n("\(Int($0.restRatio ?? 0))") }, unit: Tr.t("seconds"), progress: { min(1, ($0.restRatio ?? 0) / 180) }, tint: SC.z12),
                 layout: 0, need: .workout, extra: { ($0.restRatio ?? 0) > 0 }),
            spec("17", Stat(key: "longest", title: Tr.t("Longest streak"), emoji: "🔥", need: .lifetime,
                            value: { $0.n("\($0.longestRunDays)") }, unit: Tr.t("days"), progress: { min(1, Double($0.longestRunDays) / 30) }, tint: SC.coral),
                 layout: 4, need: .lifetime, extra: { $0.longestRunDays > 0 }),
            spec("29", Stat(key: "rhr", title: Tr.t("Resting heart rate"), emoji: "❤️", need: .sleep,
                            value: { $0.v($0.restingHR ?? 0) }, unit: "bpm", progress: { 1 - min(1, max(0, (($0.restingHR ?? 60) - 40) / 60)) }, tint: SC.z5),
                 layout: 1, need: .sleep, extra: { ($0.restingHR ?? 0) > 0 }),
            spec("31", Stat(key: "water", title: Tr.t("Water"), emoji: "💧", need: .food,
                            value: { $0.n(String(format: "%.1f", Double($0.waterMl ?? 0) / 1000)) }, unit: Tr.t("litres"),
                            progress: { min(1, Double($0.waterMl ?? 0) / Double(max(1, $0.waterTargetMl ?? 2500))) }, tint: SC.z12),
                 layout: 2, need: .food, extra: { ($0.waterMl ?? 0) > 0 }),
            spec("40", Stat(key: "weeksteps", title: Tr.t("Steps this week"), emoji: "👟", need: .steps,
                            value: { $0.n("\($0.weekSteps ?? 0)") }, unit: "", progress: { min(1, Double($0.weekSteps ?? 0) / 70000) }, tint: SC.z3),
                 layout: 5, need: .steps, extra: { ($0.weekSteps ?? 0) > 0 }),
            spec("43", Stat(key: "kcal", title: Tr.t("Calories"), emoji: "🍽️", need: .food,
                            value: { $0.v($0.calories ?? 0) }, unit: "kcal", progress: { min(1, ($0.calories ?? 0) / 2500) }, tint: SC.z4),
                 layout: 8, need: .food, extra: { ($0.calories ?? 0) > 0 }),
        ]
    }

    static let layoutNames = ["Big", "Ring", "Bar", "Receipt", "Badge", "Poster", "Stripes", "Stamp", "Split", "Minimal"]

    static var cards: [ShareCardSpec] {
        var out: [ShareCardSpec] = []
        for (si, st) in stats.enumerated() {
            for (li, lname) in layoutNames.enumerated() {
                out.append(ShareCardSpec(id: "\(200 + si * 10 + li)", name: st.title + " · " + Tr.t(lname), wave: 6, needs: [st.need]) { style, d, _ in
                    card(st, li, style, d)
                })
            }
        }
        return out + gapCards
    }

    private static func card(_ st: Stat, _ layout: Int, _ style: ShareCardStyle, _ d: ShareCardData) -> AnyView {
        let dark = style == .a
        let fg: Color = dark ? .white : SC.ink
        let bg: AnyView = dark ? scBG([Color(hex: "0E0F12"), st.tint.opacity(0.35)]) : scBG([SC.paper, st.tint.opacity(0.25)])
        let value = st.value(d), p = st.progress(d)
        let name = st.title + " · " + Tr.t(layoutNames[layout])
        return scCard(name, dark: dark, bg: bg) {
            VStack(spacing: 14) {
                Spacer()
                switch layout {
                case 0: // Big number
                    Text(st.emoji).font(.system(size: 54))
                    Text(value).font(SC.big(110)).foregroundColor(fg).minimumScaleFactor(0.4).lineLimit(1)
                    caption(st, fg)
                case 1: // Ring
                    ZStack {
                        Circle().stroke(fg.opacity(0.12), lineWidth: 16)
                        Circle().trim(from: 0, to: max(0.03, p)).stroke(st.tint, style: StrokeStyle(lineWidth: 16, lineCap: .round)).rotationEffect(.degrees(-90))
                        VStack(spacing: 2) {
                            Text(value).font(SC.big(60)).foregroundColor(fg).minimumScaleFactor(0.4).lineLimit(1)
                            if !st.unit.isEmpty { Text(st.unit).font(SC.mono(13)).foregroundColor(fg.opacity(0.6)) }
                        }.padding(24)
                    }.frame(width: 250, height: 250)
                    Text(st.title).font(SC.body(18)).foregroundColor(fg)
                case 2: // Bar
                    Text(st.title.uppercased()).font(SC.mono(13)).foregroundColor(st.tint)
                    Text(value).font(SC.big(80)).foregroundColor(fg).minimumScaleFactor(0.4).lineLimit(1)
                    GeometryReader { g in
                        ZStack(alignment: .leading) {
                            Capsule().fill(fg.opacity(0.12))
                            Capsule().fill(st.tint).frame(width: max(14, g.size.width * p))
                        }
                    }.frame(height: 18)
                    if !st.unit.isEmpty { Text(st.unit).font(SC.mono(12)).foregroundColor(fg.opacity(0.6)) }
                case 3: // Receipt
                    VStack(alignment: .leading, spacing: 8) {
                        Text("PAYA · " + (d.dateText.isEmpty ? "" : d.dateText)).font(SC.mono(12))
                        Divider().overlay(fg.opacity(0.4))
                        HStack { Text(st.title.uppercased()); Spacer(); Text(value + (st.unit.isEmpty ? "" : " " + st.unit)) }.font(SC.mono(16))
                        Divider().overlay(fg.opacity(0.4))
                        Text(Tr.t("THANK YOU, KEEP GOING")).font(SC.mono(11)).opacity(0.7)
                    }.foregroundColor(fg).padding(18)
                    .background(RoundedRectangle(cornerRadius: 6).fill(fg.opacity(0.08)))
                case 4: // Badge
                    ZStack {
                        Circle().fill(st.tint).frame(width: 210, height: 210)
                        Circle().stroke(Color.black.opacity(0.25), lineWidth: 3).frame(width: 186, height: 186)
                        VStack(spacing: 2) {
                            Text(st.emoji).font(.system(size: 44))
                            Text(value).font(SC.big(52)).foregroundColor(.black).minimumScaleFactor(0.4).lineLimit(1)
                        }.padding(26)
                    }
                    Text(st.title.uppercased()).font(SC.mono(14)).foregroundColor(fg)
                case 5: // Poster
                    Text(st.title.uppercased()).font(SC.big(44)).foregroundColor(fg.opacity(0.9)).multilineTextAlignment(.center).minimumScaleFactor(0.5)
                    Text(value).font(SC.big(96)).foregroundColor(st.tint).minimumScaleFactor(0.4).lineLimit(1)
                    Text(d.name.isEmpty ? "" : d.name.uppercased()).font(SC.mono(13)).foregroundColor(fg.opacity(0.6))
                case 6: // Stripes
                    ForEach(0..<5, id: \.self) { i in
                        HStack {
                            Text(value).font(SC.big(i == 2 ? 70 : 44)).foregroundColor(i == 2 ? st.tint : fg.opacity(0.18 + Double(2 - abs(2 - i)) * 0.1))
                                .minimumScaleFactor(0.4).lineLimit(1)
                        }
                    }
                    caption(st, fg)
                case 7: // Stamp
                    VStack(spacing: 6) {
                        Text(value).font(SC.big(80)).minimumScaleFactor(0.4).lineLimit(1)
                        Text(st.title.uppercased()).font(SC.mono(15))
                    }
                    .foregroundColor(st.tint).padding(26)
                    .overlay(RoundedRectangle(cornerRadius: 14).stroke(st.tint, lineWidth: 5))
                    .rotationEffect(.degrees(-8))
                case 8: // Split
                    HStack(spacing: 0) {
                        Text(st.emoji).font(.system(size: 76)).frame(maxWidth: .infinity)
                        Rectangle().fill(fg.opacity(0.25)).frame(width: 2, height: 120)
                        VStack(spacing: 4) {
                            Text(value).font(SC.big(56)).foregroundColor(fg).minimumScaleFactor(0.4).lineLimit(1)
                            Text(st.title).font(SC.body(15)).foregroundColor(fg.opacity(0.7))
                        }.frame(maxWidth: .infinity)
                    }
                default: // Minimal
                    Text(value + (st.unit.isEmpty ? "" : " " + st.unit)).font(SC.serif(54)).foregroundColor(fg).minimumScaleFactor(0.4).lineLimit(1)
                    Rectangle().fill(st.tint).frame(width: 60, height: 3)
                    Text(st.title).font(SC.body(16)).foregroundColor(fg.opacity(0.7))
                }
                Spacer()
            }
            .frame(maxWidth: .infinity)
        }
    }

    private static func caption(_ st: Stat, _ fg: Color) -> some View {
        VStack(spacing: 2) {
            Text(st.title.uppercased()).font(SC.mono(14)).foregroundColor(fg.opacity(0.8))
            if !st.unit.isEmpty { Text(st.unit).font(SC.mono(12)).foregroundColor(fg.opacity(0.55)) }
        }
    }
}
