import Foundation

enum CorrelationAdvice {

    struct Advice {
        let headline: String
        let actionTip: String
        let category: Category
    }

    enum Category {
        case sleep, training, nutrition, recovery, environment, general
    }

    static func generate(for insight: CorrelationEngine.Insight) -> Advice {
        let a = insight.metricA.id
        let b = insight.metricB.id
        let positive = insight.r > 0
        let strong = abs(insight.r) >= 0.5

        if let specific = specificAdvice(a: a, b: b, positive: positive, strong: strong) {
            return specific
        }
        if let specific = specificAdvice(a: b, b: a, positive: positive, strong: strong) {
            return specific
        }
        return genericAdvice(insight: insight, positive: positive, strong: strong)
    }

    private static func specificAdvice(a: String, b: String, positive: Bool, strong: Bool) -> Advice? {
        switch (a, b) {
        case ("sleep", "energy"):
            return positive
                ? Advice(headline: Tr.t("Your sleep directly fuels next-day energy"), actionTip: Tr.t("Prioritize 7-9h sleep — your data shows it consistently boosts how you feel."), category: .sleep)
                : Advice(headline: Tr.t("Unusual: more sleep but less energy"), actionTip: Tr.t("Check sleep quality — long but fragmented sleep can leave you more tired."), category: .sleep)

        case ("deepSleep", "energy"):
            return positive
                ? Advice(headline: Tr.t("Deep sleep is your energy multiplier"), actionTip: Tr.t("Cool room (18-19°C), no caffeine after 2pm, consistent bedtime — these boost deep sleep the most."), category: .sleep)
                : nil

        case ("sleep", "soreness"):
            return !positive
                ? Advice(headline: Tr.t("Better sleep = less soreness next day"), actionTip: Tr.t("Your recovery visibly improves with more sleep. On heavy training days, aim for 8+ hours."), category: .recovery)
                : nil

        case ("hrv", "volume"):
            return positive
                ? Advice(headline: Tr.t("Higher HRV = better training capacity"), actionTip: Tr.t("Track your HRV before training — high-HRV days are when to push volume. Low-HRV days: lighter work."), category: .training)
                : nil

        case ("hrv", "energy"):
            return positive
                ? Advice(headline: Tr.t("HRV predicts your energy levels"), actionTip: Tr.t("Morning HRV is a reliable readiness signal. Schedule demanding work on high-HRV days."), category: .recovery)
                : nil

        case ("restingHR", "soreness"):
            return positive
                ? Advice(headline: Tr.t("Elevated resting HR signals incomplete recovery"), actionTip: Tr.t("When resting HR is up, your body is still recovering. Consider a lighter session or active rest."), category: .recovery)
                : nil

        case ("restingHR", "energy"):
            return !positive
                ? Advice(headline: Tr.t("Lower resting HR = more energy"), actionTip: Tr.t("Consistent cardio and good sleep drive resting HR down over time. Your data confirms the payoff."), category: .recovery)
                : nil

        case ("water", "energy"):
            return positive
                ? Advice(headline: Tr.t("Hydration boosts your energy"), actionTip: Tr.t("Your energy visibly drops on low-water days. Try front-loading water — 500ml within the first hour of waking."), category: .nutrition)
                : nil

        case ("water", "soreness"):
            return !positive
                ? Advice(headline: Tr.t("More water = less muscle soreness"), actionTip: Tr.t("Dehydration slows waste clearance from muscles. Keep water intake consistent, especially on training days."), category: .nutrition)
                : nil

        case ("steps", "sleep"):
            return positive
                ? Advice(headline: Tr.t("Active days lead to better sleep"), actionTip: Tr.t("Daily movement (even walking) improves sleep quality. Aim for most activity before evening."), category: .sleep)
                : !positive
                ? Advice(headline: Tr.t("Very active days may cost you sleep"), actionTip: Tr.t("Intense late-day activity can delay sleep onset. Try finishing hard exercise 3+ hours before bed."), category: .sleep)
                : nil

        case ("volume", "soreness"):
            return positive
                ? Advice(headline: Tr.t("Training volume drives next-day soreness"), actionTip: Tr.t("Normal — but if soreness stays above 3/5 for 3+ days, you may be accumulating too much fatigue. Consider a deload."), category: .training)
                : nil

        case ("daylight", "sleep"):
            return positive
                ? Advice(headline: Tr.t("Daylight exposure improves your sleep"), actionTip: Tr.t("Morning sunlight (10-30 min) sets your circadian rhythm. Your data shows a real effect."), category: .environment)
                : nil

        case ("daylight", "energy"):
            return positive
                ? Advice(headline: Tr.t("Sunlight exposure lifts your energy"), actionTip: Tr.t("Get outside in the morning — bright light suppresses melatonin and boosts alertness."), category: .environment)
                : nil

        case ("noise", "sleep"):
            return !positive
                ? Advice(headline: Tr.t("Noise is hurting your sleep"), actionTip: Tr.t("Consider earplugs or a white noise machine — your sleep quality drops measurably on noisy nights."), category: .environment)
                : nil

        case ("meals", "energy"):
            return positive
                ? Advice(headline: Tr.t("Regular meals keep your energy steady"), actionTip: Tr.t("Skipping meals correlates with energy dips in your data. Even a small meal beats nothing."), category: .nutrition)
                : nil

        case ("supplementAdherence", "energy"):
            return positive
                ? Advice(headline: Tr.t("Supplements correlate with better energy"), actionTip: Tr.t("Your supplement routine appears to make a measurable difference. Keep the consistency up."), category: .nutrition)
                : nil

        case ("timeOutdoor", "energy"):
            return positive
                ? Advice(headline: Tr.t("Time outdoors boosts your energy"), actionTip: Tr.t("Nature exposure and fresh air have a real effect on your data. Even 20 minutes helps."), category: .environment)
                : nil

        case ("jointPain", "volume"):
            return positive
                ? Advice(headline: Tr.t("Training volume aggravates joint pain"), actionTip: Tr.t("Consider reducing volume on exercises that load the affected joint, or swap to a joint-friendlier variation."), category: .training)
                : nil

        case ("pressure", "jointPain"):
            return positive
                ? Advice(headline: Tr.t("Barometric pressure affects your joints"), actionTip: Tr.t("Low-pressure days (storms) may worsen joint symptoms. Plan lighter sessions when weather shifts."), category: .environment)
                : nil

        default:
            return nil
        }
    }

    private static func genericAdvice(insight: CorrelationEngine.Insight, positive: Bool, strong: Bool) -> Advice {
        // Emin Dec 25: headline in plain words, starting with a capital; the tip is one concrete thing to try,
        // named after this pair, so two findings never print the same sentence.
        let aLabel = Tr.t(insight.metricA.label).lowercased()
        let bLabel = Tr.t(insight.metricB.label).lowercased()
        let headline = positive
            ? Tr.f("When your %@ is higher, %@ tends to be higher too", aLabel, bLabel)
            : Tr.f("Higher %@ tends to come with lower %@", aLabel, bLabel)
        let tip = PairRules.isLever(insight.metricA.id)
            ? NCopy.t("Try one week with a little more \(aLabel) and see whether your \(bLabel) changes.",
                      "Bir həftə \(aLabel) bir az artır və \(bLabel) dəyişirmi, bax.")
            : NCopy.t("On days with high \(aLabel), plan around your \(bLabel).",
                      "\(aLabel.firstUpperAZ) yüksək olan günlərdə \(bLabel) üçün plan qur.")
        return Advice(headline: headline.firstUpperAZ, actionTip: tip, category: .general)
    }
}

extension String {
    /// "yuxu yüksək…" → "Yuxu yüksək…" (only the first letter; Azerbaijani-safe).
    var firstUpperAZ: String {
        guard let f = first else { return self }
        return String(f).uppercased(with: Locale(identifier: "az")) + dropFirst()
    }
}
