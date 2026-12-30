import SwiftUI
import SwiftData

// MARK: - Lifestyle Plan
//
// Redesigned: deterministic, structured lifestyle/nutrition/supplement
// guidance that works without any API key. Shows real protein sources
// for the user's diet, evidence-based supplements for their goal, and
// actionable recovery guidance based on their sleep/stress profile.
//
// The AI-generated plan is shown as optional "Coach Notes" on top.
//
// Design benchmark: Cal AI / Whoop recovery — structured sections with
// actionable items, not text dumps.

struct LifestylePlanCard: View {
    var profile: PersonProfile
    var onOpen: () -> Void

    var body: some View {
        Button(action: onOpen) {
            HStack(spacing: 12) {
                ZStack {
                    Circle()
                        .fill(Pulse.ai.opacity(0.15))
                        .frame(width: 40, height: 40)
                    Image(systemName: "sparkles")
                        .foregroundColor(Pulse.ai)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text("Lifestyle Plan")
                        .font(.pulse(size: 15, weight: .semibold))
                        .foregroundColor(Pulse.textPrimary)
                    Text("Nutrition strategy, supplements & recovery for your goals")
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.textTertiary)
                        .lineLimit(2)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.pulse(.caption))
                    .foregroundColor(Pulse.textTertiary)
            }
            .payaCard(padding: 14)

.frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
}
        .buttonStyle(PulsePress())
    }
}

struct LifestylePlanView: View {

    @Environment(\.dismiss) private var dismiss
    @Environment(AppState.self) private var appState
    @Environment(\.modelContext) private var modelContext

    var profile: PersonProfile

    @State private var showCoachNotes = false
    @State private var isGenerating = false
    @State private var errorText: String? = nil

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    // S7 (FIXES-23DEC §6): rebuilt to the Qida › Daha çox → Həyat tərzi planı mock:
                    // one hero (protein + training/rest kcal), then three grouped lists. Recovery and coach notes stay below.
                    mockHero
                    lpGroup(NCopy.t("Tips", "Tövsiyələr")) {
                        ForEach(Array(timingTips.enumerated()), id: \.offset) { i, t in
                            if i > 0 { Divider().overlay(Pulse.ink.opacity(0.06)) }
                            Text(verbatim: t).font(.pulse(size: 15)).foregroundColor(Pulse.textPrimary)
                                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                        }
                    }
                    lpGroup(NCopy.t("Best picks for your diet", "Pəhrizin üçün ən yaxşı seçimlər")) {
                        let foods = Array(FoodDatabase.highProteinFoods(for: profile.dietPreference).prefix(5))
                        ForEach(Array(foods.enumerated()), id: \.offset) { i, f in
                            if i > 0 { Divider().overlay(Pulse.ink.opacity(0.06)) }
                            HStack {
                                Text(verbatim: Tr.t(f.name)).font(.pulse(size: 15)).foregroundColor(Pulse.textPrimary)
                                Spacer()
                                Text(verbatim: NCopy.f("%lld g · %lld kcal", "%lld q · %lld kkal", Int(f.proteinG), f.calories))
                                    .font(.pulse(size: 13)).foregroundColor(Pulse.textSecondary).monospacedDigit()
                            }
                            .frame(minHeight: 44)
                        }
                    }
                    lpGroup(NCopy.t("Supplements", "Qida əlavələri")) {
                        ForEach(Array(recommendedSupplements.enumerated()), id: \.offset) { i, sp in
                            if i > 0 { Divider().overlay(Pulse.ink.opacity(0.06)) }
                            VStack(alignment: .leading, spacing: 2) {
                                Text(verbatim: Tr.t(sp.name)).font(.pulse(size: 15)).foregroundColor(Pulse.textPrimary)
                                Text(verbatim: Tr.t(sp.dosage)).font(.pulse(size: 13)).foregroundColor(Pulse.textSecondary)
                            }
                            .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
                        }
                    }

                    // Recovery & lifestyle
                    recoverySection

                    // AI Coach Notes — hidden while external AI is off (v1)
                    if FeatureFlags.externalAI { coachNotesSection }

                    // Disclaimer
                    Text("Based on ACSM/NSCA position stands & ISSN nutrition guidance. Not medical advice.")
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.textTertiary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 30)

                    Spacer().frame(height: 30)
                }
                .padding(.top, 8)
            }
            .background(Pulse.canvasFallback.ignoresSafeArea())
            .navigationTitle("Lifestyle Plan")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(Tr.t("Close")) { dismiss() }
                }
            }
        }
    }

    // MARK: - S7 mock pieces

    private var mockHero: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(verbatim: NCopy.t("Nutrition strategy", "Qidalanma strategiyası")).font(.pulse(size: 13, weight: .bold)).foregroundColor(Pulse.nutrition)
            Text(verbatim: NCopy.f("Protein: %lld g a day", "Zülal: gündə %lld q", Int(profile.proteinTargetG)))
                .font(.pulse(size: 22, weight: .bold, design: .rounded)).foregroundColor(Pulse.textPrimary)
            Text(verbatim: NCopy.f("Training day %@ kcal · Rest day %@ kcal", "Məşq günü %@ kkal · İstirahət günü %@ kkal",
                                   Self.thousands(Int(profile.trainingDayCalories)), Self.thousands(Int(profile.restDayCalories))))
                .font(.pulse(size: 15)).foregroundColor(Pulse.textSecondary)
            Text(verbatim: NCopy.f("%@ · %lld kg · %lld days a week", "%@ · %lld kq · həftədə %lld gün",
                                   profile.goal.displayName, Int(profile.currentWeightKg), profile.preferredTrainingDaysPerWeek))
                .font(.pulse(size: 13)).foregroundColor(Pulse.textTertiary)
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Pulse.nutrition.opacity(0.12)))
        .padding(.horizontal, 20)
    }

    private static func thousands(_ n: Int) -> String {
        let f = NumberFormatter(); f.numberStyle = .decimal; f.groupingSeparator = " "; f.usesGroupingSeparator = true
        return f.string(from: NSNumber(value: n)) ?? "\(n)"
    }

    private func lpGroup<C: View>(_ title: String, @ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(verbatim: title).font(.pulse(size: 13, weight: .semibold)).foregroundColor(Pulse.textSecondary).padding(.leading, 4)
            VStack(alignment: .leading, spacing: 0) { content() }
                .padding(.horizontal, 14).padding(.vertical, 4)
                .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Pulse.ink.opacity(0.05)))
        }
        .padding(.horizontal, HomeSpace.edge)   // Dec 30: 16 pt screen edge everywhere
    }

    private var timingTips: [String] {
        switch profile.goal {
        case .fatLoss: return [NCopy.t("Protein at breakfast keeps hunger down", "Səhər yeməyində zülal aclığı azaldır"),
                               NCopy.t("About 10 000 steps a day", "Gündə təxminən 10 000 addım")]
        case .hypertrophy: return [NCopy.t("Eat 2 hours before and after training", "Məşqdən 2 saat əvvəl və sonra ye"),
                                   NCopy.t("A protein-rich snack before bed", "Yatmazdan əvvəl zülallı qəlyanaltı")]
        case .strength: return [NCopy.t("Carbs 60–90 min before training", "Məşqdən 60–90 dəq əvvəl karbohidrat"),
                                NCopy.t("30–40 g protein within 60 min after training", "Məşqdən sonra 60 dəqiqə ərzində 30–40 q zülal")]
        case .endurance: return [NCopy.t("More carbs before long sessions", "Uzun məşqdən əvvəl daha çox karbohidrat"),
                                 NCopy.t("Electrolytes in sessions over 60 min", "60 dəqiqədən uzun məşqdə elektrolit")]
        case .stayFit: return [NCopy.t("Regular meal times", "Sabit yemək vaxtları"),
                               NCopy.t("Whole foods over supplements", "Əlavələrdən çox təbii qidalar")]
        }
    }

    // MARK: - Profile Hero

    private var profileHero: some View {
        VStack(spacing: 12) {
            // Goal badge
            HStack(spacing: 6) {
                Image(systemName: profile.goal.icon)
                    .font(.pulse(.caption))
                Text(profile.goal.displayName)
                    .font(.pulse(size: 13, weight: .bold))
                    .textCase(.uppercase)
                    .tracking(0.8)
            }
            .foregroundColor(profile.goal.color)

            // Key stats row
            HStack(spacing: 20) {
                statPill(value: "\(Int(profile.currentWeightKg))", unit: "kg", label: "Weight")
                statPill(value: "\(profile.preferredTrainingDaysPerWeek)", unit: "x/wk", label: "Training")
                statPill(value: profile.dietPreference.displayName, unit: "", label: "Diet")
            }
        }
        .padding(.vertical, 16)
        .padding(.horizontal, 16)
        .background(
            RoundedRectangle(cornerRadius: PayaRadius.card)
                .fill(Pulse.surfaceFallback)
                .overlay(
                    RoundedRectangle(cornerRadius: PayaRadius.card)
                        .stroke(profile.goal.color.opacity(0.12), lineWidth: 0.5)
                )
        )
        .padding(.horizontal, 20)
    }

    private func statPill(value: String, unit: String, label: String) -> some View {
        VStack(spacing: 2) {
            HStack(spacing: 2) {
                Text(Tr.t(value))
                    .font(.pulse(size: 16, weight: .bold, design: .rounded))
                    .foregroundColor(Pulse.textPrimary)
                if !unit.isEmpty {
                    Text(Tr.t(unit))
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.textTertiary)
                }
            }
            Text(Tr.t(label))
                .font(.pulse(.caption))
                .foregroundColor(Pulse.textTertiary)
        }
    }

    // MARK: - Nutrition Strategy

    private var nutritionSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionHeader(icon: "fork.knife", title: "Nutrition Strategy", color: Pulse.nutrition)

            // Calorie targets
            HStack(spacing: 12) {
                calorieCard(
                    label: "Training Day",
                    calories: Int(profile.trainingDayCalories),
                    icon: "dumbbell.fill",
                    color: Pulse.energy
                )
                calorieCard(
                    label: "Rest Day",
                    calories: Int(profile.restDayCalories),
                    icon: "bed.double.fill",
                    color: Pulse.recovery
                )
            }

            // Protein target
            HStack(spacing: 10) {
                Image(systemName: "flame.fill")
                    .font(.pulse(.caption))
                    .foregroundColor(Pulse.energy)
                    .frame(width: 20)

                VStack(alignment: .leading, spacing: 1) {
                    Text(Tr.f("Protein: %lldg/day", Int(profile.proteinTargetG)))
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.textPrimary)
                    Text(Tr.f("%@g per kg body weight — Morton et al. 2018", num1(profile.proteinTargetG / max(1, profile.currentWeightKg))))
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.textTertiary)
                }
                Spacer()
            }

            // Timing advice
            timingAdvice
        }
        .payaCard(padding: 14)
        .padding(.horizontal, 20)
    }

    private func calorieCard(label: String, calories: Int, icon: String, color: Color) -> some View {
        VStack(spacing: 4) {
            Image(systemName: icon)
                .font(.pulse(.bodySm))
                .foregroundColor(color)
            Text("\(calories)")
                .font(.pulse(size: 20, weight: .bold, design: .rounded))
                .foregroundColor(Pulse.textPrimary)
            Text(Tr.t(label))
                .font(.pulse(.caption))
                .foregroundColor(Pulse.textTertiary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: 10)
                .fill(color.opacity(0.06))
        )
    }

    @ViewBuilder
    private var timingAdvice: some View {
        let tips: [(icon: String, text: String)] = {
            switch profile.goal {
            case .fatLoss:
                return [
                    ("clock.fill", Tr.t("Front-load protein at breakfast to reduce hunger")),
                    ("figure.walk", Tr.t("Aim for 10,000 steps a day to burn a little more"))
                ]
            case .hypertrophy:
                return [
                    ("clock.fill", Tr.t("Eat within 2h pre/post-training for MPS window")),
                    ("moon.fill", Tr.t("Casein-rich food before bed for overnight synthesis"))
                ]
            case .strength:
                return [
                    ("bolt.fill", Tr.t("Carbs 60-90 min pre-training for glycogen stores")),
                    ("clock.fill", Tr.t("30-40g protein post-training within 60 min"))
                ]
            case .endurance:
                return [
                    ("bolt.fill", Tr.t("Carb-load (7-10g/kg) before long sessions")),
                    ("drop.fill", Tr.t("Electrolytes during sessions > 60 min"))
                ]
            case .stayFit:
                return [
                    ("clock.fill", Tr.t("Consistent meal timing supports circadian rhythm")),
                    ("leaf.fill", Tr.t("Emphasize whole foods over supplements"))
                ]
            }
        }()

        VStack(spacing: 6) {
            ForEach(tips, id: \.text) { tip in
                HStack(spacing: 8) {
                    Image(systemName: tip.icon)
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.nutrition)
                        .frame(width: 16)
                    Text(Tr.t(tip.text))
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.textSecondary)
                    Spacer()
                }
            }
        }
    }

    // MARK: - Protein Sources

    private var proteinSourcesSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionHeader(icon: "flame.fill", title: "Your Protein Sources", color: Pulse.energy)

            Text(Tr.f("Best options for %@ diet", Tr.t(profile.dietPreference.displayName).lowercased()))
                .font(.pulse(.caption))
                .foregroundColor(Pulse.textTertiary)

            let proteins = FoodDatabase.highProteinFoods(for: profile.dietPreference)
            ForEach(proteins.prefix(5)) { food in
                HStack(spacing: 10) {
                    Text(food.emoji)
                        .font(.pulse(size: 18))
                        .frame(width: 28)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(Tr.t(food.name))
                            .font(.pulse(.caption))
                            .foregroundColor(Pulse.textPrimary)
                        Text(Tr.t(food.servingSize))
                            .font(.pulse(.caption))
                            .foregroundColor(Pulse.textTertiary)
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 1) {
                        Text("\(Int(food.proteinG))g")
                            .font(.pulse(size: 13, weight: .bold, design: .rounded))
                            .foregroundColor(Pulse.energyText)
                        Text("\(food.calories) \(Tr.t("kcal"))")
                            .font(.pulse(.caption))
                            .foregroundColor(Pulse.textTertiary)
                    }
                }
                .padding(.vertical, 3)
                if food.id != proteins.prefix(5).last?.id {
                    Divider().background(Pulse.ink.opacity(0.04))
                }
            }
        }
        .payaCard(padding: 14)
        .padding(.horizontal, 20)
    }

    // MARK: - Supplements

    private var supplementsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionHeader(icon: "pills.fill", title: "Evidence-Based Supplements", color: Pulse.warning)

            ForEach(recommendedSupplements, id: \.name) { supp in
                HStack(spacing: 10) {
                    Text(supp.emoji)
                        .font(.pulse(size: 18))
                        .frame(width: 28)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(Tr.t(supp.name))
                            .font(.pulse(.caption))
                            .foregroundColor(Pulse.textPrimary)
                        Text(Tr.t(supp.dosage))
                            .font(.pulse(.caption))
                            .foregroundColor(Pulse.textSecondary)
                        Text(Tr.t(supp.evidence))
                            .font(.pulse(.caption))
                            .foregroundColor(Pulse.textTertiary)
                    }
                    Spacer()
                }
                .padding(.vertical, 3)
            }
        }
        .payaCard(padding: 14)
        .padding(.horizontal, 20)
    }

    private struct SupplementRec: Hashable {
        let name: String
        let emoji: String
        let dosage: String
        let evidence: String
    }

    private var recommendedSupplements: [SupplementRec] {
        var supps: [SupplementRec] = []

        // Creatine — universal recommendation (ISSN position stand, Kreider et al. 2017)
        supps.append(SupplementRec(
            name: Tr.t("Creatine Monohydrate"),
            emoji: "💊",
            dosage: Tr.t("3–5g daily, any time"),
            evidence: Tr.t("ISSN: strongest evidence for strength & lean mass (Kreider 2017)")
        ))

        // Vitamin D — near-universal deficiency
        supps.append(SupplementRec(
            name: Tr.t("Vitamin D3"),
            emoji: "☀️",
            dosage: Tr.t("1000–2000 IU daily (general). Your program lists 5,000 IU: confirm the dose with your doctor"),
            evidence: Tr.t("Widespread deficiency; supports immune & bone health (Holick 2007)")
        ))

        // Goal-specific
        switch profile.goal {
        case .fatLoss:
            supps.append(SupplementRec(
                name: Tr.t("Caffeine"),
                emoji: "☕",
                dosage: Tr.t("3–6 mg/kg pre-training"),
                evidence: Tr.t("Improves performance & fat oxidation (ISSN position stand)")
            ))
        case .hypertrophy, .strength:
            supps.append(SupplementRec(
                name: Tr.t("Whey Protein"),
                emoji: "🥤",
                dosage: Tr.t("20–40g post-training"),
                evidence: Tr.t("Convenient way to hit protein target (Morton 2018)")
            ))
        case .endurance:
            supps.append(SupplementRec(
                name: Tr.t("Electrolyte Mix"),
                emoji: "💧",
                dosage: Tr.t("During sessions > 60 min"),
                evidence: Tr.t("Maintains performance in prolonged exercise (ACSM)")
            ))
        case .stayFit:
            break
        }

        // Omega-3 for inflammatory conditions
        if profile.hasInflammatoryCondition {
            supps.append(SupplementRec(
                name: Tr.t("Omega-3 (EPA/DHA)"),
                emoji: "🐟",
                dosage: Tr.t("2–3g EPA+DHA daily"),
                evidence: Tr.t("Anti-inflammatory, joint health (Calder 2017)")
            ))
        }

        // Vegan-specific
        if profile.dietPreference == .vegan {
            supps.append(SupplementRec(
                name: Tr.t("Vitamin B12"),
                emoji: "🔴",
                dosage: Tr.t("250–500 mcg daily"),
                evidence: Tr.t("Essential — not available in plant foods (ISSN)")
            ))
        }

        return supps
    }

    // MARK: - Recovery

    private var recoverySection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionHeader(icon: "moon.stars.fill", title: "Recovery & Lifestyle", color: Pulse.recovery)

            // Sleep
            recoveryRow(
                emoji: "😴",
                title: Tr.f("Sleep Target: %@h/night", String(format: "%.0f", profile.sleepTargetHours)),
                detail: sleepAdvice
            )

            Divider().background(Pulse.ink.opacity(0.04))

            // Stress
            recoveryRow(
                emoji: "🧘",
                title: Tr.f("Stress Level: %lld/5", Int(profile.stressLevel)),
                detail: stressAdvice
            )

            Divider().background(Pulse.ink.opacity(0.04))

            // Training frequency
            recoveryRow(
                emoji: "📅",
                title: Tr.f("%lld training days/week", Int(profile.preferredTrainingDaysPerWeek)),
                detail: recoveryFrequencyAdvice
            )
        }
        .payaCard(padding: 14)
        .padding(.horizontal, 20)
    }

    private func recoveryRow(emoji: String, title: String, detail: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Text(emoji)
                .font(.pulse(size: 18))
                .frame(width: 28)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.pulse(.caption))
                    .foregroundColor(Pulse.textPrimary)
                Text(detail)
                    .font(.pulse(.caption))
                    .foregroundColor(Pulse.textSecondary)
            }
            Spacer()
        }
    }

    private var sleepAdvice: String {
        if profile.sleepTargetHours < 7 {
            return Tr.t("Below the 7–9h recommendation (Walker 2017). Prioritize extending sleep — it directly impacts recovery and muscle protein synthesis.")
        } else if profile.sleepTargetHours >= 9 {
            return Tr.t("Excellent target. Consistent timing matters more than duration — keep wake time within ±30 min daily.")
        } else {
            return Tr.t("Solid target. Cool room (65–68°F), no screens 30 min before bed, consistent schedule.")
        }
    }

    private var stressAdvice: String {
        switch profile.stressLevel {
        case 1...2:
            return Tr.t("Low stress — great for recovery. Maintain with regular movement breaks and social connection.")
        case 3:
            return Tr.t("Moderate stress. Consider 10 min daily meditation or breathing exercises — it may help your heart rate variability within 2 weeks.")
        case 4...5:
            return Tr.t("A stressful week can slow recovery. Consider a lighter week. Walking and slow breathing can help.")
        default:
            return Tr.t("Monitor how you feel — adjust training intensity based on daily energy and soreness.")
        }
    }

    private var recoveryFrequencyAdvice: String {
        switch profile.preferredTrainingDaysPerWeek {
        case 1...2:
            return Tr.t("Focus on full-body sessions to maximize stimulus per workout. Active recovery on off days — walking, mobility work.")
        case 3...4:
            return Tr.t("Good balance of stimulus and recovery. Ensure at least 48h between training the same muscle group.")
        case 5...6:
            return Tr.t("You train often. Sleep and food matter more. Consider an easier week every 4–6 weeks.")
        default:
            return Tr.t("Adjust training to match your recovery capacity — quality over quantity.")
        }
    }

    // MARK: - Coach Notes

    private var coachNotesSection: some View {
        VStack(spacing: 10) {
            if let plan = profile.cachedLifestylePlan, !plan.isEmpty {
                DisclosureGroup(isExpanded: $showCoachNotes) {
                    Text(plan)
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 8)
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "sparkles")
                            .foregroundColor(Pulse.ai)
                        Text("AI Coach Notes")
                            .font(.pulse(size: 15, weight: .semibold))
                            .foregroundColor(Pulse.textPrimary)
                        if let date = profile.lifestylePlanGeneratedAt {
                            Spacer()
                            Text(date.formatted(date: .abbreviated, time: .omitted))
                                .font(.pulse(.caption))
                                .foregroundColor(Pulse.textTertiary)
                        }
                    }
                }
                .tint(Pulse.textTertiary)
                .payaCard(padding: 14)
                .padding(.horizontal, 20)
            }

            Button {
                Task { await generate() }
            } label: {
                HStack(spacing: 8) {
                    if isGenerating {
                        ProgressView()
                            .tint(Pulse.ink)
                            .scaleEffect(0.7)
                    } else {
                        Image(systemName: "sparkles")
                    }
                    Text(profile.cachedLifestylePlan == nil
                         ? Tr.t("Get personalized AI coaching")
                         : Tr.t("Refresh AI coaching"))
                        .font(.pulse(.caption))
                }
                .foregroundColor(Pulse.aiText)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .background(
                    RoundedRectangle(cornerRadius: 12)
                        .fill(Pulse.ai.opacity(0.1))
                        .overlay(
                            RoundedRectangle(cornerRadius: 12)
                                .stroke(Pulse.ai.opacity(0.2), lineWidth: 0.5)
                        )
                )
            }
            .disabled(isGenerating)
            .padding(.horizontal, 20)

            if let errorText {
                Text(Tr.t(errorText))
                    .font(.pulse(.caption))
                    .foregroundColor(Pulse.criticalText)
                    .padding(.horizontal, 20)
            }
        }
    }

    // MARK: - Helpers

    private func sectionHeader(icon: String, title: String, color: Color) -> some View {
        HStack(spacing: 8) {
            Image(systemName: icon)
                .foregroundColor(color)
            Text(Tr.t(title))
                .font(.pulse(size: 15, weight: .bold))
                .foregroundColor(Pulse.textPrimary)
        }
    }

    private func generate() async {
        isGenerating = true
        errorText = nil
        let result = await LifestylePlanEngine.generate(profile: profile, context: modelContext, apiKey: appState.anthropicAPIKey)
        if result != nil {
            try? modelContext.save()
            showCoachNotes = true
        } else {
            errorText = AIService.shared.lastError ?? Tr.t("Couldn't generate coaching — check connection.")
        }
        isGenerating = false
    }
}
