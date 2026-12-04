import Foundation
import SwiftData
import Observation

// MARK: - Sleep & Lifestyle insights store
//
// Gathers the dataset once, runs the nine engines + three scores, and caches for 30 minutes
// so opening Home does not redo the work. Display layer only: nothing here writes user data
// (apart from experiments the user starts), and ReadinessEngine / AdaptiveCalorieEngine are
// never altered.

struct LifestyleSnapshot {
    let insights: [LifestyleInsight]
    let fuel: LifestyleScore
    let sleepDebt: LifestyleScore
    let habit: LifestyleScore
    let alcoholNote: String?          // "expected recovery" line when alcohol was tagged yesterday/today
    let cravingsNote: String?         // when last night was short and the cravings link is confirmed
    let weighIn: LifestyleInsightsEngine.WeighInFlag
    let spanDays: Int
    let computedAt: Date

    func insight(_ k: LifestyleKind) -> LifestyleInsight? { insights.first { $0.kind == k } }
    var surfaced: [LifestyleInsight] { insights.filter(\.isSurfaced).sorted { $0.magnitude > $1.magnitude } }
}

@MainActor
@Observable
final class LifestyleInsightsStore {

    static let shared = LifestyleInsightsStore()

    private(set) var snapshot: LifestyleSnapshot?
    private(set) var isLoading = false
    private let ttl: TimeInterval = 30 * 60

    func refresh(context: ModelContext, profile: UserProfile, force: Bool = false) async {
        if !force, let s = snapshot, Date().timeIntervalSince(s.computedAt) < ttl { return }
        guard !isLoading else { return }
        isLoading = true
        defer { isLoading = false }
        let ds = await LifestyleDataGatherer.gather(context: context, profile: profile)
        snapshot = Self.build(ds)
    }

    static func build(_ ds: LifestyleDataset) -> LifestyleSnapshot {
        let insights = LifestyleInsightsEngine.analyze(ds)
        let sd = insights.first { $0.kind == .sleepDebt } ?? LifestyleInsight(kind: .sleepDebt, state: .noEffect, caveat: "")
        return LifestyleSnapshot(
            insights: insights,
            fuel: LifestyleScores.fuelReadiness(ds),
            sleepDebt: LifestyleScores.sleepDebtImpact(ds, insight: sd),
            habit: LifestyleScores.habitMomentum(ds),
            alcoholNote: alcoholExpectation(ds, insights.first { $0.kind == .alcohol }),
            cravingsNote: cravingsToday(ds, insights.first { $0.kind == .cravings }),
            weighIn: LifestyleInsightsEngine.weighInFlag(ds, insights: insights),
            spanDays: ds.historySpanDays,
            computedAt: .now)
    }

    // MARK: Notes

    /// "Expected recovery" line. Display only - the readiness score is NOT changed.
    static func alcoholExpectation(_ ds: LifestyleDataset, _ insight: LifestyleInsight?) -> String? {
        guard let insight, insight.isSurfaced else { return nil }
        let yesterday = ds.shifted(ds.today, by: -1)
        let drankToday = ds.day(ds.today)?.alcohol == true
        let drankYesterday = ds.day(yesterday)?.alcohol == true
        guard drankToday || drankYesterday else { return nil }
        let drinkDay = drankToday ? ds.today : yesterday
        let ids = Set(insight.surfacedOutcomes.map(\.id))
        let recoverBy = ds.shifted(drinkDay, by: ids.contains("hrv2") || ids.contains("rhr2") ? 3 : 2)
        let f = DateFormatter(); f.setLocalizedDateFormatFromTemplate("EEEE")
        let when = f.string(from: recoverBy)
        if ids.contains("hrv1"), let diff = insight.extras["hrv1"] {
            let ms = Int(abs(diff).rounded())
            return drankToday
                ? Tr.f("Alcohol today: expect your HRV about %lld ms lower than usual tomorrow. Expected recovery by %@.", ms, when)
                : Tr.f("Alcohol yesterday: expect your HRV about %lld ms lower than usual today. Expected recovery by %@.", ms, when)
        }
        return drankToday
            ? Tr.f("Alcohol today: expect slower recovery tomorrow. Expected recovery by %@.", when)
            : Tr.f("Alcohol yesterday: expect slower recovery today. Expected recovery by %@.", when)
    }

    static func cravingsToday(_ ds: LifestyleDataset, _ insight: LifestyleInsight?) -> String? {
        guard let insight, insight.isSurfaced,
              let thr = insight.extras["threshold"],
              let slept = ds.day(ds.today)?.sleepH, slept < thr else { return nil }
        return Tr.f("Short night (%@ h). Make your first snack today protein - about 25 g - before anything else.", String(format: "%.1f", slept))
    }

    // MARK: Card headline

    struct Headline { let icon: String; let text: String; let detail: String; let caution: Bool }

    var headline: Headline? {
        guard let s = snapshot else { return nil }
        if let a = s.alcoholNote { return Headline(icon: "wineglass.fill", text: a, detail: Tr.t("From your own alcohol tags"), caution: true) }
        if let c = s.cravingsNote { return Headline(icon: "fork.knife", text: c, detail: Tr.t("From your own short-night pattern"), caution: true) }
        if case .interpretWithCare(let m) = s.weighIn {
            return Headline(icon: "scalemass.fill", text: m, detail: Tr.t("Scale noise, not fat gain"), caution: false)
        }
        if s.sleepDebt.modifier < 0 {
            return Headline(icon: "bed.double.fill", text: LifestyleInsightsEngine.loadAdvice(extras: s.insight(.sleepDebt)?.extras ?? [:]),
                            detail: Tr.f("Expected about %lld%% of your normal performance", s.sleepDebt.value ?? 100), caution: true)
        }
        if let top = s.surfaced.first, let h = top.headline {
            return Headline(icon: top.kind.icon, text: h,
                            detail: Tr.f("n = %lld · %@", top.n, top.confidence ?? Tr.t("Early signal")), caution: false)
        }
        return nil
    }
}
