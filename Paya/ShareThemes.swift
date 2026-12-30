import SwiftUI
import SwiftData

// MARK: - Themed share posters (20 designs)
//
// Every finished workout can be shared as a different concept: receipt, boarding pass, trading
// card, front page, scoreboard, vinyl, weather report, stock ticker, tarot... A rotation picks
// a trigger-matched design (early morning, late night, leg day, big volume, new week...) and
// never repeats one within the last 6 shares. Tone is selectable (Deadpan / Hype / Gentle) and
// never assumed from sex or age. Palette follows the profile. No images, logos or people: only
// layout, type and emoji, so nothing needs licensing.

enum ShareTone: String, CaseIterable, Identifiable {
    case deadpan, hype, gentle
    var id: String { rawValue }
    var title: String { Tr.t(rawValue.capitalized) }
}

enum ShareTheme: String, CaseIterable, Identifiable {
    case titan, neon, wrapped, bold
    case receipt, boarding, tradingCard, newspaper, wonders, levelUp, scoreboard, vinyl
    case weather, ticker, label, passport, tarot, license, comic, polaroid
    var id: String { rawValue }
    var title: String {
        switch self {
        case .titan: return Tr.t("Titan")
        case .neon: return Tr.t("Neon")
        case .wrapped: return Tr.t("Wrapped")
        case .bold: return Tr.t("Bold")
        case .receipt: return Tr.t("Receipt")
        case .boarding: return Tr.t("Boarding")
        case .tradingCard: return Tr.t("Card")
        case .newspaper: return Tr.t("News")
        case .wonders: return Tr.t("Wonders")
        case .levelUp: return Tr.t("Level Up")
        case .scoreboard: return Tr.t("Scoreboard")
        case .vinyl: return Tr.t("Vinyl")
        case .weather: return Tr.t("Weather")
        case .ticker: return Tr.t("Ticker")
        case .label: return Tr.t("Facts")
        case .passport: return Tr.t("Passport")
        case .tarot: return Tr.t("Tarot")
        case .license: return Tr.t("License")
        case .comic: return Tr.t("Comic")
        case .polaroid: return Tr.t("Polaroid")
        }
    }
}

/// Upper-cases text with the in-app language rules (Azerbaijani/Turkish dotted İ).
private func payaUpper(_ s: String) -> String {
    let lang = UserDefaults.standard.string(forKey: "paya_language") ?? "system"
    if lang == "az" || lang == "tr" { return s.uppercased(with: Locale(identifier: lang)) }
    return s.uppercased()
}

struct SharePalette {
    let bgTop: Color, bgBottom: Color, accent: Color, accent2: Color

    static func forSex(_ sexRaw: String) -> SharePalette {
        switch sexRaw.lowercased() {
        case "female":
            return SharePalette(bgTop: Color(hex: "14081A"), bgBottom: Color(hex: "3A1240"),
                                accent: Color(hex: "FF6FA5"), accent2: Color(hex: "C9A7FF"))
        case "male":
            return SharePalette(bgTop: Color(hex: "0B0D12"), bgBottom: Color(hex: "2A0C10"),
                                accent: Color(hex: "FF4D4F"), accent2: Color(hex: "F5C542"))
        default:
            return SharePalette(bgTop: Color(hex: "06141A"), bgBottom: Color(hex: "0B2E3A"),
                                accent: Color(hex: "2DD4BF"), accent2: Color(hex: "7C9CFF"))
        }
    }
}

struct ShareContent {
    var title: String
    var dateText: String
    var weekday: String
    var hour: Int
    var volumeKgRaw: Double
    var volumeText: String
    var volumeUnit: String
    var headline: String?
    var emoji: String?
    var ratio: Double
    var durationText: String
    var durationMin: Int
    var sets: Int
    var exercises: Int
    var lines: [(name: String, detail: String)]
    var palette: SharePalette
    var tone: ShareTone
    var sessionCount: Int
    var lifetimeText: String
    var weekDays: [Bool]          // Mon...Sun trained this week
    var prevVolumeText: String?
    var history: [Double]         // last sessions' volume, oldest first
    var initials: String
    var prCount: Int = 0           // exercises where this session beat every earlier best weight
    var streakWeeks: Int = 0       // consecutive weeks with at least one gym session

    var timeText: String { String(format: "%02d:%02d", hour, 0) }
    var tagline: String {
        let t = title.lowercased()
        if t.contains("leg") || t.contains("glute") || t.contains("lower") || t.contains("quad") { return "Leg day. Done." }
        if t.contains("push") || t.contains("chest") || t.contains("shoulder") { return "Push day. Done." }
        if t.contains("pull") || t.contains("back") { return "Pull day. Done." }
        if t.contains("arm") || t.contains("bicep") || t.contains("tricep") { return "Arms day. Done." }
        if t.contains("full") { return "Whole body. Whole effort." }
        return "Showed up. Did the work."
    }
    var isLegs: Bool { tagline.hasPrefix("Leg") }

    /// Witty hook in the chosen tone.
    func hook(_ theme: ShareTheme) -> String {
        let v = "\(volumeText) \(volumeUnit)"
        func pick(_ d: String, _ h: String, _ g: String) -> String {
            switch tone {
            case .deadpan: return Tr.t(d)
            case .hype: return Tr.t(h)
            case .gentle: return Tr.t(g)
            }
        }
        switch theme {
        case .receipt: return pick("No refunds on leg day.", "PAID IN FULL. IN SWEAT.", "Thank you for showing up.")
        case .boarding: return pick("Delayed only by the first rep.", "Cleared for takeoff. Zero turbulence.", "A good trip. Rest well.")
        case .tradingCard: return pick("Pack odds: not great. Pulled it anyway.", "PULLED A HOLO. LET'S GO.", "A new one for your collection.")
        case .newspaper: return pick("LOCAL USER MOVES HEAVY THING; SOURCES CONFIRM IT WAS HEAVY.", Tr.f("RECORD CROWD WITNESSES %@ MOVED.", v.uppercased()), "Local person keeps their promise to themselves.")
        case .wonders: return headline ?? pick("It was heavy.", "Absolute unit.", "Quietly impressive.")
        case .levelUp: return pick("New ability: climbing stairs without sighing.", "LEVEL UP! +10 to everything.", "Progress saved.")
        case .scoreboard: return pick("The home crowd stays seated.", "THE CROWD GOES WILD!", "Past you would be proud.")
        case .vinyl: return pick("Side A: effort. Side B: regret.", "Number one on the iron charts.", "A steady rhythm today.")
        case .weather: return pick("Soreness front arriving by Thursday.", "Storm of gains incoming.", "Mild soreness, clear skies ahead.")
        case .ticker: return pick("Strength is up. Not financial advice.", "TO THE MOON.", "Slow and steady growth.")
        case .label: return pick("Contains 100% of today's excuses removed.", "100% DAILY AMBITION.", "Made with care, no added pressure.")
        case .passport: return pick("Visa for cardio pending.", "Another stamp. Another country conquered.", "One more day on the journey.")
        case .tarot: return pick("Nobody else was lifting.", "Destiny favors the strong.", "The cards say: rest is part of it.")
        case .license: return pick("Restrictions: must stretch.", "LICENSED TO LIFT.", "Certified consistent.")
        case .comic: return pick("The bar apologises.", "POW! KAPOW!", "And they kept going.")
        case .polaroid: return pick("Even your couch is concerned.", "Beat this?", "Look at that streak of showing up.")
        case .titan: return headline ?? Tr.t(tagline)
        case .neon: return Tr.t(tagline)
        case .wrapped: return pick("Moved things. Put them down.", "You moved mountains.", "Every rep counted.")
        case .bold: return Tr.t(tagline)
        }
    }
}

struct ThemedShareCard: View {
    let theme: ShareTheme
    let c: ShareContent

    var body: some View {
        ZStack {
            background
            content.padding(26)
        }
        .frame(width: 360, height: 640)
        .clipped()
    }

    private var p: SharePalette { c.palette }

    // MARK: Backgrounds

    @ViewBuilder private var background: some View {
        switch theme {
        case .titan: LinearGradient(colors: [p.bgTop, p.bgBottom], startPoint: .top, endPoint: .bottom)
        case .neon:
            ZStack {
                LinearGradient(colors: [Color(hex: "12002B"), Color(hex: "2B0A4A"), Color(hex: "04141F")], startPoint: .topLeading, endPoint: .bottomTrailing)
                Circle().fill(p.accent.opacity(0.35)).frame(width: 320).blur(radius: 70).offset(x: -90, y: -170)
                Circle().fill(p.accent2.opacity(0.35)).frame(width: 300).blur(radius: 70).offset(x: 110, y: 200)
            }
        case .wrapped: LinearGradient(colors: [p.accent, p.accent2], startPoint: .topLeading, endPoint: .bottomTrailing)
        case .bold: p.accent
        case .receipt: Color(hex: "E9E4D8")
        case .boarding: LinearGradient(colors: [p.accent2, p.accent], startPoint: .top, endPoint: .bottom)
        case .tradingCard: LinearGradient(colors: [Color(hex: "1B1B2F"), Color(hex: "0B0B14")], startPoint: .top, endPoint: .bottom)
        case .newspaper: Color(hex: "EFE8D6")
        case .wonders: LinearGradient(colors: [Color(hex: "F4F1EA"), Color(hex: "E4DECF")], startPoint: .top, endPoint: .bottom)
        case .levelUp: Color(hex: "0A0F1F")
        case .scoreboard: Color(hex: "0C0C0C")
        case .vinyl: LinearGradient(colors: [p.accent, Color(hex: "151515")], startPoint: .topLeading, endPoint: .bottomTrailing)
        case .weather: LinearGradient(colors: [Color(hex: "2B5FA8"), Color(hex: "0E2347")], startPoint: .top, endPoint: .bottom)
        case .ticker: Color(hex: "07130E")
        case .label: Color.white
        case .passport: Color(hex: "D9C8A5")
        case .tarot: LinearGradient(colors: [Color(hex: "1A0B33"), Color(hex: "3A1A66")], startPoint: .top, endPoint: .bottom)
        case .license: LinearGradient(colors: [Color(hex: "DDE7F0"), Color(hex: "B9CBDD")], startPoint: .topLeading, endPoint: .bottomTrailing)
        case .comic: Color(hex: "FFE45C")
        case .polaroid: Color(hex: "7A5A3A")
        }
    }

    @ViewBuilder private var content: some View {
        switch theme {
        case .titan: titan
        case .neon: neon
        case .wrapped: wrapped
        case .bold: bold
        case .receipt: receipt
        case .boarding: boarding
        case .tradingCard: tradingCard
        case .newspaper: newspaper
        case .wonders: wonders
        case .levelUp: levelUp
        case .scoreboard: scoreboard
        case .vinyl: vinyl
        case .weather: weather
        case .ticker: ticker
        case .label: label
        case .passport: passport
        case .tarot: tarot
        case .license: license
        case .comic: comic
        case .polaroid: polaroid
        }
    }

    // MARK: Helpers

    private func brand(_ color: Color) -> some View {
        HStack {
            Text("PAYA").font(.system(size: 14, weight: .black, design: .rounded)).tracking(3).foregroundColor(color)
            Spacer()
            Text(c.dateText).font(.system(size: 13, weight: .medium)).foregroundColor(color.opacity(0.7))
        }
    }
    private func mono(_ s: String, _ size: CGFloat = 13, bold: Bool = false, _ color: Color = Color(hex: "1A1A1A")) -> some View {
        Text(Tr.t(s)).font(.system(size: max(13, size), weight: bold ? .bold : .regular, design: .monospaced)).foregroundColor(color)
    }
    private func stat(_ v: String, _ l: String, _ ink: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(v).font(.system(size: 24, weight: .heavy, design: .rounded)).foregroundColor(ink).lineLimit(1).minimumScaleFactor(0.5)
            Text(Tr.t(l)).font(.system(size: 13, weight: .bold)).tracking(1).foregroundColor(ink.opacity(0.65)).lineLimit(1).minimumScaleFactor(0.5)
        }
    }

    // MARK: 1-4 bold looks

    private var titan: some View {
        VStack(alignment: .leading, spacing: 14) {
            brand(.white)
            Spacer()
            if let e = c.emoji { Text(e).font(.system(size: 92)) }
            Text(c.hook(.titan)).font(.system(size: 30, weight: .heavy, design: .rounded)).foregroundColor(.white).lineLimit(3).minimumScaleFactor(0.6)
            Text("\(c.volumeText) \(c.volumeUnit)").font(.system(size: 16, weight: .semibold)).foregroundColor(p.accent2)
            Rectangle().fill(p.accent).frame(width: 64, height: 4)
            Text(c.title).font(.system(size: 17, weight: .bold)).foregroundColor(.white)
            Text(Tr.f("%@ · %lld sets · %lld exercises", c.durationText, c.sets, c.exercises)).font(.system(size: 13, weight: .medium)).foregroundColor(.white.opacity(0.65))
        }
    }

    private var neon: some View {
        VStack(alignment: .leading, spacing: 10) {
            brand(.white)
            Spacer()
            Text(payaUpper(Tr.t(c.tagline))).font(.system(size: 15, weight: .heavy, design: .rounded)).tracking(2).foregroundColor(p.accent2)
            Text(c.durationText).font(.system(size: 84, weight: .black, design: .rounded)).foregroundColor(.white)
                .minimumScaleFactor(0.5).lineLimit(1).shadow(color: p.accent, radius: 18)
            Text(c.title).font(.system(size: 22, weight: .bold, design: .rounded)).foregroundColor(.white)
            HStack(spacing: 18) {
                stat("\(c.sets)", "SETS", .white); stat(c.volumeText, c.volumeUnit.uppercased(), .white); stat("\(c.exercises)", "MOVES", .white)
            }.padding(.top, 8)
            Spacer().frame(height: 24)
        }
    }

    private var wrapped: some View {
        VStack(alignment: .leading, spacing: 14) {
            brand(.white)
            Spacer()
            Text(Tr.t("Today you moved")).font(.system(size: 20, weight: .semibold, design: .rounded)).foregroundColor(.white.opacity(0.9))
            Text(c.volumeText).font(.system(size: 96, weight: .black, design: .rounded)).foregroundColor(.white).minimumScaleFactor(0.4).lineLimit(1)
            Text(c.volumeUnit).font(.system(size: 18, weight: .bold, design: .rounded)).foregroundColor(.white.opacity(0.9))
            if let h = c.headline {
                Text("\(c.emoji ?? "") \(h)").font(.system(size: 17, weight: .bold, design: .rounded)).foregroundColor(.black.opacity(0.75))
                    .padding(.horizontal, 14).padding(.vertical, 10).background(Color.white.opacity(0.85)).clipShape(Capsule())
            }
            Spacer()
            Text(Tr.f("%@ · %@ · %lld sets", c.title, c.durationText, c.sets)).font(.system(size: 13, weight: .semibold)).foregroundColor(.white.opacity(0.9))
        }
    }

    private var bold: some View {
        VStack(alignment: .leading, spacing: 8) {
            brand(.black)
            Spacer()
            Text(payaUpper(Tr.t(c.tagline))).font(.system(size: 52, weight: .black, design: .rounded)).foregroundColor(.black).lineLimit(4).minimumScaleFactor(0.5)
            Text(c.title).font(.system(size: 18, weight: .bold)).foregroundColor(.black.opacity(0.8))
            Spacer()
            HStack { stat(c.durationText, "TIME", .black); Spacer(); stat("\(c.sets)", "SETS", .black); Spacer(); stat(c.volumeText, c.volumeUnit.uppercased(), .black) }
        }
    }

    // MARK: 5 receipt

    private var receipt: some View {
        VStack(alignment: .leading, spacing: 6) {
            mono("PAYA GYM CO.", 18, bold: true).frame(maxWidth: .infinity)
            mono(c.dateText + " " + c.timeText).frame(maxWidth: .infinity)
            mono("- - - - - - - - - - - - - - - - -")
            mono(c.title.uppercased(), 13, bold: true)
            ForEach(Array(c.lines.prefix(9).enumerated()), id: \.offset) { _, l in
                HStack(alignment: .firstTextBaseline) {
                    Text(l.name.uppercased()).lineLimit(1).minimumScaleFactor(0.6)
                    Spacer(minLength: 6)
                    Text(l.detail).lineLimit(1)
                }.font(.system(size: 13, design: .monospaced)).foregroundColor(Color(hex: "1A1A1A"))
            }
            if c.lines.count > 9 { mono(Tr.f("+ %lld MORE ITEMS", c.lines.count - 9)) }
            mono("- - - - - - - - - - - - - - - - -")
            HStack { mono(Tr.f("TOTAL %@", c.volumeUnit.uppercased()), 13, bold: true); Spacer(); mono(c.volumeText, 20, bold: true) }
            mono(Tr.f("TIME %@ · %lld SETS", c.durationText, c.sets))
            Spacer()
            mono(payaUpper(c.hook(.receipt)), 11, bold: true).multilineTextAlignment(.center).frame(maxWidth: .infinity)
            mono("THANK YOU, COME AGAIN", 10).frame(maxWidth: .infinity)
        }
    }

    // MARK: 6 boarding pass

    private var boarding: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 30)
            VStack(alignment: .leading, spacing: 14) {
                HStack { Text(Tr.t("BOARDING PASS")).font(.system(size: 13, weight: .black)).tracking(2); Spacer(); Text(Tr.t("PAYA AIR")).font(.system(size: 13, weight: .black)).tracking(2) }
                HStack(alignment: .bottom) {
                    VStack(alignment: .leading) { Text(Tr.t("REST")).font(.system(size: 13, weight: .bold)).opacity(0.6); Text("RST").font(.system(size: 40, weight: .black, design: .rounded)) }
                    Spacer(); Text("✈︎").font(.system(size: 28))
                    Spacer()
                    VStack(alignment: .trailing) { Text(Tr.t("PUMP")).font(.system(size: 13, weight: .bold)).opacity(0.6); Text("PMP").font(.system(size: 40, weight: .black, design: .rounded)) }
                }
                HStack { stat(c.timeText, "GATE", .black); Spacer(); stat(c.durationText, "FLIGHT", .black); Spacer(); stat("\(c.sets)", "SEAT", .black) }
                HStack { stat(c.title, "CLASS", .black); Spacer(); stat(c.weekday.uppercased(), "DAY", .black) }
                HStack(spacing: 2) { ForEach(0..<36, id: \.self) { i in Rectangle().fill(Color.black).frame(width: i % 3 == 0 ? 3 : 1.5, height: 36) } }
                Text(c.hook(.boarding)).font(.system(size: 13, weight: .semibold, design: .rounded))
            }
            .foregroundColor(.black).padding(20).background(Color.white).clipShape(RoundedRectangle(cornerRadius: 18))
            Spacer()
            Text(Tr.f("%@ %@ carried", c.volumeText, c.volumeUnit)).font(.system(size: 14, weight: .bold)).foregroundColor(.white)
            Spacer().frame(height: 10)
        }
    }

    // MARK: 7 trading card

    private var rarity: (name: String, color: Color) {
        switch c.volumeKgRaw {
        case ..<3000: return ("COMMON", Color(hex: "9AA0A6"))
        case ..<6000: return ("UNCOMMON", Color(hex: "3DDC84"))
        case ..<10000: return ("RARE", Color(hex: "4DA3FF"))
        case ..<15000: return ("EPIC", Color(hex: "B26BFF"))
        default: return ("LEGENDARY", Color(hex: "FFB020"))
        }
    }
    private var tradingCard: some View {
        VStack(spacing: 10) {
            Spacer(minLength: 6)
            VStack(spacing: 10) {
                HStack { Text(c.title).font(.system(size: 17, weight: .black, design: .rounded)); Spacer(); Text(Tr.f("HP %lld", c.sets * 10)).font(.system(size: 15, weight: .bold)) }
                Text(c.emoji ?? "🏋️").font(.system(size: 100)).frame(maxWidth: .infinity).frame(height: 190)
                    .background(LinearGradient(colors: [rarity.color.opacity(0.5), rarity.color.opacity(0.15)], startPoint: .topLeading, endPoint: .bottomTrailing))
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                HStack { Text("★ " + Tr.t(rarity.name)).font(.system(size: 13, weight: .black)).foregroundColor(rarity.color); Spacer(); Text(Tr.f("%@ · %lld moves", c.durationText, c.exercises)).font(.system(size: 13, weight: .medium)) }
                Divider().background(Color.white.opacity(0.3))
                HStack { stat(c.volumeText, c.volumeUnit.uppercased(), .white); Spacer(); stat("\(c.sets)", "SETS", .white); Spacer(); stat("\(c.sessionCount)", "SESSIONS", .white) }
                Text(c.hook(.tradingCard)).font(.system(size: 13, weight: .medium, design: .rounded)).italic().foregroundColor(.white.opacity(0.8)).frame(maxWidth: .infinity, alignment: .leading)
            }
            .foregroundColor(.white).padding(16)
            .background(RoundedRectangle(cornerRadius: 18).stroke(LinearGradient(colors: [rarity.color, .white.opacity(0.6), rarity.color], startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 5))
            Spacer(minLength: 6)
            brand(.white)
        }
    }

    // MARK: 8 newspaper

    private var newspaper: some View {
        let ink = Color(hex: "1A1A1A")
        return VStack(alignment: .leading, spacing: 8) {
            Text(Tr.t("THE DAILY REP")).font(.system(size: 30, weight: .black, design: .serif)).foregroundColor(ink).frame(maxWidth: .infinity)
            HStack { mono(c.weekday.uppercased() + " · " + c.dateText, 10); Spacer(); mono("PRICE: ONE SET", 10) }
            Rectangle().fill(ink).frame(height: 2)
            Text(c.hook(.newspaper)).font(.system(size: 26, weight: .black, design: .serif)).foregroundColor(ink).lineLimit(5).minimumScaleFactor(0.55)
            Text(Tr.f("A %@ session of %@ ended with %@ %@ moved across %lld sets, witnesses said.", c.durationText, c.title, c.volumeText, c.volumeUnit, c.sets))
                .font(.system(size: 13, design: .serif)).foregroundColor(ink.opacity(0.85))
            Rectangle().fill(ink.opacity(0.4)).frame(height: 1)
            ForEach(Array(c.lines.prefix(6).enumerated()), id: \.offset) { _, l in
                HStack { Text("• " + l.name).lineLimit(1); Spacer(); Text(l.detail) }.font(.system(size: 13, design: .serif)).foregroundColor(ink)
            }
            Spacer()
            brand(ink)
        }
    }

    // MARK: 9 wonders

    private var wonders: some View {
        let ink = Color(hex: "2A2A2A")
        let n = max(1, min(12, Int(c.ratio.rounded())))
        return VStack(alignment: .leading, spacing: 12) {
            brand(ink)
            Spacer()
            LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 4), spacing: 6) {
                ForEach(0..<n, id: \.self) { _ in Text(c.emoji ?? "🏋️").font(.system(size: 46)) }
            }
            Text(c.hook(.wonders)).font(.system(size: 26, weight: .heavy, design: .serif)).foregroundColor(ink).lineLimit(3).minimumScaleFactor(0.6)
            Rectangle().fill(ink).frame(height: 1)
            mono(Tr.f("EXHIBIT: %@ %@ · %@", c.volumeText, c.volumeUnit.uppercased(), c.title.uppercased()), 10, ink)
            Spacer().frame(height: 18)
        }
    }

    // MARK: 10 level up

    private var levelUp: some View {
        let green = Color(hex: "7CFF6B")
        let level = max(1, c.sessionCount)
        return VStack(alignment: .leading, spacing: 12) {
            mono("PLAYER 1", 12, bold: true, green)
            mono(Tr.f("LEVEL %lld", level), 40, bold: true, .white)
            HStack(spacing: 2) { ForEach(0..<20, id: \.self) { i in Rectangle().fill(i < min(20, Int(c.volumeKgRaw / 600)) ? green : Color.white.opacity(0.15)).frame(height: 14) } }
            mono("XP +\(Int(c.volumeKgRaw))", 14, green)
            Spacer()
            VStack(alignment: .leading, spacing: 4) {
                mono("★ ACHIEVEMENT UNLOCKED ★", 12, bold: true, Color(hex: "FFD84D"))
                mono(c.hook(.levelUp), 13, .white)
            }.padding(12).background(Color.white.opacity(0.08)).overlay(Rectangle().stroke(Color(hex: "FFD84D"), lineWidth: 2))
            VStack(alignment: .leading, spacing: 4) {
                mono(Tr.f("STR %@", String(repeating: "█", count: max(1, min(10, c.sets / 2)))), 12, green)
                mono(Tr.f("END %@", String(repeating: "█", count: max(1, min(10, c.durationMin / 8)))), 12, green)
                mono(Tr.f("VOL %@", String(repeating: "█", count: max(1, min(10, Int(c.volumeKgRaw / 1200))))), 12, green)
            }
            brand(.white)
        }
    }

    // MARK: 11 scoreboard

    private var scoreboard: some View {
        let amber = Color(hex: "FFB000")
        return VStack(spacing: 14) {
            mono("PAYA ARENA", 13, bold: true, amber)
            Spacer()
            HStack(spacing: 18) {
                VStack { mono("YOU", 14, bold: true, amber); mono(c.volumeText, 38, bold: true, amber).minimumScaleFactor(0.5).lineLimit(1) }
                mono("-", 30, bold: true, amber)
                VStack { mono("PAST YOU", 14, bold: true, amber.opacity(0.7)); mono(c.prevVolumeText ?? "-", 38, bold: true, amber.opacity(0.7)).minimumScaleFactor(0.5).lineLimit(1) }
            }
            mono(c.volumeUnit.uppercased() + " · " + c.title.uppercased(), 12, amber)
            Spacer()
            HStack { stat("\(c.sets)", "SETS", amber); Spacer(); stat(c.durationText, "TIME", amber); Spacer(); stat("\(c.exercises)", "MOVES", amber) }
            mono(c.hook(.scoreboard), 12, bold: true, .white).multilineTextAlignment(.center)
            Spacer().frame(height: 12)
        }
    }

    // MARK: 12 vinyl

    private var vinyl: some View {
        VStack(spacing: 14) {
            brand(.white)
            ZStack {
                Circle().fill(Color.black).frame(width: 250, height: 250)
                ForEach([100, 80, 60], id: \.self) { r in Circle().stroke(Color.white.opacity(0.08), lineWidth: 1).frame(width: CGFloat(r) * 2.2, height: CGFloat(r) * 2.2) }
                Circle().fill(p.accent2).frame(width: 90, height: 90)
                VStack(spacing: 0) { Text(c.title).font(.system(size: 13, weight: .black)).lineLimit(1); Text(c.dateText).font(.system(size: 13)) }.foregroundColor(.black).frame(width: 70)
                Circle().fill(Color.black).frame(width: 8, height: 8)
            }
            Text(c.hook(.vinyl)).font(.system(size: 16, weight: .heavy, design: .rounded)).foregroundColor(.white).multilineTextAlignment(.center)
            VStack(alignment: .leading, spacing: 3) {
                ForEach(Array(c.lines.prefix(6).enumerated()), id: \.offset) { i, l in
                    HStack { Text("\(i + 1). \(l.name)").lineLimit(1); Spacer(); Text(l.detail) }.font(.system(size: 13, design: .monospaced)).foregroundColor(.white.opacity(0.9))
                }
            }
            Spacer()
        }
    }

    // MARK: 13 weather

    private var weather: some View {
        let chance = min(95, 40 + Int(c.volumeKgRaw / 200))
        return VStack(alignment: .leading, spacing: 10) {
            brand(.white)
            Spacer()
            Text(c.isLegs ? "⛈️" : (c.volumeKgRaw > 6000 ? "🌩️" : "⛅️")).font(.system(size: 90))
            Text("\(c.sets)°").font(.system(size: 80, weight: .thin, design: .rounded)).foregroundColor(.white)
            Text(Tr.f("Heavy sets · %lld%% chance of soreness", chance)).font(.system(size: 18, weight: .semibold, design: .rounded)).foregroundColor(.white)
            Text(c.hook(.weather)).font(.system(size: 14, weight: .medium)).foregroundColor(.white.opacity(0.8))
            Spacer()
            HStack { stat(c.durationText, "DURATION", .white); Spacer(); stat(c.volumeText, c.volumeUnit.uppercased(), .white); Spacer(); stat(c.weekday.uppercased(), "TODAY", .white) }
        }
    }

    // MARK: 14 ticker

    private var ticker: some View {
        let green = Color(hex: "37E58F")
        // Workouts with no lifted weight (walks) are left out, or a 0 kg first point made the change read "0%".
        let lifted = c.history.filter { $0 > 0 }
        let h = lifted.isEmpty ? [c.volumeKgRaw] : lifted
        let up = (h.last ?? 0) >= (h.first ?? 0)
        let delta: Int = {
            guard let f = h.first, f > 0, let l = h.last else { return 0 }
            return Int(((l - f) / f * 100).rounded())
        }()
        return VStack(alignment: .leading, spacing: 12) {
            mono("PAYA-YOU", 14, bold: true, green)
            mono("\(c.volumeText) \(c.volumeUnit.uppercased())", 34, bold: true, .white)
            if h.count >= 2 {
                mono(Tr.f("%@ %lld%% last %lld sessions", up ? "▲" : "▼", abs(delta), h.count), 13, up ? green : Color(hex: "FF6B6B"))
            }
            GeometryReader { g in
                let mx = max(h.max() ?? 1, 1), mn = h.min() ?? 0
                Path { path in
                    for (i, v) in h.enumerated() {
                        let x = h.count > 1 ? g.size.width * CGFloat(i) / CGFloat(h.count - 1) : g.size.width / 2
                        let y = g.size.height * (1 - CGFloat((v - mn) / max(mx - mn, 1)))
                        if i == 0 { path.move(to: CGPoint(x: x, y: y)) } else { path.addLine(to: CGPoint(x: x, y: y)) }
                    }
                }.stroke(up ? green : Color(hex: "FF6B6B"), lineWidth: 3)
            }.frame(height: 180)
            mono(c.hook(.ticker), 12, .white.opacity(0.8))
            Spacer()
            HStack { stat("\(c.sets)", "SETS", .white); Spacer(); stat(c.durationText, "TIME", .white); Spacer(); stat(c.title, "SESSION", .white) }
        }
    }

    // MARK: 15 nutrition-label parody

    private var label: some View {
        let ink = Color.black
        return VStack(alignment: .leading, spacing: 4) {
            Text(Tr.t("Workout Facts")).font(.system(size: 38, weight: .black)).foregroundColor(ink)
            Text(Tr.f("Serving size: 1 session (%@)", c.title)).font(.system(size: 13)).foregroundColor(ink)
            Rectangle().fill(ink).frame(height: 10)
            Text(Tr.t("Amount per session")).font(.system(size: 13, weight: .bold)).foregroundColor(ink)
            Group {
                row("Total volume", "\(c.volumeText) \(c.volumeUnit)", ink)
                row("Sets", "\(c.sets)", ink)
                row("Duration", c.durationText, ink)
                row("Exercises", "\(c.exercises)", ink)
                row("Excuses", "0%", ink)
                row("Ambition", "100%", ink)
            }
            Rectangle().fill(ink).frame(height: 6)
            Text(c.hook(.label)).font(.system(size: 13)).foregroundColor(ink)
            Spacer()
            brand(ink)
        }
        .padding(14).overlay(Rectangle().stroke(ink, lineWidth: 2))
    }
    private func row(_ a: String, _ b: String, _ ink: Color) -> some View {
        VStack(spacing: 2) { HStack { Text(Tr.t(a)).font(.system(size: 14, weight: .bold)); Spacer(); Text(b).font(.system(size: 14)) }.foregroundColor(ink); Rectangle().fill(ink.opacity(0.4)).frame(height: 1) }
    }

    // MARK: 16 passport

    private var passport: some View {
        let ink = Color(hex: "3B2A14")
        let dayLetters = Tr.t("M,T,W,T,F,S,S").components(separatedBy: ",")
        let days = dayLetters.count == 7 ? dayLetters : ["M", "T", "W", "T", "F", "S", "S"]
        return VStack(alignment: .leading, spacing: 14) {
            Text(Tr.t("PASSPORT")).font(.system(size: 22, weight: .black, design: .serif)).tracking(4).foregroundColor(ink).frame(maxWidth: .infinity)
            Text(Tr.t("Visited this week")).font(.system(size: 13, weight: .semibold, design: .serif)).foregroundColor(ink)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 4), spacing: 12) {
                ForEach(0..<7, id: \.self) { i in
                    ZStack {
                        Circle().stroke(c.weekDays[i] ? Color(hex: "B3261E") : ink.opacity(0.25), lineWidth: 3).frame(width: 60, height: 60)
                        Text(c.weekDays[i] ? "✓ \(days[i])" : days[i]).font(.system(size: 14, weight: .black)).foregroundColor(c.weekDays[i] ? Color(hex: "B3261E") : ink.opacity(0.65))
                    }.rotationEffect(.degrees(Double(i * 7 % 15) - 7))
                }
            }
            Text(Tr.f("Today: %@ · %@ %@", c.title, c.volumeText, c.volumeUnit)).font(.system(size: 14, weight: .bold, design: .serif)).foregroundColor(ink)
            Text(c.hook(.passport)).font(.system(size: 13, design: .serif)).italic().foregroundColor(ink)
            Spacer()
            brand(ink)
        }
    }

    // MARK: 17 tarot

    private var tarot: some View {
        let gold = Color(hex: "E7C873")
        let card: (String, String, String) = {
            if c.hour >= 21 || c.hour < 4 { return ("IX", Tr.t("THE HERMIT"), "🕯️") }
            if c.volumeKgRaw > 10000 { return ("XVI", Tr.t("THE TOWER"), "🗼") }
            if c.hour < 8 { return ("XIX", Tr.t("THE SUN"), "☀️") }
            if c.isLegs { return ("VII", Tr.t("THE CHARIOT"), "🛞") }
            return ("XI", Tr.t("STRENGTH"), "🦁")
        }()
        return VStack(spacing: 10) {
            Text(card.0).font(.system(size: 16, weight: .bold, design: .serif)).foregroundColor(gold)
            Text(card.2).font(.system(size: 110)).frame(maxWidth: .infinity).frame(height: 210)
                .overlay(RoundedRectangle(cornerRadius: 6).stroke(gold, lineWidth: 2))
            Text(card.1).font(.system(size: 26, weight: .black, design: .serif)).tracking(3).foregroundColor(gold)
            Text(c.hook(.tarot)).font(.system(size: 14, design: .serif)).italic().foregroundColor(.white.opacity(0.85)).multilineTextAlignment(.center)
            Spacer()
            Text(Tr.f("%@ · %@ %@ · %@", c.title, c.volumeText, c.volumeUnit, c.durationText)).font(.system(size: 13, weight: .medium)).foregroundColor(gold.opacity(0.8))
            brand(gold)
        }
        .padding(8).overlay(RoundedRectangle(cornerRadius: 12).stroke(gold, lineWidth: 3).padding(2))
    }

    // MARK: 18 license

    private var license: some View {
        let ink = Color(hex: "14304D")
        return VStack(alignment: .leading, spacing: 12) {
            HStack { Text(Tr.t("LIFTING LICENSE")).font(.system(size: 18, weight: .black)).foregroundColor(ink); Spacer(); Text("PAYA").font(.system(size: 13, weight: .black)).foregroundColor(ink.opacity(0.6)) }
            Rectangle().fill(ink).frame(height: 3)
            HStack(spacing: 14) {
                ZStack { Circle().fill(ink); Text(c.initials).font(.system(size: 30, weight: .black, design: .rounded)).foregroundColor(.white) }.frame(width: 90, height: 90)
                VStack(alignment: .leading, spacing: 6) {
                    stat("\(c.sessionCount)", "SESSIONS", ink)
                    stat(c.lifetimeText, Tr.f("LIFETIME %@", c.volumeUnit.uppercased()), ink)
                }
            }
            stat(c.title, "TODAY'S RIDE", ink)
            stat("\(c.volumeText) \(c.volumeUnit) · \(c.durationText)", "SESSION", ink)
            Text(c.hook(.license)).font(.system(size: 14, weight: .semibold, design: .rounded)).foregroundColor(ink)
            Spacer()
            HStack(spacing: 2) { ForEach(0..<40, id: \.self) { i in Rectangle().fill(ink).frame(width: i % 4 == 0 ? 3 : 1.5, height: 30) } }
        }
        .padding(18).background(Color.white.opacity(0.7)).clipShape(RoundedRectangle(cornerRadius: 14))
    }

    // MARK: 19 comic

    private var comic: some View {
        let ink = Color.black
        func panel(_ big: String, _ small: String, _ fill: Color) -> some View {
            VStack(spacing: 4) {
                Text(big).font(.system(size: 34, weight: .black, design: .rounded)).foregroundColor(ink).minimumScaleFactor(0.5).lineLimit(1)
                Text(small).font(.system(size: 13, weight: .bold)).foregroundColor(ink)
            }.frame(maxWidth: .infinity).frame(height: 140).background(fill).overlay(Rectangle().stroke(ink, lineWidth: 4))
        }
        return VStack(spacing: 8) {
            brand(ink)
            panel(Tr.f("🏋️ %lld moves", c.exercises), Tr.f("Setup: %@", c.title), Color.white)
            panel(Tr.f("%lld SETS", c.sets), Tr.f("The struggle: %@", c.durationText), Color(hex: "FF9E9E"))
            panel(Tr.f("POW! %@", c.volumeText), c.hook(.comic), Color(hex: "9EE7FF"))
            Spacer()
        }
    }

    // MARK: 20 polaroid streak wall

    private var polaroid: some View {
        let names = ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"]
        return VStack(spacing: 12) {
            Text(Tr.f("%lld this week", c.weekDays.filter { $0 }.count)).font(.system(size: 22, weight: .black, design: .rounded)).foregroundColor(.white)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: HomeSpace.gridGap), count: 3), spacing: 12) {
                ForEach(0..<7, id: \.self) { i in
                    VStack(spacing: 4) {
                        Text(c.weekDays[i] ? (i % 2 == 0 ? "💪" : "🔥") : "·").font(.system(size: 34)).frame(maxWidth: .infinity).frame(height: 70)
                            .background(c.weekDays[i] ? p.accent.opacity(0.5) : Color.black.opacity(0.2))
                        Text(Tr.t(names[i])).font(.system(size: 13, weight: .bold, design: .rounded)).foregroundColor(.black)
                    }.padding(6).background(Color.white).rotationEffect(.degrees(Double(i * 5 % 9) - 4)).shadow(radius: 3)
                }
            }
            Text(c.hook(.polaroid)).font(.system(size: 18, weight: .heavy, design: .rounded)).foregroundColor(.white).multilineTextAlignment(.center)
            Text("\(c.title) · \(c.volumeText) \(c.volumeUnit)").font(.system(size: 13, weight: .medium)).foregroundColor(.white.opacity(0.85))
            Spacer()
            brand(.white)
        }
    }
}

// MARK: - Data + rotation

enum ThemedShareRenderer {

    @MainActor
    static func content(session: TrainingSession, data: SessionSummaryData, prefersLbs: Bool,
                        sexRaw: String, name: String, tone: ShareTone, context: ModelContext?) -> ShareContent {
        let factor = prefersLbs ? WeightUnit.lbPerKg : 1.0
        var headline: String? = nil, emoji: String? = nil, ratio = 1.0
        if let r = LiftEquivalentEngine.equivalent(forVolumeKg: data.volumeKg, sessionId: session.id) {
            headline = LiftEquivalentEngine.headline(for: r); emoji = r.reference.emoji; ratio = r.ratio
        }
        let lines: [(name: String, detail: String)] = session.exercises.compactMap { ex in
            let done = ex.sets.filter { $0.isCompleted }
            guard !done.isEmpty else { return nil }
            let best = (done.map(\.weightKg).max() ?? 0) * factor
            return (ex.exerciseName, best > 0 ? "\(done.count)x · \(Int(best.rounded()))\(WeightUnit.label(prefersLbs))" : Tr.f("%lld sets", done.count))
        }
        func vol(_ s: TrainingSession) -> Double {
            s.exercises.reduce(0) { t, ex in t + ex.sets.filter { $0.isCompleted }.reduce(0) { $0 + $1.volumeKg } }
        }
        var sessionCount = 1, lifetime = data.volumeKg, weekDays = Array(repeating: false, count: 7)
        var prev: String? = nil
        var history: [Double] = [data.volumeKg]
        var prCount = 0, streakWeeks = 0
        if let ctx = context {
            let pid = ActiveProfile.id
            let all = (try? ctx.fetch(FetchDescriptor<TrainingSession>(
                predicate: #Predicate<TrainingSession> { $0.profileId == pid && $0.isCompleted == true },
                sortBy: [SortDescriptor(\.date)]))) ?? []
            let gym = all.filter { GymWeek.isGym($0) }
            sessionCount = max(1, gym.count)
            lifetime = gym.reduce(0) { $0 + vol($1) }
            let start = GymWeek.start()
            let cal = GymWeek.calendar
            for s in gym where s.date >= start {
                let idx = (cal.component(.weekday, from: s.date) + 5) % 7   // Monday = 0
                if idx >= 0 && idx < 7 { weekDays[idx] = true }
            }
            let before = gym.filter { $0.date < session.date }
            if let p = before.last(where: { $0.sessionType == session.sessionType }) {
                prev = Int((vol(p) * factor).rounded()).formatted()
            }
            history = Array((before.suffix(7)).map(vol)) + [data.volumeKg]
            // PRs: heaviest completed weight this session beats everything before it (needs history)
            var bestBefore: [String: Double] = [:]
            for s in before { for ex in s.exercises {
                let w = ex.sets.filter { $0.isCompleted }.map(\.weightKg).max() ?? 0
                bestBefore[ex.exerciseName] = max(bestBefore[ex.exerciseName] ?? 0, w)
            } }
            if !before.isEmpty {
                for ex in session.exercises {
                    let w = ex.sets.filter { $0.isCompleted }.map(\.weightKg).max() ?? 0
                    if w > 0, let b = bestBefore[ex.exerciseName], w > b { prCount += 1 }
                }
            }
            // Streak: consecutive calendar weeks (back from this session) with a gym session
            let weeks = Set(gym.map { cal.dateInterval(of: .weekOfYear, for: $0.date)?.start ?? $0.date })
            var cursor = cal.dateInterval(of: .weekOfYear, for: session.date)?.start ?? session.date
            while weeks.contains(cursor) {
                streakWeeks += 1
                guard let prevWeek = cal.date(byAdding: .weekOfYear, value: -1, to: cursor) else { break }
                cursor = prevWeek
            }
        }
        let v = data.volumeKg * factor
        let title = SessionTitle.name(for: session)
        let hour = Calendar.current.component(.hour, from: session.date)
        let initials = name.split(separator: " ").prefix(2).compactMap { $0.first }.map(String.init).joined().uppercased()
        return ShareContent(
            title: title,
            dateText: session.date.formatted(.dateTime.day().month(.abbreviated).year()),
            weekday: session.date.formatted(.dateTime.weekday(.wide)),
            hour: hour, volumeKgRaw: data.volumeKg,
            volumeText: data.hasVolume ? VolumeText.number(v) : "-",
            volumeUnit: data.hasVolume ? WeightUnit.label(prefersLbs) : "",
            headline: headline, emoji: emoji, ratio: ratio,
            durationText: SessionSummaryData.clock(data.durationSec),
            durationMin: data.durationSec / 60,
            sets: data.completedSets, exercises: data.exerciseCount, lines: lines,
            palette: SharePalette.forSex(sexRaw), tone: tone, sessionCount: sessionCount,
            lifetimeText: Int((lifetime * factor).rounded()).formatted(),
            weekDays: weekDays, prevVolumeText: prev, history: history,
            initials: initials.isEmpty ? "P" : initials, prCount: prCount, streakWeeks: streakWeeks)
    }

    @MainActor
    static func image(theme: ShareTheme, content: ShareContent) -> UIImage? {
        let renderer = ImageRenderer(content: ThemedShareCard(theme: theme, c: content))
        renderer.scale = 3
        return renderer.uiImage
    }

    // MARK: Rotation

    private static let recentKey = "paya_share_recent_themes"

    /// Trigger-matched design first (never one used in the last 6 shares); otherwise random from the rest.
    static func pick(for c: ShareContent) -> ShareTheme {
        let recent = UserDefaults.standard.stringArray(forKey: recentKey) ?? []
        var preferred: [ShareTheme] = []
        if c.prCount > 0 { preferred.append(.levelUp); preferred.append(.tradingCard); preferred.append(.comic) }
        if c.streakWeeks >= 4 { preferred.append(.passport); preferred.append(.license) }
        if c.hour < 7 { preferred.append(.boarding) }
        if c.hour >= 21 { preferred.append(.tarot) }
        if c.isLegs { preferred.append(.weather) }
        if c.volumeKgRaw > 6000 { preferred.append(.wonders); preferred.append(.tradingCard) }
        if c.weekDays.filter({ $0 }).count == 1 { preferred.append(.passport) }
        if c.weekDays.filter({ $0 }).count >= 4 { preferred.append(.polaroid) }
        if c.history.count >= 4, let f = c.history.first, let l = c.history.last, l > f { preferred.append(.ticker) }
        if c.prevVolumeText != nil { preferred.append(.scoreboard) }
        let fresh = { (t: ShareTheme) in !recent.suffix(6).contains(t.rawValue) }
        let choice = preferred.filter(fresh).randomElement() ?? ShareTheme.allCases.filter(fresh).randomElement() ?? .titan
        var r = recent; r.append(choice.rawValue)
        UserDefaults.standard.set(Array(r.suffix(12)), forKey: recentKey)
        return choice
    }
}
