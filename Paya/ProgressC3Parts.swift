import SwiftUI

// MARK: - İrəliləyiş C3 · Tarixçə building blocks

enum ProgressC3Sheet: String, Identifiable {
    case totals, week, volume, body, consistency, howYouTrain, share, when
    var id: String { rawValue }
}

/// One number tile (C3: "38 məşq", "9 həftə seriya", "118k kq həcm", "Çəki ↓2,0 kq", "Ümumi 79").
struct ProgressC3Tile: View {
    let title: String
    let value: String
    let icon: String?
    let tint: Color
    var center = false
    let action: () -> Void

    var body: some View {
        Button { Haptics.select(); action() } label: {
            VStack(alignment: center ? .center : .leading, spacing: 4) {
                if !center {
                    Text(verbatim: title.uppercased()).font(.pulse(size: 13, weight: .semibold)).foregroundColor(Pulse.textSecondary)
                }
                HStack(spacing: 4) {
                    if let icon { Image(systemName: icon).font(.pulse(size: 18, weight: .bold)) }
                    Text(verbatim: value).font(.pulse(size: 26, weight: .heavy, design: .rounded)).monospacedDigit()
                        .lineLimit(1).minimumScaleFactor(0.6)
                }
                .foregroundColor(tint)
                if center {
                    Text(verbatim: title).font(.pulse(size: 13)).foregroundColor(Pulse.textSecondary).lineLimit(1).minimumScaleFactor(0.8)
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, minHeight: 88, alignment: center ? .center : .leading)
            .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Pulse.surfaceFallback))
        }
        .buttonStyle(PulsePress())
    }
}

/// "Həftəlik həcm 34k kq · keçən həftə": 12 weekly bars (Monday start), this week in orange,
/// labels every 3rd bar as a date so they never overlap. Tap → weekly trends.
struct WeeklyVolumeBarsCard: View {
    let sessions: [TrainingSession]
    let action: () -> Void

    private struct Week: Identifiable { let id: Date; let kg: Double }

    private var weeks: [Week] {
        let cal = GymWeek.calendar
        var byWeek: [Date: Double] = [:]
        for s in sessions where GymWeek.isGym(s) {
            var v = 0.0
            for ex in s.exercises {
                for set in ex.sets where set.isCompleted && !set.isWarmUp && set.weightKg > 0 {
                    if SetOutlierGuard.implausible(weightKg: set.weightKg, exerciseName: ex.exerciseName) { continue }
                    v += set.weightKg * Double(set.reps)
                }
            }
            byWeek[GymWeek.start(of: s.date), default: 0] += v
        }
        let now = GymWeek.start()
        return (0..<12).reversed().compactMap { i in
            guard let w = cal.date(byAdding: .weekOfYear, value: -i, to: now) else { return nil }
            return Week(id: w, kg: byWeek[w] ?? 0)
        }
    }

    private func compact(_ v: Double) -> String {
        v >= 1000 ? String(format: "%.0fk", v / 1000) : String(Int(v))
    }

    private func label(_ d: Date) -> String {
        let lang = UserDefaults.standard.string(forKey: "paya_language") ?? "system"
        let loc = lang == "system" ? Locale.autoupdatingCurrent : Locale(identifier: lang)
        return d.formatted(Date.FormatStyle(locale: loc).day().month(.abbreviated))
    }

    var body: some View {
        let ws = weeks
        let top = max(1, ws.map(\.kg).max() ?? 1)
        // Early in the week, this week's bar is small: the headline is last week (named so).
        let lastWeek = ws.count >= 2 ? ws[ws.count - 2].kg : 0
        Button { Haptics.select(); action() } label: {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(verbatim: Tr.t("Weekly volume").uppercased()).font(.pulse(size: 13, weight: .semibold)).foregroundColor(Pulse.textSecondary)
                        HStack(alignment: .firstTextBaseline, spacing: 4) {
                            Text(verbatim: compact(lastWeek)).font(.pulse(size: 28, weight: .heavy, design: .rounded)).monospacedDigit()
                                .foregroundColor(Pulse.textPrimary)
                            Text(Tr.t("kg")).font(.pulse(size: 14)).foregroundColor(Pulse.textSecondary)
                        }
                    }
                    Spacer()
                    Text(Tr.t("last week")).font(.pulse(size: 13)).foregroundColor(Pulse.textSecondary)
                }
                HStack(alignment: .bottom, spacing: 5) {
                    ForEach(Array(ws.enumerated()), id: \.element.id) { i, w in
                        VStack(spacing: 4) {
                            RoundedRectangle(cornerRadius: 4)
                                .fill(i == ws.count - 1 ? Color(hex: "FF7A45") : Color(hex: "2E3A52"))
                                .frame(height: max(4, 90 * w.kg / top))
                        }
                        .frame(maxWidth: .infinity, maxHeight: 90, alignment: .bottom)
                    }
                }
                HStack(spacing: 5) {
                    ForEach(Array(ws.enumerated()), id: \.element.id) { i, w in
                        Text(verbatim: (i % 3 == 2) ? label(w.id) : "")
                            .font(.pulse(size: 13)).foregroundColor(Pulse.textTertiary)
                            .lineLimit(1).fixedSize()
                            .frame(maxWidth: .infinity)
                    }
                }
            }
            .padding(16)
            .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(Pulse.surfaceFallback))
            .contentShape(Rectangle())
        }
        .buttonStyle(PulsePress())
    }
}

/// Yük (C3): his own render, front and back, lit by this week's sets per muscle, with set-count chips.
struct WeekBodyLoadCard: View {
    let sessions: [TrainingSession]
    @State private var showSheet = false

    private var counts: [TrainMuscleCount] {
        let start = GymWeek.start()
        var out: MuscleWork.Weights = [:]
        for s in sessions where GymWeek.isGym(s) && s.date >= start {
            for (r, v) in MuscleWork.sets(for: s) { out[r, default: 0] += v }
        }
        return out.filter { $0.value >= 0.5 }
            .sorted { $0.value > $1.value }
            .map { TrainMuscleCount(region: $0.key, sets: Int($0.value.rounded())) }
    }

    private func paint(_ c: [TrainMuscleCount]) -> (colors: [BodyRegion: Color], levels: [BodyRegion: Double]) {
        let top = Double(max(1, c.first?.sets ?? 1))
        var colors: [BodyRegion: Color] = [:]
        var levels: [BodyRegion: Double] = [:]
        for x in c { colors[x.region] = HomeBodyHero.protoRed; levels[x.region] = max(0.4, Double(x.sets) / top) }
        return (colors, levels)
    }

    var body: some View {
        let c = counts
        let painted = paint(c)
        let colors = painted.colors, levels = painted.levels
        return VStack(alignment: .leading, spacing: 12) {
            Text(verbatim: Tr.t("This week").uppercased()).font(.pulse(size: 13, weight: .semibold)).foregroundColor(Pulse.textSecondary)
            Button { showSheet = true } label: {
                HStack(spacing: 4) {
                    BodyFigure(isFront: true, regionColors: colors, fillOpacity: 0.9, height: 230, art: .own, regionLevels: levels)
                    BodyFigure(isFront: false, regionColors: colors, fillOpacity: 0.9, height: 230, art: .own, regionLevels: levels)
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(Tr.t("Muscles this week")))
            if c.isEmpty {
                Text(Tr.t("No workouts this week yet")).font(.pulse(size: 14)).foregroundColor(Pulse.textSecondary)
            } else {
                TrainMuscleChips(counts: c, color: Pulse.energyText) { showSheet = true }
            }
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(Pulse.surfaceFallback))
        .sheet(isPresented: $showSheet) {
            NutritionCardSheet(title: Tr.t("Muscles this week")) {
                WeeklyBodyMapCard(sessions: sessions)
                MuscleRecoveryInsightCard(sessions: sessions)
            }
        }
    }
}
