import SwiftUI
import SwiftData
import Charts

// MARK: - Exercise Info Sheet

struct ExerciseInfoSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    var exercise: ExerciseDefinition
    var sessionColor: Color

    @State private var hasAppeared = false
    @State private var prWeight: Double? = nil
    @State private var prReps: Int? = nil
    @State private var prDate: Date? = nil
    @State private var sessionCount: Int = 0
    @State private var recentTops: [(date: Date, kg: Double)] = []
    @State private var lastNote: String = ""

    // Dec 25: the card's sections live in two builders so the body type-checks in small
    // pieces (0.74 s as one expression). Same views, same order.
    @ViewBuilder private var cardTopSections: some View {
        // Hero demo area. Backlog H 1A: 3D on top, photos one tap away.
        VStack(alignment: .leading, spacing: 10) {
            Exercise3DHero(name: exercise.name) {
                ExerciseDemoView(
                    exerciseName: exercise.name,
                    urlString: exercise.gifURL,
                    muscleGroup: exercise.muscleGroup,
                    sessionColor: sessionColor,
                    height: 200
                )
                .clipShape(RoundedRectangle(cornerRadius: Pulse.Radius.md))
                .overlay(
                    RoundedRectangle(cornerRadius: Pulse.Radius.md)
                        .stroke(sessionColor.opacity(0.15), lineWidth: 1)
                )
                .shadow(color: sessionColor.opacity(0.1), radius: 20, y: 8)
                .padding(.horizontal)
            }
        }
        .opacity(hasAppeared ? 1 : 0)
        .scaleEffect(hasAppeared ? 1 : 0.95)

        // Title + tags
        VStack(alignment: .leading, spacing: 10) {
            Text(verbatim: Tr.exercise(exercise.name))
                .font(.pulse(size: 24, weight: .bold, design: .rounded))
                .foregroundColor(Pulse.textPrimary)
                .padding(.horizontal)
            HStack(spacing: 8) {
                TagBadge(text: exercise.type.rawValue, color: sessionColor)
                TagBadge(text: MuscleNames.display(exercise.muscleGroup), color: Pulse.textTertiary)
                if exercise.isJointSensitive {
                    TagBadge(text: "JOINT SENSITIVE", color: Pulse.warning)
                }
            }
            .padding(.horizontal)
        }

        InfoSection(title: "Prescription") {
            VStack(spacing: 8) {
                InfoRow(label: "Sets", value: "\(exercise.sets)")
                InfoRow(
                    label: exercise.measurement == .timed ? "Duration" : "Rep Range",
                    value: exercise.measurement == .timed
                        ? Tr.f("%@s per set", exercise.repRange.display)
                        : exercise.repRange.display
                )
                if exercise.measurement.showsWeightField {
                    InfoRow(label: "Starting Weight", value: String(format: "%.1f \(Tr.t("kg"))", exercise.startWeightKg))
                } else {
                    InfoRow(label: "Load", value: exercise.measurement == .timed ? Tr.t("Bodyweight — hold for time") : Tr.t("Bodyweight — no added load"))
                }
                InfoRow(label: "Target effort",
                        value: AdaptiveStore.current().map { Tr.t(AdaptiveCopy.setTarget(level: $0.level)) } ?? Tr.t("Hard (about 2 reps left)"))
                InfoRow(label: "Rest", value: "\(RestTimerManager.defaultRest(for: exercise))s")
            }
            .payaCard(padding: 12)
        }

        // Backlog H 3B: the right form and one mistake, side by side.
        Exercise3DFormCompare(name: exercise.name)
        // Backlog U1 A: film a set, every rep gets a colour and one tip.
        FormCheckButton(exerciseName: exercise.name)

        // Muscles worked — reuses the same anatomy figure
        // (BodyFigureView) already built for the Progress tab's
        // soreness/activation heatmap, just fed this one
        // exercise's muscle group instead of a session's worth
        // of logged activation. Front and back both render;
        // only the regions this exercise actually maps to
        // (MuscleActivationEngine.regions) light up.
        InfoSection(title: "Muscles Worked") {
            let regions = MuscleActivationEngine.regions(for: exercise.muscleGroup)
            // Main muscles in full color, helper muscles (from the exercise library) in a lighter tint.
            let helperRegions: [BodyRegion] = {
                let n = exercise.name.lowercased()
                guard let lib = ExerciseDatabase.shared.named(n) else { return [] }
                return lib.secondaryMuscles.flatMap { MuscleActivationEngine.regions(for: $0) }.filter { !regions.contains($0) }
            }()
            let regionColors: [BodyRegion: Color] = {
                var m: [BodyRegion: Color] = [:]
                for r in helperRegions { m[r] = sessionColor.opacity(0.4) }
                for r in regions { m[r] = sessionColor }
                return m
            }()
            VStack(spacing: 10) {
                HStack(spacing: 16) {
                    VStack(spacing: 4) {
                        AnimatedBodyFigure(isFront: true, regionColors: regionColors,
                                           height: BodyArt.ownAvailable ? 270 : 340, art: .own)
                        Text("Front").font(.pulse(.caption)).foregroundColor(Pulse.textTertiary)
                    }
                    VStack(spacing: 4) {
                        AnimatedBodyFigure(isFront: false, regionColors: regionColors,
                                           height: BodyArt.ownAvailable ? 270 : 340, art: .own)
                        Text(verbatim: DeepL10n.t("Back", az: "Arxa", tr: "Arka", ru: "Сзади")).font(.pulse(.caption)).foregroundColor(Pulse.textTertiary)
                    }
                }
                .frame(maxWidth: .infinity)
                if !regions.isEmpty {
                    HStack(spacing: 6) {
                        ForEach(regions.sorted(by: { $0.displayName < $1.displayName }), id: \.self) { region in
                            TagBadge(text: region.displayName, color: sessionColor)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .payaCard(padding: 12)
        }
    }

    @ViewBuilder private var cardDetailSections: some View {
        // Personal record (loaded from session history)
        if let prW = prWeight, let prR = prReps, let prD = prDate {
            InfoSection(title: "Your Record") {
                HStack(spacing: 12) {
                    Image(systemName: "trophy.fill")
                        .font(.title2)
                        .foregroundColor(Pulse.warning)
                    VStack(alignment: .leading, spacing: 3) {
                        Text("\(prW.truncatingRemainder(dividingBy: 1) == 0 ? String(format: "%.0f", prW) : num1(prW))kg × \(prR) reps")
                            .font(.pulse(size: 18, weight: .bold, design: .rounded))
                            .foregroundColor(Pulse.textPrimary)
                            .monospacedDigit()
                        HStack(spacing: 4) {
                            Text("Personal best")
                                .font(.pulse(.caption))
                                .foregroundColor(Pulse.warning)
                            Text("·")
                                .foregroundColor(Pulse.textTertiary)
                            Text(prD.formatted(.dateTime.month(.abbreviated).day()))
                                .font(.pulse(.caption))
                                .foregroundColor(Pulse.textTertiary)
                            Text("·")
                                .foregroundColor(Pulse.textTertiary)
                            Text(Tr.f(sessionCount == 1 ? "%lld session total" : "%lld sessions total", sessionCount))
                                .font(.pulse(.caption))
                                .foregroundColor(Pulse.textTertiary)
                        }
                    }
                    Spacer()
                }
                .padding(12)
                .background(Pulse.warning.opacity(0.07))
                .clipShape(RoundedRectangle(cornerRadius: 10))
            }
        }

        // Last 5 sessions: top working weight per session
        if recentTops.count >= 2 {
            InfoSection(title: "Last 5 sessions") {
                Chart(Array(recentTops.enumerated()), id: \.offset) { _, p in
                    LineMark(x: .value("Date", p.date), y: .value("kg", p.kg))
                        .foregroundStyle(sessionColor)
                    PointMark(x: .value("Date", p.date), y: .value("kg", p.kg))
                        .foregroundStyle(sessionColor)
                }
                .chartYAxis { AxisMarks(position: .leading, values: .automatic(desiredCount: 3)) }
                .chartXAxis { AxisMarks(values: .automatic(desiredCount: 3)) }
                .frame(height: 110)
                .payaCard(padding: 12)
            }
        }
        if !lastNote.isEmpty {
            InfoSection(title: "Your note") {
                Text(verbatim: lastNote).font(.pulse(.bodySm)).foregroundColor(Pulse.textSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading).payaCard(padding: 12)
            }
        }

        InfoSection(title: "Progression Rule") {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "arrow.up.circle.fill")
                    .foregroundColor(sessionColor)
                    .font(.title3)
                Text(exercise.progressionNote)
                    .font(.pulse(.bodySm))
                    .foregroundColor(Pulse.textTertiary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer()
            }
            .padding(12)
            .background(sessionColor.opacity(0.07))
            .clipShape(RoundedRectangle(cornerRadius: 10))
        }

        if let rule = exercise.specialProgressionRule {
            InfoSection(title: "Coaching Note") {
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: exercise.isJointSensitive
                        ? "exclamationmark.triangle.fill"
                        : "lightbulb.fill")
                        .foregroundColor(exercise.isJointSensitive
                            ? Pulse.warning
                            : Pulse.hydration)
                        .font(.title3)
                    Text(rule)
                        .font(.pulse(.bodySm))
                        .foregroundColor(Pulse.textTertiary)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer()
                }
                .padding(12)
                .background(
                    (exercise.isJointSensitive
                        ? Pulse.warning
                        : Pulse.hydration).opacity(0.07)
                )
                .clipShape(RoundedRectangle(cornerRadius: 10))
            }
        }

        if exercise.isJointSensitive {
            InfoSection(title: "Joint Safety") {
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: "bolt.heart.fill")
                        .foregroundColor(Pulse.warning)
                        .font(.title3)
                    Text(Tr.f("This exercise loads the %@. Never chase heavy weight — technique and pain-free range of motion first.", Self.jointRegion(for: exercise.muscleGroup)))
                        .font(.pulse(.bodySm))
                        .foregroundColor(Pulse.textTertiary)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer()
                }
                .padding(12)
                .background(Pulse.warning.opacity(0.07))
                .clipShape(RoundedRectangle(cornerRadius: 10))
            }
        }

        if !exercise.alternatives.isEmpty {
            InfoSection(title: "Alternatives") {
                VStack(spacing: 8) {
                    ForEach(exercise.alternatives, id: \.self) { alt in
                        HStack(spacing: 10) {
                            Image(systemName: "arrow.triangle.2.circlepath")
                                .font(.pulse(.caption))
                                .foregroundColor(sessionColor)
                            Text(alt)
                                .font(.pulse(size: 15, weight: .semibold))
                            Spacer()
                        }
                        .padding(10)
                        .background(sessionColor.opacity(0.05))
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                    }
                    Text("Same muscle group, same movement pattern — swap when equipment is busy or to vary stimulus across weeks.")
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.textTertiary)
                        .padding(.top, 2)
                }
                .payaCard(padding: 12)
            }
        } else if let alt = exercise.alternativeExercise {
            InfoSection(title: "Alternative Exercise") {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 12) {
                        Image(systemName: "arrow.triangle.2.circlepath")
                            .foregroundColor(Pulse.textTertiary)
                            .font(.title3)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(alt)
                                .font(.pulse(size: 15, weight: .semibold))
                            Text("Use if equipment is busy or to vary stimulus")
                                .font(.pulse(.caption))
                                .foregroundColor(Pulse.textTertiary)
                        }
                        Spacer()
                    }

                    ExerciseDemoView(
                        exerciseName: alt,
                        urlString: exercise.alternativeGifURL,
                        muscleGroup: exercise.muscleGroup,
                        sessionColor: sessionColor,
                        height: 180
                    )
                }
                .payaCard(padding: 12)
            }
        }
    }

    var body: some View {
        NavigationStack {
            ZStack {
                Pulse.canvasFallback.ignoresSafeArea()
                BreathingOrb(color: sessionColor, size: 200)
                    .offset(y: -300)
                    .opacity(0.3)

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 0) {   // Dec 30 spacing rule: gap only below views that show
                    Group {

                    cardTopSections
                    cardDetailSections

                    Spacer().frame(height: 30)
                                    }
                    .homeSlot()
                }
                .padding(.top, 12)
            }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(.hidden, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Text("Exercise Info")
                        .font(.pulse(size: 17, weight: .bold, design: .rounded))
                        .foregroundColor(Pulse.textPrimary)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button(Tr.t("Close")) { dismiss() }
                        .foregroundColor(Pulse.textSecondary)
                }
            }
        }
        .presentationDetents([.large])
        .onAppear {
            withAnimation(.easeOut(duration: 0.5).delay(0.1)) { hasAppeared = true }
            loadExercisePR()
        }
    }

    private func loadExercisePR() {
        let name = exercise.name
        let pid = ActiveProfile.id
        let descriptor = FetchDescriptor<TrainingSession>(
            predicate: #Predicate<TrainingSession> { $0.isCompleted && $0.profileId == pid },
            sortBy: [SortDescriptor(\.date, order: .reverse)]
        )
        guard let sessions = try? modelContext.fetch(descriptor) else { return }

        let wantedName = TrainViewModel.normalizeExerciseName(name)   // once, not per log
        var bestWeight = 0.0
        var bestReps = 0
        var bestDate = Date.distantPast
        var count = 0
        var tops: [(date: Date, kg: Double)] = []
        var note = ""

        for session in sessions {
            for log in session.exercises where TrainViewModel.normalizeExerciseName(log.exerciseName) == wantedName {
                count += 1
                if tops.count < 5, let top = log.sets.filter({ $0.isCompleted && !$0.isWarmUp && $0.weightKg > 0 }).map(\.weightKg).max(),
                   SetOutlierGuard.check(weightKg: top, exerciseName: name, previousBestKg: nil) == nil {
                    tops.append((session.date, top))
                }
                if note.isEmpty, !log.note.isEmpty { note = log.note }
                for set in log.sets where set.isCompleted {
                    // A mistyped weight is never "your record".
                    if SetOutlierGuard.check(weightKg: set.weightKg, exerciseName: name, previousBestKg: nil) != nil { continue }
                    if set.weightKg > bestWeight || (set.weightKg == bestWeight && set.reps > bestReps) {
                        bestWeight = set.weightKg
                        bestReps = set.reps
                        bestDate = session.date
                    }
                }
            }
        }

        sessionCount = count
        recentTops = tops.reversed()
        lastNote = note
        if bestWeight > 0 || bestReps > 0 {
            prWeight = bestWeight
            prReps = bestReps
            prDate = bestDate
        }
    }

    /// isJointSensitive is a broad flag used across ~80 exercises spanning
    /// every pattern (squats, presses, curls, rows) — it used to always
    /// render as "This exercise loads the AC joint," which was simply wrong
    /// for anything that isn't a shoulder-pressing movement (a squat's
    /// joint stress is at the knee/hip, not the AC joint). Naming the
    /// actual region from the exercise's own muscle group keeps the warning
    /// both generically safe and factually correct instead of one person's
    /// specific joint issue applied to every lift in the library.
    static func jointRegion(for muscleGroup: String) -> String {
        switch muscleGroup {
        case "Chest", "Shoulders", "Side Delts", "Rear Delts":
            return Tr.t("shoulder joint")
        case "Back":
            return Tr.t("shoulder and spine")
        case "Biceps", "Triceps":
            return Tr.t("elbow joint")
        case "Quads", "Hamstrings", "Glutes":
            return Tr.t("knee and hip")
        case "Calves":
            return Tr.t("ankle joint")
        default:
            return Tr.t("joint")
        }
    }
}

// MARK: - Info Sheet Helpers

struct InfoSection<Content: View>: View {
    var title: String
    @ViewBuilder var content: () -> Content

    private var shownTitle: String {
        let lang = UserDefaults.standard.string(forKey: "paya_language") ?? "system"
        let t = Tr.t(title)
        return (lang == "az" || lang == "tr") ? t.uppercased(with: Locale(identifier: lang)) : t.uppercased()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(shownTitle)
                .font(.pulse(.caption))
                .foregroundColor(Pulse.textTertiary)
                .padding(.horizontal)
            content()
                .padding(.horizontal)
        }
    }
}

struct InfoRow: View {
    var label: String
    var value: String

    var body: some View {
        HStack {
            Text(Tr.t(label))
                .font(.pulse(.bodySm))
                .foregroundColor(Pulse.textTertiary)
            Spacer()
            Text(value)
                .font(.pulse(size: 15, weight: .semibold))
        }
        .padding(.vertical, 4)
    }
}

struct TagBadge: View {
    var text: String
    var color: Color

    var body: some View {
        Text(Tr.t(text))
            .font(.pulse(size: 13, weight: .bold))
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(color.opacity(0.12))
            .foregroundColor(color)
            .clipShape(RoundedRectangle(cornerRadius: 6))
    }
}

// MARK: - Exercise Card

struct ExerciseCardView: View {

    @Environment(AppState.self) private var appState
    var vm: TrainViewModel
    var exercise: ExerciseDefinition
    var state: TrainViewModel.ExerciseState
    var exerciseNumber: Int = 0
    var totalExercises: Int = 0

    @State private var showInfoSheet = false
    @State private var showAirPodsCount = false   // Z5
    @State private var showMoreSheet = false

    // Text-only rows with a repeated generic C/I badge were the single
    // biggest "boring/hard to tell exercises apart at a glance" complaint —
    // reuses the same library-matching + illustration fallback already
    // built for the exercise library and form-guide views, so no new
    // matching logic, just surfacing what already exists here too.
    private var thumbnailExercise: Exercise? {
        ExerciseLibraryMatcher.match(name: exercise.name)
    }

    var body: some View {
        if vm.isSimpleMode {
            simpleBody
        } else {
            fullBody
        }
    }

    private var simpleBody: some View {
        HStack(spacing: 12) {
            ZStack(alignment: .topLeading) {
                CachedAsyncImage(
                    url: thumbnailExercise?.thumbnailURL,
                    contentMode: .fill,
                    targetSize: CGSize(width: 44, height: 44),
                    localAssetName: thumbnailExercise?.localIllustrationAssetName
                )
                .frame(width: 44, height: 44)
                .clipShape(RoundedRectangle(cornerRadius: 12))

                if exerciseNumber > 0 {
                    Text("\(exerciseNumber)")
                        .font(.pulse(size: 13, weight: .black))
                        .foregroundColor(Pulse.onFill)
                        .frame(width: 16, height: 16)
                        .background(state.allSetsCompleted ? Pulse.positive : vm.selectedDayColor)
                        .clipShape(Circle())
                        .offset(x: -4, y: -4)
                }
            }

            VStack(alignment: .leading, spacing: 3) {
                Text(verbatim: Tr.exercise(exercise.name))
                    .font(.pulse(size: 15, weight: .bold))
                    .foregroundColor(state.allSetsCompleted ? Pulse.textSecondary : .primary)
                    .strikethrough(state.allSetsCompleted)
                HStack(spacing: 6) {
                    Text(verbatim: MuscleNames.display(exercise.muscleGroup))
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.aiText)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Pulse.ai.opacity(0.1))
                        .clipShape(Capsule())
                    Text("\(exercise.sets) sets")
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.textTertiary)

                    // Progressive overload in simple mode too
                    if let prev = vm.previousData(for: exercise) {
                        progressiveOverloadBadge(prev: prev)
                    }
                }
            }

            Spacer()

            Button {
                withAnimation(.spring(response: 0.25)) {
                    vm.completeAllSets(exerciseId: exercise.id)
                }
                Haptics.medium()
            } label: {
                ZStack {
                    RoundedRectangle(cornerRadius: 14)
                        .fill(state.allSetsCompleted
                            ? Pulse.positive
                            : Pulse.surfaceElevatedFallback)
                        .frame(width: 56, height: 48)
                    Image(systemName: state.allSetsCompleted ? "checkmark" : "circle")
                        .font(.pulse(size: 22, weight: .bold))
                        .foregroundColor(state.allSetsCompleted ? Pulse.onFill : Pulse.textSecondary)
                }
            }
            .buttonStyle(PulsePress())
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(
            state.allSetsCompleted
                ? Pulse.positive.opacity(0.06)
                : Pulse.surfaceFallback
        )
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .overlay(
            RoundedRectangle(cornerRadius: 16)
                .stroke(
                    state.allSetsCompleted
                        ? Pulse.positive.opacity(0.4)
                        : Color.clear,
                    lineWidth: 2
                )
        )
    }

    // MARK: - Full (live) card
    //
    // Information hierarchy (top to bottom) — "what do I do right now?":
    //   1. NOW header   : exercise name, "Set 2 of 3", muscle, overflow menu
    //   2. TARGET       : ONE line for today, e.g. "27.5 kg × 10–12" + a small reason
    //   3. SET TABLE    : aligned columns SET | PREV | KG | REPS | done; completed rows
    //                     muted + checked, current row highlighted with a compact
    //                     −/+ stepper aligned under its own columns, upcoming rows dim
    //   4. FOOTER       : "+ Set" and ONE "More" chip summarising the hidden options
    //                     (e.g. "Rope · High · Note") which opens ExerciseMoreSheet
    // Everything secondary (cable setup, set types, note, how-to guide, swap,
    // superset, reorder, drop/AMRAP, copy weight) lives in ExerciseMoreSheet.
    //
    // Progression wording is the app's existing double-progression rule (add load once
    // every working set reaches the top of the rep range) — see Helms, Morgan & Valdez,
    // "The Muscle & Strength Pyramid: Training" (2019) and ACSM Position Stand on
    // Progression Models in Resistance Training (2009).

    private var useLbs: Bool { appState.profile.prefersLbs }
    private var unitLabel: String { WeightUnit.label(useLbs) }

    private func displayW(_ kg: Double) -> Double { useLbs ? kg * WeightUnit.lbPerKg : kg }

    private var currentSetIndex: Int? { state.sets.firstIndex { !$0.isCompleted } }

    /// The PREVIOUS column is hidden when every cell would be empty (no history at all).
    private var showsPrevColumn: Bool { vm.previousData(for: exercise) != nil }

    private var showsWeight: Bool { vm.showsWeightField(for: exercise) }

    /// "Set 2 of 3" while training, "3 × 10–12" before the session starts.
    private var statusText: String {
        if vm.isSessionActive {
            if state.allSetsCompleted { return Tr.t("All sets done") }
            return Tr.f("Set %d of %d", (currentSetIndex ?? 0) + 1, state.sets.count)
        }
        return "\(state.sets.count) × \(exercise.repRange.display)"
    }

    private var statusColor: Color {
        state.allSetsCompleted ? Pulse.positive : vm.selectedDayColor
    }

    /// Today's single target: the weight the engine pre-filled (progression +
    /// recovery adjustment already applied) × the programmed rep range.
    private var targetText: String {
        let reps = exercise.measurement == .timed
            ? "\(exercise.repRange.display) s"
            : exercise.repRange.display
        let w = vm.suggestedWeight(for: exercise)
        if showsWeight, w > 0 {
            let suffix = exercise.isDualWeighted ? " \(Tr.t("per hand"))" : ""
            return "\(formatWeight(displayW(w))) \(unitLabel) × \(reps)\(suffix)"
        }
        return exercise.measurement == .timed ? reps : "\(reps) \(Tr.t("reps"))"
    }

    /// Why that number (secondary, small). Never a second competing number
    /// except the single "last time" reference it explains.
    private var targetReason: String? {
        // The suggestion engine's own one-line reason wins when it produced one.
        if !state.suggestionReason.isEmpty { return state.suggestionReason }
        guard let prev = vm.previousData(for: exercise) else {
            return showsWeight ? Tr.t("First time: start light and find your working weight") : nil
        }
        guard prev.rawWeightKg > 0 || prev.reps > 0 else { return nil }
        let last = prev.rawWeightKg > 0
            ? "\(formatWeight(displayW(prev.rawWeightKg))) \(unitLabel) × \(prev.reps)"
            : "\(prev.reps)"
        if prev.incrementKg > 0 {
            return Tr.f("Up from %@: you hit the top of the range on every set", last)
        }
        if prev.allSetsHitTarget {
            return Tr.f("Last time: %@", last)
        }
        return Tr.f("Last time: %@. Keep this weight until every set reaches the top of the range", last)
    }

    /// True when today's suggestion differs from last session's weight and
    /// at least one unlogged working set could still be switched back to it.
    private var showsUseLastWeight: Bool {
        guard showsWeight, let last = state.suggestionLastWeight else { return false }
        return state.sets.contains {
            !$0.isCompleted && $0.setType == .working && abs($0.weightKg - last) > 0.001
        }
    }

    /// Sets every unlogged working set back to last session's weight.
    private func useLastWeight() {
        guard let last = state.suggestionLastWeight else { return }
        for i in state.sets.indices where !state.sets[i].isCompleted && state.sets[i].setType == .working {
            vm.updateWeight(exerciseId: exercise.id, setIndex: i, weight: last)
        }
        Haptics.light()
    }

    private var cableSummary: String? {
        guard CableExerciseDetector.isCableExercise(name: exercise.name) else { return nil }
        let parts = [state.cableAttachment?.displayName, state.cablePosition?.displayName].compactMap { $0 }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    /// One-line summary of everything folded into the More sheet.
    private var moreSummary: String {
        var parts: [String] = []
        if let c = cableSummary { parts.append(c) }
        if !state.note.isEmpty { parts.append(Tr.t("Note")) }
        if vm.isSupersetWithNext(exerciseId: exercise.id) || exercise.supersetGroup != nil { parts.append(Tr.t("Superset")) }
        return parts.isEmpty ? Tr.t("Exercise tools") : parts.joined(separator: " · ")
    }

    private var fullBody: some View {
        VStack(spacing: 0) {
            nowHeader

            if state.isExpanded {
                VStack(spacing: 10) {
                    if exercise.isJointSensitive && appState.isFlareDay {
                        HStack(spacing: 8) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .foregroundColor(Pulse.warning)
                                .font(.pulse(.caption))
                            Text("Joint sensitive — load reduced for flare day")
                                .font(.pulse(.caption))
                                .foregroundColor(Pulse.warning)
                            Spacer(minLength: 0)
                        }
                        .padding(.horizontal, 14)
                    }

                    // Backlog U2 A: seat, pin, grip… saved once, shown every time.
                    MachineSettingsRow(exerciseName: exercise.name)

                    if vm.isSessionActive {
                        liveSets
                            .padding(.horizontal, 10)
                    } else {
                        targetBlock
                            .padding(.horizontal, 14)

                        setTable
                    }

                    footerRow
                        .padding(.horizontal, 14)
                        .padding(.bottom, 10)
                }
            }
        }
        .background(Pulse.surfaceFallback)
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .overlay(
            RoundedRectangle(cornerRadius: 16)
                .stroke(
                    state.allSetsCompleted
                        ? Pulse.positive.opacity(0.4)
                        : Pulse.ink.opacity(0.06),
                    lineWidth: state.allSetsCompleted ? 2 : 0.5
                )
        )
        .sheet(isPresented: $showAirPodsCount) {
            // Z5: AirPods head motion counts the reps; "Set bitdi" puts them on the next open set.
            AirPodsRepCountView(exerciseName: exercise.name) { reps in
                if let i = state.sets.firstIndex(where: { !$0.isCompleted }) {
                    vm.updateReps(exerciseId: exercise.id, setIndex: i, reps: reps)
                }
            }
        }
        .sheet(isPresented: $showInfoSheet) {
            ExerciseInfoSheet(
                exercise: exercise,
                sessionColor: vm.selectedDay.color
            )
        }
        .sheet(isPresented: $showMoreSheet) {
            ExerciseMoreSheet(
                vm: vm,
                exercise: exercise,
                sessionColor: vm.selectedDayColor,
                exerciseNumber: exerciseNumber,
                totalExercises: totalExercises
            )
        }
    }

    // MARK: Now header

    private var nowHeader: some View {
        HStack(alignment: .center, spacing: 12) {
            CachedAsyncImage(
                url: thumbnailExercise?.thumbnailURL,
                contentMode: .fill,
                targetSize: CGSize(width: 44, height: 44),
                localAssetName: thumbnailExercise?.localIllustrationAssetName
            )
            .frame(width: 44, height: 44)
            .clipShape(RoundedRectangle(cornerRadius: 10))
            .overlay(
                RoundedRectangle(cornerRadius: 10)
                    .stroke(
                        state.allSetsCompleted ? Pulse.positive.opacity(0.5) : vm.selectedDayColor.opacity(0.2),
                        lineWidth: 1.5
                    )
            )
            .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(verbatim: Tr.exercise(exercise.name))
                        .font(.pulse(size: 17, weight: .bold, design: .rounded))
                        .foregroundColor(state.allSetsCompleted ? Pulse.textSecondary : Pulse.textPrimary)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                    if exercise.supersetGroup != nil {
                        Text("SS")
                            .font(.pulse(size: 13, weight: .black))
                            .foregroundColor(Pulse.aiText)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 2)
                            .background(Pulse.ai.opacity(0.12))
                            .clipShape(Capsule())
                            .accessibilityLabel(Tr.t("Superset"))
                    }
                    if AdaptiveStore.current()?.level == .beginner {
                        // No demo videos exist yet: the tag opens the how-to sheet (figure, muscles, tips).
                        Button { showInfoSheet = true } label: {
                            Label(Tr.t("How"), systemImage: "play.circle.fill")
                                .font(.pulse(size: 13, weight: .bold))
                                .foregroundColor(Pulse.aiText)
                                .padding(.horizontal, 8).frame(minHeight: 28)
                                .background(Pulse.ai.opacity(0.12))
                                .clipShape(Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
                HStack(spacing: 6) {
                    Text(verbatim: statusText)
                        .font(.pulse(size: 13, weight: .bold))
                        .foregroundColor(statusColor)
                        .monospacedDigit()
                    Text("·").foregroundColor(Pulse.textTertiary)
                    Text(verbatim: MuscleNames.display(exercise.muscleGroup))
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.textSecondary)
                        .lineLimit(1)
                }
                // One counter only: "Set 2 of 3" here; the exercise n/N lives in the top bar.
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            overflowMenu

            if !vm.isSessionActive {
                Image(systemName: state.isExpanded ? "chevron.up" : "chevron.down")
                    .font(.pulse(.caption))
                    .foregroundColor(Pulse.textTertiary)
                    .frame(width: 20)
                    .accessibilityHidden(true)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .contentShape(Rectangle())
        .onTapGesture {
            withAnimation(.spring(response: 0.3)) {
                vm.toggleExpanded(exerciseId: exercise.id)
            }
        }
    }

    /// The ellipsis menu keeps every quick action it always had; the heavier
    /// options are mirrored in the More sheet.
    private var overflowMenu: some View {
        Menu {
            Button { showMoreSheet = true } label: {
                Label("All options", systemImage: "slider.horizontal.3")
            }
            if !exercise.alternatives.isEmpty {
                Section("Swap exercise") {
                    ForEach(exercise.alternatives, id: \.self) { alt in
                        Button(alt) {
                            vm.swapExerciseForToday(exerciseId: exercise.id, to: alt)
                            Haptics.light()
                        }
                    }
                }
            }
            if vm.isSessionActive {
                Section {
                    if exerciseNumber > 1 {
                        Button {
                            withAnimation(.spring(response: 0.3)) {
                                vm.moveExercise(from: exerciseNumber - 1, by: -1)
                            }
                        } label: {
                            Label("Move up", systemImage: "arrow.up")
                        }
                    }
                    if exerciseNumber < totalExercises {
                        Button {
                            withAnimation(.spring(response: 0.3)) {
                                vm.moveExercise(from: exerciseNumber - 1, by: 1)
                            }
                        } label: {
                            Label("Move down", systemImage: "arrow.down")
                        }
                    }
                }
            }
            if exerciseNumber < totalExercises {
                Button {
                    vm.toggleSupersetWithNext(exerciseId: exercise.id)
                } label: {
                    Label(vm.isSupersetWithNext(exerciseId: exercise.id) ? Tr.t("Unlink superset") : Tr.t("Superset with next"),
                          systemImage: vm.isSupersetWithNext(exerciseId: exercise.id) ? "link.badge.plus" : "link")
                }
            }
            Button {
                showInfoSheet = true
            } label: {
                Label("Exercise info", systemImage: "info.circle")
            }
            Button {
                showAirPodsCount = true
            } label: {
                Label(NCopy.t("Count with AirPods", "AirPods ilə say"), systemImage: "airpodspro")
            }
            Button {
                NFCStickerWriter.shared.write(exercise: exercise.name)   // N16
            } label: {
                Label(NCopy.t("Write NFC sticker", "NFC stiker yaz"), systemImage: "wave.3.right")
            }
        } label: {
            Image(systemName: "ellipsis")
                .font(.pulse(size: 15, weight: .semibold))
                .foregroundColor(Pulse.textSecondary)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .accessibilityLabel("More actions: swap, reorder, superset, info")
    }

    // MARK: Target

    @ViewBuilder
    private var targetBlock: some View {
        if vm.isSessionActive && state.allSetsCompleted {
            HStack(spacing: 8) {
                Image(systemName: "checkmark.circle.fill").foregroundColor(Pulse.positive)
                Text("All sets done")
                    .font(.pulse(size: 15, weight: .bold, design: .rounded))
                    .foregroundColor(Pulse.positive)
                Spacer(minLength: 0)
            }
            .padding(12)
            .background(Pulse.positive.opacity(0.08))
            .clipShape(RoundedRectangle(cornerRadius: 12))
        } else {
            VStack(alignment: .leading, spacing: 4) {
                Text(vm.isSessionActive ? LocalizedStringKey("TODAY'S TARGET") : LocalizedStringKey("TARGET"))
                    .font(.pulse(size: 13, weight: .bold))
                    .tracking(0.6)
                    .foregroundColor(Pulse.textTertiary)
                HStack(spacing: 6) {
                    if (vm.previousData(for: exercise)?.incrementKg ?? 0) > 0 {
                        Image(systemName: "arrow.up.right")
                            .font(.pulse(size: 14, weight: .black))
                            .foregroundColor(Pulse.positive)
                            .accessibilityHidden(true)
                    }
                    Text(verbatim: targetText)
                        .font(.pulse(size: 22, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundColor(Pulse.textPrimary)
                        .minimumScaleFactor(0.7)
                        .lineLimit(1)
                }
                if let reason = targetReason {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(verbatim: reason)
                            .font(.pulse(.caption))
                            .foregroundColor(Pulse.textTertiary)
                            .fixedSize(horizontal: false, vertical: true)
                        if showsUseLastWeight {
                            Button {
                                useLastWeight()
                            } label: {
                                Text(Tr.t("Use last weight"))
                                    .font(.pulse(size: 13, weight: .semibold))
                                    .foregroundColor(vm.selectedDayColor)
                            }
                            .buttonStyle(.plain)
                        }
                        Spacer(minLength: 0)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
            .background(vm.selectedDayColor.opacity(0.08))
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .accessibilityElement(children: .combine)
            .accessibilityLabel(Tr.f("Today's target: %@", targetText))
        }
    }

    // MARK: Live sets (session running)

    @ViewBuilder
    private var liveSets: some View {
        let lastCompleted = state.sets.lastIndex(where: { $0.isCompleted })
        VStack(spacing: 6) {
            // Gym Guide 1A (Emin: "İlk çəki təklifi: A Set sətrində"): a first-time move gets one tap to a starting weight.
            if showsWeight, vm.previousData(for: exercise) == nil, !state.sets.contains(where: { $0.isCompleted }) {
                FirstWeightChip(vm: vm, exercise: exercise, bodyKg: appState.profile.currentWeightKg)
            }
            // Dec 30 (Emin: "Set cədvəli: Cədvəl"): during a workout the sets read as a table, Hevy style:
            // SET · KEÇƏN · KQ · TƏKRAR · ✓. The set being done keeps its big controls and log button.
            if liveTable && state.sets.count > 1 {
                HStack(spacing: SetTableLayout.gap) {
                    Text(Tr.t("SET")).frame(width: SetTableLayout.setCol)
                    Text(Tr.t("PREV")).frame(width: 72)
                    if showsWeight {
                        Text(Tr.t(AssistedExerciseDetector.isAssisted(name: exercise.name) ? "ASSIST" : (useLbs ? "LBS" : "KG")))
                            .frame(maxWidth: .infinity)
                    }
                    Text(Tr.t(exercise.measurement == .timed ? "SEC" : "REPS")).frame(maxWidth: .infinity)
                    Color.clear.frame(width: SetTableLayout.check, height: 1)
                }
                .font(.pulse(size: 13, weight: .bold))
                .lineLimit(1).minimumScaleFactor(0.85)
                .foregroundColor(Pulse.textSecondary)
                .padding(.horizontal, 8)
                .accessibilityHidden(true)
            }
            ForEach(state.sets.indices, id: \.self) { i in
                LiveSetView(
                    vm: vm,
                    exercise: exercise,
                    setIndex: i,
                    setState: state.sets[i],
                    sessionColor: vm.selectedDayColor,
                    isCurrent: i == currentSetIndex,
                    isLastCompleted: i == lastCompleted,
                    reason: targetReason,
                    table: liveTable
                )
                .id("set_\(exercise.id)_\(i)")
            }
        }
    }

    /// Dec 30: table layout for live sets (his pick). Kept as a setting so the old rows can come back.
    private var liveTable: Bool { UserDefaults.standard.object(forKey: "paya_live_set_table") as? Bool ?? true }

    // MARK: Set table

    private var setTable: some View {
        VStack(spacing: 2) {
            HStack(spacing: SetTableLayout.gap) {
                Text(Tr.t("SET")).frame(width: SetTableLayout.setCol)
                if showsPrevColumn {
                    Text(Tr.t("PREV")).frame(width: SetTableLayout.prev)
                }
                if showsWeight {
                    // Plain String ternaries bypass localisation: translate explicitly.
                    Text(Tr.t(AssistedExerciseDetector.isAssisted(name: exercise.name)
                         ? "ASSIST"
                         : (useLbs ? "LBS" : "KG")))
                        .frame(maxWidth: .infinity)
                }
                Text(Tr.t(exercise.measurement == .timed ? "SEC" : "REPS"))
                    .frame(maxWidth: .infinity)
                Color.clear.frame(width: SetTableLayout.check, height: 1)
            }
            .font(.pulse(size: 13, weight: .bold))
            .lineLimit(1)
            .minimumScaleFactor(0.85)
            .foregroundColor(Pulse.textSecondary)
            .padding(.bottom, 2)
            .accessibilityHidden(true)

            ForEach(state.sets.indices, id: \.self) { i in
                SetRowView(
                    vm: vm,
                    exercise: exercise,
                    setIndex: i,
                    setState: state.sets[i],
                    sessionColor: vm.selectedDayColor,
                    // The "previous" column is what you actually lifted last time
                    // (raw), not the progressed target — otherwise it duplicated
                    // the weight box.
                    previousWeight: vm.previousData(for: exercise)?.rawWeightKg,
                    previousReps: vm.previousData(for: exercise)?.reps,
                    showsPrev: showsPrevColumn
                )
                .id("set_\(exercise.id)_\(i)")
            }
        }
        .padding(.horizontal, SetTableLayout.sidePadding)
    }

    // MARK: Footer

    private var footerRow: some View {
        HStack(spacing: 10) {
            Button {
                vm.addSet(to: exercise.id)
                Haptics.light()
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "plus").font(.pulse(size: 13, weight: .bold))
                    Text("Set").font(.pulse(.caption))
                }
                .foregroundColor(Pulse.text(on: vm.selectedDayColor))
                .padding(.horizontal, 12)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(PulsePress())
            .accessibilityLabel("Add set")

            // Removes the last set that has not been done yet.
            if let st = vm.exerciseStates[exercise.id], st.sets.count > 1, st.sets.last?.isCompleted == false {
                Button {
                    withAnimation(.spring(response: 0.25)) {
                        vm.removeSet(from: exercise.id, setIndex: st.sets.count - 1)
                    }
                    Haptics.light()
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "minus").font(.pulse(size: 13, weight: .bold))
                        Text("Set").font(.pulse(.caption))
                    }
                    .foregroundColor(Pulse.textSecondary)
                    .padding(.horizontal, 12)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(PulsePress())
                .accessibilityLabel("Remove last set")
            }

            Spacer(minLength: 4)

            Button {
                Haptics.light()
                showMoreSheet = true
            } label: {
                // Opens a sheet, not an inline expansion: no chevron, a tools icon instead.
                HStack(spacing: 6) {
                    Image(systemName: "wrench.and.screwdriver").font(.pulse(.caption))
                    Text(verbatim: moreSummary)
                        .font(.pulse(.caption))
                        .lineLimit(1)
                }
                .foregroundColor(Pulse.textSecondary)
                .padding(.horizontal, 12)
                .frame(minHeight: 44)
                .background(Pulse.surfaceElevatedFallback)
                .clipShape(Capsule())
                .contentShape(Capsule())
            }
            .buttonStyle(PulsePress())
            .accessibilityLabel(Tr.f("Exercise tools: %@", moreSummary))
        }
    }

    // MARK: - Progressive Overload Badge
    /// Shows last session weight × reps and progression direction in the collapsed card header.
    /// Benchmarked against Strong (shows "Previous" column) and Hevy (shows PR badges).
    /// Making this visible without expanding solves the user complaint that progressive
    /// overload data is buried too deep.
    @ViewBuilder
    private func progressiveOverloadBadge(prev: TrainViewModel.PreviousExerciseData) -> some View {
        let useLbs = appState.profile.prefersLbs
        let displayWeight = useLbs ? prev.rawWeightKg * WeightUnit.lbPerKg : prev.rawWeightKg
        let weightUnit = WeightUnit.label(useLbs)
        let hasProgression = prev.incrementKg > 0

        HStack(spacing: 4) {
            Image(systemName: hasProgression ? "arrow.up.right" : "arrow.right")
                .font(.pulse(size: 13, weight: .black))
                .foregroundColor(hasProgression ? Pulse.positive : Pulse.textTertiary)

            if prev.rawWeightKg > 0 {
                Text("\(formatWeight(displayWeight))\(weightUnit) × \(prev.reps)")
                    .font(.pulse(size: 13, weight: .semibold, design: .rounded))
                    .foregroundColor(hasProgression ? Pulse.positive : Pulse.textSecondary)
                    .monospacedDigit()
            } else {
                // Bodyweight / timed exercises — show reps only
                Text("\(prev.reps) reps")
                    .font(.pulse(size: 13, weight: .semibold, design: .rounded))
                    .foregroundColor(hasProgression ? Pulse.positive : Pulse.textSecondary)
            }

            if hasProgression {
                Text("↑")
                    .font(.pulse(size: 13, weight: .black))
                    .foregroundColor(Pulse.positive)
            }
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 2)
        .background(
            (hasProgression ? Pulse.positive : Pulse.textTertiary)
                .opacity(0.08)
        )
        .clipShape(Capsule())
    }

    private func formatWeight(_ w: Double) -> String { WeightUnit.text(w) }
}

// MARK: - Set table layout
//
// One set of fixed column widths shared by the header and EVERY row, so set 1
// is never wider than set 2/3 and the stepper strip can sit exactly under the
// columns it edits. 44pt is the minimum reliable tap target (Parhi, Karlson &
// Bederson, MobileHCI 2006), so the done checkmark and stepper buttons keep it.

enum SetTableLayout {
    static let setCol: CGFloat = 30
    static let prev: CGFloat = 56
    static let check: CGFloat = 44
    static let gap: CGFloat = 6
    static let sidePadding: CGFloat = 10
    static let fieldHeight: CGFloat = 44
    /// Width taken by the SET + PREV columns and the gap between them.
    static var leadingSlot: CGFloat { setCol + gap + prev }
}

// MARK: - Set Row (Hevy/Strong-style aligned table)

struct SetRowView: View {

    @Environment(AppState.self) private var appState
    var vm: TrainViewModel
    var exercise: ExerciseDefinition
    var setIndex: Int
    var setState: TrainViewModel.SetState
    var sessionColor: Color
    /// Last session's raw top-set weight / reps (shown muted in the PREV column).
    var previousWeight: Double?
    var previousReps: Int?
    /// False when the exercise has no history: the whole PREVIOUS column is dropped.
    var showsPrev: Bool = true

    @State private var showPad = false
    @State private var padWeight: Double = 0
    @State private var padReps: Int = 0
    @State private var swipeOffset: CGFloat = 0

    private var useLbs: Bool {
        appState.profile.prefersLbs
    }

    private func displayWeight(_ kg: Double) -> Double {
        useLbs ? kg * WeightUnit.lbPerKg : kg
    }

    private var setTypeLabel: String {
        switch setState.setType {
        case .working: return "\(setState.setNumber)"
        case .warmup: return "W"
        case .dropSet: return "D"
        case .amrap: return "MAX"
        }
    }

    private var setTypeName: String {
        switch setState.setType {
        case .working: return Tr.t("Working set")
        case .warmup: return Tr.t("Warm-up set")
        case .dropSet: return Tr.t("Drop set")
        case .amrap: return Tr.t("AMRAP set")
        }
    }

    private var setTypeColor: Color {
        switch setState.setType {
        case .working: return setState.isCompleted ? sessionColor : (isNextSetToLog ? Pulse.textPrimary : Pulse.textSecondary)
        case .warmup: return Pulse.nutrition
        case .dropSet: return Pulse.vitals
        case .amrap: return Pulse.ai
        }
    }

    private var showsWeight: Bool { vm.showsWeightField(for: exercise) }

    private var previousText: String? {
        guard let pw = previousWeight, let pr = previousReps else { return nil }
        if showsWeight {
            return "\(formatWeight(displayWeight(pw))) × \(pr)"
        }
        return "\(pr)"
    }

    /// True when there's a source to copy from — either the set above
    /// is completed, or there's previous session data for set 0.
    private var canRepeat: Bool {
        if setIndex > 0 {
            guard let state = vm.exerciseStates[exercise.id] else { return false }
            return state.sets[setIndex - 1].isCompleted
        }
        return vm.previousData(for: exercise) != nil
    }

    private var isPR: Bool {
        guard setState.isCompleted,
              showsWeight,
              setState.weightKg > 0,
              let pw = previousWeight else { return false }
        if exercise.loadProfile.isAssisted { return setState.weightKg < pw }
        let currentE1RM = LoadMath.e1RM(weight: setState.weightKg, reps: setState.reps)
        let prevE1RM = LoadMath.e1RM(weight: pw, reps: previousReps ?? 1)
        return currentE1RM > prevE1RM
    }

    /// True for the first not-yet-completed set of this exercise.
    private var isNextSetToLog: Bool {
        guard let state = vm.exerciseStates[exercise.id] else { return false }
        return state.sets.firstIndex(where: { !$0.isCompleted }) == setIndex
    }

    /// Current row = the one being logged during a live session.
    private var isFocused: Bool { vm.isSessionActive && !setState.isCompleted && isNextSetToLog }
    private var isUpcoming: Bool { vm.isSessionActive && !setState.isCompleted && !isNextSetToLog }

    /// One tap = one plate pair: 2.5 kg / 5 lb (1 kg / 2 lb per hand for dumbbells).
    private var stepKg: Double { WeightUnit.stepKg(useLbs: useLbs, perHand: exercise.isDualWeighted) }

    private var stepLabel: String {
        WeightUnit.text(WeightUnit.display(stepKg, useLbs: useLbs))
    }

    private func nudgeWeight(_ dir: Double) {
        let new = max(0, ((setState.weightKg + dir * stepKg) * 1000).rounded() / 1000)
        vm.updateWeight(exerciseId: exercise.id, setIndex: setIndex, weight: new)
        Haptics.light()
    }

    private func nudgeReps(_ dir: Int) {
        vm.updateReps(exerciseId: exercise.id, setIndex: setIndex, reps: max(0, setState.reps + dir))
        Haptics.light()
    }

    // MARK: Pieces

    private func fieldBackground() -> Color {
        if setState.isCompleted { return sessionColor.opacity(0.06) }
        return isFocused ? sessionColor.opacity(0.14) : Pulse.surfaceElevatedFallback
    }

    private func openPad() {
        padWeight = setState.weightKg
        padReps = setState.reps
        showPad = true
        Haptics.light()
    }

    private func valueField(_ text: String, badge: String? = nil, a11y: String) -> some View {
        Button(action: openPad) {
            HStack(spacing: 2) {
                Text(verbatim: text)
                    .font(.pulse(size: 17, weight: isFocused ? .bold : .semibold))
                    .monospacedDigit()
                    .foregroundColor(Pulse.textPrimary)
                    .minimumScaleFactor(0.7)
                    .lineLimit(1)
                if let badge {
                    Text(verbatim: badge)
                        .font(.pulse(size: 13, weight: .bold, design: .rounded))
                        .foregroundColor(Pulse.textSecondary)
                }
            }
            .frame(maxWidth: .infinity, minHeight: SetTableLayout.fieldHeight)
            .background(fieldBackground())
            .clipShape(RoundedRectangle(cornerRadius: 10))
            .overlay(
                RoundedRectangle(cornerRadius: 10)
                    .stroke(isFocused ? sessionColor.opacity(0.7) : Color.clear, lineWidth: 1.5)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(PulsePress())
        .accessibilityLabel(a11y)
        .accessibilityHint(Tr.t("Opens the number pad"))
    }

    private func toggleCheck() {
        withAnimation(.spring(response: 0.25)) {
            vm.toggleSet(exerciseId: exercise.id, setIndex: setIndex)
        }
        UIImpactFeedbackGenerator(
            style: setState.isCompleted ? .light : .medium
        ).impactOccurred()
        if !setState.isCompleted, !vm.skipsRestTimer(afterExerciseId: exercise.id) {
            let smartRest = RestTimerManager.smartRest(
                for: exercise,
                history: RestTimerManager.shared.restHistory[exercise.id],
                currentHR: LiveHRManager.shared.currentBPM,
                peakHR: RestTimerManager.shared.peakBPM,
                lastSetRPE: setState.rpe,
                lastSetWeightKg: setState.weightKg
            )
            RestTimerManager.shared.start(
                seconds: smartRest,
                exerciseName: exercise.name,
                sessionColor: sessionColor,
                profile: appState.profile,
                exerciseId: exercise.id,
                exerciseIsHeavy: RestReadinessEngine.isHeavy(exercise: exercise),
                lastSetRPE: setState.rpe
            )
            vm.pushWatchSnapshot()
        }
    }

    private var mainRow: some View {
        HStack(spacing: SetTableLayout.gap) {

            // Set number — tap to cycle type (working / warm-up / drop / AMRAP);
            // the same choice is also offered, labelled, in the More sheet.
            Button {
                vm.cycleSetType(exerciseId: exercise.id, setIndex: setIndex)
                Haptics.light()
            } label: {
                Text(setTypeLabel)
                    .font(.pulse(size: setState.setType == .working ? 16 : 13, weight: .bold))
                    .monospacedDigit()
                    .foregroundColor(setTypeColor)
                    .minimumScaleFactor(0.7)
                    .frame(width: SetTableLayout.setCol, height: SetTableLayout.fieldHeight)
                    .contentShape(Rectangle())
            }
            .buttonStyle(PulsePress())
            .accessibilityLabel(Tr.f("Set %d, %@", setState.setNumber, setTypeName))
            .accessibilityHint(Tr.t("Double tap to change set type"))

            // Previous column — small, muted; tap to copy last time's numbers in.
            if showsPrev {
            Group {
                if let prevText = previousText {
                    Button {
                        if let pw = previousWeight { vm.updateWeight(exerciseId: exercise.id, setIndex: setIndex, weight: pw) }
                        if let pr = previousReps { vm.updateReps(exerciseId: exercise.id, setIndex: setIndex, reps: pr) }
                        Haptics.light()
                    } label: {
                        Text(verbatim: prevText)
                            .font(.pulse(.caption))
                            .monospacedDigit()
                            .foregroundColor(Pulse.textSecondary)
                            .minimumScaleFactor(0.85)
                            .lineLimit(1)
                            .frame(width: SetTableLayout.prev, height: SetTableLayout.fieldHeight)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(PulsePress())
                    .accessibilityLabel(Tr.f("Last time %@. Double tap to use it", prevText))
                } else {
                    Text("—")
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.textSecondary)
                        .frame(width: SetTableLayout.prev, height: SetTableLayout.fieldHeight)
                        .accessibilityHidden(true)
                }
            }
            }

            if showsWeight {
                valueField(
                    formatWeight(displayWeight(setState.weightKg)),
                    badge: exercise.isDualWeighted ? "×2" : nil,
                    a11y: Tr.f("Weight %@ %@", formatWeight(displayWeight(setState.weightKg)), WeightUnit.label(useLbs))
                )
            }
            valueField(
                "\(setState.reps)",
                a11y: Tr.f(exercise.measurement == .timed ? "Duration %d seconds" : "Reps %d", setState.reps)
            )

            // Done check — the ONLY trailing control, so every row has equal width.
            Button(action: toggleCheck) {
                Image(systemName: setState.isCompleted ? "checkmark.circle.fill" : "circle")
                    .font(.pulse(size: 24, weight: .medium))
                    .foregroundColor(setState.isCompleted ? sessionColor : (isFocused ? sessionColor : Pulse.textTertiary))
                    .frame(width: SetTableLayout.check, height: SetTableLayout.check)
                    .contentShape(Rectangle())
            }
            .buttonStyle(PulsePress())
            .accessibilityLabel(setState.isCompleted ? Tr.f("Undo set %d", setState.setNumber) : Tr.f("Mark set %d done", setState.setNumber))
        }
        .opacity(1)
    }

    /// Compact −/+ pairs sitting directly under the focused row's own columns
    /// (same widths as the table), so they read as part of those fields and don't
    /// change the row's width. Weight steps by a plate pair; reps by 1.
    private var stepStrip: some View {
        HStack(spacing: SetTableLayout.gap) {
            Group {
                if canRepeat {
                    Button {
                        withAnimation(.spring(response: 0.25)) {
                            vm.repeatAndComplete(
                                exerciseId: exercise.id,
                                setIndex: setIndex,
                                exercise: exercise,
                                sessionColor: sessionColor,
                                profile: appState.profile
                            )
                        }
                        Haptics.medium()
                        vm.pushWatchSnapshot()
                    } label: {
                        Text("Same ✓")
                            .font(.pulse(size: 17, weight: .bold))
                            .foregroundColor(Pulse.text(on: sessionColor))
                            .minimumScaleFactor(0.7)
                            .lineLimit(1)
                            .frame(width: showsPrev ? SetTableLayout.leadingSlot : SetTableLayout.setCol, height: 48)
                            .background(sessionColor.opacity(0.10))
                            .clipShape(Capsule())
                            .contentShape(Capsule())
                    }
                    .buttonStyle(PulsePress())
                    .accessibilityLabel("Repeat and complete")
                } else {
                    Color.clear.frame(width: showsPrev ? SetTableLayout.leadingSlot : SetTableLayout.setCol, height: 1)
                }
            }
            if showsWeight {
                stepPair(minus: "−\(stepLabel)", plus: "+\(stepLabel)",
                         minusLabel: Tr.f("Decrease weight by %@", stepLabel),
                         plusLabel: Tr.f("Increase weight by %@", stepLabel),
                         onMinus: { nudgeWeight(-1) }, onPlus: { nudgeWeight(1) })
            }
            stepPair(minus: "−1", plus: "+1",
                     minusLabel: Tr.t("Decrease reps by 1"),
                     plusLabel: Tr.t("Increase reps by 1"),
                     onMinus: { nudgeReps(-1) }, onPlus: { nudgeReps(1) })
            Color.clear.frame(width: SetTableLayout.check, height: 1)
        }
        .padding(.bottom, 4)
    }

    private func stepPair(minus: String, plus: String, minusLabel: String, plusLabel: String,
                          onMinus: @escaping () -> Void, onPlus: @escaping () -> Void) -> some View {
        HStack(spacing: 0) {
            stepButton(minus, a11y: minusLabel, action: onMinus)
            Rectangle().fill(Pulse.ink.opacity(0.08)).frame(width: 1, height: 18)
            stepButton(plus, a11y: plusLabel, action: onPlus)
        }
        .background(sessionColor.opacity(0.10))
        .clipShape(Capsule())
        .frame(maxWidth: .infinity)
    }

    private func stepButton(_ title: String, a11y: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(verbatim: title)
                .font(.pulse(size: 17, weight: .semibold))
                .monospacedDigit()
                .foregroundColor(Pulse.text(on: sessionColor))
                .minimumScaleFactor(0.7)
                .lineLimit(1)
                .frame(maxWidth: .infinity, minHeight: 48)
                .contentShape(Rectangle())
        }
        .buttonStyle(PulsePress())
        .accessibilityLabel(a11y)
    }

    private var rowBackgroundFill: Color {
        if setState.isCompleted { return sessionColor.opacity(0.05) }
        if isFocused { return sessionColor.opacity(0.07) }
        switch setState.setType {
        case .warmup: return Pulse.nutrition.opacity(0.05)
        case .dropSet: return Pulse.vitals.opacity(0.05)
        case .amrap: return Pulse.ai.opacity(0.05)
        case .working: return Color.clear
        }
    }

    var body: some View {
        VStack(spacing: 2) {
            mainRow

            // Inline quick-adjust for the set you're about to log.
            if isFocused {
                stepStrip
            }

            // PR + estimated 1RM + HR on one line, RPE on its own row below.
            if setState.isCompleted {
                HStack(spacing: 8) {
                    if isPR {
                        HStack(spacing: 2) {
                            Image(systemName: "arrow.up").font(.pulse(size: 13, weight: .black))
                            Text("PR").font(.pulse(size: 13, weight: .black))
                        }
                        .foregroundColor(Pulse.onFill)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Pulse.positive)
                            .clipShape(Capsule())
                    }
                    if let est = SetStatText.estimatedOneRM(weightKg: setState.weightKg, reps: setState.reps, showsWeight: showsWeight, useLbs: useLbs) {
                        Text(verbatim: est)
                            .font(.pulse(.caption))
                            .foregroundColor(Pulse.textSecondary)
                    }
                    if let hr = SetStatText.heartRateLine(peak: setState.peakHR, avg: setState.avgHR) {
                        Text(verbatim: hr)
                            .font(.pulse(.caption))
                            .foregroundColor(Pulse.textSecondary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                    Spacer(minLength: 0)
                }
                .padding(.leading, SetTableLayout.setCol + SetTableLayout.gap)
                .padding(.bottom, 2)

                if !vm.isSimpleMode {
                    RPEChipSelector(
                        rpe: Binding(
                            get: { setState.rpe },
                            set: { vm.updateRPE(exerciseId: exercise.id, setIndex: setIndex, rpe: $0) }
                        )
                    )
                    .padding(.leading, SetTableLayout.setCol + SetTableLayout.gap)
                    .padding(.bottom, 2)
                }

                if let effort = vm.effortCheck(exerciseId: exercise.id, setIndex: setIndex) {
                    HStack {
                        SetEffortChip(result: effort, exerciseName: exercise.name)
                        Spacer(minLength: 0)
                    }
                    .padding(.leading, SetTableLayout.setCol + SetTableLayout.gap)
                    .padding(.bottom, 2)
                }
            }
        }
        .padding(.vertical, 2)
        .background(
            ZStack(alignment: .leading) {
                // Swipe-to-complete reveal layer
                if vm.isSessionActive && !setState.isCompleted && swipeOffset > 0 {
                    Pulse.positive
                    HStack(spacing: 6) {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.pulse(size: 14, weight: .bold))
                        Text("Done")
                            .font(.pulse(size: 13, weight: .bold))
                    }
                    .foregroundColor(Pulse.onFill)
                    .padding(.leading, 12)
                }

                Rectangle()
                    .fill(rowBackgroundFill)
                    .offset(x: swipeOffset)
            }
        )
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .offset(x: swipeOffset)
        .animation(.spring(response: 0.3), value: isFocused)
        .gesture(
            vm.isSessionActive && !setState.isCompleted
            ? DragGesture(minimumDistance: 20)
                .onChanged { value in
                    if value.translation.width > 0 {
                        swipeOffset = min(value.translation.width, 100)
                    }
                }
                .onEnded { value in
                    if value.translation.width > 80 {
                        // Complete the set via swipe
                        withAnimation(.spring(response: 0.25)) {
                            swipeOffset = 0
                            vm.toggleSet(exerciseId: exercise.id, setIndex: setIndex)
                        }
                        Haptics.medium()
                        if !vm.skipsRestTimer(afterExerciseId: exercise.id) {
                            RestTimerManager.shared.start(
                                seconds: RestTimerManager.defaultRest(for: exercise),
                                exerciseName: exercise.name,
                                sessionColor: sessionColor,
                                profile: appState.profile,
                                exerciseId: exercise.id,
                                exerciseIsHeavy: RestReadinessEngine.isHeavy(exercise: exercise)
                            )
                            vm.pushWatchSnapshot()
                        }
                    } else {
                        withAnimation(.spring(response: 0.3)) {
                            swipeOffset = 0
                        }
                    }
                }
            : nil
        )
        // Long-press a row to remove it (the old per-row ✕ widened every row).
        .contextMenu {
            if (vm.exerciseStates[exercise.id]?.sets.count ?? 0) > 1 {
                Button(role: .destructive) {
                    withAnimation(.spring(response: 0.25)) {
                        vm.removeSet(from: exercise.id, setIndex: setIndex)
                    }
                    Haptics.light()
                } label: {
                    Label("Remove set", systemImage: "trash")
                }
            }
        }
        .sheet(isPresented: $showPad, onDismiss: {
            vm.updateWeight(exerciseId: exercise.id, setIndex: setIndex, weight: padWeight)
            vm.updateReps(exerciseId: exercise.id, setIndex: setIndex, reps: padReps)
        }) {
            NumberPadSheet(
                isPresented: $showPad,
                weight: $padWeight,
                reps: $padReps,
                setNumber: setState.setNumber,
                totalSets: exercise.sets,
                exerciseName: exercise.name,
                sessionColor: sessionColor,
                measurement: exercise.measurement,
                previousWeight: previousWeight,
                previousReps: previousReps,
                onComplete: {
                    vm.updateWeight(exerciseId: exercise.id, setIndex: setIndex, weight: padWeight)
                    vm.updateReps(exerciseId: exercise.id, setIndex: setIndex, reps: padReps)
                    withAnimation(.spring(response: 0.25)) {
                        if !setState.isCompleted {
                            vm.toggleSet(exerciseId: exercise.id, setIndex: setIndex)
                            if !vm.skipsRestTimer(afterExerciseId: exercise.id) {
                                RestTimerManager.shared.start(
                                    seconds: RestTimerManager.defaultRest(for: exercise),
                                    exerciseName: exercise.name,
                                    sessionColor: sessionColor,
                                    profile: appState.profile,
                                    exerciseId: exercise.id,
                                    exerciseIsHeavy: RestReadinessEngine.isHeavy(exercise: exercise)
                                )
                                vm.pushWatchSnapshot()
                            }
                        }
                    }
                }
            )
        }
    }

    private func formatWeight(_ value: Double) -> String { WeightUnit.text(value) }
}

// MARK: - Live set stats text (shared by the live rows and the table rows)

enum SetStatText {
    /// Epley estimate (Epley, 1985), shown only for 2-12 rep sets with a load.
    static func estimatedOneRM(weightKg: Double, reps: Int, showsWeight: Bool, useLbs: Bool) -> String? {
        guard showsWeight, weightKg > 0, reps > 1, reps <= 12 else { return nil }
        let rm = LoadMath.e1RM(weight: weightKg, reps: reps)
        let shown = WeightUnit.display(rm, useLbs: useLbs)
        return Tr.f("Est. 1RM %@", "\(String(format: "%.0f", shown)) \(WeightUnit.label(useLbs))")
    }

    /// ONE labelled line: "♥ 144 peak · 112 avg bpm" (it used to wrap into "14 / 4", "avg / 112").
    static func heartRateLine(peak: Int?, avg: Int?) -> String? {
        switch (peak, avg) {
        case let (p?, a?): return Tr.f("♥ %1$d peak · %2$d avg bpm", p, a)
        case let (p?, nil): return Tr.f("♥ %d peak bpm", p)
        case let (nil, a?): return Tr.f("♥ %d avg bpm", a)
        default: return nil
        }
    }
}

// MARK: - Live set view (one set during a session)
//
//   completed -> one collapsed line ("15 kg × 12"), tap to edit, check to un-log
//   current   -> the hero: two big steppers (weight, reps), number tappable to type
//   upcoming  -> one dim line, tap to edit in advance
// The Log button lives in the bottom dock; "Same ✓" and swipe-right stay on the hero.

struct LiveSetView: View {
    @Environment(AppState.self) private var appState
    var vm: TrainViewModel
    var exercise: ExerciseDefinition
    var setIndex: Int
    var setState: TrainViewModel.SetState
    var sessionColor: Color
    var isCurrent: Bool
    var isLastCompleted: Bool
    /// Why today's number is what it is (shown behind the (i)).
    var reason: String?
    /// Dec 30: done and upcoming sets as table rows (SET · KEÇƏN · KQ · TƏKRAR · ✓).
    var table: Bool = false

    @State private var showPad = false
    @State private var padWeight: Double = 0
    @State private var padReps: Int = 0
    @State private var padRepsRight: Int = 0
    @State private var showWhy = false
    @State private var rpeOpen = false
    @State private var showHistory = false

    private var useLbs: Bool { appState.profile.prefersLbs }
    private var showsWeight: Bool { vm.showsWeightField(for: exercise) }
    private var unit: String { WeightUnit.label(useLbs) }
    private func displayWeight(_ kg: Double) -> Double { WeightUnit.display(kg, useLbs: useLbs) }
    private var valueText: String {
        LiveFormat.setValue(weightKg: setState.weightKg, reps: setState.reps, repsRight: setState.repsRight,
                            exercise: exercise, vm: vm, useLbs: useLbs)
    }
    private var isOneSided: Bool { exercise.isUnilateral }
    /// One-sided: the side the next Log belongs to (nil for two-sided work or a finished set).
    private var activeSide: BodySide? { vm.currentSide(exerciseId: exercise.id, setIndex: setIndex) }
    /// Reps shown in the big stepper: the active side for one-sided work, else plain reps.
    private var activeReps: Int {
        guard isOneSided, let side = activeSide else { return setState.reps }
        return side == .left ? setState.reps : setState.repsRight
    }
    /// Left and right reps with the weaker side used for records and the 1RM estimate.
    private var recordReps: Int {
        isOneSided ? UnilateralFlow.progressionReps(left: setState.reps, right: setState.repsRight) : setState.reps
    }
    private var isAssistedLift: Bool { exercise.loadProfile.isAssisted }
    private var previous: TrainViewModel.PreviousExerciseData? { vm.previousData(for: exercise) }

    // One tap = one plate pair: 2.5 kg / 5 lb (1 kg / 2 lb per hand for dumbbells).
    private var stepKg: Double { WeightUnit.stepKg(useLbs: useLbs, perHand: exercise.isDualWeighted) }
    private var stepLabel: String {
        WeightUnit.text(WeightUnit.display(stepKg, useLbs: useLbs))
    }
    private func nudgeWeight(_ dir: Double) {
        let new = max(0, ((setState.weightKg + dir * stepKg) * 1000).rounded() / 1000)
        vm.updateWeight(exerciseId: exercise.id, setIndex: setIndex, weight: new)
        Haptics.light()
    }
    private func nudgeReps(_ dir: Int) {
        guard isOneSided, let side = activeSide else {
            vm.updateReps(exerciseId: exercise.id, setIndex: setIndex, reps: max(0, setState.reps + dir))
            Haptics.light()
            return
        }
        let old = side == .left ? setState.reps : setState.repsRight
        let other = side == .left ? setState.repsRight : setState.reps
        let new = max(0, old + dir)
        func write(_ s: BodySide, _ v: Int) {
            if s == .left { vm.updateReps(exerciseId: exercise.id, setIndex: setIndex, reps: v) }
            else { vm.updateRepsRight(exerciseId: exercise.id, setIndex: setIndex, reps: v) }
        }
        write(side, new)
        // Both sides still on the same target and nothing logged yet: the other side follows.
        if setState.sidesDone == 0, other == old { write(side.other, new) }
        Haptics.light()
    }

    private var setTag: String? {
        switch setState.setType {
        case .working: return nil
        case .warmup: return "W"
        case .dropSet: return "D"
        case .amrap: return "MAX"
        }
    }

    private func openPad() {
        padWeight = setState.weightKg
        padReps = setState.reps
        padRepsRight = setState.repsRight
        showPad = true
        Haptics.light()
    }

    private var canRepeat: Bool {
        if setIndex > 0 { return vm.exerciseStates[exercise.id]?.sets[setIndex - 1].isCompleted ?? false }
        return previous != nil
    }

    private var rpeLabel: String? {
        switch setState.rpe {
        case 0: return nil
        case ...7: return Tr.t("Easy")
        case 8: return Tr.t("Solid")
        case 9: return Tr.t("Hard")
        default: return Tr.t("Max")
        }
    }

    var body: some View {
        Group {
            if setState.isCompleted { if table { doneTableRow } else { doneRow } }
            else if isCurrent { hero }
            else { if table { upcomingTableRow } else { upcomingRow } }
        }
        .contextMenu {
            if setState.isCompleted && !vm.isSimpleMode {
                Button { rpeOpen.toggle() } label: { Label("Rate effort", systemImage: "gauge.with.needle") }
            }
            if (vm.exerciseStates[exercise.id]?.sets.count ?? 0) > 1 {
                Button(role: .destructive) {
                    withAnimation(.spring(response: 0.25)) { vm.removeSet(from: exercise.id, setIndex: setIndex) }
                    Haptics.light()
                } label: { Label("Remove set", systemImage: "trash") }
            }
        }
        .sheet(isPresented: $showPad, onDismiss: {
            vm.updateWeight(exerciseId: exercise.id, setIndex: setIndex, weight: padWeight)
            vm.updateReps(exerciseId: exercise.id, setIndex: setIndex, reps: padReps)
            if isOneSided { vm.updateRepsRight(exerciseId: exercise.id, setIndex: setIndex, reps: padRepsRight) }
        }) {
            NumberPadSheet(
                isPresented: $showPad,
                weight: $padWeight,
                reps: $padReps,
                repsRight: isOneSided ? $padRepsRight : nil,
                setNumber: setState.setNumber,
                totalSets: exercise.sets,
                exerciseName: exercise.name,
                sessionColor: sessionColor,
                measurement: exercise.measurement,
                loadProfile: exercise.loadProfile,
                previousWeight: previous?.rawWeightKg,
                previousReps: previous?.reps,
                onComplete: {
                    vm.updateWeight(exerciseId: exercise.id, setIndex: setIndex, weight: padWeight)
                    vm.updateReps(exerciseId: exercise.id, setIndex: setIndex, reps: padReps)
                    if isOneSided { vm.updateRepsRight(exerciseId: exercise.id, setIndex: setIndex, reps: padRepsRight) }
                    if !setState.isCompleted {
                        // The pad holds BOTH sides, so Log Set finishes the whole set.
                        vm.logSetWithRest(exerciseId: exercise.id, setIndex: setIndex, exercise: exercise,
                                          color: sessionColor, profile: appState.profile, bothSides: true)
                    }
                }
            )
        }
    }

    // MARK: Completed: one collapsed line

    private var isPR: Bool {
        guard showsWeight, setState.isCompleted, !setState.isWarmup, setState.weightKg > 0,
              let pw = previous?.rawWeightKg, pw > 0 else { return false }
        // Assisted lifts: LESS help is the record. Others: a higher estimated max.
        // One-sided sets compare the weaker side.
        return LoadMath.isPR(weight: setState.weightKg, reps: recordReps,
                             prevWeight: pw, prevReps: previous?.reps ?? 1, assisted: isAssistedLift)
    }

    private var doneRow: some View {
        VStack(spacing: 2) {
            HStack(spacing: 0) {
                Button {
                    withAnimation(.spring(response: 0.25)) { vm.toggleSet(exerciseId: exercise.id, setIndex: setIndex) }
                    Haptics.light()
                } label: {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.pulse(size: 22, weight: .medium))
                        .foregroundColor(sessionColor)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(PulsePress())
                .accessibilityLabel(Tr.f("Undo set %d", setState.setNumber))

                Button(action: openPad) {
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            if let tag = setTag {
                                Text(verbatim: tag)
                                    .font(.pulse(size: 13, weight: .bold))
                                    .foregroundColor(Pulse.textSecondary)
                            }
                            Text(verbatim: valueText)
                                .font(.pulse(size: 17, weight: .semibold, design: .rounded))
                                .monospacedDigit()
                                .foregroundColor(Pulse.textPrimary)
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                            if isPR {
                                HStack(spacing: 2) {
                                    Image(systemName: "arrow.up").font(.pulse(size: 13, weight: .black))
                                    Text("PR").font(.pulse(size: 13, weight: .black))
                                }
                                .foregroundColor(Pulse.onFill)
                                    .padding(.horizontal, 6).padding(.vertical, 2)
                                    .background(Pulse.positive)
                                    .clipShape(Capsule())
                            }
                            if let label = rpeLabel {
                                Text(verbatim: label)
                                    .font(.pulse(.caption))
                                    .foregroundColor(Pulse.textTertiary)
                            }
                            Spacer(minLength: 4)
                            if isLastCompleted || rpeOpen, let est = SetStatText.estimatedOneRM(weightKg: setState.weightKg, reps: recordReps, showsWeight: showsWeight && !isAssistedLift, useLbs: useLbs) {
                                Text(verbatim: est)
                                    .font(.pulse(.caption))
                                    .foregroundColor(Pulse.textSecondary)
                                    .lineLimit(1)
                            }
                        }
                        if isLastCompleted || rpeOpen, let hr = SetStatText.heartRateLine(peak: setState.peakHR, avg: setState.avgHR) {
                            Text(verbatim: hr)
                                .font(.pulse(.caption))
                                .foregroundColor(Pulse.textSecondary)
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .frame(minHeight: 44)
                    .padding(.trailing, 8)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityHint(Tr.t("Opens the number pad"))
            }
            .background(sessionColor.opacity(0.06))
            .clipShape(RoundedRectangle(cornerRadius: 12))

            // Optional effort row, only after logging, only for the newest set (or on request).
            if !vm.isSimpleMode, isLastCompleted || rpeOpen {
                RPEChipSelector(
                    rpe: Binding(
                        get: { setState.rpe },
                        set: { vm.updateRPE(exerciseId: exercise.id, setIndex: setIndex, rpe: $0) }
                    )
                )
                .padding(.horizontal, 6)
                .padding(.bottom, 4)
            }

            if let effort = vm.effortCheck(exerciseId: exercise.id, setIndex: setIndex) {
                HStack {
                    SetEffortChip(result: effort, exerciseName: exercise.name)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 6)
            }
        }
    }

    // MARK: Upcoming: one dim line

    private var upcomingRow: some View {
        Button(action: openPad) {
            HStack(spacing: 10) {
                Text(verbatim: setTag ?? "\(setState.setNumber)")
                    .font(.pulse(size: 13, weight: .bold))
                    .foregroundColor(Pulse.textSecondary)
                    .frame(width: 28)
                Text(verbatim: valueText)
                    .font(.pulse(size: 15, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .foregroundColor(Pulse.textSecondary)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 8)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityHint(Tr.t("Opens the number pad"))
    }

    // MARK: Current: the hero

    private var lastTimeLine: String? {
        let fmtPrev: (Double, Int, Int) -> String = { kg, reps, right in
            LiveFormat.setValue(weightKg: kg, reps: reps, repsRight: right, exercise: exercise, vm: vm, useLbs: useLbs)
        }
        // Set 2+: say so plainly when this set simply copies the one above.
        if setIndex > 0, let above = vm.exerciseStates[exercise.id]?.sets[setIndex - 1], above.isCompleted,
           abs(above.weightKg - setState.weightKg) < 0.001, above.reps == setState.reps,
           above.repsRight == setState.repsRight {
            return Tr.f("Same as set %d: %@", setIndex, fmtPrev(above.weightKg, above.reps, above.repsRight))
        }
        if let prev = previous, prev.rawWeightKg > 0 || prev.reps > 0 {
            return Tr.f("Last time: %@", fmtPrev(prev.rawWeightKg, prev.reps, prev.repsRight))
        }
        return showsWeight ? Tr.t("First time: start light and find your working weight") : nil
    }

    // MARK: One side at a time (left / right chips)

    private var weightCaption: String {
        var parts = [unit]
        if let hint = LoadHintText.short(for: exercise.loadProfile, cable: ExerciseSetupStore.pulley(for: exercise.name)) {
            parts.append(hint)
        }
        parts.append("±\(stepLabel)")
        return parts.joined(separator: " · ")
    }

    private func sideIsDone(_ side: BodySide) -> Bool {
        guard let st = vm.exerciseStates[exercise.id] else { return false }
        return setState.sidesDone >= 1 && side == st.firstSide
    }

    private func tapSide(_ side: BodySide) {
        guard let st = vm.exerciseStates[exercise.id] else { return }
        if setState.sidesDone == 0, side != st.firstSide {
            vm.setFirstSide(exerciseId: exercise.id, side: side)      // start with this side instead
        } else if setState.sidesDone == 1, side == st.firstSide {
            vm.undoFirstSide(exerciseId: exercise.id, setIndex: setIndex)   // first side was a mistake
        }
        Haptics.light()
    }

    private func sideChip(_ side: BodySide) -> some View {
        let reps = side == .left ? setState.reps : setState.repsRight
        let done = sideIsDone(side)
        let active = activeSide == side
        let icon = done ? "checkmark.circle.fill" : (active ? "circle.inset.filled" : "circle")
        return Button { tapSide(side) } label: {
            HStack(spacing: 6) {
                Image(systemName: icon).font(.pulse(size: 15, weight: .bold))
                Text(verbatim: "\(vm.sideName(side)) · \(reps)")
                    .font(.pulse(size: 15, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .foregroundColor(active || done ? Pulse.textPrimary : Pulse.textSecondary)
            .frame(maxWidth: .infinity, minHeight: 44)
            .background(active ? sessionColor.opacity(0.24) : sessionColor.opacity(0.08))
            .clipShape(Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(PulsePress())
        .accessibilityLabel(Tr.f("%@ side, %lld reps", vm.sideName(side), reps))
        .accessibilityValue(done ? Tr.t("Done") : (active ? Tr.t("Next") : ""))
    }

    private var repsCaption: String {
        let unitWord = exercise.measurement == .timed ? Tr.t("SEC").lowercased() : Tr.t("reps")
        if isOneSided, let side = activeSide { return "\(vm.sideName(side)) · \(unitWord) · ±1" }
        return "\(unitWord) · ±1"
    }

    private var sideChips: some View {
        HStack(spacing: 8) {
            sideChip(.left)
            sideChip(.right)
        }
    }

    private func circleButton(_ icon: String, a11y: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.pulse(size: 22, weight: .bold))
                .foregroundColor(sessionColor)
                .frame(width: 56, height: 56)
                .background(sessionColor.opacity(0.16))
                .clipShape(Circle())
                .contentShape(Circle())
        }
        .buttonStyle(PulsePress())
        .accessibilityLabel(a11y)
    }

    private func bigStepper(value: String, caption: String, minusLabel: String, plusLabel: String,
                            onMinus: @escaping () -> Void, onPlus: @escaping () -> Void) -> some View {
        HStack(spacing: 10) {
            circleButton("minus", a11y: minusLabel, action: onMinus)
            Button(action: openPad) {
                VStack(spacing: 0) {
                    Text(verbatim: value)
                        .font(.pulse(size: 40, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundColor(Pulse.textPrimary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                    Text(verbatim: caption)
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.textTertiary)
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity, minHeight: 56)
                .contentShape(Rectangle())
            }
            .buttonStyle(PulsePress())
            .accessibilityHint(Tr.t("Opens the number pad"))
            circleButton("plus", a11y: plusLabel, action: onPlus)
        }
    }

    private var hero: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                // Backlog H 2A: small looping 3D of the move; tap to make it big.
                Exercise3DMini(name: exercise.name, size: 48)
                Text(verbatim: Tr.f(exercise.measurement == .timed ? "Aim %@ s" : "Aim %@ reps", exercise.repRange.display))
                    .font(.pulse(.caption))
                    .foregroundColor(Pulse.textTertiary)
                Spacer(minLength: 4)
                if canRepeat {
                    Button {
                        withAnimation(.spring(response: 0.25)) {
                            vm.repeatAndComplete(exerciseId: exercise.id, setIndex: setIndex, exercise: exercise,
                                                 sessionColor: sessionColor, profile: appState.profile)
                        }
                        Haptics.medium()
                        vm.pushWatchSnapshot()
                    } label: {
                        Text("Same ✓")
                            .font(.pulse(size: 13, weight: .bold))
                            .foregroundColor(sessionColor)
                            .padding(.horizontal, 14)
                            .frame(minHeight: 44)
                            .background(sessionColor.opacity(0.10))
                            .clipShape(Capsule())
                            .contentShape(Capsule())
                    }
                    .buttonStyle(PulsePress())
                    .accessibilityLabel("Repeat and complete")
                }
            }

            if isOneSided { sideChips }

            if showsWeight {
                bigStepper(
                    value: LiveFormat.number(displayWeight(setState.weightKg)),
                    caption: weightCaption,
                    minusLabel: Tr.f("Decrease weight by %@", stepLabel),
                    plusLabel: Tr.f("Increase weight by %@", stepLabel),
                    onMinus: { nudgeWeight(-1) }, onPlus: { nudgeWeight(1) })
            }
            bigStepper(
                value: "\(activeReps)",
                caption: repsCaption,
                minusLabel: Tr.t("Decrease reps by 1"),
                plusLabel: Tr.t("Increase reps by 1"),
                onMinus: { nudgeReps(-1) }, onPlus: { nudgeReps(1) })

            if let line = lastTimeLine {
                HStack(spacing: 4) {
                    if (previous?.incrementKg ?? 0) > 0 {
                        Image(systemName: "arrow.up.right")
                            .font(.pulse(size: 13, weight: .black))
                            .foregroundColor(Pulse.positive)
                            .accessibilityHidden(true)
                    }
                    Button { showHistory = true; Haptics.light() } label: {
                        HStack(spacing: 4) {
                            Text(verbatim: line)
                                .multilineTextAlignment(.leading)
                                .lineLimit(2)
                                .fixedSize(horizontal: false, vertical: true)
                            Image(systemName: "chevron.right").font(.pulse(size: 13, weight: .bold))
                        }
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.textSecondary)
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint("Shows earlier sessions")
                    if reason != nil {
                        Button { showWhy = true; Haptics.light() } label: {
                            Image(systemName: "info.circle")
                                .font(.pulse(.bodySm))
                                .foregroundColor(Pulse.textTertiary)
                                .frame(width: 44, height: 44)
                                .contentShape(Rectangle())
                        }
                        .accessibilityLabel("Why this weight?")
                        .sheet(isPresented: $showWhy) {
                            NavigationStack {
                                ScrollView {
                                    Text(verbatim: reason ?? "")
                                        .font(.pulse(.bodySm))
                                        .padding(20)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                }
                                .navigationTitle(Tr.t("Why this weight?"))
                                .navigationBarTitleDisplayMode(.inline)
                                .toolbar {
                                    ToolbarItem(placement: .topBarTrailing) {
                                        Button(Tr.t("Close")) { showWhy = false }
                                    }
                                }
                            }
                            .presentationDetents([.medium])
                        }
                    }
                    Spacer(minLength: 0)
                }
            }
        }
        .padding(14)
        .background(sessionColor.opacity(0.08))
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(sessionColor.opacity(0.35), lineWidth: 1)
        )
        .sheet(isPresented: $showHistory) {
            ExerciseHistorySheet(exerciseName: exercise.name, useLbs: useLbs)
        }
        // Swipe right to log (kept from the old row); the dock's Log button is the main path.
        .simultaneousGesture(
            DragGesture(minimumDistance: 30)
                .onEnded { value in
                    if value.translation.width > 100, abs(value.translation.height) < 30 {
                        vm.logSetWithRest(exerciseId: exercise.id, setIndex: setIndex, exercise: exercise,
                                          color: sessionColor, profile: appState.profile)
                    }
                }
        )
    }
}

// MARK: - More sheet (every secondary option for one exercise)
//
// Cable setup, set type, set tools, note, superset, reorder, swap, how-to guide.
// Nothing here is new: each row calls the same view-model action the old inline
// controls did. Opened from the footer "More" chip or the ellipsis menu.

struct ExerciseMoreSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(AppState.self) private var appState
    var vm: TrainViewModel
    var exercise: ExerciseDefinition
    var sessionColor: Color
    var exerciseNumber: Int
    var totalExercises: Int

    @State private var showGuide = false
    @State private var showInfo = false

    private var state: TrainViewModel.ExerciseState? { vm.exerciseStates[exercise.id] }
    private var nextIndex: Int? { state?.sets.firstIndex { !$0.isCompleted } }

    private func card<C: View>(_ title: LocalizedStringKey, @ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.pulse(size: 13, weight: .bold))
                .tracking(0.6)
                .foregroundColor(Pulse.textTertiary)
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(Pulse.surfaceFallback)
        .clipShape(RoundedRectangle(cornerRadius: 14))
    }

    private func actionRow(_ title: LocalizedStringKey, icon: String, tint: Color? = nil, action: @escaping () -> Void) -> some View {
        Button {
            action()
            Haptics.light()
        } label: {
            HStack(spacing: 10) {
                Image(systemName: icon)
                    .font(.pulse(size: 14, weight: .semibold))
                    .frame(width: 24)
                Text(title)
                    .font(.pulse(.bodySm))
                Spacer(minLength: 0)
            }
            .foregroundColor(tint ?? Pulse.textPrimary)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(PulsePress())
    }

    /// Cycles the set's type until it equals `target` (cycleSetType is the only
    /// existing view-model API; this adds no new logic).
    private func setNextSetType(_ target: TrainViewModel.SetType) {
        guard let idx = nextIndex else { return }
        for _ in 0..<4 {
            guard let sets = vm.exerciseStates[exercise.id]?.sets, sets.indices.contains(idx) else { break }   // Jan 2 crash sweep
            if sets[idx].setType == target { break }
            vm.cycleSetType(exerciseId: exercise.id, setIndex: idx)
        }
        Haptics.light()
    }

    private func typeChip(_ title: LocalizedStringKey, _ type: TrainViewModel.SetType, color: Color) -> some View {
        let selected = nextIndex.flatMap { state?.sets[$0].setType } == type
        return Button { setNextSetType(type) } label: {
            Text(title)
                .font(.pulse(size: 13, weight: selected ? .bold : .semibold))
                .foregroundColor(selected ? Pulse.onFill : Pulse.text(on: color))
                .minimumScaleFactor(0.7)
                .lineLimit(1)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(selected ? color : color.opacity(0.12))
                .clipShape(RoundedRectangle(cornerRadius: 10))
        }
        .buttonStyle(PulsePress())
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    /// How this exercise is loaded: one side at a time, which side first, cable pulley, extra weight.
    @ViewBuilder
    private var loadSetupCard: some View {
        let profile = exercise.loadProfile
        let name = exercise.name
        let showPulley = profile.equipment == .cable
        let showAdds = profile.equipment == .bodyweight && !profile.isAssisted
        card("HOW YOU LOAD IT") {
            if let line = LoadHintText.sentence(for: profile,
                                                cable: ExerciseSetupStore.pulley(for: name),
                                                useLbs: appState.profile.prefersLbs) {
                Text(verbatim: line)
                    .font(.pulse(.caption))
                    .foregroundColor(Pulse.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Toggle("One side at a time", isOn: Binding(
                get: { ExerciseSetupStore.isUnilateral(name: name) },
                set: { vm.setUnilateral(exerciseId: exercise.id, on: $0) }
            ))
            .font(.pulse(.bodySm))
            .frame(minHeight: 44)
            if ExerciseSetupStore.isUnilateral(name: name) {
                HStack(spacing: 8) {
                    ForEach([BodySide.left, BodySide.right], id: \.rawValue) { side in
                        let selected = ExerciseSetupStore.firstSide(for: name) == side
                        Button {
                            vm.setFirstSide(exerciseId: exercise.id, side: side)
                            Haptics.light()
                        } label: {
                            Text(verbatim: Tr.f("Start with %@", Tr.t(side == .left ? "Left side" : "Right side")))
                                .font(.pulse(size: 13, weight: selected ? .bold : .semibold))
                                .foregroundColor(selected ? Pulse.onFill : Pulse.text(on: sessionColor))
                                .minimumScaleFactor(0.7)
                                .lineLimit(1)
                                .frame(maxWidth: .infinity, minHeight: 44)
                                .background(selected ? sessionColor : sessionColor.opacity(0.12))
                                .clipShape(RoundedRectangle(cornerRadius: 10))
                        }
                        .buttonStyle(PulsePress())
                        .accessibilityAddTraits(selected ? .isSelected : [])
                    }
                }
            }
            if showPulley {
                Text("Cable pulley")
                    .font(.pulse(.caption))
                    .foregroundColor(Pulse.textSecondary)
                HStack(spacing: 8) {
                    ForEach([CablePulley.oneToOne, CablePulley.twoToOne], id: \.rawValue) { ratio in
                        let selected = ExerciseSetupStore.pulley(for: name) == ratio
                        Button {
                            vm.setPulley(exerciseId: exercise.id, ratio: ratio)
                            Haptics.light()
                        } label: {
                            Text(verbatim: ratio == .oneToOne ? "1:1" : "2:1")
                                .font(.pulse(size: 13, weight: selected ? .bold : .semibold))
                                .foregroundColor(selected ? Pulse.onFill : Pulse.text(on: sessionColor))
                                .frame(maxWidth: .infinity, minHeight: 44)
                                .background(selected ? sessionColor : sessionColor.opacity(0.12))
                                .clipShape(RoundedRectangle(cornerRadius: 10))
                        }
                        .buttonStyle(PulsePress())
                        .accessibilityAddTraits(selected ? .isSelected : [])
                    }
                }
            }
            if showAdds {
                Toggle("I add extra weight (belt, vest)", isOn: Binding(
                    get: { ExerciseSetupStore.addsWeight(name: name) },
                    set: { vm.setAddsWeight(exerciseId: exercise.id, on: $0) }
                ))
                .font(.pulse(.bodySm))
                .frame(minHeight: 44)
            }
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 12) {

                    // Note
                    card("NOTE") {
                        if let prev = vm.previousData(for: exercise), !prev.note.isEmpty {
                            Text(verbatim: Tr.f("Last time: %@", prev.note))
                                .font(.pulse(.caption))
                                .foregroundColor(Pulse.textTertiary)
                        }
                        HStack(spacing: 8) {
                            Image(systemName: "note.text").foregroundColor(Pulse.textTertiary)
                            TextField("Add a note…", text: Binding(
                                get: { state?.note ?? "" },
                                set: { vm.updateNote(exerciseId: exercise.id, note: $0) }
                            ))
                            .font(.pulse(.bodySm))
                            .foregroundColor(Pulse.textPrimary)
                            .frame(minHeight: 44)
                        }
                    }

                    // Cable setup
                    if CableExerciseDetector.isCableExercise(name: exercise.name), let state {
                        card("CABLE SETUP") {
                            if let prev = vm.previousData(for: exercise),
                               prev.cableAttachment != nil || prev.cablePosition != nil {
                                let parts = [
                                    prev.cableAttachment?.displayName,
                                    prev.cablePosition.map { "\($0.displayName) cable" }
                                ].compactMap { $0 }
                                Text(verbatim: Tr.f("Last time: %@", parts.joined(separator: " · ")))
                                    .font(.pulse(.caption))
                                    .foregroundColor(Pulse.textTertiary)
                            }
                            CableVariantPicker(
                                exerciseId: exercise.id,
                                attachment: state.cableAttachment,
                                position: state.cablePosition,
                                accentColor: sessionColor,
                                onAttachmentChanged: { vm.updateCableAttachment(exerciseId: exercise.id, attachment: $0) },
                                onPositionChanged: { vm.updateCablePosition(exerciseId: exercise.id, position: $0) }
                            )
                        }
                    }

                    // Set type + set tools
                    card("SETS") {
                        if nextIndex != nil {
                            Text("Type of your next set")
                                .font(.pulse(.caption))
                                .foregroundColor(Pulse.textSecondary)
                            HStack(spacing: 8) {
                                typeChip("Working", .working, color: sessionColor)
                                typeChip("Warm-up", .warmup, color: Pulse.nutrition)
                                typeChip("Drop", .dropSet, color: Pulse.vitals)
                                typeChip("AMRAP", .amrap, color: Pulse.ai)
                            }
                        }
                        actionRow("Add set", icon: "plus.circle") { vm.addSet(to: exercise.id) }
                        if let st = state, st.sets.count > 1 {
                            actionRow("Remove last set", icon: "minus.circle") {
                                withAnimation(.spring(response: 0.25)) {
                                    vm.removeSet(from: exercise.id, setIndex: st.sets.count - 1)
                                }
                            }
                        }
                        if vm.isSessionActive, let st = state, !st.allSetsCompleted {
                            actionRow("Skip remaining sets", icon: "forward.end") {
                                withAnimation { vm.skipRemainingSets(exerciseId: exercise.id) }
                            }
                        }
                        if vm.isSessionActive {
                            if vm.showsWeightField(for: exercise) {
                                actionRow("Add drop set", icon: "arrow.down.right") { vm.addDropSet(to: exercise.id) }
                                actionRow("Add AMRAP set", icon: "flame") { vm.addAMRAPSet(to: exercise.id) }
                            }
                            if let st = state, st.sets.count > 1, let w = st.sets.first?.weightKg {
                                actionRow("Copy set 1 weight to all sets", icon: "arrow.down.to.line") {
                                    vm.applyWeightToAllSets(exerciseId: exercise.id, weight: w)
                                }
                            }
                        }
                    }

                    // Equipment, sides, pulley
                    loadSetupCard

                    // Order + superset
                    card("ORDER") {
                        if exerciseNumber < totalExercises {
                            actionRow(vm.isSupersetWithNext(exerciseId: exercise.id) ? "Unlink superset" : "Superset with next",
                                      icon: vm.isSupersetWithNext(exerciseId: exercise.id) ? "link.badge.plus" : "link") {
                                vm.toggleSupersetWithNext(exerciseId: exercise.id)
                            }
                        }
                        if vm.isSessionActive {
                            if exerciseNumber > 1 {
                                actionRow("Move up", icon: "arrow.up") {
                                    withAnimation(.spring(response: 0.3)) { vm.moveExercise(from: exerciseNumber - 1, by: -1) }
                                }
                            }
                            if exerciseNumber < totalExercises {
                                actionRow("Move down", icon: "arrow.down") {
                                    withAnimation(.spring(response: 0.3)) { vm.moveExercise(from: exerciseNumber - 1, by: 1) }
                                }
                            }
                        }
                    }

                    // Swap
                    if !exercise.alternatives.isEmpty {
                        card("SWAP EXERCISE") {
                            ForEach(exercise.alternatives, id: \.self) { alt in
                                Button {
                                    vm.swapExerciseForToday(exerciseId: exercise.id, to: alt)
                                    Haptics.light()
                                    dismiss()
                                } label: {
                                    HStack(spacing: 10) {
                                        Image(systemName: "arrow.triangle.2.circlepath")
                                            .font(.pulse(.caption))
                                            .foregroundColor(sessionColor)
                                            .frame(width: 24)
                                        Text(verbatim: alt)
                                            .font(.pulse(.bodySm))
                                            .foregroundColor(Pulse.textPrimary)
                                        Spacer(minLength: 0)
                                    }
                                    .frame(minHeight: 44)
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(PulsePress())
                            }
                        }
                    }

                    // How to do it
                    card("HOW TO DO IT") {
                        Button {
                            Haptics.light()
                            withAnimation(.easeInOut(duration: 0.25)) { showGuide.toggle() }
                        } label: {
                            HStack(spacing: 8) {
                                Image(systemName: "figure.strengthtraining.traditional")
                                Text(showGuide ? Tr.t("Hide demo") : Tr.t("Show demo"))
                                    .font(.pulse(size: 15, weight: .semibold))
                                Spacer()
                                Image(systemName: showGuide ? "chevron.up" : "chevron.down")
                                    .font(.pulse(size: 13, weight: .bold))
                            }
                            .foregroundColor(Pulse.hydrationText)
                            .frame(minHeight: 44)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)

                        if showGuide {
                            VStack(alignment: .leading, spacing: 10) {
                                ExerciseDemoView(
                                    exerciseName: exercise.name,
                                    urlString: exercise.gifURL,
                                    muscleGroup: exercise.muscleGroup,
                                    sessionColor: sessionColor,
                                    height: 190
                                )
                                .clipShape(RoundedRectangle(cornerRadius: 12))
                                HStack(spacing: 6) {
                                    TagBadge(text: exercise.muscleGroup, color: sessionColor)
                                    TagBadge(text: exercise.type.rawValue, color: Pulse.textTertiary)
                                }
                                if !exercise.progressionNote.isEmpty {
                                    Text(verbatim: exercise.progressionNote)
                                        .font(.pulse(.caption))
                                        .foregroundColor(Pulse.textSecondary)
                                }
                            }
                            .transition(.opacity.combined(with: .move(edge: .top)))
                        }
                        HStack(spacing: 10) {
                            FormGuideButton(exerciseName: exercise.name, tint: sessionColor)
                            Button { showInfo = true } label: {
                                Text("Full details & muscles")
                                    .font(.pulse(.caption))
                                    .foregroundColor(Pulse.aiText)
                                    .frame(minHeight: 44)
                            }
                            Spacer(minLength: 0)
                        }
                    }
                }
                .padding(16)
            }
            .background(Pulse.canvasFallback.ignoresSafeArea())
            .navigationTitle(Text(verbatim: exercise.name))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button(Tr.t("Close")) { dismiss() } } }
            .sheet(isPresented: $showInfo) {
                ExerciseInfoSheet(exercise: exercise, sessionColor: sessionColor)
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }
}

// MARK: - RPE Chip Selector

struct RPEChipSelector: View {

    @Binding var rpe: Int
    @State private var showWhy = false

    // Plain words over bare numbers. Mapping follows the reps-in-reserve reading of RPE
    // (Zourdos et al., 2016): 10 = no reps left, 9 = about 1, 8 = about 2, 7 = about 3+.
    private struct Option { let label: String; let value: Int; let color: Color }
    private let options: [Option] = [
        Option(label: "Easy", value: 6, color: Pulse.positive),
        Option(label: "Medium", value: 8, color: Pulse.nutrition),
        Option(label: "Hard", value: 9, color: Pulse.energy)
    ]

    /// Three big choices store 6 / 8 / 9. Exact 1-10 values sit behind a long press.
    private func isSelected(_ o: Option) -> Bool {
        switch o.value {
        case 6: return rpe >= 1 && rpe <= 7
        case 8: return rpe == 8
        default: return rpe >= 9
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 2) {
                Text(verbatim: Tr.t("How hard was it?"))
                    .font(.pulse(.caption))
                    .foregroundColor(Pulse.textSecondary)
                Button { showWhy = true } label: {
                    Image(systemName: "info.circle")
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.textSecondary)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel("What is effort?")
                // A bottom sheet, so it never covers the sets you are comparing against.
                .sheet(isPresented: $showWhy) {
                    Text(verbatim: Tr.t("How hard was the set? Hard: about 1 rep left. Medium: about 2. Easy: 3 or more. Optional. Press and hold for an exact 1-10 value."))
                        .font(.pulse(size: 16))
                        .padding(24)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .presentationDetents([.height(200)])
                        .presentationDragIndicator(.visible)
                }
                Spacer(minLength: 0)
            }
            HStack(spacing: 6) {
                ForEach(options, id: \.value) { o in
                    Button {
                        rpe = isSelected(o) ? 0 : o.value
                        Haptics.light()
                    } label: {
                        Text(verbatim: Tr.t(o.label))
                            .font(.pulse(size: 13, weight: isSelected(o) ? .bold : .semibold))
                            .foregroundColor(isSelected(o) ? Pulse.onFill : Pulse.text(on: o.color))
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .background(isSelected(o) ? o.color : o.color.opacity(0.12))
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(PulsePress())
                    .contextMenu {
                        ForEach([5, 6, 7, 8, 9, 10], id: \.self) { v in
                            Button(Tr.f("Exact: %lld of 10", v)) { rpe = v; Haptics.light() }
                        }
                    }
                }
            }
        }
    }
}

// MARK: - Cable Variant Picker
//
// Compact inline picker for cable attachment and pulley position.
// Shows only for cable exercises (detected by CableExerciseDetector).

struct CableVariantPicker: View {
    let exerciseId: String
    let attachment: CableAttachment?
    let position: CablePosition?
    let accentColor: Color
    let onAttachmentChanged: (CableAttachment?) -> Void
    let onPositionChanged: (CablePosition?) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            // Attachment row
            HStack(spacing: 6) {
                Image(systemName: "wrench.and.screwdriver")
                    .font(.pulse(.caption))
                    .foregroundColor(Pulse.textTertiary)
                Text("ATTACH")
                    .font(.pulse(size: 13, weight: .bold))
                    .foregroundColor(Pulse.textTertiary)
                    .tracking(0.5)

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 4) {
                        ForEach(CableAttachment.allCases) { att in
                            cableChip(
                                label: att.displayName,
                                icon: att.icon,
                                isSelected: attachment == att,
                                color: accentColor
                            ) {
                                onAttachmentChanged(attachment == att ? nil : att)
                                Haptics.light()
                            }
                        }
                    }
                }
            }

            // Position row
            HStack(spacing: 6) {
                Image(systemName: "slider.vertical.3")
                    .font(.pulse(.caption))
                    .foregroundColor(Pulse.textTertiary)
                Text("HEIGHT")
                    .font(.pulse(size: 13, weight: .bold))
                    .foregroundColor(Pulse.textTertiary)
                    .tracking(0.5)

                HStack(spacing: 4) {
                    ForEach(CablePosition.allCases) { pos in
                        cableChip(
                            label: pos.displayName,
                            icon: pos.icon,
                            isSelected: position == pos,
                            color: accentColor
                        ) {
                            onPositionChanged(position == pos ? nil : pos)
                            Haptics.light()
                        }
                    }
                }
            }
        }
        .padding(10)
        .background(accentColor.opacity(0.04))
        .clipShape(RoundedRectangle(cornerRadius: 10))
    }

    private func cableChip(label: String, icon: String, isSelected: Bool, color: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 3) {
                Image(systemName: icon)
                    .font(.pulse(.caption))
                Text(label)
                    .font(.pulse(size: 13, weight: isSelected ? .bold : .medium))
            }
            .foregroundColor(isSelected ? Pulse.onFill : Pulse.textSecondary)
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .frame(minHeight: 44)
            .background(isSelected ? color : Pulse.surfaceFallback)
            .clipShape(Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Dec 30 · live set table rows (Emin: "Set cədvəli: Cədvəl")
// Same data and the same taps as the old rows: a tap on the numbers opens the number pad, the ✓ on a done
// set undoes it, PR / effort / 1RM / heart rate and the effort chips still show under the newest set.

extension LiveSetView {
    fileprivate var tablePrevText: String {
        guard let p = previous, p.rawWeightKg > 0 || p.reps > 0 else { return "—" }
        if showsWeight && p.rawWeightKg > 0 { return "\(WeightUnit.text(displayWeight(p.rawWeightKg))) × \(p.reps)" }
        return "\(p.reps)"
    }
    fileprivate var tableRepsText: String {
        isOneSided ? "\(setState.reps)/\(setState.repsRight)" : "\(setState.reps)"
    }

    fileprivate func tableCells(strong: Bool) -> some View {
        HStack(spacing: SetTableLayout.gap) {
            Text(verbatim: setTag ?? "\(setState.setNumber)")
                .font(.pulse(size: 14, weight: .bold)).foregroundColor(Pulse.textSecondary)
                .frame(width: SetTableLayout.setCol)
            Text(verbatim: tablePrevText)
                .font(.pulse(size: 13)).foregroundColor(Pulse.textTertiary).monospacedDigit()
                .lineLimit(1).minimumScaleFactor(0.7)
                .frame(width: 72)
            if showsWeight {
                Text(verbatim: WeightUnit.text(displayWeight(setState.weightKg)))
                    .font(.pulse(size: 17, weight: strong ? .bold : .semibold, design: .rounded)).monospacedDigit()
                    .foregroundColor(strong ? Pulse.textPrimary : Pulse.textSecondary)
                    .lineLimit(1).minimumScaleFactor(0.7)
                    .frame(maxWidth: .infinity)
            }
            Text(verbatim: tableRepsText)
                .font(.pulse(size: 17, weight: strong ? .bold : .semibold, design: .rounded)).monospacedDigit()
                .foregroundColor(strong ? Pulse.textPrimary : Pulse.textSecondary)
                .lineLimit(1).minimumScaleFactor(0.7)
                .frame(maxWidth: .infinity)
        }
    }

    var upcomingTableRow: some View {
        Button(action: openPad) {
            HStack(spacing: SetTableLayout.gap) {
                tableCells(strong: false)
                Image(systemName: "circle")
                    .font(.pulse(size: 22)).foregroundColor(Pulse.textTertiary)
                    .frame(width: SetTableLayout.check, height: 44)
            }
            .padding(.horizontal, 8)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(verbatim: "\(setState.setNumber) · \(valueText)"))
        .accessibilityHint(Tr.t("Opens the number pad"))
    }

    var doneTableRow: some View {
        VStack(spacing: 2) {
            HStack(spacing: SetTableLayout.gap) {
                Button(action: openPad) { tableCells(strong: true).contentShape(Rectangle()) }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text(verbatim: "\(setState.setNumber) · \(valueText)"))
                    .accessibilityHint(Tr.t("Opens the number pad"))
                Button {
                    withAnimation(.spring(response: 0.25)) { vm.toggleSet(exerciseId: exercise.id, setIndex: setIndex) }
                    Haptics.light()
                } label: {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.pulse(size: 22, weight: .medium)).foregroundColor(Pulse.positive)
                        .frame(width: SetTableLayout.check, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(PulsePress())
                .accessibilityLabel(Tr.f("Undo set %d", setState.setNumber))
            }
            .padding(.horizontal, 8)
            .frame(minHeight: 44)
            .background(Pulse.positive.opacity(0.10))
            .clipShape(RoundedRectangle(cornerRadius: 10))

            // What the old row showed beside the numbers: PR, effort word, 1RM, heart rate.
            let est = (isLastCompleted || rpeOpen)
                ? SetStatText.estimatedOneRM(weightKg: setState.weightKg, reps: recordReps,
                                             showsWeight: showsWeight && !isAssistedLift, useLbs: useLbs) : nil
            let hr = (isLastCompleted || rpeOpen) ? SetStatText.heartRateLine(peak: setState.peakHR, avg: setState.avgHR) : nil
            if isPR || rpeLabel != nil || est != nil || hr != nil {
                HStack(spacing: 8) {
                    if isPR {
                        HStack(spacing: 2) {
                            Image(systemName: "arrow.up").font(.pulse(size: 13, weight: .black))
                            Text("PR").font(.pulse(size: 13, weight: .black))
                        }
                        .foregroundColor(Pulse.onFill)
                        .padding(.horizontal, 6).padding(.vertical, 2)
                        .background(Pulse.positive).clipShape(Capsule())
                    }
                    if let label = rpeLabel { Text(verbatim: label).font(.pulse(.caption)).foregroundColor(Pulse.textTertiary) }
                    if let est { Text(verbatim: est).font(.pulse(.caption)).foregroundColor(Pulse.textSecondary).lineLimit(1) }
                    if let hr { Text(verbatim: hr).font(.pulse(.caption)).foregroundColor(Pulse.textSecondary).lineLimit(1).minimumScaleFactor(0.8) }
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 10)
            }

            if !vm.isSimpleMode, isLastCompleted || rpeOpen {
                RPEChipSelector(
                    rpe: Binding(
                        get: { setState.rpe },
                        set: { vm.updateRPE(exerciseId: exercise.id, setIndex: setIndex, rpe: $0) }
                    )
                )
                .padding(.horizontal, 6)
                .padding(.bottom, 4)
            }

            if let effort = vm.effortCheck(exerciseId: exercise.id, setIndex: setIndex) {
                HStack {
                    SetEffortChip(result: effort, exerciseName: exercise.name)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 6)
            }
        }
    }
}
