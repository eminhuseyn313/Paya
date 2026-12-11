import SwiftUI
import SwiftData

/// "Close the gap": shows what is left of today's protein and offers up to 3 one-tap options from the
/// user's OWN recents and saved meals (closest to the remaining protein, sensible calories). A range,
/// not a pass/fail: total daily protein matters more than any single meal (Morton 2018; Schoenfeld & Aragon 2018).
struct CloseTheGapCard: View {
    var vm: NutritionViewModel
    var modelContext: ModelContext

    private struct Option: Identifiable {
        let id = UUID()
        let name: String
        let protein: Double
        let calories: Double
        let log: () -> Void
    }

    private var remaining: Double {
        guard let log = vm.todaysLog else { return 0 }
        return max(0, log.proteinTarget - log.totalProtein)
    }
    private var caloriesLeft: Double {
        guard let log = vm.todaysLog else { return .infinity }
        return max(0, log.calorieTarget - log.totalCalories)
    }

    private var options: [Option] {
        guard remaining >= 15 else { return [] }
        // Aim for a sensible single-meal dose: 20-40 g, but never more than what is left (+10 g).
        let ideal = min(max(remaining, 20), 40)
        var pool: [Option] = []
        var seen = Set<String>()
        for m in vm.recentMeals where m.protein >= 12 && m.calories <= max(caloriesLeft + 150, 300) {
            let key = m.food.lowercased()
            guard seen.insert(key).inserted else { continue }
            pool.append(Option(name: m.food, protein: m.protein, calories: m.calories) { vm.logMealFromRecent(m, context: modelContext) })
        }
        for t in vm.customTemplates where t.protein >= 12 && t.calories <= max(caloriesLeft + 150, 300) {
            let key = t.food.lowercased()
            guard seen.insert(key).inserted else { continue }
            pool.append(Option(name: t.name, protein: t.protein, calories: t.calories) { vm.logMealFromCustomTemplate(t, context: modelContext) })
        }
        return Array(pool.filter { $0.protein <= remaining + 10 }
            .sorted { abs($0.protein - ideal) < abs($1.protein - ideal) }
            .prefix(3))
    }

    var body: some View {
        let opts = options
        if !opts.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 6) {
                    Image(systemName: "target").foregroundColor(Pulse.nutrition)
                    Text(Tr.t("Close the gap")).font(.pulse(size: 15, weight: .bold))
                    Spacer()
                    Text(Tr.f("%lld g protein left", Int(remaining))).font(.pulse(size: 13, weight: .semibold)).foregroundColor(Pulse.textSecondary)
                }
                ForEach(opts) { o in
                    Button {
                        o.log()
                        Haptics.success()
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(verbatim: o.name).font(.pulse(.caption)).foregroundColor(Pulse.textPrimary).lineLimit(1)
                                Text(o.calories > 0 ? Tr.f("%lld g protein · %lld kcal", Int(o.protein), Int(o.calories)) : Tr.f("%lld g protein", Int(o.protein))).font(.pulse(.caption)).foregroundColor(Pulse.textTertiary)
                            }
                            Spacer()
                            Image(systemName: "plus.circle.fill").foregroundColor(Pulse.nutrition).frame(minWidth: 44, minHeight: 44)
                        }
                        .padding(10)
                        .background(Pulse.surfaceElevatedFallback)
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                    }
                    .buttonStyle(.plain)
                }
                Text(Tr.t("From your own foods. A guide, not a rule: your daily total matters most."))
                    .font(.pulse(.caption)).foregroundColor(Pulse.textTertiary)
            }
            .payaCard(padding: 14)
        }
    }
}
