import SwiftUI
import SwiftData

// MARK: - Supplements (Nutrition tab)
// Self-contained: reads/writes today's HealthLog directly, lists the
// profile's active supplements, tracks streak.

struct NutritionSupplementsCard: View {

    @Environment(\.modelContext) private var modelContext
    @Environment(AppState.self) private var appState

    @State private var supplements: [UserSupplement] = []
    @State private var takenToday: Set<String> = []
    @State private var streakDays: Int = 0
    @State private var showManager = false

    private var completion: Double {
        guard !supplements.isEmpty else { return 0 }
        return Double(takenToday.count) / Double(supplements.count)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {

            HStack(spacing: 10) {
                ZStack {
                    Circle()
                        .stroke(Pulse.ai.opacity(0.15), lineWidth: 5)
                        .frame(width: 40, height: 40)
                    Circle()
                        .trim(from: 0, to: completion)
                        .stroke(Pulse.ai,
                                style: StrokeStyle(lineWidth: 5, lineCap: .round))
                        .frame(width: 40, height: 40)
                        .rotationEffect(.degrees(-90))
                        .animation(PayaAnimation.dataChange, value: completion)
                    Image(systemName: "pills.fill")
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.ai)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(Tr.t("Supplements"))
                        .font(.pulse(size: 15, weight: .semibold))
                    Text(Tr.f("%lld/%lld today", takenToday.count, supplements.count))
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.textTertiary)
                }

                Spacer()

                if streakDays > 0 {
                    HStack(spacing: 3) {
                        Image(systemName: "flame.fill")
                            .font(.pulse(.caption))
                            .foregroundColor(Pulse.warning)
                        Text(Tr.f("%lld d", streakDays))
                            .font(.pulse(size: 13, weight: .bold))
                            .foregroundColor(Pulse.warning)
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Pulse.warning.opacity(0.1))
                    .clipShape(Capsule())
                }

                Button {
                    showManager = true
                } label: {
                    Image(systemName: "slider.horizontal.3")
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.textTertiary)
                        .frame(width: 30, height: 30)
                        .background(Pulse.surfaceElevatedFallback)
                        .clipShape(Circle())
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(Rectangle())
                }
            }

            if supplements.isEmpty {
                Text(Tr.t("No supplements configured — tap the sliders to add."))
                    .font(.pulse(.caption))
                    .foregroundColor(Pulse.textTertiary)
            } else {
                VStack(spacing: 6) {
                    ForEach(supplements, id: \.id) { supplement in
                        let taken = takenToday.contains(supplement.name)
                        Button {
                            toggle(supplement.name)
                        } label: {
                            HStack(spacing: 10) {
                                Image(systemName: taken ? "checkmark.circle.fill" : "circle")
                                    .font(.pulse(.bodySm))
                                    .foregroundColor(taken ? Pulse.positive : .secondary.opacity(0.5))
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(supplement.name)
                                        .font(.pulse(size: 15, weight: .semibold))
                                        .foregroundColor(Pulse.textPrimary)
                                        .strikethrough(taken)
                                    if !supplement.dose.isEmpty || !supplement.timing.isEmpty {
                                        Text([supplement.dose, Tr.t(supplement.timing)]
                                            .filter { !$0.isEmpty }
                                            .joined(separator: " · "))
                                            .font(.pulse(.caption))
                                            .foregroundColor(Pulse.textTertiary)
                                    }
                                }
                                Spacer()
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 8)
                            .background(
                                taken
                                    ? Pulse.positive.opacity(0.08)
                                    : Pulse.surfaceElevatedFallback
                            )
                            .clipShape(RoundedRectangle(cornerRadius: 10))

.frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
}
                        .buttonStyle(PulsePress())
                    }
                }
            }
        }
        .payaCard(padding: 14)
        .sheet(isPresented: $showManager) {
            SupplementsManagerView(onSave: { reload() })
        }
        .onAppear { reload() }
        .onChange(of: appState.dataRefreshTrigger) { _, _ in reload() }
    }

    // MARK: - Data (shared with the Əlavə qidalar sheet: SupplementDayStore)

    private func reload() {
        UserSupplementStore.seedIfNeeded(goal: appState.profile.goal, context: modelContext)
        supplements = UserSupplementStore.active(context: modelContext)
        takenToday = Set(SupplementDayStore.todaysLog(createIfMissing: false, context: modelContext)?.supplementsTaken ?? [])
        computeStreak()
    }

    private func toggle(_ name: String) {
        let wasTaken = takenToday.contains(name)
        takenToday = SupplementDayStore.toggle(name, taken: takenToday, context: modelContext)
        if !wasTaken { Haptics.light() }
        computeStreak()
        appState.dataRefreshTrigger = UUID()
    }

    private func computeStreak() {
        streakDays = SupplementDayStore.streak(context: modelContext)
    }
}

// MARK: - Supplement Nutrition Lookup

enum SupplementNutrition {
    struct Info {
        let calories: Double
        let protein: Double
        let ironMg: Double
        let calciumMg: Double
        let magnesiumMg: Double
        let zincMg: Double
        let vitaminDMcg: Double
        let potassiumMg: Double
        let vitaminCMg: Double

        var hasAnyMicro: Bool {
            ironMg > 0 || calciumMg > 0 || magnesiumMg > 0 || zincMg > 0
            || vitaminDMcg > 0 || potassiumMg > 0 || vitaminCMg > 0
        }
    }

    static func lookup(_ name: String) -> Info {
        let key = name.lowercased()
        if key.contains("whey protein") || key.contains("protein powder") {
            return Info(calories: 120, protein: 25, ironMg: 0, calciumMg: 100, magnesiumMg: 0, zincMg: 0, vitaminDMcg: 0, potassiumMg: 150, vitaminCMg: 0)
        }
        if key.contains("creatine") {
            return Info(calories: 0, protein: 0, ironMg: 0, calciumMg: 0, magnesiumMg: 0, zincMg: 0, vitaminDMcg: 0, potassiumMg: 0, vitaminCMg: 0)
        }
        if key.contains("vitamin d") || key.contains("d3") {
            return Info(calories: 0, protein: 0, ironMg: 0, calciumMg: 0, magnesiumMg: 0, zincMg: 0, vitaminDMcg: 125, potassiumMg: 0, vitaminCMg: 0)
        }
        if key.contains("magnesium") {
            return Info(calories: 0, protein: 0, ironMg: 0, calciumMg: 0, magnesiumMg: 300, zincMg: 0, vitaminDMcg: 0, potassiumMg: 0, vitaminCMg: 0)
        }
        if key.contains("omega") || key.contains("fish oil") {
            return Info(calories: 25, protein: 0, ironMg: 0, calciumMg: 0, magnesiumMg: 0, zincMg: 0, vitaminDMcg: 0, potassiumMg: 0, vitaminCMg: 0)
        }
        if key.contains("multivitamin") {
            return Info(calories: 5, protein: 0, ironMg: 8, calciumMg: 200, magnesiumMg: 100, zincMg: 11, vitaminDMcg: 25, potassiumMg: 80, vitaminCMg: 90)
        }
        if key.contains("zinc") {
            return Info(calories: 0, protein: 0, ironMg: 0, calciumMg: 0, magnesiumMg: 0, zincMg: 15, vitaminDMcg: 0, potassiumMg: 0, vitaminCMg: 0)
        }
        if key.contains("iron") {
            return Info(calories: 0, protein: 0, ironMg: 18, calciumMg: 0, magnesiumMg: 0, zincMg: 0, vitaminDMcg: 0, potassiumMg: 0, vitaminCMg: 0)
        }
        if key.contains("vitamin c") {
            return Info(calories: 0, protein: 0, ironMg: 0, calciumMg: 0, magnesiumMg: 0, zincMg: 0, vitaminDMcg: 0, potassiumMg: 0, vitaminCMg: 500)
        }
        if key.contains("calcium") {
            return Info(calories: 0, protein: 0, ironMg: 0, calciumMg: 500, magnesiumMg: 0, zincMg: 0, vitaminDMcg: 0, potassiumMg: 0, vitaminCMg: 0)
        }
        if key.contains("electrolyte") {
            return Info(calories: 10, protein: 0, ironMg: 0, calciumMg: 0, magnesiumMg: 60, zincMg: 0, vitaminDMcg: 0, potassiumMg: 300, vitaminCMg: 0)
        }
        if key.contains("caffeine") {
            return Info(calories: 0, protein: 0, ironMg: 0, calciumMg: 0, magnesiumMg: 0, zincMg: 0, vitaminDMcg: 0, potassiumMg: 0, vitaminCMg: 0)
        }
        if key.contains("beta-alanine") || key.contains("beta alanine") {
            return Info(calories: 0, protein: 0, ironMg: 0, calciumMg: 0, magnesiumMg: 0, zincMg: 0, vitaminDMcg: 0, potassiumMg: 0, vitaminCMg: 0)
        }
        if key.contains("beetroot") || key.contains("nitrate") {
            return Info(calories: 15, protein: 0, ironMg: 0.5, calciumMg: 0, magnesiumMg: 15, zincMg: 0, vitaminDMcg: 0, potassiumMg: 200, vitaminCMg: 3)
        }
        if key.contains("fiber") || key.contains("psyllium") {
            return Info(calories: 10, protein: 0, ironMg: 0, calciumMg: 0, magnesiumMg: 0, zincMg: 0, vitaminDMcg: 0, potassiumMg: 0, vitaminCMg: 0)
        }
        return Info(calories: 0, protein: 0, ironMg: 0, calciumMg: 0, magnesiumMg: 0, zincMg: 0, vitaminDMcg: 0, potassiumMg: 0, vitaminCMg: 0)
    }
}
//  Paya
//
//  Created by Emin Huseynzade on 17.07.26.
//

