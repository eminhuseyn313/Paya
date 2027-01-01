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
        // Dec 30 (Emin 5A ② + 6A ①): the header shows this food's own kcal (the day's "1973 kkal qalıb" is only in
        // the sticky strip now); "Yenidən əlavə et" is a 40 pt round ↻ button on the right of the food row;
        // "Yemək əlavə et" and "Boşqab" are two outlined pills under it.
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                // Jan 1 2027: the header read like a logged meal ("Dinner 310 kcal" while Today showed 0).
                Text(verbatim: pick == nil ? mealName : mealName + " · " + Tr.t("Add again"))
                    .font(.pulse(size: 13)).foregroundColor(Pulse.textSecondary)
                Spacer()
                if let e = pick {
                    Text(verbatim: Tr.f("%lld kcal", Int(e.nutrients.kcal.rounded())))
                        .font(.pulse(size: 13)).monospacedDigit().foregroundColor(Pulse.textSecondary)
                }
            }
            if let e = pick {
                HStack(spacing: 12) {
                    MealIconTile(emoji: e.emoji, name: e.name)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(verbatim: Tr.t(e.name)).font(.pulse(size: 15, weight: .semibold))
                            .foregroundColor(Pulse.textPrimary).lineLimit(1).minimumScaleFactor(0.85)
                        Text(verbatim: e.amountText + " · " + Tr.f("%lld kcal", Int(e.nutrients.kcal.rounded())))
                            .font(.pulse(size: 13)).foregroundColor(Pulse.textSecondary).lineLimit(1).minimumScaleFactor(0.85)
                    }
                    Spacer(minLength: 4)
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
                        Image(systemName: done == e.key ? "checkmark" : "arrow.triangle.2.circlepath")
                            .font(.pulse(size: 18, weight: .semibold))
                            .foregroundColor(done == e.key ? Pulse.positive : Pulse.nutrition)
                            .frame(width: 40, height: 40)
                            .overlay(Circle().stroke(done == e.key ? Pulse.positive.opacity(0.5) : Color(hex: "5B4A1F"), lineWidth: 1.5))
                            .frame(width: 44, height: 44).contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .disabled(done == e.key)
                    .accessibilityLabel(Text(verbatim: done == e.key ? Tr.t("Added") : Tr.t("Add again")))
                }
            }
            HStack(spacing: 8) {
                pill(Tr.t("Add food"), "plus", action: onOpenSearch)
                if let onOpenPlate {
                    pill(NCopy.t("Plate", "Boşqab"), "circle.circle", action: onOpenPlate)
                }
                Spacer(minLength: 0)
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 12)
        .background(RoundedRectangle(cornerRadius: 20).fill(Pulse.surfaceFallback))
    }

    private func pill(_ title: String, _ icon: String, action: @escaping () -> Void) -> some View {
        Button { Haptics.light(); action() } label: {
            Label(title, systemImage: icon)
                .font(.pulse(size: 15, weight: .semibold)).foregroundColor(Pulse.textPrimary)
                .lineLimit(1)
                .padding(.horizontal, 14).frame(minHeight: 36)
                .overlay(Capsule().stroke(Color.adaptive(dark: "2F3446", light: "D3D8E1"), lineWidth: 1.5))
                .frame(minHeight: 44).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
