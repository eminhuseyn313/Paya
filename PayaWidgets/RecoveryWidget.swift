import WidgetKit
import SwiftUI

// Widgets run in their own process without the app's string catalog, so the few strings
// they show are translated here, driven by the in-app language the app mirrors into the
// shared App Group ("paya_language"). Exercise names are never translated.
enum WL {
    static let az: [String: String] = [
        "RECOVERY": "BƏRPA",
        "Rest day": "İstirahət günü",
        "NUTRITION": "QİDALANMA",
        "protein": "zülal",
        "Open Paya to sync": "Sinxronizasiya üçün Paya-nı açın",
        "HYDRATION": "SU",
        "ml": "ml",
        "Target reached": "Hədəfə çatdınız",
        "TODAY": "BU GÜN",
        "Rest Day": "İstirahət günü",
        "Open Paya to start": "Başlamaq üçün Paya-nı açın",
        "No data": "Məlumat yoxdur",
        "Training day": "Məşq günü",
        "Primed": "Hazır",
        "Steady": "Sabit",
        "Go easier": "Yüngül gedin",
        "Recovery day": "Bərpa günü",
        "Recovery & Today": "Bərpa və bu gün",
        "Recovery score, training day, protein, calories, and water at a glance.": "Bərpa balı, məşq günü, zülal, kalori və su bir baxışda.",
        "Nutrition": "Qidalanma",
        "Protein, calorie, and water intake progress for today.": "Bu günün zülal, kalori və su irəliləyişi.",
        "Hydration": "Su",
        "Water intake progress with glasses remaining.": "Su qəbulu və qalan stəkanlar.",
        "Today's Training": "Bu günün məşqi",
        "Today's workout plan with exercise preview.": "Bu günün məşq planı və hərəkətlərin önizləməsi.",
        "glasses to go": "stəkan qalıb",
        "more": "daha çox",
        "day streak": "gün ardıcıllıq",
        "Protein": "Zülal",
        "Calories": "Kalori",
        "Cal": "Kal",
        "Water": "Su",
        "exercises": "hərəkət",
        "this week": "bu həftə",
        "workouts": "məşq",
        "of": "/",
        "kcal": "kkal",
        "left": "qalıb"
    ]
    static var isAz: Bool {
        let d = UserDefaults(suiteName: "group.Paya.Paya.shared")
        let l = d?.string(forKey: "paya_language") ?? "system"
        if l == "az" { return true }
        if l == "system" { return (Locale.preferredLanguages.first ?? "").hasPrefix("az") }
        return false
    }
    static func t(_ s: String) -> String { isAz ? (az[s] ?? s) : s }
}

struct PayaWidgetSnapshot: Codable {
    var recoveryScore: Int?
    var recoveryBand: String?
    var trainingDayLabel: String?
    var isTrainingDay: Bool
    var waterMl: Int
    var waterTargetMl: Int
    var proteinG: Double
    var proteinTargetG: Double
    var calories: Double
    var calorieTarget: Double
    var streak: Int
    var stepsToday: Int?
    var stepGoal: Int?
    var nextExercises: [String]?
    var exerciseCount: Int?
    var weekWorkoutsDone: Int?
    var weekWorkoutsPlanned: Int?
    var updatedAt: Date

    init(
        recoveryScore: Int? = nil, recoveryBand: String? = nil,
        trainingDayLabel: String? = nil, isTrainingDay: Bool = false,
        waterMl: Int = 0, waterTargetMl: Int = 2500,
        proteinG: Double = 0, proteinTargetG: Double = 0,
        calories: Double = 0, calorieTarget: Double = 0,
        streak: Int = 0, stepsToday: Int? = nil, stepGoal: Int? = nil,
        nextExercises: [String]? = nil,
        exerciseCount: Int? = nil, weekWorkoutsDone: Int? = nil, weekWorkoutsPlanned: Int? = nil,
        updatedAt: Date = .now
    ) {
        self.recoveryScore = recoveryScore
        self.recoveryBand = recoveryBand
        self.trainingDayLabel = trainingDayLabel
        self.isTrainingDay = isTrainingDay
        self.waterMl = waterMl
        self.waterTargetMl = waterTargetMl
        self.proteinG = proteinG
        self.proteinTargetG = proteinTargetG
        self.calories = calories
        self.calorieTarget = calorieTarget
        self.streak = streak
        self.stepsToday = stepsToday
        self.stepGoal = stepGoal
        self.nextExercises = nextExercises
        self.exerciseCount = exerciseCount
        self.weekWorkoutsDone = weekWorkoutsDone
        self.weekWorkoutsPlanned = weekWorkoutsPlanned
        self.updatedAt = updatedAt
    }
}


// MARK: - Local style (the extension cannot see the app's Pulse colours, so they are copied here)

enum PayaWidgetStyle {
    static let background = Color(red: 0.05, green: 0.06, blue: 0.08)
    static let protein = Color(red: 0.38, green: 0.55, blue: 1.0)
    static let calories = Color(red: 1.0, green: 0.55, blue: 0.25)
    static let water = Color.cyan
    static let training = Color(red: 0.20, green: 0.80, blue: 0.60)
}

/// A circular progress ring with a centre label. Fraction is clamped to 0...1.
private struct WidgetRing: View {
    let fraction: Double
    let color: Color
    var lineWidth: CGFloat = 7
    let centerTop: String
    var centerBottom: String? = nil

    var body: some View {
        ZStack {
            Circle().stroke(color.opacity(0.18), lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: CGFloat(min(1, max(0, fraction))))
                .stroke(color, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
            VStack(spacing: 0) {
                Text(centerTop)
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .minimumScaleFactor(0.6)
                    .lineLimit(1)
                if let b = centerBottom {
                    Text(b)
                        .font(.system(size: 9, weight: .medium))
                        .foregroundColor(.secondary)
                }
            }
            .padding(lineWidth + 2)
        }
    }
}

private func ringFraction(_ value: Double, _ target: Double) -> Double {
    target > 0 ? min(1, value / target) : 0
}

// MARK: - Shared Provider

struct PayaEntry: TimelineEntry {
    let date: Date
    let snapshot: PayaWidgetSnapshot?
}

struct PayaProvider: TimelineProvider {
    static let appGroupId = "group.Paya.Paya.shared"
    static let snapshotKey = "widget_snapshot"

    func placeholder(in context: Context) -> PayaEntry {
        PayaEntry(date: .now, snapshot: PayaWidgetSnapshot(
            recoveryScore: 78, recoveryBand: "Steady", trainingDayLabel: "Push Day",
            isTrainingDay: true, waterMl: 1200, waterTargetMl: 2500,
            proteinG: 95, proteinTargetG: 160, calories: 1400, calorieTarget: 2200,
            updatedAt: .now
        ))
    }

    func getSnapshot(in context: Context, completion: @escaping (PayaEntry) -> Void) {
        completion(PayaEntry(date: .now, snapshot: loadSnapshot()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<PayaEntry>) -> Void) {
        let entry = PayaEntry(date: .now, snapshot: loadSnapshot())
        let nextUpdate = Calendar.current.date(byAdding: .minute, value: 30, to: .now) ?? .now.addingTimeInterval(1800)
        completion(Timeline(entries: [entry], policy: .after(nextUpdate)))
    }

    private func loadSnapshot() -> PayaWidgetSnapshot? {
        guard let defaults = UserDefaults(suiteName: Self.appGroupId),
              let data = defaults.data(forKey: Self.snapshotKey) else { return nil }
        return try? JSONDecoder().decode(PayaWidgetSnapshot.self, from: data)
    }
}

// MARK: - Recovery Widget Views

struct RecoveryWidgetView: View {
    var entry: PayaEntry
    @Environment(\.widgetFamily) var family

    var body: some View {
        if let snapshot = entry.snapshot {
            switch family {
            case .systemSmall:
                SmallRecoveryView(snapshot: snapshot)
            default:
                MediumRecoveryView(snapshot: snapshot)
            }
        } else {
            PlaceholderView()
        }
    }
}

private struct SmallRecoveryView: View {
    let snapshot: PayaWidgetSnapshot

    private var bandColor: Color {
        switch snapshot.recoveryBand?.lowercased() {
        case "primed": return Color(red: 0.02, green: 0.59, blue: 0.41)
        case "steady": return Color(red: 0.15, green: 0.39, blue: 0.92)
        case "caution": return Color(red: 0.96, green: 0.62, blue: 0.04)
        default: return Color(red: 0.86, green: 0.15, blue: 0.15)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 4) {
                Circle().fill(bandColor).frame(width: 8, height: 8)
                Text(WL.t("RECOVERY"))
                    .font(.system(size: 9, weight: .bold))
                    .foregroundColor(.secondary)
            }

            Text(snapshot.recoveryScore.map { "\($0)" } ?? "—")
                .font(.system(size: 36, weight: .bold, design: .rounded))

            Text(WL.t(snapshot.recoveryBand ?? "No data"))
                .font(.system(size: 11, weight: .medium))
                .foregroundColor(bandColor)

            Spacer(minLength: 2)

            if snapshot.isTrainingDay, let label = snapshot.trainingDayLabel {
                HStack(spacing: 3) {
                    Image(systemName: "dumbbell.fill")
                        .font(.system(size: 8))
                    Text(WL.t(label))
                        .font(.system(size: 10, weight: .semibold))
                }
                .lineLimit(1)
            } else {
                Text(WL.t("Rest day"))
                    .font(.system(size: 10, weight: .medium))
                    .foregroundColor(.secondary)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }
}

private struct MediumRecoveryView: View {
    let snapshot: PayaWidgetSnapshot

    private var bandColor: Color {
        switch snapshot.recoveryBand?.lowercased() {
        case "primed": return Color(red: 0.02, green: 0.59, blue: 0.41)
        case "steady": return Color(red: 0.15, green: 0.39, blue: 0.92)
        case "caution": return Color(red: 0.96, green: 0.62, blue: 0.04)
        default: return Color(red: 0.86, green: 0.15, blue: 0.15)
        }
    }

    var body: some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 4) {
                    Circle().fill(bandColor).frame(width: 7, height: 7)
                    Text(WL.t("RECOVERY"))
                        .font(.system(size: 9, weight: .bold))
                        .foregroundColor(.secondary)
                }
                Text(snapshot.recoveryScore.map { "\($0)" } ?? "—")
                    .font(.system(size: 32, weight: .bold, design: .rounded))
                Text(WL.t(snapshot.recoveryBand ?? "No data"))
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(bandColor)

                Spacer(minLength: 2)

                if snapshot.isTrainingDay {
                    HStack(spacing: 3) {
                        Image(systemName: "dumbbell.fill").font(.system(size: 8))
                        Text(snapshot.trainingDayLabel ?? WL.t("Training day"))
                            .font(.system(size: 10, weight: .semibold))
                    }
                    .lineLimit(1)
                } else {
                    Text(WL.t("Rest day"))
                        .font(.system(size: 10)).foregroundColor(.secondary)
                }
            }

            Divider()

            VStack(alignment: .leading, spacing: 6) {
                MiniProgress(label: "Protein", value: snapshot.proteinG, target: snapshot.proteinTargetG, unit: "g", color: Color(red: 0.15, green: 0.39, blue: 0.92))
                MiniProgress(label: "Calories", value: snapshot.calories, target: snapshot.calorieTarget, unit: "kcal", color: Color(red: 0.71, green: 0.26, blue: 0.04))
                MiniProgress(label: "Water", value: Double(snapshot.waterMl), target: Double(snapshot.waterTargetMl), unit: "ml", color: .cyan)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }
}

// MARK: - Nutrition Widget Views

struct NutritionWidgetView: View {
    var entry: PayaEntry
    @Environment(\.widgetFamily) var family

    var body: some View {
        if let snapshot = entry.snapshot {
            switch family {
            case .systemSmall:
                SmallNutritionView(snapshot: snapshot)
            default:
                MediumNutritionView(snapshot: snapshot)
            }
        } else {
            PlaceholderView()
        }
    }
}

private struct SmallNutritionView: View {
    let snapshot: PayaWidgetSnapshot

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(WL.t("NUTRITION"))
                .font(.system(size: 10, weight: .bold))
                .foregroundColor(.secondary)
            HStack(spacing: 8) {
                VStack(spacing: 3) {
                    WidgetRing(
                        fraction: ringFraction(snapshot.proteinG, snapshot.proteinTargetG),
                        color: PayaWidgetStyle.protein, lineWidth: 6,
                        centerTop: "\(Int(snapshot.proteinG))", centerBottom: "g")
                    Text(WL.t("Protein")).font(.system(size: 10, weight: .medium)).foregroundColor(.secondary)
                }
                VStack(spacing: 3) {
                    WidgetRing(
                        fraction: ringFraction(snapshot.calories, snapshot.calorieTarget),
                        color: PayaWidgetStyle.calories, lineWidth: 6,
                        centerTop: "\(Int(snapshot.calories))", centerBottom: WL.t("kcal"))
                    Text(WL.t("Calories")).font(.system(size: 10, weight: .medium)).foregroundColor(.secondary)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }
}

private struct MediumNutritionView: View {
    let snapshot: PayaWidgetSnapshot

    var body: some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Text(WL.t("NUTRITION"))
                    .font(.system(size: 9, weight: .bold))
                    .foregroundColor(.secondary)
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text("\(Int(snapshot.proteinG))")
                        .font(.system(size: 32, weight: .bold, design: .rounded))
                        .foregroundColor(Color(red: 0.15, green: 0.39, blue: 0.92))
                    if snapshot.proteinTargetG > 0 {
                        Text("/ \(Int(snapshot.proteinTargetG))g")
                            .font(.system(size: 12))
                            .foregroundColor(.secondary)
                    }
                }
                Text(WL.t("protein"))
                    .font(.system(size: 10))
                    .foregroundColor(.secondary)
                Spacer(minLength: 2)
            }

            Divider()

            VStack(alignment: .leading, spacing: 8) {
                MiniProgress(label: "Calories", value: snapshot.calories, target: snapshot.calorieTarget, unit: "kcal", color: Color(red: 0.71, green: 0.26, blue: 0.04))

                MiniProgress(label: "Water", value: Double(snapshot.waterMl), target: Double(snapshot.waterTargetMl), unit: "ml", color: .cyan)

                Spacer(minLength: 0)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }
}

// MARK: - Shared Components

private struct MiniProgress: View {
    let label: String
    let value: Double
    let target: Double
    let unit: String
    let color: Color

    private var fraction: Double {
        guard target > 0 else { return 0 }
        return min(1, value / target)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text(WL.t(label)).font(.system(size: 9, weight: .medium)).foregroundColor(.secondary)
                Spacer()
                Text(unit.isEmpty ? "\(Int(value))/\(Int(target))" : "\(Int(value))\(unit)")
                    .font(.system(size: 9, weight: .semibold))
                    .monospacedDigit()
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(color.opacity(0.15)).frame(height: 4)
                    Capsule().fill(color).frame(width: geo.size.width * fraction, height: 4)
                }
            }
            .frame(height: 4)
        }
    }
}

private struct PlaceholderView: View {
    var body: some View {
        VStack(spacing: 4) {
            Image(systemName: "heart.text.square")
                .font(.title3)
                .foregroundColor(.secondary)
            Text(WL.t("Open Paya to sync"))
                .font(.caption2)
                .foregroundColor(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// MARK: - Widget Declarations

struct RecoveryWidget: Widget {
    let kind: String = "PayaRecoveryWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: PayaProvider()) { entry in
            RecoveryWidgetView(entry: entry)
                .containerBackground(PayaWidgetStyle.background, for: .widget)
                .environment(\.colorScheme, .dark)
        }
        .configurationDisplayName(WL.t("Recovery & Today"))
        .description(WL.t("Recovery score, training day, protein, calories, and water at a glance."))
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

struct NutritionWidget: Widget {
    let kind: String = "PayaNutritionWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: PayaProvider()) { entry in
            NutritionWidgetView(entry: entry)
                .containerBackground(PayaWidgetStyle.background, for: .widget)
                .environment(\.colorScheme, .dark)
        }
        .configurationDisplayName(WL.t("Nutrition"))
        .description(WL.t("Protein, calorie, and water intake progress for today."))
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

// MARK: - Hydration Widget

struct HydrationWidgetView: View {
    var entry: PayaEntry

    var body: some View {
        if let snapshot = entry.snapshot {
            SmallHydrationView(snapshot: snapshot)
        } else {
            PlaceholderView()
        }
    }
}

private struct SmallHydrationView: View {
    let snapshot: PayaWidgetSnapshot

    private var fraction: Double {
        ringFraction(Double(snapshot.waterMl), Double(snapshot.waterTargetMl))
    }

    private var glassesLeft: Int {
        let remaining = max(0, snapshot.waterTargetMl - snapshot.waterMl)
        return (remaining + 249) / 250
    }

    var body: some View {
        VStack(spacing: 6) {
            HStack(spacing: 4) {
                Image(systemName: "drop.fill")
                    .font(.system(size: 11))
                    .foregroundColor(PayaWidgetStyle.water)
                Text(WL.t("HYDRATION"))
                    .font(.system(size: 10, weight: .bold))
                    .foregroundColor(.secondary)
                Spacer(minLength: 0)
            }
            WidgetRing(
                fraction: fraction, color: PayaWidgetStyle.water, lineWidth: 9,
                centerTop: "\(snapshot.waterMl)", centerBottom: WL.t("ml"))
            if glassesLeft > 0 {
                Text("\(glassesLeft) \(WL.t("glasses to go"))")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(.secondary)
            } else {
                Text(WL.t("Target reached"))
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(PayaWidgetStyle.water)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct HydrationWidget: Widget {
    let kind: String = "PayaHydrationWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: PayaProvider()) { entry in
            HydrationWidgetView(entry: entry)
                .containerBackground(PayaWidgetStyle.background, for: .widget)
                .environment(\.colorScheme, .dark)
        }
        .configurationDisplayName(WL.t("Hydration"))
        .description(WL.t("Water intake progress with glasses remaining."))
        .supportedFamilies([.systemSmall])
    }
}

// MARK: - Today's Training Widget

struct TrainingWidgetView: View {
    var entry: PayaEntry

    var body: some View {
        if let snapshot = entry.snapshot {
            SmallTrainingView(snapshot: snapshot)
        } else {
            PlaceholderView()
        }
    }
}

private struct SmallTrainingView: View {
    let snapshot: PayaWidgetSnapshot

    private var weekText: String? {
        guard let planned = snapshot.weekWorkoutsPlanned, planned > 0 else { return nil }
        return "\(snapshot.weekWorkoutsDone ?? 0) \(WL.t("of")) \(planned) \(WL.t("workouts"))"
    }

    private var weekFraction: Double {
        ringFraction(Double(snapshot.weekWorkoutsDone ?? 0), Double(snapshot.weekWorkoutsPlanned ?? 0))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 4) {
                Image(systemName: "dumbbell.fill")
                    .font(.system(size: 11))
                    .foregroundColor(snapshot.isTrainingDay ? PayaWidgetStyle.training : .secondary)
                Text(WL.t("TODAY"))
                    .font(.system(size: 10, weight: .bold))
                    .foregroundColor(.secondary)
            }

            if snapshot.isTrainingDay, let label = snapshot.trainingDayLabel {
                Text(WL.t(label))
                    .font(.system(size: 18, weight: .bold))
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
                if let n = snapshot.exerciseCount ?? snapshot.nextExercises?.count, n > 0 {
                    Text("\(n) \(WL.t("exercises"))")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(PayaWidgetStyle.training)
                } else {
                    Text(WL.t("Open Paya to start"))
                        .font(.system(size: 11))
                        .foregroundColor(.secondary)
                }
            } else {
                Text(WL.t("Rest Day"))
                    .font(.system(size: 18, weight: .bold))
                    .foregroundColor(.secondary)
                if snapshot.streak > 0 {
                    HStack(spacing: 4) {
                        Image(systemName: "flame.fill")
                            .font(.system(size: 11))
                            .foregroundColor(.orange)
                        Text("\(snapshot.streak) \(WL.t("day streak"))")
                            .font(.system(size: 11, weight: .semibold))
                    }
                }
            }

            Spacer(minLength: 2)

            if let text = weekText {
                VStack(alignment: .leading, spacing: 3) {
                    Text(text)
                        .font(.system(size: 11, weight: .semibold))
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule().fill(PayaWidgetStyle.training.opacity(0.18)).frame(height: 5)
                            Capsule().fill(PayaWidgetStyle.training).frame(width: geo.size.width * weekFraction, height: 5)
                        }
                    }
                    .frame(height: 5)
                    Text(WL.t("this week"))
                        .font(.system(size: 9))
                        .foregroundColor(.secondary)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }
}

struct TrainingWidget: Widget {
    let kind: String = "PayaTrainingWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: PayaProvider()) { entry in
            TrainingWidgetView(entry: entry)
                .containerBackground(PayaWidgetStyle.background, for: .widget)
                .environment(\.colorScheme, .dark)
        }
        .configurationDisplayName(WL.t("Today's Training"))
        .description(WL.t("Today's workout plan with exercise preview."))
        .supportedFamilies([.systemSmall])
    }
}
