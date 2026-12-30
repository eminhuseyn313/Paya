import SwiftUI
import SwiftData

// MARK: - Dərin baxış · B Kartlar (Emin, 23 Dec)
//
// Every older analytics card in a fold-out group becomes a small tile, two side by side:
// title, one big number with a short unit, a tiny chart, one short line. A tap opens the
// full older card in a sheet, unchanged, so nothing is removed.
// Mock: docs/mocks/derin.html (artifact "Paya · İrəliləyiş dərin baxış", option B).
//
// The number on a tile must be the same number the full card shows (same source, same rule),
// so a tile never disagrees with the card behind it. When a summary can't be worked out
// (no data yet), the summary returns nil and the tile shows its title with "—".

enum DeepSpark {
    case bars       // values oldest → newest; last bar full colour
    case line       // values oldest → newest
    case split      // shares of a whole, biggest first
    case dots       // 1 = on, 0 = off
    case ring       // one value 0...100
    case none
}

struct DeepTileData {
    var value: String
    var unit: String = ""
    var spark: [Double] = []
    var kind: DeepSpark = .none
    var line: String = ""
}

/// Two-column grid for tiles inside a `PulseCollapsible`.
/// `refresh`: when it changes (new workout, new food, another time range), every tile in the
/// grid works its number out again, so a tile never shows an older number than the card behind it.
struct DeepTileGrid<Content: View>: View {
    var refresh: AnyHashable
    let content: () -> Content

    init(refresh: AnyHashable = 0, @ViewBuilder content: @escaping () -> Content) {
        self.refresh = refresh
        self.content = content
    }

    var body: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: HomeSpace.gridGap), GridItem(.flexible(), spacing: HomeSpace.gridGap)],
                  alignment: .leading, spacing: 10) {
            content()
        }
        .environment(\.deepTileRefresh, refresh)
    }
}

private struct DeepTileRefreshKey: EnvironmentKey {
    static let defaultValue: AnyHashable = 0
}

extension EnvironmentValues {
    var deepTileRefresh: AnyHashable {
        get { self[DeepTileRefreshKey.self] }
        set { self[DeepTileRefreshKey.self] = newValue }
    }
}

/// Refresh key for a grid: changes when the sessions it reads change (count, first, last)
/// or when `extra` changes (AppState.dataRefreshTrigger after any save).
enum DeepTileKey {
    static func of(_ sessions: [TrainingSession], _ extra: AnyHashable? = nil) -> Int {
        var h = Hasher()
        h.combine(sessions.count)
        h.combine(sessions.first?.id)
        h.combine(sessions.last?.id)
        h.combine(sessions.last?.date)
        if let extra { h.combine(extra) }
        return h.finalize()
    }
}

struct DeepTile<Detail: View>: View {
    let title: String
    let color: Color
    let summary: () async -> DeepTileData?
    @ViewBuilder let detail: () -> Detail

    @State private var data: DeepTileData?
    @State private var open = false
    @Environment(\.deepTileRefresh) private var refresh

    init(title: String, color: Color,
         summary: @escaping () async -> DeepTileData?,
         @ViewBuilder detail: @escaping () -> Detail) {
        self.title = title
        self.color = color
        self.summary = summary
        self.detail = detail
    }

    var body: some View {
        Button {
            open = true
            Haptics.light()
        } label: {
            VStack(alignment: .leading, spacing: 6) {
                Text(verbatim: title)
                    .font(.pulse(size: 13))
                    .foregroundColor(HS.tx2)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(verbatim: data?.value ?? "—")
                        .font(.pulse(size: 24, weight: .bold, design: .rounded))
                        .foregroundColor(Pulse.textPrimary)
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                    if let u = data?.unit, !u.isEmpty {
                        Text(verbatim: u)
                            .font(.pulse(size: 12))
                            .foregroundColor(HS.tx2)
                            .lineLimit(1)
                    }
                }
                DeepSparkView(kind: data?.kind ?? .none, values: data?.spark ?? [], color: color)
                    .frame(height: 30)
                Text(verbatim: (data?.line).flatMap { $0.isEmpty ? nil : $0 } ?? " ")
                    .font(.pulse(size: 12))
                    .foregroundColor(HS.tx2)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
            .frame(maxWidth: .infinity, minHeight: 132, alignment: .topLeading)
            .padding(14)
            .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(HS.card))
            .contentShape(Rectangle())
        }
        .buttonStyle(PulsePress(scale: 0.98))
        // Runs on every appear and again when the grid's refresh key changes (the old number stays
        // on screen until the new one is ready, so nothing flashes).
        .task(id: refresh) {
            // The summaries read SwiftData models on the main thread. A short random wait spreads
            // them over several frames instead of one long freeze when the tab opens.
            try? await Task.sleep(for: .milliseconds(Int.random(in: 40...420)))
            guard !Task.isCancelled else { return }
            data = await summary()
        }
        .sheet(isPresented: $open) {
            HSSheet(title: title) { detail() }
        }
        .accessibilityElement(children: .combine)
        .accessibilityHint(Text(verbatim: DeepL10n.t("Opens the full card", az: "Tam kartı açır", tr: "Kartın tamamını açar", ru: "Открывает полную карточку")))
    }
}

struct DeepSparkView: View {
    let kind: DeepSpark
    let values: [Double]
    let color: Color

    var body: some View {
        GeometryReader { g in
            switch kind {
            case .bars:
                let mx = max(values.max() ?? 1, 0.0001)
                HStack(alignment: .bottom, spacing: 3) {
                    ForEach(Array(values.enumerated()), id: \.offset) { i, v in
                        RoundedRectangle(cornerRadius: 2)
                            .fill(color.opacity(i == values.count - 1 ? 1 : 0.45))
                            .frame(height: v > 0 ? max(3, g.size.height * v / mx) : 2)
                    }
                }
                .frame(maxHeight: .infinity, alignment: .bottom)
            case .line:
                let mn = values.min() ?? 0
                let rng = max((values.max() ?? 1) - mn, 0.0001)
                Path { p in
                    for (i, v) in values.enumerated() {
                        let x = values.count > 1 ? g.size.width * CGFloat(i) / CGFloat(values.count - 1) : 0
                        let y = g.size.height - 3 - (g.size.height - 6) * CGFloat((v - mn) / rng)
                        if i == 0 { p.move(to: CGPoint(x: x, y: y)) } else { p.addLine(to: CGPoint(x: x, y: y)) }
                    }
                }
                .stroke(color, style: StrokeStyle(lineWidth: 2.4, lineCap: .round, lineJoin: .round))
            case .split:
                let total = max(values.reduce(0, +), 0.0001)
                HStack(spacing: 2) {
                    ForEach(Array(values.enumerated()), id: \.offset) { i, v in
                        Rectangle()
                            .fill(color.opacity(max(0.25, 1 - Double(i) * 0.25)))
                            .frame(width: max(0, (g.size.width - CGFloat(values.count - 1) * 2) * CGFloat(v / total)))
                    }
                }
                .frame(height: 10)
                .clipShape(Capsule())
                .frame(maxHeight: .infinity)
            case .dots:
                HStack(spacing: 4) {
                    ForEach(Array(values.prefix(12).enumerated()), id: \.offset) { _, v in
                        Circle().fill(v > 0 ? color : Pulse.track).frame(width: 9, height: 9)
                    }
                }
                .frame(maxHeight: .infinity)
            case .ring:
                let p = min(max((values.first ?? 0) / 100, 0), 1)
                ZStack {
                    Circle().stroke(Pulse.track, lineWidth: 4)
                    Circle().trim(from: 0, to: p)
                        .stroke(color, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                }
                .frame(width: 26, height: 26)
                .frame(maxHeight: .infinity)
            case .none:
                Color.clear
            }
        }
    }
}

/// Tile summaries live in extensions of this, one file per fold-out group (DeepSummary+<Group>.swift).
enum DeepSummary {}

/// Text written for the tiles: English in, the app's language out. Kept in Swift (not
/// Localizable.xcstrings) so the group files never collide on one shared strings file.
enum DeepL10n {
    private static var lang: String {
        let set = UserDefaults.standard.string(forKey: "paya_language") ?? "system"
        let code = set == "system" ? (Locale.preferredLanguages.first ?? "en") : set
        return code.hasPrefix("az") ? "az" : "en"   // Dec 25: only az and en
    }
    static func t(_ en: String, az: String, tr: String, ru: String) -> String {
        switch lang {
        case "az": return az
        case "tr": return tr
        case "ru": return ru
        default: return en
        }
    }

    // Short words several tiles share (Localizable has some of them in Azerbaijani only).
    static var sets: String { t("sets", az: "set", tr: "set", ru: "подх.") }
    static var reps: String { t("reps", az: "təkrar", tr: "tekrar", ru: "повт.") }
    static var minutes: String { t("min", az: "dəq", tr: "dk", ru: "мин") }
    static var records: String { t("records", az: "rekord", tr: "rekor", ru: "рекордов") }
    static var steady: String { t("Steady", az: "Sabit", tr: "Sabit", ru: "Ровно") }
    static var and: String { t("and", az: "və", tr: "ve", ru: "и") }

    /// Muscle group names as stored on exercises ("Chest", "Back", …). Kept here because the
    /// shared Localizable key "Back" means the "go back" button ("Geri"), not the muscle.
    static func muscle(_ name: String) -> String {
        switch name.lowercased() {
        case "chest": return t("Chest", az: "Sinə", tr: "Göğüs", ru: "Грудь")
        case "back", "upper back": return t("Back", az: "Kürək", tr: "Sırt", ru: "Спина")
        case "lats": return t("Lats", az: "Lat əzələləri", tr: "Kanat", ru: "Широчайшие")
        case "lower back": return t("Lower back", az: "Bel", tr: "Bel", ru: "Поясница")
        case "shoulders": return t("Shoulders", az: "Çiyinlər", tr: "Omuzlar", ru: "Плечи")
        case "front delts": return t("Front delts", az: "Ön deltalar", tr: "Ön omuz", ru: "Передние дельты")
        case "side delts": return t("Side delts", az: "Yan deltalar", tr: "Yan omuz", ru: "Средние дельты")
        case "rear delts": return t("Rear delts", az: "Arxa deltalar", tr: "Arka omuz", ru: "Задние дельты")
        case "biceps": return t("Biceps", az: "Biseps", tr: "Pazı", ru: "Бицепс")
        case "triceps": return t("Triceps", az: "Triseps", tr: "Arka kol", ru: "Трицепс")
        case "forearms": return t("Forearms", az: "Ön qol", tr: "Ön kol", ru: "Предплечья")
        case "traps": return t("Traps", az: "Trapes", tr: "Trapez", ru: "Трапеции")
        case "core": return t("Core", az: "Core (mərkəz)", tr: "Karın", ru: "Кор")
        case "abs": return t("Abs", az: "Qarın", tr: "Karın", ru: "Пресс")
        case "quads": return t("Quads", az: "Kvadrisepslər", tr: "Ön bacak", ru: "Квадрицепсы")
        case "hamstrings": return t("Hamstrings", az: "Arxa bud", tr: "Arka bacak", ru: "Задняя поверхность бедра")
        case "glutes": return t("Glutes", az: "Omba əzələləri", tr: "Kalça", ru: "Ягодицы")
        case "calves": return t("Calves", az: "Baldır", tr: "Baldır", ru: "Икры")
        case "legs": return t("Legs", az: "Ayaqlar", tr: "Bacaklar", ru: "Ноги")
        case "other": return t("Other", az: "Digər", tr: "Diğer", ru: "Другое")
        default: return Tr.t(name)
        }
    }
}
