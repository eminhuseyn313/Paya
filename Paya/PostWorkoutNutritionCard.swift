import SwiftUI
import SwiftData

struct PostWorkoutNutritionCard: View {

    @Environment(AppState.self) private var appState
    var session: TrainingSession

    private var intensity: SessionIntensity {
        let vol = session.exercises.reduce(0.0) { t, ex in
            t + ex.sets.filter(\.isCompleted).reduce(0.0) { $0 + $1.volumeKg }
        }
        let duration = session.durationMinutes
        let trimp = session.sessionTrimpScore ?? 0

        if trimp > 150 || vol > 15000 || duration > 75 { return .high }
        if trimp > 80 || vol > 8000 || duration > 45 { return .moderate }
        return .light
    }

    private var bw: Double {
        appState.profile.currentWeightKg > 0 ? appState.profile.currentWeightKg : 75
    }

    private var proteinTarget: Int {
        switch intensity {
        case .high: return Int(bw * 0.5)
        case .moderate: return Int(bw * 0.4)
        case .light: return Int(bw * 0.3)
        }
    }

    private var carbTarget: Int {
        switch intensity {
        case .high: return Int(bw * 0.8)
        case .moderate: return Int(bw * 0.5)
        case .light: return Int(bw * 0.3)
        }
    }

    private var windowMinutes: Int {
        switch intensity {
        case .high: return 30
        case .moderate: return 60
        case .light: return 90
        }
    }

    /// Dec 30 (Emin, "Qidalanma · məşqdən sonra: B · Bir yemək təklifi", MacroFactor / Lifesum):
    /// one suggested meal at a time with bars against the targets, "Qeyd et" / "Başqa", a timer chip.
    /// The full advice text and all three meals (each with Qeyd et) open from the header.
    var vm: NutritionViewModel? = nil
    @Environment(\.modelContext) private var modelContext
    @State private var page = 0
    @State private var logged: Set<Int> = []
    @State private var showAll = false

    var body: some View {
        let meals = suggestions
        let i = min(max(0, page), max(0, meals.count - 1))
        VStack(alignment: .leading, spacing: 12) {
            Button { Haptics.light(); showAll = true } label: { header }
                .buttonStyle(.plain)
                .accessibilityHint(Text(verbatim: NCopy.t("Shows the advice and all suggestions", "Məsləhəti və bütün təklifləri göstərir")))
            if !meals.isEmpty {
                TabView(selection: $page) {
                    ForEach(Array(meals.enumerated()), id: \.offset) { idx, m in
                        hero(m).tag(idx)
                    }
                }
                .tabViewStyle(.page(indexDisplayMode: .never))
                .frame(height: 84)
                HStack(spacing: 12) {
                    Button { log(meals[i], index: i) } label: {
                        Text(verbatim: logged.contains(i) ? NCopy.t("Logged", "Qeyd edildi") : NCopy.t("Log it", "Qeyd et"))
                            .font(.pulse(size: 15, weight: .semibold))
                            .foregroundColor(logged.contains(i) ? Pulse.positive : Pulse.nutrition)
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .background(RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .stroke(logged.contains(i) ? Pulse.positive : Pulse.nutrition, lineWidth: 1.5))
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(PulsePress())
                    .disabled(vm == nil || logged.contains(i))
                    Button { Haptics.select(); withAnimation(Pulse.Motion.standard) { page = (i + 1) % meals.count } } label: {
                        Label(NCopy.t("Another", "Başqa"), systemImage: "arrow.left.arrow.right")
                            .font(.pulse(size: 15, weight: .semibold)).foregroundColor(Pulse.textPrimary)
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Pulse.surfaceElevatedFallback))
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(PulsePress())
                }
                HStack(spacing: 6) {
                    ForEach(0..<meals.count, id: \.self) { d in
                        Circle().fill(d == i ? Pulse.textPrimary : Pulse.textDisabled).frame(width: 6, height: 6)
                    }
                }
                .frame(maxWidth: .infinity)
                .accessibilityHidden(true)
            }
        }
        .payaCard(padding: 16)
        .sheet(isPresented: $showAll) { allSheet(meals) }
    }

    private var header: some View {
        HStack(spacing: 8) {
            Text(verbatim: NCopy.t("After your workout", "Məşqdən sonra"))
                .font(.pulse(size: 17, weight: .bold)).foregroundColor(Pulse.textPrimary)
                .lineLimit(1).minimumScaleFactor(0.85)
            Text(intensity.label)
                .font(.pulse(size: 12, weight: .bold)).foregroundColor(Pulse.onFill)
                .padding(.horizontal, 8).frame(height: 24)
                .background(Capsule().fill(intensity.color))
            Spacer(minLength: 4)
            // Minutes left in the eating window after the workout ended (session.date is when it was finished).
            TimelineView(.periodic(from: .now, by: 30)) { ctx in
                let left = windowMinutes - Int(ctx.date.timeIntervalSince(session.date) / 60)
                HStack(spacing: 4) {
                    Image(systemName: "timer").font(.pulse(size: 12, weight: .bold))
                    Text(verbatim: left > 0 ? NCopy.f("%lld min", "%lld dəq", left) : NCopy.t("Window passed", "Vaxt bitdi"))
                        .font(.pulse(size: 13, weight: .semibold)).monospacedDigit().lineLimit(1)
                }
                .foregroundColor(left > 0 ? Color(hex: "FFB08F") : Pulse.textSecondary)
                .padding(.horizontal, 10).frame(height: 28)
                .background(Capsule().fill(left > 0 ? Color(hex: "3A2016") : Pulse.surfaceElevatedFallback))
            }
        }
        .frame(minHeight: 44)
        .contentShape(Rectangle())
    }

    private func hero(_ m: PostMeal) -> some View {
        HStack(spacing: 12) {
            Text(verbatim: m.emoji).font(.system(size: 38))
                .frame(width: 80, height: 80)
                .background(RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(LinearGradient(colors: [Pulse.nutrition.opacity(0.22), Pulse.surfaceElevatedFallback],
                                         startPoint: .topLeading, endPoint: .bottomTrailing)))
            VStack(alignment: .leading, spacing: 6) {
                Text(verbatim: m.name).font(.pulse(size: 15, weight: .bold)).foregroundColor(Pulse.textPrimary)
                    .lineLimit(1).minimumScaleFactor(0.8)
                barRow(NCopy.t("Protein", "Zülal"), m.protein, proteinTarget, Pulse.hydration)
                barRow(NCopy.t("Carbs", "Karbohidrat"), m.carbs, carbTarget, Pulse.nutrition)
                HStack(spacing: 8) {
                    Text(verbatim: NCopy.t("Fat", "Yağ")).font(.pulse(size: 12)).foregroundColor(Pulse.textSecondary)
                        .frame(width: 72, alignment: .leading)
                    Text(verbatim: NCopy.t("low", "az")).font(.pulse(size: 12, weight: .semibold)).foregroundColor(Pulse.vitalsText)
                    Spacer(minLength: 0)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private func barRow(_ label: String, _ value: Int, _ target: Int, _ color: Color) -> some View {
        HStack(spacing: 8) {
            Text(verbatim: label).font(.pulse(size: 12)).foregroundColor(Pulse.textSecondary)
                .lineLimit(1).minimumScaleFactor(0.8).frame(width: 72, alignment: .leading)
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(Pulse.ink.opacity(0.08))
                    Capsule().fill(color).frame(width: g.size.width * min(1, Double(value) / Double(max(1, target))))
                }
            }
            .frame(height: 6)
            Text(verbatim: "\(value)/\(target)").font(.pulse(size: 12)).monospacedDigit().foregroundColor(Pulse.textSecondary)
                .lineLimit(1).minimumScaleFactor(0.7).frame(width: 44, alignment: .trailing)
        }
    }

    private func allSheet(_ meals: [PostMeal]) -> some View {
        NutritionCardSheet(title: NCopy.t("After your workout", "Məşqdən sonra")) {
            VStack(alignment: .leading, spacing: 8) {
                Text(Tr.f("Eat within %lld min to help recovery", windowMinutes))
                    .font(.pulse(size: 15, weight: .semibold)).foregroundColor(Pulse.textPrimary)
                Text(Tr.t("Prioritize fast-digesting protein + carbs. Delay fat to avoid slowing absorption."))
                    .font(.pulse(size: 14)).foregroundColor(Pulse.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                Text(verbatim: NCopy.f("Target: %lld g protein · %lld g carbs · low fat", "Hədəf: %lld q zülal · %lld q karbohidrat · az yağ",
                                       proteinTarget, carbTarget))
                    .font(.pulse(size: 13)).foregroundColor(Pulse.textSecondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            ForEach(Array(meals.enumerated()), id: \.offset) { idx, m in
                HStack(spacing: 12) {
                    Text(verbatim: m.emoji).font(.system(size: 26))
                        .frame(width: 44, height: 44)
                        .background(RoundedRectangle(cornerRadius: 14).fill(Pulse.surfaceElevatedFallback))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(verbatim: m.name).font(.pulse(size: 15, weight: .semibold)).foregroundColor(Pulse.textPrimary)
                        Text(verbatim: NCopy.f("%lld kcal · %lld g protein", "%lld kkal · %lld q zülal", m.kcal, m.protein))
                            .font(.pulse(size: 13)).foregroundColor(Pulse.textSecondary)
                    }
                    Spacer(minLength: 8)
                    Button { log(m, index: idx) } label: {
                        Text(verbatim: logged.contains(idx) ? NCopy.t("Logged", "Qeyd edildi") : NCopy.t("Log it", "Qeyd et"))
                            .font(.pulse(size: 14, weight: .semibold))
                            .foregroundColor(logged.contains(idx) ? Pulse.positive : Pulse.nutrition)
                            .padding(.horizontal, 12).frame(minHeight: 44)
                    }
                    .buttonStyle(.plain)
                    .disabled(vm == nil || logged.contains(idx))
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func log(_ m: PostMeal, index: Int) {
        guard let vm else { return }
        let n = FoodNutrients(kcal: Double(m.kcal), protein: Double(m.protein), carbs: Double(m.carbs), fat: Double(m.fat))
        _ = vm.logQuickFood(food: m.name, nutrients: n, context: modelContext)
        vm.load(context: modelContext)
        logged.insert(index)
        Haptics.success()
    }

    /// Typical values for the whole plate (USDA-style per-food values added up, rounded).
    private var suggestions: [PostMeal] {
        switch intensity {
        case .high:
            return [
                PostMeal(emoji: "🥤", name: NCopy.t("Whey shake, banana, honey", "Zərdab kokteyli, banan, bal"), protein: 33, carbs: 48, fat: 2, kcal: 330),
                PostMeal(emoji: "🍚", name: NCopy.t("Rice, chicken breast, juice", "Düyü, toyuq döşü, şirə"), protein: 44, carbs: 82, fat: 5, kcal: 570),
                PostMeal(emoji: "🥣", name: NCopy.t("Greek yogurt, granola, berries", "Yunan qatığı, qranola, giləmeyvə"), protein: 25, carbs: 44, fat: 9, kcal: 355)
            ]
        case .moderate:
            return [
                PostMeal(emoji: "🥤", name: NCopy.t("Protein shake, rice cakes", "Protein kokteyli, düyü çörəyi"), protein: 25, carbs: 18, fat: 2, kcal: 190),
                PostMeal(emoji: "🥚", name: NCopy.t("Eggs, toast, fruit", "Yumurta, tost, meyvə"), protein: 16, carbs: 40, fat: 12, kcal: 330),
                PostMeal(emoji: "🥣", name: NCopy.t("Cottage cheese, crackers", "Kəsmik, kraker"), protein: 25, carbs: 29, fat: 8, kcal: 300)
            ]
        case .light:
            return [
                PostMeal(emoji: "🍫", name: NCopy.t("Protein bar, apple", "Protein batonu, alma"), protein: 20, carbs: 49, fat: 7, kcal: 325),
                PostMeal(emoji: "🥤", name: NCopy.t("Protein smoothie", "Protein smuzisi"), protein: 32, carbs: 40, fat: 8, kcal: 345),
                PostMeal(emoji: "🥚", name: NCopy.t("Boiled eggs, fruit", "Qaynadılmış yumurta, meyvə"), protein: 14, carbs: 28, fat: 11, kcal: 260)
            ]
        }
    }
}

private struct PostMeal {
    let emoji: String
    let name: String
    let protein: Int
    let carbs: Int
    let fat: Int
    let kcal: Int
}

private enum SessionIntensity {
    case light, moderate, high

    var label: String {
        switch self {
        case .light: return Tr.t("Light")
        case .moderate: return Tr.t("Moderate")
        case .high: return Tr.t("Intense")
        }
    }

    var color: Color {
        switch self {
        case .light: return Pulse.positive
        case .moderate: return Pulse.nutrition
        case .high: return Pulse.warning
        }
    }
}
