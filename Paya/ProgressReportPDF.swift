import SwiftUI
import SwiftData
import Charts
import UIKit

// MARK: - Progress report (shareable A4 PDF)
//
// Data gathering (ProgressReportEngine), the paper-friendly page views and the
// PDF renderer. Pages are SwiftUI views rendered with ImageRenderer straight
// into a CGContext PDF, so Swift Charts stay vector. Light theme, all text
// 9pt or larger on paper. Positive framing, no red. "Estimate, not medical."

// MARK: Range

enum ProgressReportRange: String, CaseIterable, Identifiable {
    case w4 = "4W", w12 = "12W", m6 = "6M", all = "All"
    var id: String { rawValue }
    var label: String { Tr.t(rawValue) }
    /// nil = whole history.
    var days: Int? {
        switch self {
        case .w4: return 28
        case .w12: return 84
        case .m6: return 182
        case .all: return nil
        }
    }
    var phrase: String {
        switch self {
        case .w4: return Tr.t("Last 4 weeks")
        case .w12: return Tr.t("Last 12 weeks")
        case .m6: return Tr.t("Last 6 months")
        case .all: return Tr.t("All time")
        }
    }
}

// MARK: Data

struct ReportPoint: Identifiable {
    let id = UUID()
    let date: Date
    let value: Double
}

struct ReportLift: Identifiable {
    var id: String { name }
    let name: String
    let sessions: Int
    let startE1RM: Double
    let bestE1RM: Double
    var delta: Double { bestE1RM - startE1RM }
}

struct ProgressReportData {
    var profileName = ""
    var rangeLabel = ""
    var start = Date()
    var end = Date()

    var workouts = 0
    var volumeKg = 0.0
    var prs = 0
    var perWeek = 0.0
    var bestStreakWeeks = 0

    var recovery: [ReportPoint] = []
    var sleep: [ReportPoint] = []
    var hrv: [ReportPoint] = []
    var rhr: [ReportPoint] = []
    var weight: [ReportPoint] = []

    var lifts: [ReportLift] = []

    var avgProtein: Double?
    var avgCalories: Double?
    var proteinTarget = 0.0
    var nutritionDays = 0

    var wentWell: [String] = []
    var nextFocus: [String] = []

    static func average(_ pts: [ReportPoint]) -> Double? {
        pts.isEmpty ? nil : pts.map(\.value).reduce(0, +) / Double(pts.count)
    }
}

// MARK: Engine

enum ProgressReportEngine {

    @MainActor
    static func generate(range: ProgressReportRange, profileName: String, proteinTarget: Double, context: ModelContext) async -> ProgressReportData {
        let calendar = Calendar.current
        let now = Date()
        let pid = ActiveProfile.id

        // Sessions (completed, this profile)
        let sessionDescriptor = FetchDescriptor<TrainingSession>(
            predicate: #Predicate<TrainingSession> { $0.profileId == pid && $0.isCompleted == true },
            sortBy: [SortDescriptor(\.date)]
        )
        let allSessions = (try? context.fetch(sessionDescriptor)) ?? []

        let start: Date
        if let d = range.days {
            start = calendar.date(byAdding: .day, value: -d, to: now) ?? now
        } else {
            let first = allSessions.first?.date ?? calendar.date(byAdding: .day, value: -84, to: now) ?? now
            start = min(first, now)
        }
        let sessions = allSessions.filter { $0.date >= start }

        var data = ProgressReportData()
        data.profileName = profileName
        data.rangeLabel = range.phrase
        data.start = start
        data.end = now

        // Key numbers
        data.workouts = sessions.count
        var volume = 0.0
        var prs = 0
        for s in sessions {
            for ex in s.exercises {
                if ex.isPersonalBest { prs += 1 }
                for set in ex.sets where set.isCompleted {
                    volume += set.weightKg * Double(set.reps)
                }
            }
        }
        data.volumeKg = volume
        data.prs = prs
        let spanDays = max(7.0, now.timeIntervalSince(start) / 86_400)
        data.perWeek = Double(sessions.count) / (spanDays / 7.0)
        data.bestStreakWeeks = bestWeekStreak(sessions.map(\.date), calendar: calendar)

        // Top lifts: estimated 1RM, first session in range vs best in range
        data.lifts = topLifts(sessions)

        // Biometrics (HealthKit via the shared store)
        let store = BiometricStore.shared
        let bioDays = min(max(Int(now.timeIntervalSince(start) / 86_400) + 1, 28), 365)
        let oldestLoaded = store.history.map(\.date).min()
        if store.history.isEmpty || (oldestLoaded ?? now) > start.addingTimeInterval(7 * 86_400) {
            await store.loadHistory(daysBack: bioDays)
        }
        let days = store.history.filter { $0.date >= start }.sorted { $0.date < $1.date }

        data.sleep = days.compactMap { d -> ReportPoint? in
            guard let h = d.sleepHours, h > 0, h < 16 else { return nil }
            return ReportPoint(date: d.date, value: h)
        }
        data.hrv = days.compactMap { d -> ReportPoint? in
            guard let v = d.hrv, v > 0 else { return nil }
            return ReportPoint(date: d.date, value: v)
        }
        data.rhr = days.compactMap { d -> ReportPoint? in
            guard let v = d.restingHR, v > 20, v < 200 else { return nil }
            return ReportPoint(date: d.date, value: v)
        }
        data.recovery = recoveryEstimate(days)

        // Body weight (ignore anything outside 20-400 kg)
        let weightDescriptor = FetchDescriptor<BodyWeightLog>(
            predicate: #Predicate<BodyWeightLog> { $0.profileId == pid && $0.date >= start },
            sortBy: [SortDescriptor(\.date)]
        )
        let logged = ((try? context.fetch(weightDescriptor)) ?? [])
            .filter { $0.weightKg >= 20 && $0.weightKg <= 400 }
            .map { ReportPoint(date: $0.date, value: $0.weightKg) }
        if logged.count >= 2 {
            data.weight = logged
        } else {
            let fromWatch = days.compactMap { d -> ReportPoint? in
                guard let w = d.weight, w >= 20, w <= 400 else { return nil }
                return ReportPoint(date: d.date, value: w)
            }
            data.weight = fromWatch.count > logged.count ? fromWatch : logged
        }

        // Nutrition
        let nutritionDescriptor = FetchDescriptor<NutritionLog>(
            predicate: #Predicate<NutritionLog> { $0.profileId == pid && $0.date >= start }
        )
        let nutrition = ((try? context.fetch(nutritionDescriptor)) ?? []).filter { $0.totalCalories > 0 }
        data.nutritionDays = nutrition.count
        data.proteinTarget = proteinTarget
        if !nutrition.isEmpty {
            data.avgProtein = nutrition.map(\.totalProtein).reduce(0, +) / Double(nutrition.count)
            data.avgCalories = nutrition.map(\.totalCalories).reduce(0, +) / Double(nutrition.count)
        }

        buildNarrative(&data)
        return data
    }

    // MARK: helpers

    private static func bestWeekStreak(_ dates: [Date], calendar: Calendar) -> Int {
        let weeks = Set(dates.compactMap { calendar.dateInterval(of: .weekOfYear, for: $0)?.start }).sorted()
        guard !weeks.isEmpty else { return 0 }
        var best = 1
        var run = 1
        for i in 1..<weeks.count {
            let diff = calendar.dateComponents([.weekOfYear], from: weeks[i - 1], to: weeks[i]).weekOfYear ?? 0
            if diff == 1 { run += 1 } else { run = 1 }
            best = max(best, run)
        }
        return best
    }

    private static func topLifts(_ sessions: [TrainingSession]) -> [ReportLift] {
        // name -> [(date, best e1RM that session)]
        var perLift: [String: [(Date, Double)]] = [:]
        for s in sessions {
            for ex in s.exercises {
                var best = 0.0
                for set in ex.sets where set.isCompleted && set.reps >= 1 && set.reps <= 12 && set.weightKg > 0 {
                    best = max(best, ProgressAnalytics.estimatedOneRM(weightKg: set.weightKg, reps: set.reps))
                }
                if best > 0 { perLift[ex.exerciseName, default: []].append((s.date, best)) }
            }
        }
        let lifts = perLift.compactMap { name, entries -> ReportLift? in
            guard entries.count >= 2 else { return nil }
            let sorted = entries.sorted { $0.0 < $1.0 }
            return ReportLift(name: name, sessions: sorted.count,
                              startE1RM: sorted[0].1,
                              bestE1RM: sorted.map(\.1).max() ?? sorted[0].1)
        }
        return Array(lifts.sorted { $0.sessions > $1.sessions }.prefix(5))
    }

    /// Per-day estimate from HRV, resting HR and sleep against the range's own
    /// median. Needs two signals for a day. Not a medical score.
    private static func recoveryEstimate(_ days: [DailySummary]) -> [ReportPoint] {
        func median(_ v: [Double]) -> Double? {
            guard !v.isEmpty else { return nil }
            let s = v.sorted()
            return s[s.count / 2]
        }
        let medHRV = median(days.compactMap(\.hrv).filter { $0 > 0 })
        let medRHR = median(days.compactMap(\.restingHR).filter { $0 > 20 && $0 < 200 })
        var out: [ReportPoint] = []
        for d in days {
            var parts: [Double] = []
            if let h = d.hrv, h > 0, let m = medHRV, m > 0 {
                parts.append(min(100, max(20, 70 + (h / m - 1) * 100)))
            }
            if let r = d.restingHR, r > 20, r < 200, let m = medRHR, m > 0 {
                parts.append(min(100, max(20, 70 - (r / m - 1) * 200)))
            }
            if let s = d.sleepHours, s > 0, s < 16 {
                parts.append(min(100, max(20, s / 7.5 * 85)))
            }
            if parts.count >= 2 {
                out.append(ReportPoint(date: d.date, value: parts.reduce(0, +) / Double(parts.count)))
            }
        }
        return out
    }

    /// Positive framing only. Plain words.
    private static func buildNarrative(_ d: inout ProgressReportData) {
        var good: [String] = []
        var next: [String] = []

        if d.workouts > 0 {
            good.append(Tr.f("You trained %lld times, about %@ a week.", d.workouts, String(format: "%.1f", d.perWeek)))
        }
        if d.prs > 0 {
            good.append(Tr.f("%lld new personal records.", d.prs))
        }
        if let lift = d.lifts.filter({ $0.delta > 0.5 }).max(by: { $0.delta < $1.delta }) {
            good.append(Tr.f("%@ estimated max is up %@ kg.", lift.name, String(format: "%.1f", lift.delta)))
        }
        if d.bestStreakWeeks >= 3 {
            good.append(Tr.f("Your best streak was %lld weeks in a row.", d.bestStreakWeeks))
        }
        if let s = ProgressReportData.average(d.sleep), s >= 7 {
            good.append(Tr.f("Sleep averaged %@ hours. A solid base.", String(format: "%.1f", s)))
        }
        if d.hrv.count >= 6 {
            let mid = d.hrv.count / 2
            let a = d.hrv[..<mid].map(\.value).reduce(0, +) / Double(mid)
            let b = d.hrv[mid...].map(\.value).reduce(0, +) / Double(d.hrv.count - mid)
            if b > a * 1.03 { good.append(Tr.t("Your HRV trend is moving up.")) }
        }
        if let p = d.avgProtein, d.proteinTarget > 0, p >= d.proteinTarget * 0.9 {
            good.append(Tr.f("Protein averaged %lld g, close to your target.", Int(p.rounded())))
        }
        if good.isEmpty {
            good.append(Tr.t("You kept showing up. Every logged day builds your picture."))
        }

        if d.workouts == 0 {
            next.append(Tr.t("One workout starts your trend. Pick an easy one."))
        } else if d.perWeek < 2 {
            next.append(Tr.t("Add one more session a week when you feel ready."))
        }
        if let s = ProgressReportData.average(d.sleep), s < 7 {
            next.append(Tr.t("Protect an earlier night or two. Sleep powers recovery."))
        }
        if let p = d.avgProtein, d.proteinTarget > 0, p < d.proteinTarget * 0.9 {
            next.append(Tr.f("Add one protein-rich meal to reach your %lld g target.", Int(d.proteinTarget.rounded())))
        }
        if d.nutritionDays == 0 {
            next.append(Tr.t("Log your meals for a few days to unlock nutrition trends."))
        }
        if next.isEmpty {
            next.append(Tr.t("Keep the same steady rhythm. Small repeats add up."))
        }

        d.wentWell = Array(good.prefix(4))
        d.nextFocus = Array(next.prefix(3))
    }
}

// MARK: - Paper theme

private enum Paper {
    static let ink = Color(hex: "1B2430")
    static let secondary = Color(hex: "55606E")
    static let faint = Color(hex: "E3E7EC")
    static let tile = Color(hex: "F3F6F9")
    static let teal = Color(hex: "0F8F86")
    static let green = Color(hex: "1E8E4E")
    static let blue = Color(hex: "2B6FD1")
    static let violet = Color(hex: "6B5BD6")
    static let amber = Color(hex: "B86E00")
    static let pageW: CGFloat = 595
    static let pageH: CGFloat = 842
    static let margin: CGFloat = 36
}

private func paperNumber(_ v: Double) -> String {
    Int(v.rounded()).formatted()
}

private func paperDate(_ d: Date) -> String {
    d.formatted(.dateTime.day().month(.abbreviated).year())
}

// MARK: - Page components

private struct PaperSectionTitle: View {
    let text: String
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(text)
                .font(.system(size: 13, weight: .bold))
                .foregroundColor(Paper.ink)
            Rectangle().fill(Paper.faint).frame(height: 1)
        }
    }
}

private struct PaperStat: View {
    let value: String
    let label: String
    let color: Color
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value)
                .font(.system(size: 21, weight: .bold, design: .rounded))
                .foregroundColor(color)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(label)
                .font(.system(size: 9.5, weight: .semibold))
                .foregroundColor(Paper.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Paper.tile)
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }
}

private struct PaperTrend: View {
    let title: String
    let unit: String
    let points: [ReportPoint]
    let color: Color
    let decimals: Int
    var chartHeight: CGFloat = 70

    /// Keep the chart light: at most ~60 points, averaged into buckets.
    private var shown: [ReportPoint] {
        guard points.count > 60 else { return points }
        let size = Int((Double(points.count) / 60.0).rounded(.up))
        var out: [ReportPoint] = []
        var i = 0
        while i < points.count {
            let chunk = Array(points[i..<min(i + size, points.count)])
            let v = chunk.map(\.value).reduce(0, +) / Double(chunk.count)
            out.append(ReportPoint(date: chunk[chunk.count / 2].date, value: v))
            i += size
        }
        return out
    }

    private var avgText: String {
        guard let a = ProgressReportData.average(points) else { return "" }
        return Tr.f("avg %@ %@", String(format: "%.\(decimals)f", a), unit)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline) {
                Text(title)
                    .font(.system(size: 11, weight: .bold))
                    .foregroundColor(Paper.ink)
                Spacer(minLength: 4)
                Text(avgText)
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundColor(color)
            }
            if points.count >= 2 {
                let values = shown.map(\.value)
                let lo = values.min() ?? 0
                let hi = values.max() ?? 1
                let pad = max((hi - lo) * 0.15, 0.5)
                Chart(shown) { p in
                    AreaMark(x: .value("Date", p.date), y: .value("Value", p.value))
                        .foregroundStyle(color.opacity(0.12))
                        .interpolationMethod(.catmullRom)
                    LineMark(x: .value("Date", p.date), y: .value("Value", p.value))
                        .foregroundStyle(color)
                        .lineStyle(StrokeStyle(lineWidth: 1.6, lineCap: .round))
                        .interpolationMethod(.catmullRom)
                }
                .chartYScale(domain: (lo - pad)...(hi + pad))
                .chartXAxis {
                    AxisMarks(values: .automatic(desiredCount: 3)) { _ in
                        AxisValueLabel(format: .dateTime.month(.abbreviated).day())
                    }
                }
                .chartYAxis {
                    AxisMarks(position: .leading, values: .automatic(desiredCount: 3)) { _ in
                        AxisGridLine()
                        AxisValueLabel()
                    }
                }
                .font(.system(size: 9))
                .foregroundStyle(Paper.secondary)
                .frame(height: chartHeight)
            } else {
                Text(Tr.t("Not enough data yet"))
                    .font(.system(size: 10))
                    .foregroundColor(Paper.secondary)
                    .frame(maxWidth: .infinity, minHeight: chartHeight, alignment: .center)
            }
        }
        .padding(10)
        .background(Paper.tile)
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }
}

private struct PaperBullets: View {
    let title: String
    let lines: [String]
    let color: Color
    let icon: String
    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 5) {
                Image(systemName: icon)
                    .font(.system(size: 11, weight: .bold))
                Text(title)
                    .font(.system(size: 12, weight: .bold))
            }
            .foregroundColor(color)
            ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                HStack(alignment: .top, spacing: 5) {
                    Text("•").font(.system(size: 10.5, weight: .bold)).foregroundColor(color)
                    Text(line)
                        .font(.system(size: 10.5))
                        .foregroundColor(Paper.ink)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .background(color.opacity(0.08))
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }
}

private struct PaperFooter: View {
    let page: Int
    let pages: Int
    var body: some View {
        HStack {
            Text(Tr.t("Estimate, not medical."))
                .font(.system(size: 9, weight: .semibold))
                .foregroundColor(Paper.secondary)
            Spacer()
            Text(Tr.f("Paya  |  page %lld of %lld", page, pages))
                .font(.system(size: 9))
                .foregroundColor(Paper.secondary)
        }
    }
}

// MARK: - Pages

private struct ReportPage1: View {
    let d: ProgressReportData

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            header
            HStack(spacing: 8) {
                PaperStat(value: "\(d.workouts)", label: Tr.t("Workouts"), color: Paper.teal)
                PaperStat(value: paperNumber(d.volumeKg), label: Tr.t("Total volume (kg)"), color: Paper.blue)
                PaperStat(value: "\(d.prs)", label: Tr.t("Personal records"), color: Paper.amber)
                PaperStat(value: String(format: "%.1f", d.perWeek), label: Tr.t("Sessions per week"), color: Paper.green)
                PaperStat(value: "\(d.bestStreakWeeks)", label: Tr.t("Best streak (weeks)"), color: Paper.violet)
            }
            HStack(alignment: .top, spacing: 8) {
                PaperBullets(title: Tr.t("What went well"), lines: d.wentWell, color: Paper.green, icon: "checkmark.circle.fill")
                PaperBullets(title: Tr.t("Next focus"), lines: d.nextFocus, color: Paper.blue, icon: "arrow.forward.circle.fill")
            }
            PaperSectionTitle(text: Tr.t("Recovery and body signals"))
            HStack(alignment: .top, spacing: 8) {
                PaperTrend(title: Tr.t("Recovery (estimate)"), unit: "", points: d.recovery, color: Paper.teal, decimals: 0, chartHeight: 105)
                PaperTrend(title: Tr.t("Sleep"), unit: "h", points: d.sleep, color: Paper.violet, decimals: 1, chartHeight: 105)
            }
            HStack(alignment: .top, spacing: 8) {
                PaperTrend(title: Tr.t("HRV"), unit: "ms", points: d.hrv, color: Paper.green, decimals: 0, chartHeight: 105)
                PaperTrend(title: Tr.t("Resting heart rate"), unit: "bpm", points: d.rhr, color: Paper.blue, decimals: 0, chartHeight: 105)
            }
            Spacer(minLength: 0)
            PaperFooter(page: 1, pages: 2)
        }
        .padding(Paper.margin)
        .frame(width: Paper.pageW, height: Paper.pageH, alignment: .topLeading)
        .background(Color.white)
        .environment(\.colorScheme, .light)
    }

    private var header: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 3) {
                Text("PAYA")
                    .font(.system(size: 11, weight: .heavy))
                    .foregroundColor(Paper.teal)
                Text(Tr.t("Progress report"))
                    .font(.system(size: 28, weight: .bold, design: .rounded))
                    .foregroundColor(Paper.ink)
                let who = d.profileName.trimmingCharacters(in: .whitespaces)
                Text(who.isEmpty ? d.rangeLabel : "\(who)  |  \(d.rangeLabel)")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(Paper.secondary)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                Text("\(paperDate(d.start)) - \(paperDate(d.end))")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundColor(Paper.secondary)
                Text(Tr.f("Made %@", paperDate(Date())))
                    .font(.system(size: 9))
                    .foregroundColor(Paper.secondary)
            }
        }
    }
}

private struct ReportPage2: View {
    let d: ProgressReportData

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(Tr.t("Progress report"))
                .font(.system(size: 16, weight: .bold, design: .rounded))
                .foregroundColor(Paper.ink)

            PaperSectionTitle(text: Tr.t("Body weight"))
            PaperTrend(title: weightTitle, unit: "kg", points: d.weight, color: Paper.amber, decimals: 1, chartHeight: 130)

            PaperSectionTitle(text: Tr.t("Top lifts (estimated max)"))
            liftsTable

            PaperSectionTitle(text: Tr.t("Nutrition"))
            nutritionRow

            Spacer(minLength: 0)
            PaperFooter(page: 2, pages: 2)
        }
        .padding(Paper.margin)
        .frame(width: Paper.pageW, height: Paper.pageH, alignment: .topLeading)
        .background(Color.white)
        .environment(\.colorScheme, .light)
    }

    private var weightTitle: String {
        guard let first = d.weight.first, let last = d.weight.last, d.weight.count >= 2 else {
            return Tr.t("Weight trend")
        }
        let diff = last.value - first.value
        if abs(diff) < 0.2 { return Tr.t("Weight trend: steady") }
        let sign = diff > 0 ? "+" : "-"
        return Tr.f("Weight trend: %@ kg over the period", "\(sign)\(String(format: "%.1f", abs(diff)))")
    }

    @ViewBuilder
    private var liftsTable: some View {
        if d.lifts.isEmpty {
            Text(Tr.t("Log a lift in two or more sessions to see its trend."))
                .font(.system(size: 10.5))
                .foregroundColor(Paper.secondary)
        } else {
            VStack(spacing: 0) {
                HStack {
                    Text(Tr.t("Lift")).frame(maxWidth: .infinity, alignment: .leading)
                    Text(Tr.t("Sessions")).frame(width: 60, alignment: .trailing)
                    Text(Tr.t("Start")).frame(width: 60, alignment: .trailing)
                    Text(Tr.t("Best")).frame(width: 60, alignment: .trailing)
                    Text(Tr.t("Change")).frame(width: 80, alignment: .trailing)
                }
                .font(.system(size: 9.5, weight: .bold))
                .foregroundColor(Paper.secondary)
                .padding(.vertical, 4)
                ForEach(d.lifts) { lift in
                    HStack {
                        Text(Tr.exercise(lift.name)).frame(maxWidth: .infinity, alignment: .leading).lineLimit(1)
                        Text("\(lift.sessions)").frame(width: 60, alignment: .trailing)
                        Text(String(format: "%.1f", lift.startE1RM)).frame(width: 60, alignment: .trailing)
                        Text(String(format: "%.1f", lift.bestE1RM)).frame(width: 60, alignment: .trailing)
                        Text(changeText(lift.delta))
                            .foregroundColor(lift.delta > 0.5 ? Paper.green : Paper.secondary)
                            .frame(width: 80, alignment: .trailing)
                    }
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundColor(Paper.ink)
                    .padding(.vertical, 5)
                    .overlay(alignment: .top) { Rectangle().fill(Paper.faint).frame(height: 1) }
                }
            }
        }
    }

    private func changeText(_ delta: Double) -> String {
        delta > 0.5 ? "+\(String(format: "%.1f", delta)) kg" : Tr.t("Holding steady")
    }

    @ViewBuilder
    private var nutritionRow: some View {
        if let p = d.avgProtein, let c = d.avgCalories {
            HStack(spacing: 8) {
                PaperStat(value: "\(Int(p.rounded())) g", label: Tr.t("Average protein per day"), color: Paper.green)
                PaperStat(value: paperNumber(c), label: Tr.t("Average calories per day"), color: Paper.amber)
                PaperStat(value: "\(d.nutritionDays)", label: Tr.t("Days logged"), color: Paper.blue)
            }
            if d.proteinTarget > 0 {
                Text(Tr.f("Your protein target is %lld g.", Int(d.proteinTarget.rounded())))
                    .font(.system(size: 10))
                    .foregroundColor(Paper.secondary)
            }
        } else {
            Text(Tr.t("No meals logged in this period."))
                .font(.system(size: 10.5))
                .foregroundColor(Paper.secondary)
        }
    }
}

// MARK: - Renderer

enum ProgressReportPDF {

    /// A4 at 72 dpi.
    static let pageSize = CGSize(width: Paper.pageW, height: Paper.pageH)

    @MainActor
    static func render(_ data: ProgressReportData) -> Data {
        let out = NSMutableData()
        guard let consumer = CGDataConsumer(data: out as CFMutableData) else { return Data() }
        var box = CGRect(origin: .zero, size: pageSize)
        guard let ctx = CGContext(consumer: consumer, mediaBox: &box, nil) else { return Data() }

        func add<V: View>(_ view: V) {
            let renderer = ImageRenderer(content: view)
            renderer.proposedSize = ProposedViewSize(pageSize)
            renderer.render { _, draw in
                ctx.beginPDFPage(nil)
                draw(ctx)
                ctx.endPDFPage()
            }
        }
        add(ReportPage1(d: data))
        add(ReportPage2(d: data))
        ctx.closePDF()
        return out as Data
    }

    /// Page images for the on-screen preview.
    @MainActor
    static func previewImages(_ data: ProgressReportData) -> [UIImage] {
        func image<V: View>(_ view: V) -> UIImage? {
            let renderer = ImageRenderer(content: view)
            renderer.scale = 2
            renderer.proposedSize = ProposedViewSize(pageSize)
            return renderer.uiImage
        }
        return [image(ReportPage1(d: data)), image(ReportPage2(d: data))].compactMap { $0 }
    }
}
