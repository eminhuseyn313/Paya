import Foundation
import SwiftData
import UserNotifications

// MARK: - Supplements & medicines: today, stock, course (backlog wave 2 · Emin liked all 3 mocks, Dec 23)
// Builds on the existing UserSupplement / Medication models and their logs; nothing in them changes.
// Extra details the new screens need (dose times or "after workout", purpose, stock, course,
// prescriber, protein per dose, skips) live in a small JSON file next to the database
// (DoseMeta), so the SwiftData schema is not touched. Paya gives no dosing advice:
// every amount is what the person typed.

enum DoseKind: String, Codable { case supplement, medicine }

enum DoseWhen: String, Codable, CaseIterable, Identifiable {
    case morning, noon, evening, beforeWorkout, afterWorkout, customTimes
    var id: String { rawValue }
    var title: String {
        switch self {
        case .morning: return BW.t("Morning")
        case .noon: return BW.t("Lunch")
        case .evening: return BW.t("Evening")
        case .beforeWorkout: return BW.t("Before workout")
        case .afterWorkout: return BW.t("After workout")
        case .customTimes: return BW.t("At set times")
        }
    }
    var isWorkout: Bool { self == .beforeWorkout || self == .afterWorkout }
    /// Default clock time used for ordering and reminders.
    var defaultTime: String {
        switch self {
        case .morning: return "08:30"
        case .noon: return "13:00"
        case .evening: return "20:00"
        case .beforeWorkout, .afterWorkout, .customTimes: return "09:00"
        }
    }
}

struct DoseMeta: Codable, Equatable {
    var when: DoseWhen = .morning
    var times: [String] = []          // "HH:mm", used when `when == .customTimes`
    var purpose: String = ""          // short tag the person picks ("Güc", "Yuxu"...)
    var stock: Double? = nil          // units left (capsules, scoops, tablets)
    var perDose: Double = 1           // units used per dose
    var unit: String = ""             // "kapsul", "porsiya"...
    var courseDays: Int? = nil        // medicines: course length
    var courseStart: Date? = nil
    var courseDone: Bool = false
    var prescriber: String = ""       // optional, medicines
    var proteinGrams: Double = 0      // > 0: a dose adds this much protein to Qida
    var refillLeadDays: Int = 5

    var doseTimes: [String] {
        if when == .customTimes { return times.isEmpty ? ["09:00"] : times.sorted() }
        return [when.defaultTime]
    }
    var dosesPerDay: Int { max(1, doseTimes.count) }
    var daysLeft: Int? {
        guard let stock, perDose > 0 else { return nil }
        return Int((stock / (perDose * Double(dosesPerDay))).rounded(.down))
    }
    var courseDay: Int? {
        guard let courseDays, let courseStart, !courseDone else { return nil }
        let d = (Calendar.current.dateComponents([.day], from: Calendar.current.startOfDay(for: courseStart),
                                                 to: Calendar.current.startOfDay(for: .now)).day ?? 0) + 1
        return min(max(1, d), courseDays)
    }
}

/// One dose slot today (a supplement or medicine at one time).
struct DoseSlot: Identifiable, Hashable {
    enum State: Hashable { case taken, skipped, due, waiting, later, asNeeded }
    let id: String            // "<key>@<HH:mm>"
    let key: String           // "sup:<uuid>" / "med:<uuid>"
    let kind: DoseKind
    let name: String
    let dose: String
    let time: String
    let when: DoseWhen
    let purpose: String
    let colorHex: String
    var state: State
}

@MainActor
enum DoseStore {

    // MARK: Meta file (per profile)

    private static var url: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("dose-meta-\(ActiveProfile.id?.uuidString ?? "default").json")
    }

    private struct File: Codable {
        var meta: [String: DoseMeta] = [:]
        var skips: [String: [String]] = [:]       // day -> slot ids skipped
        var supplementTimes: [String: [String]] = [:]   // day -> slot ids taken (supplements with 2+ times)
        var refills: [String: [Date]] = [:]       // key -> refill dates
    }

    private static var cache: File? = nil
    private static func load() -> File {
        if let cache { return cache }
        let f = (try? JSONDecoder().decode(File.self, from: Data(contentsOf: url))) ?? File()
        cache = f
        return f
    }
    private static func save(_ f: File) {
        cache = f
        if let d = try? JSONEncoder().encode(f) { try? d.write(to: url, options: .atomic) }
    }

    static func meta(_ key: String) -> DoseMeta { load().meta[key] ?? DoseMeta() }
    static func setMeta(_ m: DoseMeta, for key: String, name: String) {
        var f = load(); f.meta[key] = m; save(f)
        DoseReminders.reschedule(key: key, name: name, meta: m)
    }

    static func key(_ s: UserSupplement) -> String { "sup:\(s.id.uuidString)" }
    static func key(_ m: Medication) -> String { "med:\(m.id.uuidString)" }

    private static let palette = ["FBBF24", "60A5FA", "FF7A45", "4ADE80", "A594F9", "2DD4BF", "F472B6"]
    static func color(for key: String) -> String {
        palette[abs(key.hashValue) % palette.count]
    }

    // MARK: Today

    static var dayKey: String { CrewDay.key(.now) }

    static func slots(context: ModelContext) -> [DoseSlot] {
        let f = load()
        let now = Date()
        let hm = DateFormatter(); hm.dateFormat = "HH:mm"
        let nowHM = hm.string(from: now)
        let trainedToday = workoutDoneToday(context: context)
        let skipped = Set(f.skips[dayKey] ?? [])
        var out: [DoseSlot] = []

        // Supplements: taken = today's existing checklist (one time) or our per-time list (2+ times).
        let takenNames = Set(todayHealthLog(context: context)?.supplementsTaken ?? [])
        let perTime = Set(f.supplementTimes[dayKey] ?? [])
        for s in UserSupplementStore.active(context: context) {
            let k = key(s), m = f.meta[k] ?? DoseMeta(when: guessWhen(s.timing))
            let times = m.doseTimes
            for t in times {
                let id = "\(k)@\(t)"
                let taken = times.count == 1 ? takenNames.contains(s.name) : perTime.contains(id)
                var state: DoseSlot.State
                if taken { state = .taken }
                else if skipped.contains(id) { state = .skipped }
                else if m.when.isWorkout { state = (m.when == .afterWorkout ? trainedToday : true) ? .due : .waiting }
                else { state = t <= nowHM ? .due : .later }
                out.append(DoseSlot(id: id, key: k, kind: .supplement, name: s.name, dose: s.dose, time: t, when: m.when,
                                    purpose: m.purpose, colorHex: color(for: k), state: state))
            }
        }
        // Medicines: taken = MedicationDoseLog today (one per time slot, in order).
        for med in MedicationStore.active(context: context) {
            let k = key(med), m = f.meta[k] ?? DoseMeta(when: .morning)
            if m.courseDone { continue }
            let logsToday = medLogsToday(med, context: context)
            if med.frequency == .asNeeded {
                out.append(DoseSlot(id: "\(k)@any", key: k, kind: .medicine, name: med.name, dose: med.dose, time: "",
                                    when: m.when, purpose: m.purpose, colorHex: color(for: k), state: .asNeeded))
                continue
            }
            // Weekly / monthly medicines only show on the day they are due (existing rule in MedicationsView).
            if med.frequency != .daily, !isDueToday(med, context: context), logsToday == 0 { continue }
            for (i, t) in m.doseTimes.enumerated() {
                let id = "\(k)@\(t)"
                var state: DoseSlot.State
                if i < logsToday { state = .taken }
                else if skipped.contains(id) { state = .skipped }
                else if m.when.isWorkout { state = (m.when == .afterWorkout ? trainedToday : true) ? .due : .waiting }
                else { state = t <= nowHM ? .due : .later }
                out.append(DoseSlot(id: id, key: k, kind: .medicine, name: med.name, dose: med.dose, time: t, when: m.when,
                                    purpose: m.purpose, colorHex: color(for: k), state: state))
            }
        }
        return out.sorted { ($0.time.isEmpty ? "99" : $0.time) < ($1.time.isEmpty ? "99" : $1.time) }
    }

    /// The one card on top: a due dose first, then a workout dose after training, then the next later one.
    static func next(_ slots: [DoseSlot]) -> DoseSlot? {
        slots.first { $0.state == .due } ?? slots.first { $0.state == .later }
    }

    // MARK: Actions

    static func take(_ slot: DoseSlot, context: ModelContext) {
        var f = load()
        let m = f.meta[slot.key] ?? DoseMeta()
        if slot.kind == .supplement {
            if m.doseTimes.count > 1 {
                var list = f.supplementTimes[dayKey] ?? []
                if !list.contains(slot.id) { list.append(slot.id) }
                f.supplementTimes[dayKey] = list
                // Tick the existing checklist once every time of the day is done.
                if m.doseTimes.map({ "\(slot.key)@\($0)" }).allSatisfy(list.contains) {
                    SupplementFoodLink.tick(slot.name, context: context)
                }
            } else {
                SupplementFoodLink.tick(slot.name, context: context)
            }
            if m.proteinGrams > 0 { addProtein(m.proteinGrams, name: slot.name, context: context) }
        } else if let med = MedicationStore.active(context: context).first(where: { key($0) == slot.key }) {
            MedicationStore.logDose(med, context: context)
        }
        var newMeta: DoseMeta? = nil
        if var mm = f.meta[slot.key], let st = mm.stock {
            mm.stock = max(0, st - mm.perDose)
            f.meta[slot.key] = mm
            newMeta = mm
        }
        f.skips[dayKey]?.removeAll { $0 == slot.id }
        save(f)
        if let newMeta { DoseReminders.rescheduleRefill(key: slot.key, name: slot.name, meta: newMeta) }
        DoseLiveActivity.refresh(context: context)
    }

    static func skip(_ slot: DoseSlot) {
        var f = load()
        var list = f.skips[dayKey] ?? []
        if !list.contains(slot.id) { list.append(slot.id) }
        f.skips[dayKey] = list
        // Keep 60 days of skips.
        let cutoff = CrewDay.key(Calendar.current.date(byAdding: .day, value: -60, to: .now) ?? .now)
        f.skips = f.skips.filter { $0.key >= cutoff }
        f.supplementTimes = f.supplementTimes.filter { $0.key >= cutoff }
        save(f)
    }

    static func refill(key: String, name: String, amount: Double) {
        var f = load()
        var m = f.meta[key] ?? DoseMeta()
        m.stock = (m.stock ?? 0) + amount
        f.meta[key] = m
        f.refills[key, default: []].append(.now)
        save(f)
        DoseReminders.rescheduleRefill(key: key, name: name, meta: m)
    }

    static func finishCourse(key: String, name: String) {
        var m = meta(key); m.courseDone = true
        setMeta(m, for: key, name: name)
    }

    // MARK: Streak, history, refill days

    /// Days in a row (ending yesterday, plus today when all done) with every scheduled dose taken or skipped on purpose.
    static func streak(context: ModelContext) -> Int {
        let today = slots(context: context)
        let todayDone = !today.isEmpty && today.allSatisfy { [.taken, .skipped, .asNeeded].contains($0.state) }
        var n = todayDone ? 1 : 0
        let hist = history(days: 60, context: context)
        for d in hist.dropLast().reversed() {
            if d.rate >= 0.999 { n += 1 } else { break }
        }
        return n
    }

    struct DayRate: Hashable { let day: String; let rate: Double }

    /// Share of scheduled doses taken per day (supplement checklist + medicine logs), oldest first.
    static func history(days: Int, context: ModelContext) -> [DayRate] {
        let pid = ActiveProfile.id
        let start = Calendar.current.date(byAdding: .day, value: -(days - 1), to: Calendar.current.startOfDay(for: .now)) ?? .now
        let logs = (try? context.fetch(FetchDescriptor<HealthLog>(predicate: #Predicate { $0.profileId == pid && $0.date >= start }))) ?? []
        let medLogs = (try? context.fetch(FetchDescriptor<MedicationDoseLog>(predicate: #Predicate { $0.profileId == pid && $0.takenAt >= start }))) ?? []
        let sups = UserSupplementStore.active(context: context)
        let dailyMeds = MedicationStore.active(context: context).filter { $0.frequency == .daily && !meta(key($0)).courseDone }
        let planned = sups.count + dailyMeds.reduce(0) { $0 + meta(key($1)).dosesPerDay }
        guard planned > 0 else { return [] }
        return CrewDay.range(from: start, to: .now).map { day in
            let names = Set(logs.filter { CrewDay.key($0.date) == day }.flatMap(\.supplementsTaken))
            let s = sups.filter { names.contains($0.name) }.count
            let m = min(medLogs.filter { CrewDay.key($0.takenAt) == day }.count,
                        dailyMeds.reduce(0) { $0 + meta(key($1)).dosesPerDay })
            return DayRate(day: day, rate: Double(s + m) / Double(planned))
        }
    }

    /// Day an item runs out (stock) or a course ends, for the refill calendar.
    struct CalendarMark: Hashable { let day: String; let key: String; let name: String; let colorHex: String; let isCourseEnd: Bool }

    static func calendarMarks(context: ModelContext) -> [CalendarMark] {
        var out: [CalendarMark] = []
        let items: [(String, String)] = UserSupplementStore.active(context: context).map { (key($0), $0.name) }
            + MedicationStore.active(context: context).map { (key($0), $0.name) }
        for (k, name) in items {
            let m = meta(k)
            if let left = m.daysLeft, let d = Calendar.current.date(byAdding: .day, value: left, to: .now) {
                out.append(CalendarMark(day: CrewDay.key(d), key: k, name: name, colorHex: color(for: k), isCourseEnd: false))
            }
            if let days = m.courseDays, let s = m.courseStart, !m.courseDone,
               let end = Calendar.current.date(byAdding: .day, value: days - 1, to: s) {
                out.append(CalendarMark(day: CrewDay.key(end), key: k, name: name, colorHex: color(for: k), isCourseEnd: true))
            }
        }
        return out
    }

    // MARK: Helpers

    static func workoutDoneToday(context: ModelContext) -> Bool {
        let pid = ActiveProfile.id
        let start = Calendar.current.startOfDay(for: .now)
        let d = FetchDescriptor<TrainingSession>(predicate: #Predicate { $0.profileId == pid && $0.date >= start && $0.isCompleted })
        return ((try? context.fetchCount(d)) ?? 0) > 0
    }

    private static func todayHealthLog(context: ModelContext) -> HealthLog? {
        let pid = ActiveProfile.id
        let start = Calendar.current.startOfDay(for: .now)
        return (try? context.fetch(FetchDescriptor<HealthLog>(predicate: #Predicate { $0.profileId == pid && $0.date >= start },
                                                              sortBy: [SortDescriptor(\.date, order: .reverse)])))?.first
    }

    private static func medLogsToday(_ med: Medication, context: ModelContext) -> Int {
        let id = med.id
        let start = Calendar.current.startOfDay(for: .now)
        return (try? context.fetchCount(FetchDescriptor<MedicationDoseLog>(predicate: #Predicate { $0.medicationId == id && $0.takenAt >= start }))) ?? 0
    }

    private static func isDueToday(_ med: Medication, context: ModelContext) -> Bool {
        guard let interval = med.frequency.intervalDays else { return false }
        guard let last = MedicationStore.lastTaken(med, context: context) else { return true }
        let next = Calendar.current.date(byAdding: .day, value: interval, to: Calendar.current.startOfDay(for: last)) ?? .now
        return next <= .now
    }

    /// Reads the old free-text timing ("morning", "post-workout"...) once, as a starting point.
    static func guessWhen(_ text: String) -> DoseWhen {
        let t = text.lowercased()
        if t.contains("post") || t.contains("after") || t.contains("sonra") { return .afterWorkout }
        if t.contains("pre") || t.contains("before") || t.contains("əvvəl") { return .beforeWorkout }
        if t.contains("lunch") || t.contains("noon") || t.contains("nahar") { return .noon }
        if t.contains("even") || t.contains("night") || t.contains("bed") || t.contains("axşam") { return .evening }
        return .morning
    }

    private static func addProtein(_ g: Double, name: String, context: ModelContext) {
        let vm = NutritionViewModel()
        vm.load(context: context)
        vm.addMeal(name: name, food: "\(Int(g)) g protein", protein: g, calories: g * 4, context: context)
    }

}

// MARK: - Reminders (dose times + refill), local notifications only

enum DoseReminders {
    static func reschedule(key: String, name: String, meta: DoseMeta) {
        let c = UNUserNotificationCenter.current()
        Task {
            let old = await c.pendingNotificationRequests().map(\.identifier).filter { $0.hasPrefix("dose_\(key)_") }
            c.removePendingNotificationRequests(withIdentifiers: old)
            // Workout-linked doses get no clock reminder (they show after the workout);
            // medicines keep their existing reminders (LifestyleReminderScheduler).
            if !meta.when.isWorkout && !key.hasPrefix("med:") {
                for t in meta.doseTimes {
                    let p = t.split(separator: ":").compactMap { Int($0) }
                    guard p.count == 2 else { continue }
                    let content = UNMutableNotificationContent()
                    content.title = name
                    content.body = BW.t("Time for your dose")
                    content.sound = .default
                    let trig = UNCalendarNotificationTrigger(dateMatching: DateComponents(hour: p[0], minute: p[1]), repeats: true)
                    try? await c.add(UNNotificationRequest(identifier: "dose_\(key)_\(t)", content: content, trigger: trig))
                }
            }
            rescheduleRefill(key: key, name: name, meta: meta)
        }
    }

    /// One reminder `refillLeadDays` before the stock runs out.
    static func rescheduleRefill(key: String, name: String, meta: DoseMeta) {
        let id = "dose_\(key)_refill"
        let c = UNUserNotificationCenter.current()
        c.removePendingNotificationRequests(withIdentifiers: [id])
        guard let left = meta.daysLeft, left > meta.refillLeadDays else { return }
        guard let when = Calendar.current.date(byAdding: .day, value: left - meta.refillLeadDays, to: Calendar.current.startOfDay(for: .now))?
            .addingTimeInterval(10 * 3600) else { return }
        let content = UNMutableNotificationContent()
        content.title = name
        content.body = Tr.f(BW.t("%lld days left. Time to refill."), meta.refillLeadDays)
        let comps = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: when)
        c.add(UNNotificationRequest(identifier: id, content: content, trigger: UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)))
    }
}
