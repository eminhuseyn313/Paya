import SwiftUI
import SwiftData

/// Your saved meals ranked by grams of protein per price unit, plus calories per gram of protein.
/// Uses only prices you entered; prices vary by place and time, so this is your own guide.
struct BestValueProteinCard: View {
    var modelContext: ModelContext
    @State private var rows: [(name: String, gPerUnit: Double, kcalPerG: Double)] = []

    var body: some View {
        Group {
            if !rows.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 6) {
                        Image(systemName: "banknote.fill").foregroundColor(Pulse.nutrition)
                        Text("Best-value protein").font(.subheadline.weight(.bold))
                    }
                    ForEach(Array(rows.prefix(5).enumerated()), id: \.offset) { i, r in
                        HStack {
                            Text("\(i + 1). \(r.name)").font(.pulse(size: 13, weight: .semibold)).lineLimit(1)
                            Spacer()
                            VStack(alignment: .trailing, spacing: 1) {
                                Text(String(format: "%.1f g per 1.00", r.gPerUnit)).font(.pulse(size: 12, weight: .semibold))
                                Text(String(format: "%.0f kcal per g protein", r.kcalPerG)).font(.pulse(size: 10)).foregroundColor(Pulse.textTertiary)
                            }
                        }
                    }
                    Text("From the prices you entered on saved meals. Prices vary by place and time.")
                        .font(.pulse(size: 10)).foregroundColor(Pulse.textTertiary)
                }
                .payaCard(padding: 14)
            } else {
                Color.clear.frame(height: 0)
            }
        }
        .task { load() }
    }

    private func load() {
        let pid = ActiveProfile.id
        let all = (try? modelContext.fetch(FetchDescriptor<SavedMealTemplate>(
            predicate: #Predicate<SavedMealTemplate> { $0.profileId == pid && $0.price > 0 && $0.protein > 0 }))) ?? []
        rows = all.map { (name: $0.name, gPerUnit: $0.protein / $0.price, kcalPerG: $0.calories / $0.protein) }
            .sorted { $0.gPerUnit > $1.gPerUnit }
    }
}
