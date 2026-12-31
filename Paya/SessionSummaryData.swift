import SwiftUI
import SwiftData

// MARK: - Session summary data
//
// Everything the post-workout summary shows, computed once from the saved session and
// existing engines (no new research, nothing stored). The same data drives the one-time
// celebration and the re-openable "Session summary" in History.
//
// Heuristics (labelled in the UI where it matters):
//  - Headline / "what changed" come from SessionVerdictEngine (same-day previous session).
//  - PR = best Epley e1RM (w * (1 + reps/30), reps <= 12) above every earlier log of that lift.
//  - Week streak = GymWeek.streak, the same number as Home (QA Dec 31).
//  - Protein tip = a quarter of the user's own daily protein target per meal (simple split,
//    a convention rather than a prescription).

struct SessionSummaryData {

    struct PR: Identifiable {
        let id = UUID()
        let name: String
        let e1rmKg: Double
        let previousKg: Double
    }

    var volumeKg: Double = 0
    var totalReps = 0
    var completedSets = 0
    /// All set rows saved on the session (completed or not) — shows "of N planned" when larger.
    var rowSets = 0
    var exerciseCount = 0

    /// One duration for the whole screen: the watch's when it recorded this session.
    var durationSec = 0
    var watch: WatchWorkoutSummary?

    var verdict: SessionVerdictEngine.Verdict?
    var prs: [PR] = []

    var weekOrdinal = 1
    var weekTarget = 3
    var weekStreak = 0

    var nextDayText: String?
    var mealTip: String?

    var hrSamples: [Int] = []
    var hrInterval = 5
    var avgHR: Int?
    var peakHR: Int?
    var maxHR = 190
    /// A chart is only drawn when the samples cover most of the session.
    var hasReliableHRChart = false

    var hasVolume: Bool { volumeKg > 10 }

    // MARK: Build

    @MainActor
    static func build(session: TrainingSession, context: ModelContext, profile: UserProfile,
                      includeNext: Bool) -> SessionSummaryData {
        var d = SessionSummaryData()
        let completed = session.exercises.flatMap { $0.sets }.filter { $0.isCompleted }
        d.volumeKg = completed.reduce(0) { $0 + $1.volumeKg }
        d.totalReps = completed.reduce(0) { $0 + $1.reps }
        d.completedSets = completed.count
        d.rowSets = session.exercises.reduce(0) { $0 + $1.sets.count }
        d.exerciseCount = session.exercises.filter { $0.sets.contains { $0.isCompleted } }.count

        // Duration: prefer the watch's.
        d.watch = WatchWorkoutSummaryStore.match(sessionStart: session.date, durationMinutes: session.durationMinutes)
        if let w = d.watch, w.durationSec > 60 {
            d.durationSec = Int(w.durationSec)
        } else {
            d.durationSec = session.durationMinutes * 60
        }

        // Verdict (read-only use of the engine's public API).
        let maxHR = LiveHRManager.shared.maxHR
        d.maxHR = maxHR
        let current = SessionVerdictBuilder.snapshot(of: session, maxHR: maxHR)
        let hist = SessionVerdictBuilder.history(sessionType: session.sessionType, before: session.date,
                                                 excluding: session.id, context: context, maxHR: maxHR)
        let dl = SessionVerdictBuilder.deload(context: context)
        d.verdict = SessionVerdictEngine.verdict(
            current: current, previous: hist.previous,
            context: .init(deloadDue: dl.due, weeksTrained: dl.weeks, recentTrimps: hist.trimps,
                           useLbs: profile.prefersLbs))

        d.prs = prs(for: session, context: context)

        // Week ordinal + streak.
        let pid = ActiveProfile.id
        var desc = FetchDescriptor<TrainingSession>(
            predicate: #Predicate { $0.profileId == pid && $0.isCompleted == true },
            sortBy: [SortDescriptor(\.date, order: .reverse)])
        desc.fetchLimit = 300
        let all = (try? context.fetch(desc)) ?? []
        let cal = Calendar.current
        func weekKey(_ date: Date) -> Int {
            let c = cal.dateComponents([.yearForWeekOfYear, .weekOfYear], from: date)
            return (c.yearForWeekOfYear ?? 0) * 100 + (c.weekOfYear ?? 0)
        }
        let key = weekKey(session.date)
        d.weekOrdinal = max(1, all.filter { weekKey($0.date) == key && $0.date <= session.date }.count)
        // QA Dec 31: the streak (and the week goal next to it) now use Home's one rule, GymWeek.streak:
        // Monday weeks, gym sessions only, planned = the person's training days. Right after a workout
        // it is counted "now" like Home; an old session re-opened from History is counted at its own date.
        let planned = max(1, TrainingDayStore.all(context: context).count)
        d.weekTarget = planned
        d.weekStreak = GymWeek.streak(all, planned: planned, now: includeNext ? Date() : session.date)

        // What's next (only right after finishing, never when re-reading old sessions).
        if includeNext {
            let set = Set(profile.trainingDays)
            for offset in 1...7 {
                guard let day = cal.date(byAdding: .day, value: offset, to: session.date) else { continue }
                if set.contains(cal.component(.weekday, from: day)) {
                    d.nextDayText = offset == 1 ? Tr.t("tomorrow") : Self.weekdayName(day)
                    break
                }
            }
            if profile.proteinTargetG > 0 {
                let perMeal = Int((profile.proteinTargetG / 4 / 5).rounded() * 5)
                d.mealTip = Tr.f("Next meal: aim for about %lld g of protein (a quarter of your %lld g daily target) to help your muscles rebuild.",
                                 max(perMeal, 10), Int(profile.proteinTargetG.rounded()))
            }
        }

        // Heart rate: only what was really recorded.
        if let s = session.hrSamples, s.contains(where: { $0 > 0 }) {
            d.hrSamples = s
            d.hrInterval = max(1, session.hrSampleIntervalSeconds)
            let covered = Double(s.count * d.hrInterval)
            d.hasReliableHRChart = s.filter { $0 > 0 }.count >= 12
                && covered >= Double(max(d.durationSec, 60)) * 0.6
        }
        d.avgHR = session.sessionAvgHR ?? d.watch?.avgHR
        d.peakHR = session.sessionPeakHR
        return d
    }

    static func weekdayName(_ date: Date) -> String {
        let f = DateFormatter()
        let lang = UserDefaults.standard.string(forKey: "paya_language") ?? "system"
        if lang != "system" { f.locale = Locale(identifier: lang) }
        f.dateFormat = "EEEE"
        return f.string(from: date)
    }

    @MainActor
    private static func prs(for session: TrainingSession, context: ModelContext) -> [PR] {
        func e1rm(_ s: SetLog) -> Double? {
            guard s.isCompleted, s.weightKg > 0, s.reps > 0, s.reps <= 12 else { return nil }
            return s.e1RMKg
        }
        var out: [PR] = []
        // QA Dec 31: compare only with the same person's earlier workouts (was every profile's).
        let owner = session.profileId ?? ActiveProfile.id
        for ex in session.exercises {
            let prior = priorBestE1RM(exerciseId: ex.exerciseId, owner: owner, before: session.date,
                                      excluding: session.id, context: context)
            // Current sets that fail the outlier guard never count as a record.
            let okSets = ex.sets.filter { set in
                guard set.isCompleted else { return false }
                return SetOutlierGuard.check(weightKg: set.weightKg, exerciseName: ex.exerciseName,
                                             previousBestKg: prior > 0 ? prior : nil) == nil
            }
            guard let best = okSets.compactMap(e1rm).max() else { continue }
            if prior > 0, best > prior + 0.01 {
                out.append(PR(name: ex.exerciseName, e1rmKg: best, previousKg: prior))
            }
        }
        return out.sorted { $0.e1rmKg - $0.previousKg > $1.e1rmKg - $1.previousKg }
    }

    /// QA Dec 31: the ONE record rule, shared by the finish sheet (TrainView) and this celebration.
    /// Best estimated 1RM (reps 1–12) of this person's earlier finished sessions for the exercise;
    /// a lone typo (>1.6x the next best session) is ignored. 0 = no earlier data (first time is never a record).
    @MainActor
    static func priorBestE1RM(exerciseId: String, owner: UUID?, before date: Date, excluding sessionId: UUID?,
                              context: ModelContext) -> Double {
        let exId = exerciseId
        let desc = FetchDescriptor<ExerciseLog>(predicate: #Predicate<ExerciseLog> { $0.exerciseId == exId })
        let logs = (try? context.fetch(desc)) ?? []
        var tops: [Double] = []
        for log in logs {
            guard let s = log.session, s.id != sessionId, s.date < date, s.isCompleted,
                  s.profileId == owner else { continue }
            let best = log.sets.compactMap { set -> Double? in
                guard set.isCompleted, set.weightKg > 0, set.reps > 0, set.reps <= 12 else { return nil }
                return set.e1RMKg
            }.max()
            if let t = best { tops.append(t) }
        }
        tops.sort(by: >)
        if tops.count >= 2, tops[0] > tops[1] * 1.6 { tops.removeFirst() }
        return tops.first ?? 0
    }

    // MARK: Formatting

    static func clock(_ seconds: Int) -> String {
        let s = max(0, seconds)
        return s >= 3600 ? String(format: "%d:%02d:%02d", s / 3600, (s % 3600) / 60, s % 60)
                         : String(format: "%d:%02d", s / 60, s % 60)
    }
}

// MARK: - "Celebration pending" persistence
//
// The celebration is a one-time full-screen cover. If the app is killed before it is
// dismissed, the session id stays here and the cover is shown once on the next foreground.

enum CelebrationPending {
    private static let key = "paya_celebration_pending"
    /// True while any celebration/summary cover is on screen (never present a second one).
    static var isShowing = false

    static func mark(_ id: UUID) {
        UserDefaults.standard.set("\(id.uuidString)|\(Date().timeIntervalSince1970)", forKey: key)
    }
    static func clear() { UserDefaults.standard.removeObject(forKey: key) }

    static func pendingID() -> UUID? {
        guard let raw = UserDefaults.standard.string(forKey: key) else { return nil }
        let parts = raw.split(separator: "|")
        guard parts.count == 2, let id = UUID(uuidString: String(parts[0])),
              let t = Double(parts[1]) else { clear(); return nil }
        // A stale marker (3+ days) is dropped rather than surprising the user.
        if Date().timeIntervalSince1970 - t > 3 * 86_400 { clear(); return nil }
        return id
    }
}

private struct CelebrationPendingPresenter: ViewModifier {
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.modelContext) private var modelContext
    @State private var session: TrainingSession?

    func body(content: Content) -> some View {
        content
            .onAppear { check() }
            .onChange(of: scenePhase) { _, phase in if phase == .active { check() } }
            .fullScreenCover(item: $session) { s in
                SessionCelebrationView(session: s, mode: .celebration) {
                    CelebrationPending.clear()
                    session = nil
                }
            }
    }

    private func check() {
        guard session == nil, !CelebrationPending.isShowing, let id = CelebrationPending.pendingID() else { return }
        // Give the launch UI a moment so we never present during a transition.
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
            guard session == nil, !CelebrationPending.isShowing else { return }
            let desc = FetchDescriptor<TrainingSession>(predicate: #Predicate { $0.id == id && $0.isCompleted == true })
            if let found = (try? modelContext.fetch(desc))?.first {
                session = found
            } else {
                CelebrationPending.clear()
            }
        }
    }
}

extension View {
    /// Re-shows an unseen post-workout celebration after a kill/relaunch. Attach once, high in the tree.
    func celebrationPendingPresenter() -> some View { modifier(CelebrationPendingPresenter()) }
}
