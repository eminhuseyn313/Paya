import SwiftUI
import SwiftData

/// "Your week": one sheet that replaces the four weekly summaries.
struct WeekSheet: View {
    /// Set by Home so "Bağla" always closes the sheet, even if the environment dismiss is lost.
    var onClose: (() -> Void)? = nil
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Environment(AppState.self) private var appState
    @State private var week = DayTotals.Week()
    @State private var showRecap = false
    @State private var detail: WeekDetail?
    @State private var gym: [TrainingSession] = []
    @State private var showLast = false

    private var headline: String {
        if week.plannedWorkouts > 0 && week.workouts >= week.plannedWorkouts { return Tr.t("A strong training week") }
        if week.workouts == 0 { return Tr.t("A quiet week so far") }
        return Tr.t("The week is on its way")
    }

    /// Days of this week that have started (Monday = 1). The denominator people expect.
    private var daysSoFar: Int {
        let cal = Calendar.current
        let start = cal.dateInterval(of: .weekOfYear, for: .now)?.start ?? .now
        return max(1, (cal.dateComponents([.day], from: start, to: cal.startOfDay(for: .now)).day ?? 0) + 1)
    }
    private var goalDays: Int { max(1, week.plannedWorkouts) }
    private var thisWeekDays: Int { GymWeek.dayCount(gym) }
    private var streakWeeks: Int { GymWeek.streak(gym, planned: goalDays) }
    private var lastWeekDays: Int {
        let cal = Calendar.current
        let ref = cal.date(byAdding: .day, value: -7, to: .now) ?? .now
        return GymWeek.dayCount(gym, weekOf: ref)
    }

    private var weekTiles: [SheetTile] {
        if showLast {
            return [SheetTile(label: Tr.t("Workouts"), value: "\(lastWeekDays)", sub: Tr.t("last week"), tint: Pulse.energy),
                    SheetTile(label: Tr.t("Volume"), value: tons(week.lastWeekVolumeKg), sub: Tr.t("last week"), tint: Pulse.energy)]
        }
        let last = gym.filter { GymWeek.isGym($0) }.map(\.date).max()
        let lastText = last.map { $0.formatted(.dateTime.day().month(.abbreviated)) } ?? "–"
        return [SheetTile(label: Tr.t("Last workout"), value: lastText, sub: Tr.t("Gym"), tint: Pulse.energy),
                SheetTile(label: Tr.t("Goal"), value: Tr.f("%lld workouts", goalDays), sub: Tr.t("per week"), tint: Pulse.energy)]
    }

    private var dayBars: [Double?] {
        let cal = Calendar.current
        let offset = showLast ? -7 : 0
        return SheetDays.last7().dates.map { d in
            let day = cal.date(byAdding: .day, value: offset, to: d) ?? d
            return gym.contains { cal.isDate($0.date, inSameDayAs: day) } ? 1.0 : nil
        }
    }

    private func tons(_ kg: Double) -> String {
        VolumeText.text(kg: kg, useLbs: appState.profile.prefersLbs)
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
                VStack(alignment: .leading, spacing: 0) {   // Dec 30 spacing rule: gap only below views that show
                    Group {
                    Text(verbatim: headline).font(.pulse(size: 24, weight: .bold, design: .rounded)).foregroundColor(Pulse.textPrimary)

                    // Hero: gym days this week vs the goal, one number, one word.
                    SheetHeroRing(progress: Double(thisWeekDays) / Double(max(1, goalDays)), tint: Pulse.energy,
                                  big: "\(thisWeekDays)/\(goalDays)",
                                  word: streakWeeks > 0 ? Tr.f("%lld weeks in a row", streakWeeks) : Tr.t("workouts this week"))

                    Picker("", selection: $showLast) {
                        Text(Tr.t("This week")).tag(false)
                        Text(Tr.t("Last week")).tag(true)
                    }
                    .pickerStyle(.segmented).frame(minHeight: 44)

                    SheetTiles(tiles: weekTiles)
                    SheetDayBars(values: dayBars, labels: SheetDays.last7().labels, tint: Pulse.energy,
                                 caption: showLast ? Tr.t("Last 7 days before this week") : Tr.t("Last 7 days · gym"), maxValue: 1.3)
                    // Moved here from the Home week card (H3 keeps that card to n/goal, last workout and days).
                    Text(verbatim: streakWeeks >= 1
                         ? Tr.t("Rest days are part of the plan. Keep hitting your weekly goal.")
                         : Tr.t("Hit your weekly goal to start a streak. Rest days are fine."))
                        .font(.pulse(size: 13)).foregroundColor(Pulse.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)

                    VStack(spacing: 0) {
                        PStatusRow(icon: "dumbbell.fill", tint: Pulse.energy,
                                   title: Tr.f("%lld of %lld workouts", week.workouts, max(1, week.plannedWorkouts)),
                                   sub: week.plannedWorkouts > 0 ? Tr.f("Plan: %lld this week", week.plannedWorkouts) : Tr.t("This week"),
                                   action: { detail = .workouts })
                        Divider().overlay(Pulse.ink.opacity(0.06))
                        // "0 kq" read as a failure; with no weighted sets say that plainly instead.
                        PStatusRow(icon: "scalemass.fill", tint: Pulse.nutrition,
                                   title: week.volumeKg > 0 ? tons(week.volumeKg) : NCopy.t("No weights logged", "Çəki qeyd olunmayıb"),
                                   sub: week.volumeKg > 0 ? volumeSub : NCopy.t("This week", "Bu həftə"),
                                   action: { detail = .workouts })
                        Divider().overlay(Pulse.ink.opacity(0.06))
                        PStatusRow(icon: "fork.knife", tint: Pulse.nutrition,
                                   title: Tr.f("Protein goal on %lld of %lld days", week.proteinDays, daysSoFar),
                                   sub: Tr.f("Food logged on %lld days", week.loggedFoodDays),
                                   action: { detail = .protein })
                        Divider().overlay(Pulse.ink.opacity(0.06))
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
                    .homeSlot()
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
                    Button(Tr.t("Close")) { if let onClose { onClose() } else { dismiss() } }.frame(minHeight: 44)
                }
            }
            .sheet(item: $detail) { WeekDetailSheet(kind: $0) }
            .sheet(isPresented: $showRecap) {
                WeeklyHealthRecapView(history: BiometricStore.shared.history, workouts: week.workouts)
            }
        }
        .task {
            let pid = ActiveProfile.id
            gym = ((try? modelContext.fetch(FetchDescriptor<TrainingSession>(
                predicate: #Predicate { $0.profileId == pid && $0.isCompleted == true }))) ?? []).filter { GymWeek.isGym($0) }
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
                VStack(spacing: 0) {   // Dec 30 spacing rule: gap only below views that show
                    Group {
                    switch kind {
                    case .workouts: SessionHistoryCardV2()
                    case .protein: NutritionWeekCard(vm: nutrition, modelContext: modelContext)
                    case .sleep: SleepHypnogramCard()
                    }
                                    }
                    .homeSlot()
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
