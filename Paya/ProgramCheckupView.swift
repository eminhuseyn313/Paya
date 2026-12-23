import SwiftUI
import SwiftData
import Charts

// MARK: - Program Check-Up
//
// An on-demand "analyze everything" report, not another passive card in
// an already-long pre-session scroll (see this session's own "wall of
// cards" lessons — a fresh always-visible card was exactly the wrong
// answer here). Opened from the Train tab's toolbar menu.
//
// Consolidates two engines that already existed but were never shown
// together in one place:
//   - SmartProgramEngine: plateau detection + "ready to increase weight"
//     (was only ever wired to SmartProgramCard, which lived on
//     DashboardView/InsightsHubView — dead code, unreachable from any
//     live tab. This is that same engine, finally surfaced.)
//   - ProgramGapEngine: RP volume-landmark gaps across the WHOLE program,
//     not just today's day (ProgramGapCard only shows today's day).
// No new analysis logic — this is a presentation layer over what the app
// already computes, run on demand instead of scattered/orphaned.

struct ProgramCheckupView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Environment(AppState.self) private var appState

    @State private var recommendations: [SmartRecommendation] = []
    @State private var gaps: [ProgramGapEngine.Gap] = []
    @State private var isLoading = true
    @State private var addedGapIds: Set<String> = []
    @State private var dayCounts: [String: Int] = [:]
    @State private var sessions: [TrainingSession] = []
    @State private var enoughData = false
    /// G2 A (23 Dec): the 4-week numbers behind the charts, from the same CheckupAnalysis.
    @State private var weekDays: [Int] = []
    @State private var perWeek: Double = 0
    @State private var plannedPerWeek = 0
    @State private var liftTrends: [String: [Double?]] = [:]
    @State private var openStuck: Set<UUID> = []
    /// Kept for old callers; the sheet is no longer opened by itself on launch (owner, 23 Dec).
    var autoAI = false

    @State private var showInfo = false

    private var useLbs: Bool { appState.profile.prefersLbs }
    private var unit: String { WeightUnit.label(useLbs) }

    var body: some View {
        NavigationStack {
            ScrollView {
                // G2 A "one long panel": verdict, 3 counts, weekly chart, ready, stuck, muscles, coach notes.
                VStack(alignment: .leading, spacing: 14) {
                    if isLoading {
                        HStack(spacing: 8) {
                            ProgressView()
                            Text("Analyzing your program…").font(.system(size: 15)).foregroundColor(Pulse.textSecondary)
                        }
                        .frame(maxWidth: .infinity).padding(.top, 60)
                    } else {
                        headline
                        summaryStrip
                        if weekDays.contains(where: { $0 > 0 }) { weeklyCard }
                        if !readyRecs.isEmpty { readyCard }
                        if !plateauRecs.isEmpty { plateauCard }
                        if !openGaps.isEmpty { gapsCard }
                        if enoughData && readyRecs.isEmpty && plateauRecs.isEmpty && openGaps.isEmpty { allGoodCard }
                        if FeatureFlags.externalAI { ProgramAIReviewCard(sessions: sessions, autoStart: autoAI) }   // S-04
                    }
                }
                .padding(16)
            }
            .navigationTitle("Check-up")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button { showInfo = true } label: { Image(systemName: "info.circle") }
                        .accessibilityLabel(Tr.t("How this works"))
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button(Tr.t("Close")) { dismiss() }
                }
            }
            .sheet(isPresented: $showInfo) { CheckupInfoSheet() }
        }
        .task { await load() }
        .onAppear { CheckupDigest.shared.markPillSeen() }   // opened = seen, no Home pill for this result today
    }

    // MARK: - Headline + summary

    private var headline: some View {
        let n = readyRecs.count
        return Group {
            if !enoughData {
                // Never a verdict on too little data (was "You're on track" with 0 / 0 / 0).
                VStack(alignment: .leading, spacing: 6) {
                    Text(verbatim: DeepL10n.t("Not enough data yet", az: "Hələ kifayət qədər məlumat yoxdur",
                                              tr: "Henüz yeterli veri yok", ru: "Пока мало данных"))
                        .font(.system(size: 26, weight: .bold, design: .rounded))
                        .fixedSize(horizontal: false, vertical: true)
                    Text(verbatim: DeepL10n.t("Log 3 workouts with sets in 4 weeks.", az: "4 həftədə setləri olan 3 məşq yaz.",
                                              tr: "4 haftada setli 3 antrenman kaydet.", ru: "Запиши 3 тренировки с подходами за 4 недели."))
                        .font(.system(size: 15)).foregroundColor(Pulse.textSecondary)
                }
            } else {
                verdict(n)
            }
        }
    }

    private func verdict(_ n: Int) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(n > 0 ? Tr.f("%d lifts ready for more weight", n)
                 : (plateauRecs.isEmpty && openGaps.isEmpty ? Tr.t("You're on track") : Tr.t("A few things to look at")))
                .font(.system(size: 26, weight: .bold, design: .rounded))
                .fixedSize(horizontal: false, vertical: true)
            Text(n > 0 ? Tr.t("Paya will suggest the new weights next session.") : Tr.t("Based on your last 4 weeks."))
                .font(.system(size: 15)).foregroundColor(Pulse.textSecondary)
        }
    }

    private var summaryStrip: some View {
        HStack(spacing: 8) {
            // Ready / Stuck need workout history: "–" (not a misleading 0) while there is too little.
            tile(enoughData ? readyRecs.count : nil,
                 DeepL10n.t("Ready", az: "Hazırsan", tr: "Hazırsın", ru: "Готов"), Pulse.positive)
            tile(enoughData ? plateauRecs.count : nil,
                 DeepL10n.t("Stuck", az: "İlişib", tr: "Takıldı", ru: "Застой"), Pulse.warning)
            tile(openGaps.count,
                 DeepL10n.t("Gaps", az: "Boşluq", tr: "Eksik", ru: "Пробелы"), Pulse.ai)   // every missing muscle, not only the ones that fit a day
        }
    }

    private func tile(_ count: Int?, _ label: String, _ tint: Color) -> some View {
        VStack(spacing: 2) {
            Text(verbatim: count.map { "\($0)" } ?? "–").font(.system(size: 28, weight: .bold, design: .rounded))
                .foregroundColor((count ?? 0) > 0 ? tint : Pulse.textTertiary)
            Text(verbatim: label).font(.system(size: 13, weight: .medium)).foregroundColor(Pulse.textSecondary)
        }
        .frame(maxWidth: .infinity).padding(.vertical, 12)
        .background(Pulse.surfaceFallback, in: RoundedRectangle(cornerRadius: 16))
        .accessibilityElement(children: .combine)
    }

    // MARK: - Weekly workouts vs plan (Swift Charts)

    private var weeklyCard: some View {
        let labels = [
            DeepL10n.t("Wk 1", az: "1-ci həftə", tr: "1. hafta", ru: "1-я нед."),
            DeepL10n.t("Wk 2", az: "2-ci", tr: "2.", ru: "2-я"),
            DeepL10n.t("Wk 3", az: "3-cü", tr: "3.", ru: "3-я"),
            DeepL10n.t("Last 7 d", az: "Son 7 gün", tr: "Son 7 gün", ru: "7 дней")
        ]
        let plan = plannedPerWeek
        let top = Swift.max(plan, weekDays.max() ?? 0)
        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text(verbatim: DeepL10n.t("Workouts a week", az: "Həftəlik məşq", tr: "Haftalık antrenman", ru: "Тренировок в неделю"))
                    .font(.system(size: 17, weight: .semibold))
                Spacer(minLength: 8)
                HStack(spacing: 3) {
                    Text(verbatim: ProgressC3L10n.decimal(String(format: "%.1f", perWeek)))
                        .font(.system(size: 15, weight: .bold)).foregroundColor(Pulse.textPrimary)
                    if plan > 0 {
                        Text(verbatim: DeepL10n.t("/ plan \(plan)", az: "/ plan \(plan)", tr: "/ plan \(plan)", ru: "/ план \(plan)"))
                            .font(.system(size: 13)).foregroundColor(Pulse.textSecondary)
                    }
                }
                .monospacedDigit()
            }
            Chart {
                ForEach(weekDays.indices, id: \.self) { i in
                    BarMark(x: .value("Week", labels[i]), y: .value("Workouts", Double(weekDays[i])), width: .ratio(0.6))
                        .foregroundStyle(i == weekDays.count - 1 ? Pulse.energy : Pulse.energy.opacity(0.45))
                        .cornerRadius(5)
                        .annotation(position: .top, spacing: 3) {
                            Text(verbatim: "\(weekDays[i])")
                                .font(.system(size: 12, weight: .bold))
                                .foregroundColor(i == weekDays.count - 1 ? Pulse.textPrimary : Pulse.textSecondary)
                        }
                }
                if plan > 0 {
                    RuleMark(y: .value("Plan", Double(plan)))
                        .foregroundStyle(Pulse.textPrimary.opacity(0.7))
                        .lineStyle(StrokeStyle(lineWidth: 1.2, dash: [4, 4]))
                        .annotation(position: .top, alignment: .trailing, spacing: 2) {
                            Text(verbatim: DeepL10n.t("Plan \(plan)", az: "Plan \(plan)", tr: "Plan \(plan)", ru: "План \(plan)"))
                                .font(.system(size: 11, weight: .bold)).foregroundColor(Pulse.textPrimary)
                                .padding(.horizontal, 6).padding(.vertical, 2)
                                .background(Pulse.surfaceElevatedFallback, in: Capsule())
                        }
                }
            }
            .chartYScale(domain: 0...Double(top + 1))
            .chartYAxis(.hidden)
            .chartXAxis {
                AxisMarks { AxisValueLabel().font(.system(size: 11)).foregroundStyle(Pulse.textSecondary) }
            }
            .frame(height: 130)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: zip(labels, weekDays).map { "\($0): \($1)" }.joined(separator: ", ")))
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Pulse.surfaceElevatedFallback, in: RoundedRectangle(cornerRadius: 20))
    }

    // MARK: - Cards

    private var readyCard: some View {
        VStack(alignment: .leading, spacing: 4) {
            cardHeader(Tr.t("Ready for more weight"), icon: "arrow.up.circle.fill", tint: Pulse.positive, count: readyRecs.count)
            HStack {
                Text(verbatim: DeepL10n.t("4 weeks", az: "4 həftə", tr: "4 hafta", ru: "4 недели"))
                Spacer(minLength: 8)
                Text(verbatim: DeepL10n.t("\(unit), now → next", az: "\(unit), indi → növbəti", tr: "\(unit), şimdi → sonraki", ru: "\(unit), сейчас → дальше"))
            }
            .font(.system(size: 12)).foregroundColor(Pulse.textTertiary)
            .padding(.top, 4).padding(.bottom, 2)
            ForEach(Array(readyRecs.enumerated()), id: \.element.id) { i, rec in
                if i > 0 { Divider().opacity(0.4) }
                let name = rec.exerciseName ?? rec.title
                let trend = trendValues(name)
                HStack(spacing: 10) {
                    Text(verbatim: name)
                        .font(.system(size: 16, weight: .semibold)).lineLimit(2).minimumScaleFactor(0.85)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    CheckupSpark(values: trend, tint: Pulse.positive)
                    if let v = rec.newValueText {
                        Text(verbatim: readyText(current: trend.last, next: v))
                            .font(.system(size: 13, weight: .semibold)).foregroundColor(Pulse.positive)
                            .monospacedDigit().lineLimit(1).minimumScaleFactor(0.8)
                            .padding(.horizontal, 10).padding(.vertical, 5)
                            .background(Pulse.positive.opacity(0.16), in: Capsule())
                    }
                }
                .padding(.vertical, 8).frame(minHeight: 48)
                .accessibilityElement(children: .combine)
            }
        }
        .padding(16).background(Pulse.surfaceElevatedFallback, in: RoundedRectangle(cornerRadius: 20))
    }

    private var plateauCard: some View {
        VStack(alignment: .leading, spacing: 4) {
            cardHeader(DeepL10n.t("Stuck lifts", az: "İlişən hərəkətlər", tr: "Takılan hareketler", ru: "Застрявшие упражнения"),
                       icon: "arrow.triangle.2.circlepath", tint: Pulse.warning, count: plateauRecs.count)
            ForEach(Array(plateauRecs.enumerated()), id: \.element.id) { i, rec in
                if i > 0 { Divider().opacity(0.4) }
                let name = rec.exerciseName ?? rec.title
                let trend = trendValues(name)
                let isOpen = openStuck.contains(rec.id)
                Button {
                    withAnimation(Pulse.Motion.standard) {
                        openStuck.formSymmetricDifference([rec.id])
                    }
                } label: {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 10) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(verbatim: name).font(.system(size: 16, weight: .semibold)).foregroundColor(Pulse.textPrimary)
                                    .lineLimit(2).minimumScaleFactor(0.85)
                                if let kg = trend.last {
                                    Text(verbatim: DeepL10n.t("\(w(kg)) \(unit) · 4 workouts", az: "\(w(kg)) \(unit) · 4 məşq",
                                                              tr: "\(w(kg)) \(unit) · 4 antrenman", ru: "\(w(kg)) \(unit) · 4 трен."))
                                        .font(.system(size: 13)).foregroundColor(Pulse.textSecondary).monospacedDigit()
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            CheckupSpark(values: trend, tint: Pulse.warning)
                            Text(verbatim: DeepL10n.t("2 wk · 3 × 6–8", az: "2 həftə 3 × 6–8", tr: "2 hafta 3 × 6–8", ru: "2 нед. 3 × 6–8"))
                                .font(.system(size: 12, weight: .semibold)).foregroundColor(Pulse.warning)
                                .lineLimit(1).minimumScaleFactor(0.8)
                                .padding(.horizontal, 8).padding(.vertical, 5)
                                .background(Pulse.warning.opacity(0.16), in: Capsule())
                        }
                        // The engine's full advice (alternative exercise, rep range) on tap.
                        if isOpen {
                            Text(verbatim: rec.detail).font(.system(size: 14)).foregroundColor(Pulse.textSecondary)
                                .multilineTextAlignment(.leading)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .padding(.vertical, 8)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityElement(children: .combine)
                .accessibilityHint(Text(verbatim: rec.detail))
            }
        }
        .padding(16).background(Pulse.surfaceElevatedFallback, in: RoundedRectangle(cornerRadius: 20))
    }

    private var gapsCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            cardHeader(Tr.t("Missing muscle work"), icon: "chart.bar.doc.horizontal.fill", tint: Pulse.ai, count: openGaps.count)
            HStack(spacing: 6) {
                Capsule().fill(Pulse.ai).frame(width: 10, height: 6)
                Text(verbatim: DeepL10n.t("now", az: "indi", tr: "şimdi", ru: "сейчас"))
                RoundedRectangle(cornerRadius: 1).fill(Pulse.textPrimary).frame(width: 3, height: 10)
                Text(verbatim: DeepL10n.t("target", az: "hədəf", tr: "hedef", ru: "цель"))
            }
            .font(.system(size: 12)).foregroundColor(Pulse.textTertiary)
            ForEach(Array((visibleGaps + fullDayGaps).enumerated()), id: \.offset) { i, gap in
                if i > 0 { Divider().opacity(0.4) }
                gapRow(gap, full: (dayCounts[gap.targetDayCode] ?? 0) >= ProgramAIReview.maxExercisesPerDay)
            }
        }
        .padding(16).background(Pulse.surfaceElevatedFallback, in: RoundedRectangle(cornerRadius: 20))
    }

    private func gapRow(_ gap: ProgramGapEngine.Gap, full: Bool) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text(verbatim: DeepL10n.muscle(gap.muscleGroup)).font(.system(size: 16, weight: .semibold))
                Spacer(minLength: 8)
                HStack(spacing: 3) {
                    Text(verbatim: "\(gap.currentSets)").font(.system(size: 14, weight: .bold)).foregroundColor(Pulse.textPrimary)
                    Text(verbatim: "→ \(gap.targetSets) " + DeepL10n.t("sets/wk", az: "set/həftə", tr: "set/hafta", ru: "подх./нед."))
                        .font(.system(size: 13)).foregroundColor(Pulse.textSecondary)
                }
                .monospacedDigit()
            }
            CheckupTargetBar(current: gap.currentSets, target: gap.targetSets, tint: Pulse.ai)
                .accessibilityLabel(Text(verbatim: gapLine(gap)))
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: gap.recommendedExercise.name).font(.system(size: 15, weight: .semibold))
                    Text(verbatim: full
                         ? DeepL10n.t("\(gap.targetDayName) is full", az: "\(gap.targetDayName) doludur",
                                      tr: "\(gap.targetDayName) dolu", ru: "\(gap.targetDayName) заполнен")
                         : Tr.f("Add to %@", gap.targetDayName))
                        .font(.system(size: 13)).foregroundColor(Pulse.textTertiary)
                }
                Spacer(minLength: 8)
                if full {
                    // Day already has 7+ exercises: a swap, not an Add (time budget).
                    Text(verbatim: DeepL10n.t("swap", az: "əvəz et", tr: "değiştir", ru: "замени"))
                        .font(.system(size: 13, weight: .semibold)).foregroundColor(Pulse.textSecondary)
                        .padding(.horizontal, 10).padding(.vertical, 6)
                        .background(Pulse.textSecondary.opacity(0.14), in: Capsule())
                        .accessibilityLabel(Text(verbatim: DeepL10n.t("\(gap.targetDayName) is full: swap one exercise for \(gap.recommendedExercise.name)",
                                                                      az: "\(gap.targetDayName) doludur: bir hərəkəti \(gap.recommendedExercise.name) ilə əvəz et",
                                                                      tr: "\(gap.targetDayName) dolu: bir hareketi \(gap.recommendedExercise.name) ile değiştir",
                                                                      ru: "\(gap.targetDayName) заполнен: замени одно упражнение на \(gap.recommendedExercise.name)")))
                } else {
                    Button {
                        ProgramGapEngine.addToProgram(gap, context: modelContext)
                        addedGapIds.insert(gap.id + gap.targetDayCode)
                        Haptics.success()
                    } label: {
                        Text(Tr.t("Add")).font(.system(size: 15, weight: .semibold)).foregroundColor(Pulse.onFill)
                            .frame(minWidth: 64, minHeight: 44).padding(.horizontal, 6)
                            .background(Pulse.ai, in: Capsule())
                    }
                }
            }
        }
        .padding(.vertical, 6)
    }

    /// "Hamstrings: 4 sets a week · aim 10" in the app language (gap.reason is English only).
    private func gapLine(_ gap: ProgramGapEngine.Gap) -> String {
        let m = DeepL10n.muscle(gap.muscleGroup)
        return DeepL10n.t("\(m): \(gap.currentSets) sets a week · aim \(gap.targetSets)",
                          az: "\(m): həftədə \(gap.currentSets) set · hədəf \(gap.targetSets)",
                          tr: "\(m): haftada \(gap.currentSets) set · hedef \(gap.targetSets)",
                          ru: "\(m): \(gap.currentSets) подх. в неделю · цель \(gap.targetSets)")
    }

    private var allGoodCard: some View {
        HStack(spacing: 12) {
            Image(systemName: "checkmark.seal.fill").font(.system(size: 26)).foregroundColor(Pulse.positive)
            Text(Tr.t("All good. Check back after a few more sessions.")).font(.system(size: 15)).foregroundColor(Pulse.textSecondary)
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading)
        .background(Pulse.surfaceElevatedFallback, in: RoundedRectangle(cornerRadius: 20))
    }

    private func cardHeader(_ title: String, icon: String, tint: Color, count: Int) -> some View {
        HStack(spacing: 8) {
            Image(systemName: icon).font(.system(size: 17)).foregroundColor(tint)
            Text(verbatim: title).font(.system(size: 17, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.8)
            Spacer()
            Text(verbatim: "\(count)").font(.system(size: 13, weight: .semibold)).foregroundColor(tint)
                .padding(.horizontal, 10).padding(.vertical, 4).background(tint.opacity(0.16), in: Capsule())
        }
        .accessibilityAddTraits(.isHeader)
    }

    // MARK: - Number helpers

    /// Weekly top weights of a lift in the user's unit, weeks without it left out (oldest first).
    private func trendValues(_ name: String) -> [Double] {
        let key = TrainViewModel.normalizeExerciseName(name)
        return (liftTrends[key] ?? []).compactMap { $0 }.map { WeightUnit.display($0, useLbs: useLbs) }
    }

    /// Display-unit number: "62,5" (az/tr/ru), "62.5" (en).
    private func num(_ display: Double) -> String { ProgressC3L10n.decimal(WeightUnit.text(display)) }
    /// kg in, user's unit number out.
    private func w(_ kg: Double) -> String { num(WeightUnit.display(kg, useLbs: useLbs)) }

    /// "60 → 62,5 kq". `next` is the engine's chip text ("62.5 kq"), already in the user's unit.
    private func readyText(current: Double?, next: String) -> String {
        let first = next.split(separator: " ").first.map(String.init) ?? next
        let nextText = Double(first.replacingOccurrences(of: ",", with: ".")).map { num($0) } ?? first
        if let c = current { return "\(num(c)) → \(nextText) \(unit)" }
        return "→ \(nextText) \(unit)"
    }

    private var readyRecs: [SmartRecommendation] {
        recommendations.filter { $0.type == .weightIncrease }
    }
    private var plateauRecs: [SmartRecommendation] {
        recommendations.filter { $0.type == .exerciseSwap || $0.type == .repRangeShift }
    }
    /// Every missing muscle not added yet (what the Gaps tile counts).
    private var openGaps: [ProgramGapEngine.Gap] {
        gaps.filter { !addedGapIds.contains($0.id + $0.targetDayCode) }
    }
    private var visibleGaps: [ProgramGapEngine.Gap] {
        // Time budget: never push a day past the practical limit, and show at most 2 additions at once.
        Array(gaps
            .filter { !addedGapIds.contains($0.id + $0.targetDayCode) }
            .filter { (dayCounts[$0.targetDayCode] ?? 0) < ProgramAIReview.maxExercisesPerDay }
            .sorted { $0.currentSets < $1.currentSets }
            .prefix(2))
    }
    /// The gaps the tile counts but that cannot be added (their day is full). Was dropped
    /// silently, so the Gaps tile read 0 for anyone with 7-8 exercises a day.
    private var fullDayGaps: [ProgramGapEngine.Gap] {
        Array(gaps
            .filter { !addedGapIds.contains($0.id + $0.targetDayCode) }
            .filter { (dayCounts[$0.targetDayCode] ?? 0) >= ProgramAIReview.maxExercisesPerDay }
            .sorted { $0.currentSets < $1.currentSets }
            .prefix(3))
    }

    private func load() async {
        // Same numbers the background job uses (CheckupDigest), all synchronous and local.
        let a = CheckupAnalysis.compute(context: modelContext, appState: appState)
        recommendations = a.recommendations
        gaps = a.gaps
        dayCounts = a.dayCounts
        sessions = a.sessions
        enoughData = a.enoughData
        // Chart data from the same analysis (G2 A).
        weekDays = a.weeklyDays()
        plannedPerWeek = a.plannedDaysPerWeek
        perWeek = CheckupFacts.build(a, appState: appState, language: CheckupDigest.language).perWeek
        var trends: [String: [Double?]] = [:]
        for r in a.readyRecs + a.plateauRecs {
            guard let n = r.exerciseName else { continue }
            trends[TrainViewModel.normalizeExerciseName(n)] = a.weeklyTopKg(n)
        }
        liftTrends = trends
        isLoading = false
    }
}

// MARK: - Small charts for the Check-up (G2 A)

/// 4-week trend line of a lift's top weight (oldest → newest). A flat line means stuck.
struct CheckupSpark: View {
    let values: [Double]
    let tint: Color
    var width: CGFloat = 64
    var height: CGFloat = 28

    var body: some View {
        let pts = points
        ZStack(alignment: .topLeading) {
            if pts.count > 1 {
                Path { p in
                    p.move(to: pts[0])
                    for q in pts.dropFirst() { p.addLine(to: q) }
                }
                .stroke(tint, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
            }
            ForEach(pts.indices, id: \.self) { i in
                let last = i == pts.count - 1
                Circle().fill(tint)
                    .opacity(last ? 1 : 0.6)
                    .frame(width: last ? 5.5 : 3.5, height: last ? 5.5 : 3.5)
                    .position(pts[i])
            }
        }
        .frame(width: width, height: height)
        .accessibilityHidden(true)
    }

    private var points: [CGPoint] {
        guard !values.isEmpty else { return [] }
        let lo = values.min() ?? 0, hi = values.max() ?? 0
        let n = values.count
        return values.enumerated().map { i, v in
            let x = n == 1 ? width - 4 : 4 + CGFloat(i) * (width - 8) / CGFloat(n - 1)
            let y = hi == lo ? height / 2 : height - 5 - CGFloat((v - lo) / (hi - lo)) * (height - 10)
            return CGPoint(x: x, y: y)
        }
    }
}

/// Sets a week now (filled) against the target (white tick).
struct CheckupTargetBar: View {
    let current: Int
    let target: Int
    let tint: Color

    var body: some View {
        GeometryReader { geo in
            let mx = CGFloat(Swift.max(1, Swift.max(current, target))) * 1.25
            let cw = geo.size.width * CGFloat(current) / mx
            let tx = geo.size.width * CGFloat(target) / mx
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.08)).frame(height: 12)
                Capsule().fill(tint).frame(width: Swift.max(current > 0 ? 12 : 0, cw), height: 12)
                RoundedRectangle(cornerRadius: 1.5).fill(Pulse.textPrimary)
                    .frame(width: 3, height: 20)
                    .offset(x: Swift.min(geo.size.width - 3, Swift.max(0, tx - 1.5)))
            }
            .frame(height: 20)
        }
        .frame(height: 20)
    }
}

/// Sources and privacy, kept out of the main screen.
struct CheckupInfoSheet: View {
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            List {
                Section(Tr.t("How this works")) {
                    Text(Tr.t("Paya looks at your last 4 weeks of logged sets."))
                    Text(Tr.t("A lift is ready when you hit your top reps on every set."))
                    Text(Tr.t("A lift is stuck when it has not moved up for several weeks."))
                    Text(Tr.t("Suggestions skip days that already have 7 exercises."))
                }
                Section(Tr.t("Privacy")) {
                    Text(Tr.t("The optional AI review sends totals only. No names, dates or raw logs."))
                }
                Section(Tr.t("Sources")) {
                    Text("Helms et al. (2015)")
                    Text("Schoenfeld & Grgic (2018)")
                    Text("Renaissance Periodization volume landmarks")
                }
            }
            .navigationTitle(Tr.t("How this works"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button(Tr.t("Close")) { dismiss() } } }
        }
    }
}
