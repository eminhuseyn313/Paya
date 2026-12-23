import SwiftUI

// MARK: - Backlog wave 3 · 4A: fatigue over time, body map with week buttons
//
// The same front + back body render as "This week", but you can step back through the last
// 4 weeks (−3, −2, −1, Now). Each muscle is coloured by that week's sets compared with its
// own 8-week average: green = fresh (light week), amber = recovering (normal), red = tired
// (well above normal). Builds on MuscleWork.sets and BodyFigure; the existing cards stay.

struct FatigueWeeksCard: View {
    let sessions: [TrainingSession]

    @State private var week = 3        // 0 = 3 weeks ago … 3 = this week

    enum Level { case fresh, recovering, tired
        var color: Color {
            switch self {
            case .fresh: return Color(hex: "4ADE80")
            case .recovering: return Color(hex: "FBBF24")
            case .tired: return Color(hex: "F87171")
            }
        }
    }

    /// Sets per muscle for each of the last 8 weeks (index 7 = this week).
    private var weekly: [MuscleWork.Weights] {
        let cal = GymWeek.calendar
        let now = GymWeek.start()
        var out = Array(repeating: MuscleWork.Weights(), count: 8)
        for s in sessions where GymWeek.isGym(s) {
            let ws = GymWeek.start(of: s.date)
            guard let diff = cal.dateComponents([.weekOfYear], from: ws, to: now).weekOfYear, (0..<8).contains(diff) else { continue }
            for (r, v) in MuscleWork.sets(for: s) { out[7 - diff][r, default: 0] += v }
        }
        return out
    }

    private func levels(_ w: [MuscleWork.Weights], at i: Int) -> [BodyRegion: Level] {
        var out: [BodyRegion: Level] = [:]
        // Average only over the weeks since your first gym week in this window, so someone who
        // started 3 weeks ago isn't compared against 5 empty weeks (that made every muscle "tired").
        guard let first = w.firstIndex(where: { !$0.isEmpty }) else { return out }
        let active = w.count - first
        guard active >= 2, i >= first else { return out }   // one week alone, or a week before you started: no colour
        for r in BodyRegion.allCases {
            let avg = w[first...].reduce(0) { $0 + ($1[r] ?? 0) } / Double(active)
            guard avg >= 0.5 else { continue }            // never trained: no colour
            let ratio = (w[i][r] ?? 0) / avg
            out[r] = ratio > 1.25 ? .tired : ratio >= 0.75 ? .recovering : .fresh
        }
        return out
    }

    var body: some View {
        let w = weekly
        let lv = levels(w, at: 4 + week)
        let colors = lv.mapValues(\.color)
        VStack(spacing: 12) {
            HStack {
                Text(W3.t("Fatigue over time").uppercased())
                    .font(.pulse(size: 13, weight: .semibold))
                    .foregroundColor(Pulse.textSecondary)
                Spacer()
                Text(verbatim: weekLabel)
                    .font(.pulse(size: 14, weight: .semibold))
                    .foregroundColor(Pulse.textPrimary)
            }
            HStack(spacing: 4) {
                BodyFigure(isFront: true, regionColors: colors, fillOpacity: 0.9, height: 220, art: .own)
                BodyFigure(isFront: false, regionColors: colors, fillOpacity: 0.9, height: 220, art: .own)
            }
            .frame(maxWidth: .infinity)
            .animation(.easeInOut(duration: 0.25), value: week)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: accessibility(lv)))

            Picker("", selection: $week) {
                Text(verbatim: "−3").tag(0)
                Text(verbatim: "−2").tag(1)
                Text(verbatim: "−1").tag(2)
                Text(W3.t("Now")).tag(3)
            }
            .pickerStyle(.segmented)
            .frame(minHeight: 44)
            .onChange(of: week) { _, _ in Haptics.light() }

            HStack(spacing: 14) {
                legend(.fresh, W3.t("fresh"))
                legend(.recovering, W3.t("recovering"))
                legend(.tired, W3.t("tired"))
            }
            if lv.isEmpty {
                Text(W3.t("Train a few weeks to see this"))
                    .font(.pulse(size: 13))
                    .foregroundColor(Pulse.textSecondary)
            }
        }
        .pulseSurface(radius: 24, padding: 16)
    }

    private var weekLabel: String {
        switch week {
        case 3: return W3.t("This week")
        case 2: return W3.t("Last week")
        default: return W3.f("%lld weeks ago", 3 - week)
        }
    }

    private func legend(_ l: Level, _ text: String) -> some View {
        HStack(spacing: 5) {
            Circle().fill(l.color).frame(width: 10, height: 10)
            Text(verbatim: text).font(.pulse(size: 13)).foregroundColor(Pulse.textSecondary)
        }
    }

    private func accessibility(_ lv: [BodyRegion: Level]) -> String {
        let tired = lv.filter { $0.value == .tired }.map { Tr.t($0.key.displayName) }
        return weekLabel + (tired.isEmpty ? "" : ": " + W3.t("tired") + " " + tired.joined(separator: ", "))
    }
}
