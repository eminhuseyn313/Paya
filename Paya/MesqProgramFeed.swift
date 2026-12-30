import SwiftUI
import SwiftData

// MARK: - Məşq · lower part, design 1A "Proqram lenti" (Emin's pick, Dec 30, Hevy-style)
//
// Spec: /mnt/project-files/paya-redesign-dec30/SEVEN-SCREENS-SPEC.md §1.
//  ① Today's day was missing (only A and C showed): every day is a card, today first.
//  ② Exercise names were cut off: the card shows the day's exercise photos instead.
//  ③ Six same-looking rows: two scannable cards (Hazırlıq with 3 columns, tools with 4 tiles).
//  ④ Set hədəfi sat under the Başla bar: it is a tile in the tools card now; its tile opens the Qeydlər
//     sheet with every row it had (Set hədəfi, Yüngül həftə, Həcm).
// Nothing is removed: every row opens what it opened before.

/// One day of the program as a card for the horizontal feed.
private struct FeedDay: Identifiable {
    let day: DaySnapshot
    let photos: [ExerciseDefinition]
    let count: Int
    let minutes: Int
    let status: Status
    var id: String { day.code }
    enum Status { case today, upcoming(String), done }
}

struct TrainProgramFeed: View {
    let days: [DaySnapshot]
    let selectedCode: String
    let onSelect: (DaySnapshot) -> Void
    var onAll: (() -> Void)? = nil

    @Environment(\.modelContext) private var modelContext
    @State private var feed: [FeedDay] = []

    var body: some View {
        if days.count > 0 {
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
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(alignment: .top, spacing: HomeSpace.gridGap) {
                        ForEach(feed) { item in
                            Button { Haptics.light(); onSelect(item.day) } label: { card(item) }
                                .buttonStyle(PulsePress())
                        }
                    }
                    .padding(.trailing, 16)
                }
                // The row bleeds off the right edge so the next card peeks out.
                .padding(.trailing, -16)
            }
            .task(id: days.map(\.code).joined() + selectedCode) { build() }
        }
    }

    private func card(_ item: FeedDay) -> some View {
        let isToday: Bool = { if case .today = item.status { return true }; return false }()
        return VStack(alignment: .leading, spacing: 8) {
            photoGrid(item)
            Text(verbatim: DayText.name(item.day.name))
                .font(.pulse(size: 15, weight: .bold)).foregroundColor(Pulse.textPrimary)
                .lineLimit(1).minimumScaleFactor(0.85)
            Text(verbatim: NCopy.f("%lld moves · %lld min", "%lld hərəkət · %lld dəq", item.count, item.minutes))
                .font(.pulse(size: 13)).foregroundColor(Pulse.textSecondary)
                .lineLimit(1).minimumScaleFactor(0.85)
            statusChip(item.status)
        }
        .padding(12)
        .frame(width: 168, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Pulse.surfaceFallback))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous)
            .strokeBorder(Pulse.energy, lineWidth: isToday ? 2 : 0))
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    /// 2×2 photos: 4 photos, or 3 and "+N" when the day has more.
    private func photoGrid(_ item: FeedDay) -> some View {
        let showsMore = item.count > 4
        let shown = Array(item.photos.prefix(showsMore ? 3 : 4))
        let cells: [ExerciseDefinition?] = (0..<4).map { $0 < shown.count ? shown[$0] : nil }
        return VStack(spacing: 4) {
            ForEach(0..<2, id: \.self) { row in
                HStack(spacing: 4) {
                    ForEach(0..<2, id: \.self) { col in
                        let i = row * 2 + col
                        cell(i < cells.count ? cells[i] : nil,
                             more: (showsMore && i == 3) ? item.count - 3 : nil,
                             corners: corners(i))
                    }
                }
            }
        }
    }

    private func corners(_ i: Int) -> RectangleCornerRadii {
        let o: CGFloat = 10, n: CGFloat = 4
        switch i {
        case 0: return RectangleCornerRadii(topLeading: o, bottomLeading: n, bottomTrailing: n, topTrailing: n)
        case 1: return RectangleCornerRadii(topLeading: n, bottomLeading: n, bottomTrailing: n, topTrailing: o)
        case 2: return RectangleCornerRadii(topLeading: n, bottomLeading: o, bottomTrailing: n, topTrailing: n)
        default: return RectangleCornerRadii(topLeading: n, bottomLeading: n, bottomTrailing: o, topTrailing: n)
        }
    }

    @ViewBuilder
    private func cell(_ ex: ExerciseDefinition?, more: Int?, corners: RectangleCornerRadii) -> some View {
        let shape = UnevenRoundedRectangle(cornerRadii: corners, style: .continuous)
        if let more {
            Text(verbatim: "+\(more)")
                .font(.pulse(size: 15, weight: .bold)).foregroundColor(Pulse.textPrimary)
                .frame(width: 70, height: 44)
                .background(shape.fill(Pulse.surfaceElevatedFallback))
        } else if let ex {
            let lib = ExerciseLibraryMatcher.match(name: ex.name)
            CachedAsyncImage(url: lib?.thumbnailURL ?? lib?.imageURLs.first, contentMode: .fill,
                             targetSize: CGSize(width: 140, height: 88),
                             localAssetName: lib?.localIllustrationAssetName)
                .frame(width: 70, height: 44)
                .background(Pulse.ink.opacity(0.06))
                .clipShape(shape)
                .accessibilityLabel(Text(verbatim: Tr.exercise(ex.name)))
        } else {
            shape.fill(Pulse.ink.opacity(0.04)).frame(width: 70, height: 44)
        }
    }

    @ViewBuilder
    private func statusChip(_ s: FeedDay.Status) -> some View {
        switch s {
        case .today:
            chip(NCopy.t("Today", "Bu gün"), fg: Pulse.onFill, bg: Pulse.energy)
        case .upcoming(let name):
            chip(name, fg: Pulse.textPrimary, bg: Pulse.surfaceElevatedFallback)
        case .done:
            chip(NCopy.t("Done", "Edildi"), fg: Pulse.positive, bg: Pulse.positive.opacity(0.14))
        }
    }

    private func chip(_ text: String, fg: Color, bg: Color) -> some View {
        Text(verbatim: text)
            .font(.pulse(size: 12, weight: .semibold)).foregroundColor(fg)
            .lineLimit(1)
            .padding(.horizontal, 10).frame(height: 24)
            .background(Capsule().fill(bg))
    }

    /// Small fetches, once per list of days (a handful of rows), not on every redraw.
    private func build() {
        ExerciseDatabase.shared.loadIfNeeded()
        let cal = Calendar.current
        let todayWeekday = cal.component(.weekday, from: .now)
        let weekStart = cal.dateInterval(of: .weekOfYear, for: .now)?.start ?? cal.startOfDay(for: .now)
        // Days done this week (gym sessions only, same rule as the week card).
        var fd = FetchDescriptor<TrainingSession>(predicate: #Predicate { $0.isCompleted && $0.date >= weekStart })
        fd.fetchLimit = 40
        let doneCodes = Set(((try? modelContext.fetch(fd)) ?? []).filter { GymWeek.isGym($0) }.map(\.sessionType))
        let names = ProgressC3L10n.weekdayFull
        var items: [FeedDay] = []
        for day in days {
            let moves = Array(CustomSessionStore.effectiveExercises(forCode: day.code, context: modelContext).prefix(8))
            let sets = moves.reduce(0) { $0 + $1.sets }
            let status: FeedDay.Status
            if day.code == selectedCode && (day.weekday == todayWeekday || day.weekday == 0) && !doneCodes.contains(day.code) {
                status = .today
            } else if doneCodes.contains(day.code) {
                status = .done
            } else {
                let idx = (day.weekday + 5) % 7   // Sunday = 1 → 6, Monday = 2 → 0
                let label = (day.weekday >= 1 && day.weekday <= 7 && idx >= 0 && idx < names.count) ? names[idx]
                    : NCopy.t("Next", "Növbəti")
                status = .upcoming(label)
            }
            items.append(FeedDay(day: day, photos: moves, count: moves.count, minutes: Int(Double(sets) * 2.5), status: status))
        }
        // Today first, then upcoming (by weekday from today), then the days already done.
        func rank(_ f: FeedDay) -> Int {
            switch f.status {
            case .today: return 0
            case .upcoming: return 100 + ((f.day.weekday - todayWeekday + 7) % 7)
            case .done: return 1000
            }
        }
        feed = items.sorted { rank($0) < rank($1) }
    }
}

// MARK: - Hazırlıq card: Qızınma · Hərəkətlilik · Sustur in 3 columns

struct TrainPrepColumns: View {
    let warmupValue: String
    let mobilityDone: Bool
    let mobilityValue: String
    let focusSetUp: Bool
    let focusValue: String
    let onWarmup: () -> Void
    let onMobility: () -> Void
    let onFocus: () -> Void

    var body: some View {
        let doneCount = (mobilityDone ? 1 : 0) + (focusSetUp ? 1 : 0)
        VStack(alignment: .leading, spacing: HomeSpace.gridGap) {
            HStack(alignment: .firstTextBaseline) {
                Text(verbatim: NCopy.t("Prep", "Məşqə hazırlıq"))
                    .font(.pulse(size: 20, weight: .bold)).foregroundColor(Pulse.textPrimary)
                Spacer()
                Text(verbatim: "\(doneCount)/3")
                    .font(.pulse(size: 15, weight: .semibold)).foregroundColor(Pulse.textSecondary)
            }
            HStack(spacing: 0) {
                column(icon: "flame.fill", tint: Pulse.energyText, title: NCopy.t("Warm-up", "Qızınma"),
                       value: warmupValue, valueColor: Pulse.textSecondary, dot: false,
                       label: NCopy.t("Warm-up", "Qızınma"), action: onWarmup)
                column(icon: mobilityDone ? "checkmark" : "figure.flexibility", tint: mobilityDone ? Pulse.positive : Pulse.hydration,
                       title: NCopy.t("Mobility", "Hərəkətlilik"),
                       value: mobilityValue, valueColor: mobilityDone ? Pulse.positive : Pulse.textSecondary, dot: !mobilityDone,
                       label: NCopy.t("Mobility check", "Hərəkətlilik yoxlaması"), action: onMobility)
                column(icon: "moon.fill", tint: Pulse.aiText, title: NCopy.t("Quiet", "Sustur"),
                       value: focusValue, valueColor: Pulse.textSecondary, dot: !focusSetUp,
                       label: NCopy.t("Quiet apps in workouts", "Məşqdə tətbiqləri sustur"), action: onFocus)
            }
            .padding(.vertical, 12)
            .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Pulse.surfaceFallback))
        }
    }

    private func column(icon: String, tint: Color, title: String, value: String, valueColor: Color, dot: Bool,
                        label: String, action: @escaping () -> Void) -> some View {
        Button { Haptics.light(); action() } label: {
            VStack(spacing: 6) {
                Image(systemName: icon).font(.pulse(size: 16, weight: .semibold)).foregroundColor(tint)
                    .frame(width: 38, height: 38)
                    .background(Circle().fill(tint.opacity(0.18)))
                Text(verbatim: title).font(.pulse(size: 14, weight: .semibold)).foregroundColor(Pulse.textPrimary)
                    .lineLimit(1).minimumScaleFactor(0.8)
                HStack(spacing: 4) {
                    Text(verbatim: value).font(.pulse(size: 13)).foregroundColor(valueColor)
                        .lineLimit(1).minimumScaleFactor(0.8)
                    if dot { Circle().fill(Pulse.energy).frame(width: 7, height: 7) }
                }
            }
            .frame(maxWidth: .infinity, minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(PulsePress())
        .accessibilityLabel(Text(verbatim: label + ", " + value))
    }
}

// MARK: - Tools card: Plan və məşqçi · Mənim yolum · Kitabxana · Set hədəfi

struct TrainToolsCard: View {
    let planDot: Bool
    let libraryCount: Int
    let setTarget: String?
    let onPlan: () -> Void
    let onJourney: () -> Void
    let onLibrary: () -> Void
    let onNotes: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            tile("list.bullet.clipboard.fill", Pulse.energyText, NCopy.t("Plan & coach", "Plan və məşqçi"), nil, dot: planDot, action: onPlan)
            tile("chart.line.uptrend.xyaxis", Pulse.aiText, NCopy.t("My journey", "Mənim yolum"), nil, action: onJourney)
            tile("books.vertical.fill", Pulse.hydration, NCopy.t("Library", "Kitabxana"),
                 libraryCount > 0 ? libraryCount.formatted() : nil, action: onLibrary)
            tile("target", Pulse.aiText, NCopy.t("Set target", "Set hədəfi"), setTarget, action: onNotes)
        }
        .padding(.vertical, 12).padding(.horizontal, 6)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Pulse.surfaceFallback))
    }

    private func tile(_ icon: String, _ tint: Color, _ title: String, _ value: String?, dot: Bool = false,
                      action: @escaping () -> Void) -> some View {
        Button { Haptics.light(); action() } label: {
            VStack(spacing: 6) {
                Image(systemName: icon).font(.pulse(size: 22, weight: .semibold)).foregroundColor(tint)
                    .frame(height: 26)
                    .overlay(alignment: .topTrailing) {
                        if dot { Circle().fill(Pulse.energy).frame(width: 7, height: 7).offset(x: 6, y: -2) }
                    }
                Text(verbatim: title).font(.pulse(size: 12, weight: .semibold)).foregroundColor(Pulse.textPrimary)
                    .multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.85)
                if let value {
                    Text(verbatim: value).font(.pulse(size: 12)).foregroundColor(Pulse.textSecondary)
                        .lineLimit(1).minimumScaleFactor(0.8)
                }
            }
            .frame(maxWidth: .infinity, minHeight: 64, alignment: .top)
            .contentShape(Rectangle())
        }
        .buttonStyle(PulsePress())
        .accessibilityLabel(Text(verbatim: title + (value.map { ", " + $0 } ?? "")))
    }
}

/// The Qeydlər sheet: the same rows the QEYDLƏR card had (Set hədəfi, Yüngül həftə, Həcm), each opening its card.
struct TrainNotesSheet: View {
    var onDeloadChanged: () -> Void
    var body: some View {
        NutritionCardSheet(title: NCopy.t("Notes", "Qeydlər")) {
            TrainNotesCard(onDeloadChanged: onDeloadChanged, startOpen: "target")
        }
    }
}

// MARK: - Dec 30 (Emin's pick 12 B): week dots and muscle tags for the day name

/// One dot per program day this week: done = green, today / next = green with an orange ring, not yet = dim teal.
struct TrainWeekDots: View {
    let days: [DaySnapshot]
    let selectedCode: String
    @Environment(\.modelContext) private var modelContext
    @State private var done: Set<String> = []

    var body: some View {
        HStack(spacing: 5) {
            ForEach(days, id: \.code) { d in
                let isDone = done.contains(d.code)
                let isNext = !isDone && d.code == selectedCode
                Circle()
                    .fill(isDone || isNext ? Pulse.positive : Color.adaptive(dark: "2f4a46", light: "C9DCD8"))
                    .frame(width: 9, height: 9)
                    .overlay(Circle().stroke(Pulse.energy, lineWidth: isNext ? 2 : 0).frame(width: 13, height: 13))
                    .frame(width: 13, height: 13)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: NCopy.f("%lld of %lld done this week", "Bu həftə %lld / %lld edildi", done.count, days.count)))
        .task(id: days.map(\.code).joined() + selectedCode) { load() }
    }

    /// Small fetch: this week's finished gym workouts (same rule as the program feed).
    private func load() {
        let cal = Calendar.current
        let weekStart = cal.dateInterval(of: .weekOfYear, for: .now)?.start ?? cal.startOfDay(for: .now)
        var fd = FetchDescriptor<TrainingSession>(predicate: #Predicate { $0.isCompleted && $0.date >= weekStart })
        fd.fetchLimit = 40
        let codes = Set(days.map(\.code))
        done = Set(((try? modelContext.fetch(fd)) ?? []).filter { GymWeek.isGym($0) }.map(\.sessionType)).intersection(codes)
    }
}

/// Up to 3 muscle names as small chips ("Kürək · Bel · Triceps").
struct TrainMuscleTags: View {
    let tags: [String]

    var body: some View {
        if !tags.isEmpty {
            HStack(spacing: 6) {
                ForEach(tags, id: \.self) { t in
                    Text(verbatim: t)
                        .font(.pulse(size: 13, weight: .semibold))
                        .foregroundColor(Color.adaptive(dark: "9fe3d6", light: "0F6B5E"))
                        .lineLimit(1)
                        .padding(.horizontal, 8).frame(height: 24)
                        .background(Capsule().fill(Color.adaptive(dark: "1c3236", light: "E1F2EE")))
                }
            }
        }
    }
}
