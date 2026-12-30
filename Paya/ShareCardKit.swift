import SwiftUI
import UIKit
import CoreText
import UniformTypeIdentifiers

// MARK: - Share cards: the shared system
//
// One data model (`ShareCardData`), one registry of cards (`ShareCardRegistry`), one renderer.
// Every card has two styles, A and B. A card only appears when Paya really has the data it
// needs (`ShareCardNeed`). Nothing is invented: if a number is missing the card is hidden.
// Cards are 360 x 640 pt (9:16), rendered at scale 3 = 1080 x 1920. Feed version 360 x 450 (4:5).

// MARK: Look

enum SC {
    static let ink = Color(hex: "0E0F12")
    static let paper = Color(hex: "F6F3EC")
    static let lime = Color(hex: "C8F25A")
    static let coral = Color(hex: "FF7A59")
    static let z12 = Color(hex: "7CC4FF")
    static let z3 = Color(hex: "C8F25A")
    static let z4 = Color(hex: "FFB84D")
    static let z5 = Color(hex: "FF5A5F")
    static let zones = [z12, z12, z3, z4, z5]

    /// Big numbers and headlines use Anton (free, bundled); small text stays rounded system.
    static func big(_ s: CGFloat) -> Font {
        s >= 40 && SCFonts.ready ? .custom("Anton-Regular", fixedSize: s * 1.08) : .system(size: s, weight: .heavy, design: .rounded)
    }
    static func mono(_ s: CGFloat) -> Font { .system(size: s, weight: .semibold, design: .monospaced) }
    static func body(_ s: CGFloat) -> Font { .system(size: s, weight: .medium) }
    static func serif(_ s: CGFloat) -> Font {
        SCFonts.ready ? .custom("DMSerifDisplay-Regular", fixedSize: s) : .system(size: s, weight: .regular, design: .serif)
    }
    static func hand(_ s: CGFloat) -> Font { .custom("Noteworthy-Bold", size: s) }
}

/// Registers the bundled card fonts once (Anton and DM Serif Display, SIL Open Font License).
enum SCFonts {
    static let ready: Bool = {
        var ok = false
        let urls = (Bundle.main.urls(forResourcesWithExtension: "ttf", subdirectory: nil) ?? [])
            + (Bundle.main.urls(forResourcesWithExtension: "ttf", subdirectory: "Fonts") ?? [])
        for u in urls where u.lastPathComponent == "Anton-Regular.ttf" || u.lastPathComponent == "DMSerifDisplay-Regular.ttf" {
            var err: Unmanaged<CFError>?
            if CTFontManagerRegisterFontsForURL(u as CFURL, .process, &err) { ok = true }
            else if UIFont(name: u.deletingPathExtension().lastPathComponent, size: 12) != nil { ok = true }
        }
        return ok
    }()
}

// MARK: What a card needs

enum ShareCardNeed: String {
    case workout, hr, week, sleep, steps, food, drinks, lateFood, readiness, lifetime, stats
    case duel, doseStreak, flights, starSign    // audit Dec 24: Gym Duo friend cards (6, 17, 29) and the supplement passport (31)
}

// MARK: Data (plain values only, so ImageRenderer can draw it)

struct ShareCardData {
    var hideNumbers = false
    var name = ""
    var title = ""
    var dateText = ""
    var weekday = ""
    var dayNumber = 1
    var monthName = ""
    var weekNumber = 1
    var year = 2026
    var hour = 12

    // workout
    var hasWorkout = false
    var durationSec = 0
    var volumeKg = 0.0
    var sets = 0
    var reps = 0
    var exerciseLines: [Line] = []
    struct Line: Identifiable { let id = UUID(); var name: String; var sets: Int; var reps: Int; var kg: Double; var total: Double }
    var prs: [PR] = []
    struct PR: Identifiable { let id = UUID(); var name: String; var newKg: Double; var oldKg: Double; var e1rm: Double; var trend: [Double] }
    var avgHR: Int?
    var peakHR: Int?
    var hrSeries: [Double] = []            // bpm over the session, evenly spaced
    var zoneMinutes: [Double] = []         // 5 values, Z1...Z5
    var restRatio: Double?                 // avg rest seconds per set when known
    var muscleSets: [(muscle: String, sets: Int)] = []
    /// Gym Guide 6B: sets per muscle across this week's gym workouts.
    var weekMuscleSets: [(muscle: String, sets: Int)] = []

    // week / lifetime
    var weekDays: [Bool] = Array(repeating: false, count: 7)   // Mon...Sun
    var monthTrained: Set<Int> = []        // day numbers of the month with a gym session
    var daysInMonth = 30
    var weekSessions = 0
    var streakWeeks = 0
    var longestRunDays = 0
    var lifetimeSessions = 0
    var lifetimeVolumeKg = 0.0
    var yearSessions = 0
    var yearVolumeKg = 0.0
    var yearTopLift: (name: String, kg: Double)?
    var weekVolumeKg = 0.0
    var e1rmHistory: (lift: String, values: [Double])?   // best estimated max per session, oldest first

    // sleep (last night + week)
    var sleepHours: Double?
    var sleepTargetHours = 8.0
    var deepHours: Double?
    var remHours: Double?
    var awakenings: Int?
    var wasoMin: Double?
    var restingHR: Double?
    var restingHRChange: Double?           // today vs 7-day average, bpm
    var weekSleep: [Double?] = []          // last 7 nights, oldest first
    var bedTime: String?
    var wakeTime: String?

    // activity
    var stepsToday: Int?
    var weekSteps: Int?
    var weekStepDays: [Int?] = []
    var readiness: Int?

    // food + drinks
    var proteinG: Double?
    var proteinTargetG: Double?
    var calories: Double?
    var carbsG: Double?
    var fatG: Double?
    var foodsToday: [(name: String, kcal: Double, protein: Double)] = []
    var topFoodsMonth: [(name: String, count: Int, previousRank: Int?)] = []
    var lateSnacks: [String] = []          // foods logged after midnight / late, this week
    var teaGlassesMonth = 0
    var teaPeakDay = 0
    var teaGlassesToday = 0
    var lateCaffeine = false               // coffee/tea/energy after 15:00 today
    var waterMl: Int?
    var waterTargetMl: Int?
    var weekProteinHitDays = 0
    var weekWaterHitDays = 0
    var weekFoodDays = 0

    // Gym Duo friend (cached crew data; only what the friend chose to share) + doses
    var friendName: String?
    var duelMyDays = 0
    var duelFriendDays = 0
    var duelMyVol: Double?
    var duelFriendVol: Double?
    var duelMySets: Int?
    var duelFriendSets: Int?
    var todayMyVol: Double?
    var todayFriendVol: Double?
    var doseStreakDays = 0
    var weekFlights = 0      // floors climbed, last 7 days (Apple Health)
    var starSign: Int?       // 0 = Aries … 11 = Pisces; only when the birth date is filled in (S12)

    // helpers
    func n(_ s: String) -> String { hideNumbers ? "–" : s }
    func v(_ x: Double, _ digits: Int = 0) -> String { n(String(format: "%.\(digits)f", x)) }
    var clock: String { n(ShareCardData.clock(durationSec)) }
    static func clock(_ sec: Int) -> String {
        let h = sec / 3600, m = (sec % 3600) / 60, s = sec % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, s) : String(format: "%d:%02d", m, s)
    }
    func tonnes(_ kg: Double) -> String { n(String(format: kg >= 10000 ? "%.0f" : "%.1f", kg / 1000)) }
    func has(_ need: ShareCardNeed) -> Bool {
        switch need {
        case .workout: return hasWorkout && volumeKg > 0
        case .hr: return hrSeries.count >= 8
        case .week: return weekSessions > 0 || weekDays.contains(true)
        case .sleep: return sleepHours != nil
        case .steps: return (stepsToday ?? 0) > 0 || (weekSteps ?? 0) > 0
        case .food: return !foodsToday.isEmpty
        case .drinks: return teaGlassesMonth > 0
        case .lateFood: return !lateSnacks.isEmpty
        case .readiness: return readiness != nil
        case .lifetime: return lifetimeSessions > 0
        case .stats: return weekSessions > 0 && (weekSleep.compactMap { $0 }.count >= 3)
        case .duel: return friendName != nil && duelMyDays + duelFriendDays > 0
        case .doseStreak: return doseStreakDays >= 3
        case .flights: return weekFlights >= 5
        case .starSign: return starSign != nil
        }
    }
}

// MARK: Registry

struct ShareCardSpec: Identifiable {
    let id: String            // "2" ... "42"
    let name: String          // footer name
    let wave: Int
    let needs: [ShareCardNeed]
    var usesPhoto = false
    var prOnly = false
    var milestoneOnly = false
    var extra: ((ShareCardData) -> Bool)? = nil
    let build: (_ style: ShareCardStyle, _ d: ShareCardData, _ photo: UIImage?) -> AnyView

    func available(_ d: ShareCardData) -> Bool {
        if prOnly && d.prs.isEmpty { return false }
        if milestoneOnly && ShareCardsWave1.milestone(d) == nil { return false }
        if let extra, !extra(d) { return false }
        return needs.allSatisfy { d.has($0) }
    }
}

enum ShareCardStyle: String, CaseIterable, Identifiable {
    case a = "A", b = "B"
    var id: String { rawValue }
}

enum ShareCardRegistry {
    /// Wave order follows the brief. Each wave file adds its own cards.
    static var all: [ShareCardSpec] {
        (ShareCardsWave1.cards + ShareCardsWave2.cards + ShareCardsWave3.cards
         + ShareCardsWave3b.cards + ShareCardsWave4.cards + ShareCardsWave5.cards + ShareCardsWave6.cards
         + ShareCardsWave7.cards)
            .sorted { ($0.wave, Int($0.id) ?? 0) < ($1.wave, Int($1.id) ?? 0) }
    }
    static func available(for d: ShareCardData) -> [ShareCardSpec] { all.filter { $0.available(d) } }
}

// MARK: Canvas + footer + texture

struct SCCanvas<Content: View>: View {
    var feed = false
    var dark = true
    var background: AnyView = AnyView(Color.clear)
    var cardName: String
    var grain = true
    @ViewBuilder var content: () -> Content

    var body: some View {
        ZStack {
            background
            // Soft light from the top and a gentle edge falloff give the flat colour some depth.
            LinearGradient(colors: [.white.opacity(dark ? 0.10 : 0.35), .clear], startPoint: .top, endPoint: .center)
                .allowsHitTesting(false)
            RadialGradient(colors: [.clear, .black.opacity(dark ? 0.28 : 0.08)], center: .center, startRadius: 180, endRadius: 480)
                .allowsHitTesting(false)
            if grain { SCGrain().opacity(0.07).blendMode(dark ? .screen : .multiply) }
            VStack(spacing: 0) {
                content().frame(maxWidth: .infinity, maxHeight: .infinity)
                SCFooter(name: cardName, dark: dark).padding(.top, 8)
            }
            // Instagram covers the top bar and the reply box: keep key content clear of them.
            .padding(.top, feed ? 20 : 44).padding(.horizontal, 24).padding(.bottom, feed ? 20 : 60)
        }
        .frame(width: 360, height: feed ? 450 : 640)
        .clipped()
    }
}

struct SCFooter: View {
    let name: String
    let dark: Bool
    var body: some View {
        HStack {
            HStack(spacing: 3) {
                Text("paya").font(.system(size: 15, weight: .heavy, design: .rounded))
                Circle().fill(SC.coral).frame(width: 5, height: 5).offset(y: 3)
            }
            Spacer()
            Text(name.uppercased()).font(SC.mono(11)).opacity(0.7).lineLimit(1).minimumScaleFactor(0.7)
        }
        .foregroundColor(dark ? .white : SC.ink)
    }
}

/// Light film grain: fixed dots, same every render (no randomness at draw time).
struct SCGrain: View {
    var body: some View {
        Canvas { ctx, size in
            var seed: UInt64 = 88172645463325252
            func next() -> Double {
                seed ^= seed << 13; seed ^= seed >> 7; seed ^= seed << 17
                return Double(seed % 10_000) / 10_000
            }
            for _ in 0..<700 {
                let x = next() * size.width, y = next() * size.height
                ctx.fill(Path(ellipseIn: CGRect(x: x, y: y, width: 1.2, height: 1.2)), with: .color(.white.opacity(0.7)))
            }
        }
        .allowsHitTesting(false)
    }
}

/// The user's own photo, scaled to fill. With no photo: a tinted box that says so.
struct SCPhoto: View {
    let image: UIImage?
    var tint: Color = .gray
    var scrim = true
    var body: some View {
        ZStack {
            if let image {
                Image(uiImage: image).resizable().scaledToFill()
                if scrim { LinearGradient(colors: [.black.opacity(0.0), .black.opacity(0.55)], startPoint: .center, endPoint: .bottom) }
            } else {
                tint.opacity(0.25)
                Text(Tr.t("Add your photo")).font(SC.mono(11)).foregroundColor(.white.opacity(0.7))
            }
        }
        .clipped()
    }
}

// MARK: Hero picture (colour emoji on a glowing disc: crisp at 1080 x 1920, no flat icon)

struct SCHero: View {
    let emoji: String
    var size: CGFloat = 110
    var glow: Color = SC.lime
    var body: some View {
        ZStack {
            Circle().fill(RadialGradient(colors: [glow.opacity(0.55), glow.opacity(0)], center: .center, startRadius: 0, endRadius: size * 1.05))
                .frame(width: size * 2.1, height: size * 2.1)
            Circle().stroke(glow.opacity(0.35), lineWidth: 1.5).frame(width: size * 1.45, height: size * 1.45)
            Circle().stroke(glow.opacity(0.18), lineWidth: 1).frame(width: size * 1.8, height: size * 1.8)
            Text(emoji).font(.system(size: size)).shadow(color: .black.opacity(0.35), radius: size * 0.08, y: size * 0.05)
        }
        .frame(height: size * 1.6)
    }
}

/// Custom vector illustration (Assets.xcassets) on a soft glow, with a colour-emoji fallback.
struct SCArt: View {
    let name: String
    var fallback: String = ""
    var size: CGFloat = 170
    var glow: Color = SC.lime
    var body: some View {
        ZStack {
            Circle().fill(RadialGradient(colors: [glow.opacity(0.5), glow.opacity(0)], center: .center, startRadius: 0, endRadius: size * 0.8))
                .frame(width: size * 1.6, height: size * 1.6)
            if !name.isEmpty, UIImage(named: name) != nil {
                Image(name).resizable().scaledToFit().frame(width: size, height: size)
            } else {
                Text(fallback).font(.system(size: size * 0.7))
            }
        }
        .frame(height: size * 1.1)
    }
}

/// Exports the card as a full-size PNG file so the share sheet never shrinks it.
struct ShareCardPNG: Transferable {
    let image: UIImage
    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .png) { card in
            card.image.pngData() ?? Data()
        }
    }
}

// MARK: Little drawing helpers

struct SCLine: View {
    let values: [Double]
    var color: Color = SC.lime
    var width: CGFloat = 2.5
    var fill = false
    /// Colour by heart-rate zone when `zoneColors` is true (values are bpm, `maxHR` sets the zones).
    var zoneColors = false
    var maxHR: Double = 190

    var body: some View {
        GeometryReader { g in
            let pts = points(g.size)
            if zoneColors {
                ForEach(Array(pts.enumerated().dropFirst()), id: \.offset) { i, p in
                    Path { path in path.move(to: pts[i - 1]); path.addLine(to: p) }
                        .stroke(zone(values[i]), style: StrokeStyle(lineWidth: width, lineCap: .round))
                }
            } else {
                Path { path in
                    guard let f = pts.first else { return }
                    path.move(to: f); pts.dropFirst().forEach { path.addLine(to: $0) }
                }
                .stroke(color, style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round))
                if fill, let f = pts.first, let l = pts.last {
                    Path { path in
                        path.move(to: CGPoint(x: f.x, y: g.size.height)); path.addLine(to: f)
                        pts.dropFirst().forEach { path.addLine(to: $0) }
                        path.addLine(to: CGPoint(x: l.x, y: g.size.height)); path.closeSubpath()
                    }
                    .fill(color.opacity(0.18))
                }
            }
        }
    }
    private func points(_ s: CGSize) -> [CGPoint] {
        guard values.count > 1, let lo = values.min(), let hi = values.max() else { return [] }
        let span = max(hi - lo, 0.0001)
        return values.enumerated().map { i, v in
            CGPoint(x: s.width * CGFloat(i) / CGFloat(values.count - 1),
                    y: s.height - s.height * CGFloat((v - lo) / span) * 0.9 - s.height * 0.05)
        }
    }
    private func zone(_ bpm: Double) -> Color {
        let p = bpm / maxHR
        return p < 0.6 ? SC.z12 : p < 0.7 ? SC.z3 : p < 0.8 ? SC.z4 : SC.z5
    }
}

struct SCBars: View {
    let values: [Double]
    var color: Color = SC.lime
    var body: some View {
        GeometryReader { g in
            let hi = max(values.max() ?? 1, 0.0001)
            HStack(alignment: .bottom, spacing: 4) {
                ForEach(Array(values.enumerated()), id: \.offset) { _, v in
                    RoundedRectangle(cornerRadius: 3).fill(color)
                        .frame(height: max(3, g.size.height * CGFloat(v / hi)))
                }
            }
        }
    }
}

/// A rounded tile used by bento / stat layouts.
struct SCTile: View {
    let label: String
    let value: String
    var tint: Color = SC.lime
    var dark = true
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label.uppercased()).font(SC.mono(11)).opacity(0.7).lineLimit(1).minimumScaleFactor(0.7)
            Text(value).font(SC.big(26)).minimumScaleFactor(0.6).lineLimit(1)
        }
        .foregroundColor(dark ? .white : SC.ink)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(tint.opacity(dark ? 0.16 : 0.35))
        .clipShape(RoundedRectangle(cornerRadius: 14))
    }
}

func scBG(_ c: Color) -> AnyView { AnyView(c) }
func scBG(_ colors: [Color], _ start: UnitPoint = .top, _ end: UnitPoint = .bottom) -> AnyView {
    AnyView(LinearGradient(colors: colors, startPoint: start, endPoint: end))
}
func scCard<V: View>(_ spec: String, feed: Bool = false, dark: Bool = true, bg: AnyView, grain: Bool = true,
                     @ViewBuilder _ content: @escaping () -> V) -> AnyView {
    AnyView(SCCanvas(feed: feed, dark: dark, background: bg, cardName: spec, grain: grain, content: content))
}

// MARK: Render + share

enum ShareCardRenderer {
    @MainActor
    static func image(spec: ShareCardSpec, style: ShareCardStyle, data: ShareCardData, photo: UIImage?, feed: Bool = false) -> UIImage? {
        let view = spec.build(style, data, photo)
        // Feed version: same content re-laid into 360 x 450. Cards are drawn at story size and
        // cropped into the 4:5 frame (the footer stays, the top and bottom margins give).
        let content: AnyView = feed
            ? AnyView(view.frame(width: 360, height: 450, alignment: .center).clipped())
            : view
        let r = ImageRenderer(content: content)
        r.scale = 3
        return r.uiImage
    }
}

enum InstagramStories {
    /// Set `PayaFacebookAppID` in Info.plist (Instagram has required a Facebook App ID since 2023).
    static var appID: String? {
        let id = Bundle.main.object(forInfoDictionaryKey: "PayaFacebookAppID") as? String
        return (id?.isEmpty == false) ? id : nil
    }
    static var canShare: Bool {
        guard appID != nil, let url = URL(string: "instagram-stories://share") else { return false }
        return UIApplication.shared.canOpenURL(url)
    }
    @MainActor
    static func share(_ image: UIImage, asSticker: Bool) {
        guard let id = appID, let png = image.pngData(),
              let url = URL(string: "instagram-stories://share?source_application=\(id)") else { return }
        let key = asSticker ? "com.instagram.sharedSticker.stickerImage" : "com.instagram.sharedSticker.backgroundImage"
        UIPasteboard.general.setItems([[key: png]], options: [.expirationDate: Date().addingTimeInterval(300)])
        UIApplication.shared.open(url)
    }
    @MainActor
    static func copy(_ image: UIImage) {
        guard let png = image.pngData() else { return }
        UIPasteboard.general.setItems([["public.png": png]], options: [.expirationDate: Date().addingTimeInterval(300)])
    }
}
