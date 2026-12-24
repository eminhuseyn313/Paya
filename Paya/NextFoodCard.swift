import SwiftUI
import SwiftData

/// Qida E2 · Ağıllı: one card = the next meal and the food you most likely want now (one tap logs it again).
/// Top line is the meal clock ("Lunch · 12:30"), the number is calories left, the button is the hero action.
struct NextFoodCard: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(AppState.self) private var appState
    var vm: NutritionViewModel
    var onOpenSearch: () -> Void
    /// Backlog V1 A: opens the plate. Nil hides the button (other screens keep the card as it was).
    var onOpenPlate: (() -> Void)? = nil
    @State private var done: String?

    private var hour: Int { Calendar.current.component(.hour, from: Date()) }

    private var mealName: String {
        switch hour {
        case 4..<11: return Tr.t("Breakfast")
        case 11..<16: return Tr.t("Lunch")
        case 16..<21: return Tr.t("Dinner")
        default: return Tr.t("Snack")
        }
    }

    private var leftKcal: Int {
        let eaten = vm.todaysLog?.totalCalories ?? 0
        return max(0, Int((appState.todayCalorieTarget - eaten).rounded()))
    }

    var body: some View {
        let pick = FoodMemoryStore.ranked(limit: 1).first
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label(mealName, systemImage: "clock.fill")
                    .font(.pulse(size: 13, weight: .semibold)).foregroundColor(Pulse.textSecondary)
                Spacer()
                Text(verbatim: Tr.f("%lld kcal left", leftKcal))
                    .font(.pulse(size: 13, weight: .bold, design: .rounded)).foregroundColor(Pulse.nutrition)
            }
            if let e = pick {
                HStack(spacing: 12) {
                    Text(verbatim: e.emoji).font(.system(size: 34))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(verbatim: Tr.t(e.name)).font(.pulse(size: 17, weight: .bold, design: .rounded))
                            .foregroundColor(Pulse.textPrimary).lineLimit(1)
                        Text(verbatim: Tr.f("%@ · %lld kcal", e.amountText, Int(e.nutrients.kcal.rounded())))
                            .font(.pulse(size: 13)).foregroundColor(Pulse.textSecondary).lineLimit(1)
                    }
                    Spacer(minLength: 0)
                }
                Button {
                    let n = e.nutrients
                    _ = vm.logQuickFood(food: "\(e.name) · \(e.amountText)", nutrients: n,
                                        micros: FoodMicros.forFood(id: e.key, grams: e.grams), context: modelContext)
                    if let food = QuickFoodCatalog.food(id: e.key) {
                        FoodMemoryStore.remember(food: food, grams: e.grams, amountText: e.amountText)
                    }
                    vm.load(context: modelContext)
                    done = e.key
                    Haptics.success()
                } label: {
                    Text(done == e.key ? Tr.t("Added") : Tr.t("Add again"))
                        .font(.pulse(size: 16, weight: .bold, design: .rounded))
                        .foregroundColor(.black).frame(maxWidth: .infinity, minHeight: 48)
                        .background(RoundedRectangle(cornerRadius: 16).fill(done == e.key ? Pulse.positive : Pulse.nutrition))
                }
                .buttonStyle(.plain)
                .disabled(done == e.key)
            }
            HStack(spacing: 8) {
                Button(action: onOpenSearch) {
                    Label(Tr.t("Add food"), systemImage: "plus")
                        .font(.pulse(size: 15, weight: .semibold)).foregroundColor(Pulse.textPrimary)
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.plain)
                if let onOpenPlate {
                    Button(action: onOpenPlate) {
                        Label(NCopy.t("Plate", "Boşqab"), systemImage: "circle.circle")
                            .font(.pulse(size: 15, weight: .semibold)).foregroundColor(Pulse.textPrimary)
                            .frame(maxWidth: .infinity, minHeight: 44)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 22).fill(Pulse.surfaceFallback))
    }
}
