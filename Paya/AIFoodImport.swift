import SwiftUI
import SwiftData

// MARK: - AI recipe / restaurant dish estimator
//
// Paste a recipe (text or https link) or type a restaurant dish. The coach returns a
// LOW-MID-HIGH range, never one false-precise number. Quick-fix chips (extra oil, sauce,
// bigger/smaller portion) adjust the estimate. Only the text/link you enter is sent,
// after you confirm. Estimates are approximate.
struct AIFoodEstimate {
    var name: String
    var servings: Double
    var low: Macros, mid: Macros, high: Macros
    var assumptions: [String]
    struct Macros { var proteinG: Double; var calories: Double; var fatG: Double; var carbsG: Double }

    static func parse(_ json: String) -> AIFoodEstimate? {
        guard let data = json.data(using: .utf8),
              let o = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let per = o["perServing"] as? [String: Any] else { return nil }
        func m(_ k: String) -> Macros? {
            guard let d = per[k] as? [String: Any] else { return nil }
            func n(_ x: String) -> Double { (d[x] as? Double) ?? Double(d[x] as? Int ?? 0) }
            return Macros(proteinG: n("proteinG"), calories: n("calories"), fatG: n("fatG"), carbsG: n("carbsG"))
        }
        guard let lo = m("low"), let mi = m("mid"), let hi = m("high"), mi.calories > 0 else { return nil }
        return AIFoodEstimate(name: (o["name"] as? String) ?? "Meal", servings: (o["servings"] as? Double) ?? 1,
                              low: lo, mid: mi, high: hi, assumptions: (o["assumptions"] as? [String]) ?? [])
    }
}

struct AIFoodImportView: View {
    enum Mode: String, CaseIterable { case recipe = "Recipe", dish = "Restaurant dish" }
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    var vm: NutritionViewModel

    @State private var mode: Mode = .recipe
    @State private var input = ""
    @State private var showConsent = false
    @State private var loading = false
    @State private var error: String?
    @State private var est: AIFoodEstimate?
    // quick fixes
    @State private var extraOil = false
    @State private var sauce = false
    @State private var portion = 1.0

    private var adjusted: AIFoodEstimate.Macros {
        guard let e = est else { return .init(proteinG: 0, calories: 0, fatG: 0, carbsG: 0) }
        var m = e.mid
        m.proteinG *= portion; m.calories *= portion; m.fatG *= portion; m.carbsG *= portion
        if extraOil { m.calories += 120; m.fatG += 14 }
        if sauce { m.calories += 100; m.fatG += 8; m.carbsG += 6 }
        return m
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Picker("", selection: $mode) { ForEach(Mode.allCases, id: \.self) { Text(Tr.t($0.rawValue)).tag($0) } }
                        .pickerStyle(.segmented)
                    Text(Tr.t(mode == .recipe ? "Paste a recipe or an https link. You get per-serving numbers as a range." : "Type the dish, e.g. “chicken caesar wrap with fries”."))
                        .font(.pulse(.caption)).foregroundColor(Pulse.textTertiary)
                    TextField(Tr.t(mode == .recipe ? "Recipe text or link" : "Dish name"), text: $input, axis: .vertical)
                        .lineLimit(3...10)
                        .padding(12).background(Pulse.surfaceElevatedFallback, in: RoundedRectangle(cornerRadius: 12))
                    Button {
                        showConsent = true
                    } label: {
                        HStack { if loading { ProgressView() }; Text(Tr.t("Estimate")).bold() }
                            .frame(maxWidth: .infinity, minHeight: 46)
                    }
                    .buttonStyle(.borderedProminent).tint(Pulse.nutrition)
                    .disabled(input.trimmingCharacters(in: .whitespacesAndNewlines).count < 3 || loading)
                    if let error { Text(error).font(.pulse(.caption)).foregroundColor(.orange) }
                    if let e = est { review(e) }
                }
                .padding(16)
            }
            .navigationTitle(Tr.t("AI meal estimate"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarLeading) { Button(Tr.t("Close")) { dismiss() } } }
            .aiConsentDialog(
                isPresented: $showConsent,
                sendTitle: Tr.t("Send this text to the AI coach?"),
                sendLabel: Tr.t("Send and estimate"),
                detail: Tr.t("Only the text or link you typed is sent. No name, account or health data.")
            ) { Task { await run() } }
        }
    }

    @ViewBuilder private func review(_ e: AIFoodEstimate) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(e.name).font(.pulse(.headline))
            Text(String(format: Tr.t("Likely %d kcal (range %d–%d)"), Int(adjusted.calories), Int(e.low.calories), Int(e.high.calories + (extraOil ? 120 : 0) + (sauce ? 100 : 0))))
                .font(.pulse(size: 15, weight: .semibold))
            Text(String(format: Tr.t("Protein about %d g (range %d–%d)"), Int(adjusted.proteinG), Int(e.low.proteinG), Int(e.high.proteinG)))
                .font(.pulse(.bodySm)).foregroundColor(Pulse.hydrationText)
            Text(String(format: Tr.t("Fat %d g · Carbs %d g"), Int(adjusted.fatG), Int(adjusted.carbsG)))
                .font(.pulse(.caption)).foregroundColor(Pulse.textTertiary)
            ForEach(e.assumptions, id: \.self) { Text("• " + $0).font(.pulse(.caption)).foregroundColor(Pulse.textTertiary) }
            Text(Tr.t("Quick fixes")).font(.pulse(size: 13, weight: .bold))
            HStack {
                chip(Tr.t("+ cooking oil"), on: extraOil) { extraOil.toggle() }
                chip(Tr.t("+ sauce"), on: sauce) { sauce.toggle() }
                chip(Tr.t("Bigger"), on: portion > 1) { portion = portion > 1 ? 1 : 1.25 }
                chip(Tr.t("Smaller"), on: portion < 1) { portion = portion < 1 ? 1 : 0.75 }
            }
            Button {
                vm.addMeal(name: "Meal", food: e.name, protein: adjusted.proteinG.rounded(), calories: adjusted.calories.rounded(), context: modelContext)
                Haptics.success(); dismiss()
            } label: { Text(Tr.t("Log this meal")).bold().frame(maxWidth: .infinity, minHeight: 46) }
            .buttonStyle(.borderedProminent).tint(Pulse.positive)
            Text(Tr.t("AI estimates are approximate. Adjust to match what you ate.")).font(.pulse(.caption)).foregroundColor(Pulse.textTertiary)
        }
        .payaCard(padding: 14)
    }

    private func chip(_ t: String, on: Bool, _ a: @escaping () -> Void) -> some View {
        Button(action: a) {
            Text(t).font(.pulse(size: 13, weight: .semibold)).padding(.horizontal, 10).padding(.vertical, 7)
                .background(on ? Pulse.nutrition : Pulse.nutrition.opacity(0.12), in: Capsule())
                .foregroundColor(on ? .white : Pulse.nutrition)

.frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
}
    }

    private func run() async {
        loading = true; error = nil; est = nil; extraOil = false; sauce = false; portion = 1
        defer { loading = false }
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        var body: [String: Any] = ["task": mode == .recipe ? "recipe" : "menu"]
        if mode == .recipe, trimmed.lowercased().hasPrefix("https://"), !trimmed.contains(" ") { body["url"] = trimmed } else { body["text"] = trimmed }
        do {
            let raw = try await AIQuota.shared.askCoach(summary: body)
            if let r = AIFoodEstimate.parse(raw) { est = r } else { error = Tr.t("Could not read an estimate. Try pasting the ingredients.") }
        } catch is AIQuota.QuotaError {
            self.error = AIQuota.shared.calmMessage
        } catch {
            self.error = Tr.t("AI is unavailable right now. Sign in and try again.")
        }
    }
}
