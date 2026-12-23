import SwiftUI
import SwiftData
import Charts

// MARK: - Hərəkət səhifəsi · A · Bədən önə (approved prototype), top part
// Name + muscle, his render with main/helper muscles, Bu gün line, Hədəf, 3 tiles (Əvəz et · Bu gün keç ·
// Kitabxana), chart 1TM / Çəki / Həcm, records and last 3 sessions. The set card stays under it.

struct ExercisePageTop: View {
    var vm: TrainViewModel
    let exercise: ExerciseDefinition
    let color: Color
    var onSkipped: () -> Void = {}
    @Environment(\.modelContext) private var modelContext
    @Environment(AppState.self) private var appState
    @State private var history: [Point] = []
    @State private var metric = 0
    @State private var showLibrary = false
    @State private var showMap = false
    @State private var skipRefused = false

    struct Point: Identifiable {
        let id = UUID()
        let date: Date
        let e1rm: Double
        let heaviest: Double
        let volume: Double
        let topReps: Int
    }

    private var regions: [BodyRegion] { MuscleActivationEngine.regions(for: exercise.muscleGroup) }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: Tr.exercise(exercise.name))
                    .font(.pulse(size: 24, weight: .heavy, design: .rounded)).foregroundColor(Pulse.textPrimary)
                Text(verbatim: MuscleNames.display(exercise.muscleGroup) + (exercise.isUnilateral ? " · \(Tr.t("one arm"))" : ""))
                    .font(.pulse(size: 14)).foregroundColor(Pulse.textSecondary)
            }

            // His render: main muscle bright, helpers lighter. Tap → full front/back view.
            Button { showMap = true } label: {
                HStack(spacing: 4) {
                    figure(front: true)
                    figure(front: false)
                }
                .frame(maxWidth: .infinity)
                .background(RoundedRectangle(cornerRadius: 22).fill(Pulse.surfaceFallback))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(Tr.t("Muscles")))
            HStack(spacing: 8) {
                ForEach(Array(regions.enumerated()), id: \.offset) { i, r in
                    Text(verbatim: (i == 0 ? "● " : "○ ") + Tr.t(r.displayName))
                        .font(.pulse(size: 13, weight: .semibold))
                        .foregroundColor(i == 0 ? HomeBodyHero.protoRed : Pulse.textSecondary)
                }
            }

            todayCard
            tiles
            ExerciseMistakesCard(exerciseName: exercise.name, muscleGroup: exercise.muscleGroup,   // backlog wave 3 · 5A
                                 alternatives: exercise.alternatives) { alt in vm.swapExerciseForToday(exerciseId: exercise.id, to: alt) }
            if history.count >= 2 { chartCard }
            if !history.isEmpty { recordsCard; lastSessions }
        }
        .onAppear(perform: load)
        .sheet(isPresented: $showLibrary) { ExerciseLibraryView() }
        .sheet(isPresented: $showMap) { TrainMuscleSheet(exercises: [exercise], color: color) }
        .alert(Tr.t("Sets are already logged for this exercise"), isPresented: $skipRefused) { Button(Tr.t("OK")) {} }
    }

    private func figure(front: Bool) -> some View {
        var colors: [BodyRegion: Color] = [:]
        var levels: [BodyRegion: Double] = [:]
        for (i, r) in regions.enumerated() where r.isFront == front {
            colors[r] = HomeBodyHero.protoRed
            levels[r] = i == 0 ? 1 : 0.45
        }
        return BodyFigure(isFront: front, regionColors: colors, fillOpacity: 0.9, height: 220, art: .own, regionLevels: levels)
    }

    // MARK: Bu gün + Hədəf

    private var todayCard: some View {
        let prev = vm.previousData(for: exercise)
        let unit = appState.profile.prefersLbs
        let last: String = prev.map { LiveFormat.setValue(weightKg: $0.weightKg, reps: $0.reps, exercise: exercise, vm: vm, useLbs: unit) } ?? Tr.t("First time")
        let target: String = {
            guard let p = prev else { return "—" }
            if p.allSetsHitTarget, p.incrementKg > 0 {
                return LiveFormat.setValue(weightKg: p.weightKg + p.incrementKg, reps: exercise.repRange.min, exercise: exercise, vm: vm, useLbs: unit)
            }
            return LiveFormat.setValue(weightKg: p.weightKg, reps: p.reps + 1, exercise: exercise, vm: vm, useLbs: unit)
        }()
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(Tr.t("Today")).font(.pulse(size: 13, weight: .semibold)).foregroundColor(Pulse.textSecondary)
                Spacer()
                Text(verbatim: "\(exercise.sets) \(Tr.t("sets")) · \(exercise.repRange.display)")
                    .font(.pulse(size: 14, weight: .semibold)).foregroundColor(Pulse.textPrimary)
            }
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(Tr.t("Target")).font(.pulse(size: 13)).foregroundColor(Pulse.textSecondary)
                    Text(verbatim: target).font(.pulse(size: 22, weight: .heavy, design: .rounded)).foregroundColor(Pulse.positive)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Text(Tr.t("Last time")).font(.pulse(size: 13)).foregroundColor(Pulse.textSecondary)
                    Text(verbatim: last).font(.pulse(size: 16, weight: .bold)).foregroundColor(Pulse.textPrimary)
                }
            }
            if stalledSessions >= 4 {
                Label(Tr.f("Stalled · %lld workouts", stalledSessions), systemImage: "pause.circle.fill")
                    .font(.pulse(size: 14, weight: .semibold)).foregroundColor(Pulse.warning)
            }
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 20).fill(Pulse.surfaceFallback))
    }

    /// Sessions in a row (newest back) without a new best estimated max.
    private var stalledSessions: Int {
        guard history.count >= 5 else { return 0 }
        let sorted = history.sorted { $0.date > $1.date }
        let best = sorted.map(\.e1rm).max() ?? 0
        var n = 0
        for p in sorted { if p.e1rm >= best - 0.01 { break }; n += 1 }
        return n
    }

    // MARK: Tiles

    private var tiles: some View {
        HStack(spacing: 8) {
            Menu {
                ForEach(exercise.alternatives, id: \.self) { alt in
                    Button(Tr.exercise(alt)) { vm.swapExerciseForToday(exerciseId: exercise.id, to: alt); Haptics.success() }
                }
                if exercise.alternatives.isEmpty { Button(Tr.t("Exercise library")) { showLibrary = true } }
            } label: { tile("arrow.left.arrow.right", Tr.t("Swap")) }
            Button {
                if vm.removeExerciseForToday(exercise.id, context: modelContext) { onSkipped() } else { skipRefused = true }
            } label: { tile("forward.end.fill", Tr.t("Skip today")) }
            .buttonStyle(PulsePress())
            Button { showLibrary = true } label: { tile("books.vertical.fill", Tr.t("Library")) }
                .buttonStyle(PulsePress())
        }
    }

    private func tile(_ icon: String, _ title: String) -> some View {
        VStack(spacing: 6) {
            Image(systemName: icon).font(.pulse(size: 18, weight: .semibold)).foregroundColor(color)
            Text(verbatim: title).font(.pulse(size: 13, weight: .semibold)).foregroundColor(Pulse.textPrimary).lineLimit(1)
        }
        .frame(maxWidth: .infinity, minHeight: 64)
        .background(RoundedRectangle(cornerRadius: 16).fill(Pulse.surfaceFallback))
    }

    // MARK: Chart · records · last sessions

    private var chartCard: some View {
        let best = history.max { value($0) < value($1) }
        return VStack(alignment: .leading, spacing: 10) {
            Picker("", selection: $metric) {
                Text(Tr.t("1RM")).tag(0)
                Text(Tr.t("Weight")).tag(1)
                Text(Tr.t("Volume")).tag(2)
            }
            .pickerStyle(.segmented)
            Chart(history) { p in
                LineMark(x: .value("Date", p.date), y: .value("Value", value(p)))
                    .foregroundStyle(color)
                    .interpolationMethod(.monotone)
                PointMark(x: .value("Date", p.date), y: .value("Value", value(p)))
                    .foregroundStyle(p.id == best?.id ? Color(hex: "FBBF24") : color.opacity(0.6))
                    .symbolSize(p.id == best?.id ? 80 : 24)
            }
            .chartXAxis { AxisMarks(values: .automatic(desiredCount: 4)) { _ in AxisValueLabel(format: .dateTime.day().month(.abbreviated)) } }
            .frame(height: 150)
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 20).fill(Pulse.surfaceFallback))
    }

    private func value(_ p: Point) -> Double { metric == 0 ? p.e1rm : (metric == 1 ? p.heaviest : p.volume) }

    private var recordsCard: some View {
        let e = history.max { $0.e1rm < $1.e1rm }
        let h = history.max { $0.heaviest < $1.heaviest }
        let v = history.max { $0.volume < $1.volume }
        return HStack(spacing: 8) {
            record(Tr.t("1RM"), e.map { String(format: "%.1f", $0.e1rm) }, e?.date)
            record(Tr.t("Heaviest"), h.map { String(format: "%.1f", $0.heaviest) }, h?.date)
            record(Tr.t("Most volume"), v.map { String(Int($0.volume)) }, v?.date)
        }
    }

    private func record(_ title: String, _ value: String?, _ date: Date?) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(verbatim: title).font(.pulse(size: 13)).foregroundColor(Pulse.textSecondary).lineLimit(1)
            Text(verbatim: (value ?? "—").replacingOccurrences(of: ".", with: ","))
                .font(.pulse(size: 18, weight: .heavy, design: .rounded)).foregroundColor(Pulse.textPrimary).monospacedDigit()
            if let date { Text(verbatim: date.formatted(.dateTime.day().month(.abbreviated))).font(.pulse(size: 13)).foregroundColor(Pulse.textTertiary) }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 16).fill(Pulse.surfaceFallback))
    }

    private var lastSessions: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(Tr.t("Last sessions")).font(.pulse(size: 15, weight: .bold)).foregroundColor(Pulse.textPrimary)
                Spacer()
                Text(verbatim: Tr.f("All · %lld", history.count)).font(.pulse(size: 13)).foregroundColor(Pulse.textSecondary)
            }
            ForEach(history.sorted { $0.date > $1.date }.prefix(3)) { p in
                HStack {
                    Text(verbatim: p.date.formatted(.dateTime.day().month(.abbreviated))).font(.pulse(size: 14)).foregroundColor(Pulse.textSecondary)
                    Spacer()
                    Text(verbatim: String(format: "%.1f kq × %d", p.heaviest, p.topReps).replacingOccurrences(of: ".", with: ","))
                        .font(.pulse(size: 15, weight: .semibold)).foregroundColor(Pulse.textPrimary).monospacedDigit()
                }
                .frame(minHeight: 44)
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 8)
        .background(RoundedRectangle(cornerRadius: 20).fill(Pulse.surfaceFallback))
    }

    /// Full history for this lift by the same normalized name the prefill uses (Butterfly = Pec Deck).
    private func load() {
        let key = TrainViewModel.normalizeExerciseName(exercise.name)
        let d = FetchDescriptor<TrainingSession>(predicate: #Predicate { $0.isCompleted }, sortBy: [SortDescriptor(\.date)])
        let sessions = (try? modelContext.fetch(d)) ?? []
        var out: [Point] = []
        for s in sessions {
            let logs = s.exercises.filter { TrainViewModel.normalizeExerciseName($0.exerciseName) == key }
            guard !logs.isEmpty else { continue }
            var e = 0.0, heavy = 0.0, vol = 0.0, topReps = 0
            for l in logs {
                for set in l.sets where !set.isWarmUp && set.weightKg > 0 && set.reps > 0 {
                    if SetOutlierGuard.implausible(weightKg: set.weightKg, exerciseName: l.exerciseName) { continue }
                    e = max(e, LoadMath.e1RM(weight: set.weightKg, reps: set.reps))
                    if set.weightKg > heavy { heavy = set.weightKg; topReps = set.reps }
                    vol += set.weightKg * Double(set.reps)
                }
            }
            if heavy > 0 { out.append(Point(date: s.date, e1rm: e, heaviest: heavy, volume: vol, topReps: topReps)) }
        }
        history = out
    }
}
