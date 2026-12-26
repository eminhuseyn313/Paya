import SwiftUI
import SwiftData

// MARK: - Weekly strip + copy yesterday + per-meal protein hint

struct NutritionWeekCard: View {
    var vm: NutritionViewModel
    var modelContext: ModelContext
    @Environment(AppState.self) private var appState

    @State private var days: [(label: String, protein: Double, target: Double)] = []
    @State private var yesterdayMeals: [MealLog] = []

    private var avg: Int {
        let logged = days.filter { $0.protein > 0 }
        guard !logged.isEmpty else { return 0 }
        return Int(logged.map { $0.protein }.reduce(0, +) / Double(logged.count))
    }
    private var hit: Int { days.filter { $0.target > 0 && $0.protein >= $0.target * 0.9 }.count }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(Tr.t("This week")).font(.pulse(size: 15, weight: .bold))
                Spacer()
                Text(Tr.f("avg %lld g · %lld/7 days near target", avg, hit)).font(.pulse(.caption)).foregroundColor(Pulse.textSecondary)
            }
            HStack(alignment: .bottom, spacing: 8) {
                ForEach(Array(days.enumerated()), id: \.offset) { _, d in
                    VStack(spacing: 4) {
                        ZStack(alignment: .bottom) {
                            RoundedRectangle(cornerRadius: 4).fill(Pulse.nutrition.opacity(0.12)).frame(height: 56)
                            RoundedRectangle(cornerRadius: 4).fill(Pulse.nutrition)
                                .frame(height: d.target > 0 ? CGFloat(min(1, d.protein / d.target)) * 56 : 0)
                        }
                        Text(d.label).font(.pulse(size: 13)).foregroundColor(Pulse.textTertiary).lineLimit(1).minimumScaleFactor(0.7)
                    }.frame(maxWidth: .infinity)
                }
            }
            if vm.meals.isEmpty, !yesterdayMeals.isEmpty {
                Button {
                    for m in yesterdayMeals {
                        vm.addMeal(name: m.name, food: m.food, protein: m.protein, calories: m.calories,
                                   context: modelContext, copyingMacrosFrom: m)
                    }
                    yesterdayMeals = []
                    Haptics.success()
                } label: {
                    Label(Tr.f("Copy yesterday's %lld meals", yesterdayMeals.count), systemImage: "doc.on.doc")
                        .font(.pulse(size: 13, weight: .semibold)).foregroundColor(Pulse.nutrition).frame(minHeight: 44)
                }
            }
            if let hint = mealHint { Text(hint).font(.pulse(.caption)).foregroundColor(Pulse.textSecondary) }
        }
        .payaCard(padding: 14)
        .task { load() }
    }

    /// Soft per-meal hint: ranges, never pass/fail (ISSN 0.25 g/kg, Schoenfeld & Aragon ~0.4 g/kg per meal).
    private var mealHint: String? {
        let bw = appState.profile.currentWeightKg
        guard bw > 0, let log = vm.todaysLog, log.totalProtein < log.proteinTarget else { return nil }
        let lo = Int((0.25 * bw).rounded()), hi = Int((0.4 * bw).rounded())
        let left = Int(log.proteinTarget - log.totalProtein)
        if let big = vm.meals.map(\.protein).max(), big > Double(hi) * 1.6 {
            return Tr.f("Tip: spreading protein over 3-5 meals (about %lld-%lld g each) works well. Your daily total matters most.", lo, hi)
        }
        return Tr.f("Next meal: about %lld-%lld g protein fits well. %lld g left today.", lo, hi, left)
    }

    private func load() {
        let cal = Calendar.current
        let pid = ActiveProfile.id
        let start = cal.date(byAdding: .day, value: -6, to: cal.startOfDay(for: .now)) ?? .now
        let logs = (try? modelContext.fetch(FetchDescriptor<NutritionLog>(
            predicate: #Predicate<NutritionLog> { $0.profileId == pid && $0.date >= start }))) ?? []
        var out: [(label: String, protein: Double, target: Double)] = []
        for i in 0..<7 {
            let day = cal.date(byAdding: .day, value: i, to: start) ?? start
            let l = logs.first { cal.isDate($0.date, inSameDayAs: day) }
            out.append((day.formatted(.dateTime.weekday(.abbreviated)), l?.totalProtein ?? 0, l?.proteinTarget ?? appState.profile.proteinTargetG))
        }
        days = out
        if let y = cal.date(byAdding: .day, value: -1, to: cal.startOfDay(for: .now)),
           let yl = logs.first(where: { cal.isDate($0.date, inSameDayAs: y) }) {
            yesterdayMeals = yl.meals.sorted { $0.loggedAt < $1.loggedAt }
        }
    }
}

// MARK: - Micronutrient coverage (honest about missing data)

struct MicronutrientWeekCard: View {
    var modelContext: ModelContext

    // FDA Daily Values (adults) used as a simple reference, not a personal recommendation.
    private struct Item { let name: String; let unit: String; let dv: Double; let value: (MealLog) -> Double }
    private let items: [Item] = [
        Item(name: "Fiber", unit: "g", dv: 28, value: { $0.fiberG }),
        Item(name: "Iron", unit: "mg", dv: 18, value: { $0.ironMg }),
        Item(name: "Calcium", unit: "mg", dv: 1300, value: { $0.calciumMg }),
        Item(name: "Magnesium", unit: "mg", dv: 420, value: { $0.magnesiumMg }),
        Item(name: "Zinc", unit: "mg", dv: 11, value: { $0.zincMg }),
        Item(name: "Vitamin D", unit: "mcg", dv: 20, value: { $0.vitaminDMcg }),
        Item(name: "Potassium", unit: "mg", dv: 4700, value: { $0.potassiumMg }),
    ]

    @State private var rows: [(String, Double)] = []
    @State private var coverageDays = 0

    var body: some View {
        if coverageDays > 0 {
            VStack(alignment: .leading, spacing: 8) {
                Text(Tr.t("Micronutrients this week")).font(.pulse(size: 15, weight: .bold))
                ForEach(Array(rows.enumerated()), id: \.offset) { _, r in
                    HStack {
                        Text(Tr.t(r.0)).font(.pulse(size: 13)).frame(width: 96, alignment: .leading)
                        GeometryReader { g in
                            ZStack(alignment: .leading) {
                                Capsule().fill(Pulse.nutrition.opacity(0.12))
                                Capsule().fill(r.1 >= 0.9 ? Pulse.positive : Pulse.nutrition).frame(width: g.size.width * CGFloat(min(1, max(0, r.1))))
                            }
                        }.frame(height: 8)
                        Text(r.1 > 1 ? Tr.t("Above target") : "\(Int(r.1 * 100))%")
                            .font(.pulse(size: 13)).foregroundColor(Pulse.textTertiary)
                            .lineLimit(1).minimumScaleFactor(0.7)
                            .frame(width: 84, alignment: .trailing)
                    }
                }
                Text(Tr.f(coverageDays == 1 ? "Average of the %lld day with micronutrient data, vs FDA Daily Values. Food databases often miss micronutrients, so low bars may just mean missing data. Not medical advice." : "Average of the %lld days with micronutrient data, vs FDA Daily Values. Food databases often miss micronutrients, so low bars may just mean missing data. Not medical advice.", coverageDays))
                    .font(.pulse(size: 13)).foregroundColor(Pulse.textTertiary)
            }
            .payaCard(padding: 14)
        } else {
            Color.clear.frame(height: 0).task { load() }
        }
    }
    // Loads on first appear in both branches.
    init(modelContext: ModelContext) { self.modelContext = modelContext }

    private func load() {
        let pid = ActiveProfile.id
        let start = Calendar.current.date(byAdding: .day, value: -6, to: Calendar.current.startOfDay(for: .now)) ?? .now
        let logs = (try? modelContext.fetch(FetchDescriptor<NutritionLog>(
            predicate: #Predicate<NutritionLog> { $0.profileId == pid && $0.date >= start }))) ?? []
        // A day has micronutrient data if any meal stored at least one micronutrient.
        let dayLogs = logs.filter { l in l.meals.contains { m in items.contains { $0.value(m) > 0 } } }
        coverageDays = dayLogs.count
        guard coverageDays > 0 else { return }
        rows = items.map { it in
            let perDay = dayLogs.map { l in l.meals.reduce(0.0) { $0 + it.value($1) } }
            let avg = perDay.reduce(0, +) / Double(perDay.count)
            return (it.name, avg / it.dv)
        }
    }
}

// MARK: - Weight trend and rate coach

struct WeightTrendCard: View {
    var modelContext: ModelContext
    @Environment(AppState.self) private var appState

    @State private var trendKg: Double?
    @State private var ratePctPerWeek: Double?
    @State private var count = 0

    var body: some View {
        Group {
            if let trendKg, let rate = ratePctPerWeek, count >= 4 {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("Weight trend").font(.pulse(size: 15, weight: .bold))
                        Spacer()
                        Text(String(format: "%.1f \(Tr.t("kg"))", trendKg)).font(.pulse(size: 15, weight: .semibold))
                    }
                    Text(Tr.f("%+.2f%% per week (smoothed over %lld weigh-ins)", rate, count)).font(.pulse(.caption)).foregroundColor(Pulse.textSecondary)
                    Text(advice(rate)).font(.pulse(.caption)).fixedSize(horizontal: false, vertical: true)
                    Text("Daily weight is noisy; the smoothed trend is what counts. Ranges are common coaching conventions, not rules.")
                        .font(.pulse(.caption)).foregroundColor(Pulse.textTertiary)
                }
                .payaCard(padding: 14)
            } else {
                Color.clear.frame(height: 0)
            }
        }
        .task { load() }
    }

    private func advice(_ rate: Double) -> String {
        let goal = appState.profile.goal
        let wantsGain = goal == .hypertrophy || goal == .strength
        if abs(rate) < 0.1 { return wantsGain ? Tr.t("Weight is steady. If you want to gain muscle, a small calorie bump may help.") : Tr.t("Weight is steady, which suits maintenance.") }
        if wantsGain {
            if rate > 0.5 { return Tr.t("Gaining a bit fast (over ~0.5%/week). A slightly smaller surplus keeps more of it as muscle.") }
            if rate > 0 { return Tr.t("A gentle gain (about 0.25-0.5%/week) is a common lean-bulk pace. You're on it.") }
            return Tr.t("Weight is dropping while you aim to build. Consider eating a little more.")
        }
        if rate < -1.0 { return Tr.t("Losing faster than ~1%/week. Eat a little more to protect muscle and energy.") }
        if rate < 0 { return Tr.t("A steady loss (about 0.5-1%/week) is a common pace that keeps muscle. You're on it.") }
        return Tr.t("Weight is rising. If fat loss is the goal, a small calorie reduction could help.")
    }

    private func load() {
        let pid = ActiveProfile.id
        let start = Calendar.current.date(byAdding: .day, value: -28, to: .now) ?? .now
        let w = (try? modelContext.fetch(FetchDescriptor<BodyWeightLog>(
            predicate: #Predicate<BodyWeightLog> { $0.profileId == pid && $0.date >= start },
            sortBy: [SortDescriptor(\.date)]))) ?? []
        count = w.count
        guard w.count >= 4, let first = w.first, let last = w.last else { return }
        // Safety: skip coaching when BMI is very low.
        let h = appState.profile.heightCm / 100
        if h > 0, last.weightKg / (h * h) < 18.5 { count = 0; return }
        var s = first.weightKg
        for x in w.dropFirst() { s = 0.3 * x.weightKg + 0.7 * s }
        trendKg = s
        let days = max(1, Calendar.current.dateComponents([.day], from: first.date, to: last.date).day ?? 1)
        let firstSmoothed = first.weightKg
        ratePctPerWeek = ((s - firstSmoothed) / firstSmoothed) * 100 / (Double(days) / 7)
    }
}

// MARK: - Energy vs protein & sleep (associations only)

/// Compares your self-rated energy on days you hit your protein target (and slept 7h+) with other days.
/// Shows nothing until there is enough data. This is an association in YOUR data, not a cause.
struct EnergyFoodCard: View {
    var modelContext: ModelContext
    @State private var lines: [String] = []

    var body: some View {
        Group {
            if !lines.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 6) {
                        Image(systemName: "bolt.heart.fill").foregroundColor(Pulse.nutrition)
                        Text(Tr.t("Energy and your habits")).font(.pulse(size: 15, weight: .bold))
                    }
                    ForEach(lines, id: \.self) { Text($0).font(.pulse(size: 13)) }
                    Text(Tr.t("Patterns in your own check-ins. Not a cause, just something to watch."))
                        .font(.pulse(.caption)).foregroundColor(Pulse.textTertiary)
                }
                .payaCard(padding: 14)
            } else { Color.clear.frame(height: 0) }
        }
        .task { load() }
    }

    private func load() {
        let pid = ActiveProfile.id
        let cal = Calendar.current
        let since = cal.date(byAdding: .day, value: -60, to: Date()) ?? Date()
        let checks = (try? modelContext.fetch(FetchDescriptor<DailyCheckIn>(
            predicate: #Predicate<DailyCheckIn> { $0.profileId == pid && $0.date >= since }))) ?? []
        let nut = (try? modelContext.fetch(FetchDescriptor<NutritionLog>(
            predicate: #Predicate<NutritionLog> { $0.profileId == pid && $0.date >= since }))) ?? []
        let health = (try? modelContext.fetch(FetchDescriptor<HealthLog>(
            predicate: #Predicate<HealthLog> { $0.profileId == pid && $0.date >= since }))) ?? []
        let protein = Dictionary(nut.map { (cal.startOfDay(for: $0.date), $0) }, uniquingKeysWith: { a, _ in a })
        let sleep = Dictionary(health.map { (cal.startOfDay(for: $0.date), $0.sleepHours) }, uniquingKeysWith: { a, _ in a })

        func compare(_ label: String, _ test: (Date) -> Bool?) -> String? {
            var yes: [Double] = [], no: [Double] = []
            for c in checks {
                guard let r = test(cal.startOfDay(for: c.date)) else { continue }
                if r { yes.append(Double(c.energy)) } else { no.append(Double(c.energy)) }
            }
            guard yes.count >= 3, no.count >= 3, yes.count + no.count >= 10 else { return nil }
            let a = yes.reduce(0, +) / Double(yes.count), b = no.reduce(0, +) / Double(no.count)
            guard abs(a - b) >= 0.25 else { return nil }
            return String(format: Tr.t(a > b ? "Energy tends to be higher %@ (%.1f vs %.1f of 3)" : "Energy tends to be lower %@ (%.1f vs %.1f of 3)"), label, a, b)
        }
        var out: [String] = []
        if let l = compare(Tr.t("on days you hit your protein target"), { d in
            guard let n = protein[d], n.proteinTarget > 0, n.totalProtein > 0 else { return nil }
            return n.totalProtein >= n.proteinTarget * 0.95
        }) { out.append(l) }
        if let l = compare(Tr.t("after 7h+ of sleep"), { d in
            guard let h = sleep[d], h > 0 else { return nil }
            return h >= 7
        }) { out.append(l) }
        lines = out
    }
}
