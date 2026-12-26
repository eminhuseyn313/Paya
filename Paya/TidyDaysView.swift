import SwiftUI
import SwiftData

// MARK: - Tidy my days: store (SwiftData + UserDefaults glue around TidyDaysEngine)
//
// Never touches ExerciseLog / SetLog. Only CustomSessionExercise program rows are edited, and a
// full JSON backup of every changed day is stored first so "Undo tidy" can restore exactly.

enum TidyDaysStore {

    private static let backupKey = "paya_tidy_backup_v1"
    private static let bannerKey = "paya_tidy_banner_dismissed_sig_v1"
    private static func stampKey(_ code: String) -> String { "paya_tidy_applied_\(code)" }
    private static func supersetKey(_ code: String) -> String { "paya_superset_pairs_\(code)" }

    // MARK: Backup / flags

    static var hasBackup: Bool { UserDefaults.standard.data(forKey: backupKey) != nil }
    static func loadBackup() -> TidyBackup? {
        guard let d = UserDefaults.standard.data(forKey: backupKey) else { return nil }
        return TidyDaysEngine.decode(d)
    }
    static func appliedStamp(code: String) -> Date? {
        let t = UserDefaults.standard.double(forKey: stampKey(code))
        return t > 0 ? Date(timeIntervalSince1970: t) : nil
    }
    static func bannerDismissed(for signature: String) -> Bool {
        UserDefaults.standard.string(forKey: bannerKey) == signature
    }
    static func dismissBanner(signature: String) {
        UserDefaults.standard.set(signature, forKey: bannerKey)
    }

    // MARK: Inputs

    /// One token set per completed past app session (exercises with >= 1 completed set).
    static func usageSessions(context: ModelContext) -> [Set<String>] {
        let pid = ActiveProfile.id
        let d = FetchDescriptor<TrainingSession>(
            predicate: #Predicate { $0.profileId == pid && $0.isCompleted == true })
        let past = ((try? context.fetch(d)) ?? []).filter { $0.sourceRaw == "app" }
        return past.map { s in
            var t = Set<String>()
            for ex in s.exercises where ex.sets.contains(where: { $0.isCompleted }) {
                for k in TidyDaysEngine.tokens(name: ex.exerciseName, exerciseId: ex.exerciseId) { t.insert(k) }
            }
            return t
        }
    }

    private static func row(from r: CustomSessionExercise, group: Int?) -> TidyRow {
        TidyRow(rowId: r.id.uuidString, exerciseId: r.exerciseId, name: r.exerciseName, orderIndex: r.orderIndex,
                sets: r.sets, repMin: r.repMin, repMax: r.repMax, startWeightKg: r.startWeightKg,
                restSeconds: r.restSeconds, isJointSensitive: r.isJointSensitive, notes: r.notes,
                muscleGroup: r.muscleGroup, sourceRaw: r.sourceRaw, supersetGroup: group,
                alternatives: r.alternatives)
    }

    private static func prefs(_ code: String) -> [String: Int] {
        (UserDefaults.standard.dictionary(forKey: supersetKey(code)) as? [String: Int]) ?? [:]
    }

    static func buildDays(context: ModelContext) -> [TidyDay] {
        TrainingDayStore.allSnapshots(context: context).map { snap in
            let saved = prefs(snap.code)
            if let custom = CustomSessionStore.fetch(code: snap.code, context: context), !custom.exercises.isEmpty {
                let rows = custom.sortedExercises.map { row(from: $0, group: saved[$0.exerciseId] ?? $0.supersetGroup) }
                return TidyDay(code: snap.code, name: snap.name, rows: rows)
            }
            var rows: [TidyRow] = []
            if let built = SessionType(rawValue: snap.code) {
                for (i, ex) in ProgramData.exercises(for: built).enumerated() {
                    rows.append(TidyRow(rowId: ex.id, exerciseId: ex.id, name: ex.name, orderIndex: i, sets: ex.sets,
                                        repMin: ex.repRange.min, repMax: ex.repRange.max, startWeightKg: ex.startWeightKg,
                                        restSeconds: ex.isJointSensitive ? 120 : 90, isJointSensitive: ex.isJointSensitive,
                                        notes: ex.specialProgressionRule ?? "", muscleGroup: ex.muscleGroup,
                                        sourceRaw: "program", supersetGroup: saved[ex.id] ?? ex.supersetGroup,
                                        alternatives: ex.alternatives))
                }
            }
            return TidyDay(code: snap.code, name: snap.name, rows: rows, isBuiltIn: true)
        }
    }

    static func makePlan(context: ModelContext, skip: [String: (skipped: Int, of: Int)] = [:]) -> TidyPlan {
        TidyDaysEngine.plan(days: buildDays(context: context), sessions: usageSessions(context: context), skipRemovals: skip)
    }

    // MARK: Apply

    @MainActor
    @discardableResult
    static func apply(_ plan: TidyPlan, vm: TrainViewModel, context: ModelContext) -> Bool {
        guard !vm.isSessionActive, plan.hasChanges else { return false }
        var snapshots: [TidyDaySnapshot] = []
        var edits: [(plan: TidyDayPlan, rows: [String: CustomSessionExercise], custom: CustomSession)] = []

        for dp in plan.changedDays {
            var custom = CustomSessionStore.fetch(code: dp.code, context: context)
            if dp.isBuiltIn {
                if let c = custom, c.exercises.isEmpty { context.delete(c); custom = nil }
                if custom == nil { custom = CustomSessionStore.createSeeded(code: dp.code, context: context) }
            }
            guard let custom else { continue }
            var map: [String: CustomSessionExercise] = [:]
            if dp.isBuiltIn {
                for r in custom.exercises where map[r.exerciseId] == nil { map[r.exerciseId] = r }
            } else {
                for r in custom.exercises { map[r.id.uuidString] = r }
            }
            let snapRows = custom.sortedExercises.map { row(from: $0, group: $0.supersetGroup) }
            let p = prefs(dp.code)
            snapshots.append(TidyDaySnapshot(code: dp.code, rows: snapRows, wasBuiltIn: dp.isBuiltIn,
                                             supersetPrefs: p.isEmpty ? nil : p))
            edits.append((dp, map, custom))
        }
        guard !edits.isEmpty else { return false }

        // Backup first. If a previous tidy backup is still pending, keep its older snapshot per day.
        var merged = snapshots
        if let old = loadBackup() {
            let newCodes = Set(snapshots.map(\.code))
            merged = old.days.filter { !newCodes.contains($0.code) } + snapshots
        }
        guard let data = TidyDaysEngine.encode(TidyBackup(date: .now, days: merged)) else { return false }
        UserDefaults.standard.set(data, forKey: backupKey)

        for e in edits {
            let removedIds = Set(e.plan.removals.map(\.row.rowId))
            var p = prefs(e.plan.code)
            for rem in e.plan.removals {
                p[rem.row.exerciseId] = nil
                if let r = e.rows[rem.row.rowId] { context.delete(r) }
            }
            for id in e.plan.clearedGroupRowIds {
                if let r = e.rows[id] { r.supersetGroup = nil; p[r.exerciseId] = nil }
            }
            for r in e.plan.after where !removedIds.contains(r.rowId) {
                e.rows[r.rowId]?.orderIndex = r.orderIndex
            }
            if p.isEmpty { UserDefaults.standard.removeObject(forKey: supersetKey(e.plan.code)) }
            else { UserDefaults.standard.set(p, forKey: supersetKey(e.plan.code)) }
            e.custom.lastEditedAt = .now
            UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: stampKey(e.plan.code))
        }
        try? context.save()
        vm.reloadDays(context: context)
        return true
    }

    // MARK: Undo

    @MainActor
    @discardableResult
    static func undo(vm: TrainViewModel, context: ModelContext) -> Bool {
        guard !vm.isSessionActive, let backup = loadBackup() else { return false }
        for snap in backup.days {
            var custom = CustomSessionStore.fetch(code: snap.code, context: context)
            if custom == nil {
                let c = CustomSession(sessionTypeRaw: snap.code)
                c.profileId = ActiveProfile.id
                context.insert(c)
                custom = c
            }
            guard let custom else { continue }
            let current = custom.sortedExercises.map { row(from: $0, group: $0.supersetGroup) }
            let target = TidyDaysEngine.restored(current: current, snapshot: snap.rows)
            var existing: [String: CustomSessionExercise] = [:]
            for r in custom.exercises { existing[r.id.uuidString] = r }
            for t in target {
                let r: CustomSessionExercise
                if let e = existing[t.rowId] { r = e } else {
                    r = CustomSessionExercise(exerciseId: t.exerciseId, exerciseName: t.name, orderIndex: t.orderIndex)
                    if let id = UUID(uuidString: t.rowId) { r.id = id }
                    context.insert(r)
                    r.session = custom
                }
                r.exerciseId = t.exerciseId; r.exerciseName = t.name; r.orderIndex = t.orderIndex
                r.sets = t.sets; r.repMin = t.repMin; r.repMax = t.repMax; r.startWeightKg = t.startWeightKg
                r.restSeconds = t.restSeconds; r.isJointSensitive = t.isJointSensitive; r.notes = t.notes
                r.muscleGroup = t.muscleGroup; r.sourceRaw = t.sourceRaw; r.supersetGroup = t.supersetGroup
                r.alternatives = t.alternatives
            }
            custom.lastEditedAt = .now
            if let p = snap.supersetPrefs { UserDefaults.standard.set(p, forKey: supersetKey(snap.code)) }
            else { UserDefaults.standard.removeObject(forKey: supersetKey(snap.code)) }
            UserDefaults.standard.removeObject(forKey: stampKey(snap.code))
        }
        try? context.save()
        UserDefaults.standard.removeObject(forKey: backupKey)
        UserDefaults.standard.removeObject(forKey: bannerKey)
        vm.reloadDays(context: context)
        return true
    }

    /// Pushes the refreshed plan to the watch after a tidy / undo (the live session push is
    /// handled by the view model, and tidy refuses to run while a session is active).
    @MainActor
    static func syncWatch(vm: TrainViewModel) {
        WatchSessionManager.shared.pushPlan(dayName: vm.selectedDay.name, colorHex: vm.selectedDay.colorHex,
                                            exercises: vm.watchPlanPayload())
        if vm.isSessionActive { vm.pushWatchSnapshot() }
    }
}

// MARK: - Preview sheet

struct TidyDaysView: View {
    let vm: TrainViewModel
    var onApplied: () -> Void = {}

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var days: [TidyDay] = []
    @State private var sessions: [Set<String>] = []
    @State private var suggestions: [TrainViewModel.SuggestedRemoval] = []
    @State private var chosenSkips: Set<String> = []      // exerciseIds
    @State private var dupOverrides: [String: Bool] = [:]  // choiceKey -> remove this duplicate copy
    @State private var manualPicks: Set<String> = []        // choiceKeys ticked in the review list
    @State private var loaded = false

    private var skipMap: [String: (skipped: Int, of: Int)] {
        var m: [String: (Int, Int)] = [:]
        guard let selected = days.first(where: { $0.code == vm.selectedDay.code }) else { return [:] }
        for s in suggestions where chosenSkips.contains(s.exerciseId) {
            if let r = selected.rows.first(where: { $0.exerciseId == s.exerciseId }) {
                m[r.rowId] = (s.skippedSessions, s.ofSessions)
            }
        }
        return m
    }

    private var plan: TidyPlan {
        TidyDaysEngine.plan(days: days, sessions: sessions, skipRemovals: skipMap,
                            dupOverrides: dupOverrides, manualRemovals: manualPicks)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    let p = plan
                    Text("Your logged workouts are never touched. Only the exercise list of each day changes, and you can undo it afterwards.")
                        .font(.pulse(size: 13))
                        .foregroundColor(Pulse.textSecondary)

                    if !loaded {
                        ProgressView().frame(maxWidth: .infinity).padding(.top, 40)
                    } else if p.visibleDays.isEmpty && suggestions.isEmpty && p.flags.isEmpty
                                && !p.days.contains(where: { $0.before.count > Self.reviewThreshold }) {
                        emptyState
                    } else {
                        if !p.hasChanges { emptyState }
                        ForEach(p.visibleDays, id: \.code) { dayCard($0) }
                        ForEach(p.days.filter { $0.before.count > Self.reviewThreshold }, id: \.code) { reviewCard($0) }
                        if !suggestions.isEmpty { skippedCard }
                        if !p.flags.isEmpty { flagsCard(p.flags) }
                    }
                }
                .padding(16)
                .padding(.bottom, 90)
            }
            .background(Pulse.canvasFallback.ignoresSafeArea())
            .navigationTitle("Tidy my days")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarLeading) { Button("Cancel") { dismiss() } } }
            .safeAreaInset(edge: .bottom) { applyBar }
        }
        .task {
            guard !loaded else { return }
            days = TidyDaysStore.buildDays(context: context)
            sessions = TidyDaysStore.usageSessions(context: context)
            suggestions = vm.suggestedRemovals(context: context)
            loaded = true
        }
    }

    private var emptyState: some View {
        VStack(spacing: 8) {
            Image(systemName: "checkmark.seal").font(.pulse(size: 28)).foregroundColor(Pulse.positive)
            Text("Your days are already tidy").font(.pulse(size: 16, weight: .semibold)).foregroundColor(Pulse.textPrimary)
            Text("No repeated exercises and the order already matches how often you use them.")
                .font(.pulse(size: 13)).foregroundColor(Pulse.textSecondary).multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity).padding(24)
        .background(Pulse.surfaceFallback).clipShape(RoundedRectangle(cornerRadius: Pulse.Radius.md))
    }

    /// Days longer than this get a full review list.
    static let reviewThreshold = 12

    private func usageText(_ n: Int) -> String {
        n == 1 ? Tr.t("used 1 time") : Tr.f("used %lld times", n)
    }

    private func dayCard(_ d: TidyDayPlan) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(Tr.f("Day %@ · %@", d.code, d.name))
                .font(.pulse(size: 16, weight: .bold)).foregroundColor(Pulse.textPrimary)

            if !d.removals.isEmpty || !d.candidates.isEmpty {
                Text("Will be removed").font(.pulse(.caption)).foregroundColor(Pulse.criticalText)
                ForEach(d.candidates) { r in
                    Toggle(isOn: Binding(
                        get: { dupOverrides[TidyDaysEngine.choiceKey(day: d.code, rowId: r.row.rowId)] ?? (r.usage <= 1) },
                        set: { dupOverrides[TidyDaysEngine.choiceKey(day: d.code, rowId: r.row.rowId)] = $0 }
                    )) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(r.row.name).font(.pulse(size: 14, weight: .semibold)).foregroundColor(Pulse.textPrimary)
                            Text(Tr.f("Duplicate of %@ · %@", r.detail, usageText(r.usage)))
                                .font(.pulse(.caption)).foregroundColor(Pulse.textSecondary)
                        }
                    }
                    .tint(Pulse.critical)
                }
                ForEach(d.removals.filter { $0.kind != .duplicate }) { r in
                    HStack(alignment: .top, spacing: 8) {
                        Image(systemName: "minus.circle.fill").foregroundColor(Pulse.critical).font(.pulse(size: 14))
                        VStack(alignment: .leading, spacing: 2) {
                            Text(r.row.name).font(.pulse(size: 14, weight: .semibold)).foregroundColor(Pulse.textPrimary)
                            Text(r.kind == .skipped
                                 ? Tr.f("Often left out (%@) · %@", r.detail, usageText(r.usage))
                                 : Tr.f("Picked by you · %@", usageText(r.usage)))
                                .font(.pulse(.caption)).foregroundColor(Pulse.textSecondary)
                        }
                    }
                }
            }

            if !d.keptDuplicates.isEmpty {
                Text(Tr.f("Kept as is because both copies have history: %@", d.keptDuplicates.joined(separator: ", ")))
                    .font(.pulse(.caption)).foregroundColor(Pulse.warning)
            }

            if d.orderChanged {
                Text("New order (most used first)").font(.pulse(.caption)).foregroundColor(Pulse.energyText)
                let beforeIdx = Dictionary(d.before.enumerated().map { ($1.rowId, $0 + 1) }, uniquingKeysWith: { a, _ in a })
                ForEach(Array(d.after.enumerated()), id: \.element.rowId) { i, r in
                    let was = beforeIdx[r.rowId] ?? (i + 1)
                    HStack(spacing: 8) {
                        Text("\(i + 1)").font(.pulse(.caption)).foregroundColor(Pulse.textTertiary).frame(width: 18)
                        Text(r.name).font(.pulse(size: 14)).foregroundColor(Pulse.textPrimary).lineLimit(1)
                        if r.supersetGroup != nil {
                            Image(systemName: "link").font(.pulse(.caption)).foregroundColor(Pulse.textTertiary)
                        }
                        Spacer(minLength: 4)
                        Text(usageText(d.usage[r.rowId] ?? 0)).font(.pulse(.caption)).foregroundColor(Pulse.textTertiary)
                        if was != i + 1 {
                            Text("\(was) → \(i + 1)").font(.pulse(.caption)).foregroundColor(Pulse.energyText)
                        }
                    }
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Pulse.surfaceFallback)
        .clipShape(RoundedRectangle(cornerRadius: Pulse.Radius.md))
    }

    private static let autoNotePrefixes = ["Restored \u{2014}", "Added to close a volume gap \u{2014}"]

    private func isAutoAdded(_ row: TidyRow) -> Bool {
        Self.autoNotePrefixes.contains { row.notes.hasPrefix($0) }
    }

    private func reviewDetail(_ row: TidyRow, usage: Int) -> String {
        var bits: [String] = []
        if !row.muscleGroup.isEmpty { bits.append(row.muscleGroup) }
        if isAutoAdded(row) { bits.append(Tr.t("added automatically")) }
        bits.append(usageText(usage))
        return bits.joined(separator: " \u{00B7} ")
    }

    private func reviewCard(_ d: TidyDayPlan) -> some View {
        // Rows already marked by a duplicate / skipped rule are handled above.
        let locked = Set(d.removals.filter { $0.kind != .manual }.map { $0.row.rowId })
        let rows = d.before.filter { !locked.contains($0.rowId) }
        let ordered = rows.filter { isAutoAdded($0) } + rows.filter { !isAutoAdded($0) }
        return VStack(alignment: .leading, spacing: 10) {
            Text(Tr.f("Review all %lld exercises", d.before.count))
                .font(.pulse(size: 14, weight: .semibold)).foregroundColor(Pulse.textPrimary)
            Text(Tr.f("Day %@ · %@", d.code, d.name))
                .font(.pulse(.caption)).foregroundColor(Pulse.textSecondary)
            Text("Tick the exercises you want to remove from this day. Your logged workouts are never touched.")
                .font(.pulse(.caption)).foregroundColor(Pulse.textSecondary)
            ForEach(ordered, id: \.rowId) { row in
                reviewRow(row, day: d)
            }
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading)
        .background(Pulse.surfaceFallback).clipShape(RoundedRectangle(cornerRadius: Pulse.Radius.md))
    }

    private func reviewRow(_ row: TidyRow, day d: TidyDayPlan) -> some View {
        let key = TidyDaysEngine.choiceKey(day: d.code, rowId: row.rowId)
        let picked = manualPicks.contains(key)
        return Button {
            if picked { manualPicks.remove(key) } else { manualPicks.insert(key) }
        } label: {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: picked ? "checkmark.square.fill" : "square")
                    .font(.pulse(size: 18))
                    .foregroundColor(picked ? Pulse.critical : Pulse.textTertiary)
                VStack(alignment: .leading, spacing: 2) {
                    Text(row.name).font(.pulse(size: 14, weight: .semibold)).foregroundColor(Pulse.textPrimary)
                    Text(reviewDetail(row, usage: d.usage[row.rowId] ?? 0))
                        .font(.pulse(.caption)).foregroundColor(Pulse.textSecondary)
                }
                Spacer(minLength: 0)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var skippedCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Also remove exercises you keep skipping").font(.pulse(size: 14, weight: .semibold)).foregroundColor(Pulse.textPrimary)
            Text(Tr.f("Suggestions for %@ only. Off by default.", DayText.name(vm.selectedDay.name)))
                .font(.pulse(.caption)).foregroundColor(Pulse.textSecondary)
            ForEach(suggestions) { s in
                Toggle(isOn: Binding(get: { chosenSkips.contains(s.exerciseId) },
                                     set: { on in if on { chosenSkips.insert(s.exerciseId) } else { chosenSkips.remove(s.exerciseId) } })) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(s.name).font(.pulse(size: 14, weight: .semibold)).foregroundColor(Pulse.textPrimary)
                        Text(s.reason).font(.pulse(.caption)).foregroundColor(Pulse.textSecondary)
                    }
                }
                .tint(Pulse.energy)
            }
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading)
        .background(Pulse.surfaceFallback).clipShape(RoundedRectangle(cornerRadius: Pulse.Radius.md))
    }

    private func flagsCard(_ flags: [TidyFlag]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Same exercise, same settings in several days").font(.pulse(size: 14, weight: .semibold)).foregroundColor(Pulse.textPrimary)
            Text("For your information. Nothing here is changed.").font(.pulse(.caption)).foregroundColor(Pulse.textSecondary)
            ForEach(flags) { f in
                Text(Tr.f("%@ · days %@", f.name, f.days.joined(separator: ", ")))
                    .font(.pulse(size: 13)).foregroundColor(Pulse.textPrimary)
            }
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading)
        .background(Pulse.surfaceFallback).clipShape(RoundedRectangle(cornerRadius: Pulse.Radius.md))
    }

    private var applyBar: some View {
        let p = plan
        let removedCount = p.changedDays.reduce(0) { $0 + $1.removals.count }
        let keptCount = p.changedDays.reduce(0) { $0 + $1.after.count }
        return VStack(spacing: 8) {
            if p.hasChanges {
                Text(Tr.f("Remove %lld, keep %lld", removedCount, keptCount))
                    .font(.pulse(.caption)).foregroundColor(Pulse.textSecondary)
            }
            HStack(spacing: 12) {
            Button { dismiss() } label: {
                Text("Cancel").font(.pulse(size: 15, weight: .semibold)).foregroundColor(Pulse.textSecondary)
                    .frame(maxWidth: .infinity, minHeight: 48)
                    .background(Pulse.surfaceElevatedFallback).clipShape(Capsule())
            }
            Button {
                if TidyDaysStore.apply(p, vm: vm, context: context) {
                    Haptics.success()
                    TidyDaysStore.syncWatch(vm: vm)
                    onApplied()
                    dismiss()
                }
            } label: {
                Text("Apply").font(.pulse(size: 15, weight: .bold)).foregroundColor(Pulse.onFill)
                    .frame(maxWidth: .infinity, minHeight: 48)
                    .background(p.hasChanges && !vm.isSessionActive ? Pulse.energy : Pulse.energy.opacity(0.3)).clipShape(Capsule())
            }
            .disabled(!p.hasChanges || vm.isSessionActive)
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 10)
        .background(.ultraThinMaterial)
    }
}

// MARK: - Pre-session banner (only when a tidy would change something)

struct TidyDaysBanner: View {
    let vm: TrainViewModel
    var onOpen: () -> Void
    @Environment(\.modelContext) private var context
    @State private var signature: String? = nil
    @State private var summary = ""

    // Dec 26: an empty Group never fires onAppear/task, so this card never loaded and stayed hidden.
    // A zero-height placeholder shows until the first load; then the card shows or hides as before.
    @State var didAppearOnce = false

    var body: some View {
        Group {
            if !didAppearOnce { Color.clear.frame(height: 0) } else if let sig = signature, !vm.isSessionActive {
                HStack(spacing: 12) {
                    Image(systemName: "sparkles").foregroundColor(Pulse.energy)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Tidy your days?").font(.pulse(size: 14, weight: .semibold)).foregroundColor(Pulse.textPrimary)
                        Text(summary).font(.pulse(.caption)).foregroundColor(Pulse.textSecondary)
                    }
                    Spacer(minLength: 4)
                    Button("Review") { onOpen() }
                        .frame(minHeight: 44)
                        .font(.pulse(size: 13, weight: .bold)).foregroundColor(Pulse.energyText)
                    Button {
                        TidyDaysStore.dismissBanner(signature: sig)
                        withAnimation { signature = nil }
                    } label: {
                        Image(systemName: "xmark").font(.pulse(.caption)).foregroundColor(Pulse.textTertiary)
                            .frame(width: 44, height: 44)
                    }
                    .accessibilityLabel("Dismiss")
                }
                .padding(.horizontal, 14).padding(.vertical, 10)
                .background(Pulse.surfaceFallback)
                .clipShape(RoundedRectangle(cornerRadius: Pulse.Radius.md))
            }
        }
        .task(id: vm.selectedDay.code) { refresh(); didAppearOnce = true }
    }

    private func refresh() {
        let p = TidyDaysStore.makePlan(context: context)
        let longDays = p.days.filter { $0.before.count > TidyDaysView.reviewThreshold }
        let fullSignature = p.signature + (longDays.isEmpty ? "" : "|long:" + longDays.map(\.code).joined(separator: ","))
        guard p.hasChanges || !longDays.isEmpty, !TidyDaysStore.bannerDismissed(for: fullSignature) else { signature = nil; return }
        let removed = p.changedDays.reduce(0) { $0 + $1.removals.count }
        let reordered = p.changedDays.filter(\.orderChanged).count
        var parts: [String] = []
        if removed > 0 { parts.append(Tr.f("%lld repeated to remove", removed)) }
        if reordered > 0 { parts.append(Tr.f("%lld days to reorder", reordered)) }
        if !longDays.isEmpty { parts.append(Tr.f("%lld days with more than 12 exercises", longDays.count)) }
        summary = parts.joined(separator: " · ")
        signature = fullSignature
    }
}

// MARK: - Undo toast

struct TidyUndoToast: View {
    var onUndo: () -> Void
    var onDismiss: () -> Void
    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: "checkmark.circle.fill").foregroundColor(Pulse.positive)
            Text("Days tidied").font(.pulse(size: 14, weight: .semibold)).foregroundColor(Pulse.textPrimary)
            Button("Undo tidy") { onUndo() }
                .font(.pulse(size: 14, weight: .bold)).foregroundColor(Pulse.energyText)
        }
        .padding(.horizontal, 18).padding(.vertical, 12)
        .background(Pulse.surfaceElevatedFallback)
        .clipShape(Capsule())
        .shadow(color: .black.opacity(0.35), radius: 12, y: 4)
        .task {
            try? await Task.sleep(for: .seconds(8))
            onDismiss()
        }
    }
}
