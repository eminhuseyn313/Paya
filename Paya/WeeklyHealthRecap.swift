import SwiftUI

/// "My week" share card: plain words, own numbers only. Opened from the Health tab.
struct WeeklyHealthRecapView: View {
    @Environment(\.dismiss) private var dismiss
    let history: [DailySummary]
    let workouts: Int

    private var week: [DailySummary] {
        let from = Calendar.current.date(byAdding: .day, value: -7, to: Date()) ?? Date()
        return history.filter { $0.date >= from }
    }
    private var prev: [DailySummary] {
        let to = Calendar.current.date(byAdding: .day, value: -7, to: Date()) ?? Date()
        let from = Calendar.current.date(byAdding: .day, value: -14, to: Date()) ?? Date()
        return history.filter { $0.date >= from && $0.date < to }
    }
    private func avg(_ xs: [Double]) -> Double? { xs.isEmpty ? nil : xs.reduce(0, +) / Double(xs.count) }

    private var sleepAvg: Double? { avg(week.compactMap { $0.sleepHours }) }
    private var bestNight: DailySummary? { week.filter { $0.sleepHours != nil }.max { ($0.sleepHours ?? 0) < ($1.sleepHours ?? 0) } }
    /// "better / same / lower" in words, never "+6%".
    private var heartRecoveryWord: String? {
        guard let a = avg(week.compactMap { $0.hrv }), let b = avg(prev.compactMap { $0.hrv }), b > 0 else { return nil }
        let r = a / b
        return r > 1.05 ? Tr.t("better") : (r < 0.95 ? Tr.t("lower") : Tr.t("about the same"))
    }

    private var card: AnyView {
        scCard(Tr.t("My week"), bg: scBG([Color(hex: "1B1F2A"), SC.ink])) {
            VStack(alignment: .leading, spacing: 14) {
                Spacer()
                Text(Tr.t("MY WEEK")).font(SC.mono(13)).foregroundColor(SC.lime)
                if let s = sleepAvg {
                    stat(DurationText.hm(s), Tr.t("average sleep a night"))
                }
                if let w = heartRecoveryWord {
                    stat(w, Tr.t("heart recovery vs last week"))
                }
                stat("\(workouts)", Tr.t("workouts"))
                if let b = bestNight, let h = b.sleepHours {
                    Text(Tr.f("Best night: %@ on %@", DurationText.hm(h), b.date.formatted(.dateTime.weekday(.wide))))
                        .font(SC.body(14)).foregroundColor(.white.opacity(0.8))
                }
                Spacer()
            }.frame(maxWidth: .infinity, alignment: .leading)
        }
    }
    private func stat(_ big: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(big).font(SC.big(40)).foregroundColor(.white)
            Text(label).font(SC.body(14)).foregroundColor(.white.opacity(0.75))
        }
    }

    @MainActor private func render() -> UIImage? {
        let r = ImageRenderer(content: card.frame(width: 360, height: 640))
        r.scale = 3
        return r.uiImage
    }

    var body: some View {
        VStack(spacing: 14) {
            HStack {
                Text(Tr.t("My week")).font(.pulse(size: 17, weight: .bold)).foregroundColor(Pulse.textPrimary)
                Spacer()
                Button(Tr.t("Done")) { dismiss() }.frame(minHeight: 44)
            }
            card.frame(width: 360, height: 640).scaleEffect(0.62).frame(width: 360 * 0.62, height: 640 * 0.62)
                .clipShape(RoundedRectangle(cornerRadius: 14))
            if let img = render() {
                ShareLink(item: ShareCardPNG(image: img), preview: SharePreview(Tr.t("My week"), image: Image(uiImage: img))) {
                    Label(Tr.t("Share my week"), systemImage: "square.and.arrow.up")
                        .font(.pulse(size: 16, weight: .bold)).foregroundColor(Pulse.onFill)
                        .frame(maxWidth: .infinity, minHeight: 50).background(Pulse.ai)
                        .clipShape(RoundedRectangle(cornerRadius: 14))
                }
            }
            Spacer(minLength: 0)
        }
        .padding(16)
        .background(Pulse.canvasFallback.ignoresSafeArea())
    }
}
