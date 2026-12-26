import SwiftUI
import SwiftData

// MARK: - Weekly Summary Share Card
// Lightweight accountability feature — share a rendered weekly summary
// card via iMessage/WhatsApp/Instagram Stories. Users with workout
// partners are 40% more likely to maintain their routine after 6 months
// (Irwin et al. 2012).
//
// This is NOT a social network. Zero backend, zero accounts to create.
// It's just a beautiful rendered image summarizing the week's work,
// shared via the native iOS share sheet. Social proof without the
// infrastructure.

struct WeeklySummaryShareCard: View {

    @Environment(AppState.self) private var appState
    @Environment(\.modelContext) private var modelContext

    @State private var sessionsThisWeek = 0
    @State private var totalVolumeKg: Double = 0
    @State private var proteinHitDays = 0
    @State private var prCount = 0
    @State private var currentStreak = 0
    @State private var avgDuration = 0
    @State private var showShareSheet = false
    @State private var shareImage: UIImage?
    @State private var hasData = false

    // Dec 26: an empty Group never fires onAppear/task, so this card never loaded and stayed hidden.
    // A zero-height placeholder shows until the first load; then the card shows or hides as before.
    @State var didAppearOnce = false

    var body: some View {
        Group {
            if !didAppearOnce { Color.clear.frame(height: 0) } else if hasData {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Image(systemName: "person.2.fill")
                            .foregroundColor(Pulse.ai)
                        Text("Share your week")
                            .font(.pulse(size: 15, weight: .semibold))
                        Spacer()
                        Text("Accountability")
                            .font(.pulse(.caption))
                            .foregroundColor(Pulse.aiText)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(Pulse.ai.opacity(0.1))
                            .clipShape(Capsule())
                    }

                    // Preview stats
                    HStack(spacing: 0) {
                        miniStat(value: "\(sessionsThisWeek)", label: "Sessions", icon: "dumbbell.fill", color: Pulse.hydration)
                        miniStat(value: "\(prCount)", label: "PRs", icon: "trophy.fill", color: Pulse.warning)
                        miniStat(value: "\(proteinHitDays)/7", label: "Protein days", icon: "fork.knife", color: Pulse.positive)
                        miniStat(value: "\(currentStreak)w", label: "Streak", icon: "flame.fill", color: Pulse.energy)
                    }

                    Text("Send your training buddy a summary card to keep each other accountable. 40% better adherence with a training partner.")
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.textTertiary)

                    Button {
                        shareImage = renderWeeklyCard()
                        showShareSheet = true
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "square.and.arrow.up")
                                .font(.pulse(.caption))
                            Text("Share weekly summary")
                                .font(.pulse(.caption))
                        }
                        .foregroundColor(Pulse.onFill)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(Pulse.ai)
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                    }
                }
                .payaCard(padding: 14)
                .sheet(isPresented: $showShareSheet) {
                    if let image = shareImage {
                        ShareSheet(items: [image])
                    }
                }
            }
        }
        .task { try? await Task.sleep(nanoseconds: 150_000_000); guard !Task.isCancelled else { return }; loadWeekData(); didAppearOnce = true }
    }

    private func miniStat(value: String, label: String, icon: String, color: Color) -> some View {
        VStack(spacing: 4) {
            Image(systemName: icon)
                .font(.pulse(.caption))
                .foregroundColor(color)
            Text(value)
                .font(.pulse(size: 15, weight: .bold, design: .rounded))
            Text(label)
                .font(.pulse(.caption))
                .foregroundColor(Pulse.textTertiary)
        }
        .frame(maxWidth: .infinity)
    }

    private func loadWeekData() {
        let calendar = Calendar.current
        let pid = ActiveProfile.id
        let today = calendar.startOfDay(for: Date())
        let weekAgo = calendar.date(byAdding: .day, value: -7, to: today)!

        // Sessions
        let sessionDesc = FetchDescriptor<TrainingSession>(
            predicate: #Predicate<TrainingSession> {
                $0.profileId == pid && $0.isCompleted && $0.date >= weekAgo
            }
        )
        let sessions = (try? modelContext.fetch(sessionDesc)) ?? []
        sessionsThisWeek = Set(sessions.filter { GymWeek.isGym($0) }.map { calendar.startOfDay(for: $0.date) }).count

        guard sessionsThisWeek > 0 else { return }
        hasData = true

        // Volume
        totalVolumeKg = sessions.reduce(0.0) { total, session in
            total + session.exercises.reduce(0.0) { t, ex in
                t + ex.sets.filter(\.isCompleted).reduce(0.0) { $0 + $1.volumeKg }
            }
        }

        // Duration
        let totalDuration = sessions.reduce(0) { $0 + $1.durationMinutes }
        avgDuration = sessions.isEmpty ? 0 : totalDuration / sessions.count

        // Protein hit days
        let nutritionDesc = FetchDescriptor<NutritionLog>(
            predicate: #Predicate<NutritionLog> {
                $0.profileId == pid && $0.date >= weekAgo
            }
        )
        let nutritionLogs = (try? modelContext.fetch(nutritionDesc)) ?? []
        proteinHitDays = nutritionLogs.filter { $0.totalProtein >= $0.proteinTarget }.count

        // PRs this week
        let prs = ProgressAnalytics.recentPRs(sessions: sessions, daysBack: 7)
        prCount = prs.count

        // Streak
        let allSessionsDesc = FetchDescriptor<TrainingSession>(
            predicate: #Predicate<TrainingSession> { $0.profileId == pid && $0.isCompleted },
            sortBy: [SortDescriptor(\.date, order: .reverse)]
        )
        let allSessions = (try? modelContext.fetch(allSessionsDesc)) ?? []
        currentStreak = weekStreak(allSessions)
    }

    private func weekStreak(_ sessions: [TrainingSession]) -> Int {
        let calendar = Calendar.current
        guard !sessions.isEmpty else { return 0 }
        var weeksWithSession = Set<DateComponents>()
        for session in sessions {
            weeksWithSession.insert(calendar.dateComponents([.yearForWeekOfYear, .weekOfYear], from: session.date))
        }
        var streak = 0
        var checkWeekStart = calendar.date(
            from: calendar.dateComponents([.yearForWeekOfYear, .weekOfYear], from: Date())
        ) ?? Date()
        for weekIndex in 0..<52 {
            let comps = calendar.dateComponents([.yearForWeekOfYear, .weekOfYear], from: checkWeekStart)
            if weeksWithSession.contains(comps) {
                streak += 1
            } else if weekIndex > 0 {
                break
            }
            checkWeekStart = calendar.date(byAdding: .weekOfYear, value: -1, to: checkWeekStart) ?? checkWeekStart
        }
        return streak
    }

    // MARK: - Render Weekly Card Image

    @MainActor
    private func renderWeeklyCard() -> UIImage {
        let useLbs = appState.profile.prefersLbs
        let volume = useLbs ? totalVolumeKg * WeightUnit.lbPerKg : totalVolumeKg
        let unit = WeightUnit.label(useLbs)
        let name = appState.profile.name

        let view = VStack(spacing: 0) {
            // Dark header
            VStack(spacing: 6) {
                HStack {
                    Text("Paya")
                        .font(.pulse(size: 15, weight: .black))
                        .foregroundColor(.white.opacity(0.7))
                    Spacer()
                    Text("Weekly Report")
                        .font(.pulse(.caption))
                        .foregroundColor(.white.opacity(0.7))
                }
                HStack(alignment: .firstTextBaseline) {
                    Text(name)
                        .font(.pulse(size: 24, weight: .black))
                        .foregroundColor(.white)
                    Spacer()
                    if currentStreak > 0 {
                        HStack(spacing: 3) {
                            Image(systemName: "flame.fill")
                                .font(.pulse(.caption))
                            Text("\(currentStreak)w streak")
                                .font(.pulse(.caption))
                        }
                        .foregroundColor(Pulse.nutrition)
                    }
                }
            }
            .padding(20)
            .background(Color(hex: "1a1a2e"))

            // Stats grid
            VStack(spacing: 12) {
                HStack(spacing: 12) {
                    shareStatBox(
                        value: "\(sessionsThisWeek)",
                        label: "Sessions",
                        icon: "dumbbell.fill",
                        color: Pulse.hydration
                    )
                    shareStatBox(
                        value: String(format: "%.0f %@", volume, unit),
                        label: "Volume",
                        icon: "scalemass.fill",
                        color: Pulse.ai
                    )
                }
                HStack(spacing: 12) {
                    shareStatBox(
                        value: "\(prCount) PRs",
                        label: "Records",
                        icon: "trophy.fill",
                        color: Pulse.warning
                    )
                    shareStatBox(
                        value: "\(proteinHitDays)/7",
                        label: "Protein target hit",
                        icon: "fork.knife",
                        color: Pulse.positive
                    )
                }
                HStack(spacing: 12) {
                    shareStatBox(
                        value: "\(avgDuration)min",
                        label: "Avg session",
                        icon: "clock.fill",
                        color: Pulse.recovery
                    )
                    shareStatBox(
                        value: currentStreak > 0 ? Tr.f("%lld weeks", currentStreak) : "—",
                        label: "Training streak",
                        icon: "flame.fill",
                        color: Pulse.energy
                    )
                }
            }
            .padding(16)
            .background(Pulse.canvasFallback)

            // Footer
            HStack {
                Text("Tracked with Paya — 100% on-device")
                    .font(.pulse(.caption))
                    .foregroundColor(.white.opacity(0.65))
                Spacer()
                Image(systemName: "lock.shield.fill")
                    .font(.pulse(.caption))
                    .foregroundColor(.white.opacity(0.3))
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 10)
            .background(Color(hex: "1a1a2e"))
        }
        .frame(width: 360)
        .clipShape(RoundedRectangle(cornerRadius: 16))

        let renderer = ImageRenderer(content: view)
        renderer.scale = 3
        return renderer.uiImage ?? UIImage()
    }

    private func shareStatBox(value: String, label: String, icon: String, color: Color) -> some View {
        HStack(spacing: 8) {
            Image(systemName: icon)
                .font(.pulse(.bodySm))
                .foregroundColor(color)
                .frame(width: 20)
            VStack(alignment: .leading, spacing: 1) {
                Text(value)
                    .font(.pulse(size: 16, weight: .bold, design: .rounded))
                Text(label)
                    .font(.pulse(.caption))
                    .foregroundColor(Pulse.textTertiary)
            }
            Spacer()
        }
        .padding(10)
        .background(Pulse.surfaceFallback)
        .clipShape(RoundedRectangle(cornerRadius: 10))
    }
}
