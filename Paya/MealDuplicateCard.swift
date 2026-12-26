import SwiftUI
import SwiftData

/// "Same meal saved twice" prompt: same food + same calories within 12 hours.
/// The user decides: remove the repeat, or confirm both are real.
struct MealDuplicateCard: View {
    var vm: NutritionViewModel
    @Environment(\.modelContext) private var modelContext

    private static let ackKey = "meal_duplicate_ack_v1"

    // Kept in @State so tapping "Both are right" redraws the card at once (it used to read only
    // UserDefaults, which SwiftUI cannot watch, so the card stayed on screen).
    @State private var acknowledged: Set<String> = Set(UserDefaults.standard.stringArray(forKey: "meal_duplicate_ack_v1") ?? [])

    /// (first, repeat) of the first suspicious pair that was not acknowledged.
    private var pair: (MealLog, MealLog)? {
        guard let meals = vm.todaysLog?.meals else { return nil }
        let sorted = meals.sorted { $0.loggedAt < $1.loggedAt }
        let ack = acknowledged
        for i in sorted.indices {
            for j in sorted.indices where j > i {
                let a = sorted[i], b = sorted[j]
                guard b.loggedAt.timeIntervalSince(a.loggedAt) <= 12 * 3600 else { continue }
                guard a.food.lowercased() == b.food.lowercased(),
                      abs(a.calories - b.calories) < 1, abs(a.protein - b.protein) < 0.5 else { continue }
                if ack.contains(b.id.uuidString) { continue }
                return (a, b)
            }
        }
        return nil
    }

    private func timeText(_ d: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_GB")   // 24-hour clock
        f.dateFormat = "HH:mm"
        return f.string(from: d)
    }

    var body: some View {
        if let (a, b) = pair {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 8) {
                    Image(systemName: "doc.on.doc.fill").foregroundColor(Pulse.warning)
                    Text(verbatim: Tr.t("Saved twice?"))
                        .font(.pulse(size: 17, weight: .bold))
                        .foregroundColor(Pulse.textPrimary)
                }
                Text(verbatim: Tr.f("%@ at %@ and again at %@ (%lld kcal each).",
                                    a.food, timeText(a.loggedAt), timeText(b.loggedAt), Int(a.calories)))
                    .font(.pulse(size: 15))
                    .foregroundColor(Pulse.textSecondary)
                HStack(spacing: 10) {
                    Button {
                        Haptics.medium()
                        vm.deleteMeal(b, context: modelContext)
                    } label: {
                        Text(verbatim: Tr.t("Remove the repeat"))
                            .font(.pulse(size: 15, weight: .semibold))
                            .foregroundColor(Pulse.onFill)
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .background(Pulse.warning)
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                    }
                    Button {
                        Haptics.light()
                        acknowledged.insert(b.id.uuidString)
                        UserDefaults.standard.set(Array(acknowledged), forKey: Self.ackKey)
                    } label: {
                        Text(verbatim: Tr.t("Both are right"))
                            .font(.pulse(size: 15, weight: .semibold))
                            .foregroundColor(Pulse.textPrimary)
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .background(Pulse.surfaceFallback)
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                    }
                }
            }
            .pulseSurface(padding: 16)
        }
    }
}
