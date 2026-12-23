import SwiftUI
import SwiftData

// MARK: - Nə vaxt məşq edirsən (G1, option B, 23 Dec)
//
// One hero line ("Usually: Wednesday · 18–20"), day bars with the count on each,
// and a 05:00 → 23:00 band with the count in each time slot.
// Counts come from TrainingWhenStats: completed gym workouts only (GymWeek.isGym), the
// same rule as the "All 59" count in the "How you train" sheet, so the numbers agree.
// Pass `sessions` to respect a workout-type filter; without it the card counts every
// completed workout of the active profile (old callers keep working unchanged).

struct TrainingFrequencyCard: View {

    /// Already filtered sessions (e.g. the "How you train" type filter). nil = fetch all.
    var sessions: [TrainingSession]? = nil

    @Environment(\.modelContext) private var modelContext
    @State private var fetched: [TrainingSession] = []

    private static let dayTint = Pulse.hydration
    private static let timeTint = Color(hex: "A594F9")

    var body: some View {
        let st = TrainingWhenStats(sessions: sessions ?? fetched)
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 8) {
                Image(systemName: "clock.badge.checkmark.fill")
                    .foregroundColor(Self.dayTint)
                Text(verbatim: ProgressC3L10n.t("When you train"))
                    .font(.pulse(size: 16, weight: .semibold))
                    .foregroundColor(Pulse.textPrimary)
                    .lineLimit(1).minimumScaleFactor(0.8)
                Spacer(minLength: 0)
            }

            if st.total < 3 {
                Text(verbatim: DeepL10n.t("Complete a few more sessions to see your training patterns.",
                                          az: "Vərdişini görmək üçün daha bir neçə məşq et.",
                                          tr: "Düzenini görmek için birkaç antrenman daha yap.",
                                          ru: "Сделай ещё несколько тренировок, чтобы увидеть свой ритм."))
                    .font(.pulse(size: 13))
                    .foregroundColor(Pulse.textTertiary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
            } else {
                hero(st)
                sectionLabel(DeepL10n.t("Days", az: "Günlər", tr: "Günler", ru: "Дни"),
                             DeepL10n.t("workouts", az: "məşq sayı", tr: "antrenman sayısı", ru: "тренировок"))
                dayBars(st)
                sectionLabel(DeepL10n.t("During the day", az: "Gün ərzində", tr: "Gün içinde", ru: "В течение дня"),
                             "05:00 → 23:00")
                timeBand(st)
            }
        }
        .payaCard(padding: 14)
        .onAppear { if sessions == nil { loadData() } }
    }

    // MARK: Hero

    private func hero(_ st: TrainingWhenStats) -> some View {
        let day = st.topDay.map { ProgressC3L10n.weekdayFull[$0] } ?? "—"
        let time = st.topHour.map { Self.slotText($0) } ?? "—"
        return VStack(alignment: .leading, spacing: 3) {
            Text(verbatim: DeepL10n.t("Usually", az: "Adətən", tr: "Genelde", ru: "Обычно"))
                .font(.pulse(size: 13))
                .foregroundColor(Pulse.textSecondary)
            Text(verbatim: "\(day) · \(time)")
                .font(.pulse(size: 24, weight: .bold))
                .foregroundColor(Pulse.textPrimary)
                .lineLimit(1).minimumScaleFactor(0.6)
            Text(verbatim: DeepL10n.t("of \(st.total) workouts", az: "\(st.total) məşqdən",
                                      tr: "\(st.total) antrenmandan", ru: "из \(st.total) тренировок"))
                .font(.pulse(size: 13))
                .foregroundColor(Pulse.textTertiary)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Pulse.surfaceElevatedFallback))
        .accessibilityElement(children: .combine)
    }

    private func sectionLabel(_ left: String, _ right: String) -> some View {
        HStack {
            Text(verbatim: left)
                .font(.pulse(size: 13, weight: .semibold))
                .foregroundColor(Pulse.textSecondary)
            Spacer(minLength: 8)
            Text(verbatim: right)
                .font(.pulse(size: 12))
                .foregroundColor(Pulse.textTertiary)
                .monospacedDigit()
        }
    }

    // MARK: Day bars (label | bar | count, one row per weekday, top day highlighted)

    private func dayBars(_ st: TrainingWhenStats) -> some View {
        let mx = max(1, st.byDay.max() ?? 1)
        let labels = ProgressC3L10n.weekdayChip
        return VStack(spacing: 6) {
            ForEach(0..<7, id: \.self) { i in
                dayRow(label: labels[i], full: ProgressC3L10n.weekdayFull[i], value: st.byDay[i], max: mx, on: i == st.topDay)
            }
        }
    }

    private func dayRow(label: String, full: String, value v: Int, max mx: Int, on: Bool) -> some View {
        HStack(spacing: 8) {
            Text(verbatim: label)
                .font(.pulse(size: 13, weight: on ? .semibold : .regular))
                .foregroundColor(on ? Pulse.textPrimary : Pulse.textSecondary)
                .lineLimit(1).minimumScaleFactor(0.7)
                .frame(width: 40, alignment: .leading)
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.06))
                    Capsule()
                        .fill(Self.dayTint.opacity(on ? 1 : 0.45))
                        .frame(width: v == 0 ? 0 : Swift.max(6, geo.size.width * CGFloat(v) / CGFloat(mx)))
                }
            }
            .frame(height: 14)
            Text(verbatim: "\(v)")
                .font(.pulse(size: 13, weight: .bold))
                .foregroundColor(on ? Pulse.textPrimary : Pulse.textSecondary)
                .monospacedDigit()
                .frame(width: 30, alignment: .trailing)
        }
        .frame(height: 20)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: "\(full): \(v)"))
    }

    // MARK: Time band (05:00 → 23:00, slot width = its hours, shade = its count)

    private func timeBand(_ st: TrainingWhenStats) -> some View {
        let bounds = TrainingWhenStats.bucketBounds
        let mx = max(1, st.byHour.max() ?? 1)
        let ticks = [5, 8, 12, 16, 20, 23]
        return VStack(spacing: 4) {
            GeometryReader { geo in
                let unit = geo.size.width / 18
                ZStack(alignment: .topLeading) {
                    ForEach(bounds.indices, id: \.self) { i in
                        slot(i, value: st.byHour[i], max: mx, on: i == st.topHour, unit: unit)
                    }
                }
            }
            .frame(height: 40)
            GeometryReader { geo in
                let unit = geo.size.width / 18
                ZStack(alignment: .topLeading) {
                    ForEach(ticks, id: \.self) { t in
                        Text(verbatim: String(format: "%02d", t))
                            .font(.pulse(size: 11))
                            .foregroundColor(Pulse.textTertiary)
                            .monospacedDigit()
                            .fixedSize()
                            .frame(width: 24, alignment: t == 5 ? .leading : (t == 23 ? .trailing : .center))
                            .offset(x: t == 5 ? 0 : (t == 23 ? geo.size.width - 24 : CGFloat(t - 5) * unit - 12))
                    }
                }
            }
            .frame(height: 14)
            .accessibilityHidden(true)
        }
    }

    private func slot(_ i: Int, value v: Int, max mx: Int, on: Bool, unit: CGFloat) -> some View {
        let a = TrainingWhenStats.bucketBounds[i].0
        let b = min(23, TrainingWhenStats.bucketBounds[i].1)
        return RoundedRectangle(cornerRadius: 7, style: .continuous)
            .fill(Self.timeTint.opacity(0.15 + 0.85 * Double(v) / Double(mx)))
            .overlay(
                Text(verbatim: "\(v)")
                    .font(.pulse(size: 13, weight: .bold))
                    .foregroundColor(on ? Pulse.onFill : Pulse.textPrimary)
                    .monospacedDigit()
                    .lineLimit(1).minimumScaleFactor(0.6)
            )
            .frame(width: Swift.max(4, CGFloat(b - a) * unit - 2), height: 40)
            .offset(x: CGFloat(a - 5) * unit)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: "\(Self.slotText(i)): \(v)"))
    }

    /// "18–20"; the last slot reads "20–23" in full (never "20-…").
    static func slotText(_ i: Int) -> String {
        let b = TrainingWhenStats.bucketBounds[i]
        return "\(b.0)–\(min(23, b.1))"
    }

    // MARK: Data (only when no sessions were passed in)

    private func loadData() {
        let pid = ActiveProfile.id
        let descriptor = FetchDescriptor<TrainingSession>(
            predicate: #Predicate<TrainingSession> { $0.isCompleted && $0.profileId == pid },
            sortBy: [SortDescriptor(\.date, order: .reverse)]
        )
        fetched = (try? modelContext.fetch(descriptor)) ?? []
    }
}
