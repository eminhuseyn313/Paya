import SwiftUI
import SwiftData

// MARK: - Offline-First AI Coach
//
// A deterministic rule engine that generates personalized daily
// coaching suggestions without any API call or network connection.
// Runs purely on local data — zero latency, zero cost, works in
// airplane mode.
//
// This is NOT an LLM. It's a structured decision tree that checks
// today's context (readiness, training plan, nutrition gaps,
// recovery status, behavior patterns) and emits the single most
// relevant suggestion. Think of it as the coach's daily "one thing
// to focus on" whisper.
//
// Why rule-based over LLM: latency (instant vs 2-5s), cost ($0 vs
// $0.01/call), reliability (deterministic vs stochastic), privacy
// (nothing leaves device, period).

struct OfflineCoachCard: View {

    @Environment(\.modelContext) private var modelContext
    @Environment(AppState.self) private var appState

    @State private var suggestion: CoachSuggestion?

    // Dec 26: an empty Group never fires onAppear/task, so this card never loaded and stayed hidden.
    // A zero-height placeholder shows until the first load; then the card shows or hides as before.
    @State var didAppearOnce = false

    var body: some View {
        Group {
        if !didAppearOnce { Color.clear.frame(height: 0) } else if let s = suggestion {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    ZStack {
                        Circle()
                            .fill(Color(hex: s.colorHex).opacity(0.15))
                            .frame(width: 28, height: 28)
                        Image(systemName: s.icon)
                            .font(.pulse(.caption))
                            .foregroundColor(Color(hex: s.colorHex))
                    }
                    VStack(alignment: .leading, spacing: 1) {
                        Text(s.category.uppercased())
                            .font(.pulse(size: 13, weight: .bold))
                            .tracking(0.5)
                            .foregroundColor(Pulse.textSecondary)
                        Text(s.title)
                            .font(.pulse(.bodySm))
                            .foregroundColor(Pulse.textPrimary)
                    }
                    Spacer()
                    Image(systemName: "brain.filled.head.profile")
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.textTertiary)
                }

                ClippedAIText(text: s.message, size: 15)

                if let source = s.source {
                    HStack(spacing: 3) {
                        Image(systemName: "lightbulb.fill")
                            .font(.pulse(.caption))
                        Text(source)
                            .font(.pulse(.caption))
                    }
                    .foregroundColor(Pulse.textSecondary)
                }
            }
            .payaCard(padding: 14)
        }
        }
        .task { try? await Task.sleep(nanoseconds: 150_000_000); guard !Task.isCancelled else { return }; evaluate(); didAppearOnce = true }
    }

    // MARK: - Computation
    // Priority-ordered rule evaluation — first matching rule wins.

    @MainActor
    func evaluate() {
        let calendar = Calendar.current
        let pid = ActiveProfile.id
        let today = calendar.startOfDay(for: .now)

        // 1. Check readiness
        let readinessReport = ReadinessEngine.compute(store: BiometricStore.shared, context: modelContext)
        let readiness = readinessReport?.score

        // 2. Check if training day
        let isTrainingDay = appState.isTrainingDay

        // 3. Recent sessions
        let weekAgo = calendar.date(byAdding: .day, value: -7, to: today)!
        let sDesc = FetchDescriptor<TrainingSession>(
            predicate: #Predicate<TrainingSession> { $0.profileId == pid && $0.isCompleted && $0.date >= weekAgo }
        )
        let weekSessions = (try? modelContext.fetch(sDesc)) ?? []

        // 4. Nutrition today
        let nDesc = FetchDescriptor<NutritionLog>(
            predicate: #Predicate<NutritionLog> { $0.profileId == pid && $0.date >= today }
        )
        let todayNutrition = (try? modelContext.fetch(nDesc))?.first

        // 5. Check-in today
        let ciDesc = FetchDescriptor<DailyCheckIn>(
            predicate: #Predicate<DailyCheckIn> { $0.profileId == pid && $0.date >= today }
        )
        let todayCheckIn = (try? modelContext.fetch(ciDesc))?.first

        // 6. Water today
        let wDesc = FetchDescriptor<WaterEventLog>(
            predicate: #Predicate<WaterEventLog> { $0.profileId == pid && $0.date >= today }
        )
        let waterEvents = (try? modelContext.fetch(wDesc)) ?? []
        let totalWaterMl = waterEvents.reduce(0) { $0 + $1.ml }

        // RULE ENGINE — first match wins

        // Rule: No check-in yet this morning
        if todayCheckIn == nil {
            let hour = calendar.component(.hour, from: .now)
            if hour >= 6 && hour <= 11 {
                suggestion = CoachSuggestion(
                    title: Tr.t("Start with a check-in"),
                    message: Tr.t("A 10-second check-in shapes your recovery score. Tap to log how you feel."),
                    icon: "sun.max.fill",
                    colorHex: "FFB547",
                    category: Tr.t("Morning"),
                    source: nil
                )
                return
            }
        }

        // Rule: Very low readiness — suggest rest or light session
        if let readiness = readiness, readiness < 40 {
            if isTrainingDay {
                suggestion = CoachSuggestion(
                    title: Tr.t("Recovery is low. Consider a lighter session."),
                    message: Tr.f("Your recovery score is %lld. Consider less volume today, or mobility work. Rest is part of training.", readiness),
                    icon: "moon.zzz",
                    colorHex: "4A9BFF",
                    category: Tr.t("Recovery"),
                    source: Tr.t("Based on your heart rate variability and sleep")
                )
                return
            }
        }

        // Rule: Training day but haven't trained yet
        if isTrainingDay && !weekSessions.contains(where: { calendar.isDateInToday($0.date) }) {
            let hour = calendar.component(.hour, from: .now)
            if hour >= 8 {
                let readinessNote = readiness.map { $0 >= 70 ? Tr.t("Recovery is good. A great time to train.") : Tr.t("Recovery is moderate. Go by how you feel.") } ?? ""
                suggestion = CoachSuggestion(
                    title: Tr.t("Training day"),
                    message: Tr.f("Today's a scheduled training day. %@ Head to the Train tab when you are ready.", readinessNote),
                    icon: "dumbbell.fill",
                    colorHex: "4AE68A",
                    category: Tr.t("Training"),
                    source: nil
                )
                return
            }
        }

        // Rule: Zero sessions this week
        if weekSessions.isEmpty {
            let daysSinceLast: Int
            let allDesc = FetchDescriptor<TrainingSession>(
                predicate: #Predicate<TrainingSession> { $0.profileId == pid && $0.isCompleted },
                sortBy: [SortDescriptor(\.date, order: .reverse)]
            )
            let lastSession = (try? modelContext.fetch(allDesc))?.first
            daysSinceLast = lastSession.map { calendar.dateComponents([.day], from: $0.date, to: .now).day ?? 0 } ?? 999

            if daysSinceLast >= 5 {
                suggestion = CoachSuggestion(
                    title: Tr.t("A fresh start"),
                    message: Tr.f("It has been %lld days. A 20-minute session is a great restart.", daysSinceLast),
                    icon: "flame.fill",
                    colorHex: "FFB547",
                    category: Tr.t("Consistency"),
                    source: Tr.t("Habit momentum research (Lally 2010)")
                )
                return
            }
        }

        // Rule: Protein gap
        if let nutrition = todayNutrition {
            let proteinGap = Double(nutrition.proteinTarget) - nutrition.totalProtein
            if proteinGap > 30 {
                let hour = calendar.component(.hour, from: .now)
                if hour >= 14 { // afternoon check
                    suggestion = CoachSuggestion(
                        title: Tr.f("%lldg protein to go", Int(proteinGap)),
                        message: Tr.f("Add %lldg to reach your protein target. Quick options: Greek yogurt (20g), chicken breast (31g/100g), or a protein shake (25-30g).", Int(proteinGap)),
                        icon: "target",
                        colorHex: "4A9BFF",
                        category: Tr.t("Nutrition"),
                        source: nil
                    )
                    return
                }
            }
        }

        // Rule: Dehydration
        // Jan 2 2027 (expert review): "about 2L" for everyone; it now names their own daily water target.
        let waterGoal = max(250, WaterStore.dailyTargetMl)
        if totalWaterMl < min(1000, waterGoal / 2) {
            let hour = calendar.component(.hour, from: .now)
            if hour >= 12 {
                suggestion = CoachSuggestion(
                    title: Tr.t("Hydration check"),
                    message: Tr.f("Only %lldml logged so far. Your goal today is %@ L. Being low on fluids can make training feel harder.", totalWaterMl, num1(Double(waterGoal) / 1000)),
                    icon: "drop.fill",
                    colorHex: "4A9BFF",
                    category: Tr.t("Hydration"),
                    source: Tr.t("Cheuvront & Kenefick (2014), Comprehensive Physiology")
                )
                return
            }
        }

        // Rule: High readiness on rest day — suggest active recovery
        if let readiness = readiness, readiness >= 80 && !isTrainingDay {
            suggestion = CoachSuggestion(
                title: Tr.t("Recovery is high. A good day for light movement."),
                message: Tr.f("Your recovery is %lld on a rest day. Consider a 20-minute walk or mobility work.", readiness),
                icon: "figure.walk",
                colorHex: "4AE68A",
                category: Tr.t("Recovery"),
                source: nil
            )
            return
        }

        // Rule: Post-training day — recovery focus
        let yesterday = calendar.date(byAdding: .day, value: -1, to: today)!
        let trainedYesterday = weekSessions.contains {
            calendar.startOfDay(for: $0.date) == yesterday
        }
        if trainedYesterday && !isTrainingDay {
            suggestion = CoachSuggestion(
                title: Tr.t("Rest day. Refuel and recover."),
                message: Tr.t("You trained yesterday. Today, focus on sleep (7-9h target), protein (spread across meals), and light movement. Your muscles grow during recovery, not during training."),
                icon: "bed.double.fill",
                colorHex: "8B7BF7",
                category: Tr.t("Recovery"),
                source: nil
            )
            return
        }

        // Default: general wellness tip
        suggestion = nil
    }
}

// MARK: - Data Types

private struct CoachSuggestion {
    let title: String
    let message: String
    let icon: String
    let colorHex: String
    let category: String
    let source: String?
}

