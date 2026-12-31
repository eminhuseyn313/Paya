import SwiftUI
import SwiftData

/// "Mən": one page behind the avatar. A bento of tiles that open the pages that already exist.
struct MeHubView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(AppState.self) private var appState
    @Environment(\.modelContext) private var modelContext
    @State private var workouts = 0
    @State private var weekDone = 0
    @State private var weekGoal = 1

    private enum Page: String, Identifiable {
        case coach, journey, profile, knows, settings, strap, program
        var id: String { rawValue }
    }
    @State private var page: Page?

    private func tile(_ icon: String, _ title: String, _ sub: String, tint: Color, wide: Bool = false, _ p: Page) -> some View {
        Button { page = p } label: {
            VStack(alignment: .leading, spacing: 8) {
                Image(systemName: icon)
                    .font(.pulse(size: 20, weight: .semibold)).foregroundColor(tint)
                    .frame(width: 44, height: 44)
                    .background(tint.opacity(0.14), in: Circle())
                Text(verbatim: title).font(.pulse(size: 17, weight: .bold)).foregroundColor(Pulse.textPrimary).lineLimit(2).minimumScaleFactor(0.85).fixedSize(horizontal: false, vertical: true)
                Text(verbatim: sub).font(.pulse(size: 13)).foregroundColor(Pulse.textSecondary).lineLimit(2)
            }
            .frame(maxWidth: .infinity, minHeight: 120, alignment: .leading)
            .padding(16)
            .background(RoundedRectangle(cornerRadius: 20).fill(Pulse.surfaceFallback))
        }
        .buttonStyle(PulsePress())
    }

    private var nextMilestone: Int { [10, 25, 50, 75, 100, 150, 200, 300].first { $0 > workouts } ?? (workouts + 50) }

    private func load() {
        let all = (try? modelContext.fetch(FetchDescriptor<TrainingSession>(predicate: #Predicate { $0.isCompleted }))) ?? []
        workouts = all.filter { GymWeek.isGym($0) }.count
        weekGoal = max(1, TrainingDayStore.allSnapshots(context: modelContext).count)
        weekDone = min(GymWeek.dayCount(all), weekGoal)
    }

    private var coachTile: some View {
        let score = appState.todayState.score
        return Button { page = .coach } label: {
            HStack(spacing: 14) {
                TrainScoreRing(score: score, size: 64, hasData: appState.todayState.hasReadinessData)   // QA Dec 31
                VStack(alignment: .leading, spacing: 4) {
                    Text(Tr.t("Virtual coach")).font(.pulse(size: 17, weight: .bold)).foregroundColor(Pulse.textPrimary)
                    Text(verbatim: appState.todayState.call.sentence).font(.pulse(size: 14)).foregroundColor(Pulse.textSecondary)
                        .lineLimit(2).multilineTextAlignment(.leading)
                    Text(Tr.t("Ask about your training")).font(.pulse(size: 13, weight: .semibold)).foregroundColor(Pulse.aiText)
                }
                Spacer(minLength: 0)
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 24).fill(Pulse.surfaceFallback))
        }
        .buttonStyle(PulsePress())
    }

    private func ringTile(_ title: String, _ value: String, _ progress: Double, _ sub: String, tint: Color, _ p: Page) -> some View {
        Button { page = p } label: {
            VStack(alignment: .leading, spacing: 8) {
                ZStack {
                    Circle().stroke(tint.opacity(0.15), lineWidth: 6)
                    Circle().trim(from: 0, to: max(0.02, min(1, progress))).stroke(tint, style: StrokeStyle(lineWidth: 6, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                    Text(verbatim: value).font(.pulse(size: 15, weight: .heavy, design: .rounded)).monospacedDigit()
                        .foregroundColor(Pulse.textPrimary).minimumScaleFactor(0.6)
                }
                .frame(width: 56, height: 56)
                Text(verbatim: title).font(.pulse(size: 17, weight: .bold)).foregroundColor(Pulse.textPrimary).lineLimit(1)
                Text(verbatim: sub).font(.pulse(size: 13)).foregroundColor(Pulse.textSecondary).lineLimit(1)
            }
            .frame(maxWidth: .infinity, minHeight: 140, alignment: .leading)
            .padding(16)
            .background(RoundedRectangle(cornerRadius: 20).fill(Pulse.surfaceFallback))
        }
        .buttonStyle(PulsePress())
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 12) {
                    // Bento B: wide coach tile with the Bərpa ring, today's line and the first question.
                    coachTile
                    HStack(spacing: 12) {
                        ringTile(Tr.t("Program"), "\(weekDone)/\(weekGoal)", Double(weekDone) / Double(max(1, weekGoal)),
                                 Tr.t("This week"), tint: Pulse.energy, .program)
                        ringTile(Tr.t("My journey"), "\(workouts)", min(1, Double(workouts) / Double(nextMilestone)),
                                 Tr.f("Next stage: %lld", nextMilestone), tint: Pulse.positive, .journey)
                    }
                    HStack(spacing: 12) {
                        tile("person.fill", Tr.t("Profile"),
                             "\(Int(appState.todayCalorieTarget)) \(Tr.t("kcal")) · \(Int(appState.profile.proteinTargetG)) \(Tr.t("g"))",
                             tint: Pulse.recovery, .profile)
                        tile("applewatch", Tr.t("Devices"), Tr.t("Heart-rate strap"), tint: Pulse.hydration, .strap)
                    }
                    HStack(spacing: 12) {
                        tile("brain.head.profile", Tr.t("How Paya knows you"), Tr.t("What Paya learned"), tint: Pulse.ai, .knows)
                        tile("gearshape.fill", Tr.t("Settings"), appState.profile.prefersLbs ? "lb" : Tr.t("kg"), tint: Pulse.textSecondary, .settings)
                    }
                }
                .padding(16)
            }
            .background(Pulse.canvasFallback.ignoresSafeArea())
            .navigationTitle(Tr.t("Me"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { Button(Tr.t("Close")) { dismiss() } }
            }
            .onAppear(perform: load)
            .sheet(item: $page) { p in
                switch p {
                case .coach: AskPayaView()
                case .journey: MyJourneyView()
                case .profile: ProfileSwitcherView()
                case .knows: KnowsYouView { }
                case .settings: SettingsView()
                case .strap: NavigationStack { HeartRateMonitorView() }
                case .program: GymRoadmapSheet()
                }
            }
        }
    }
}
