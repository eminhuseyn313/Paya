import SwiftUI
import SwiftData

// MARK: - AI health brief
//
// Combines training, sleep, protein, body weight, energy/soreness and blood pressure
// into aggregate averages (last 14 days vs the 14 before) and asks the AI coach for
// 3 connected insights. Only averages leave the device: no names, dates or raw logs.
// Associations only, never medical advice.
enum AIHealthBrief {

    private static let cacheKey = "paya_health_brief_cache"
    private static let cacheDayKey = "paya_health_brief_day"

    @MainActor
    static func summary(context: ModelContext, goal: TrainingGoal) -> [String: Any] {
        let cal = Calendar.current
        let now = Date()
        let d14 = cal.date(byAdding: .day, value: -14, to: now) ?? now
        let d28 = cal.date(byAdding: .day, value: -28, to: now) ?? now
        let pid = ActiveProfile.id

        func avg(_ xs: [Double]) -> Double? { xs.isEmpty ? nil : (xs.reduce(0, +) / Double(xs.count) * 10).rounded() / 10 }
        var out: [String: Any] = ["task": "health", "goal": goal.rawValue]

        // Training
        let sessions = (try? context.fetch(FetchDescriptor<TrainingSession>(
            predicate: #Predicate<TrainingSession> { $0.profileId == pid && $0.isCompleted == true }))) ?? []
        out["gymDaysLast14"] = Set(sessions.filter { GymWeek.isGym($0) && $0.date >= d14 }.map { cal.startOfDay(for: $0.date) }).count
        out["gymDaysPrev14"] = Set(sessions.filter { GymWeek.isGym($0) && $0.date >= d28 && $0.date < d14 }.map { cal.startOfDay(for: $0.date) }).count

        // Heart-rate recovery: bpm drop in the first minute after a session (higher = better), plus session average HR
        let hrr = sessions.filter { $0.date >= d14 }.compactMap { $0.hrRecovery60 }.map(Double.init)
        let hrrPrev = sessions.filter { $0.date >= d28 && $0.date < d14 }.compactMap { $0.hrRecovery60 }.map(Double.init)
        if let v = avg(hrr) { out["avgHeartRateRecovery1minBpmLast14"] = v }
        if let v = avg(hrrPrev) { out["avgHeartRateRecovery1minBpmPrev14"] = v }
        if let v = avg(sessions.filter { $0.date >= d14 }.compactMap { $0.sessionAvgHR }.map(Double.init)) { out["avgSessionHeartRateLast14"] = v }

        // Sleep, energy (HealthLog)
        let health = (try? context.fetch(FetchDescriptor<HealthLog>(
            predicate: #Predicate<HealthLog> { $0.profileId == pid && $0.date >= d28 }))) ?? []
        if let v = avg(health.filter { $0.date >= d14 && $0.sleepHours > 0 }.map(\.sleepHours)) { out["avgSleepHoursLast14"] = v }
        if let v = avg(health.filter { $0.date < d14 && $0.sleepHours > 0 }.map(\.sleepHours)) { out["avgSleepHoursPrev14"] = v }

        // Soreness / energy check-ins
        let checks = (try? context.fetch(FetchDescriptor<DailyCheckIn>(
            predicate: #Predicate<DailyCheckIn> { $0.profileId == pid && $0.date >= d14 }))) ?? []
        if let v = avg(checks.map { Double($0.soreness) }) { out["avgSoreness1to5"] = v }
        if let v = avg(checks.map { Double($0.energy) }) { out["avgEnergy1to3"] = v }

        // Protein
        let nutrition = (try? context.fetch(FetchDescriptor<NutritionLog>(
            predicate: #Predicate<NutritionLog> { $0.profileId == pid && $0.date >= d14 && $0.totalProtein > 0 }))) ?? []
        if let v = avg(nutrition.map(\.totalProtein)) { out["avgProteinG"] = v }
        if let v = avg(nutrition.map(\.proteinTarget)) { out["proteinTargetG"] = v }
        out["foodLoggedDaysLast14"] = nutrition.count

        // Body weight trend
        let weights = ((try? context.fetch(FetchDescriptor<BodyWeightLog>(
            predicate: #Predicate<BodyWeightLog> { $0.profileId == pid && $0.date >= d28 },
            sortBy: [SortDescriptor(\.date)]))) ?? [])
        if let first = weights.first, let last = weights.last, weights.count >= 2 {
            out["weightChangeKgLast4Weeks"] = ((last.weightKg - first.weightKg) * 10).rounded() / 10
        }

        // Blood pressure
        let bp = (try? context.fetch(FetchDescriptor<BloodPressureLog>(
            predicate: #Predicate<BloodPressureLog> { $0.profileId == pid && $0.date >= d28 }))) ?? []
        if let s = avg(bp.map { Double($0.systolic) }), let d = avg(bp.map { Double($0.diastolic) }) {
            out["avgBloodPressure"] = "\(Int(s))/\(Int(d))"
        }
        return out
    }

    static func cached() -> String? {
        let d = UserDefaults.standard
        guard d.string(forKey: cacheDayKey) == Self.dayStamp() else { return nil }
        return d.string(forKey: cacheKey)
    }
    static func store(_ text: String) {
        UserDefaults.standard.set(text, forKey: cacheKey)
        UserDefaults.standard.set(dayStamp(), forKey: cacheDayKey)
    }
    private static func dayStamp() -> String {
        let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd"; return f.string(from: .now)
    }
}

struct AIHealthBriefCard: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(AppState.self) private var appState

    @State private var confirming = false
    @State private var loading = false
    @State private var text: String? = AIHealthBrief.cached()
    @State private var failed = false
    @State private var quotaNote: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Image(systemName: "sparkles").foregroundColor(Pulse.ai)
                Text("Your week, connected").font(.pulse(size: 15, weight: .bold))
            }
            if let text, !text.isEmpty {
                ClippedAIText(text: text, size: 15)
                Button { confirming = true } label: {
                    Label("Refresh", systemImage: "arrow.clockwise").font(.pulse(.caption))
                }
                .disabled(loading)
            } else if loading {
                HStack(spacing: 8) { ProgressView().scaleEffect(0.8); Text("Connecting your training, sleep, food and body data…").font(.pulse(.caption)).foregroundColor(Pulse.textSecondary) }
            } else {
                Text("AI connects training, sleep, protein, weight, heart and blood pressure into 3 insights.")
                    .font(.pulse(.caption)).foregroundColor(Pulse.textSecondary)
                if let quotaNote { Text(verbatim: quotaNote).font(.pulse(.caption)).foregroundColor(Pulse.textSecondary).fixedSize(horizontal: false, vertical: true) }
                if failed { Text("AI coach is not available right now.").font(.pulse(.caption)).foregroundColor(Pulse.textTertiary) }
                Button { confirming = true } label: {
                    Label("Get my insights", systemImage: "sparkles")
                        .font(.pulse(size: 13, weight: .bold)).foregroundColor(Pulse.aiText).frame(minHeight: 44)
                }
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Pulse.ai.opacity(0.08))
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .aiQuotaPaywall()
        .aiConsentDialog(
            isPresented: $confirming,
            sendTitle: Tr.t("Send a summary to the AI coach?"),
            sendLabel: Tr.t("Send summary"),
            detail: Tr.t("Only averages are sent: gym days, heart-rate recovery, sleep, protein, weight change, energy, blood pressure. No names, dates or raw logs."),
            onDevice: true   // Dec 25 (QA): runs on Apple Intelligence on the phone; nothing is sent
        ) { Task { await run() } }
    }

    private func run() async {
        loading = true; failed = false; quotaNote = nil
        defer { loading = false }
        let s = AIHealthBrief.summary(context: modelContext, goal: appState.profile.goal)
        do {
            let t = try await AIQuota.shared.askCoach(summary: s)
            text = t
            if !t.isEmpty { AIHealthBrief.store(t) }
        } catch is AIQuota.QuotaError {
            quotaNote = AIQuota.shared.calmMessage
        } catch let e as OnDeviceCoach.Failure {
            quotaNote = e.errorDescription   // Dec 25 (QA): the real reason (no Apple Intelligence / language), not "not available"
        } catch { failed = true }
    }
}
