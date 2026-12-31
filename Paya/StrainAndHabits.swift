import SwiftUI
import SwiftData

// MARK: - Effort + today's plan (Steady day / Easy day / Rest day)
// (Code names keep "Strain"; every visible word says "Effort".)

enum StrainEngine {

    enum Decision { case hard, light, rest }

    struct Result {
        let score: Int            // 0...100 effort so far today
        let low: Int              // suggested range for today (top is never above 70)
        let high: Int
        let decision: Decision
        let reason: String
        let planWord: String      // "steady" / "easy" / "light" (already translated)
        let building: Bool        // fewer than 7 days of activity data: no range, no chip
    }

    /// Paya's own estimate (not a published metric):
    /// effort = completed sets today (up to 60) + active energy vs your usual (up to 40).
    /// "Your usual" = average active energy of the last 28 days that have data, never below 300 kcal.
    /// With fewer than 7 days of data we show "Building your baseline" and no range.
    /// The plan words and range come from `Pulse.effortPlan` (keyed to your recovery score).
    @MainActor
    static func today(sessions: [TrainingSession], readiness: Int?) -> Result {
        let cal = Calendar.current
        let todays = sessions.filter { cal.isDateInToday($0.date) && $0.isCompleted }
        let sets = todays.reduce(0) { $0 + $1.exercises.reduce(0) { $0 + $1.sets.filter { $0.isCompleted }.count } }
        let store = BiometricStore.shared
        let active = store.today?.activeEnergy ?? 0
        let cutoff = cal.date(byAdding: .day, value: -28, to: Date()) ?? Date()
        let past = store.history
            .filter { !cal.isDateInToday($0.date) && $0.date >= cutoff }
            .compactMap { $0.activeEnergy }
            .filter { $0 > 50 }
        let building = past.count < 7
        var energyPts = 0.0
        if !building {
            let base = max(300, past.reduce(0, +) / Double(past.count))
            energyPts = min(40, active / base * 25)
        }
        let score = Int(min(100, (min(60, Double(sets) * 3) + energyPts).rounded()))

        let plan = Pulse.effortPlan(recovery: Double(readiness ?? 50), acwr: nil)
        let decision: Decision = plan.low >= 40 ? .hard : (plan.low >= 25 ? .light : .rest)
        let reason: String
        switch readiness {
        case .none:
            reason = Tr.t("No recovery data yet. Go by how you feel.")
        case .some:
            switch decision {
            case .hard:  reason = Tr.t("Recovery is good. A steady day is suggested.")
            case .light: reason = Tr.t("Recovery is okay. Train, but keep some effort in reserve.")
            case .rest:  reason = Tr.t("Easy day suggested. A walk and good sleep help.")
            }
        }
        return Result(score: score, low: plan.low, high: plan.high, decision: decision,
                      reason: reason, planWord: plan.word, building: building)
    }
}

struct StrainCard: View {
    let readiness: Int?
    @Environment(\.modelContext) private var modelContext
    @State private var result: StrainEngine.Result?

    private func title(_ d: StrainEngine.Decision) -> String {
        switch d { case .hard: return Tr.t("Steady day"); case .light: return Tr.t("Easy day"); case .rest: return Tr.t("Rest day") }
    }
    private func icon(_ d: StrainEngine.Decision) -> String {
        switch d { case .hard: return "flame.fill"; case .light: return "figure.walk"; case .rest: return "moon.zzz.fill" }
    }

    var body: some View {
        Group {
            if let r = result {
                VStack(alignment: .leading, spacing: 14) {
                    Label(Tr.t("Effort (estimate)"), systemImage: "bolt.fill")
                        .font(.pulse(.label))
                        .foregroundColor(Pulse.textSecondary)
                        .textCase(.uppercase)
                    HStack(spacing: 18) {
                        ring(r)
                        details(r)
                    }
                    Text(Tr.t("Paya's own estimate from sets and activity. Estimate, not medical."))
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .pulseCard(tint: Pulse.energy, radius: 24, padding: 16)
            } else {
                MetricEmptyCard(title: Tr.t("Effort"), icon: "bolt.fill", tint: Pulse.energy,
                                message: Tr.t("Log a workout and your effort for today shows up here."))
            }
        }
        .onAppear {
            let since = Calendar.current.date(byAdding: .day, value: -1, to: Date()) ?? Date()
            let pid = ActiveProfile.id   // QA Dec 31: only the active profile's workouts count as its effort
            let sessions = (try? modelContext.fetch(FetchDescriptor<TrainingSession>(
                predicate: #Predicate { $0.date >= since && $0.profileId == pid }))) ?? []
            result = StrainEngine.today(sessions: sessions, readiness: readiness)
        }
    }

    /// Effort ring is always energy orange. High effort is not bad, low is not good.
    private func ring(_ r: StrainEngine.Result) -> some View {
        ZStack {
            Circle().stroke(Pulse.energy.opacity(0.18), lineWidth: 12)
            Circle()
                .trim(from: 0, to: CGFloat(r.score) / 100)
                .stroke(Pulse.energy, style: StrokeStyle(lineWidth: 12, lineCap: .round))
                .rotationEffect(.degrees(-90))
            VStack(spacing: 0) {
                Text("\(r.score)")
                    .font(.pulse(.title))
                    .foregroundColor(Pulse.textPrimary)
                Text(Tr.t("so far"))
                    .font(.pulse(.caption))
                    .foregroundColor(Pulse.textSecondary)
            }
        }
        .frame(width: 110, height: 110)
    }

    private func details(_ r: StrainEngine.Result) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: icon(r.decision))
                Text(title(r.decision))
            }
            .font(.pulse(size: 18, weight: .bold, design: .rounded))
            .foregroundColor(Pulse.energyText)
            if r.building {
                Text(Tr.t("Building your baseline"))
                    .font(.pulse(size: 15, weight: .semibold))
                    .foregroundColor(Pulse.textPrimary)
            } else {
                HStack(spacing: 8) {
                    Text(Tr.f("Aim for %@", r.planWord))
                        .font(.pulse(size: 15, weight: .semibold))
                        .foregroundColor(Pulse.textPrimary)
                    Text(verbatim: "\(r.low)–\(r.high)")
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.textSecondary)
                }
            }
            Text(verbatim: r.reason)
                .font(.pulse(.bodySm))
                .foregroundColor(Pulse.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            if !r.building {
                PulseStateChip(state: Pulse.effortChip(effort: Double(r.score),
                                                       plan: (word: r.planWord, low: r.low, high: r.high)))
            }
        }
    }
}

// MARK: - Habit grid (six months, one square per day)

struct HabitGridCard: View {
    let sessions: [TrainingSession]
    @Environment(\.modelContext) private var modelContext

    enum Habit: String, CaseIterable, Identifiable {
        case workouts = "Workouts", protein = "Protein goal"
        var id: String { rawValue }
        var color: Color { self == .workouts ? Pulse.energy : Pulse.hydration }
    }

    @State private var habit: Habit = .workouts
    @State private var met: Set<Date> = []

    private var cal: Calendar { Calendar.current }
    private let weeks = 26

    private var gridStart: Date {
        let thisWeek = cal.dateInterval(of: .weekOfYear, for: Date())?.start ?? Date()
        return cal.date(byAdding: .weekOfYear, value: -(weeks - 1), to: thisWeek) ?? thisWeek
    }

    private var streakAndBest: (current: Int, best: Int) {
        var best = 0, run = 0
        var day = gridStart
        let today = cal.startOfDay(for: Date())
        var current = 0
        while day <= today {
            if met.contains(day) { run += 1; best = max(best, run) } else { run = 0 }
            current = run
            day = cal.date(byAdding: .day, value: 1, to: day) ?? today.addingTimeInterval(86400)
        }
        // today not done yet must not break a running streak
        if !met.contains(today), current == 0 {
            var d = cal.date(byAdding: .day, value: -1, to: today) ?? today
            var c = 0
            while met.contains(d) { c += 1; d = cal.date(byAdding: .day, value: -1, to: d) ?? .distantPast }
            current = c
        }
        return (current, best)
    }

    var body: some View {
        let sb = streakAndBest
        VStack(alignment: .leading, spacing: 12) {
            Label(Tr.t("Habits"), systemImage: "square.grid.3x3.fill")
                .font(.pulse(size: 13, weight: .bold))
                .foregroundColor(Pulse.textSecondary)
                .textCase(.uppercase)
            Picker("", selection: $habit) {
                ForEach(Habit.allCases) { Text(Tr.t($0.rawValue)).tag($0) }
            }
            .pickerStyle(.segmented)
            HStack(spacing: 16) {
                Label(Tr.f("%lld days in a row", sb.current), systemImage: "flame.fill")
                    .foregroundColor(sb.current > 0 ? Pulse.energy : Pulse.textTertiary)
                Spacer()
                Label(Tr.f("Best: %lld", sb.best), systemImage: "trophy.fill")
                    .foregroundColor(Pulse.warning)
            }
            .font(.pulse(size: 15, weight: .semibold))
            grid
            HStack(spacing: 6) {
                Text(Tr.t("Not met")).foregroundColor(Pulse.textTertiary)
                RoundedRectangle(cornerRadius: 2).fill(Pulse.ink.opacity(0.08)).frame(width: 12, height: 12)
                RoundedRectangle(cornerRadius: 2).fill(habit.color).frame(width: 12, height: 12)
                Text(Tr.t("Met")).foregroundColor(Pulse.textTertiary)
                Spacer()
            }
            .font(.pulse(.caption))
            Text(Tr.t("Rest days are fine. A gap does not undo your progress."))
                .font(.pulse(.caption))
                .foregroundColor(Pulse.textTertiary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .pulseCard(tint: Pulse.positive, radius: 24, padding: 16)
        .onAppear { load() }
        .onChange(of: habit) { _, _ in load() }
    }

    private var grid: some View {
        GeometryReader { geo in
            let gap: CGFloat = 2
            let size = max(6, (geo.size.width - gap * CGFloat(weeks - 1)) / CGFloat(weeks))
            let today = cal.startOfDay(for: Date())
            HStack(spacing: gap) {
                ForEach(0..<weeks, id: \.self) { w in
                    VStack(spacing: gap) {
                        ForEach(0..<7, id: \.self) { d in
                            let date = cal.date(byAdding: .day, value: w * 7 + d, to: gridStart) ?? today
                            let future = date > today
                            RoundedRectangle(cornerRadius: 2)
                                .fill(future ? Color.clear : (met.contains(cal.startOfDay(for: date)) ? habit.color : Pulse.ink.opacity(0.08)))
                                .frame(width: size, height: size)
                        }
                    }
                }
            }
        }
        .frame(height: 7 * 12 + 12)
    }

    private func load() {
        let start = gridStart
        switch habit {
        case .workouts:
            met = Set(sessions.filter { GymWeek.isGym($0) && $0.date >= start }.map { cal.startOfDay(for: $0.date) })
        case .protein:
            let pid = ActiveProfile.id
            let logs = (try? modelContext.fetch(FetchDescriptor<NutritionLog>(
                predicate: #Predicate { $0.profileId == pid && $0.date >= start }))) ?? []
            met = Set(logs.filter { $0.proteinTarget > 0 && $0.totalProtein >= $0.proteinTarget * 0.9 }
                .map { cal.startOfDay(for: $0.date) })
        }
    }
}

// MARK: - Sleep score (Health tab). The formula lives in Pulse.sleepScore (PulseSemantics.swift).

struct SleepScoreCard: View {
    @State private var summary: DailySummary?

    private var total: Double { summary?.sleepHours ?? 0 }

    private var deepPct: Double? {
        guard total > 0, let d = summary?.sleepDeep else { return nil }
        return d / total * 100
    }
    private var remPct: Double? {
        guard total > 0, let r = summary?.sleepREM else { return nil }
        return r / total * 100
    }

    private var score: Int { Pulse.sleepScore(hours: total, deepPct: deepPct, remPct: remPct) }

    private func hm(_ h: Double) -> String { DurationText.hm(h) }

    var body: some View {
        Group {
            if total <= 0 {
                MetricEmptyCard(title: Tr.t("Sleep score"), icon: "bed.double.fill", tint: Pulse.ai,
                                message: Tr.t("Wear your Apple Watch to bed and last night's sleep score shows up here."))
            } else {
                let st = Pulse.state(.sleep, Double(score))
                VStack(alignment: .leading, spacing: 14) {
                    Label(Tr.t("Sleep score"), systemImage: "bed.double.fill")
                        .font(.pulse(.label))
                        .foregroundColor(Pulse.textSecondary)
                        .textCase(.uppercase)
                    HStack(spacing: 18) {
                        scoreRing(st)
                            .numberSource(title: Tr.t("Sleep score"),
                                          source: Tr.t("Apple Watch sleep stages"),
                                          updated: Tr.t("Last night"),
                                          meaning: Tr.t("Out of 100, from how long you slept and how much was deep and dream sleep. An estimate, not a medical measure."))
                        stageColumn
                    }
                    Text(verbatim: st.sentence ?? "")
                        .font(.pulse(.bodySm))
                        .foregroundColor(Pulse.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    footnote
                }
                .pulseCard(tint: Pulse.ai, radius: 24, padding: 16)
            }
        }
        .onAppear { summary = BiometricStore.shared.today }
    }

    /// Ring = violet (sleep identity). The state word and icon carry the judgement.
    private func scoreRing(_ st: PulseState) -> some View {
        ZStack {
            Circle().stroke(Pulse.ai.opacity(0.18), lineWidth: 12)
            Circle().trim(from: 0, to: CGFloat(score) / 100)
                .stroke(Pulse.ai, style: StrokeStyle(lineWidth: 12, lineCap: .round))
                .rotationEffect(.degrees(-90))
            VStack(spacing: 2) {
                Text("\(score)")
                    .font(.pulse(.title))
                    .foregroundColor(Pulse.textPrimary)
                PulseStateChip(state: st)
            }
        }
        .frame(width: 110, height: 110)
    }

    private var stageColumn: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(hm(total))
                .font(.pulse(.title))
                .foregroundColor(Pulse.textPrimary)
            if let deep = summary?.sleepDeep {
                row(Tr.t("Deep sleep"), hm(deep), Pulse.ai)
            }
            if let rem = summary?.sleepREM {
                row(Tr.t("Dream sleep"), hm(rem), Pulse.hydration)
            }
        }
    }

    private var footnote: some View {
        VStack(alignment: .leading, spacing: 2) {
            if Pulse.sleepScoreIsDurationOnly(hours: total, deepPct: deepPct, remPct: remPct) {
                Text(Tr.t("Based on sleep time only"))
                    .font(.pulse(.caption))
                    .foregroundColor(Pulse.textSecondary)
            }
            Text(Tr.t("Estimate from Apple Watch sleep stages. Stages are approximate. Estimate, not medical."))
                .font(.pulse(.caption))
                .foregroundColor(Pulse.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func row(_ name: String, _ value: String, _ color: Color) -> some View {
        HStack(spacing: 8) {
            Circle().fill(color).frame(width: 10, height: 10)
            Text(verbatim: name).font(.pulse(.bodySm)).foregroundColor(Pulse.textSecondary)
            Spacer(minLength: 4)
            Text(verbatim: value).font(.pulse(size: 15, weight: .bold)).foregroundColor(Pulse.textPrimary)
        }
    }
}

// MARK: - Body stress (estimate): your heart rate variability + resting heart rate vs your own recent normal

/// An estimate, not a medical measure. Needs 7 valid HRV days in the last 14 before it shows a number.
/// Baseline = mean and spread of the last 7 valid days. Shown value = mean of today and the 2 days before.
enum StressEngine {
    static let minDays = 7
    static let earlyMinDays = 3     // 3-6 valid days: shown as an early estimate

    static func index(zHRV: Double?, zRHR: Double?) -> Int? {
        guard zHRV != nil || zRHR != nil else { return nil }
        let zh = max(-2.5, min(2.5, zHRV ?? 0))
        let zr = max(-2.5, min(2.5, zRHR ?? 0))
        let v = 40 - 18 * zh + 12 * zr
        return Int(max(0, min(100, v)).rounded())
    }
    /// Five plain steps on the card face.
    static func plainWord(_ v: Int) -> String {
        switch v {
        case ..<25: return Tr.t("Very calm")
        case 25..<40: return Tr.t("Calm")
        case 40..<55: return Tr.t("Normal")
        case 55..<70: return Tr.t("A bit high")
        default: return Tr.t("High")
        }
    }
    static func label(_ v: Int) -> String { Pulse.state(.bodyStress, Double(v)).label }
    static func color(_ v: Int) -> Color { Pulse.scoreTint(.bodyStress, Double(v)) }

    private static func meanSD(_ v: [Double]) -> (mean: Double, sd: Double) {
        guard !v.isEmpty else { return (0, 0) }
        let m = v.reduce(0, +) / Double(v.count)
        let variance = v.reduce(0.0) { $0 + ($1 - m) * ($1 - m) } / Double(v.count)
        return (m, variance.squareRoot())
    }

    struct Reading {
        let validDays: Int                       // valid HRV days in the last 14
        let value: Int?                          // smoothed score, nil while locked
        var early = false                        // fewer than 7 valid days: show as an early estimate
        let week: [(date: Date, value: Int)]     // daily scores, oldest first
    }

    @MainActor
    static func read() -> Reading {
        let cal = Calendar.current
        let cutoff = cal.date(byAdding: .day, value: -14, to: Date()) ?? Date()
        let days = BiometricStore.shared.history
            .filter { $0.date >= cutoff }
            .sorted { $0.date < $1.date }
        let valid = days.filter { $0.hrv != nil }
        guard valid.count >= earlyMinDays else { return Reading(validDays: valid.count, value: nil, week: []) }
        let isEarly = valid.count < minDays

        let base = Array(valid.suffix(minDays))
        let hrvStats = meanSD(base.compactMap { $0.hrv })
        let sdH = max(hrvStats.sd, 0.05 * hrvStats.mean)
        let rhrVals = base.compactMap { $0.restingHR }
        let rhrStats = meanSD(rhrVals)
        let sdR = max(rhrStats.sd, 2)

        var daily: [(date: Date, value: Int)] = []
        for d in valid {
            guard let h = d.hrv, sdH > 0 else { continue }
            let zh = (h - hrvStats.mean) / sdH
            let zr: Double? = (rhrVals.count >= 3) ? d.restingHR.map { ($0 - rhrStats.mean) / sdR } : nil
            if let v = index(zHRV: zh, zRHR: zr) { daily.append((date: d.date, value: v)) }
        }
        guard let last = daily.last,
              cal.isDateInToday(last.date) || cal.isDateInYesterday(last.date) else {
            return Reading(validDays: valid.count, value: nil, week: [])
        }
        let recent = daily.suffix(3).map { Double($0.value) }
        let smooth = Int((recent.reduce(0, +) / Double(recent.count)).rounded())
        return Reading(validDays: valid.count, value: smooth, early: isEarly, week: Array(daily.suffix(7)))
    }
}

struct StressCard: View {
    @Environment(AppState.self) private var appState
    @State private var today: Int?
    @State private var validDays = 0
    @State private var early = false
    @State private var week: [(date: Date, value: Int)] = []

    var body: some View {
        Group {
            if let v = today {
                let st = Pulse.state(.bodyStress, Double(v))
                VStack(alignment: .leading, spacing: 12) {
                    Label(Tr.t("Body stress"), systemImage: "brain.head.profile")
                        .font(.pulse(.label))
                        .foregroundColor(Pulse.textSecondary)
                        .textCase(.uppercase)
                    // Word first, number second.
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Text(verbatim: StressEngine.plainWord(v))
                            .font(.pulse(size: 26, weight: .bold, design: .rounded))
                            .foregroundColor(st.color)
                        Text(verbatim: "\(v) / 100")
                            .font(.pulse(size: 13))
                            .foregroundColor(Pulse.textSecondary)
                            .frame(minHeight: 44)
                            .numberSource(title: Tr.t("Body stress"),
                                          source: Tr.t("Apple Watch: heart recovery and resting pulse"),
                                          updated: Tr.t("Today"),
                                          meaning: Tr.t("0 is very calm, 100 is very high. It compares today with your own usual, not with other people. An estimate, not a medical measure."))
                    }
                    Text(verbatim: early ? Tr.f("Early estimate · %lld of 7 days", validDays) : Tr.t("Compared with your usual heart recovery and resting pulse"))
                        .font(.pulse(size: 13))
                        .foregroundColor(Pulse.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                    weekBars
                }
                .pulseCard(tint: st.color, radius: 24, padding: 16)
            } else if validDays < StressEngine.minDays {
                MetricEmptyCard(title: Tr.t("Body stress (estimate)"), icon: "brain.head.profile", tint: Pulse.ai,
                                message: Tr.f("Needs 7 days of watch data (%lld so far)", validDays))
            } else {
                MetricEmptyCard(title: Tr.t("Body stress (estimate)"), icon: "brain.head.profile", tint: Pulse.ai,
                                message: Tr.t("No data yet. Wear your watch."))
            }
        }
        .onAppear { load() }
    }

    @ViewBuilder
    private var weekBars: some View {
        if week.count > 1 {
            HStack(alignment: .bottom, spacing: 8) {
                ForEach(Array(week.enumerated()), id: \.offset) { _, p in
                    VStack(spacing: 4) {
                        RoundedRectangle(cornerRadius: 4)
                            .fill(StressEngine.color(p.value))
                            .frame(height: max(6, CGFloat(p.value) / 100 * 60))
                        Text(verbatim: String(p.date.formatted(.dateTime.weekday(.narrow))))
                            .font(.pulse(.caption))
                            .foregroundColor(Pulse.textTertiary)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .frame(height: 84, alignment: .bottom)
        }
    }

    private func load() {
        let r = StressEngine.read()
        validDays = r.validDays
        today = r.value
        week = r.week
        early = r.early
        appState.publishToday(stressHigh: (r.value ?? 0) >= 65)
    }
}


// MARK: - Virtual Coach chip (one sentence)

struct CoachChipCard: View {
    let text: String?
    var body: some View {
        if let text, !text.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Label(Tr.t("Virtual Coach"), systemImage: "brain.head.profile")
                    .font(.pulse(size: 13, weight: .bold))
                    .foregroundColor(Pulse.nutrition)
                    .padding(.horizontal, 12)
                    .frame(minHeight: 32)
                    .background(Pulse.nutrition.opacity(0.14))
                    .clipShape(Capsule())
                Text(verbatim: Tr.t(text))
                    .font(.pulse(size: 16, weight: .medium))
                    .foregroundColor(Pulse.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .pulseCard(tint: Pulse.nutrition, radius: 24, padding: 16)
        }
    }
}


/// Friendly placeholder so a card never silently disappears.
struct MetricEmptyCard: View {
    let title: String
    let icon: String
    let tint: Color
    let message: String
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(title, systemImage: icon)
                .font(.pulse(size: 13, weight: .bold))
                .foregroundColor(Pulse.textSecondary)
                .textCase(.uppercase)
            HStack(spacing: 12) {
                Image(systemName: icon)
                    .font(.pulse(size: 20, weight: .semibold))
                    .foregroundColor(tint)
                    .frame(width: 32)
                Text(verbatim: message)
                    .font(.pulse(.bodySm))
                    .foregroundColor(Pulse.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .pulseCard(tint: tint, radius: 24, padding: 16)
    }
}
