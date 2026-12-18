import SwiftUI

// Wave 3 (part 2): 39 achievement unlocked, 41 nutrition facts of me, 42 food charts,
// 32 review of my week, 37 front page, 21 chef's tasting menu.

enum ShareCardsWave3b {

    static var cards: [ShareCardSpec] { [
        ShareCardSpec(id: "39", name: Tr.t("Achievement"), wave: 3, needs: [.workout], usesPhoto: true, extra: { !achievements($0).isEmpty }) { s, d, p in s == .a ? ach39A(d, p) : ach39B(d) },
        ShareCardSpec(id: "41", name: Tr.t("Nutrition facts of me"), wave: 3, needs: [.stats], extra: { $0.calories != nil }) { s, d, _ in s == .a ? facts41A(d) : facts41B(d) },
        ShareCardSpec(id: "42", name: Tr.t("Food charts"), wave: 3, needs: [], extra: { $0.topFoodsMonth.count >= 3 }) { s, d, _ in s == .a ? chart42A(d) : chart42B(d) },
        ShareCardSpec(id: "32", name: Tr.t("Review of my week"), wave: 3, needs: [.week], usesPhoto: true) { s, d, p in s == .a ? review32A(d) : review32B(d, p) },
        ShareCardSpec(id: "37", name: Tr.t("Front page"), wave: 3, needs: [.workout], usesPhoto: true) { s, d, p in s == .a ? front37A(d, p) : front37B(d, p) },
        ShareCardSpec(id: "21", name: Tr.t("Tasting menu"), wave: 3, needs: [.food]) { s, d, _ in s == .a ? menu21A(d) : menu21B(d) },
    ] }

    // MARK: 39 Achievements: a rule table, each rule checks the user's own data

    static func achievements(_ d: ShareCardData) -> [(title: String, detail: String)] {
        var a: [(String, String)] = []
        let tenK = d.weekStepDays.filter { ($0 ?? 0) >= 10000 }.count
        if tenK >= 3 { a.append((Tr.t("Touched grass"), Tr.f("10,000 steps on %lld days this week", tenK))) }
        if !d.prs.isEmpty { a.append((Tr.t("Personal best"), d.prs[0].name)) }
        if d.streakWeeks >= 4 { a.append((Tr.t("Habit formed"), Tr.f("%lld weeks in a row", d.streakWeeks))) }
        if d.hasWorkout && d.hour < 7 { a.append((Tr.t("Early bird"), Tr.t("Trained before 7am"))) }
        if d.volumeKg >= 10000 { a.append((Tr.t("Ten tonnes"), Tr.t("10,000 kg in one session"))) }
        if [10, 25, 50, 100, 200, 500].contains(d.lifetimeSessions) { a.append((Tr.f("%lld workouts", d.lifetimeSessions), Tr.t("A real milestone"))) }
        return a
    }

    static func ach39A(_ d: ShareCardData, _ photo: UIImage?) -> AnyView {
        let a = achievements(d).first
        return scCard(Tr.t("Achievement"), bg: AnyView(SCPhoto(image: photo, tint: Color(hex: "1B2540"))), grain: false) {
            VStack {
                Spacer()
                HStack(spacing: 12) {
                    Image(systemName: "trophy.fill").font(.system(size: 30)).foregroundColor(Color(hex: "FFD166"))
                    VStack(alignment: .leading) {
                        Text(Tr.t("ACHIEVEMENT UNLOCKED")).font(SC.mono(11)).opacity(0.7)
                        Text(a?.title ?? "").font(SC.big(20)); Text(a?.detail ?? "").font(SC.body(13)).opacity(0.85)
                    }
                    Spacer()
                }.padding(14).background(.black.opacity(0.7)).clipShape(RoundedRectangle(cornerRadius: 16)).foregroundColor(.white)
            }
        }
    }
    static func ach39B(_ d: ShareCardData) -> AnyView {
        let a = achievements(d).first
        return scCard(Tr.t("Achievement"), bg: scBG(Color(hex: "0A0F1F"))) {
            VStack(spacing: 16) {
                Spacer()
                Text("LEVEL UP!").font(.system(size: 32, weight: .black, design: .monospaced)).foregroundColor(Color(hex: "FFD166"))
                Text(a?.title ?? "").font(.system(size: 20, weight: .bold, design: .monospaced)).foregroundColor(.white).multilineTextAlignment(.center)
                Text(a?.detail ?? "").font(SC.mono(13)).foregroundColor(.white.opacity(0.7)).multilineTextAlignment(.center)
                HStack(spacing: 4) { ForEach(0..<8, id: \.self) { i in Rectangle().fill(i < 6 ? SC.lime : Color.white.opacity(0.15)).frame(width: 24, height: 14) } }
                Spacer()
            }
        }
    }

    // MARK: 41 Nutrition facts of me (daily averages, from logs)

    static func facts41A(_ d: ShareCardData) -> AnyView {
        let sl = d.weekSleep.compactMap { $0 }; let st = d.weekStepDays.compactMap { $0 }
        return scCard(Tr.t("Nutrition facts of me"), dark: false, bg: scBG(.white), grain: false) {
            VStack(alignment: .leading, spacing: 6) {
                Spacer()
                Text(Tr.t("Nutrition Facts")).font(.system(size: 34, weight: .black)).foregroundColor(.black)
                Text(Tr.f("Serving size 1 %@", d.name.isEmpty ? Tr.t("Me") : d.name)).font(.system(size: 14, weight: .semibold))
                Rectangle().fill(.black).frame(height: 8)
                fact(Tr.t("Calories"), d.n("\(Int(d.calories ?? 0))"), big: true)
                fact(Tr.t("Protein"), d.n("\(Int(d.proteinG ?? 0)) g"))
                fact(Tr.t("Carbs"), d.n("\(Int(d.carbsG ?? 0)) g"))
                if !st.isEmpty { fact(Tr.t("Steps (avg)"), d.n((st.reduce(0, +) / st.count).formatted())) }
                if !sl.isEmpty { fact(Tr.t("Sleep (avg)"), d.hideNumbers ? "–" : ShareCardsWave2.hm(sl.reduce(0, +) / Double(sl.count))) }
                if d.teaGlassesToday > 0 { fact(Tr.t("Çay"), d.n("\(d.teaGlassesToday)")) }
                fact(Tr.t("Patience"), "0%")
                Spacer()
            }.foregroundColor(.black)
        }
    }
    private static func fact(_ a: String, _ b: String, big: Bool = false) -> some View {
        VStack(spacing: 3) { HStack { Text(a).font(.system(size: big ? 22 : 15, weight: .bold)); Spacer(); Text(b).font(.system(size: big ? 28 : 15, weight: .bold)) }; Rectangle().fill(.black).frame(height: 1) }
    }
    static func facts41B(_ d: ShareCardData) -> AnyView {
        let items = d.topFoodsMonth.isEmpty ? d.foodsToday.prefix(6).map { $0.name } : d.topFoodsMonth.map { $0.name }
        return scCard(Tr.t("Nutrition facts of me"), dark: false, bg: scBG(Color(hex: "E7D8BF"))) {
            VStack(spacing: 14) {
                Spacer()
                VStack(spacing: 6) {
                    Text(Tr.t("INGREDIENTS")).font(SC.mono(12))
                    Text(items.joined(separator: ", ")).font(SC.hand(22)).multilineTextAlignment(.center)
                }.padding(18).background(Color(hex: "FBF6E6")).clipShape(RoundedRectangle(cornerRadius: 10)).rotationEffect(.degrees(-2))
                Spacer()
            }.foregroundColor(SC.ink)
        }
    }

    // MARK: 42 Food charts

    static func chart42A(_ d: ShareCardData) -> AnyView {
        scCard(Tr.t("Food charts"), bg: scBG(Color(hex: "1A1033"))) {
            VStack(alignment: .leading, spacing: 8) {
                Spacer()
                Text(Tr.f("TOP FOODS · %@", d.monthName.uppercased())).font(SC.mono(12)).foregroundColor(SC.lime)
                ForEach(Array(d.topFoodsMonth.enumerated()), id: \.offset) { i, f in
                    HStack {
                        Text("\(i + 1)").font(SC.big(24)).frame(width: 30)
                        Text(f.name).font(SC.body(17)).lineLimit(1)
                        Spacer()
                        Text(move(i + 1, f.previousRank)).font(SC.mono(13)).foregroundColor(SC.lime)
                    }.padding(.vertical, 5)
                    Divider().overlay(.white.opacity(0.15))
                }
                Spacer()
            }.foregroundColor(.white)
        }
    }
    static func move(_ now: Int, _ prev: Int?) -> String {
        guard let prev else { return "NEW" }
        return prev > now ? "▲\(prev - now)" : prev < now ? "▼\(now - prev)" : "–"
    }
    static func chart42B(_ d: ShareCardData) -> AnyView {
        scCard(Tr.t("Food charts"), dark: false, bg: scBG(SC.coral)) {
            VStack(spacing: 14) {
                Spacer()
                ZStack {
                    Circle().fill(SC.ink).frame(width: 210).offset(x: 54)
                    RoundedRectangle(cornerRadius: 10).fill(SC.paper).frame(width: 210, height: 210)
                        .overlay(VStack(spacing: 4) { Text(Tr.t("No. 1")).font(SC.mono(12)); Text(d.topFoodsMonth.first?.name ?? "").font(SC.big(30)).multilineTextAlignment(.center).minimumScaleFactor(0.5) }.foregroundColor(SC.ink).padding(12))
                }.offset(x: -30)
                Text(Tr.f("Most logged in %@", d.monthName)).font(SC.mono(12)).foregroundColor(SC.ink)
                Spacer()
            }
        }
    }

    // MARK: 32 Review of my week

    static func stars(_ d: ShareCardData) -> Double {
        let g = ShareCardsWave3.weekGrades(d); guard !g.isEmpty else { return 3 }
        return (g.map { $0.1 }.reduce(0, +) / Double(g.count) * 5 * 2).rounded() / 2
    }
    static func starText(_ x: Double) -> String { String(repeating: "★", count: Int(x)) + (x.truncatingRemainder(dividingBy: 1) > 0 ? "½" : "") }
    static func reviewLine(_ d: ShareCardData) -> String {
        if !d.prs.isEmpty { return Tr.t("A breakthrough third act: a new personal best.") }
        if d.weekSessions >= 4 { return Tr.t("Relentless pacing. Four sessions and no fear.") }
        if d.weekSessions >= 3 { return Tr.t("A solid, steady week with real commitment.") }
        return Tr.t("A quiet week, but the hero showed up.")
    }
    static func review32A(_ d: ShareCardData) -> AnyView {
        scCard(Tr.t("Review of my week"), dark: false, bg: scBG(Color(hex: "EFE8D6"))) {
            VStack(alignment: .leading, spacing: 10) {
                Spacer()
                Text(Tr.f("★ Review: “My Week %lld”", d.weekNumber)).font(SC.serif(26)).foregroundColor(SC.ink)
                Text(starText(stars(d))).font(.system(size: 34)).foregroundColor(Color(hex: "C62828"))
                Text(reviewLine(d)).font(SC.serif(18)).foregroundColor(SC.ink)
                Spacer()
            }.frame(maxWidth: .infinity, alignment: .leading)
        }
    }
    static func review32B(_ d: ShareCardData, _ photo: UIImage?) -> AnyView {
        scCard(Tr.t("Review of my week"), bg: AnyView(SCPhoto(image: photo, tint: Color(hex: "3A1230"))), grain: false) {
            VStack(spacing: 8) {
                Spacer()
                Text(starText(stars(d))).font(.system(size: 30)).foregroundColor(Color(hex: "FFD166"))
                Text(Tr.f("MY WEEK %lld", d.weekNumber)).font(.system(size: 44, weight: .black, design: .serif))
                Text(reviewLine(d)).font(SC.serif(15)).multilineTextAlignment(.center).opacity(0.9)
                Spacer().frame(height: 10)
            }.foregroundColor(.white).shadow(color: .black.opacity(0.6), radius: 6)
        }
    }

    // MARK: 37 Front page

    static func headline(_ d: ShareCardData) -> String {
        if let p = d.prs.max(by: { $0.newKg < $1.newKg }) { return Tr.f("Local person lifts %@ kg in %@", d.v(p.newKg), p.name) }
        return Tr.f("Local person moves %@ tonnes", d.tonnes(d.volumeKg))
    }
    static func front37A(_ d: ShareCardData, _ photo: UIImage?) -> AnyView {
        scCard(Tr.t("Front page"), dark: false, bg: scBG(Color(hex: "EFE8D6"))) {
            VStack(spacing: 8) {
                Text("The Paya Times").font(.system(size: 34, weight: .black, design: .serif)).foregroundColor(SC.ink)
                Divider().overlay(SC.ink)
                Text(headline(d)).font(.system(size: 26, weight: .bold, design: .serif)).foregroundColor(SC.ink).multilineTextAlignment(.center)
                SCPhoto(image: photo, tint: .gray, scrim: false).frame(height: 170).saturation(0).clipShape(Rectangle())
                HStack(alignment: .top) {
                    Text(Tr.f("Session lasted %@. Sources say it was heavy.", d.clock)).font(SC.serif(12))
                    Text(Tr.f("%lld sets completed, no complaints filed.", d.sets)).font(SC.serif(12))
                }.foregroundColor(SC.ink)
                Spacer()
            }
        }
    }
    static func front37B(_ d: ShareCardData, _ photo: UIImage?) -> AnyView {
        scCard(Tr.t("Front page"), bg: scBG(Color(hex: "D91E18")), grain: false) {
            VStack(spacing: 10) {
                Text("THE PAYA").font(.system(size: 36, weight: .black)).foregroundColor(.white)
                Text(d.title.lowercased().contains("leg") ? Tr.t("SHOCK AS HE DOES LEG DAY") : Tr.t("SHOCK AS HE ACTUALLY SHOWS UP")).font(.system(size: 34, weight: .black)).foregroundColor(.white).multilineTextAlignment(.center)
                SCPhoto(image: photo, tint: .black.opacity(0.5), scrim: false).frame(height: 200).clipShape(RoundedRectangle(cornerRadius: 4))
                Text(Tr.f("%@ kg moved. Experts amazed.", d.v(d.volumeKg))).font(.system(size: 16, weight: .heavy)).foregroundColor(.white)
                Spacer()
            }
        }
    }

    // MARK: 21 Chef's tasting menu (today's logged foods are the courses)

    static let courseNames = ["Amuse-bouche", "Entrée", "Main", "Intermezzo", "Dessert"]
    static func menu21A(_ d: ShareCardData) -> AnyView {
        let items = Array(d.foodsToday.prefix(5))
        return scCard(Tr.t("Tasting menu"), dark: false, bg: scBG(Color(hex: "F3E9D2"))) {
            VStack(spacing: 12) {
                Text(Tr.t("Menu du jour")).font(SC.serif(32)).foregroundColor(SC.ink).padding(.top, 8)
                ForEach(Array(items.enumerated()), id: \.offset) { i, f in
                    VStack(spacing: 2) {
                        Text(courseNames[min(i, courseNames.count - 1)].uppercased()).font(SC.mono(11)).opacity(0.6)
                        Text(f.name).font(SC.serif(18)).multilineTextAlignment(.center).lineLimit(2)
                        Text(d.n("\(Int(f.protein)) g protein")).font(SC.serif(12)).italic().opacity(0.7)
                    }.foregroundColor(SC.ink)
                }
                Spacer()
            }
        }
    }
    static func menu21B(_ d: ShareCardData) -> AnyView {
        scCard(Tr.t("Tasting menu"), bg: scBG(Color(hex: "23302B"))) {
            VStack(alignment: .leading, spacing: 8) {
                Text(Tr.t("Today's specials")).font(SC.hand(34)).padding(.top, 8)
                ForEach(Array(d.foodsToday.prefix(6).enumerated()), id: \.offset) { _, f in
                    HStack { Text(f.name).font(SC.hand(20)).lineLimit(1); Spacer(); Text(d.n("\(Int(f.kcal))")).font(SC.hand(20)) }
                    Divider().overlay(.white.opacity(0.3))
                }
                Spacer()
            }.foregroundColor(.white.opacity(0.92))
        }
    }
}
