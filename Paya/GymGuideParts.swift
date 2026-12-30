import SwiftUI
import SwiftData

// MARK: - Gym Guide ideas (Emin, Dec 30: "All of them" · picks 1A 2A 3A 4B 5B 6B)
// Ideas only; nothing copied from the site (it has no licence). Numbers come from open formulas and Paya's own data.

// MARK: 1 A · First weight suggestion in the set row

/// A starting weight for a move done for the first time: from a similar move done before (same muscle and
/// equipment, today's list), else from body weight and how long you've trained. Rounded to the plate step.
enum FirstWeight {
    struct Suggestion { let kg: Double; let reps: Int; let fromSimilar: String? }

    static func suggest(_ ex: ExerciseDefinition, vm: TrainViewModel, bodyKg: Double) -> Suggestion? {
        let tag = ex.equipmentTag
        guard tag != .bodyweight, tag != .band else { return nil }
        let reps = max(8, min(12, ex.repRange.max))
        let step = ex.isDualWeighted ? 1.0 : 2.5
        func round(_ v: Double) -> Double { max(step, (v / step).rounded() * step) }
        // Similar move with history (same muscle, same equipment), a bit lighter.
        for st in vm.exerciseStates.values where st.definition.id != ex.id
            && st.definition.muscleGroup == ex.muscleGroup && st.definition.equipmentTag == tag {
            if let p = vm.previousData(for: st.definition), p.weightKg > 0 {
                return Suggestion(kg: round(p.weightKg * 0.8), reps: reps, fromSimilar: st.definition.name)
            }
        }
        // Body weight × a share by equipment and training age (light, so set 1 is a check, not a test).
        let done = vm.knownExerciseCount
        let level: Double = done < 5 ? 0.6 : done < 30 ? 1.0 : 1.5
        let share: Double
        switch tag {
        case .barbell: share = 0.35
        case .dumbbell, .kettlebell: share = 0.09   // per hand
        case .cable: share = 0.22
        case .machine: share = 0.30
        default: share = 0.2
        }
        return Suggestion(kg: round(bodyKg * share * level), reps: reps, fromSimilar: nil)
    }
}

struct FirstWeightChip: View {
    var vm: TrainViewModel
    var exercise: ExerciseDefinition
    var bodyKg: Double
    @State private var used = false

    var body: some View {
        if !used, let s = FirstWeight.suggest(exercise, vm: vm, bodyKg: bodyKg) {
            Button {
                Haptics.success()
                vm.applyWeightToAllSets(exerciseId: exercise.id, weight: s.kg)
                if let st = vm.exerciseStates[exercise.id] {
                    for i in st.sets.indices where !st.sets[i].isCompleted {
                        vm.updateReps(exerciseId: exercise.id, setIndex: i, reps: s.reps)
                    }
                }
                used = true
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "wand.and.stars").font(.pulse(size: 14, weight: .semibold))
                    VStack(alignment: .leading, spacing: 1) {
                        Text(verbatim: NCopy.f("Suggestion · %@ kg × %lld", "Təklif · %@ kq × %lld", num1(s.kg), s.reps))
                            .font(.pulse(size: 15, weight: .bold))
                        Text(verbatim: s.fromSimilar.map { NCopy.f("from %@", "%@ əsasında", DayText.name($0)) }
                             ?? NCopy.t("first time · from your body weight", "ilk dəfə · bədən çəkinə görə"))
                            .font(.pulse(size: 13)).opacity(0.85).lineLimit(1)
                    }
                    Spacer(minLength: 0)
                }
                .foregroundColor(Pulse.energy)
                .padding(.horizontal, 14).frame(minHeight: 48)
                .background(Capsule().fill(Pulse.energy.opacity(0.14)))
            }
            .buttonStyle(.plain)
            .accessibilityHint(Text(verbatim: NCopy.t("Fills the sets", "Setləri doldurur")))
        }
    }
}

// MARK: 2 A · Cool-down card at the end of a workout

/// Up to 4 stretches (30 s each) for the muscles this workout worked, picked from the exercise library's
/// stretching moves, with their photos. "Başla" runs a simple 30-second timer per stretch.
enum CoolDown {
    struct Item: Identifiable { let id: String; let exercise: Exercise; let muscle: String }

    static func items(for session: TrainingSession) -> [Item] {
        let db = ExerciseDatabase.shared
        guard db.isLoaded else { return [] }
        var counts: [String: Int] = [:]
        for log in session.exercises {
            for m in ExerciseLibraryMatcher.match(name: log.exerciseName)?.primaryMuscles ?? [] { counts[m, default: 0] += 1 }
        }
        let worked = counts.sorted { $0.value > $1.value }.map(\.key)
        let stretches = db.exercises.filter { $0.category == "stretching" }
        var out: [Item] = [], used = Set<String>()
        for m in worked {
            guard out.count < 4 else { break }
            if let s = stretches.first(where: { $0.primaryMuscles.contains(m) && !used.contains($0.id) }) {
                used.insert(s.id); out.append(Item(id: s.id, exercise: s, muscle: m))
            }
        }
        return out
    }
}

struct CoolDownCard: View {
    let session: TrainingSession
    @State private var items: [CoolDown.Item] = []
    @State private var running = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if !items.isEmpty {
                HStack(alignment: .firstTextBaseline) {
                    Text(verbatim: NCopy.f("Cool-down · %lld min", "Soyuma · %lld dəq", max(1, items.count * 30 / 60)))
                        .font(.pulse(size: 17, weight: .bold)).foregroundColor(Pulse.textPrimary)
                    Spacer()
                    Text(verbatim: items.map { MuscleName.t($0.muscle) }.prefix(3).joined(separator: ", "))
                        .font(.pulse(size: 13)).foregroundColor(Pulse.textSecondary).lineLimit(1)
                }
                ForEach(items) { it in
                    HStack(spacing: 12) {
                        CachedAsyncImage(url: it.exercise.thumbnailURL, contentMode: .fill, targetSize: CGSize(width: 96, height: 96))
                            .frame(width: 48, height: 48).clipShape(RoundedRectangle(cornerRadius: 10))
                        Text(verbatim: Tr.exercise(it.exercise.name))
                            .font(.pulse(size: 15)).foregroundColor(Pulse.textPrimary).lineLimit(2)
                        Spacer(minLength: 4)
                        Text(verbatim: NCopy.t("30 s", "30 san")).font(.pulse(size: 13)).foregroundColor(Pulse.textSecondary)
                    }
                    .frame(minHeight: 48)
                }
                Button { Haptics.select(); running = true } label: {
                    Text(verbatim: NCopy.t("Start", "Başla")).font(.pulse(size: 16, weight: .semibold))
                        .foregroundColor(.white).frame(maxWidth: .infinity, minHeight: 50)
                        .background(RoundedRectangle(cornerRadius: 16).fill(Pulse.energy))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(items.isEmpty ? 0 : HomeSpace.cardPadding)
        .background(RoundedRectangle(cornerRadius: 20).fill(items.isEmpty ? Color.clear : Pulse.surfaceFallback))
        .onAppear { ExerciseDatabase.shared.loadIfNeeded() }
        .task(id: ExerciseDatabase.shared.isLoaded) { items = CoolDown.items(for: session) }
        .sheet(isPresented: $running) { CoolDownTimerSheet(items: items) }
    }
}

struct CoolDownTimerSheet: View {
    let items: [CoolDown.Item]
    @Environment(\.dismiss) private var dismiss
    @State private var index = 0
    @State private var left = 30

    var body: some View {
        VStack(spacing: 20) {
            if items.indices.contains(index) {
                let it = items[index]
                Text(verbatim: "\(index + 1) / \(items.count)").font(.pulse(size: 13)).foregroundColor(Pulse.textSecondary)
                CachedAsyncImage(url: it.exercise.thumbnailURL, contentMode: .fit, targetSize: CGSize(width: 480, height: 480))
                    .frame(maxWidth: .infinity, maxHeight: 240).clipShape(RoundedRectangle(cornerRadius: 20))
                Text(verbatim: Tr.exercise(it.exercise.name))
                    .font(.pulse(size: 20, weight: .bold)).multilineTextAlignment(.center)
                Text(verbatim: "0:\(String(format: "%02d", left))")   // preflight-ok: fixed clock text, no translation
                    .font(.pulse(size: 48, weight: .bold, design: .rounded)).monospacedDigit()
            }
            Button { Haptics.select(); dismiss() } label: {
                Text(verbatim: NCopy.t("Finish", "Bitir")).font(.pulse(size: 16, weight: .semibold))
                    .frame(maxWidth: .infinity, minHeight: 50)
                    .background(RoundedRectangle(cornerRadius: 16).fill(Pulse.surfaceFallback))
            }
            .buttonStyle(.plain)
        }
        .padding(HomeSpace.edge)
        .presentationDetents([.large])
        .task(id: index) {
            left = 30
            while left > 0 && !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                left -= 1
            }
            guard !Task.isCancelled else { return }
            Haptics.success()
            if index + 1 < items.count { index += 1 } else { dismiss() }
        }
    }
}

// MARK: 3 A · Tap a muscle: İsınma · Hərəkət · Dartılma, with Bədən / Hantel / Zal

extension BodyRegion {
    /// The exercise library's muscle names for this body region.
    var libraryMuscles: [String] {
        switch self {
        case .chest: return ["chest"]
        case .frontDelts, .rearDelts: return ["shoulders"]
        case .biceps: return ["biceps"]
        case .abs: return ["abdominals"]
        case .quads: return ["quadriceps"]
        case .forearms: return ["forearms"]
        case .lowerBack: return ["lower back"]
        case .neck: return ["neck"]
        case .back: return ["lats", "middle back", "traps"]
        case .triceps: return ["triceps"]
        case .glutes: return ["glutes"]
        case .hamstrings: return ["hamstrings"]
        case .calves: return ["calves"]
        }
    }
}

struct MuscleMovesTabs: View {
    let region: BodyRegion
    enum Tab: String, CaseIterable { case warm, moves, stretch }
    enum Gear: String, CaseIterable { case body, dumbbell, gym }
    @State private var tab: Tab = .moves
    @State private var gear: Gear = .dumbbell

    private func tabTitle(_ t: Tab) -> String {
        switch t {
        case .warm: return NCopy.t("Warm-up", "İsınma")
        case .moves: return NCopy.t("Exercises", "Hərəkət")
        case .stretch: return NCopy.t("Stretch", "Dartılma")
        }
    }
    private func gearTitle(_ g: Gear) -> String {
        switch g {
        case .body: return NCopy.t("Body", "Bədən")
        case .dumbbell: return NCopy.t("Dumbbell", "Hantel")
        case .gym: return NCopy.t("Gym", "Zal")
        }
    }
    private func fits(_ e: Exercise, _ g: Gear) -> Bool {
        let eq = (e.equipment ?? "body only").lowercased()
        switch g {
        case .body: return eq == "body only" || eq == "bands"
        // Dec 30 (Emin's screenshot): "Hantel" listed Bodyweight Walking Lunge first. Body-only moves live under "Bədən".
        case .dumbbell: return eq == "dumbbell" || eq == "kettlebells"
        case .gym: return true
        }
    }
    private var list: [Exercise] {
        let db = ExerciseDatabase.shared
        guard db.isLoaded else { return [] }
        let muscles = Set(region.libraryMuscles)
        let mine = db.exercises.filter { !muscles.isDisjoint(with: $0.primaryMuscles) }
        let picked: [Exercise]
        switch tab {
        case .warm:
            picked = mine.filter { ($0.equipment ?? "body only") == "body only" && $0.level == "beginner" && $0.category != "stretching" }
        case .moves:
            picked = mine.filter { $0.category == "strength" && fits($0, gear) }
        case .stretch:
            picked = mine.filter { $0.category == "stretching" }
        }
        return Array(picked.sorted { ($0.isRecommended ? 0 : 1, $0.name) < ($1.isRecommended ? 0 : 1, $1.name) }.prefix(6))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Picker("", selection: $tab) {
                ForEach(Tab.allCases, id: \.self) { Text(tabTitle($0)).tag($0) }
            }
            .pickerStyle(.segmented)
            if tab == .moves {
                HStack(spacing: 8) {
                    ForEach(Gear.allCases, id: \.self) { g in
                        Button { gear = g; Haptics.select() } label: {
                            Text(verbatim: gearTitle(g)).font(.pulse(size: 14, weight: .semibold))
                                .foregroundColor(gear == g ? Pulse.onFill : Pulse.textSecondary)
                                .padding(.horizontal, 14).frame(minHeight: 36)
                                .background(Capsule().fill(gear == g ? Pulse.energy : Pulse.surfaceFallback))
                                .frame(minHeight: 44)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            let items = list
            if items.isEmpty {
                Text(verbatim: NCopy.t("Nothing for this muscle here yet", "Bu əzələ üçün hələ yoxdur"))
                    .font(.pulse(size: 14)).foregroundColor(Pulse.textSecondary).frame(minHeight: 44)
            }
            ForEach(items) { e in
                HStack(spacing: 12) {
                    CachedAsyncImage(url: e.thumbnailURL, contentMode: .fill, targetSize: CGSize(width: 96, height: 96))
                        .frame(width: 48, height: 48).clipShape(RoundedRectangle(cornerRadius: 10))
                    Text(verbatim: Tr.exercise(e.name)).font(.pulse(size: 15)).foregroundColor(Pulse.textPrimary).lineLimit(2)
                    Spacer(minLength: 4)
                    if tab == .stretch {
                        Text(verbatim: NCopy.t("30 s", "30 san")).font(.pulse(size: 13)).foregroundColor(Pulse.textSecondary)
                    }
                }
                .frame(minHeight: 52)
            }
        }
        .onAppear { ExerciseDatabase.shared.loadIfNeeded() }
    }
}

// MARK: 4 B · "Bu gün nə yeyim?" from foods you like (no AI)

/// What's left today (protein, kcal), then one meal built from the foods you log most: a protein food plus
/// one more food you like, in your usual portions. "Başqa" shows the next pair, "Qeyd et" logs both.
struct WhatToEatCard: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(AppState.self) private var appState
    var vm: NutritionViewModel
    @State private var index = 0
    @State private var logged = false

    private var pairs: [[FoodMemoryEntry]] {
        let liked = FoodMemoryStore.ranked(limit: 10)
        let protein = liked.filter { $0.per100.kcal > 0 && $0.per100.protein * 4 / $0.per100.kcal >= 0.3 }
        var out: [[FoodMemoryEntry]] = []
        for p in protein {
            for o in liked where o.key != p.key && !protein.contains(where: { $0.key == o.key }) {
                out.append([p, o])
                if out.count >= 8 { return out }
            }
        }
        if out.isEmpty, let p = protein.first { out = [[p]] }
        return out
    }

    var body: some View {
        let list = pairs
        VStack(alignment: .leading, spacing: 12) {
            if !list.isEmpty {
                let eatenP = vm.todaysLog?.totalProtein ?? 0
                let targetP = vm.todaysLog?.proteinTarget ?? appState.profile.proteinTargetG
                let leftP = max(0, Int((targetP - eatenP).rounded()))
                let leftK = max(0, Int((appState.todayCalorieTarget - (vm.todaysLog?.totalCalories ?? 0)).rounded()))
                let meal = list[index % list.count]
                let n = meal.map(\.nutrients).reduce(FoodNutrients.zero) { $0 + $1 }
                Text(verbatim: NCopy.t("What should I eat today?", "Bu gün nə yeyim?"))
                    .font(.pulse(size: 17, weight: .bold)).foregroundColor(Pulse.textPrimary)
                HStack(spacing: 24) {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(verbatim: "\(leftP)").font(.pulse(size: 26, weight: .bold, design: .rounded)).monospacedDigit()
                        Text(verbatim: NCopy.t("g protein left", "q zülal qalıb")).font(.pulse(size: 13)).foregroundColor(Pulse.textSecondary)
                    }
                    VStack(alignment: .leading, spacing: 0) {
                        Text(verbatim: "\(leftK)").font(.pulse(size: 26, weight: .bold, design: .rounded)).monospacedDigit()
                        Text(verbatim: NCopy.t("kcal left", "kcal qalıb")).font(.pulse(size: 13)).foregroundColor(Pulse.textSecondary)
                    }
                }
                HStack(spacing: 12) {
                    Text(verbatim: meal.map(\.emoji).joined()).font(.system(size: 30))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(verbatim: meal.map { Tr.t($0.name) }.joined(separator: " + "))
                            .font(.pulse(size: 16, weight: .semibold)).foregroundColor(Pulse.textPrimary).lineLimit(2)
                        Text(verbatim: NCopy.f("%lld kcal · %lld g protein", "%lld kcal · %lld q zülal", Int(n.kcal.rounded()), Int(n.protein.rounded())))
                            .font(.pulse(size: 13)).foregroundColor(Pulse.textSecondary)
                    }
                    Spacer(minLength: 0)
                }
                HStack(spacing: 8) {
                    Button {
                        for e in meal {
                            _ = vm.logQuickFood(food: "\(e.name) · \(e.amountText)", nutrients: e.nutrients,
                                                micros: FoodMicros.forFood(id: e.key, grams: e.grams), context: modelContext)
                        }
                        vm.load(context: modelContext)
                        logged = true
                        Haptics.success()
                    } label: {
                        Text(verbatim: logged ? NCopy.t("Logged", "Qeyd olundu") : NCopy.t("Log it", "Qeyd et"))
                            .font(.pulse(size: 16, weight: .semibold)).foregroundColor(.black)
                            .frame(maxWidth: .infinity, minHeight: 48)
                            .background(RoundedRectangle(cornerRadius: 16).fill(logged ? Pulse.positive : Pulse.nutrition))
                    }
                    .buttonStyle(.plain).disabled(logged)
                    if list.count > 1 {
                        Button { index += 1; logged = false; Haptics.select() } label: {
                            Text(verbatim: NCopy.t("Another", "Başqa")).font(.pulse(size: 16, weight: .semibold))
                                .foregroundColor(Pulse.textPrimary).frame(width: 110).frame(minHeight: 48)
                                .background(RoundedRectangle(cornerRadius: 16).fill(Pulse.surfaceElevatedFallback))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .padding(list.isEmpty ? 0 : HomeSpace.cardPadding)
        .background(RoundedRectangle(cornerRadius: 20).fill(list.isEmpty ? Color.clear : Pulse.surfaceFallback))
    }
}
