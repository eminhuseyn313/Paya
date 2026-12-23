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
///
/// Reads the result CheckupDigest already made in the background, so it shows at once
/// (no spinner). Only when there is no current result does it make one here, with a hard
/// time limit that never waits on a stuck model call. The text is written by Apple's
/// on-device model with the coach prompt (CheckupPrompt), or by Paya's own rules in the
/// app language when the model is off or does not write that language.
struct ProgramAIReviewCard: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(AppState.self) private var appState
    let sessions: [TrainingSession]
    var autoStart = false

    @State private var digest = CheckupDigest.shared
    @State private var confirming = false
    @State private var loading = false
    @State private var text: String?
    @State private var fromModel = false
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
        ) { Task { await run(force: true) } }
        .task {
            // The ready result first: instant, no spinner.
            if showCached() { return }
            // A background run may already be on its way: wait for it instead of starting a second one.
            if digest.generating {
                loading = true
                while digest.generating { try? await Task.sleep(for: .milliseconds(300)) }
                loading = false
                if showCached() { return }
            }
            if autoStart, !started {
                started = true
                await run(force: false)
            }
        }
    }

    /// True when a current cached result was put on screen.
    private func showCached() -> Bool {
        guard let e = digest.current(context: modelContext) else { return false }
        text = e.text
        fromModel = e.fromModel
        failed = false
        return true
    }

    @ViewBuilder private var content: some View {
        if let text, !text.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                if fromModel {
                    Label(Tr.t("AI review"), systemImage: "sparkles").font(.system(size: 17, weight: .semibold)).foregroundColor(Pulse.aiText)
                } else {
                    Label(DeepL10n.t("Coach notes", az: "Məşqçi qeydləri", tr: "Koç notları", ru: "Заметки тренера"), systemImage: "sparkles")
                        .font(.system(size: 17, weight: .semibold)).foregroundColor(Pulse.aiText)
                }
                Text(verbatim: text).font(.system(size: 15)).fixedSize(horizontal: false, vertical: true)
            }
        } else if loading {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 10) { ProgressView(); Text("Analyzing your last 4 weeks…").font(.system(size: 15)).foregroundColor(Pulse.textSecondary) }
                if slow {
                    Text(verbatim: DeepL10n.t("Still working. It stops by itself within a minute.",
                                              az: "Hələ işləyir. Bir dəqiqə ərzində özü dayanacaq.",
                                              tr: "Hâlâ çalışıyor. Bir dakika içinde kendiliğinden durur.",
                                              ru: "Ещё работает. Остановится само в течение минуты."))
                        .font(.system(size: 13)).foregroundColor(Pulse.textSecondary)
                }
            }
        } else if let quotaNote {
            Text(verbatim: quotaNote).font(.system(size: 15)).foregroundColor(Pulse.textSecondary).fixedSize(horizontal: false, vertical: true)
        } else if failed {
            HStack(spacing: 10) {
                Image(systemName: "sparkles").foregroundColor(Pulse.textTertiary)
                Text(Tr.t("AI review unavailable right now")).font(.system(size: 15)).foregroundColor(Pulse.textSecondary)
                Spacer()
                Button(Tr.t("Retry")) { Task { await run(force: true) } }.font(.system(size: 15, weight: .semibold)).foregroundColor(Pulse.aiText).frame(minHeight: 44)
            }
        } else {
            VStack(alignment: .leading, spacing: 10) {
                Button { Task { await run(force: true) } } label: {
                    Label(Tr.t("Analyze with AI"), systemImage: "sparkles")
                        .font(.system(size: 17, weight: .semibold)).foregroundColor(Pulse.onFill)
                        .frame(maxWidth: .infinity, minHeight: 48).background(Pulse.ai, in: Capsule())
                }
                Text(Tr.t("Optional. Adds ideas for your last 4 weeks.")).font(.system(size: 13)).foregroundColor(Pulse.textSecondary)
            }
        }
    }

    private func run(force: Bool) async {
        guard !loading else { return }
        loading = true; failed = false; quotaNote = nil
        defer { loading = false }
        slow = false
        let slowTimer = Task { try? await Task.sleep(for: .seconds(10)); if !Task.isCancelled { slow = true } }
        defer { slowTimer.cancel(); slow = false }
        // The background job does the work (model with its own 45 s limit, then Paya's rules).
        // If a background run is already going, wait for it rather than starting another.
        while digest.generating { try? await Task.sleep(for: .milliseconds(300)) }
        await digest.refreshIfNeeded(context: modelContext, appState: appState, force: force)
        if showCached() {
            ProgramAIReview.markDone()
        } else {
            failed = true
        }
    }
}

/// The popup that used to be offered every 4 weeks on launch. No longer shown by itself
/// (owner, 23 Dec: do not push people in); the Home check-up pill replaced the trigger.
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
