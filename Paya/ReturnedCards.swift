import SwiftUI
import SwiftData

// MARK: - Hidden cards brought back (Emin, Dec 24: "Lets do all of them … everything")
// 21 cards were still in the code but no screen showed them after earlier redesigns.
// The 9 I suggested sit on their screen; the 12 that repeat an existing card sit inside a
// "More cards" fold-out on the same screen, closed by default. Nothing was removed.

/// Closed-by-default fold-out that holds the cards which repeat something already on the screen.
struct MoreCardsFold<Content: View>: View {
    @ViewBuilder var content: () -> Content
    @State private var open = false

    var body: some View {
        VStack(spacing: HomeSpace.cardGap) {   // Dec 30: same 16 pt as between all cards
            Button { withAnimation(Pulse.Motion.standard) { open.toggle() }; Haptics.select() } label: {
                HStack {
                    Text(verbatim: NCopy.t("More cards", "Daha çox kart"))
                        .font(.pulse(size: 15, weight: .semibold)).foregroundColor(Pulse.textPrimary)
                    Spacer()
                    Image(systemName: open ? "chevron.up" : "chevron.down")
                        .font(.pulse(size: 13, weight: .bold)).foregroundColor(Pulse.textTertiary)
                }
                .padding(.horizontal, 16).frame(minHeight: 48)
                .background(RoundedRectangle(cornerRadius: 18).fill(Pulse.surfaceFallback))
            }
            .buttonStyle(.plain)
            if open { content() }
        }
    }
}

/// Home: recent achievements, rest-day ideas, the fresh morning brief; fold-out with the repeats.
struct HomeReturnedCards: View {
    @Environment(AppState.self) private var appState
    @Environment(\.modelContext) private var modelContext
    @State private var showBrief = false

    var body: some View {
        VStack(spacing: 0) {   // Dec 30: each card brings its own gap (.homeSlot), hidden ones none
            // Dec 30 (still "Səhər xülasəsi · Xoş gördük" at 15:35): the brief sits on Home in the morning;
            // after noon it moves into "Daha çox kart", still one tap away.
            let morning = Calendar.current.component(.hour, from: .now) < 12
            if morning { MorningBriefHeroCard(onOpen: { showBrief = true }).homeSlot() }
            MilestoneCelebrationCard().homeSlot()
            // QA Dec 31: no real readiness input → nil (the cards show "No data yet"), not the neutral 72/75.
            if !appState.isTrainingDay { RestDayCard(readinessScore: readinessOrNil).homeSlot() }
            MoreCardsFold {
                if !morning { MorningBriefHeroCard(onOpen: { showBrief = true }) }
                MomentumCard()
                ReadyToTrainCard(readinessScore: readinessOrNil, freshMuscles: [], sorenessLevel: nil)
                OfflineCoachCard()
                QuickHydrationCard(modelContext: modelContext)
            }
        }
        .sheet(isPresented: $showBrief) { MorningBriefView() }
    }

    /// QA Dec 31: today's readiness number only when a real input fed it.
    private var readinessOrNil: Int? {
        appState.todayState.hasReadinessData ? appState.todayState.score : nil
    }
}

/// Məşq, before a workout: warm-up and weekly volume check; fold-out with the repeats.
struct TrainReturnedCards: View {
    @Environment(\.modelContext) private var modelContext
    @State private var last: TrainingSession?

    var body: some View {
        VStack(spacing: 12) {
            // Dec 30: the dynamic warm-up is in the one Qızınma sheet, the volume check in the Qeydlər card.
            MoreCardsFold {
                PreSessionMoodCheck(onComplete: {})
                WeeklyPlanCard()
                if let last { LastSessionCard(session: last) }
            }
        }
        .task {
            let pid = ActiveProfile.id
            var fd = FetchDescriptor<TrainingSession>(predicate: #Predicate { $0.isCompleted && $0.profileId == pid },
                                                      sortBy: [SortDescriptor(\.date, order: .reverse)])
            fd.fetchLimit = 1
            last = (try? modelContext.fetch(fd))?.first
        }
    }
}

/// İrəliləyiş: build your own correlation; fold-out with weekly review, consistency and weekly numbers.
struct ProgressReturnedCards: View {
    @Environment(\.modelContext) private var modelContext
    @State private var showBuilder = false
    @State private var showReview = false
    @State private var week = DayTotals.Week()
    @State private var streak = 0

    var body: some View {
        VStack(spacing: 12) {
            CorrelationBuilderCard(onOpen: { showBuilder = true })
            MoreCardsFold {
                WeeklyReviewCard(onTap: { showReview = true })
                TrainingConsistencyBanner()
                WeeklyStatsCard(thisWeekSessions: week.workouts, plannedSessions: week.plannedWorkouts,
                                weekStreak: streak, thisWeekVolume: week.volumeKg)
            }
        }
        .sheet(isPresented: $showBuilder) { CorrelationBuilderView() }
        .sheet(isPresented: $showReview) { WeeklyReviewView() }
        .task {
            week = DayTotals.week(context: modelContext, proteinTarget: 0, plannedPerWeek: 3)
            let pid = ActiveProfile.id
            let done = (try? modelContext.fetch(FetchDescriptor<TrainingSession>(
                predicate: #Predicate { $0.isCompleted && $0.profileId == pid }))) ?? []
            streak = WeekStreak.detail(dates: done.filter { GymWeek.isGym($0) }.map(\.date),
                                       planned: max(1, week.plannedWorkouts)).weeks
        }
    }
}

/// Sağlamlıq: habits vs recovery and sleep stages; fold-out with strain and the health story.
struct HealthReturnedCards: View {
    @Environment(AppState.self) private var appState
    @Environment(\.modelContext) private var modelContext
    @State private var narrative: DailyNarrativeEngine.Narrative?
    @State private var loading = true

    var body: some View {
        VStack(spacing: 0) {   // Dec 30 spacing rule: gap only below views that show
            Group {
            BehaviorRecoveryCard()
            SleepStagesCard()
            MoreCardsFold {
                StrainCard(readiness: appState.todayState.hasReadinessData ? appState.todayState.score : nil)   // QA Dec 31
                NarrativeCard(narrative: narrative, isLoading: loading)
            }
                    }
            .homeSlot()
        }
        .task {
            narrative = await DailyNarrativeEngine.build(context: modelContext, sexRaw: appState.profile.sexRaw,
                                                         flareAssessment: nil, wellnessInsights: [])
            loading = false
        }
    }
}
