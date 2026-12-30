import SwiftUI
import SwiftData

// MARK: - Dynamic Warm-Up Generator
// Auto-generates a targeted warm-up based on today's planned exercises.
// Instead of a generic "5 min on the treadmill", this card shows
// specific activation and mobility drills for the exact muscles about
// to be trained.
//
// Grounded in:
// - Fradkin et al. (2010) meta-analysis: warm-ups reduce injury risk
//   in 3 of 5 activities studied, with targeted protocols outperforming
//   generic ones.
// - McCrary et al. (2015): dynamic warm-ups improve acute power output
//   3-5% vs static stretching.
// - Behm & Chaouachi (2011): dynamic stretching + activation drills
//   are superior to static stretching pre-resistance training.
//
// The warm-up is derived from the muscle groups in today's session
// exercises, using a lookup table of evidence-based drills per group.

// MARK: - Warm-Up Drill Data

struct WarmUpDrill: Identifiable {
    let id = UUID()
    let name: String
    let sets: String       // e.g. "2×10"
    let muscleTarget: String
    let icon: String
    let type: DrillType

    enum DrillType: String {
        case activation = "Activation"
        case mobility = "Mobility"
        case dynamic = "Dynamic"
    }
}

// Dec 30 (screenshot: English labels under Azerbaijani names): words shown under each drill.
private let warmUpAz: [String: String] = [
        "Adductor stretch": "Bud içi uzanma",
        "Ankle mobility": "Topuq hərəkəti",
        "Bicep activation": "Biseps oyanışı",
        "Chest activation": "Sinə oyanışı",
        "Chest/Shoulders": "Sinə və çiyin",
        "Core activation": "Gövdə oyanışı",
        "Elbow mobility": "Dirsək hərəkəti",
        "General warm-up": "Ümumi qızınma",
        "Glute activation": "Sağrı oyanışı",
        "Glute med activation": "Yan sağrı oyanışı",
        "Hamstring activation": "Arxa bud oyanışı",
        "Hip flexion": "Omba bükülməsi",
        "Hip flexor stretch": "Omba önü uzanma",
        "Hip mobility": "Omba hərəkəti",
        "Lower body activation": "Alt bədən oyanışı",
        "Overhead mobility": "Baş üstü hərəkət",
        "Quad activation": "Ön bud oyanışı",
        "Quad/glute activation": "Ön bud və sağrı oyanışı",
        "Rear delts/upper back": "Arxa çiyin və kürək",
        "Rotator cuff": "Çiyin içi əzələlər",
        "Scapula stability": "Kürək sabitliyi",
        "Shoulder ROM": "Çiyin hərəkət genişliyi",
        "Shoulder girdle": "Çiyin qurşağı",
        "Spine mobility": "Bel hərəkəti",
        "Spine stability": "Bel sabitliyi",
        "Tricep activation": "Triseps oyanışı",
        "Upper body mobility": "Üst bədən hərəkəti",
        "Wrist/forearm": "Bilək və ön qol",
        "Activation": "Oyanış",
        "Mobility": "Hərəkət",
        "Dynamic": "Dinamik",
]
private func warmUpWord(_ en: String) -> String { NCopy.t(en, warmUpAz[en] ?? en) }

private let drillDatabase: [String: [WarmUpDrill]] = [
    "chest": [
        WarmUpDrill(name: "Band pull-aparts", sets: "2×15", muscleTarget: "Chest/Shoulders", icon: "figure.flexibility", type: .activation),
        WarmUpDrill(name: "Arm circles", sets: "2×10 each", muscleTarget: "Shoulder girdle", icon: "arrow.triangle.2.circlepath", type: .dynamic),
        WarmUpDrill(name: "Light push-ups", sets: "1×10", muscleTarget: "Chest activation", icon: "figure.strengthtraining.traditional", type: .activation),
    ],
    "back": [
        WarmUpDrill(name: "Cat-cow stretch", sets: "2×8", muscleTarget: "Spine mobility", icon: "figure.flexibility", type: .mobility),
        WarmUpDrill(name: "Band face pulls", sets: "2×12", muscleTarget: "Rear delts/upper back", icon: "figure.strengthtraining.functional", type: .activation),
        WarmUpDrill(name: "Scapular retractions", sets: "2×10", muscleTarget: "Scapula stability", icon: "arrow.left.arrow.right", type: .activation),
    ],
    "shoulders": [
        WarmUpDrill(name: "Shoulder dislocates", sets: "2×10", muscleTarget: "Shoulder ROM", icon: "arrow.triangle.2.circlepath", type: .mobility),
        WarmUpDrill(name: "Band external rotations", sets: "2×12", muscleTarget: "Rotator cuff", icon: "figure.strengthtraining.functional", type: .activation),
        WarmUpDrill(name: "Overhead reach & hold", sets: "2×15s", muscleTarget: "Overhead mobility", icon: "figure.flexibility", type: .mobility),
    ],
    "legs": [
        WarmUpDrill(name: "Bodyweight squats", sets: "2×10", muscleTarget: "Quad/glute activation", icon: "figure.strengthtraining.traditional", type: .activation),
        WarmUpDrill(name: "Hip circles", sets: "2×8 each", muscleTarget: "Hip mobility", icon: "arrow.triangle.2.circlepath", type: .mobility),
        WarmUpDrill(name: "Walking lunges", sets: "1×8 each", muscleTarget: "Hip flexor stretch", icon: "figure.walk", type: .dynamic),
        WarmUpDrill(name: "Ankle circles", sets: "2×10 each", muscleTarget: "Ankle mobility", icon: "arrow.triangle.2.circlepath", type: .mobility),
    ],
    "quads": [
        WarmUpDrill(name: "Bodyweight squats", sets: "2×10", muscleTarget: "Quad activation", icon: "figure.strengthtraining.traditional", type: .activation),
        WarmUpDrill(name: "Leg swings (front)", sets: "2×10 each", muscleTarget: "Hip flexion", icon: "figure.flexibility", type: .dynamic),
    ],
    "hamstrings": [
        WarmUpDrill(name: "Good mornings (BW)", sets: "2×10", muscleTarget: "Hamstring activation", icon: "figure.strengthtraining.traditional", type: .activation),
        WarmUpDrill(name: "Leg swings (side)", sets: "2×10 each", muscleTarget: "Adductor stretch", icon: "figure.flexibility", type: .dynamic),
    ],
    "glutes": [
        WarmUpDrill(name: "Glute bridges", sets: "2×12", muscleTarget: "Glute activation", icon: "figure.strengthtraining.traditional", type: .activation),
        WarmUpDrill(name: "Clamshells", sets: "2×10 each", muscleTarget: "Glute med activation", icon: "figure.flexibility", type: .activation),
    ],
    "biceps": [
        WarmUpDrill(name: "Band curls", sets: "1×15", muscleTarget: "Bicep activation", icon: "figure.strengthtraining.functional", type: .activation),
        WarmUpDrill(name: "Wrist circles", sets: "2×10", muscleTarget: "Wrist/forearm", icon: "arrow.triangle.2.circlepath", type: .mobility),
    ],
    "triceps": [
        WarmUpDrill(name: "Band pushdowns", sets: "1×15", muscleTarget: "Tricep activation", icon: "figure.strengthtraining.functional", type: .activation),
        WarmUpDrill(name: "Elbow circles", sets: "2×10", muscleTarget: "Elbow mobility", icon: "arrow.triangle.2.circlepath", type: .mobility),
    ],
    "core": [
        WarmUpDrill(name: "Dead bugs", sets: "2×8", muscleTarget: "Core activation", icon: "figure.flexibility", type: .activation),
        WarmUpDrill(name: "Bird dogs", sets: "2×8 each", muscleTarget: "Spine stability", icon: "figure.flexibility", type: .activation),
    ],
]

// Fallback for any muscle group not in the database
private let generalDrills = [
    WarmUpDrill(name: "Jumping jacks", sets: "2×20", muscleTarget: "General warm-up", icon: "figure.jumprope", type: .dynamic),
    WarmUpDrill(name: "Arm circles", sets: "2×10 each", muscleTarget: "Upper body mobility", icon: "arrow.triangle.2.circlepath", type: .dynamic),
    WarmUpDrill(name: "Bodyweight squats", sets: "2×10", muscleTarget: "Lower body activation", icon: "figure.strengthtraining.traditional", type: .activation),
]

// MARK: - Card View

struct DynamicWarmUpCard: View {

    @Environment(AppState.self) private var appState
    @Environment(\.modelContext) private var modelContext

    @State private var drills: [WarmUpDrill] = []
    @State private var muscleGroups: [String] = []
    /// Each muscle once, in the app's language ("quads" and "quadriceps" were both "Ön bud").
    private var targetNames: [String] {
        var seen = Set<String>()
        // Dec 30 (screenshot: "Core (ma…" cut off): the part in brackets is dropped before translating.
        return muscleGroups
            .map { MuscleName.t(($0.components(separatedBy: " (").first ?? $0).capitalized) }
            .filter { seen.insert($0.lowercased()).inserted }
    }
    @State private var estimatedMinutes = 5
    @State private var hasSession = false

    // Dec 26: an empty Group never fires onAppear/task, so this card never loaded and stayed hidden.
    // A zero-height placeholder shows until the first load; then the card shows or hides as before.
    @State var didAppearOnce = false

    var body: some View {
        Group {
            if !didAppearOnce { Color.clear.frame(height: 0) } else if hasSession && !drills.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Image(systemName: "figure.flexibility")
                            .foregroundColor(Pulse.positive)
                        Text("Warm-up for today")
                            .font(.pulse(size: 15, weight: .semibold))
                        Spacer()
                        HStack(spacing: 3) {
                            Image(systemName: "clock")
                                .font(.pulse(.caption))
                            Text(verbatim: Tr.f("~%lld min", estimatedMinutes))
                                .font(.pulse(size: 13, weight: .bold))
                        }
                        .foregroundColor(Pulse.positive)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(Pulse.positive.opacity(0.1))
                        .clipShape(Capsule())
                    }

                    // Target muscles
                    if !muscleGroups.isEmpty {
                        // Dec 30 (screenshot: chips squeezed to one letter per line, "Ön bud" twice):
                        // one swipeable row, each muscle once, never wrapped.
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 6) {
                                Text("Targeting:")
                                    .font(.pulse(size: 13, weight: .bold))
                                    .foregroundColor(Pulse.textTertiary)
                                    .fixedSize()
                                ForEach(targetNames, id: \.self) { name in
                                    Text(verbatim: name)
                                        .font(.pulse(size: 13, weight: .semibold))
                                        .foregroundColor(Pulse.positive)
                                        .lineLimit(1).fixedSize()
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 4)
                                        .background(Pulse.positive.opacity(0.08))
                                        .clipShape(Capsule())
                                }
                            }
                        }
                    }

                    // Drill list
                    VStack(spacing: 6) {
                        ForEach(drills) { drill in
                            drillRow(drill)
                        }
                    }

                    Text("Moving warm-ups beat static stretching before lifting (Fradkin 2010, Behm and Chaouachi 2011).")
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.textTertiary)
                }
                .payaCard(padding: 14)
            }
        }
        .task { try? await Task.sleep(nanoseconds: 150_000_000); guard !Task.isCancelled else { return }; generateWarmUp(); didAppearOnce = true }
    }

    private func drillRow(_ drill: WarmUpDrill) -> some View {
        HStack(spacing: 8) {
            Image(systemName: drill.icon)
                .font(.pulse(.caption))
                .foregroundColor(drillTypeColor(drill.type))
                .frame(width: 20)

            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 6) {
                    Text(drill.name)
                        .font(.pulse(size: 13, weight: .bold))
                    Text(verbatim: warmUpWord(drill.type.rawValue))
                        .font(.pulse(size: 13, weight: .bold))
                        .foregroundColor(drillTypeColor(drill.type))
                        .padding(.horizontal, 4)
                        .padding(.vertical, 1)
                        .background(drillTypeColor(drill.type).opacity(0.1))
                        .clipShape(Capsule())
                }
                Text(verbatim: warmUpWord(drill.muscleTarget))
                    .font(.pulse(size: 13))
                    .foregroundColor(Pulse.textTertiary)
            }

            Spacer()

            // Dec 30 (screenshot: "2×8 each"): set words in the app language.
            Text(verbatim: NCopy.t(drill.sets, drill.sets.replacingOccurrences(of: " each", with: " hər tərəf")
                                                     .replacingOccurrences(of: "s", with: " san")))
                .font(.pulse(size: 13, weight: .bold, design: .rounded))
                .foregroundColor(Pulse.textTertiary)
        }
        .padding(6)
        .background(Pulse.surfaceElevatedFallback.opacity(0.5))
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }

    private func drillTypeColor(_ type: WarmUpDrill.DrillType) -> Color {
        switch type {
        case .activation: return Pulse.hydration
        case .mobility:   return Pulse.nutrition
        case .dynamic:    return Pulse.positive
        }
    }

    // MARK: - Generate

    private func generateWarmUp() {
        guard appState.isTrainingDay else { return }

        // Get today's exercises from the training day config
        let calendar = Calendar.current
        let pid = ActiveProfile.id


        // Try custom sessions first
        let dayConfDesc = FetchDescriptor<TrainingDayConfig>(
            predicate: #Predicate<TrainingDayConfig> { $0.profileId == pid }
        )
        let dayConfigs = (try? modelContext.fetch(dayConfDesc)) ?? []

        let weekday = calendar.component(.weekday, from: Date())
        var groups = Set<String>()

        // Check custom sessions (exercises live on CustomSession, not standalone)
        let customSessionDesc = FetchDescriptor<CustomSession>(
            predicate: #Predicate<CustomSession> { $0.profileId == pid }
        )
        let customSessions = (try? modelContext.fetch(customSessionDesc)) ?? []

        // Try to get muscle groups from today's training day
        if let todayConfig = dayConfigs.first(where: { $0.weekday == weekday }) {
            // Get exercises from the matching custom session
            let matchingSession = customSessions.first { $0.sessionTypeRaw == todayConfig.code }
            let dayExercises = matchingSession?.exercises ?? []
            for ex in dayExercises {
                let group = ex.muscleGroup.lowercased()
                if !group.isEmpty { groups.insert(group) }
            }
        }

        // Fallback: get from ProgramData
        if groups.isEmpty {
            if let sessionType = ProgramData.sessionType(for: Date()) {
                let exercises = ProgramData.exercises(for: sessionType)
                for ex in exercises {
                    let group = ex.muscleGroup.lowercased()
                    if !group.isEmpty { groups.insert(group) }
                }
            }
        }

        // If still empty, use generic full-body warm-up
        if groups.isEmpty {
            groups = ["chest", "back", "legs"]
        }

        hasSession = true
        muscleGroups = Array(groups).sorted()

        // Collect drills for each muscle group, deduplicated
        var selectedDrills: [WarmUpDrill] = []
        var seenNames = Set<String>()

        for group in muscleGroups {
            let groupDrills = drillDatabase[group] ?? drillDatabase["core"] ?? []
            for drill in groupDrills {
                if !seenNames.contains(drill.name) {
                    seenNames.insert(drill.name)
                    selectedDrills.append(drill)
                }
            }
        }

        // Add one general drill if we have fewer than 3
        if selectedDrills.count < 3 {
            for drill in generalDrills {
                if !seenNames.contains(drill.name) {
                    seenNames.insert(drill.name)
                    selectedDrills.append(drill)
                }
                if selectedDrills.count >= 4 { break }
            }
        }

        // Cap at 8 drills max (keep it practical)
        drills = Array(selectedDrills.prefix(8))
        estimatedMinutes = max(4, drills.count) // ~1 min per drill
    }
}
