import SwiftUI
import SwiftData

// MARK: - Month story: 5 share slides built from the user's own numbers

struct MonthStoryData {
    var monthStart: Date
    var title: String
    var workouts = 0
    var activeDays = 0
    var daysInMonth = 30
    var tonnageKg = 0.0
    var lastMonthWorkouts = 0
    var dayVolume: [Int: Double] = [:]        // day of month -> kg lifted
    var longestStreak = 0
    var streakDays: Set<Int> = []
    var topPR: (name: String, kg: Double, gain: Double?)? = nil
    var muscleSets: [(name: String, sets: Int)] = []

    init(sessions: [TrainingSession], monthStart: Date) {
        let cal = Calendar.current
        self.monthStart = monthStart
        self.title = monthStart.formatted(.dateTime.month(.wide).year())
        let end = cal.date(byAdding: .month, value: 1, to: monthStart) ?? monthStart
        let prevStart = cal.date(byAdding: .month, value: -1, to: monthStart) ?? monthStart
        daysInMonth = cal.range(of: .day, in: .month, for: monthStart)?.count ?? 30
        let done = sessions.filter { $0.isCompleted }
        let mine = done.filter { $0.date >= monthStart && $0.date < end }
        workouts = mine.count
        lastMonthWorkouts = done.filter { $0.date >= prevStart && $0.date < monthStart }.count
        activeDays = Set(mine.map { cal.startOfDay(for: $0.date) }).count

        var muscles: [String: Int] = [:]
        for s in mine {
            let day = cal.component(.day, from: s.date)
            for ex in s.exercises {
                let sets = ex.sets.filter { $0.isCompleted && !$0.isWarmUp }
                let v = sets.reduce(0.0) { $0 + $1.volumeKg }
                dayVolume[day, default: 0] += v
                tonnageKg += v
                if !ex.muscleGroup.isEmpty && !sets.isEmpty { muscles[ex.muscleGroup, default: 0] += sets.count }
            }
        }
        muscleSets = muscles.sorted { $0.value > $1.value }.prefix(5).map { ($0.key, $0.value) }

        // Longest run of consecutive training days inside this month.
        let days = Set(mine.map { cal.component(.day, from: $0.date) })
        var best: [Int] = [], cur: [Int] = []
        for d in 1...max(1, daysInMonth) {
            if days.contains(d) { cur.append(d); if cur.count > best.count { best = cur } } else { cur = [] }
        }
        longestStreak = best.count
        streakDays = best.count > 1 ? Set(best) : []

        // Strongest moment: heaviest single set of the month, and how much it beat the earlier best.
        var top: (String, Double)? = nil
        // Earlier best per lift, so a typo (353 kg for 35.3) is never the "strongest moment".
        var earlierBest: [String: Double] = [:]
        for s in done where s.date < monthStart { for ex in s.exercises {
            for st in ex.sets where st.isCompleted && !st.isWarmUp { earlierBest[ex.exerciseName] = max(earlierBest[ex.exerciseName] ?? 0, st.weightKg) }
        } }
        for s in mine { for ex in s.exercises { for st in ex.sets where st.isCompleted && !st.isWarmUp && st.weightKg > 0 {
            if SetOutlierGuard.check(weightKg: st.weightKg, exerciseName: ex.exerciseName, previousBestKg: earlierBest[ex.exerciseName]) != nil { continue }
            if top == nil || st.weightKg > top!.1 { top = (ex.exerciseName, st.weightKg) }
        } } }
        if let top {
            var prev = 0.0
            for s in done where s.date < monthStart { for ex in s.exercises where ex.exerciseName == top.0 {
                for st in ex.sets where st.isCompleted && !st.isWarmUp { prev = max(prev, st.weightKg) }
            } }
            topPR = (top.0, top.1, prev > 0 && top.1 > prev ? top.1 - prev : nil)
        }
    }

    var hasData: Bool { workouts > 0 }

    /// Honest rarity: compares this month with the user's OWN other months only.
    static func rarity(sessions: [TrainingSession], monthStart: Date) -> (label: String, emoji: String) {
        let cal = Calendar.current
        var perMonth: [Date: Set<Date>] = [:]
        for s in sessions where s.isCompleted {
            let m = cal.date(from: cal.dateComponents([.year, .month], from: s.date)) ?? s.date
            perMonth[m, default: []].insert(cal.startOfDay(for: s.date))
        }
        let mine = perMonth[monthStart]?.count ?? 0
        let others = perMonth.filter { $0.key != monthStart }.map { $0.value.count }
        guard mine > 0 else { return (Tr.t("Common"), "🥉") }
        let better = others.filter { $0 > mine }.count
        let total = others.count + 1
        if !others.isEmpty, better == 0, mine > (others.max() ?? 0) { return (Tr.t("Legendary: your best month so far"), "🏆") }
        if total >= 3, better <= max(0, total / 3 - 1) { return (Tr.f("Rare: your #%lld of %lld months", better + 1, total), "🥇") }
        return (Tr.t("Common"), "🥉")
    }

    /// Fun, honest comparison: real typical weights, rounded.
    var comparison: String? {
        let items: [(Double, String)] = [(12000, "a city bus"), (6000, "an elephant"), (1500, "a small car"), (300, "a grand piano"), (80, "a person")]
        for (kg, name) in items where tonnageKg >= kg {
            let n = Int(tonnageKg / kg)
            return Tr.f("About %lld × %@", n, Tr.t(name))
        }
        return nil
    }
}

struct MonthStoryView: View {
    let sessions: [TrainingSession]
    let monthStart: Date
    var shareText: String = ""
    @Environment(\.dismiss) private var dismiss
    @State private var page = 0
    @State private var goal: Int
    @State private var images: [Int: UIImage] = [:]

    private let data: MonthStoryData
    private let rarity: (label: String, emoji: String)
    private static let goalKey = "paya_month_goal"

    init(sessions: [TrainingSession], monthStart: Date, shareText: String = "") {
        self.shareText = shareText
        self.sessions = sessions
        self.monthStart = monthStart
        let d = MonthStoryData(sessions: sessions, monthStart: monthStart)
        self.data = d
        self.rarity = MonthStoryData.rarity(sessions: sessions, monthStart: monthStart)
        let saved = UserDefaults.standard.integer(forKey: Self.goalKey)
        _goal = State(initialValue: saved > 0 ? saved : max(8, d.activeDays + 1))
    }

    private func volumeText(_ kg: Double) -> String {
        kg >= 1000 ? String(format: "%.1f t", kg / 1000) : "\(Int(kg)) kg"
    }

    // MARK: Slides (360 x 640 cards, same look as the other share cards)

    private func slide(_ i: Int, transparent: Bool = false) -> AnyView {
        switch i {
        case 0: return cover
        case 1: return calendar
        case 2: return strongest
        case 3: return muscles
        default: return nextMonth
        }
    }

    private var cover: AnyView {
        scCard(Tr.t("Month story"), bg: scBG([Color(hex: "1B1F2A"), SC.ink])) {
            VStack(spacing: 14) {
                Spacer()
                Text(data.title.uppercased()).font(SC.mono(13)).foregroundColor(SC.lime)
                Text("\(data.workouts)").font(SC.big(120)).foregroundColor(.white)
                Text(Tr.t("workouts")).font(SC.body(20)).foregroundColor(.white.opacity(0.85))
                Text(Tr.f("%lld active days", data.activeDays)).font(SC.mono(13)).foregroundColor(.white.opacity(0.7))
                if data.tonnageKg > 0 {
                    Text(Tr.f("%@ lifted", volumeText(data.tonnageKg))).font(SC.big(30)).foregroundColor(SC.lime)
                }
                if let c = data.comparison { Text(c).font(SC.body(14)).foregroundColor(.white.opacity(0.7)) }
                Text("\(rarity.emoji) \(rarity.label)").font(SC.mono(13)).foregroundColor(SC.ink)
                    .padding(.horizontal, 14).padding(.vertical, 8).background(SC.lime).clipShape(Capsule())
                Spacer()
            }.frame(maxWidth: .infinity)
        }
    }

    private var calendar: AnyView {
        let maxV = max(1, data.dayVolume.values.max() ?? 1)
        return scCard(Tr.t("Month story"), bg: scBG(SC.ink)) {
            VStack(spacing: 14) {
                Spacer()
                Text(data.title.uppercased()).font(SC.mono(13)).foregroundColor(SC.lime)
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 7), spacing: 6) {
                    ForEach(1...max(28, data.daysInMonth), id: \.self) { day in
                        let v = data.dayVolume[day]
                        let trained = data.dayVolume.keys.contains(day)
                        RoundedRectangle(cornerRadius: 6)
                            .fill(trained ? SC.lime.opacity(0.35 + 0.65 * min(1, (v ?? 0) / maxV)) : Color.white.opacity(0.08))
                            .frame(height: 34)
                            .overlay(RoundedRectangle(cornerRadius: 6).stroke(data.streakDays.contains(day) ? SC.coral : .clear, lineWidth: 2))
                            .overlay(Text("\(day)").font(SC.mono(11)).foregroundColor(trained ? SC.ink : .white.opacity(0.4)))
                    }
                }
                if data.longestStreak > 1 {
                    Text(Tr.f("Longest run: %@ days", "\(data.longestStreak)")).font(SC.mono(12)).foregroundColor(SC.coral)
                }
                Text(Tr.f("%lld active days", data.activeDays)).font(SC.big(28)).foregroundColor(.white)
                Spacer()
            }
        }
    }

    private var strongest: AnyView {
        scCard(Tr.t("Month story"), bg: scBG([Color(hex: "5B3FD1"), SC.ink])) {
            VStack(spacing: 12) {
                Spacer()
                Text(Tr.t("STRONGEST MOMENT")).font(SC.mono(13)).foregroundColor(SC.lime)
                if let pr = data.topPR {
                    Text(Tr.exercise(pr.name)).font(SC.body(20)).foregroundColor(.white).multilineTextAlignment(.center)
                    Text(String(format: "%g kg", pr.kg)).font(SC.big(80)).foregroundColor(.white)
                    if let g = pr.gain {
                        Text(Tr.f("+%@ kg more than before", String(format: "%g", g))).font(SC.mono(13)).foregroundColor(SC.lime)
                    }
                } else {
                    Text(Tr.t("Log weights to see your strongest moment")).font(SC.body(16)).foregroundColor(.white.opacity(0.8))
                        .multilineTextAlignment(.center)
                }
                Spacer()
            }.frame(maxWidth: .infinity)
        }
    }

    private var muscles: AnyView {
        let top = max(1, data.muscleSets.first?.sets ?? 1)
        return scCard(Tr.t("Month story"), dark: false, bg: scBG(SC.paper)) {
            VStack(alignment: .leading, spacing: 12) {
                Spacer()
                Text(Tr.t("MUSCLES THIS MONTH")).font(SC.mono(13)).foregroundColor(SC.ink.opacity(0.7))
                ForEach(Array(data.muscleSets.enumerated()), id: \.offset) { _, m in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(LibraryText.value(m.name)).font(SC.body(15)).foregroundColor(SC.ink)
                            Spacer()
                            Text(Tr.f("%lld sets", m.sets)).font(SC.mono(12)).foregroundColor(SC.ink.opacity(0.7))
                        }
                        GeometryReader { g in
                            Capsule().fill(SC.ink.opacity(0.08))
                                .overlay(alignment: .leading) {
                                    Capsule().fill(SC.ink).frame(width: g.size.width * CGFloat(m.sets) / CGFloat(top))
                                }
                        }.frame(height: 10)
                    }
                }
                Spacer()
            }
        }
    }

    private var nextMonth: AnyView {
        scCard(Tr.t("Month story"), bg: scBG([SC.coral.opacity(0.9), SC.ink])) {
            VStack(spacing: 12) {
                Spacer()
                Text(Tr.t("NEXT MONTH")).font(SC.mono(13)).foregroundColor(.white.opacity(0.85))
                Text("\(goal)").font(SC.big(120)).foregroundColor(.white)
                Text(Tr.t("training days")).font(SC.body(20)).foregroundColor(.white)
                Text(Tr.f("This month: %lld", data.activeDays)).font(SC.mono(13)).foregroundColor(.white.opacity(0.8))
                Spacer()
            }.frame(maxWidth: .infinity)
        }
    }

    // MARK: Rendering

    @MainActor
    private func render(_ i: Int, sticker: Bool = false) -> UIImage? {
        let r = ImageRenderer(content: slide(i).frame(width: 360, height: 640))
        r.scale = 3
        r.isOpaque = !sticker
        return r.uiImage
    }

    @MainActor
    private func refresh() {
        for i in 0..<5 { images[i] = render(i) }
    }

    var body: some View {
        VStack(spacing: 12) {
            HStack {
                Text(Tr.t("Month story")).font(.pulse(size: 17, weight: .bold)).foregroundColor(Pulse.textPrimary)
                Spacer()
                Button(Tr.t("Done")) { dismiss() }.frame(minHeight: 44)
            }
            if !data.hasData {
                Spacer()
                Text(Tr.t("No workouts this month yet")).font(.pulse(size: 15)).foregroundColor(Pulse.textSecondary)
                Spacer()
            } else {
                TabView(selection: $page) {
                    ForEach(0..<5, id: \.self) { i in
                        slide(i).frame(width: 360, height: 640)
                            .scaleEffect(0.62).frame(width: 360 * 0.62, height: 640 * 0.62)
                            .clipShape(RoundedRectangle(cornerRadius: 14))
                            .tag(i)
                    }
                }
                .tabViewStyle(.page)
                .frame(height: 640 * 0.62 + 30)

                if page == 4 {
                    Stepper(Tr.f("Goal: %lld days", goal), value: $goal, in: 1...31)
                        .font(.pulse(size: 15)).frame(minHeight: 44)
                        .onChange(of: goal) { _, v in
                            UserDefaults.standard.set(v, forKey: Self.goalKey)
                            images[4] = render(4)
                        }
                }
                if let img = images[page] ?? render(page) {
                    let file = ShareCardPNG(image: img)
                    ShareLink(item: file, preview: SharePreview(Tr.t("Month story"), image: Image(uiImage: img))) {
                        Label(Tr.t("Share this slide"), systemImage: "square.and.arrow.up")
                            .font(.pulse(size: 16, weight: .bold)).foregroundColor(Pulse.onFill)
                            .frame(maxWidth: .infinity, minHeight: 50).background(Pulse.ai)
                            .clipShape(RoundedRectangle(cornerRadius: 14))
                    }
                    if !shareText.isEmpty {
                        ShareLink(item: shareText) { Text(Tr.t("Share as text")).font(.pulse(size: 14)) }.frame(minHeight: 44)
                    }
                    if InstagramStories.canShare {
                        Button(Tr.t("Instagram Stories")) { InstagramStories.share(img, asSticker: false) }
                            .frame(minHeight: 44)
                    }
                }
            }
        }
        .padding(16)
        .background(Pulse.canvasFallback.ignoresSafeArea())
        .onAppear { refresh() }
    }
}
