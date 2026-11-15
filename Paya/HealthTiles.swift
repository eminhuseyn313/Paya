import SwiftUI

// MARK: - Health metric tiles
//
// Replaces the circular "orbs" on the Health tab. Design rules (benchmarked on
// Oura's Vitals tab, Apple Health's Summary and Athlytic):
//  - every tile always shows state: big value, unit, a delta vs the user's OWN
//    baseline (arrow + sign + colour, so meaning is never colour-only) and a
//    sparkline of the recent days;
//  - freshness is stated plainly ("Today", "Yesterday", "3d ago") in normal
//    secondary text, never by fading valid-but-older data;
//  - the whole tile is a >=44pt tap target that opens an explanation sheet.

enum VitalPolarity {
    case higherBetter, lowerBetter, neutral
}

/// A metric's recent daily history plus the personal baseline derived from it.
struct VitalSeries {
    let values: [Double]          // oldest -> newest, up to 14 days (sparkline)
    let baseline: Double?         // mean of up to 28 prior days; nil until enough data
    let band: Double?             // half-width of the "usual range" around baseline
    let baselineDays: Int

    /// Minimum days of history before a baseline is trusted. Same 7-day
    /// threshold ReadinessEngine uses for its personal baseline ("early
    /// estimate" under 7 days).
    static let minBaselineDays = 7

    /// - Parameters:
    ///   - sampleDate: day of the latest reading; that day is left out of the
    ///     baseline so today is compared against *prior* days, not itself.
    ///   - partialToday: true for cumulative metrics (steps, active energy) —
    ///     today's running total is excluded so it is not compared with full days.
    ///   - floor: smallest meaningful change in the metric's unit.
    static func make(history: [DailySummary],
                     sampleDate: Date?,
                     partialToday: Bool = false,
                     floor: Double,
                     extract: (DailySummary) -> Double?) -> VitalSeries? {
        let cal = Calendar.current
        var pts: [(date: Date, v: Double)] = history
            .sorted { $0.date < $1.date }
            .compactMap { s in extract(s).map { (s.date, $0) } }
        if partialToday { pts.removeAll { cal.isDateInToday($0.date) } }
        guard !pts.isEmpty else { return nil }

        let spark = pts.suffix(14).map { $0.v }
        let refDay = sampleDate ?? pts.last?.date
        let prior = pts.filter { p in refDay.map { !cal.isDate(p.date, inSameDayAs: $0) } ?? true }
            .suffix(28).map { $0.v }

        guard prior.count >= minBaselineDays else {
            return VitalSeries(values: spark, baseline: nil, band: nil, baselineDays: prior.count)
        }
        let mean = prior.reduce(0, +) / Double(prior.count)
        let variance = prior.reduce(0) { $0 + ($1 - mean) * ($1 - mean) } / Double(prior.count)
        // "Usual range" = +/-0.5 SD of the person's own baseline, i.e. the
        // smallest-worthwhile-change convention used for HRV monitoring
        // (Plews et al. 2013, Sports Med 43:773), floored at a unit-specific
        // measurement resolution so a very stable baseline doesn't make
        // every 1-unit wobble look meaningful.
        let band = max(0.5 * variance.squareRoot(), floor)
        return VitalSeries(values: spark, baseline: mean, band: band, baselineDays: prior.count)
    }
}

/// Plain-language freshness: Today / Yesterday / 3d ago.
enum HealthFreshness {
    static func label(for date: Date?) -> String? {
        guard let date else { return nil }
        let cal = Calendar.current
        if cal.isDateInToday(date) { return Tr.t("Today") }
        if cal.isDateInYesterday(date) { return Tr.t("Yesterday") }
        let days = max(2, cal.dateComponents([.day],
                                             from: cal.startOfDay(for: date),
                                             to: cal.startOfDay(for: .now)).day ?? 2)
        return Tr.f("%lldd ago", days)
    }
    static func isToday(_ date: Date?) -> Bool {
        date.map { Calendar.current.isDateInToday($0) } ?? false
    }
}

// MARK: - Sparkline

struct HealthSparkline: View {
    let values: [Double]
    let color: Color

    var body: some View {
        GeometryReader { geo in
            let lo = values.min() ?? 0
            let hi = values.max() ?? 1
            let span = max(hi - lo, 0.0001)
            let n = values.count
            let pts: [CGPoint] = values.enumerated().map { i, v in
                CGPoint(
                    x: n > 1 ? geo.size.width * CGFloat(i) / CGFloat(n - 1) : geo.size.width / 2,
                    y: geo.size.height - 3 - (geo.size.height - 6) * CGFloat((v - lo) / span)
                )
            }
            ZStack {
                Path { p in
                    guard let first = pts.first else { return }
                    p.move(to: first)
                    for pt in pts.dropFirst() { p.addLine(to: pt) }
                }
                .stroke(color.opacity(0.9), style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                if let last = pts.last {
                    Circle().fill(color).frame(width: 6, height: 6)
                        .position(last)
                }
            }
        }
        .accessibilityHidden(true)
    }
}

// MARK: - Tile

struct HealthVitalTile: View {
    let icon: String
    let label: String
    /// nil -> no reading yet (shows an em dash, still full-strength styling)
    let value: String?
    let unit: String
    let color: Color
    var current: Double? = nil
    var series: VitalSeries? = nil
    var polarity: VitalPolarity = .neutral
    /// printf format for the signed delta, e.g. "%+.0f"
    var deltaFormat: String = "%+.0f"
    var freshness: String? = nil
    var freshnessIsLive: Bool = false
    var showsClock: Bool = false
    /// Shown instead of a delta (live source, running average, etc.)
    var caption: String? = nil
    var wide: Bool = false
    var action: () -> Void

    private enum Trend { case up, down, steady }

    private var delta: (trend: Trend, text: String, good: Bool?)? {
        guard let cur = current, let s = series, let base = s.baseline, let band = s.band else { return nil }
        let diff = cur - base
        if abs(diff) <= band { return (.steady, Tr.t("In your usual range"), nil) }
        let up = diff > 0
        let good: Bool? = switch polarity {
            case .higherBetter: up
            case .lowerBetter: !up
            case .neutral: nil
        }
        let signed = String(format: deltaFormat, diff)
        return (up ? .up : .down, Tr.f("%@ vs usual", signed), good)
    }

    private var deltaColor: Color {
        guard let d = delta else { return Pulse.textSecondary }
        switch d.good {
        case .some(true): return Pulse.positive
        case .some(false): return Pulse.warning
        case .none: return Pulse.textSecondary
        }
    }

    private var a11yDelta: String? {
        guard let d = delta else { return nil }
        switch d.trend {
        case .steady: return Tr.t("In your usual range")
        case .up: return Tr.f("%@, above usual", d.text)
        case .down: return Tr.f("%@, below usual", d.text)
        }
    }

    var body: some View {
        Button {
            Haptics.light()
            action()
        } label: {
            Group {
                if wide {
                    HStack(alignment: .center, spacing: 16) {
                        content
                        if let s = series, s.values.count >= 3 {
                            HealthSparkline(values: s.values, color: color)
                                .frame(width: 110, height: 44)
                        }
                    }
                } else {
                    VStack(alignment: .leading, spacing: 6) {
                        content
                        if let s = series, s.values.count >= 3 {
                            HealthSparkline(values: s.values, color: color)
                                .frame(height: 26)
                                .padding(.top, 2)
                        }
                    }
                }
            }
            .padding(12)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .topLeading)
            .background(
                RoundedRectangle(cornerRadius: Pulse.Radius.md)
                    .fill(Pulse.surfaceFallback)
                    .overlay(
                        RoundedRectangle(cornerRadius: Pulse.Radius.md)
                            .stroke(Color.white.opacity(0.06), lineWidth: 0.5)
                    )
            )
            .contentShape(RoundedRectangle(cornerRadius: Pulse.Radius.md))
        }
        .buttonStyle(PulsePress())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(a11yLabel)
        .accessibilityAddTraits(.isButton)
    }

    private var a11yLabel: String {
        var parts = [Tr.t(label)]
        if let v = value { parts.append(unit.isEmpty ? v : "\(v) \(unit)") } else { parts.append(Tr.t("No data yet")) }
        if let d = a11yDelta { parts.append(d) } else if let c = caption { parts.append(c) }
        if let f = freshness { parts.append(f) }
        return parts.joined(separator: ", ")
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.pulse(size: 12, weight: .bold))
                    .foregroundColor(color)
                Text(label)
                    .font(.pulse(size: 13, weight: .semibold))
                    .foregroundColor(Pulse.textSecondary)
                    .lineLimit(1)
                Spacer(minLength: 4)
                if let f = freshness {
                    HStack(spacing: 3) {
                        if freshnessIsLive {
                            Circle().fill(Pulse.positive).frame(width: 6, height: 6)
                        } else if showsClock {
                            Image(systemName: "clock").font(.pulse(size: 10, weight: .semibold))
                        }
                        Text(f)
                            .font(.pulse(size: 12, weight: .medium))
                            .lineLimit(1)
                    }
                    .foregroundColor(freshnessIsLive ? Pulse.positive : Pulse.textSecondary)
                }
            }

            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(value ?? "—")
                    .font(.pulse(size: 30, weight: .bold, design: .rounded))
                    .foregroundColor(Pulse.textPrimary)
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                if value != nil, !unit.isEmpty {
                    Text(unit)
                        .font(.pulse(size: 13, weight: .medium))
                        .foregroundColor(Pulse.textSecondary)
                }
            }

            if value == nil {
                Text("No data yet")
                    .font(.pulse(size: 12, weight: .medium))
                    .foregroundColor(Pulse.textSecondary)
            } else if let d = delta {
                HStack(spacing: 4) {
                    Image(systemName: d.trend == .up ? "arrow.up" : (d.trend == .down ? "arrow.down" : "equal"))
                        .font(.pulse(size: 11, weight: .bold))
                    Text(d.text)
                        .font(.pulse(size: 12, weight: .semibold))
                        .lineLimit(2)
                        .minimumScaleFactor(0.85)
                }
                .foregroundColor(deltaColor)
            } else if let c = caption {
                Text(c)
                    .font(.pulse(size: 12, weight: .medium))
                    .foregroundColor(Pulse.textSecondary)
                    .lineLimit(2)
            } else if let s = series, s.baseline == nil {
                Text("Building your baseline")
                    .font(.pulse(size: 12, weight: .medium))
                    .foregroundColor(Pulse.textSecondary)
            }
        }
    }
}
