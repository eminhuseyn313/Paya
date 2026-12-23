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
struct DeepTileGrid<Content: View>: View {
    @ViewBuilder let content: () -> Content

    var body: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)],
                  alignment: .leading, spacing: 10) {
            content()
        }
    }
}

struct DeepTile<Detail: View>: View {
    let title: String
    let color: Color
    let summary: () async -> DeepTileData?
    @ViewBuilder let detail: () -> Detail

    @State private var data: DeepTileData?
    @State private var loaded = false
    @State private var open = false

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
        .task {
            guard !loaded else { return }
            loaded = true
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
                let mn = values.min() ?? 0, mx = values.max() ?? 1
                let rng = max(mx - mn, 0.0001)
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
                        Circle().fill(v > 0 ? color : Color(hex: "252B37")).frame(width: 9, height: 9)
                    }
                }
                .frame(maxHeight: .infinity)
            case .ring:
                let p = min(max((values.first ?? 0) / 100, 0), 1)
                ZStack {
                    Circle().stroke(Color(hex: "252B37"), lineWidth: 4)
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
        return String(code.prefix(2))
    }
    static func t(_ en: String, az: String, tr: String, ru: String) -> String {
        switch lang {
        case "az": return az
        case "tr": return tr
        case "ru": return ru
        default: return en
        }
    }
}
