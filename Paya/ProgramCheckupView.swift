import SwiftUI
import SwiftData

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
    /// Kept for old callers; the sheet is no longer opened by itself on launch (owner, 23 Dec).
    var autoAI = false

    @State private var showInfo = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    if isLoading {
                        HStack(spacing: 8) {
                            ProgressView()
                            Text("Analyzing your program…").font(.system(size: 15)).foregroundColor(Pulse.textSecondary)
                        }
                        .frame(maxWidth: .infinity).padding(.top, 60)
                    } else {
                        headline
                        summaryStrip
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
            tile(enoughData ? readyRecs.count : nil, Tr.t("Ready"), Pulse.positive)
            tile(enoughData ? plateauRecs.count : nil, Tr.t("Stuck"), Pulse.warning)
            tile(openGaps.count, Tr.t("Gaps"), Pulse.ai)   // every missing muscle, not only the ones that fit a day
        }
    }

    private func tile(_ count: Int?, _ label: String, _ tint: Color) -> some View {
        VStack(spacing: 2) {
            Text(verbatim: count.map { "\($0)" } ?? "–").font(.system(size: 28, weight: .bold, design: .rounded))
                .foregroundColor((count ?? 0) > 0 ? tint : Pulse.textTertiary)
            Text(label).font(.system(size: 13, weight: .medium)).foregroundColor(Pulse.textSecondary)
        }
        .frame(maxWidth: .infinity).padding(.vertical, 12)
        .background(Pulse.surfaceFallback, in: RoundedRectangle(cornerRadius: 16))
        .accessibilityElement(children: .combine)
    }

    // MARK: - Cards

    private var readyCard: some View {
        VStack(alignment: .leading, spacing: 4) {
            cardHeader(Tr.t("Ready for more weight"), icon: "arrow.up.circle.fill", tint: Pulse.positive, count: readyRecs.count)
            Text(Tr.t("You hit your top reps on every set."))
                .font(.system(size: 13)).foregroundColor(Pulse.textSecondary).padding(.bottom, 6)
            ForEach(Array(readyRecs.enumerated()), id: \.element.id) { i, rec in
                if i > 0 { Divider().opacity(0.4) }
                HStack(spacing: 12) {
                    Text(rec.exerciseName ?? rec.title)
                        .font(.system(size: 17, weight: .semibold)).lineLimit(2)
                    Spacer(minLength: 8)
                    if let v = rec.newValueText {
                        Text("→ \(v)").font(.system(size: 13, weight: .semibold)).foregroundColor(Pulse.positive)
                            .padding(.horizontal, 10).padding(.vertical, 5)
                            .background(Pulse.positive.opacity(0.16), in: Capsule())
                    }
                }
                .padding(.vertical, 10).frame(minHeight: 48)
                .accessibilityElement(children: .combine)
            }
        }
        .padding(16).background(Pulse.surfaceElevatedFallback, in: RoundedRectangle(cornerRadius: 20))
    }

    private var plateauCard: some View {
        VStack(alignment: .leading, spacing: 4) {
            cardHeader(Tr.t("Stuck lifts"), icon: "arrow.triangle.2.circlepath", tint: Pulse.warning, count: plateauRecs.count)
            ForEach(Array(plateauRecs.enumerated()), id: \.element.id) { i, rec in
                if i > 0 { Divider().opacity(0.4) }
                VStack(alignment: .leading, spacing: 4) {
                    Text(rec.exerciseName ?? rec.title).font(.system(size: 17, weight: .semibold))
                    Text(rec.detail).font(.system(size: 15)).foregroundColor(Pulse.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.vertical, 10)
            }
        }
        .padding(16).background(Pulse.surfaceElevatedFallback, in: RoundedRectangle(cornerRadius: 20))
    }

    private var gapsCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            cardHeader(Tr.t("Missing muscle work"), icon: "chart.bar.doc.horizontal.fill", tint: Pulse.ai, count: openGaps.count)
            ForEach(visibleGaps) { gap in
                VStack(alignment: .leading, spacing: 8) {
                    Text(verbatim: gapLine(gap)).font(.system(size: 15)).foregroundColor(Pulse.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(gap.recommendedExercise.name).font(.system(size: 17, weight: .semibold))
                            Text(Tr.f("Add to %@", gap.targetDayName)).font(.system(size: 13)).foregroundColor(Pulse.textTertiary)
                        }
                        Spacer(minLength: 8)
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
                .padding(.vertical, 6)
            }
            // Gaps whose best day is already full (7+ exercises): shown, but as a swap, not an Add.
            ForEach(fullDayGaps) { gap in
                VStack(alignment: .leading, spacing: 4) {
                    Text(verbatim: gapLine(gap)).font(.system(size: 15)).foregroundColor(Pulse.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(verbatim: DeepL10n.t("\(gap.targetDayName) is full: swap one exercise for \(gap.recommendedExercise.name)",
                                              az: "\(gap.targetDayName) doludur: bir hərəkəti \(gap.recommendedExercise.name) ilə əvəz et",
                                              tr: "\(gap.targetDayName) dolu: bir hareketi \(gap.recommendedExercise.name) ile değiştir",
                                              ru: "\(gap.targetDayName) заполнен: замени одно упражнение на \(gap.recommendedExercise.name)"))
                        .font(.system(size: 13)).foregroundColor(Pulse.textTertiary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.vertical, 6)
            }
        }
        .padding(16).background(Pulse.surfaceElevatedFallback, in: RoundedRectangle(cornerRadius: 20))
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
            Image(systemName: icon).font(.system(size: 20)).foregroundColor(tint)
            Text(title).font(.system(size: 20, weight: .semibold))
            Spacer()
            Text("\(count)").font(.system(size: 13, weight: .semibold)).foregroundColor(tint)
                .padding(.horizontal, 10).padding(.vertical, 4).background(tint.opacity(0.16), in: Capsule())
        }
        .accessibilityAddTraits(.isHeader)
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
        isLoading = false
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
