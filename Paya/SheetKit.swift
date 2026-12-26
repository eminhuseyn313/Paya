import SwiftUI

/// Shared pieces for the card sheets (Bərpa, Həftən, Niyə): big ring, tiles, 7-day bars.
/// One look everywhere: ring on top, number inside, a word under it.
struct SheetHeroRing: View {
    let progress: Double
    let tint: Color
    let big: String
    let word: String
    var size: CGFloat = 168

    var body: some View {
        ZStack {
            Circle().stroke(Pulse.surfaceElevatedFallback, lineWidth: 14)
            Circle()
                .trim(from: 0, to: max(0.02, min(1, progress)))
                .stroke(LinearGradient(colors: [tint, tint.opacity(0.55)], startPoint: .topLeading, endPoint: .bottomTrailing),
                        style: StrokeStyle(lineWidth: 14, lineCap: .round))
                .rotationEffect(.degrees(-90))
            VStack(spacing: 2) {
                Text(verbatim: big)
                    .font(.pulse(size: big.count > 5 ? 28 : 44, weight: .heavy, design: .rounded))
                    .foregroundColor(Pulse.textPrimary)
                    .minimumScaleFactor(0.6).lineLimit(1)
                Text(verbatim: word)
                    .font(.pulse(size: 14, weight: .bold)).foregroundColor(tint)
                    .multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.8)
            }
            .padding(.horizontal, 22)
        }
        .frame(width: size, height: size)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 6)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(big), \(word)")
    }
}

struct SheetTile: Identifiable {
    let id = UUID()
    let label: String, value: String, sub: String
    var tint: Color = Pulse.textSecondary
}

struct SheetTiles: View {
    let tiles: [SheetTile]
    var body: some View {
        HStack(spacing: 10) {
            ForEach(tiles) { t in
                VStack(alignment: .leading, spacing: 4) {
                    Text(verbatim: t.label).font(.pulse(size: 13, weight: .semibold)).foregroundColor(Pulse.textSecondary)
                    Text(verbatim: t.value).font(.pulse(size: 22, weight: .bold, design: .rounded))
                        .foregroundColor(Pulse.textPrimary).minimumScaleFactor(0.7).lineLimit(1)
                    Text(verbatim: t.sub).font(.pulse(size: 13, weight: .semibold)).foregroundColor(t.tint)
                        .lineLimit(2).minimumScaleFactor(0.85)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .pulseSurface(padding: 14)
            }
        }
    }
}

/// Seven bars, today highlighted. nil = no data (small grey stub).
struct SheetDayBars: View {
    let values: [Double?]
    let labels: [String]
    let tint: Color
    let caption: String
    var maxValue: Double? = nil

    var body: some View {
        let peak = max(maxValue ?? 0, values.compactMap { $0 }.max() ?? 1, 0.0001)
        VStack(alignment: .leading, spacing: 10) {
            Text(verbatim: caption).font(.pulse(size: 13, weight: .semibold)).foregroundColor(Pulse.textSecondary)
            HStack(alignment: .bottom, spacing: 8) {
                ForEach(values.indices, id: \.self) { i in
                    let last = i == values.count - 1
                    VStack(spacing: 6) {
                        RoundedRectangle(cornerRadius: 6)
                            .fill(values[i] == nil ? Pulse.surfaceElevatedFallback : tint.opacity(last ? 1 : 0.45))
                            .frame(height: values[i].map { max(6, CGFloat($0 / peak) * 80) } ?? 4)
                        Text(verbatim: labels.indices.contains(i) ? labels[i] : "")
                            .font(.pulse(size: 13, weight: last ? .bold : .regular))
                            .foregroundColor(last ? Pulse.textPrimary : Pulse.textTertiary)
                    }
                    .frame(maxWidth: .infinity, alignment: .bottom)
                }
            }
            .frame(height: 104, alignment: .bottom)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .pulseSurface(padding: 16)
    }
}

enum SheetDays {
    /// Last seven day initials ending today, in the app language (Mon-first weeks do not matter here).
    static func last7(now: Date = .now) -> (dates: [Date], labels: [String]) {
        let cal = Calendar.current
        let ds = (0..<7).reversed().compactMap { cal.date(byAdding: .day, value: -$0, to: cal.startOfDay(for: now)) }
        let f = DateFormatter(); f.locale = Locale.current; f.dateFormat = "EEEEE"
        return (ds, ds.map { f.string(from: $0) })
    }
}
