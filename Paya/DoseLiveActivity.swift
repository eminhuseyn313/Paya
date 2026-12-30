import ActivityKit
import AppIntents
import Combine
import Foundation
import SwiftData
import SwiftUI
import WidgetKit

// MARK: - Dose reminder on the Lock Screen and Dynamic Island (backlog wave 2, item 3)
// Three ways a dose reaches the Lock Screen on time (none needs a server):
//  1. Reminder notification at the dose time, time-sensitive, with "I took it" / "In 10 min"
//     buttons (DoseReminders in DoseStore.swift). Always fires, app open or not.
//  2. Live Activity started AHEAD of time: whenever Paya is opened or closed and a dose is
//     due within the next 2 hours (Emin's pick; iOS allows up to 8), the card
//     appears at once with a countdown; at the dose time iOS redraws it as "due" by itself
//     (staleDate = dose time). Taking it from the card starts the next one.
//  3. Lock Screen widget "Next dose" (PayaWidgets/DoseLiveActivityWidget.swift): a timeline
//     with an entry at every dose time, so it turns to "due" on time, with a Take button.
// While a workout Live Activity runs, the workout keeps the island and the dose waits.
// The Live Activity contract is duplicated in PayaWidgets, as with the workout activity.

nonisolated struct DoseActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var slotId: String
        var name: String
        var dose: String
        var timeText: String
        var colorHex: String
        var taken: Bool
        var takenAt: Date?
        // Added Dec 23 (optional, so a card started by the previous build still opens).
        var dueAt: Date? = nil      // set while the dose is still ahead: the card counts down to it
        var more: Int? = nil        // other doses due at the same time
    }
    var kind: String
}

struct TakeDoseIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "Take dose"
    static var isDiscoverable: Bool = false
    @Parameter(title: "Dose") var slotId: String
    init() { self.slotId = "" }
    init(slotId: String) { self.slotId = slotId }

    @MainActor
    func perform() async throws -> some IntentResult {
        let context = SharedModelContainer.shared.mainContext
        if let slot = DoseStore.slots(context: context).first(where: { $0.id == slotId && $0.state != .taken }) {
            DoseStore.take(slot, context: context)
            NotificationCenter.default.post(name: .payaDoseTakenFromActivity, object: nil)
        } else {
            DoseLiveActivity.refresh(context: context)
        }
        return .result()
    }
}

extension Notification.Name {
    static let payaDoseTakenFromActivity = Notification.Name("payaDoseTakenFromActivity")
}

@MainActor
enum DoseLiveActivity {
    /// How far ahead a coming dose may start its Lock Screen card. iOS ends a Live Activity
    /// after 8 hours, so this cannot be longer than that.
    static let aheadHours: Double = 2   // Emin picked 2 h (Dec 23); was 7.5

    private struct Target {
        let slot: DoseSlot
        let dueAt: Date?     // nil: due now
        let more: Int
    }

    private static func pick(_ slots: [DoseSlot]) -> Target? {
        let due = slots.filter { $0.state == .due && !$0.time.isEmpty && $0.canNudge }
        if let first = due.first { return Target(slot: first, dueAt: nil, more: due.count - 1) }
        let now = Date()
        let ahead: [(DoseSlot, Date)] = slots.filter { $0.state == .later && $0.canNudge }.compactMap { s in
            guard let d = DoseStore.date(of: s.time, on: now), d > now,
                  d.timeIntervalSince(now) <= aheadHours * 3600 else { return nil }
            return (s, d)
        }
        guard let first = ahead.first else { return nil }
        return Target(slot: first.0, dueAt: first.1, more: ahead.filter { $0.1 == first.1 }.count - 1)
    }

    private static func state(_ t: Target) -> DoseActivityAttributes.ContentState {
        DoseActivityAttributes.ContentState(slotId: t.slot.id, name: t.slot.name, dose: t.slot.dose,
                                            timeText: t.slot.when.isWorkout ? t.slot.when.title : t.slot.time,
                                            colorHex: t.slot.colorHex, taken: false, takenAt: nil,
                                            dueAt: t.dueAt, more: t.more > 0 ? t.more : nil)
    }

    /// Stale at the dose time, so iOS redraws the card as "due" without the app.
    private static func staleDate(_ t: Target) -> Date? {
        t.dueAt ?? Date().addingTimeInterval(8 * 3600)
    }

    private static var workoutRunning: Bool {
        LiveActivityManager.shared.isRunning
            || Activity<PayaSessionActivityAttributes>.activities.contains { $0.activityState == .active }
    }

    /// Shows the due (or coming) dose, marks it taken, or ends the card. Also refreshes the
    /// Lock Screen widget. Call on app open / close and after any take, skip or edit.
    static func refresh(context: ModelContext) {
        let slots = DoseStore.slots(context: context)
        DoseWidgetBridge.publish(slots: slots, context: context)
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        let target = pick(slots)
        var kept = false
        for a in Activity<DoseActivityAttributes>.activities where a.activityState == .active || a.activityState == .stale {
            let st = a.content.state
            if let target, !kept, target.slot.id == st.slotId, !st.taken {
                let new = state(target)
                if new != st {
                    let content = ActivityContent(state: new, staleDate: staleDate(target))
                    Task { await a.update(content) }
                }
                kept = true
                continue
            }
            if !st.taken, slots.first(where: { $0.id == st.slotId })?.state == .taken {
                // Show the tick for a moment, then let iOS remove it.
                var done = st
                done.taken = true; done.takenAt = .now; done.dueAt = nil
                let content = ActivityContent(state: done, staleDate: nil)
                let wait: TimeInterval = target == nil ? 60 : 20
                Task { await a.end(content, dismissalPolicy: .after(.now.addingTimeInterval(wait))) }
            } else {
                Task { await a.end(nil, dismissalPolicy: .immediate) }
            }
        }
        // The workout keeps the island while it runs.
        guard !kept, let target, !workoutRunning else { return }
        _ = try? Activity.request(attributes: DoseActivityAttributes(kind: target.slot.kind.rawValue),
                                  content: ActivityContent(state: state(target), staleDate: staleDate(target)))
    }
}

// MARK: - Lock Screen widget data (read by PayaWidgets/DoseLiveActivityWidget.swift)

/// Same JSON shape as `DoseWidgetSnapshot` in the widget target.
struct DoseWidgetSnapshot: Codable, Equatable {
    struct Item: Codable, Equatable {
        var slotId: String
        var name: String
        var dose: String
        var colorHex: String
        var at: Date
        var taken: Bool
    }
    var items: [Item]
    var dayKey: String
}

@MainActor
enum DoseWidgetBridge {
    static let key = "dose_widget_snapshot"
    static let kind = "PayaDoseWidget"

    /// Today's timed doses plus tomorrow's (so the widget still knows the next dose after
    /// midnight). Reloads the widget only when something changed.
    static func publish(slots: [DoseSlot], context: ModelContext) {
        guard let defaults = WidgetSnapshotWriter.groupDefaults else { return }
        LockScreenLanguage.share()
        let cal = Calendar.current
        let today = cal.startOfDay(for: .now)
        let tomorrow = cal.date(byAdding: .day, value: 1, to: today) ?? today.addingTimeInterval(86_400)
        let dailyMeds = Set(MedicationStore.active(context: context).filter { $0.frequency == .daily }.map { DoseStore.key($0) })
        var items: [DoseWidgetSnapshot.Item] = []
        var next: [DoseWidgetSnapshot.Item] = []
        for s in slots {
            guard !s.time.isEmpty, s.canNudge, s.state != .skipped, s.state != .waiting, s.state != .asNeeded else { continue }
            let at: Date
            if s.when.isWorkout {
                guard s.state == .due || s.state == .taken else { continue }
                at = today   // a workout dose that is due counts as due already
            } else {
                guard let d = DoseStore.date(of: s.time, on: today) else { continue }
                at = d
            }
            items.append(.init(slotId: s.id, name: s.name, dose: s.dose, colorHex: s.colorHex, at: at, taken: s.state == .taken))
            if !s.when.isWorkout, s.kind == .supplement || dailyMeds.contains(s.key),
               let d = DoseStore.date(of: s.time, on: tomorrow) {
                next.append(.init(slotId: s.id, name: s.name, dose: s.dose, colorHex: s.colorHex, at: d, taken: false))
            }
        }
        let snap = DoseWidgetSnapshot(items: (items + next).sorted { $0.at < $1.at }, dayKey: DoseStore.dayKey)
        guard let data = try? JSONEncoder().encode(snap) else { return }
        if defaults.data(forKey: key) == data { return }
        defaults.set(data, forKey: key)
        WidgetCenter.shared.reloadTimelines(ofKind: kind)
    }
}

// MARK: - App open / close hook (one line in PayaApp)

private struct DoseLifecycle: ViewModifier {
    @Environment(\.scenePhase) private var phase
    @Environment(\.modelContext) private var modelContext
    @State private var lastRun = Date.distantPast

    func body(content: Content) -> some View {
        content
            .task { run(force: true) }
            .onChange(of: phase) { _, p in
                // .inactive: the app is still on screen, so iOS still lets it start a Live Activity.
                if p == .active || p == .inactive { run(force: false) }
            }
            // iOS posts the day-change notice on a background thread; hop to main before touching state.
            .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged).receive(on: DispatchQueue.main)) { _ in run(force: true) }
    }

    private func run(force: Bool) {
        guard force || Date().timeIntervalSince(lastRun) > 5 else { return }
        lastRun = Date()
        DoseLiveActivity.refresh(context: modelContext)
        DoseReminders.syncAll(context: modelContext)
    }
}

extension View {
    /// Keeps the dose card, the Lock Screen widget and the dose reminders up to date.
    func doseLifecycle() -> some View { modifier(DoseLifecycle()) }
}
