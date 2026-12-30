import SwiftUI

// MARK: - Wave 7 (audit Dec 24): the original ideas 6, 17, 29 and 31 from the owner's card sheet.
// The ids 6/17/29/31 were already used by Wave 6 stand-ins, so these get 406/417/429/431.
// Friend cards use only the Gym Duo data the friend chose to share (training days always; volume/sets
// only when shared). Each card hides itself when that number is missing. Nothing is invented.

enum ShareCardsWave7 {
    static var cards: [ShareCardSpec] {
        var together = ShareCardSpec(id: "406", name: NCopy.t("Training together", "Birlikdə məşq"), wave: 7, needs: [.duel]) { s, d, _ in
            s == .a ? together6A(d) : together6B(d) }
        together.extra = { ($0.todayMyVol ?? 0) > 0 && ($0.todayFriendVol ?? 0) > 0 }
        // Gym Guide 6B (Emin: "Paya üçün pulsuz veb alət: B Paylaşma şəkli"): this week's top muscle, with the body.
        var weekMuscle = ShareCardSpec(id: "407", name: NCopy.t("This week's muscle", "Bu həftənin əzələsi"), wave: 7, needs: [.week]) { _, d, _ in
            weekMuscle7(d) }
        weekMuscle.extra = { !$0.weekMuscleSets.isEmpty }
        return [
            weekMuscle,
            together,
            ShareCardSpec(id: "417", name: NCopy.t("Weekly duel", "Həftəlik duel"), wave: 7, needs: [.duel]) { s, d, _ in
                s == .a ? duel17A(d) : duel17B(d) },
            ShareCardSpec(id: "429", name: NCopy.t("Loser cooks", "Uduzan bişirir"), wave: 7, needs: [.duel]) { s, d, _ in
                s == .a ? cooks29A(d) : cooks29B(d) },
            ShareCardSpec(id: "440", name: NCopy.t("Star sign", "Bürc"), wave: 7, needs: [.starSign]) { s, d, _ in
                s == .a ? star40A(d) : star40B(d) },
            ShareCardSpec(id: "443", name: NCopy.t("Floors climbed", "Qalxılan mərtəbələr"), wave: 7, needs: [.flights]) { s, d, _ in
                s == .a ? floors43A(d) : floors43B(d) },
            ShareCardSpec(id: "431", name: NCopy.t("Supplement passport", "Əlavə pasportu"), wave: 7, needs: [.doseStreak]) { s, d, _ in
                s == .a ? passport31A(d) : passport31B(d) },
        ]
    }

    private static func friend(_ d: ShareCardData) -> String { d.friendName ?? NCopy.t("Partner", "Məşq yoldaşı") }
    private static func t(_ kg: Double?) -> String { kg.map { String(format: $0 >= 10000 ? "%.0f" : "%.1f", $0 / 1000) + " t" } ?? "–" }
    /// Leader by gym days, then volume. nil = tie.
    private static func meAhead(_ d: ShareCardData) -> Bool? {
        if d.duelMyDays != d.duelFriendDays { return d.duelMyDays > d.duelFriendDays }
        if let a = d.duelMyVol, let b = d.duelFriendVol, a != b { return a > b }
        return nil
    }

    // MARK: 6 Training together

    static func together6A(_ d: ShareCardData) -> AnyView {
        let me = d.todayMyVol ?? 0, fr = d.todayFriendVol ?? 0
        return scCard(NCopy.t("Training together", "Birlikdə məşq"), dark: false, bg: scBG([SC.lime, SC.coral], .leading, .trailing)) {
            VStack(alignment: .leading, spacing: 14) {
                Text(d.dateText.uppercased()).font(SC.mono(12)).opacity(0.7)
                Text(NCopy.t("Trained together", "Birlikdə məşq etdik")).font(SC.big(44)).minimumScaleFactor(0.6)
                HStack(alignment: .top) {
                    VStack(alignment: .leading) {
                        Text(NCopy.t("Me", "Mən")).font(SC.mono(12)); Text(d.n(t(me))).font(SC.big(30))
                    }
                    Spacer()
                    VStack(alignment: .trailing) {
                        Text(friend(d).uppercased()).font(SC.mono(12)).lineLimit(1); Text(d.n(t(fr))).font(SC.big(30))
                    }
                }
                Spacer()
                VStack(alignment: .leading, spacing: 4) {
                    Text(NCopy.t("TOGETHER", "BİRLİKDƏ")).font(SC.mono(12)).opacity(0.7)
                    Text(d.n(t(me + fr))).font(SC.big(48))
                }
                .padding(16).frame(maxWidth: .infinity, alignment: .leading)
                .background(SC.ink.opacity(0.9)).foregroundColor(SC.lime)
                .clipShape(RoundedRectangle(cornerRadius: 18))
            }
            .foregroundColor(SC.ink)
        }
    }

    static func together6B(_ d: ShareCardData) -> AnyView {
        let me = d.todayMyVol ?? 0, fr = d.todayFriendVol ?? 0
        return scCard(NCopy.t("Training together", "Birlikdə məşq"), bg: scBG(SC.ink)) {
            VStack(spacing: 18) {
                Text(NCopy.t("Same gym. Same time.", "Eyni zal. Eyni saat.")).font(SC.big(40)).multilineTextAlignment(.center).minimumScaleFactor(0.6)
                ZStack {
                    Circle().fill(SC.lime.opacity(0.35)).frame(width: 190).offset(x: -55)
                    Circle().fill(SC.coral.opacity(0.35)).frame(width: 190).offset(x: 55)
                    Text(d.n(t(me + fr))).font(SC.big(30)).foregroundColor(.white)
                    Text(d.n(t(me))).font(SC.mono(14)).offset(x: -110)
                    Text(d.n(t(fr))).font(SC.mono(14)).offset(x: 110)
                }
                .frame(height: 200)
                HStack {
                    Text(NCopy.t("Me", "Mən")).font(SC.mono(12)); Spacer(); Text(friend(d).uppercased()).font(SC.mono(12)).lineLimit(1)
                }
            }
            .foregroundColor(.white)
        }
    }

    // MARK: 17 Weekly duel

    static func duel17A(_ d: ShareCardData) -> AnyView {
        scCard(NCopy.t("Weekly duel", "Həftəlik duel"), dark: false, bg: scBG(SC.paper)) {
            VStack(alignment: .leading, spacing: 10) {
                Text(NCopy.t("THIS WEEK'S DUEL", "BU HƏFTƏNİN DUELİ")).font(SC.mono(12)).opacity(0.6)
                Text(NCopy.t("ME", "MƏN")).font(SC.big(64)).foregroundColor(Color(hex: "2563EB"))
                Text("vs").font(SC.serif(30)).italic()
                Text(friend(d).uppercased()).font(SC.big(56)).foregroundColor(SC.coral).lineLimit(1).minimumScaleFactor(0.5)
                HStack(spacing: 10) {
                    box(NCopy.t("Me", "Mən"), d.n("\(d.duelMyDays)"), Color(hex: "2563EB"))
                    box(friend(d), d.n("\(d.duelFriendDays)"), SC.coral)
                }
                Text(NCopy.t("gym days", "zal günü")).font(SC.body(14)).opacity(0.7)
                Spacer()
            }
            .foregroundColor(SC.ink)
        }
    }

    private static func box(_ who: String, _ v: String, _ c: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(who.uppercased()).font(SC.mono(11)).foregroundColor(c).lineLimit(1)
            Text(v).font(SC.big(32)).foregroundColor(SC.ink)
        }
        .padding(12).frame(maxWidth: .infinity, alignment: .leading)
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(c, lineWidth: 2))
    }

    static func duel17B(_ d: ShareCardData) -> AnyView {
        scCard(NCopy.t("Weekly duel", "Həftəlik duel"), bg: scBG(Color(hex: "151A2E"))) {
            VStack(spacing: 14) {
                HStack {
                    Text(NCopy.t("ME", "MƏN")).font(SC.mono(12)).foregroundColor(Color(hex: "7CC4FF"))
                    Spacer()
                    Text(friend(d).uppercased()).font(SC.mono(12)).foregroundColor(SC.z4).lineLimit(1)
                }
                HStack(spacing: 18) {
                    Text(d.n("\(d.duelMyDays)")).font(SC.big(96)).foregroundColor(Color(hex: "7CC4FF"))
                    Text(":").font(SC.big(60)).opacity(0.5)
                    Text(d.n("\(d.duelFriendDays)")).font(SC.big(96)).foregroundColor(SC.z4)
                }
                row(NCopy.t("Gym days", "Zal günü"), d.n("\(d.duelMyDays)"), d.n("\(d.duelFriendDays)"))
                if let a = d.duelMyVol, let b = d.duelFriendVol { row(NCopy.t("Lifted", "Qaldırılıb"), d.n(t(a)), d.n(t(b))) }
                if let a = d.duelMySets, let b = d.duelFriendSets { row(NCopy.t("Sets", "Set"), d.n("\(a)"), d.n("\(b)")) }
                Spacer()
            }
            .foregroundColor(.white)
        }
    }

    private static func row(_ label: String, _ a: String, _ b: String) -> some View {
        HStack {
            Text(a).font(SC.mono(15)).frame(width: 80, alignment: .leading)
            Spacer()
            Text(label.uppercased()).font(SC.mono(11)).opacity(0.6)
            Spacer()
            Text(b).font(SC.mono(15)).frame(width: 80, alignment: .trailing)
        }
        .padding(.vertical, 6)
        .overlay(Rectangle().frame(height: 1).opacity(0.15), alignment: .bottom)
    }

    // MARK: 29 Loser cooks

    static func cooks29A(_ d: ShareCardData) -> AnyView {
        let lead = meAhead(d)
        let line = lead == nil ? NCopy.t("Tied so far", "Hələlik bərabər") : (lead! ? NCopy.f("%@ cooks", "%@ bişirir", friend(d)) : NCopy.t("I cook", "Mən bişirirəm"))
        return scCard(NCopy.t("Loser cooks", "Uduzan bişirir"), dark: false, bg: scBG(SC.paper)) {
            VStack(alignment: .leading, spacing: 14) {
                Text(NCopy.t("Loser cooks on Friday.", "Uduzan cümə günü bişirir.")).font(SC.big(46)).minimumScaleFactor(0.6)
                HStack {
                    Text(NCopy.t("Me", "Mən")).font(SC.mono(12)); Spacer(); Text(friend(d).uppercased()).font(SC.mono(12)).lineLimit(1)
                }
                row(NCopy.t("Gym days", "Zal günü"), d.n("\(d.duelMyDays)"), d.n("\(d.duelFriendDays)"))
                if let a = d.duelMyVol, let b = d.duelFriendVol { row(NCopy.t("Lifted", "Qaldırılıb"), d.n(t(a)), d.n(t(b))) }
                Spacer()
                Text(d.hideNumbers ? NCopy.t("Loser cooks on Friday.", "Uduzan cümə günü bişirir.") : line).font(SC.big(28))
                    .padding(14).frame(maxWidth: .infinity, alignment: .leading)
                    .background(SC.lime).clipShape(RoundedRectangle(cornerRadius: 14))
            }
            .foregroundColor(SC.ink)
        }
    }

    static func cooks29B(_ d: ShareCardData) -> AnyView {
        // Rope position: my share of gym days (0.5 = tie).
        let total = max(1, d.duelMyDays + d.duelFriendDays)
        let share = Double(d.duelMyDays) / Double(total)
        let gap = abs(d.duelMyDays - d.duelFriendDays)
        let headline = meAhead(d) == true ? NCopy.f("I'm %lld days ahead.", "%lld gün öndəyəm.", gap)
            : meAhead(d) == false ? NCopy.f("%@ is ahead. For now.", "%@ öndədir. Hələlik.", friend(d)) : NCopy.t("Neck and neck.", "Baş-başa.")
        return scCard(NCopy.t("Loser cooks", "Uduzan bişirir"), dark: false, bg: scBG(SC.lime)) {
            VStack(alignment: .leading, spacing: 18) {
                Text(d.hideNumbers ? NCopy.t("Loser cooks on Friday.", "Uduzan cümə günü bişirir.") : headline).font(SC.big(44)).minimumScaleFactor(0.6)
                GeometryReader { g in
                    ZStack(alignment: .leading) {
                        Rectangle().fill(SC.ink).frame(height: 4).offset(y: 0)
                        Rectangle().fill(SC.coral).frame(width: 4, height: 30)
                            .offset(x: g.size.width * CGFloat(1 - share) - 2)
                        Text("🧍").font(.system(size: 34)).offset(x: -6, y: -36)
                        Text("🧍").font(.system(size: 34)).offset(x: g.size.width - 30, y: -36)
                    }
                    .frame(maxHeight: .infinity)
                }
                .frame(height: 90)
                HStack {
                    Text(NCopy.t("Me", "Mən") + " · " + d.n("\(d.duelMyDays)")).font(SC.mono(13))
                    Spacer()
                    Text(friend(d) + " · " + d.n("\(d.duelFriendDays)")).font(SC.mono(13)).lineLimit(1)
                }
                Text(NCopy.t("gym days this week", "bu həftə zal günü")).font(SC.body(14)).opacity(0.7)
                Spacer()
            }
            .foregroundColor(SC.ink)
        }
    }

    // MARK: 40 Star sign (just for fun; only with a birth date)

    static func star40A(_ d: ShareCardData) -> AnyView {
        let i = d.starSign ?? 0
        return scCard(NCopy.t("Star sign", "Bürc"), bg: scBG([Color(hex: "2A1B4A"), SC.ink])) {
            VStack(alignment: .leading, spacing: 14) {
                Text(verbatim: StarSign.glyph[i]).font(.system(size: 96))
                Text(verbatim: StarSign.name(i)).font(SC.big(56))
                Text(verbatim: StarSign.gymLine(i)).font(SC.serif(26))
                Spacer()
                Text(verbatim: NCopy.f("%@ workouts this week", "bu həftə %@ məşq", d.n("\(d.weekSessions)"))).font(SC.mono(13)).opacity(0.7)
            }
            .foregroundColor(.white)
        }
    }

    static func star40B(_ d: ShareCardData) -> AnyView {
        let i = d.starSign ?? 0
        return scCard(NCopy.t("Star sign", "Bürc"), dark: false, bg: scBG(SC.paper)) {
            VStack(alignment: .leading, spacing: 12) {
                Text(verbatim: NCopy.t("GYM HOROSCOPE", "ZAL BÜRCÜ")).font(SC.mono(12)).opacity(0.7)
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text(verbatim: StarSign.glyph[i]).font(.system(size: 54))
                    Text(verbatim: StarSign.name(i)).font(SC.big(44))
                }
                Text(verbatim: StarSign.gymLine(i)).font(SC.serif(28))
                Spacer()
                Text(verbatim: NCopy.t("Just for fun.", "Sadəcə əyləncə üçün.")).font(SC.mono(12)).opacity(0.6)
            }
            .foregroundColor(SC.ink)
        }
    }

    // MARK: 43 Floors climbed (about 3 m a floor)

    private static func metres(_ d: ShareCardData) -> Int { d.weekFlights * 3 }

    static func floors43A(_ d: ShareCardData) -> AnyView {
        let n = min(30, max(1, d.weekFlights / 5))
        return scCard(NCopy.t("Floors climbed", "Qalxılan mərtəbələr"), bg: scBG([Color(hex: "1B2A4A"), SC.ink])) {
            VStack(alignment: .leading, spacing: 14) {
                Text(NCopy.t("THIS WEEK", "BU HƏFTƏ")).font(SC.mono(12)).opacity(0.7)
                Text(d.n("\(d.weekFlights)")).font(SC.big(96))
                Text(NCopy.t("floors climbed", "mərtəbə qalxdım")).font(SC.body(18)).opacity(0.8)
                Spacer()
                HStack(alignment: .bottom, spacing: 4) {
                    ForEach(0..<n, id: \.self) { i in
                        RoundedRectangle(cornerRadius: 2).fill(i == n - 1 ? SC.lime : SC.z12.opacity(0.5))
                            .frame(height: CGFloat(10 + i * 7))
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .foregroundColor(.white)
        }
    }

    static func floors43B(_ d: ShareCardData) -> AnyView {
        // Baku landmarks: Maiden Tower 29.5 m, Flame Towers 182 m.
        let m = metres(d)
        let line = m >= 182 ? NCopy.f("Higher than the Flame Towers (%@ m).", "Alov Qüllələrindən hündür (%@ m).", d.n("\(m)"))
            : NCopy.f("%@ times the Maiden Tower.", "Qız Qalası %@ dəfə.", d.n(num1(Double(m) / 29.5)))
        return scCard(NCopy.t("Floors climbed", "Qalxılan mərtəbələr"), dark: false, bg: scBG(SC.paper)) {
            VStack(alignment: .leading, spacing: 14) {
                Text(d.n("\(m) m")).font(SC.big(80))
                Text(line).font(SC.serif(28))
                Spacer()
                Text(NCopy.f("%@ floors this week", "bu həftə %@ mərtəbə", d.n("\(d.weekFlights)"))).font(SC.mono(13)).opacity(0.7)
            }
            .foregroundColor(SC.ink)
        }
    }

    // MARK: 31 Supplement passport

    static func passport31A(_ d: ShareCardData) -> AnyView {
        let n = d.doseStreakDays
        let stamps = Array(max(1, n - 5)...n)
        return scCard(NCopy.t("Supplement passport", "Əlavə pasportu"), bg: scBG(Color(hex: "1F2430"))) {
            VStack(alignment: .leading, spacing: 14) {
                Text(NCopy.t("SUPPLEMENT PASSPORT", "ƏLAVƏ PASPORTU")).font(SC.mono(12)).opacity(0.7)
                Text(NCopy.f("%@ days, no gaps.", "%@ gün, fasiləsiz.", d.n("\(n)"))).font(SC.big(44)).minimumScaleFactor(0.6)
                LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 3), spacing: 12) {
                    ForEach(stamps, id: \.self) { day in
                        VStack(spacing: 0) {
                            Text(NCopy.t("DAY", "GÜN")).font(SC.mono(9))
                            Text(d.n("\(day)")).font(SC.big(26))
                        }
                        .foregroundColor([SC.coral, SC.z12, SC.lime][day % 3])
                        .frame(width: 84, height: 84)
                        .overlay(Circle().stroke([SC.coral, SC.z12, SC.lime][day % 3], style: StrokeStyle(lineWidth: 2.5, dash: [5, 3])))
                        .rotationEffect(.degrees(Double((day * 37) % 30) - 15))
                    }
                }
                .padding(16).background(SC.paper.opacity(0.95)).clipShape(RoundedRectangle(cornerRadius: 16))
                Spacer()
            }
            .foregroundColor(.white)
        }
    }

    static func passport31B(_ d: ShareCardData) -> AnyView {
        scCard(NCopy.t("Supplement passport", "Əlavə pasportu"), bg: scBG(Color(hex: "6B1E2B"))) {
            VStack(spacing: 18) {
                Spacer()
                Text(NCopy.t("REPUBLIC OF PROGRESS", "İRƏLİLƏYİŞ RESPUBLİKASI")).font(SC.mono(12)).tracking(2).foregroundColor(Color(hex: "E8C77A"))
                Image(systemName: "pills.circle").font(.system(size: 70, weight: .light)).foregroundColor(Color(hex: "E8C77A"))
                Text(NCopy.t("Supplement Passport", "Əlavə Pasportu")).font(SC.serif(36)).foregroundColor(Color(hex: "E8C77A"))
                    .multilineTextAlignment(.center)
                Text(NCopy.f("Holder: %@ · Streak: %@ days", "Sahib: %@ · Seriya: %@ gün", d.name.isEmpty ? NCopy.t("Me", "Mən") : d.name, d.n("\(d.doseStreakDays)")))
                    .font(SC.mono(12)).foregroundColor(Color(hex: "E8C77A")).multilineTextAlignment(.center)
                Spacer()
            }
            .overlay(RoundedRectangle(cornerRadius: 18).stroke(Color(hex: "E8C77A").opacity(0.6), lineWidth: 1.5).padding(-6))
        }
    }

    static func weekMuscle7(_ d: ShareCardData) -> AnyView {
        let top = d.weekMuscleSets.first
        return scCard(NCopy.t("This week's muscle", "Bu həftənin əzələsi"), bg: scBG(SC.ink)) {
            VStack(spacing: 12) {
                SCBodyFigure(sets: d.weekMuscleSets, hot: SC.lime)
                    .frame(maxWidth: .infinity).frame(height: 300)
                if let top {
                    HStack(alignment: .firstTextBaseline) {
                        Text(verbatim: NCopy.f("This week %@", "Bu həftə %@", Tr.t(top.muscle).lowercased()))
                            .font(SC.big(26)).lineLimit(1).minimumScaleFactor(0.7)
                        Spacer()
                        Text(verbatim: d.n(NCopy.f("%lld sets", "%lld set", top.sets))).font(SC.big(26)).foregroundColor(SC.lime)
                    }
                }
                Spacer(minLength: 0)
                Text(verbatim: NCopy.t("Paya · get it on the App Store", "Paya · App Store-da yüklə"))
                    .font(SC.mono(12)).foregroundColor(.white.opacity(0.7))
            }
            .foregroundColor(.white)
        }
    }
}


/// Western zodiac by birth date (backlog S12). Lines are light-hearted, never advice.
enum StarSign {
    static let glyph = ["♈︎", "♉︎", "♊︎", "♋︎", "♌︎", "♍︎", "♎︎", "♏︎", "♐︎", "♑︎", "♒︎", "♓︎"]
    static func index(for date: Date) -> Int {
        let c = Calendar.current.dateComponents([.month, .day], from: date)
        let md = (c.month ?? 1) * 100 + (c.day ?? 1)
        switch md {
        case 321..<420: return 0
        case 420..<521: return 1
        case 521..<621: return 2
        case 621..<723: return 3
        case 723..<823: return 4
        case 823..<923: return 5
        case 923..<1023: return 6
        case 1023..<1122: return 7
        case 1122..<1222: return 8
        case 120..<219: return 10
        case 219..<321: return 11
        default: return 9   // Dec 22 – Jan 19
        }
    }
    static func name(_ i: Int) -> String {
        let en = ["Aries", "Taurus", "Gemini", "Cancer", "Leo", "Virgo", "Libra", "Scorpio", "Sagittarius", "Capricorn", "Aquarius", "Pisces"]
        let az = ["Qoç", "Buğa", "Əkizlər", "Xərçəng", "Şir", "Qız", "Tərəzi", "Əqrəb", "Oxatan", "Oğlaq", "Dolça", "Balıqlar"]
        return NCopy.t(en[i], az[i])
    }
    static func gymLine(_ i: Int) -> String {
        let en = ["Starts every set like it's a race.", "Never skips leg day. Never rushes it either.", "Two programs at once. Both half done.",
                  "Trains best with a friend nearby.", "Mirror selfie between every set.", "Logs every rep. Even the warm-ups.",
                  "Balanced split, balanced plates.", "Quiet in the gym. Loud on the scale.", "Always one more set.",
                  "Same time, same rack, every week.", "Invented a new exercise again.", "Came for cardio, stayed for the sauna."]
        let az = ["Hər seti yarış kimi başlayır.", "Ayaq gününü heç atlamır. Tələsmir də.", "Eyni anda iki proqram. İkisi də yarımçıq.",
                  "Dost yanında olanda daha yaxşı məşq edir.", "Hər setdən sonra güzgü selfisi.", "Hər təkrarı yazır. Isınmanı da.",
                  "Balanslı proqram, balanslı disklər.", "Zalda sakit, tərəzidə səs-küylü.", "Həmişə bir set də.",
                  "Eyni saat, eyni yer, hər həftə.", "Yenə yeni hərəkət uydurdu.", "Kardio üçün gəldi, saunada qaldı."]
        return NCopy.t(en[i], az[i])
    }

}
