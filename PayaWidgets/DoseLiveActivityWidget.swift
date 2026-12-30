import ActivityKit
import AppIntents
import WidgetKit
import SwiftUI

// MARK: - Dose reminder Live Activity (backlog wave 2, item 3 · approved by Emin Dec 23)
// Widget-side contract copy + view. The Take button runs TakeDoseIntent in the app
// (Paya/DoseLiveActivity.swift); this copy only lets Button(intent:) compile.
// The card can start ahead of the dose: while `dueAt` is in the future it counts down
// ("next"); at `dueAt` iOS marks it stale and redraws it as "due" without the app.

struct DoseActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var slotId: String
        var name: String
        var dose: String
        var timeText: String
        var colorHex: String
        var taken: Bool
        var takenAt: Date?
        // Added Dec 23 (optional, so a card started by the previous build still opens).
        var dueAt: Date? = nil
        var more: Int? = nil
    }
    var kind: String
}

struct TakeDoseIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "Take dose"
    static var isDiscoverable: Bool = false
    @Parameter(title: "Dose") var slotId: String
    init() { self.slotId = "" }
    init(slotId: String) { self.slotId = slotId }
    func perform() async throws -> some IntentResult { .result() }
}

struct DoseLiveActivityWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: DoseActivityAttributes.self) { context in
            DoseLockView(state: context.state, isStale: context.isStale)
                .padding(14)
                .activityBackgroundTint(Color.black.opacity(0.55))
        } dynamicIsland: { context in
            let c = Color(doseHex: context.state.colorHex)
            let ahead = doseIsAhead(context.state, isStale: context.isStale)
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    CapsuleIcon(color: c).frame(width: 40, height: 40).padding(.leading, 4)
                }
                DynamicIslandExpandedRegion(.center) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(context.state.name).font(.system(size: 16, weight: .semibold)).lineLimit(1)
                        Text("\(context.state.timeText) · \(context.state.dose)")
                            .font(.system(size: 13)).foregroundColor(.white.opacity(0.75)).lineLimit(1)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    if ahead, let due = context.state.dueAt {
                        Text(due, style: .timer).font(.system(size: 13, weight: .semibold).monospacedDigit())
                            .multilineTextAlignment(.trailing).frame(maxWidth: 70)
                    }
                }
                DynamicIslandExpandedRegion(.bottom) {
                    if context.state.taken {
                        Label(DoseText.t("Taken"), systemImage: "checkmark.circle.fill")
                            .font(.system(size: 15, weight: .semibold)).foregroundColor(.green)
                    } else {
                        TakeButton(slotId: context.state.slotId, tint: c, height: 40)
                    }
                }
            } compactLeading: {
                CapsuleIcon(color: c).frame(width: 22, height: 22)
            } compactTrailing: {
                if context.state.taken {
                    Image(systemName: "checkmark").foregroundColor(.green)
                } else {
                    Text(context.state.timeText).font(.system(size: 13, weight: .semibold).monospacedDigit()).lineLimit(1)
                }
            } minimal: {
                CapsuleIcon(color: c).frame(width: 20, height: 20)
            }
        }
    }
}

/// True while the dose is still ahead (the card started early and counts down).
private func doseIsAhead(_ s: DoseActivityAttributes.ContentState, isStale: Bool) -> Bool {
    guard !s.taken, !isStale, let due = s.dueAt else { return false }
    return due > Date()
}

private struct DoseLockView: View {
    let state: DoseActivityAttributes.ContentState
    var isStale: Bool = false
    var body: some View {
        let c = Color(doseHex: state.colorHex)
        let ahead = doseIsAhead(state, isStale: isStale)
        VStack(spacing: 10) {
            HStack(spacing: 12) {
                CapsuleIcon(color: c).frame(width: 44, height: 44)
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 8) {
                        Text(state.name).font(.system(size: 16, weight: .semibold)).lineLimit(1)
                        if !state.taken {
                            Text(ahead ? DoseText.t("NEXT") : DoseText.t("DUE")).font(.system(size: 11, weight: .bold))
                                .padding(.horizontal, 6).padding(.vertical, 2)
                                .background((ahead ? Color.white.opacity(0.18) : Color.red.opacity(0.25)), in: Capsule())
                        }
                        if let more = state.more, more > 0, !state.taken {
                            Text("+\(more)").font(.system(size: 12, weight: .semibold)).foregroundColor(.white.opacity(0.75))
                        }
                    }
                    Text("\(state.timeText) · \(state.dose)").font(.system(size: 13)).foregroundColor(.white.opacity(0.75)).lineLimit(1)
                }
                Spacer()
                if state.taken, let at = state.takenAt {
                    Label(at.formatted(date: .omitted, time: .shortened), systemImage: "checkmark.circle.fill")
                        .font(.system(size: 15, weight: .semibold)).foregroundColor(.green)
                } else if ahead, let due = state.dueAt {
                    Text(due, style: .timer).font(.system(size: 15, weight: .semibold).monospacedDigit())
                        .multilineTextAlignment(.trailing).frame(maxWidth: 90)
                }
            }
            if !state.taken { TakeButton(slotId: state.slotId, tint: c, height: 42) }
        }
    }
}

private struct TakeButton: View {
    let slotId: String
    let tint: Color
    let height: CGFloat
    var body: some View {
        Button(intent: TakeDoseIntent(slotId: slotId)) {
            Text(DoseText.t("Take")).font(.system(size: 16, weight: .bold))
                .frame(maxWidth: .infinity, minHeight: height)
        }
        .buttonStyle(.borderedProminent)
        .tint(tint)
    }
}

/// A two-colour capsule, the same shape as on the app's dose cards.
struct CapsuleIcon: View {
    let color: Color
    var body: some View {
        GeometryReader { g in
            let w = g.size.width * 0.86, h = g.size.width * 0.42
            HStack(spacing: 0) {
                color
                Color.white.opacity(0.92)
            }
            .frame(width: w, height: h)
            .clipShape(Capsule())
            .rotationEffect(.degrees(-35))
            .frame(width: g.size.width, height: g.size.height)
        }
        .accessibilityHidden(true)
    }
}

enum DoseText {
    private static let table: [String: [String: String]] = [
        "Take":  ["az": "Qəbul et", "tr": "Al", "ru": "Принять", "en": "Take"],
        "Taken": ["az": "Qəbul edildi", "tr": "Alındı", "ru": "Принято", "en": "Taken"],
        "DUE":   ["az": "VAXTDIR", "tr": "ZAMANI", "ru": "ПОРА", "en": "DUE"],
        "NEXT":  ["az": "NÖVBƏTİ", "tr": "SIRADAKİ", "ru": "ДАЛЕЕ", "en": "NEXT"],
        "Next dose": ["az": "Növbəti doza", "tr": "Sıradaki doz", "ru": "Следующий приём", "en": "Next dose"],
        "All taken today": ["az": "Bu gün hamısı qəbul edildi", "tr": "Bugün hepsi alındı", "ru": "Сегодня всё принято", "en": "All taken today"],
        "Now": ["az": "İndi", "tr": "Şimdi", "ru": "Сейчас", "en": "Now"],
        "I took it": ["az": "Qəbul etdim", "tr": "Aldım", "ru": "Принял", "en": "I took it"],
        "All done": ["az": "Hamısı", "tr": "Hepsi", "ru": "Всё", "en": "All done"],
        "today": ["az": "bu gün", "tr": "bugün", "ru": "сегодня", "en": "today"],
        "Nothing due now": ["az": "İndi qəbul yoxdur", "tr": "Şimdi yok", "ru": "Сейчас ничего", "en": "Nothing due now"],
        "Open Paya": ["az": "Paya-nı açın", "tr": "Paya'yı açın", "ru": "Откройте Paya", "en": "Open Paya"],
        "Supplements and medicines": ["az": "Əlavələr və dərmanlar", "tr": "Takviyeler ve ilaçlar", "ru": "Добавки и лекарства", "en": "Supplements and medicines"],
        "Your next supplement or medicine, with a Take button.": [
            "az": "Növbəti əlavə və ya dərman, Qəbul et düyməsi ilə.",
            "tr": "Sıradaki takviye veya ilaç, Al düğmesiyle.",
            "ru": "Следующая добавка или лекарство с кнопкой «Принять».",
            "en": "Your next supplement or medicine, with a Take button."],
    ]
    static func t(_ key: String) -> String { table[key]?[LAText.lang] ?? table[key]?["en"] ?? key }
}

private extension Color {
    init(doseHex hex: String) {
        var v: UInt64 = 0
        Scanner(string: hex).scanHexInt64(&v)
        self.init(red: Double((v >> 16) & 0xFF) / 255, green: Double((v >> 8) & 0xFF) / 255, blue: Double(v & 0xFF) / 255)
    }
}

// MARK: - Lock Screen widget "Next dose" (Dec 23: on-time path that needs no app open)
// Reads the snapshot the app writes to the app group (Paya/DoseLiveActivity.swift,
// DoseWidgetBridge). The timeline has an entry at every dose time, so the widget turns
// to "due" exactly on time. The Take button runs TakeDoseIntent in the app.

/// Same JSON shape as `DoseWidgetSnapshot` in the app target.
struct DoseWidgetSnapshot: Codable {
    struct Item: Codable {
        var slotId: String
        var name: String
        var dose: String
        var colorHex: String
        var at: Date
        var taken: Bool
    }
    var items: [Item]
    var dayKey: String

    static func load() -> DoseWidgetSnapshot? {
        guard let data = UserDefaults(suiteName: "group.Paya.Paya.shared")?.data(forKey: "dose_widget_snapshot") else { return nil }
        return try? JSONDecoder().decode(DoseWidgetSnapshot.self, from: data)
    }
}

struct DoseEntry: TimelineEntry {
    let date: Date
    let item: DoseWidgetSnapshot.Item?
    let isDue: Bool
    let hasData: Bool
    /// Dec 30: doses are left today, but none in the next 2 hours.
    var waiting: Bool = false
}

struct DoseProvider: TimelineProvider {
    func placeholder(in context: Context) -> DoseEntry {
        DoseEntry(date: .now, item: DoseWidgetSnapshot.Item(slotId: "", name: "Creatine", dose: "5 g", colorHex: "FBBF24",
                                                            at: .now, taken: false), isDue: true, hasData: true)
    }

    func getSnapshot(in context: Context, completion: @escaping (DoseEntry) -> Void) {
        completion(context.isPreview ? placeholder(in: context) : entry(at: .now, snap: DoseWidgetSnapshot.load()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<DoseEntry>) -> Void) {
        let snap = DoseWidgetSnapshot.load()
        let now = Date()
        var dates: [Date] = [now]
        dates += (snap?.items ?? []).map(\.at).filter { $0 > now }
        // Dec 30: also flip 2 h before each dose, when it starts to show as "next".
        dates += (snap?.items ?? []).map { $0.at.addingTimeInterval(-Self.aheadHours * 3600) }.filter { $0 > now }
        let cal = Calendar.current
        if let midnight = cal.date(byAdding: .day, value: 1, to: cal.startOfDay(for: now)) { dates.append(midnight) }
        let unique = Array(Set(dates)).sorted().prefix(40)
        completion(Timeline(entries: unique.map { entry(at: $0, snap: snap) }, policy: .atEnd))
    }

    /// Due: the earliest dose of that day whose time has come and is not taken.
    /// Otherwise the next one still ahead.
    private func entry(at date: Date, snap: DoseWidgetSnapshot?) -> DoseEntry {
        guard let snap else { return DoseEntry(date: date, item: nil, isDue: false, hasData: false) }
        let cal = Calendar.current
        let open = snap.items.filter { !$0.taken }
        if let due = open.first(where: { $0.at <= date && cal.isDate($0.at, inSameDayAs: date) }) {
            return DoseEntry(date: date, item: due, isDue: true, hasData: true)
        }
        // Dec 30 (Emin: the evening collagen showed on the lock screen all day): a later dose shows only in the
        // last 2 hours before it, the same window as the Dynamic Island card. Before that: "Nothing due now".
        let next = open.first(where: { $0.at > date && $0.at.timeIntervalSince(date) <= Self.aheadHours * 3600 })
        let anyLeft = open.contains { $0.at > date && cal.isDate($0.at, inSameDayAs: date) }
        return DoseEntry(date: date, item: next, isDue: false, hasData: true, waiting: next == nil && anyLeft)
    }

    static let aheadHours: Double = 2
}

struct DoseNextWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: DoseEntry

    var body: some View {
        switch family {
        case .accessoryInline: inline.containerBackground(Color.clear, for: .widget)
        case .accessoryCircular: circular.containerBackground(Color.clear, for: .widget)
        case .systemSmall: small.containerBackground(Color(.systemBackground), for: .widget)
        default: rectangular.containerBackground(Color.clear, for: .widget)
        }
    }

    // Backlog U5 A (Emin, Dec 24): small Home Screen widget, next dose + one button.
    private var small: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let item = entry.item {
                let tint = Color(doseHex: item.colorHex)
                ZStack {
                    Circle().fill(tint.opacity(0.18)).frame(width: 34, height: 34)
                    Image(systemName: "pills.fill").font(.system(size: 16, weight: .semibold)).foregroundColor(tint)
                }
                Spacer(minLength: 0)
                Text(item.name).font(.system(size: 16, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.8)
                Text(item.dose.isEmpty ? (entry.isDue ? DoseText.t("Now") : timeText)
                                       : "\(item.dose) · \(entry.isDue ? DoseText.t("Now") : timeText)")
                    .font(.system(size: 13)).foregroundColor(.secondary).lineLimit(1)
                if entry.isDue {
                    Button(intent: TakeDoseIntent(slotId: item.slotId)) {
                        Text(DoseText.t("I took it")).font(.system(size: 14, weight: .bold))
                            .frame(maxWidth: .infinity, minHeight: 34)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(Color(red: 1, green: 0.42, blue: 0.24))
                }
            } else {
                Image(systemName: "checkmark.circle.fill").font(.system(size: 28)).foregroundColor(.green)
                Spacer(minLength: 0)
                Text(entry.waiting ? DoseText.t("Nothing due now") : (entry.hasData ? DoseText.t("All done") : DoseText.t("Open Paya")))
                    .font(.system(size: 17, weight: .bold)).lineLimit(1)
                if entry.hasData && !entry.waiting { Text(DoseText.t("today")).font(.system(size: 13)).foregroundColor(.secondary) }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    private var timeText: String {
        entry.item.map { $0.at.formatted(date: .omitted, time: .shortened) } ?? ""
    }

    private var inline: some View {
        Group {
            if let item = entry.item {
                Label("\(item.name) · \(entry.isDue ? DoseText.t("DUE") : timeText)", systemImage: "pills.fill")
            } else {
                Label(entry.waiting ? DoseText.t("Nothing due now") : (entry.hasData ? DoseText.t("All taken today") : DoseText.t("Open Paya")), systemImage: "pills.fill")
            }
        }
    }

    private var circular: some View {
        ZStack {
            AccessoryWidgetBackground()
            VStack(spacing: 1) {
                Image(systemName: entry.isDue ? "pills.fill" : (entry.item == nil && !entry.waiting ? "checkmark" : "pills"))
                    .font(.system(size: 15, weight: .semibold))
                Text(entry.item == nil ? "" : (entry.isDue ? DoseText.t("DUE") : timeText))
                    .font(.system(size: 11, weight: .semibold)).minimumScaleFactor(0.6).lineLimit(1)
            }
            .padding(4)
        }
    }

    private var rectangular: some View {
        VStack(alignment: .leading, spacing: 2) {
            if let item = entry.item {
                HStack(spacing: 4) {
                    Image(systemName: "pills.fill").font(.system(size: 12, weight: .semibold))
                    Text(item.name).font(.system(size: 15, weight: .semibold)).lineLimit(1)
                }
                HStack(spacing: 6) {
                    Text(entry.isDue ? DoseText.t("DUE") : timeText)
                        .font(.system(size: 13, weight: entry.isDue ? .bold : .regular)).lineLimit(1)
                    if !item.dose.isEmpty {
                        Text(item.dose).font(.system(size: 13)).lineLimit(1).opacity(0.8)
                    }
                    Spacer(minLength: 0)
                    if entry.isDue {
                        Button(intent: TakeDoseIntent(slotId: item.slotId)) {
                            Text(DoseText.t("Take")).font(.system(size: 13, weight: .bold)).lineLimit(1)
                        }
                        .buttonStyle(.bordered)
                    }
                }
            } else {
                Text(DoseText.t("Next dose")).font(.system(size: 13, weight: .semibold)).opacity(0.8)
                Text(entry.waiting ? DoseText.t("Nothing due now") : (entry.hasData ? DoseText.t("All taken today") : DoseText.t("Open Paya")))
                    .font(.system(size: 15, weight: .semibold)).lineLimit(2)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct DoseNextWidget: Widget {
    let kind: String = "PayaDoseWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: DoseProvider()) { entry in
            DoseNextWidgetView(entry: entry)
        }
        .configurationDisplayName(DoseText.t("Supplements and medicines"))
        .description(DoseText.t("Your next supplement or medicine, with a Take button."))
        .supportedFamilies([.accessoryRectangular, .accessoryCircular, .accessoryInline, .systemSmall])   // U5 A: Home Screen
    }
}
