import SwiftUI

// Settings pieces for the "Mən B · Bento" mock (docs/mocks/men.html, inner pages).
// Every inner page is groups of tiles in two columns: a big value on top, a small icon,
// a title and one short line. Steppers, segments, buttons and day pickers take the full width.

// MARK: - Two-column tile grid

nonisolated private struct BentoWideKey: LayoutValueKey { static let defaultValue = false }

extension View {
    /// Makes this tile take the full row in a `BentoGrid`.
    func bentoWide(_ on: Bool = true) -> some View { layoutValue(key: BentoWideKey.self, value: on) }
}

/// Lays tiles out two per row. A wide tile takes its own row. Tiles in one row get the same height.
struct BentoGrid: Layout {
    var spacing: CGFloat = 8

    private func rows(_ subviews: Subviews) -> [[Int]] {
        var out: [[Int]] = []
        var pending: Int?
        for i in subviews.indices {
            if subviews[i][BentoWideKey.self] {
                if let p = pending { out.append([p]); pending = nil }
                out.append([i])
            } else if let p = pending {
                out.append([p, i]); pending = nil
            } else {
                pending = i
            }
        }
        if let p = pending { out.append([p]) }
        return out
    }

    private func layoutRows(_ width: CGFloat, _ subviews: Subviews) -> [(items: [Int], height: CGFloat, wide: Bool)] {
        let half = (width - spacing) / 2
        return rows(subviews).map { r in
            let wide = r.count == 1 && subviews[r[0]][BentoWideKey.self]
            let w = wide ? width : half
            let h = r.map { subviews[$0].sizeThatFits(ProposedViewSize(width: w, height: nil)).height }.max() ?? 0
            return (r, h, wide)
        }
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? 360
        let rs = layoutRows(width, subviews)
        let h = rs.reduce(0) { $0 + $1.height } + spacing * CGFloat(max(0, rs.count - 1))
        return CGSize(width: width, height: h)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let half = (bounds.width - spacing) / 2
        var y = bounds.minY
        for r in layoutRows(bounds.width, subviews) {
            var x = bounds.minX
            let w = r.wide ? bounds.width : half
            for i in r.items {
                subviews[i].place(at: CGPoint(x: x, y: y), anchor: .topLeading,
                                  proposal: ProposedViewSize(width: w, height: r.height))
                x += w + spacing
            }
            y += r.height + spacing
        }
    }
}

// MARK: - Page and group

/// One inner page: dark canvas, groups 16 pt apart, room for the home indicator.
struct SPage<Content: View>: View {
    @ViewBuilder var content: () -> Content
    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 16) { content() }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 40)
        }
        .background(Pulse.canvasFallback.ignoresSafeArea())
        .scrollDismissesKeyboard(.interactively)
    }
}

/// A small grey label over a grid of tiles. Empty label = no label.
struct SGroup<Content: View>: View {
    var label: String = ""
    @ViewBuilder var content: () -> Content
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if !label.isEmpty {
                Text(verbatim: label)
                    .font(.pulse(size: 13, weight: .bold))
                    .foregroundColor(Pulse.textSecondary)
                    .padding(.horizontal, 4)
            }
            BentoGrid { content() }
        }
    }
}

// MARK: - Tiles

/// Chrome every tile shares: surface, 18 pt corners, at least 96 pt tall.
private struct STileChrome: ViewModifier {
    var minHeight: CGFloat = 96
    func body(content: Content) -> some View {
        content
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .frame(minHeight: minHeight)
            .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Pulse.surfaceFallback))
            .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
}

extension View {
    func sTileChrome(minHeight: CGFloat = 96) -> some View { modifier(STileChrome(minHeight: minHeight)) }
}

/// Tinted rounded square with an SF Symbol (32 pt, like `.it2 .ic`).
struct SIcon: View {
    let symbol: String
    let tint: Color
    var body: some View {
        Image(systemName: symbol)
            .font(.pulse(size: 15, weight: .semibold))
            .foregroundColor(tint)
            .frame(width: 32, height: 32)
            .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(tint.opacity(0.14)))
            .accessibilityHidden(true)
    }
}

/// What a tile shows: value on top (if any), icon, title, one short line.
struct STileFace: View {
    var icon: String? = nil
    var tint: Color = Pulse.energy
    let title: String
    var sub: String? = nil
    var value: String? = nil
    var valueTint: Color = Pulse.textPrimary
    var titleTint: Color = Pulse.textPrimary
    var trailing: String? = nil   // SF Symbol in the top-right corner (e.g. checkmark)

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top) {
                if let value {
                    Text(verbatim: value)
                        .font(.pulse(size: 20, weight: .heavy, design: .rounded))
                        .monospacedDigit()
                        .foregroundColor(valueTint)
                        .lineLimit(1).minimumScaleFactor(0.6)
                } else if let icon {
                    SIcon(symbol: icon, tint: tint)
                }
                Spacer(minLength: 4)
                if let trailing {
                    Image(systemName: trailing)
                        .font(.pulse(size: 18, weight: .bold))
                        .foregroundColor(Pulse.positive)
                }
            }
            if value != nil, let icon { SIcon(symbol: icon, tint: tint) }
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: title)
                    .font(.pulse(size: 15, weight: .semibold))
                    .foregroundColor(titleTint)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                if let sub, !sub.isEmpty {
                    Text(verbatim: sub)
                        .font(.pulse(size: 13, weight: .semibold))
                        .foregroundColor(Pulse.textSecondary)
                        .multilineTextAlignment(.leading)
                        .lineLimit(3)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 0)
        }
        .sTileChrome()
        .accessibilityElement(children: .combine)
    }
}

/// A tile that does something when tapped.
struct STile: View {
    var icon: String? = nil
    var tint: Color = Pulse.energy
    let title: String
    var sub: String? = nil
    var value: String? = nil
    var valueTint: Color = Pulse.textPrimary
    var titleTint: Color = Pulse.textPrimary
    var trailing: String? = nil
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            STileFace(icon: icon, tint: tint, title: title, sub: sub, value: value,
                      valueTint: valueTint, titleTint: titleTint, trailing: trailing)
        }
        .buttonStyle(PulsePress())
    }
}

/// A tile that opens another page.
struct SLinkTile<Destination: View>: View {
    var icon: String? = nil
    var tint: Color = Pulse.energy
    let title: String
    var sub: String? = nil
    var value: String? = nil
    var valueTint: Color = Pulse.textPrimary
    @ViewBuilder var destination: () -> Destination

    var body: some View {
        NavigationLink {
            destination()
        } label: {
            STileFace(icon: icon, tint: tint, title: title, sub: sub, value: value, valueTint: valueTint)
        }
        .buttonStyle(PulsePress())
    }
}

/// Title on top, switch in the bottom-right corner.
struct SToggleTile: View {
    let title: String
    var sub: String? = nil
    @Binding var isOn: Bool
    var tint: Color = Pulse.positive

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: title)
                    .font(.pulse(size: 15, weight: .semibold))
                    .foregroundColor(Pulse.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                if let sub, !sub.isEmpty {
                    Text(verbatim: sub)
                        .font(.pulse(size: 13, weight: .semibold))
                        .foregroundColor(Pulse.textSecondary)
                        .lineLimit(3)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 0)
            HStack {
                Spacer()
                Toggle(isOn: $isOn) { Text(verbatim: title) }
                    .labelsHidden()
                    .tint(tint)
                    .frame(minWidth: 44, minHeight: 44)
            }
        }
        .sTileChrome()
    }
}

/// Full-width row: title left, − value + on the right (44 pt buttons).
struct SStepTile: View {
    let title: String
    var sub: String? = nil
    let value: String
    var canMinus = true
    var canPlus = true
    let minus: () -> Void
    let plus: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: title).font(.pulse(size: 15, weight: .semibold)).foregroundColor(Pulse.textPrimary)
                if let sub, !sub.isEmpty {
                    Text(verbatim: sub).font(.pulse(size: 13, weight: .semibold)).foregroundColor(Pulse.textSecondary)
                }
            }
            Spacer(minLength: 4)
            HStack(spacing: 0) {
                Button(action: minus) {
                    Image(systemName: "minus").font(.pulse(size: 15, weight: .bold)).frame(width: 44, height: 44)
                }
                .disabled(!canMinus).opacity(canMinus ? 1 : 0.35)
                .accessibilityLabel(Tr.t("Less"))
                Text(verbatim: value)
                    .font(.pulse(size: 15, weight: .bold).monospacedDigit())
                    .lineLimit(1).minimumScaleFactor(0.7)
                    .frame(width: 76)
                Button(action: plus) {
                    Image(systemName: "plus").font(.pulse(size: 15, weight: .bold)).frame(width: 44, height: 44)
                }
                .disabled(!canPlus).opacity(canPlus ? 1 : 0.35)
                .accessibilityLabel(Tr.t("More"))
            }
            .foregroundColor(Pulse.textPrimary)
            .background(Capsule().fill(Pulse.surfaceElevatedFallback))
        }
        .sTileChrome(minHeight: 64)
        .bentoWide()
    }
}

/// Full-width segmented choice (light pill on the chosen one).
struct SSegTile<T: Hashable>: View {
    var title: String? = nil
    let options: [(T, String)]
    @Binding var selection: T

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let title {
                Text(verbatim: title).font(.pulse(size: 15, weight: .semibold)).foregroundColor(Pulse.textPrimary)
            }
            HStack(spacing: 4) {
                ForEach(options.indices, id: \.self) { i in
                    let on = options[i].0 == selection
                    Button { selection = options[i].0; Haptics.light() } label: {
                        Text(verbatim: options[i].1)
                            .font(.pulse(size: 14, weight: .semibold))
                            .foregroundColor(on ? Pulse.canvasFallback : Pulse.textSecondary)
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(on ? Pulse.textPrimary : Color.clear))
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(on ? .isSelected : [])
                }
            }
            .padding(4)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Pulse.surfaceElevatedFallback))
        }
        .sTileChrome(minHeight: 64)
        .bentoWide()
    }
}

/// Chips in a grid. One choice, or several when `multi` is on.
struct SChips<T: Hashable>: View {
    let options: [(T, String)]
    let isOn: (T) -> Bool
    let tap: (T) -> Void

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 104), spacing: 8)], spacing: 8) {
            ForEach(options.indices, id: \.self) { i in
                let on = isOn(options[i].0)
                Button { tap(options[i].0); Haptics.light() } label: {
                    Text(verbatim: options[i].1)
                        .font(.pulse(size: 14, weight: .semibold))
                        .foregroundColor(on ? Pulse.onFill : Pulse.textPrimary)
                        .lineLimit(2).minimumScaleFactor(0.85)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 8)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(on ? Pulse.energy : Pulse.surfaceFallback))
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
    }
}

/// Big button (52 pt). Primary = orange, otherwise dark.
struct SCTA: View {
    let title: String
    var icon: String? = nil
    var primary = true
    var destructive = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                if let icon { Image(systemName: icon).font(.pulse(size: 16, weight: .bold)) }
                Text(verbatim: title).font(.pulse(size: 17, weight: .bold))
            }
            .foregroundColor(primary ? Pulse.onFill : (destructive ? Pulse.criticalText : Pulse.textPrimary))
            .frame(maxWidth: .infinity, minHeight: 52)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(primary ? Pulse.energy : Pulse.surfaceElevatedFallback))
        }
        .buttonStyle(PulsePress())
        .bentoWide()
    }
}

/// Full-width card that hosts an older row as it is (keeps its controls and behaviour).
struct SCard<Content: View>: View {
    @ViewBuilder var content: () -> Content
    var body: some View {
        VStack(alignment: .leading, spacing: 12) { content() }
            .font(.pulse(size: 15))
            .foregroundColor(Pulse.textPrimary)
            .tint(Pulse.positive)
            .sTileChrome(minHeight: 56)
            .bentoWide()
    }
}

/// Seven day boxes. Lit = on.
struct SDays: View {
    let labels: [String]
    let on: [Bool]
    var body: some View {
        HStack(spacing: 4) {
            ForEach(labels.indices, id: \.self) { i in
                let lit = i < on.count && on[i]
                Text(verbatim: labels[i])
                    .font(.pulse(size: 13, weight: .bold))
                    .foregroundColor(lit ? Pulse.onFill : Pulse.textSecondary)
                    .lineLimit(1).minimumScaleFactor(0.7)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(lit ? Pulse.energy : Pulse.surfaceElevatedFallback))
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// Small centred grey line under a page.
struct SFoot: View {
    let text: String
    var body: some View {
        Text(verbatim: text)
            .font(.pulse(size: 13))
            .foregroundColor(Pulse.textTertiary)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 4)
    }
}

// MARK: - Number formats (comma decimals, space thousands)

enum SFormat {
    /// 82,5 · 82
    static func dec(_ v: Double) -> String {
        let r = (v * 10).rounded() / 10
        if r == r.rounded() { return thousands(Int(r)) }
        return String(format: "%.1f", r).replacingOccurrences(of: ".", with: ",")
    }
    /// 3 230
    static func thousands(_ v: Int) -> String {
        let s = String(abs(v))
        var out = ""
        for (i, ch) in s.reversed().enumerated() {
            if i > 0 && i % 3 == 0 { out.append(" ") }
            out.append(ch)
        }
        return (v < 0 ? "-" : "") + String(out.reversed())
    }
    /// 08:10
    static func clock(_ d: Date) -> String {
        let f = DateFormatter()
        f.dateFormat = "HH:mm"
        return f.string(from: d)
    }
    /// "19 dek" in the app language
    static func dayMonth(_ d: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: appLanguageCode)
        f.setLocalizedDateFormatFromTemplate("d MMM")
        return f.string(from: d).replacingOccurrences(of: ".", with: "")
    }
    /// "21 dəq əvvəl" in the app language
    static func ago(_ d: Date) -> String {
        let f = RelativeDateTimeFormatter()
        f.locale = Locale(identifier: appLanguageCode)
        f.unitsStyle = .short
        return f.localizedString(for: d, relativeTo: Date())
    }
    static var appLanguageCode: String {
        let lang = UserDefaults.standard.string(forKey: "paya_language") ?? "system"
        if lang == "az" || lang == "en" { return lang }
        // Only Azerbaijani and English (Emin Dec 25); any other phone language reads as English.
        return (Locale.preferredLanguages.first ?? "en").hasPrefix("az") ? "az" : "en"
    }
}

// MARK: - One-decimal numbers in the app's language (Dec 27, backlog "decimal comma")
/// "82.5" in English, "82,5" in Azerbaijani. For display only; input fields keep a dot.
nonisolated func num1(_ v: Double) -> String {
    let set = UserDefaults.standard.string(forKey: "paya_language") ?? "system"
    let code = set == "system" ? (Locale.preferredLanguages.first ?? "en") : set
    let s = String(format: "%.1f", v)   // preflight-ok: the one place that formats, then swaps the mark
    return code.hasPrefix("az") ? s.replacingOccurrences(of: ".", with: ",") : s
}
