import SwiftUI
import SwiftData

// MARK: - AI program review (4-week check)
//
// Sends ONLY aggregates (goal, days/week, exercises per day, average session length,
// weekly sets per muscle, stalled lifts) to the coach edge function. No names, dates or raw logs.
// The prompt makes time a hard limit: the answer must fit a normal session, so it prefers
// swap / trim over adding exercises.
enum ProgramAIReview {

    /// Practical ceiling for one session (about 60-75 min incl. warm-ups and rests).
    static let maxExercisesPerDay = 7

    private static let lastKey = "paya_last_program_review"
    private static let snoozeKey = "paya_program_review_snooze"

    @MainActor
    static func summary(context: ModelContext, goal: TrainingGoal, sessions: [TrainingSession]) -> [String: Any] {
        let input = SessionAdvisor.buildInput(sessions: sessions, goal: goal, weeklyCardioMinutes: nil)
        var out = SessionAdvisor.aiSummary(for: input)

        let days = TrainingDayStore.allSnapshots(context: context)
        out["task"] = "program"
        out["daysPerWeek"] = days.count
        out["exercisesPerDay"] = days.map { CustomSessionStore.fetch(code: $0.code, context: context)?.exercises.count ?? 0 }
        out["maxExercisesPerDay"] = maxExercisesPerDay

        let cutoff = Calendar.current.date(byAdding: .day, value: -28, to: .now) ?? .now
        let recent = sessions.filter { $0.isCompleted && $0.date >= cutoff }
        out["sessionsLast4Weeks"] = recent.count
        let mins = recent.map(\.durationMinutes).filter { $0 > 0 }
        if !mins.isEmpty { out["avgSessionMinutes"] = mins.reduce(0, +) / mins.count }
        return out
    }

    /// True when the user has trained enough in the last 4 weeks and the last review is 4+ weeks old.
    static func shouldPrompt(sessions: [TrainingSession]) -> Bool {
        let d = UserDefaults.standard
        if let snooze = d.object(forKey: snoozeKey) as? Date, snooze > .now { return false }
        if let last = d.object(forKey: lastKey) as? Date,
           Calendar.current.dateComponents([.day], from: last, to: .now).day ?? 0 < 28 { return false }
        let cutoff = Calendar.current.date(byAdding: .day, value: -28, to: .now) ?? .now
        return sessions.filter { $0.isCompleted && $0.date >= cutoff }.count >= 6
    }

    static func markDone() { UserDefaults.standard.set(Date(), forKey: lastKey) }
    static func snooze(days: Int = 3) {
        UserDefaults.standard.set(Calendar.current.date(byAdding: .day, value: days, to: .now), forKey: snoozeKey)
    }
}

/// AI result card shown at the top of the Program Check-Up.
struct ProgramAIReviewCard: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(AppState.self) private var appState
    let sessions: [TrainingSession]
    var autoStart = false

    @State private var confirming = false
    @State private var loading = false
    @State private var text: String?
    @State private var failed = false
    @State private var started = false
    @State private var quotaNote: String?
    @State private var slow = false

    var body: some View {
        content
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(failed ? Color.clear : Pulse.ai.opacity(0.10), in: RoundedRectangle(cornerRadius: 16))
        .overlay(alignment: .top) { if failed { Divider().opacity(0.5) } }
        .aiQuotaPaywall()
        .aiConsentDialog(
            isPresented: $confirming,
            sendTitle: Tr.t("Send a summary to the AI coach?"),
            sendLabel: Tr.t("Send summary"),
            detail: Tr.t("Only totals are sent: goal, exercises per day, sets per muscle, stalled lifts. No names, dates or raw logs.")
        ) { Task { await run() } }
        .task {
            // Auto-start only after consent. Without it, show the consent dialog instead of sending.
            if autoStart, !started {
                started = true
                if appState.hasConsentedToExternalAI { await run() } else { confirming = true }
            }
        }
    }

    @ViewBuilder private var content: some View {
        if let text, !text.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Label(Tr.t("AI review"), systemImage: "sparkles").font(.system(size: 17, weight: .semibold)).foregroundColor(Pulse.aiText)
                Text(verbatim: text).font(.system(size: 15)).fixedSize(horizontal: false, vertical: true)
            }
        } else if loading {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 10) { ProgressView(); Text("Analyzing your last 4 weeks…").font(.system(size: 15)).foregroundColor(Pulse.textSecondary) }
                if slow { Text("Taking longer than usual. Your internet may be slow. It stops by itself after 30 seconds.").font(.system(size: 13)).foregroundColor(Pulse.textSecondary) }
            }
        } else if let quotaNote {
            Text(verbatim: quotaNote).font(.system(size: 15)).foregroundColor(Pulse.textSecondary).fixedSize(horizontal: false, vertical: true)
        } else if failed {
            HStack(spacing: 10) {
                Image(systemName: "sparkles").foregroundColor(Pulse.textTertiary)
                Text(Tr.t("AI review unavailable right now")).font(.system(size: 15)).foregroundColor(Pulse.textSecondary)
                Spacer()
                Button(Tr.t("Retry")) { confirming = true }.font(.system(size: 15, weight: .semibold)).foregroundColor(Pulse.aiText).frame(minHeight: 44)
            }
        } else {
            VStack(alignment: .leading, spacing: 10) {
                Button { confirming = true } label: {
                    Label(Tr.t("Analyze with AI"), systemImage: "sparkles")
                        .font(.system(size: 17, weight: .semibold)).foregroundColor(Pulse.onFill)
                        .frame(maxWidth: .infinity, minHeight: 48).background(Pulse.ai, in: Capsule())
                }
                Text(Tr.t("Optional. Adds ideas for your last 4 weeks.")).font(.system(size: 13)).foregroundColor(Pulse.textSecondary)
            }
        }
    }

    private func run() async {
        loading = true; failed = false; quotaNote = nil
        defer { loading = false }
        let s = ProgramAIReview.summary(context: modelContext, goal: appState.profile.goal, sessions: sessions)
        slow = false
        let slowTimer = Task { try? await Task.sleep(for: .seconds(10)); if !Task.isCancelled { slow = true } }
        defer { slowTimer.cancel(); slow = false }
        do {
            // Hard 30 s limit, whatever the network does: the spinner can never run forever.
            text = try await withThrowingTaskGroup(of: String.self) { group in
                group.addTask { try await AIQuota.shared.askCoach(summary: s) }
                group.addTask { try await Task.sleep(for: .seconds(30)); throw URLError(.timedOut) }
                let first = try await group.next() ?? ""
                group.cancelAll()
                return first
            }
            ProgramAIReview.markDone()
        } catch is AIQuota.QuotaError {
            quotaNote = AIQuota.shared.calmMessage
        } catch {
            failed = true
        }
    }
}

/// The popup offered every 4 weeks.
struct FourWeekReviewPrompt: View {
    var onAnalyze: () -> Void
    var onLater: () -> Void

    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "sparkles").font(.pulse(size: 38)).foregroundColor(Pulse.ai)
            Text("Your 4-week check is ready").font(.title3.weight(.bold)).multilineTextAlignment(.center)
            Text("AI will look at your last 4 weeks and tell you what to change, without making your sessions longer.")
                .font(.pulse(.bodySm)).foregroundColor(Pulse.textSecondary).multilineTextAlignment(.center)
            Text("Only totals are sent: goal, exercises per day, sets per muscle, stalled lifts. No names, dates or raw logs.")
                .font(.pulse(.caption)).foregroundColor(Pulse.textTertiary).multilineTextAlignment(.center)
            Button(action: onAnalyze) {
                Text("Analyze with AI").font(.pulse(.headline)).frame(maxWidth: .infinity).padding(.vertical, 14)
                    .background(Pulse.ai).foregroundColor(Pulse.onFill).clipShape(Capsule())
            }
            Button("Later", action: onLater).foregroundColor(Pulse.textSecondary)
        }
        .padding(24)
        .presentationDetents([.medium])
    }
}
