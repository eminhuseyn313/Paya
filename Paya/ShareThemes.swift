import SwiftUI

// MARK: - Themed share posters
//
// Five extra Instagram-ready looks for a finished workout. Palette follows the profile
// (male / female / neutral), the headline uses the "you lifted ..." comparison for weight,
// and the tagline follows the session topic (legs, push, pull...). Text only: no new assets.

enum ShareTheme: String, CaseIterable, Identifiable {
    case titan, neon, receipt, wrapped, bold
    var id: String { rawValue }
    var title: String {
        switch self {
        case .titan: return "Titan"
        case .neon: return "Neon"
        case .receipt: return "Receipt"
        case .wrapped: return "Wrapped"
        case .bold: return "Bold"
        }
    }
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
    var volumeText: String
    var volumeUnit: String
    var headline: String?
    var emoji: String?
    var durationText: String
    var sets: Int
    var exercises: Int
    var tagline: String
    var lines: [(name: String, detail: String)]
    var palette: SharePalette

    static func tagline(for title: String) -> String {
        let t = title.lowercased()
        if t.contains("leg") || t.contains("glute") || t.contains("lower") || t.contains("quad") { return "Leg day. Done." }
        if t.contains("push") || t.contains("chest") || t.contains("shoulder") { return "Push day. Done." }
        if t.contains("pull") || t.contains("back") { return "Pull day. Done." }
        if t.contains("arm") || t.contains("bicep") || t.contains("tricep") { return "Arms day. Done." }
        if t.contains("full") { return "Whole body. Whole effort." }
        return "Showed up. Did the work."
    }
}

struct ThemedShareCard: View {
    let theme: ShareTheme
    let c: ShareContent

    var body: some View {
        ZStack {
            background
            content.padding(28)
        }
        .frame(width: 360, height: 640)
        .clipped()
    }

    // MARK: Backgrounds

    @ViewBuilder private var background: some View {
        switch theme {
        case .titan:
            LinearGradient(colors: [c.palette.bgTop, c.palette.bgBottom], startPoint: .top, endPoint: .bottom)
        case .neon:
            ZStack {
                LinearGradient(colors: [Color(hex: "12002B"), Color(hex: "2B0A4A"), Color(hex: "04141F")],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
                Circle().fill(c.palette.accent.opacity(0.35)).frame(width: 320).blur(radius: 70).offset(x: -90, y: -170)
                Circle().fill(c.palette.accent2.opacity(0.35)).frame(width: 300).blur(radius: 70).offset(x: 110, y: 200)
            }
        case .receipt:
            Color(hex: "E9E4D8")
        case .wrapped:
            LinearGradient(colors: [c.palette.accent, c.palette.accent2], startPoint: .topLeading, endPoint: .bottomTrailing)
        case .bold:
            c.palette.accent
        }
    }

    // MARK: Content

    @ViewBuilder private var content: some View {
        switch theme {
        case .titan: titan
        case .neon: neon
        case .receipt: receipt
        case .wrapped: wrapped
        case .bold: bold
        }
    }

    private func brand(_ color: Color) -> some View {
        HStack {
            Text("PAYA").font(.system(size: 14, weight: .black, design: .rounded)).tracking(3).foregroundColor(color)
            Spacer()
            Text(c.dateText).font(.system(size: 12, weight: .medium)).foregroundColor(color.opacity(0.7))
        }
    }

    private var titan: some View {
        VStack(alignment: .leading, spacing: 14) {
            brand(.white)
            Spacer()
            if let e = c.emoji { Text(e).font(.system(size: 92)) }
            Text(c.headline ?? c.tagline)
                .font(.system(size: 30, weight: .heavy, design: .rounded)).foregroundColor(.white)
                .lineLimit(3).minimumScaleFactor(0.6)
            Text("\(c.volumeText) \(c.volumeUnit)")
                .font(.system(size: 16, weight: .semibold)).foregroundColor(c.palette.accent2)
            Rectangle().fill(c.palette.accent).frame(width: 64, height: 4)
            Text(c.title).font(.system(size: 17, weight: .bold)).foregroundColor(.white)
            Text("\(c.durationText) · \(c.sets) sets · \(c.exercises) exercises")
                .font(.system(size: 13, weight: .medium)).foregroundColor(.white.opacity(0.65))
        }
    }

    private var neon: some View {
        VStack(alignment: .leading, spacing: 10) {
            brand(.white)
            Spacer()
            Text(c.tagline.uppercased())
                .font(.system(size: 15, weight: .heavy, design: .rounded)).tracking(2).foregroundColor(c.palette.accent2)
            Text(c.durationText)
                .font(.system(size: 84, weight: .black, design: .rounded)).foregroundColor(.white)
                .minimumScaleFactor(0.5).lineLimit(1)
                .shadow(color: c.palette.accent, radius: 18)
            Text(c.title).font(.system(size: 22, weight: .bold, design: .rounded)).foregroundColor(.white)
            HStack(spacing: 18) {
                neonStat("\(c.sets)", "SETS")
                neonStat(c.volumeText, c.volumeUnit.uppercased())
                neonStat("\(c.exercises)", "MOVES")
            }.padding(.top, 8)
            Spacer().frame(height: 24)
        }
    }

    private func neonStat(_ v: String, _ l: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(v).font(.system(size: 22, weight: .bold, design: .rounded)).foregroundColor(.white).lineLimit(1).minimumScaleFactor(0.6)
            Text(l).font(.system(size: 9, weight: .bold)).tracking(1).foregroundColor(.white.opacity(0.6)).lineLimit(1).minimumScaleFactor(0.5)
        }
    }

    private var receipt: some View {
        let ink = Color(hex: "1A1A1A")
        return VStack(alignment: .leading, spacing: 6) {
            Text("PAYA GYM CO.").font(.system(size: 18, weight: .black, design: .monospaced)).foregroundColor(ink).frame(maxWidth: .infinity)
            Text(c.dateText).font(.system(size: 11, design: .monospaced)).foregroundColor(ink.opacity(0.7)).frame(maxWidth: .infinity)
            Text("- - - - - - - - - - - - - - - - -").font(.system(size: 11, design: .monospaced)).foregroundColor(ink.opacity(0.6))
            Text(c.title.uppercased()).font(.system(size: 13, weight: .bold, design: .monospaced)).foregroundColor(ink)
            ForEach(Array(c.lines.prefix(9).enumerated()), id: \.offset) { _, l in
                HStack(alignment: .firstTextBaseline) {
                    Text(l.name.uppercased()).lineLimit(1).minimumScaleFactor(0.6)
                    Spacer(minLength: 6)
                    Text(l.detail).lineLimit(1)
                }
                .font(.system(size: 11, design: .monospaced)).foregroundColor(ink)
            }
            if c.lines.count > 9 {
                Text("+ \(c.lines.count - 9) MORE ITEMS").font(.system(size: 10, design: .monospaced)).foregroundColor(ink.opacity(0.7))
            }
            Text("- - - - - - - - - - - - - - - - -").font(.system(size: 11, design: .monospaced)).foregroundColor(ink.opacity(0.6))
            HStack {
                Text("TOTAL \(c.volumeUnit.uppercased())").font(.system(size: 13, weight: .bold, design: .monospaced))
                Spacer()
                Text(c.volumeText).font(.system(size: 20, weight: .black, design: .monospaced))
            }.foregroundColor(ink)
            Text("TIME \(c.durationText) · \(c.sets) SETS").font(.system(size: 11, design: .monospaced)).foregroundColor(ink.opacity(0.8))
            Spacer()
            Text("PAID IN SWEAT").font(.system(size: 13, weight: .black, design: .monospaced)).foregroundColor(ink).frame(maxWidth: .infinity)
            Text("THANK YOU, COME AGAIN").font(.system(size: 10, design: .monospaced)).foregroundColor(ink.opacity(0.7)).frame(maxWidth: .infinity)
        }
    }

    private var wrapped: some View {
        VStack(alignment: .leading, spacing: 14) {
            brand(.white)
            Spacer()
            Text("Today you moved")
                .font(.system(size: 20, weight: .semibold, design: .rounded)).foregroundColor(.white.opacity(0.9))
            Text(c.volumeText)
                .font(.system(size: 96, weight: .black, design: .rounded)).foregroundColor(.white)
                .minimumScaleFactor(0.4).lineLimit(1)
            Text(c.volumeUnit)
                .font(.system(size: 18, weight: .bold, design: .rounded)).foregroundColor(.white.opacity(0.9))
            if let h = c.headline {
                Text("\(c.emoji ?? "") \(h)")
                    .font(.system(size: 18, weight: .bold, design: .rounded)).foregroundColor(.black.opacity(0.75))
                    .padding(.horizontal, 14).padding(.vertical, 10)
                    .background(Color.white.opacity(0.85)).clipShape(Capsule())
            }
            Spacer()
            Text("\(c.title) · \(c.durationText) · \(c.sets) sets")
                .font(.system(size: 13, weight: .semibold)).foregroundColor(.white.opacity(0.9))
        }
    }

    private var bold: some View {
        let ink = Color.black
        return VStack(alignment: .leading, spacing: 8) {
            brand(ink)
            Spacer()
            Text(c.tagline.uppercased())
                .font(.system(size: 52, weight: .black, design: .rounded)).foregroundColor(ink)
                .lineLimit(4).minimumScaleFactor(0.5)
            Text(c.title).font(.system(size: 18, weight: .bold)).foregroundColor(ink.opacity(0.8))
            Spacer()
            HStack {
                boldStat(c.durationText, "TIME", ink)
                Spacer()
                boldStat("\(c.sets)", "SETS", ink)
                Spacer()
                boldStat(c.volumeText, c.volumeUnit.uppercased(), ink)
            }
        }
    }

    private func boldStat(_ v: String, _ l: String, _ ink: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(v).font(.system(size: 24, weight: .heavy, design: .rounded)).foregroundColor(ink).lineLimit(1).minimumScaleFactor(0.6)
            Text(l).font(.system(size: 9, weight: .bold)).tracking(1).foregroundColor(ink.opacity(0.65)).lineLimit(1).minimumScaleFactor(0.5)
        }
    }
}

enum ThemedShareRenderer {
    @MainActor
    static func image(theme: ShareTheme, session: TrainingSession, data: SessionSummaryData,
                      prefersLbs: Bool, sexRaw: String) -> UIImage? {
        var headline: String? = nil
        var emoji: String? = nil
        if let r = LiftEquivalentEngine.equivalent(forVolumeKg: data.volumeKg, sessionId: session.id) {
            headline = LiftEquivalentEngine.headline(for: r)
            emoji = r.reference.emoji
        }
        let v = prefersLbs ? data.volumeKg * 2.20462 : data.volumeKg
        let title = SessionTitle.name(for: session)
        let lines: [(name: String, detail: String)] = session.exercises.compactMap { ex in
            let done = ex.sets.filter { $0.isCompleted }
            guard !done.isEmpty else { return nil }
            let best = done.map(\.weightKg).max() ?? 0
            let w = prefersLbs ? best * 2.20462 : best
            let detail = best > 0 ? "\(done.count)x · \(Int(w.rounded()))\(prefersLbs ? "lb" : "kg")" : "\(done.count) sets"
            return (ex.exerciseName, detail)
        }
        let content = ShareContent(
            title: title,
            dateText: session.date.formatted(.dateTime.day().month(.abbreviated).year()),
            volumeText: data.hasVolume ? Int(v.rounded()).formatted() : "-",
            volumeUnit: data.hasVolume ? Tr.t(prefersLbs ? "lbs" : "kg") : "",
            headline: headline, emoji: emoji,
            durationText: SessionSummaryData.clock(data.durationSec),
            sets: data.completedSets, exercises: data.exerciseCount,
            tagline: ShareContent.tagline(for: title),
            lines: lines, palette: SharePalette.forSex(sexRaw))
        let renderer = ImageRenderer(content: ThemedShareCard(theme: theme, c: content))
        renderer.scale = 3
        return renderer.uiImage
    }
}
