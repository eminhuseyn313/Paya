import SwiftUI
import SwiftData

// MARK: - Strain + today's call (Train hard / Train light / Rest)

enum StrainEngine {

    enum Decision { case hard, light, rest }

    struct Result {
        let score: Int            // 0...100 effort so far today
        let low: Int              // suggested range for today
        let high: Int
        let decision: Decision
        let reason: String
    }

    /// HEURISTIC (this app's own, not a published metric):
    /// effort = completed sets today (up to 60) + active energy vs your 14-day average (up to 40).
    /// The suggested range and the call come from readiness (higher readiness = room to push).
    @MainActor
    static func today(sessions: [TrainingSession], readiness: Int?) -> Result {
        let cal = Calendar.current
        let todays = sessions.filter { cal.isDateInToday($0.date) && $0.isCompleted }
        let sets = todays.reduce(0) { $0 + $1.exercises.reduce(0) { $0 + $1.sets.filter { $0.isCompleted }.count } }
        let store = BiometricStore.shared
        let active = store.today?.activeEnergy ?? 0
        let past = store.history.filter { !cal.isDateInToday($0.date) }.compactMap { $0.activeEnergy }.filter { $0 > 50 }
        let base = past.isEmpty ? 600 : past.reduce(0, +) / Double(past.count)
        let score = Int(min(100, (min(60, Double(sets) * 3) + min(40, active / base * 25)).rounded()))

        let r = readiness
        let range: (Int, Int)
        let decision: Decision
        let reason: String
        switch r {
        case .some(let v) where v >= 70:
            range = (55, 85); decision = .hard
            reason = Tr.t("Recovery is good. A good day to push.")
        case .some(let v) where v >= 45:
            range = (35, 65); decision = .light
            reason = Tr.t("Recovery is okay. Train, but keep some effort in reserve.")
        case .some:
            range = (10, 35); decision = .rest
            reason = Tr.t("Your body is asking for recovery. Walk, stretch, sleep well.")
        case .none:
            range = (30, 65); decision = .light
            reason = Tr.t("No recovery data yet. Go by how you feel.")
        }
        return Result(score: score, low: range.0, high: range.1, decision: decision, reason: reason)
    }
}

struct StrainCard: View {
    let readiness: Int?
    @Environment(\.modelContext) private var modelContext
    @State private var result: StrainEngine.Result?

    private func tint(_ d: StrainEngine.Decision) -> Color {
        switch d { case .hard: return Pulse.positive; case .light: return Pulse.nutrition; case .rest: return Pulse.hydration }
    }
    private func title(_ d: StrainEngine.Decision) -> String {
        switch d { case .hard: return Tr.t("Train hard"); case .light: return Tr.t("Train light"); case .rest: return Tr.t("Rest day") }
    }
    private func icon(_ d: StrainEngine.Decision) -> String {
        switch d { case .hard: return "flame.fill"; case .light: return "figure.walk"; case .rest: return "moon.zzz.fill" }
    }

    var body: some View {
        Group {
            if let r = result {
                let c = tint(r.decision)
                VStack(alignment: .leading, spacing: 14) {
                    Label(Tr.t("Strain"), systemImage: "bolt.fill")
                        .font(.pulse(size: 13, weight: .bold))
                        .foregroundColor(Pulse.textSecondary)
                        .textCase(.uppercase)
                    HStack(spacing: 18) {
                        ZStack {
                            Circle().stroke(c.opacity(0.18), lineWidth: 12)
                            Circle()
                                .trim(from: 0, to: CGFloat(r.score) / 100)
                                .stroke(c, style: StrokeStyle(lineWidth: 12, lineCap: .round))
                                .rotationEffect(.degrees(-90))
                            VStack(spacing: 0) {
                                Text("\(r.score)")
                                    .font(.pulse(size: 30, weight: .bold, design: .rounded))
                                    .foregroundColor(Pulse.textPrimary)
                                Text(Tr.t("so far"))
                                    .font(.pulse(size: 13))
                                    .foregroundColor(Pulse.textSecondary)
                            }
                        }
                        .frame(width: 110, height: 110)
                        VStack(alignment: .leading, spacing: 8) {
                            HStack(spacing: 6) {
                                Image(systemName: icon(r.decision))
                                Text(title(r.decision))
                            }
                            .font(.pulse(size: 18, weight: .bold, design: .rounded))
                            .foregroundColor(c)
                            Text(Tr.f("Aim for %lld–%lld today", r.low, r.high))
                                .font(.pulse(size: 14, weight: .semibold))
                                .foregroundColor(Pulse.textPrimary)
                            Text(verbatim: r.reason)
                                .font(.pulse(size: 14))
                                .foregroundColor(Pulse.textSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    Text(Tr.t("An estimate from your sets and activity, not a medical measure."))
                        .font(.pulse(size: 13))
                        .foregroundColor(Pulse.textTertiary)
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(c.opacity(0.08))
                .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(c.opacity(0.25), lineWidth: 1))
                .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            } else {
                MetricEmptyCard(title: Tr.t("Strain"), icon: "bolt.fill", tint: Pulse.energy,
                                message: Tr.t("Log a workout and your effort for today shows up here."))
            }
        }
        .onAppear {
            let since = Calendar.current.date(byAdding: .day, value: -1, to: Date()) ?? Date()
            let sessions = (try? modelContext.fetch(FetchDescriptor<TrainingSession>(
                predicate: #Predicate { $0.date >= since }))) ?? []
            result = StrainEngine.today(sessions: sessions, readiness: readiness)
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
            .font(.pulse(size: 14, weight: .semibold))
            grid
            HStack(spacing: 6) {
                Text(Tr.t("Not met")).foregroundColor(Pulse.textTertiary)
                RoundedRectangle(cornerRadius: 2).fill(Color.white.opacity(0.08)).frame(width: 12, height: 12)
                RoundedRectangle(cornerRadius: 2).fill(habit.color).frame(width: 12, height: 12)
                Text(Tr.t("Met")).foregroundColor(Pulse.textTertiary)
                Spacer()
            }
            .font(.pulse(size: 13))
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Pulse.surfaceFallback)
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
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
                                .fill(future ? Color.clear : (met.contains(cal.startOfDay(for: date)) ? habit.color : Color.white.opacity(0.08)))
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
            met = Set(sessions.filter { $0.isCompleted && $0.date >= start }.map { cal.startOfDay(for: $0.date) })
        case .protein:
            let pid = ActiveProfile.id
            let logs = (try? modelContext.fetch(FetchDescriptor<NutritionLog>(
                predicate: #Predicate { $0.profileId == pid && $0.date >= start }))) ?? []
            met = Set(logs.filter { $0.proteinTarget > 0 && $0.totalProtein >= $0.proteinTarget * 0.9 }
                .map { cal.startOfDay(for: $0.date) })
        }
    }
}

// MARK: - Sleep score (Health tab)

struct SleepScoreCard: View {
    @State private var summary: DailySummary?

    private let goalHours = 8.0

    private var total: Double { summary?.sleepHours ?? 0 }

    private var score: Int {
        guard total > 0 else { return 0 }
        let duration = min(1, total / goalHours)
        if let deep = summary?.sleepDeep, let rem = summary?.sleepREM {
            let d = min(1, (deep / total) / 0.15)
            let r = min(1, (rem / total) / 0.22)
            return Int((60 * duration + 20 * d + 20 * r).rounded())
        }
        return Int((100 * duration).rounded())
    }

    private func hm(_ h: Double) -> String {
        let m = Int((h * 60).rounded())
        return "\(m / 60)h \(m % 60)m"
    }

    var body: some View {
        Group {
            if total <= 0 {
                MetricEmptyCard(title: Tr.t("Sleep"), icon: "bed.double.fill", tint: Pulse.hydration,
                                message: Tr.t("Wear your Apple Watch to bed and last night's sleep score shows up here."))
            } else {
                let c: Color = score >= 80 ? Pulse.positive : (score >= 60 ? Pulse.nutrition : Pulse.hydration)
                VStack(alignment: .leading, spacing: 14) {
                    Label(Tr.t("Sleep"), systemImage: "bed.double.fill")
                        .font(.pulse(size: 13, weight: .bold))
                        .foregroundColor(Pulse.textSecondary)
                        .textCase(.uppercase)
                    HStack(spacing: 18) {
                        ZStack {
                            Circle().stroke(c.opacity(0.18), lineWidth: 12)
                            Circle().trim(from: 0, to: CGFloat(score) / 100)
                                .stroke(c, style: StrokeStyle(lineWidth: 12, lineCap: .round))
                                .rotationEffect(.degrees(-90))
                            Text("\(score)%")
                                .font(.pulse(size: 26, weight: .bold, design: .rounded))
                                .foregroundColor(Pulse.textPrimary)
                        }
                        .frame(width: 100, height: 100)
                        VStack(alignment: .leading, spacing: 8) {
                            Text(hm(total))
                                .font(.pulse(size: 26, weight: .bold, design: .rounded))
                                .foregroundColor(Pulse.textPrimary)
                            if let deep = summary?.sleepDeep {
                                row(Tr.t("Deep"), hm(deep), Pulse.ai)
                            }
                            if let rem = summary?.sleepREM {
                                row(Tr.t("REM"), hm(rem), Pulse.hydration)
                            }
                        }
                    }
                    HStack(alignment: .top, spacing: 8) {
                        Image(systemName: "lightbulb.fill").foregroundColor(Pulse.nutrition)
                        Text(tip)
                            .font(.pulse(size: 14))
                            .foregroundColor(Pulse.textPrimary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(c.opacity(0.10))
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Pulse.surfaceFallback)
                .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            }
        }
        .onAppear { summary = BiometricStore.shared.today }
    }

    private var tip: String {
        if score >= 85 { return Tr.t("Great sleep. Your body is ready for a hard session today.") }
        if score >= 65 { return Tr.t("Decent night. An earlier wind-down tonight will help deep sleep.") }
        return Tr.t("Short night. Keep today's training lighter and aim for an earlier bedtime.")
    }

    private func row(_ name: String, _ value: String, _ color: Color) -> some View {
        HStack(spacing: 8) {
            Circle().fill(color).frame(width: 10, height: 10)
            Text(verbatim: name).font(.pulse(size: 14)).foregroundColor(Pulse.textSecondary)
            Spacer(minLength: 4)
            Text(verbatim: value).font(.pulse(size: 14, weight: .bold)).foregroundColor(Pulse.textPrimary)
        }
    }
}

// MARK: - Stress (from your own HRV + resting heart rate vs your 14-day baseline)

/// HEURISTIC, not a medical measure: lower HRV and higher resting HR than YOUR normal read as higher body stress.
enum StressEngine {
    static func index(zHRV: Double?, zRHR: Double?) -> Int? {
        guard zHRV != nil || zRHR != nil else { return nil }
        let v = 40 - 18 * (zHRV ?? 0) + 12 * (zRHR ?? 0)
        return Int(max(0, min(100, v)).rounded())
    }
    static func label(_ v: Int) -> String {
        v < 35 ? Tr.t("Low stress") : (v < 65 ? Tr.t("Medium stress") : Tr.t("High stress"))
    }
    static func color(_ v: Int) -> Color {
        v < 35 ? Pulse.positive : (v < 65 ? Pulse.nutrition : Pulse.energy)
    }
}

struct StressCard: View {
    @State private var today: Int?
    @State private var week: [(date: Date, value: Int)] = []

    var body: some View {
        Group {
            if today == nil {
                MetricEmptyCard(title: Tr.t("Stress"), icon: "brain.head.profile", tint: Pulse.nutrition,
                                message: Tr.t("Needs a few days of heart rate variability from Apple Health. Wear your watch."))
            } else if let v = today {
                let c = StressEngine.color(v)
                VStack(alignment: .leading, spacing: 14) {
                    Label(Tr.t("Stress"), systemImage: "brain.head.profile")
                        .font(.pulse(size: 13, weight: .bold))
                        .foregroundColor(Pulse.textSecondary)
                        .textCase(.uppercase)
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Text("\(v)")
                            .font(.pulse(size: 40, weight: .bold, design: .rounded))
                            .foregroundColor(c)
                        Text(StressEngine.label(v))
                            .font(.pulse(size: 17, weight: .semibold))
                            .foregroundColor(Pulse.textPrimary)
                    }
                    if week.count > 1 {
                        HStack(alignment: .bottom, spacing: 8) {
                            ForEach(Array(week.enumerated()), id: \.offset) { _, p in
                                VStack(spacing: 4) {
                                    RoundedRectangle(cornerRadius: 4)
                                        .fill(StressEngine.color(p.value))
                                        .frame(height: max(6, CGFloat(p.value) / 100 * 60))
                                    Text(verbatim: String(p.date.formatted(.dateTime.weekday(.narrow))))
                                        .font(.pulse(size: 13))
                                        .foregroundColor(Pulse.textTertiary)
                                }
                                .frame(maxWidth: .infinity)
                            }
                        }
                        .frame(height: 84, alignment: .bottom)
                    }
                    Text(Tr.t("Based on your HRV and resting heart rate compared with your own normal. It is an estimate, not a medical measure."))
                        .font(.pulse(size: 13))
                        .foregroundColor(Pulse.textTertiary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(c.opacity(0.08))
                .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            }
        }
        .onAppear(perform: load)
    }

    private func load() {
        let s = BiometricStore.shared
        today = StressEngine.index(zHRV: s.zScoreToday(for: .hrv), zRHR: s.zScoreToday(for: .restingHR))
        let hrv = Dictionary(s.recentZScores(for: .hrv, days: 7).map { (Calendar.current.startOfDay(for: $0.date), $0.z) }, uniquingKeysWith: { _, new in new })
        let rhr = Dictionary(s.recentZScores(for: .restingHR, days: 7).map { (Calendar.current.startOfDay(for: $0.date), $0.z) }, uniquingKeysWith: { _, new in new })
        let keys = Set(hrv.keys).union(rhr.keys).sorted()
        week = keys.compactMap { d in
            StressEngine.index(zHRV: hrv[d], zRHR: rhr[d]).map { (date: d, value: $0) }
        }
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
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Pulse.nutrition.opacity(0.07))
            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(Pulse.nutrition.opacity(0.2), lineWidth: 1))
            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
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
            HStack(spacing: 14) {
                Circle().stroke(tint.opacity(0.25), style: StrokeStyle(lineWidth: 8, dash: [3, 6]))
                    .frame(width: 56, height: 56)
                    .overlay(Image(systemName: icon).foregroundColor(tint.opacity(0.7)))
                Text(verbatim: message)
                    .font(.pulse(size: 14))
                    .foregroundColor(Pulse.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(tint.opacity(0.06))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(tint.opacity(0.18), lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
    }
}
