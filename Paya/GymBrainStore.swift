import Foundation
import SwiftData
import Observation

// MARK: - Gym Brain store
//
// Runs the four "Gym brain" engines once and shares the snapshot between the
// Progress tab card and Home's "Why today" card. Results are cached for 30 minutes
// (the inputs change at most a few times a day) so opening Home then Progress does
// not do the work twice. Pure display layer: nothing here writes user data and the
// readiness score is never altered.

@MainActor
@Observable
final class GymBrainStore {

    static let shared = GymBrainStore()

    struct Snapshot {
        let pi: PerformanceIndexEngine.Result
        let recovery: RecoveryPerformanceEngine.Result
        let plateau: [PlateauDiagnosisEngine.Diagnosis]
        let plateauFlagCount: Int
        let pain: PainAttributionEngine.Result
        let computedAt: Date
    }

    enum Tone { case info, positive, caution }

    struct Headline {
        let icon: String
        let tone: Tone
        let text: String
        let detail: String      // "n = 24 sessions · Moderate signal"
    }

    private(set) var snapshot: Snapshot?
    private(set) var isLoading = false
    private let ttl: TimeInterval = 30 * 60

    func refresh(context: ModelContext, profile: UserProfile, force: Bool = false) async {
        if !force, let s = snapshot, Date().timeIntervalSince(s.computedAt) < ttl { return }
        guard !isLoading else { return }
        isLoading = true
        defer { isLoading = false }

        let pid = ActiveProfile.id
        let descriptor = FetchDescriptor<TrainingSession>(
            predicate: #Predicate<TrainingSession> { $0.profileId == pid && $0.isCompleted == true },
            sortBy: [SortDescriptor(\.date)])
        let sessions = (try? context.fetch(descriptor)) ?? []

        let pi = PerformanceIndexEngine.compute(sessions: sessions)
        let days = await RecoveryPerformanceEngine.gatherDays(context: context)
        let recovery = RecoveryPerformanceEngine.analyze(pi: pi, days: days)
        let flags = PlateauEngine.detect(sessions: sessions)
        let plateau = PlateauDiagnosisEngine.diagnose(flags: flags, sessions: sessions, profile: profile, context: context)
        let pain = PainAttributionEngine.analyze(sessions: sessions, context: context)

        snapshot = Snapshot(pi: pi, recovery: recovery, plateau: plateau,
                            plateauFlagCount: flags.count, pain: pain, computedAt: Date())
    }

    // MARK: Best insight

    /// Order: pain pattern (safety first) > confirmed recovery link > plateau cause >
    /// PI progress. Returns nil only when there is nothing yet.
    var headline: Headline? {
        guard let s = snapshot else { return nil }

        if let f = s.pain.findings.first {
            return Headline(icon: "cross.case.fill", tone: .caution, text: f.message,
                            detail: Tr.f("%lld sessions · %@", f.exposures, f.confidence))
        }
        if let f = s.recovery.surfaced.first {
            return Headline(icon: "waveform.path.ecg", tone: .info, text: f.message,
                            detail: Tr.f("%lld sessions · %@", f.n, f.confidence))
        }
        if let d = s.plateau.first, let c = d.causes.first {
            return Headline(icon: "arrow.trianglehead.2.clockwise", tone: .caution,
                            text: Tr.f("%@ has stalled - most likely cause: %@. %@", d.exerciseName, c.title.lowercased(), c.evidence),
                            detail: Tr.f("%lld %@ · %@", c.n, Tr.t(c.nUnit), d.confidence))
        }
        if s.pi.state == .ready, let last = s.pi.sessions.last {
            let pct = Int(last.percent.rounded())
            let text = pct >= 0
                ? Tr.f("Your last session was about %lld%% above your recent norm.", pct)
                : Tr.f("Your last session was about %lld%% below your recent norm.", abs(pct))
            return Headline(icon: "gauge.with.dots.needle.67percent", tone: pct >= 0 ? .positive : .info,
                            text: text, detail: Tr.f("%lld sessions", s.pi.n))
        }
        return nil
    }

    /// One line for Home: only when today's recovery state matches a confirmed pattern.
    var todayNote: String? {
        snapshot?.recovery.todayNote
    }
}
