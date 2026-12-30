import SwiftUI
import SwiftData

// MARK: - Məşq tab · Dec 30 redesign (Emin: "Dizayn: Bəyəndim", Qızınma / Qeyd kartları / Yol xəritəsi: Birləşdir)
// Pieces for the first screen of the Məşq tab, built from mock v2 ("1 · Məşq"):
//   • TrainPhotoStrip: today's moves as real library photos (first 4 + "+N"), like Strong / Fitbod.
//   • TrainEmptyWorkoutButton: "+ Boş məşq başla" (tester: "Start empty workout tapa bilmədim").
//   • TrainProgramDays: the other days of the program as cards (name + first moves).
//   • TrainShortRows: Qızınma (one sheet: dynamic + general + smart warm-up), Hərəkətlilik yoxlaması.
//   • TrainNotesCard: Set hədəfi + Yüngül həftə + Həcm in one "Qeydlər" card, one line each, tap to open.
// Nothing was removed: every old card still opens from its line, with all of its buttons.

/// Today's moves as photos. Small decode size, no animation, so it stays light.
struct TrainPhotoStrip: View {
    let exercises: [ExerciseDefinition]

    var body: some View {
        let shown = Array(exercises.prefix(4))
        let extra = exercises.count - shown.count
        HStack(spacing: 8) {
                ForEach(shown, id: \.id) { ex in
                    let lib = ExerciseLibraryMatcher.match(name: ex.name)
                    CachedAsyncImage(url: lib?.thumbnailURL ?? lib?.imageURLs.first, contentMode: .fill,
                                     targetSize: CGSize(width: 120, height: 120),
                                     localAssetName: lib?.localIllustrationAssetName)
                        .frame(width: 56, height: 56)
                        .background(Pulse.ink.opacity(0.06))
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                        .accessibilityLabel(Text(verbatim: Tr.exercise(ex.name)))
                }
                if extra > 0 {
                    Text(verbatim: "+\(extra)")
                        .font(.pulse(size: 15, weight: .bold)).foregroundColor(Pulse.textSecondary)
                        .frame(width: 56, height: 56)
                        .background(RoundedRectangle(cornerRadius: 12).fill(Pulse.ink.opacity(0.06)))
                }
                Spacer(minLength: 0)
        }
        // Dec 30 (2B ②: "8 hərəkət · 25 set" sat under the photos): the strip keeps its own 56 pt height and
        // clips, so the line below always starts under it.
        .frame(height: 56)
        .clipped()
        .accessibilityElement(children: .combine)
        .onAppear { ExerciseDatabase.shared.loadIfNeeded() }   // Dec 30: photos need the exercise library; it was only loaded when the library screen opened
    }
}

/// Dec 30 (Emin, 2B ③): one "Variant" row on the workout card: "Tam · 62 dəq" and "Dəyiş". Opens the sheet with
/// Yüngül / Tam / Bərpa and the time chips. Whole row is one button.
struct TrainVariantRow: View {
    let value: String
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: "slider.horizontal.3")
                    .font(.pulse(size: 18, weight: .semibold)).foregroundColor(Pulse.recovery)
                VStack(alignment: .leading, spacing: 1) {
                    Text(verbatim: NCopy.t("Variant", "Variant"))
                        .font(.pulse(size: 12)).foregroundColor(Pulse.textSecondary)
                    Text(verbatim: value)
                        .font(.pulse(size: 15, weight: .bold)).foregroundColor(Pulse.textPrimary)
                        .lineLimit(1).minimumScaleFactor(0.85)
                }
                Spacer(minLength: 8)
                Text(verbatim: NCopy.t("Change", "Dəyiş"))
                    .font(.pulse(size: 14, weight: .semibold)).foregroundColor(Pulse.recovery)
            }
            .padding(.horizontal, 16)
            .frame(maxWidth: .infinity, minHeight: 52)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.adaptive(dark: "0F1D22", light: "E8F1F1")))
            .contentShape(Rectangle())
        }
        .buttonStyle(PulsePress())
        .accessibilityLabel(Text(verbatim: NCopy.t("Variant", "Variant") + ", " + value))
        .accessibilityHint(Text(verbatim: NCopy.t("Change", "Dəyiş")))
    }
}

/// "+ Boş məşq başla": a workout with no plan. Picks the first move, then the session starts.
struct TrainEmptyWorkoutButton: View {
    let action: () -> Void
    var body: some View {
        Button { Haptics.light(); action() } label: {
            HStack(spacing: 8) {
                Image(systemName: "plus").font(.pulse(size: 15, weight: .bold))
                Text(verbatim: NCopy.t("Start empty workout", "Boş məşq başla"))
                    .font(.pulse(size: 15, weight: .semibold))
            }
            .foregroundColor(Pulse.textPrimary)
            .frame(maxWidth: .infinity, minHeight: 48)
            .background(RoundedRectangle(cornerRadius: Pulse.Radius.md).fill(Pulse.ink.opacity(0.06)))
            .overlay(RoundedRectangle(cornerRadius: Pulse.Radius.md)
                .stroke(Pulse.textTertiary.opacity(0.4), style: StrokeStyle(lineWidth: 1, dash: [5, 4])))
        }
        .buttonStyle(PulsePress())
    }
}

/// "Proqramın": the other days as cards. A tap shows that day above (same as the week strip).
struct TrainProgramDays: View {
    let days: [DaySnapshot]
    let selectedCode: String
    let onSelect: (DaySnapshot) -> Void

    @Environment(\.modelContext) private var modelContext
    @State private var firstMoves: [String: String] = [:]

    private var others: [DaySnapshot] { days.filter { $0.code != selectedCode } }

    var onAll: (() -> Void)? = nil

    var body: some View {
        if !others.isEmpty {
            // Dec 30 (Emin: "Bad design still"): the approved mock's "Proqramın" tiles, 2 per row,
            // instead of full-width list cards. A tap still shows that day above.
            VStack(alignment: .leading, spacing: HomeSpace.gridGap) {
                HStack(alignment: .firstTextBaseline) {
                    Text(verbatim: NCopy.t("Your program", "Proqramın"))
                        .font(.pulse(size: 20, weight: .bold)).foregroundColor(Pulse.textPrimary)
                    Spacer()
                    if let onAll {
                        Button { Haptics.light(); onAll() } label: {
                            Text(verbatim: NCopy.t("All", "Hamısı"))
                                .font(.pulse(size: 15, weight: .semibold)).foregroundColor(Pulse.energyText)
                                .frame(minHeight: 44)
                        }
                        .buttonStyle(.plain)
                    }
                }
                LazyVGrid(columns: [GridItem(.flexible(), spacing: HomeSpace.gridGap),
                                    GridItem(.flexible(), spacing: HomeSpace.gridGap)],
                          spacing: HomeSpace.gridGap) {
                    ForEach(others, id: \.code) { day in
                        Button { Haptics.light(); onSelect(day) } label: {
                            VStack(alignment: .leading, spacing: 6) {
                                Capsule().fill(day.color).frame(width: 24, height: 4)
                                Text(verbatim: DayText.name(day.name))
                                    .font(.pulse(size: 15, weight: .semibold)).foregroundColor(Pulse.textPrimary)
                                    .lineLimit(1).minimumScaleFactor(0.85)
                                Text(verbatim: firstMoves[day.code] ?? DayText.focus(day.focus))
                                    .font(.pulse(size: 13)).foregroundColor(Pulse.textSecondary)
                                    .lineLimit(2).multilineTextAlignment(.leading)
                                Spacer(minLength: 0)
                            }
                            .frame(maxWidth: .infinity, minHeight: 96, alignment: .topLeading)
                            .padding(HomeSpace.gridGap)
                            .pulseSurface(padding: 0)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(PulsePress())
                    }
                }
            }
            .task(id: days.map(\.code).joined()) { loadFirstMoves() }
        }
    }

    /// Small fetch, once per list of days (a handful of rows), not on every redraw.
    private func loadFirstMoves() {
        var map: [String: String] = [:]
        for day in others {
            let names = CustomSessionStore.effectiveExercises(forCode: day.code, context: modelContext)
                .prefix(3).map { Tr.exercise($0.name) }
            if !names.isEmpty { map[day.code] = names.joined(separator: " · ") }
        }
        firstMoves = map
    }
}

/// One short row: icon, title, small value, chevron.
struct TrainShortRow: View {
    let icon: String
    let tint: Color
    let title: String
    var value: String? = nil
    var dot = false
    var grouped = true
    let action: () -> Void

    var body: some View {
        TrainLinkRow(icon: icon, tint: tint, title: title, value: value, dot: dot, grouped: grouped, action: action)
    }
}

/// Qızınma, merged (Emin: "Birləşdir"): the dynamic warm-up, the general warm-up and the smart warm-up sets
/// in one sheet, three sections. Each section is the same card as before, opened.
struct TrainWarmupSheet: View {
    var vm: TrainViewModel

    var body: some View {
        NutritionCardSheet(title: NCopy.t("Warm-up", "Qızınma")) {
            VStack(spacing: 0) {   // Dec 30 spacing rule: gap only below views that show
                Group {
                DynamicWarmUpCard()
                WarmupCard(routine: DynamicWarmup.routine(dayName: vm.selectedDay.name, exercises: vm.orderedExercises),
                           sessionColor: vm.selectedDay.color, startExpanded: true)
                SmartWarmUpCard(exercises: vm.orderedExercises, previousData: vm.previousSessionData, startExpanded: true)
                            }
                .homeSlot()
            }
        }
    }
}

/// Qeydlər, merged (Emin: "Birləşdir"): set target, light week and volume in one card.
/// Each line opens the full card it came from (with its buttons) right under it.
struct TrainNotesCard: View {
    var onDeloadChanged: () -> Void
    /// Dec 30 (1A): opened from the Set hədəfi tile, the sheet shows the set target opened.
    var startOpen: String? = nil

    @Environment(\.modelContext) private var modelContext
    @State private var open: String? = nil
    @State private var deload: DeloadEngine.Suggestion? = nil
    @State private var volume: VolumeAlertEngine.Alert? = nil
    @State private var loaded = false

    private var setTarget: String? {
        AdaptiveStore.current().map { Tr.t(AdaptiveCopy.setTarget(level: $0.level)) }
    }
    private var deloadLine: String? {
        if DeloadEngine.isDeloadActive { return NCopy.t("Light week is on", "Yüngül həftə gedir") }
        if let d = deload, d.isDue { return NCopy.f("%lld weeks in a row · time for a light week", "%lld həftə ardıcıl · yüngül həftə vaxtıdır", d.weeksTrained) }
        return nil
    }
    private var volumeLine: String? {
        switch volume {
        case .some(.drop(_, _, let pct)): return NCopy.f("%lld%% less than usual", "Adi həftədən %lld%% az", Int(pct.rounded()))
        case .some(.spike(_, _, let pct)): return NCopy.f("%lld%% more than usual", "Adi həftədən %lld%% çox", Int(pct.rounded()))
        case .none: return nil
        }
    }

    var body: some View {
        let hasAny = setTarget != nil || deloadLine != nil || volumeLine != nil
        Group {
            if hasAny {
                VStack(alignment: .leading, spacing: 0) {
                    Text(verbatim: NCopy.t("NOTES", "QEYDLƏR"))
                        .font(.pulse(size: 13, weight: .semibold)).foregroundColor(Pulse.textSecondary)
                        .padding(.bottom, 6)
                    if let t = setTarget {
                        line("target", Pulse.ai, NCopy.t("Set target", "Set hədəfi"), t, key: "target")
                        if open == "target" { AdaptiveWorkoutNote().padding(.bottom, 8) }
                    }
                    if let t = deloadLine {
                        line("leaf.fill", Color(hex: "0891B2"), NCopy.t("Light week", "Yüngül həftə"), t, key: "deload")
                        if open == "deload" { DeloadCard(onChanged: { onDeloadChanged(); reload() }).padding(.bottom, 8) }
                    }
                    if let t = volumeLine {
                        line("chart.bar.fill", Pulse.warning, NCopy.t("Volume", "Cəmi yük"), t, key: "volume")
                        if open == "volume" { VolumeAlertCard().padding(.bottom, 8) }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .pulseSurface()
            } else if !loaded {
                Color.clear.frame(height: 0)
            }
        }
        .task {
            if open == nil, let startOpen { open = startOpen }
            try? await Task.sleep(nanoseconds: 150_000_000); guard !Task.isCancelled else { return }; reload()
        }
    }

    private func reload() {
        deload = DeloadEngine.evaluate(context: modelContext)
        volume = VolumeAlertEngine.evaluate(context: modelContext)
        loaded = true
    }

    private func line(_ icon: String, _ tint: Color, _ title: String, _ value: String, key: String) -> some View {
        Button {
            Haptics.select()
            withAnimation(Pulse.Motion.standard) { open = (open == key) ? nil : key }
        } label: {
            HStack(spacing: 10) {
                Image(systemName: icon).font(.pulse(size: 15, weight: .semibold)).foregroundColor(tint).frame(width: 24)
                Text(verbatim: title).font(.pulse(size: 15, weight: .semibold)).foregroundColor(Pulse.textPrimary)
                Spacer(minLength: 6)
                Text(verbatim: value).font(.pulse(size: 13)).foregroundColor(Pulse.textSecondary)
                    .lineLimit(1).minimumScaleFactor(0.85)
                Image(systemName: open == key ? "chevron.up" : "chevron.down")
                    .font(.pulse(size: 12, weight: .bold)).foregroundColor(Pulse.textTertiary)
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// The three Dec 30 sheets of the Məşq tab, kept out of PulseTrainView's long modifier chain.
struct MesqExtraSheets: ViewModifier {
    @Binding var showEmpty: Bool
    @Binding var showFocus: Bool
    @Binding var showWarmup: Bool
    let vm: TrainViewModel?
    let onPicked: (Exercise) -> Void

    func body(content: Content) -> some View {
        content
            .sheet(isPresented: $showEmpty) {
                LibraryPickerSheet(addedNames: []) { picked in onPicked(picked) }
            }
            .sheet(isPresented: $showFocus) { FocusModeSettingsView() }
            .sheet(isPresented: $showWarmup) {
                if let vm { TrainWarmupSheet(vm: vm) }
            }
    }
}

// MARK: - Proqram tab · Dec 30 design A (Emin: "Proqram dizaynı: A", "Alətlər: Kafel")
// Strong / Hevy style: the program on top, each day as a card with its moves' photos, the tools as tiles.

/// Top card: how many days, block week, a thin progress bar, and "Dəyiş" (choose · import · check).
struct ProgramHeaderCard: View {
    let dayCount: Int
    let blockWeek: Int?
    let onTool: (TrainToolsSheet.Tool) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: NCopy.t("YOUR PROGRAM", "PROQRAMIN"))
                        .font(.pulse(size: 13, weight: .semibold)).foregroundColor(Pulse.textSecondary)
                    Text(verbatim: NCopy.f("%lld days a week", "Həftədə %lld gün", dayCount))
                        .font(.pulse(size: 20, weight: .bold, design: .rounded)).foregroundColor(Pulse.textPrimary)
                    if let w = blockWeek {
                        Text(verbatim: NCopy.f("Block · week %lld / %lld", "Blok · həftə %lld / %lld", w, PeriodizationEngine.suggestedBlockWeeks))
                            .font(.pulse(size: 14)).foregroundColor(Pulse.textSecondary)
                    }
                }
                Spacer(minLength: 8)
                Menu {
                    Button { onTool(.chooseProgram) } label: { Label(Tr.t("Choose a Program"), systemImage: "list.bullet.rectangle") }
                    Button { onTool(.importProgram) } label: { Label(NoopL10n.t("Import a program"), systemImage: "square.and.arrow.down") }
                    Button { onTool(.checkup) } label: { Label(Tr.t("Program Check-up"), systemImage: "stethoscope") }
                } label: {
                    Text(verbatim: NCopy.t("Change", "Dəyiş"))
                        .font(.pulse(size: 15, weight: .bold)).foregroundColor(Pulse.energyText)
                        .frame(minWidth: 44, minHeight: 44)
                }
            }
            if let w = blockWeek {
                GeometryReader { g in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Pulse.ink.opacity(0.08))
                        Capsule().fill(Pulse.energy)
                            .frame(width: g.size.width * min(1, CGFloat(w) / CGFloat(max(1, PeriodizationEngine.suggestedBlockWeeks))))
                    }
                }
                .frame(height: 6)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Pulse.surfaceFallback, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }
}

/// "Günlər": every day of the program as a card (colour bar, name, weekday, moves, photos).
struct ProgramDayCards: View {
    let days: [DaySnapshot]
    let onOpen: (DaySnapshot) -> Void
    let onEdit: () -> Void

    @Environment(\.modelContext) private var modelContext
    @State private var info: [String: [ExerciseDefinition]] = [:]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(verbatim: NCopy.t("Days", "Günlər"))
                    .font(.pulse(size: 20, weight: .bold)).foregroundColor(Pulse.textPrimary)
                Spacer()
                Button(NCopy.t("Edit", "Dəyiş")) { Haptics.light(); onEdit() }
                    .font(.pulse(size: 15, weight: .semibold)).foregroundColor(Pulse.energyText)
                    .frame(minHeight: 44)
            }
            ForEach(days, id: \.code) { day in
                Button { Haptics.light(); onOpen(day) } label: { card(day) }
                    .buttonStyle(PulsePress())
            }
            Button { Haptics.light(); onEdit() } label: {
                Text(verbatim: NCopy.t("+ Add a day", "+ Gün əlavə et"))
                    .font(.pulse(size: 15, weight: .semibold)).foregroundColor(Pulse.textPrimary)
                    .frame(maxWidth: .infinity, minHeight: 48)
                    .overlay(RoundedRectangle(cornerRadius: 16)
                        .stroke(Pulse.textTertiary.opacity(0.5), style: StrokeStyle(lineWidth: 1, dash: [5, 4])))
            }
            .buttonStyle(PulsePress())
        }
        .task(id: days.map(\.code).joined()) { load() }
        .onAppear { ExerciseDatabase.shared.loadIfNeeded() }   // Dec 30: photos need the exercise library; it was only loaded when the library screen opened
    }

    private func card(_ day: DaySnapshot) -> some View {
        // Dec 30 (screenshot "26 hərəkət · ~225 dəq"): a workout uses at most 8 moves of the day (the rest wait
        // in the day's list), so the card counts what a workout really is.
        let moves = Array((info[day.code] ?? []).prefix(8))
        let sets = moves.reduce(0) { $0 + $1.sets }
        let place = (days.firstIndex { $0.code == day.code } ?? 0) + 1
        return HStack(spacing: 12) {
            // Dec 30 (Emin's pick 12 B): number badge in the day's colour, the day name, then its top muscles.
            Text(verbatim: "\(place)")
                .font(.pulse(size: 15, weight: .heavy)).foregroundColor(Pulse.onFill)
                .frame(width: 32, height: 32).background(Circle().fill(day.color))
                .frame(maxHeight: .infinity, alignment: .top)
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(verbatim: DayText.name(day.name))
                        .font(.pulse(size: 16, weight: .bold)).foregroundColor(Pulse.textPrimary).lineLimit(1)
                    if let wd = weekdayShort(day.weekday) {
                        Text(verbatim: wd)
                            .font(.pulse(size: 13, weight: .bold)).foregroundColor(Pulse.textSecondary)
                            .padding(.horizontal, 7).padding(.vertical, 2)
                            .background(Capsule().fill(Pulse.ink.opacity(0.07)))
                    }
                }
                if !moves.isEmpty {
                    Text(verbatim: DayText.tags(moves).joined(separator: " · "))
                        .font(.pulse(size: 13, weight: .semibold)).foregroundColor(Color.adaptive(dark: "9fe3d6", light: "0F6B5E"))
                        .lineLimit(1)
                }
                Text(verbatim: moves.isEmpty ? DayText.focus(day.focus)
                     : NCopy.f("%lld moves · ~%lld min", "%lld hərəkət · ~%lld dəq", moves.count, Int(Double(sets) * 2.5)))
                    .font(.pulse(size: 13)).foregroundColor(Pulse.textSecondary).lineLimit(1)
                if !moves.isEmpty {
                    HStack(spacing: 4) {
                        ForEach(Array(moves.prefix(4)), id: \.id) { ex in
                            let lib = ExerciseLibraryMatcher.match(name: ex.name)
                            CachedAsyncImage(url: lib?.thumbnailURL ?? lib?.imageURLs.first, contentMode: .fill,
                                             targetSize: CGSize(width: 90, height: 90),
                                             localAssetName: lib?.localIllustrationAssetName)
                                .frame(width: 40, height: 40)
                                .background(Pulse.ink.opacity(0.06))
                                .clipShape(RoundedRectangle(cornerRadius: 10))
                        }
                    }
                    .padding(.top, 2)
                }
            }
            Spacer(minLength: 4)
            Image(systemName: "chevron.right").font(.pulse(size: 13, weight: .bold)).foregroundColor(Pulse.textTertiary)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Pulse.surfaceFallback, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .contentShape(Rectangle())
    }

    /// Calendar weekday (1 = Sunday) → short name in the app language.
    private func weekdayShort(_ wd: Int) -> String? {
        guard (1...7).contains(wd) else { return nil }
        let az = ["B", "B.e", "Ç.a", "Ç", "C.a", "C", "Ş"]
        let en = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]
        return NCopy.t(en[wd - 1], az[wd - 1])
    }

    /// A handful of small fetches, once per list of days.
    private func load() {
        var map: [String: [ExerciseDefinition]] = [:]
        for d in days { map[d.code] = CustomSessionStore.effectiveExercises(forCode: d.code, context: modelContext) }
        info = map
    }
}

/// "Alətlər" as tiles (Emin: "Alətlər: Kafel"). Same tools as the ••• menu.
struct ProgramToolTiles: View {
    let onTool: (TrainToolsSheet.Tool) -> Void

    private var tools: [(TrainToolsSheet.Tool, String, String)] {
        var t: [(TrainToolsSheet.Tool, String, String)] = [
            (.chooseProgram, "list.bullet.rectangle", Tr.t("Choose a Program")),
            (.importProgram, "square.and.arrow.down", NoopL10n.t("Import a program")),
            (.checkup, "stethoscope", Tr.t("Program Check-up")),
            (.manageDays, "calendar", Tr.t("Manage Training Days")),
            (.customize, "slider.horizontal.3", Tr.t("Customize Exercises")),
            (.tidyDays, "wand.and.stars", Tr.t("Tidy my days")),
        ]
        if TidyDaysStore.hasBackup { t.append((.undoTidy, "arrow.uturn.backward", Tr.t("Undo tidy"))) }
        t.append((.logPast, "clock.arrow.circlepath", Tr.t("Log Past Workout")))
        return t
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(verbatim: NCopy.t("Tools", "Alətlər"))
                .font(.pulse(size: 20, weight: .bold)).foregroundColor(Pulse.textPrimary)
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)],
                      spacing: 8) {
                ForEach(Array(tools.enumerated()), id: \.offset) { _, item in
                    Button { Haptics.select(); onTool(item.0) } label: {
                        VStack(spacing: 6) {
                            Image(systemName: item.1).font(.pulse(size: 18, weight: .semibold)).foregroundColor(Pulse.energyText)
                            Text(verbatim: item.2)
                                .font(.pulse(size: 13, weight: .semibold)).foregroundColor(Pulse.textPrimary)
                                .multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.85)
                        }
                        .padding(8)
                        .frame(maxWidth: .infinity, minHeight: 76)
                        .background(Pulse.surfaceFallback, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    }
                    .buttonStyle(PulsePress())
                }
            }
        }
    }
}
