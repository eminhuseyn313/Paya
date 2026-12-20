import SwiftUI
import SwiftData

/// "Your week": one sheet that replaces the four weekly summaries.
struct WeekSheet: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Environment(AppState.self) private var appState
    @State private var week = DayTotals.Week()
    @State private var showRecap = false
    @State private var detail: WeekDetail?

    private var headline: String {
        if week.plannedWorkouts > 0 && week.workouts >= week.plannedWorkouts { return Tr.t("A strong training week") }
        if week.workouts == 0 { return Tr.t("A quiet week so far") }
        return Tr.t("The week is on its way")
    }

    private func tons(_ kg: Double) -> String {
        kg >= 1000 ? String(format: "%.1f %@", kg / 1000, Tr.t("t")) : "\(Int(kg)) \(Tr.t("kg"))"
    }

    private var volumeSub: String {
        guard week.lastWeekVolumeKg > 0, week.volumeKg > 0 else { return Tr.t("Lifted this week") }
        let pct = Int(((week.volumeKg - week.lastWeekVolumeKg) / week.lastWeekVolumeKg * 100).rounded())
        if pct >= 0 { return Tr.f("Up %lld%% on last week", pct) }
        return Tr.f("%lld%% less than last week", -pct)
    }

    private var oneStep: (String, String) {
        if let h = week.avgSleepHours, h < 7 {
            return (Tr.t("Go to bed 30 minutes earlier on 3 nights"), Tr.t("Your sleep averaged under 7 hours."))
        }
        if week.loggedFoodDays > 0 && week.proteinDays < max(1, week.loggedFoodDays / 2) {
            return (Tr.t("Add one protein meal a day"), Tr.t("You reached your protein goal on few days."))
        }
        if week.plannedWorkouts > 0 && week.workouts < week.plannedWorkouts {
            return (Tr.t("Plan your next workout now"), Tr.t("You are one step from your weekly goal."))
        }
        return (Tr.t("Keep the same rhythm next week"), Tr.t("Nothing needs fixing."))
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Pulse.homeGap) {
                    Text(verbatim: Tr.t("THIS WEEK")).font(.pulse(size: 13, weight: .bold)).foregroundColor(Pulse.textSecondary)
                    Text(verbatim: headline).font(.pulse(size: 24, weight: .bold, design: .rounded)).foregroundColor(Pulse.textPrimary)

                    VStack(spacing: 0) {
                        PStatusRow(icon: "dumbbell.fill", tint: Pulse.energy,
                                   title: Tr.f("%lld of %lld workouts", week.workouts, max(week.plannedWorkouts, week.workouts)),
                                   sub: Tr.t("Counted once, duplicates removed"), chip: week.workouts >= week.plannedWorkouts && week.plannedWorkouts > 0 ? Tr.t("Done") : nil,
                                   action: { detail = .workouts })
                        Divider().overlay(Color.white.opacity(0.06))
                        PStatusRow(icon: "scalemass.fill", tint: Pulse.nutrition, title: tons(week.volumeKg), sub: volumeSub,
                                   action: { detail = .workouts })
                        Divider().overlay(Color.white.opacity(0.06))
                        PStatusRow(icon: "fork.knife", tint: Pulse.nutrition,
                                   title: Tr.f("Protein goal on %lld of %lld days", week.proteinDays, week.loggedFoodDays),
                                   sub: Tr.t("Days with food logged"),
                                   action: { detail = .protein })
                        Divider().overlay(Color.white.opacity(0.06))
                        PStatusRow(icon: "moon.stars.fill", tint: Pulse.recovery,
                                   title: week.avgSleepHours.map { Tr.f("%@ average sleep", DurationText.hm($0)) } ?? Tr.t("No sleep data yet"),
                                   sub: week.avgSleepHours.map { $0 >= 7 ? Tr.t("At or above 7 hours") : Tr.t("Below 7 hours") } ?? Tr.t("Wear your watch tonight"),
                                   chip: (week.avgSleepHours ?? 0) >= 7 ? Tr.t("Good") : nil, chipGood: true,
                                   action: { detail = .sleep })
                    }
                    .padding(.horizontal, 16).padding(.vertical, 4)
                    .pulseSurface(padding: 0)

                    VStack(alignment: .leading, spacing: 8) {
                        Text(verbatim: Tr.t("One step for next week")).font(.pulse(size: 13, weight: .bold)).foregroundColor(Pulse.textSecondary)
                        Text(verbatim: oneStep.0).font(.pulse(size: 17, weight: .semibold)).foregroundColor(Pulse.textPrimary)
                        Text(verbatim: oneStep.1).font(.pulse(size: 15)).foregroundColor(Pulse.textSecondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .pulseSurface(padding: 16)

                    Button { showRecap = true } label: {
                        Text(verbatim: Tr.t("Share my week"))
                            .font(.pulse(size: 17, weight: .semibold))
                            .foregroundColor(Pulse.onFill)
                            .frame(maxWidth: .infinity, minHeight: 52)
                            .background(Pulse.energy)
                            .clipShape(RoundedRectangle(cornerRadius: 16))
                    }
                }
                .padding(16)
            }
            .background(Pulse.canvasFallback.ignoresSafeArea())
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Text(verbatim: Tr.t("Your week")).font(.pulse(size: 17, weight: .bold))
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button(Tr.t("Close")) { dismiss() }.frame(minHeight: 44)
                }
            }
            .sheet(item: $detail) { WeekDetailSheet(kind: $0) }
            .sheet(isPresented: $showRecap) {
                WeeklyHealthRecapView(history: BiometricStore.shared.history, workouts: week.workouts)
            }
        }
        .task {
            week = DayTotals.week(context: modelContext,
                                  proteinTarget: appState.profile.proteinTargetG,
                                  plannedPerWeek: max(1, TrainingDayStore.all(context: modelContext).count))
        }
        .presentationDetents([.large])
    }
}

enum WeekDetail: String, Identifiable {
    case workouts, protein, sleep
    var id: String { rawValue }
}

/// Where a Həftən row leads: the real list behind the number.
struct WeekDetailSheet: View {
    let kind: WeekDetail
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @State private var nutrition = NutritionViewModel()

    private var title: String {
        switch kind {
        case .workouts: return Tr.t("Workouts")
        case .protein: return Tr.t("Protein")
        case .sleep: return Tr.t("Sleep")
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: Pulse.homeGap) {
                    switch kind {
                    case .workouts: SessionHistoryCardV2()
                    case .protein: NutritionWeekCard(vm: nutrition, modelContext: modelContext)
                    case .sleep: SleepHypnogramCard()
                    }
                }
                .padding(16)
            }
            .background(Pulse.canvasFallback.ignoresSafeArea())
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button(Tr.t("Close")) { dismiss() }.frame(minHeight: 44) } }
            .task { nutrition.load(context: modelContext) }
        }
        .presentationDetents([.large])
    }
}
