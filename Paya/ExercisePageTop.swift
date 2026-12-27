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
    // Dec 27 (backlog Hərəkət A leftovers): favourite star, own note, why it stalled.
    @State private var isFavourite = false
    @State private var note = ""
    @State private var editingNote = false
    @State private var showStall = false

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
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: Tr.exercise(exercise.name))
                        .font(.pulse(size: 24, weight: .heavy, design: .rounded)).foregroundColor(Pulse.textPrimary)
                    Text(verbatim: MuscleNames.display(exercise.muscleGroup) + (exercise.isUnilateral ? " · \(Tr.t("one arm"))" : ""))
                        .font(.pulse(size: 14)).foregroundColor(Pulse.textSecondary)
                }
                Spacer()
                Button {
                    isFavourite.toggle()
                    ExerciseExtras.setFavourite(exercise.name, isFavourite)
                    Haptics.select()
                } label: {
                    Image(systemName: isFavourite ? "star.fill" : "star")
                        .font(.pulse(size: 20, weight: .semibold))
                        .foregroundColor(isFavourite ? Pulse.warning : Pulse.textSecondary)
                        .frame(width: 44, height: 44)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(verbatim: isFavourite ? NCopy.t("Remove from favourites", "Seçilmişlərdən çıxar")
                                                               : NCopy.t("Add to favourites", "Seçilmişlərə əlavə et")))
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
            noteCard
            infoCard
        }
        .onAppear {
            load()
            ExerciseDatabase.shared.loadIfNeeded()   // loads off the main thread; Məlumat shows once it is in
            isFavourite = ExerciseExtras.isFavourite(exercise.name)
            note = ExerciseExtras.note(exercise.name)
        }
        .sheet(isPresented: $showStall) { StallReasonsSheet(exerciseName: exercise.name).presentationDetents([.medium, .large]) }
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
                // Dec 27: tap for the usual reasons and what to try.
                Button { showStall = true; Haptics.select() } label: {
                    HStack(spacing: 6) {
                        Label(Tr.f("Stalled · %lld workouts", stalledSessions), systemImage: "pause.circle.fill")
                            .font(.pulse(size: 14, weight: .semibold)).foregroundColor(Pulse.warning)
                        Spacer()
                        Image(systemName: "chevron.right").font(.pulse(size: 13, weight: .bold)).foregroundColor(Pulse.textSecondary)
                    }
                    .frame(minHeight: 44).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 20).fill(Pulse.surfaceFallback))
    }

    // MARK: Qeyd (own note) and Məlumat (Dec 27)

    private var noteCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(verbatim: NCopy.t("My note", "Qeydim")).font(.pulse(size: 13, weight: .semibold)).foregroundColor(Pulse.textSecondary)
                Spacer()
                Button(editingNote ? NCopy.t("Save", "Saxla") : (note.isEmpty ? NCopy.t("Add", "Əlavə et") : NCopy.t("Edit", "Dəyiş"))) {
                    if editingNote { ExerciseExtras.setNote(exercise.name, note) }
                    editingNote.toggle()
                }
                .font(.pulse(size: 15, weight: .semibold))
                .frame(minHeight: 44)
            }
            if editingNote {
                TextField(NCopy.t("Seat height 4, grip wide…", "Oturacaq 4, geniş tutuş…"), text: $note, axis: .vertical)
                    .font(.pulse(size: 15)).lineLimit(2...5)
                    .padding(10)
                    .background(RoundedRectangle(cornerRadius: 12).fill(Pulse.ink.opacity(0.05)))
            } else if !note.isEmpty {
                Text(verbatim: note).font(.pulse(size: 15)).foregroundColor(Pulse.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 20).fill(Pulse.surfaceFallback))
    }

    /// Dec 27 expert pass: the first Məlumat block repeated the muscle line and the set range shown just above.
    /// It now shows only what the page doesn't: equipment, level and how-to steps from the library entry,
    /// and hides when the library has no entry for this move.
    @ViewBuilder
    private var infoCard: some View {
        let key = exercise.name.lowercased()
        if let lib = ExerciseDatabase.shared.exercises.first(where: { $0.name.lowercased() == key }) {
            VStack(alignment: .leading, spacing: 6) {
                Text(verbatim: NCopy.t("Info", "Məlumat")).font(.pulse(size: 13, weight: .semibold)).foregroundColor(Pulse.textSecondary)
                if lib.equipment != nil { infoRow(NCopy.t("Equipment", "Avadanlıq"), lib.equipmentLabel) }
                infoRow(NCopy.t("Level", "Səviyyə"), lib.levelLabel)
                if !lib.instructions.isEmpty {
                    infoRow(NCopy.t("How to", "Necə edilir"), NCopy.f("%lld steps", "%lld addım", lib.instructions.count))
                }
                Text(verbatim: NCopy.t("Source: Paya exercise library", "Mənbə: Paya hərəkət kitabxanası"))
                    .font(.pulse(size: 13)).foregroundColor(Pulse.textTertiary)
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 20).fill(Pulse.surfaceFallback))
        }
    }

    private func infoRow(_ label: String, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(verbatim: label).font(.pulse(size: 14)).foregroundColor(Pulse.textSecondary)
            Spacer(minLength: 12)
            Text(verbatim: value).font(.pulse(size: 14, weight: .semibold)).foregroundColor(Pulse.textPrimary)
                .multilineTextAlignment(.trailing)
        }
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
            record(Tr.t("1RM"), e.map { num1($0.e1rm) }, e?.date)
            record(Tr.t("Heaviest"), h.map { num1($0.heaviest) }, h?.date)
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


// MARK: - Favourite exercises and own notes (Dec 27, stored on the phone)

nonisolated enum ExerciseExtras {
    private static let favKey = "paya_fav_exercises"
    private static func key(_ name: String) -> String { name.lowercased().trimmingCharacters(in: .whitespaces) }
    static func isFavourite(_ name: String) -> Bool {
        (UserDefaults.standard.stringArray(forKey: favKey) ?? []).contains(key(name))
    }
    static func setFavourite(_ name: String, _ on: Bool) {
        var list = UserDefaults.standard.stringArray(forKey: favKey) ?? []
        list.removeAll { $0 == key(name) }
        if on { list.append(key(name)) }
        UserDefaults.standard.set(list, forKey: favKey)
    }
    static var favourites: [String] { UserDefaults.standard.stringArray(forKey: favKey) ?? [] }
    static func note(_ name: String) -> String { UserDefaults.standard.string(forKey: "paya_ex_note_" + key(name)) ?? "" }
    static func setNote(_ name: String, _ text: String) {
        let t = String(text.trimmingCharacters(in: .whitespacesAndNewlines).prefix(400))
        UserDefaults.standard.set(t.isEmpty ? nil : t, forKey: "paya_ex_note_" + key(name))
    }
}

// MARK: - Why a lift stalls (Dec 27): short, plain reasons and one thing to try each.

struct StallReasonsSheet: View {
    let exerciseName: String
    @Environment(\.dismiss) private var dismiss

    private var rows: [(String, String, String)] {
        [
            ("bed.double.fill", NCopy.t("Short sleep", "Az yuxu"), NCopy.t("Aim for 7+ hours before this day.", "Bu gündən əvvəl 7+ saat yat.")),
            ("fork.knife", NCopy.t("Too little food", "Az yemək"), NCopy.t("Hit your protein and eat enough on training days.", "Zülal hədəfini tut, məşq günü yaxşı ye.")),
            ("timer", NCopy.t("Rest too short", "Qısa fasilə"), NCopy.t("Rest 2–3 minutes between heavy sets.", "Ağır setlər arası 2–3 dəq dincəl.")),
            ("arrow.down.circle", NCopy.t("Tired, not weak", "Yorğunluq"), NCopy.t("One lighter week (about 10% less), then build again.", "Bir həftə 10% yüngül, sonra yenə artır.")),
            ("arrow.triangle.2.circlepath", NCopy.t("Same reps every time", "Hər dəfə eyni"), NCopy.t("Add one rep before adding weight.", "Çəki artırmadan əvvəl 1 təkrar artır.")),
            ("arrow.left.arrow.right", NCopy.t("Needs a change", "Dəyişiklik lazımdır"), NCopy.t("Swap to a close variation for 3–4 weeks.", "3–4 həftə yaxın variantla əvəz et.")),
        ]
    }

    var body: some View {
        NavigationStack {
            List {
                ForEach(Array(rows.enumerated()), id: \.offset) { _, r in
                    HStack(alignment: .top, spacing: 12) {
                        Image(systemName: r.0).font(.pulse(size: 18, weight: .semibold)).foregroundColor(Pulse.warning).frame(width: 28)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(verbatim: r.1).font(.pulse(size: 15, weight: .semibold)).foregroundColor(Pulse.textPrimary)
                            Text(verbatim: r.2).font(.pulse(size: 14)).foregroundColor(Pulse.textSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .padding(.vertical, 4)
                }
            }
            .navigationTitle(NCopy.t("Why it stalls", "Niyə dayanıb"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button(NCopy.t("Done", "Hazır")) { dismiss() } } }
        }
    }
}
