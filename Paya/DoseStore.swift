import ActivityKit
import Foundation
import SwiftData
import UserNotifications
import WidgetKit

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
    /// Backlog U8 A (Emin, Dec 24): important medicine — if not marked, the reminder comes back
    /// every 10 minutes, 3 times (iPhone and, while the iPhone is locked, Apple Watch taps).
    var important: Bool = false
    /// Emin Dec 25: days of the week this dose is taken (1 = Monday … 7 = Sunday). Empty = every day.
    var weekdays: [Int] = []
    /// Emin Dec 25: workout-linked doses ("after gym") on rest days. false = skip the dose on rest days
    /// (no morning card, no reminder). true = the 5B behaviour: shown at the rest-day time.
    var onRestDays: Bool = true
    /// Emin Dec 25: first day this dose is taken ("start on 1 January"). nil = from today / already running.
    var startDate: Date? = nil

    init(when: DoseWhen = .morning) { self.when = when }

    /// Is this dose taken on `day`? (weekday list empty = every day)
    func takenOn(_ day: Date) -> Bool {
        if let s = startDate, Calendar.current.startOfDay(for: day) < Calendar.current.startOfDay(for: s) { return false }
        guard !weekdays.isEmpty else { return true }
        let wd = (Calendar.current.component(.weekday, from: day) + 5) % 7 + 1   // Monday = 1
        return weekdays.contains(wd)
    }

    // Every field is read with a fallback, so a file or backup written by an older or newer
    // version of Paya still opens (a missing or unknown value never drops all the details).
    private enum CodingKeys: String, CodingKey {
        case when, times, purpose, stock, perDose, unit, courseDays, courseStart, courseDone, prescriber, proteinGrams, refillLeadDays, important, weekdays, onRestDays, startDate
    }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        when = (try? c.decodeIfPresent(DoseWhen.self, forKey: .when)) ?? .morning
        times = (try? c.decodeIfPresent([String].self, forKey: .times)) ?? []
        purpose = (try? c.decodeIfPresent(String.self, forKey: .purpose)) ?? ""
        stock = (try? c.decodeIfPresent(Double.self, forKey: .stock)) ?? nil
        perDose = (try? c.decodeIfPresent(Double.self, forKey: .perDose)) ?? 1
        unit = (try? c.decodeIfPresent(String.self, forKey: .unit)) ?? ""
        courseDays = (try? c.decodeIfPresent(Int.self, forKey: .courseDays)) ?? nil
        courseStart = (try? c.decodeIfPresent(Date.self, forKey: .courseStart)) ?? nil
        courseDone = (try? c.decodeIfPresent(Bool.self, forKey: .courseDone)) ?? false
        prescriber = (try? c.decodeIfPresent(String.self, forKey: .prescriber)) ?? ""
        proteinGrams = (try? c.decodeIfPresent(Double.self, forKey: .proteinGrams)) ?? 0
        refillLeadDays = (try? c.decodeIfPresent(Int.self, forKey: .refillLeadDays)) ?? 5
        important = (try? c.decodeIfPresent(Bool.self, forKey: .important)) ?? false
        weekdays = (try? c.decodeIfPresent([Int].self, forKey: .weekdays)) ?? []
        onRestDays = (try? c.decodeIfPresent(Bool.self, forKey: .onRestDays)) ?? true
        startDate = (try? c.decodeIfPresent(Date.self, forKey: .startDate)) ?? nil
    }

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
    /// Rest day (wave 6 · 5B): a workout-linked dose shown at the rest-day morning time.
    var restDay: Bool = false
    /// Dec 30: false when the item's card was never saved, so its time is only Paya's guess. Home's
    /// "Qəbul etdim" card, the Lock Screen card and the widget only use saved medicines (reminders already did).
    var saved: Bool = true
    /// Pulls attention (Home card, Lock Screen, widget): a supplement, or a medicine whose card was saved.
    var canNudge: Bool { saved || kind == .supplement }
}

@MainActor
enum DoseStore {

    // MARK: Meta file (per profile)

    private static var url: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("dose-meta-\(ActiveProfile.id?.uuidString ?? "default").json")
    }

    /// Everything this feature keeps outside the database. Also the shape of the
    /// "doses" part of a backup file (DataBackupManager), so keep it Codable and tolerant.
    struct File: Codable {
        var meta: [String: DoseMeta] = [:]
        var skips: [String: [String]] = [:]       // day -> slot ids skipped
        var supplementTimes: [String: [String]] = [:]   // day -> slot ids taken (supplements with 2+ times)
        var refills: [String: [Date]] = [:]       // key -> refill dates

        init() {}
        private enum CodingKeys: String, CodingKey { case meta, skips, supplementTimes, refills }
        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            meta = (try? c.decodeIfPresent([String: DoseMeta].self, forKey: .meta)) ?? [:]
            skips = (try? c.decodeIfPresent([String: [String]].self, forKey: .skips)) ?? [:]
            supplementTimes = (try? c.decodeIfPresent([String: [String]].self, forKey: .supplementTimes)) ?? [:]
            refills = (try? c.decodeIfPresent([String: [Date]].self, forKey: .refills)) ?? [:]
        }
    }

    private static var cache: File? = nil
    private static var cacheURL: URL? = nil
    private static func load() -> File {
        let u = url
        if let cache, cacheURL == u { return cache }   // reload when the active profile changes
        let f = (try? JSONDecoder().decode(File.self, from: Data(contentsOf: u))) ?? File()
        cache = f; cacheURL = u
        return f
    }
    private static func save(_ f: File) {
        let u = url
        cache = f; cacheURL = u
        if let d = try? JSONEncoder().encode(f) { try? d.write(to: u, options: .atomic) }
    }

    /// Meta saved for an item of any profile (cloud sync pushes every profile's rows).
    static func savedMeta(_ key: String, profileId: UUID?) -> DoseMeta? {
        if profileId == ActiveProfile.id { return load().meta[key] }
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let u = dir.appendingPathComponent("dose-meta-\(profileId?.uuidString ?? "default").json")
        return (try? JSONDecoder().decode(File.self, from: Data(contentsOf: u)))?.meta[key]
    }

    // MARK: Backup (file backup and cloud restore)

    /// The whole file for the active profile, for the backup file.
    static func exportForBackup() -> File { load() }

    /// Merges a backup into the active profile. `keyMap` turns the backup's item keys
    /// ("sup:<old id>") into this phone's keys. Details already set on this phone win;
    /// skips, per-time ticks and refill dates are added, never removed.
    static func importFromBackup(_ b: File, keyMap: [String: String]) {
        var f = load()
        func mapKey(_ k: String) -> String? { keyMap[k] ?? (keyMap.isEmpty ? k : nil) }
        func mapSlot(_ id: String) -> String? {
            guard let at = id.lastIndex(of: "@") else { return nil }
            return mapKey(String(id[..<at])).map { $0 + String(id[at...]) }
        }
        for (k, m) in b.meta { if let nk = mapKey(k), f.meta[nk] == nil { f.meta[nk] = m } }
        for (day, ids) in b.skips {
            let add = ids.compactMap(mapSlot)
            f.skips[day] = Array(Set((f.skips[day] ?? []) + add))
        }
        for (day, ids) in b.supplementTimes {
            let add = ids.compactMap(mapSlot)
            f.supplementTimes[day] = Array(Set((f.supplementTimes[day] ?? []) + add))
        }
        for (k, dates) in b.refills {
            guard let nk = mapKey(k) else { continue }
            let have = f.refills[nk] ?? []
            f.refills[nk] = have + dates.filter { d in !have.contains { abs($0.timeIntervalSince(d)) < 1 } }
        }
        save(f)
    }

    /// Cloud restore: sets details for one item when this phone has none yet.
    static func importMetaIfMissing(_ m: DoseMeta, key: String, profileId: UUID?) {
        guard profileId == ActiveProfile.id || profileId == nil else {
            // Another profile's file: write it directly.
            let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            let u = dir.appendingPathComponent("dose-meta-\(profileId?.uuidString ?? "default").json")
            var f = (try? JSONDecoder().decode(File.self, from: Data(contentsOf: u))) ?? File()
            guard f.meta[key] == nil else { return }
            f.meta[key] = m
            if let d = try? JSONEncoder().encode(f) { try? d.write(to: u, options: .atomic) }
            return
        }
        var f = load()
        guard f.meta[key] == nil else { return }
        f.meta[key] = m
        save(f)
    }

    /// Sign-out wipe (LocalDataWiper): every profile's dose file, the dose reminders,
    /// the Lock Screen widget data and any dose card on the Lock Screen.
    static func wipeAll() {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let files = (try? FileManager.default.contentsOfDirectory(atPath: dir.path)) ?? []
        for name in files where name.hasPrefix("dose-meta-") && name.hasSuffix(".json") {
            try? FileManager.default.removeItem(at: dir.appendingPathComponent(name))
        }
        cache = nil; cacheURL = nil
        let c = UNUserNotificationCenter.current()
        Task {
            let ids = await c.pendingNotificationRequests().map(\.identifier).filter { $0.hasPrefix("dose_") || $0.hasPrefix("dosesnooze_") }
            c.removePendingNotificationRequests(withIdentifiers: ids)
        }
        UserDefaults(suiteName: WidgetSnapshotWriter.appGroupId)?.removeObject(forKey: DoseWidgetBridge.key)
        WidgetCenter.shared.reloadTimelines(ofKind: DoseWidgetBridge.kind)
        for a in Activity<DoseActivityAttributes>.activities {
            Task { await a.end(nil, dismissalPolicy: .immediate) }
        }
    }

    static func meta(_ key: String) -> DoseMeta { load().meta[key] ?? DoseMeta() }
    static func setMeta(_ m: DoseMeta, for key: String, name: String) {
        var f = load(); f.meta[key] = m; save(f)
        DoseReminders.reschedule(key: key, name: name, meta: m)
        DoseLiveActivity.refresh(context: SharedModelContainer.shared.mainContext)
    }

    static func key(_ s: UserSupplement) -> String { "sup:\(s.id.uuidString)" }
    static func key(_ m: Medication) -> String { "med:\(m.id.uuidString)" }

    private static let palette = ["FBBF24", "60A5FA", "FF7A45", "4ADE80", "A594F9", "2DD4BF", "F472B6"]
    /// Same colour for an item on every launch, in the widget and on the Lock Screen
    /// (String.hashValue changes every launch, so it is not used here).
    static func color(for key: String) -> String {
        var h: UInt32 = 5381
        for b in key.utf8 { h = (h &* 33) &+ UInt32(b) }
        return palette[Int(h % UInt32(palette.count))]
    }

    /// The details the screens show for an item: the saved card, or for a supplement never
    /// edited, the same guess the today list uses (from its old free-text timing).
    static func meta(_ key: String, context: ModelContext) -> DoseMeta {
        if let m = load().meta[key] { return m }
        if key.hasPrefix("sup:"), let s = UserSupplementStore.active(context: context).first(where: { self.key($0) == key }) {
            return DoseMeta(when: guessWhen(s.timing, name: s.name))
        }
        return DoseMeta()
    }

    // MARK: Today

    static var dayKey: String { CrewDay.key(.now) }

    /// "HH:mm" on a given day as a date.
    static func date(of time: String, on day: Date) -> Date? {
        let p = time.split(separator: ":").compactMap { Int($0) }
        guard p.count == 2 else { return nil }
        return Calendar.current.date(bySettingHour: p[0], minute: p[1], second: 0, of: day)
    }

    static func slots(context: ModelContext) -> [DoseSlot] {
        let f = load()
        let now = Date()
        let hm = DateFormatter(); hm.locale = Locale(identifier: "en_US_POSIX"); hm.dateFormat = "HH:mm"
        let nowHM = hm.string(from: now)
        let trainedToday = workoutDoneToday(context: context)
        let skipped = Set(f.skips[dayKey] ?? [])
        // Rest day (wave 6 · 5B): workout-linked doses move to one morning time.
        let restToday = RestDayDoses.isRestToday(trainedToday: trainedToday, context: context)
        let restTime = RestDayDoses.time
        var out: [DoseSlot] = []

        // Dec 30 (Emin: "Whey və collagen yenə görünür", collagen set for night showed "İndi · oyandın"):
        // the same item can be both a supplement and a medicine ("Collagen" in Qida əlavələri and
        // "Collagen II" in Dərmanlar). The night time was saved on one, the other had no card and fell back
        // to the morning default, so it showed as due all day. Now the copy without a saved card is left out.
        let sups = UserSupplementStore.active(context: context)
        let meds = MedicationStore.active(context: context)
        func norm(_ n: String) -> String { n.lowercased().filter { $0.isLetter || $0.isNumber } }
        func same(_ a: String, _ b: String) -> Bool {
            let x = norm(a), y = norm(b)
            guard !x.isEmpty, !y.isEmpty else { return false }
            if x == y { return true }
            let (short, long) = x.count < y.count ? (x, y) : (y, x)
            return short.count >= 5 && long.hasPrefix(short)
        }
        let savedMedNames = meds.filter { f.meta[key($0)] != nil }.map(\.name)

        // Supplements: taken = today's existing checklist (one time) or our per-time list (2+ times).
        let takenNames = Set(todayHealthLog(context: context)?.supplementsTaken ?? [])
        let perTime = Set(f.supplementTimes[dayKey] ?? [])
        for s in sups {
            let k = key(s)
            let isSaved = f.meta[k] != nil
            if !isSaved, savedMedNames.contains(where: { same($0, s.name) }) { continue }   // the medicine's card has the time
            let m = f.meta[k] ?? DoseMeta(when: guessWhen(s.timing, name: s.name))
            if !m.takenOn(.now) { continue }   // Dec 25: not one of this dose's weekdays
            let times = m.doseTimes
            for t in times {
                let id = "\(k)@\(t)"
                // The Food tab checklist ticks the whole day at once, so a tick there counts for every time.
                let taken = takenNames.contains(s.name) || (times.count > 1 && perTime.contains(id))
                let rest = restToday && m.when.isWorkout
                if rest && !m.onRestDays { continue }   // Dec 25: "after gym only" → nothing on rest days
                var state: DoseSlot.State
                let at = DoseAnchors.effective(m.when, t)   // T5 A: wake / bedtime
                if taken { state = .taken }
                else if skipped.contains(id) { state = .skipped }
                else if rest { state = restTime <= nowHM ? .due : .later }
                else if m.when.isWorkout { state = (m.when == .afterWorkout ? trainedToday : true) ? .due : .waiting }
                else { state = at <= nowHM ? .due : .later }
                out.append(DoseSlot(id: id, key: k, kind: .supplement, name: s.name, dose: s.dose, time: rest ? restTime : at, when: m.when,
                                    purpose: m.purpose, colorHex: color(for: k), state: state, restDay: rest, saved: isSaved))
            }
        }
        // Medicines: taken = MedicationDoseLog today (one per time slot, in order).
        for med in meds {
            let k = key(med)
            let isSaved = f.meta[k] != nil
            // Same item listed as a supplement too: without its own card, the supplement's entry is the one shown.
            if !isSaved, sups.contains(where: { same($0.name, med.name) }) { continue }
            let m = f.meta[k] ?? DoseMeta(when: guessWhen(med.notes, name: med.name))
            if m.courseDone || !m.takenOn(.now) { continue }
            let logsToday = medLogsToday(med, context: context)
            if med.frequency == .asNeeded {
                out.append(DoseSlot(id: "\(k)@any", key: k, kind: .medicine, name: med.name, dose: med.dose, time: "",
                                    when: m.when, purpose: m.purpose, colorHex: color(for: k), state: .asNeeded))
                continue
            }
            // Weekly / monthly medicines only show on the day they are due (existing rule in MedicationsView).
            if med.frequency != .daily, !isDueToday(med, context: context), logsToday == 0 { continue }
            // Today's logs fill the times in order, skipping times that were skipped on purpose
            // (so "skip 08:30, take 20:00" shows 08:30 skipped and 20:00 taken).
            var logsLeft = logsToday
            for t in m.doseTimes {
                let id = "\(k)@\(t)"
                let rest = restToday && m.when.isWorkout
                if rest && !m.onRestDays { continue }   // Dec 25: "after gym only" → nothing on rest days
                var state: DoseSlot.State
                let at = DoseAnchors.effective(m.when, t)   // T5 A: wake / bedtime
                if skipped.contains(id) { state = .skipped }
                else if logsLeft > 0 { state = .taken; logsLeft -= 1 }
                else if rest { state = restTime <= nowHM ? .due : .later }
                else if m.when.isWorkout { state = (m.when == .afterWorkout ? trainedToday : true) ? .due : .waiting }
                else { state = at <= nowHM ? .due : .later }
                out.append(DoseSlot(id: id, key: k, kind: .medicine, name: med.name, dose: med.dose, time: rest ? restTime : at, when: m.when,
                                    purpose: m.purpose, colorHex: color(for: k), state: state, restDay: rest, saved: isSaved))
            }
        }
        return out.sorted { ($0.time.isEmpty ? "99" : $0.time) < ($1.time.isEmpty ? "99" : $1.time) }
    }

    /// The one card on top: a due dose first, then a workout dose after training, then the next later one.
    static func next(_ slots: [DoseSlot]) -> DoseSlot? {
        slots.first { $0.state == .due && $0.canNudge } ?? slots.first { $0.state == .later && $0.canNudge }
    }

    // MARK: Actions

    /// Dec 27 (old bug 39 "whey logged as food does not tick the supplement"): logging whey or a protein
    /// shake as food ticks today's matching supplement, without adding its protein a second time.
    static func foodLogged(_ foodName: String, context: ModelContext) {
        let f = foodName.lowercased()
        let words = ["whey", "protein powder", "protein shake", "casein", "zülal tozu", "protein kokteyl"]
        guard words.contains(where: { f.contains($0) }) else { return }
        guard let slot = slots(context: context).first(where: { s in
            s.kind == .supplement && s.state != .taken && s.state != .skipped &&
            ["whey", "protein", "zülal", "casein", "kazein"].contains { s.name.lowercased().contains($0) }
        }) else { return }
        take(slot, context: context, addsProtein: false)
    }

    static func take(_ slot: DoseSlot, context: ModelContext, addsProtein: Bool = true) {
        var f = load()
        let m = f.meta[slot.key] ?? meta(slot.key, context: context)
        if slot.kind == .supplement {
            if m.doseTimes.count > 1 {
                var list = f.supplementTimes[dayKey] ?? []
                if !list.contains(slot.id) { list.append(slot.id) }
                f.supplementTimes[dayKey] = list
                // Tick the existing checklist once every time of the day is done.
                if m.doseTimes.map({ "\(slot.key)@\($0)" }).allSatisfy(list.contains) {
                    tickChecklist(slot.name, ownProtein: m.proteinGrams > 0, context: context)
                }
            } else {
                tickChecklist(slot.name, ownProtein: m.proteinGrams > 0, context: context)
            }
            if addsProtein && m.proteinGrams > 0 { addProtein(m.proteinGrams, name: slot.name, context: context) }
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
        DoseReminders.clearToday(slotId: slot.id)
        DoseLiveActivity.refresh(context: context)
        WatchHealthPush.pushMeds(context: context)   // wave 5 · 3A: the Watch list shows supplements too
    }

    /// Ticks the Food tab checklist the same way the checklist itself does (its food entry
    /// included), unless the item has its own protein amount, which is added separately.
    private static func tickChecklist(_ name: String, ownProtein: Bool, context: ModelContext) {
        let taken = Set(todayHealthLog(context: context)?.supplementsTaken ?? [])
        guard !taken.contains(name) else { return }
        if ownProtein {
            SupplementFoodLink.tick(name, context: context)
        } else {
            _ = SupplementDayStore.toggle(name, taken: taken, context: context)
        }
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
        DoseReminders.clearToday(slotId: slot.id)
        DoseLiveActivity.refresh(context: SharedModelContainer.shared.mainContext)
    }

    static func refill(key: String, name: String, amount: Double) {
        var f = load()
        var m = f.meta[key] ?? meta(key, context: SharedModelContainer.shared.mainContext)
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
            if d.due == 0 { continue }   // QA Dec 31: a day with nothing due neither breaks nor adds to the streak
            if d.rate >= 0.999 { n += 1 } else { break }
        }
        return n
    }

    struct DayRate: Hashable {
        let day: String
        let rate: Double
        /// QA Dec 31: doses due that day (0 = nothing scheduled; rate is then 1, nothing was missed).
        var due: Int = 1
    }

    /// Share of scheduled doses taken per day (supplement checklist + medicine logs), oldest first.
    /// QA Dec 31: only doses due on that day count (weekday schedule and start date, DoseMeta.takenOn);
    /// it used to count every supplement as due every day, so a Mon/Wed/Fri dose broke the streak.
    static func history(days: Int, context: ModelContext) -> [DayRate] {
        let pid = ActiveProfile.id
        let start = Calendar.current.date(byAdding: .day, value: -(days - 1), to: Calendar.current.startOfDay(for: .now)) ?? .now
        let logs = (try? context.fetch(FetchDescriptor<HealthLog>(predicate: #Predicate { $0.profileId == pid && $0.date >= start }))) ?? []
        let medLogs = (try? context.fetch(FetchDescriptor<MedicationDoseLog>(predicate: #Predicate { $0.profileId == pid && $0.takenAt >= start }))) ?? []
        let f = load()
        let sups = UserSupplementStore.active(context: context)
        let dailyMeds = MedicationStore.active(context: context).filter { $0.frequency == .daily && !(f.meta[key($0)]?.courseDone ?? false) }
        guard !sups.isEmpty || !dailyMeds.isEmpty else { return [] }
        // A supplement without a saved card has no weekday list or start date: due every day (same as slots()).
        let supMeta: [(name: String, meta: DoseMeta?)] = sups.map { ($0.name, f.meta[key($0)]) }
        let medMeta: [(id: UUID, meta: DoseMeta)] = dailyMeds.map { ($0.id, f.meta[key($0)] ?? DoseMeta()) }
        let dailyIds = Set(dailyMeds.map(\.id))   // weekly / as-needed logs do not count toward daily doses
        return CrewDay.range(from: start, to: .now).map { day in
            let dayDate = CrewDay.date(day) ?? start
            let dueSups = supMeta.filter { $0.meta?.takenOn(dayDate) ?? true }
            let dueMeds = medMeta.filter { $0.meta.takenOn(dayDate) }
            let planned = dueSups.count + dueMeds.reduce(0) { $0 + $1.meta.dosesPerDay }
            guard planned > 0 else { return DayRate(day: day, rate: 1, due: 0) }
            let names = Set(logs.filter { CrewDay.key($0.date) == day }.flatMap(\.supplementsTaken))
            let s = dueSups.filter { names.contains($0.name) }.count
            let dueMedIds = Set(dueMeds.map { $0.id })
            let m = min(medLogs.filter { dailyIds.contains($0.medicationId) && dueMedIds.contains($0.medicationId) && CrewDay.key($0.takenAt) == day }.count,
                        dueMeds.reduce(0) { $0 + $1.meta.dosesPerDay })
            return DayRate(day: day, rate: Double(s + m) / Double(planned), due: planned)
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
        // Dec 30: gym sessions only (Emin: "Why this notification?" — a walk made the after-workout whey due).
        // Same rule as the week count: Paya's own sessions, plus Apple Fitness strength workouts.
        let end = Calendar.current.date(byAdding: .day, value: 1, to: start) ?? .distantFuture
        let d = FetchDescriptor<TrainingSession>(predicate: #Predicate { $0.profileId == pid && $0.date >= start && $0.date < end && $0.isCompleted })
        return ((try? context.fetch(d)) ?? []).contains { GymWeek.isGym($0) }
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

    /// Same due date as the Medications screen (last dose, or the start date, plus the interval),
    /// counted by day so the dose shows from the morning of that day.
    private static func isDueToday(_ med: Medication, context: ModelContext) -> Bool {
        guard let next = MedicationStore.nextDueDate(med, context: context) else { return false }
        return Calendar.current.startOfDay(for: next) <= Calendar.current.startOfDay(for: .now)
    }

    /// Reads the old free-text timing ("morning", "post-workout"...) once, as a starting point.
    /// Dec 25: also looks at the name when the timing text says nothing, so a supplement nobody set up
    /// isn't offered every morning (Emin: creatine and whey are after the gym, not mornings).
    static func guessWhen(_ text: String, name: String) -> DoseWhen {
        let t = text.trimmingCharacters(in: .whitespaces)
        if !t.isEmpty { return guessWhen(t) }
        let n = name.lowercased()
        if ["creatin", "kreatin", "whey", "protein", "zülal", "casein"].contains(where: { n.contains($0) }) { return .afterWorkout }
        if ["magnes", "melaton", "zma", "ashwagand"].contains(where: { n.contains($0) }) { return .evening }
        return guessWhen(t)
    }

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
// Dose-time reminders are the on-time path that never needs the app to be open: a
// time-sensitive notification at each dose time with "I took it" and "In 10 min" buttons
// (category registered in PayaNotificationDelegate). They are scheduled one day at a time
// (not repeating), so a dose taken early cancels that day's reminder. Up to 7 days ahead,
// fewer when there are many doses, to stay under iOS's 64 pending notifications.
// Re-planned on every app open / close, every take, skip and edit, and every button press.
// Only items whose card was saved get a reminder (as before). Medicines: daily ones with a
// saved card; the existing 9:30 medicine reminder (LifestyleReminderScheduler) stays and is
// cancelled for the day once the dose is logged.

enum DoseReminders {
    static let categoryId = "dose_actions"
    static let takeAction = "dose_take"
    static let snoozeAction = "dose_snooze"
    private static let slotKey = "doseSlot"

    static var category: UNNotificationCategory {
        let take = UNNotificationAction(identifier: takeAction,
                                        title: DeepL10n.t("I took it", az: "Qəbul etdim", tr: "Aldım", ru: "Принял(а)"),
                                        options: [])
        let snooze = UNNotificationAction(identifier: snoozeAction,
                                          title: DeepL10n.t("In 10 min", az: "10 dəq sonra", tr: "10 dk sonra", ru: "Через 10 мин"),
                                          options: [])
        return UNNotificationCategory(identifier: categoryId, actions: [take, snooze], intentIdentifiers: [], options: [])
    }

    /// Kept for callers that change one item; re-plans every dose reminder.
    static func reschedule(key: String, name: String, meta: DoseMeta) {
        syncAll(context: SharedModelContainer.shared.mainContext)
        rescheduleRefill(key: key, name: name, meta: meta)
    }

    private static var syncTask: Task<Void, Never>? = nil

    /// Dec 27: a dose time inside your usual sleep. Evening and night doses (17:00 or later) come 30 minutes
    /// before your usual bedtime the same evening; earlier ones come when you wake (Backlog NC 21 A).
    static func awakeTime(_ planned: Date) -> Date {
        guard NotifyFacts.inSleepWindow(planned), let w = DoseAnchors.usualSleepWindow else { return planned }
        let cal = Calendar.current
        let hour = cal.component(.hour, from: planned)
        guard hour >= 17 else { return NotifyFacts.outOfSleep(planned) }
        let bed = w.bed % 1440
        let before = max(17 * 60, bed - 30)
        return cal.startOfDay(for: planned).addingTimeInterval(Double(before) * 60)
    }

    static func syncAll(context: ModelContext) {
        let plan = buildPlan(context: context)
        syncTask?.cancel()
        syncTask = Task { await apply(plan) }
    }

    /// QA Dec 31: same as `syncAll`, but finishes before it returns. NotificationEvents.refresh calls it on every
    /// wake (background ones too), so the rolling window of dose reminders (28 requests, up to 7 days) moves
    /// forward even when the app isn't opened, and the work is done before iOS suspends the app again.
    static func syncAllAndWait(context: ModelContext) async {
        let plan = buildPlan(context: context)
        syncTask?.cancel()
        syncTask = nil
        await apply(plan)
    }

    /// Replaces the pending dose reminders with `plan` (refill and workout-event reminders stay).
    private static func apply(_ plan: [UNNotificationRequest]) async {
        let c = UNUserNotificationCenter.current()
        let planIds = Set(plan.map(\.identifier))
        // Dec 30: a moved reminder only stays while its dose still exists at that time. After an edit
        // (morning → night) or a delete, the old moved one is removed too.
        let planSlots = Set(plan.compactMap { $0.content.userInfo[slotKey] as? String })
        let old = await c.pendingNotificationRequests()
            // Backlog NC: a reminder the shared check moved later (you were driving or asleep) stays,
            // unless the new plan has the same reminder.
            .filter { r in
                guard NotifyGate.isDeferred(r) else { return true }
                if planIds.contains(r.identifier) { return true }
                guard let slot = r.content.userInfo[slotKey] as? String else { return false }
                return !planSlots.contains(slot)
            }
            .map(\.identifier)
            .filter { $0.hasPrefix("dose_") && !$0.hasSuffix("_refill") && !$0.hasSuffix("_event") }   // workout reminders (T5) stay   // also clears the old repeating ones
        guard !Task.isCancelled else { return }
        c.removePendingNotificationRequests(withIdentifiers: old)
        for r in plan {
            guard !Task.isCancelled else { return }
            try? await c.add(r)
        }
    }

    static func reminderContent(name: String, dose: String, slotId: String, body: String? = nil) -> UNMutableNotificationContent {
        content(name: name, dose: dose, slotId: slotId, body: body)
    }

    private static func content(name: String, dose: String, slotId: String, body: String? = nil) -> UNMutableNotificationContent {
        let content = UNMutableNotificationContent()
        content.title = name
        if !dose.isEmpty { content.subtitle = dose }
        content.body = body ?? NCopy.t("Now", "İndi")
        content.sound = .default
        content.interruptionLevel = .timeSensitive
        content.categoryIdentifier = categoryId
        content.threadIdentifier = "paya_doses"
        content.userInfo = ["destination": NotificationDestination.health.rawValue, slotKey: slotId]
        return content
    }

    private static func buildPlan(context: ModelContext) -> [UNNotificationRequest] {
        let todaySlots = DoseStore.slots(context: context)
        struct Item { let key: String; let name: String; let dose: String; let meta: DoseMeta }
        var items: [Item] = []
        var workoutItems: [Item] = []   // wave 6 · 5B: reminded at the rest-day time on rest days only
        for s in UserSupplementStore.active(context: context) {
            let k = DoseStore.key(s)
            if let m = DoseStore.savedMeta(k, profileId: ActiveProfile.id) {
                if m.when.isWorkout { workoutItems.append(Item(key: k, name: s.name, dose: s.dose, meta: m)) }
                else { items.append(Item(key: k, name: s.name, dose: s.dose, meta: m)) }
            }
        }
        for med in MedicationStore.active(context: context) where med.frequency == .daily {
            let k = DoseStore.key(med)
            if let m = DoseStore.savedMeta(k, profileId: ActiveProfile.id), !m.courseDone {
                if m.when.isWorkout { workoutItems.append(Item(key: k, name: med.name, dose: med.dose, meta: m)) }
                else { items.append(Item(key: k, name: med.name, dose: med.dose, meta: m)) }
            }
        }
        // Each timed dose has 2 requests now (reminder + one follow-up, T5 A); iOS keeps 64 at most.
        let perDay = items.reduce(0) { $0 + $1.meta.doseTimes.count * ($1.meta.important ? 4 : 2) } + workoutItems.count   // U8: 3 extra for important
        guard perDay > 0 else { return [] }
        let days = max(1, min(7, 28 / perDay))
        let cal = Calendar.current
        let today = cal.startOfDay(for: .now)
        var out: [UNNotificationRequest] = []
        for offset in 0..<days {
            guard let day = cal.date(byAdding: .day, value: offset, to: today) else { continue }
            let dayKey = CrewDay.key(day)
            for it in items {
                if let total = it.meta.courseDays, let start = it.meta.courseStart,
                   let last = cal.date(byAdding: .day, value: total - 1, to: cal.startOfDay(for: start)), day > last { continue }
                if !it.meta.takenOn(day) { continue }   // Dec 25: weekdays
                for t in it.meta.doseTimes {
                    let slotId = "\(it.key)@\(t)"
                    guard let planned = DoseStore.date(of: DoseAnchors.effective(it.meta.when, t, on: day), on: day) else { continue }
                    // Backlog NC 21 A (Emin, Dec 26): a dose time inside your usual sleep comes when you wake. Never dropped.
                    let at = DoseReminders.awakeTime(planned)
                    if offset == 0, let st = todaySlots.first(where: { $0.id == slotId })?.state, st == .taken || st == .skipped { continue }
                    if at > .now {
                        let comps = cal.dateComponents([.year, .month, .day, .hour, .minute], from: at)
                        out.append(UNNotificationRequest(identifier: "dose_\(slotId)_\(dayKey)",
                                                         content: content(name: it.name, dose: it.dose, slotId: slotId),
                                                         trigger: UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)))
                    }
                    // U8 A: important medicine → back every 10 minutes, 3 times, then quiet.
                    if it.meta.important {
                        for n in 1...3 {
                            // Backlog NC 24 B: the 3 repeats wait while you sleep and come when you wake.
                            guard let raw = cal.date(byAdding: .minute, value: 10 * n, to: at) else { continue }
                            // Dec 27: a repeat that would fall in your sleep is dropped, never moved to the morning.
                            guard !NotifyFacts.inSleepWindow(raw), case let again = raw, again > .now else { continue }
                            let comps = cal.dateComponents([.year, .month, .day, .hour, .minute], from: again)
                            out.append(UNNotificationRequest(identifier: "dose_\(slotId)_\(dayKey)_tap\(n)",
                                                             content: content(name: it.name, dose: it.dose, slotId: slotId,
                                                                              body: NCopy.f("Not marked yet · %lld/3", "Hələ qeyd olunmayıb · %lld/3", n)),
                                                             trigger: UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)))
                        }
                    }
                    // T5 A: missed → one more reminder an hour later, then quiet.
                    // Dec 27 (Emin: collagen is for night but the reminder came in the morning): the
                    // "not marked yet" follow-up an hour after an evening dose fell in sleep and moved to the
                    // next morning. Now it is dropped when it would fall in sleep.
                    else if let raw = cal.date(byAdding: .hour, value: 1, to: at), !NotifyFacts.inSleepWindow(raw),
                            case let again = raw, again > .now {
                        let comps = cal.dateComponents([.year, .month, .day, .hour, .minute], from: again)
                        out.append(UNNotificationRequest(identifier: "dose_\(slotId)_\(dayKey)_again",
                                                         content: content(name: it.name, dose: it.dose, slotId: slotId,
                                                                          body: NCopy.t("Not marked yet", "Hələ qeyd olunmayıb")),
                                                         trigger: UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)))
                    }
                }
            }
            // Rest day: workout-linked doses get one reminder at the rest-day time (5B).
            let restDay = offset == 0
                ? RestDayDoses.isRestToday(trainedToday: DoseStore.workoutDoneToday(context: context), context: context)
                : !RestDayDoses.isTrainingDay(day, context: context)
            if restDay, let at = DoseStore.date(of: RestDayDoses.time, on: day), at > .now {
                let comps = cal.dateComponents([.year, .month, .day, .hour, .minute], from: at)
                for it in workoutItems {
                    if !it.meta.onRestDays || !it.meta.takenOn(day) { continue }   // Dec 25: after gym only / weekdays
                    if let total = it.meta.courseDays, let start = it.meta.courseStart,
                       let last = cal.date(byAdding: .day, value: total - 1, to: cal.startOfDay(for: start)), day > last { continue }
                    guard let t = it.meta.doseTimes.first else { continue }
                    let slotId = "\(it.key)@\(t)"
                    if offset == 0, let st = todaySlots.first(where: { $0.id == slotId })?.state, st == .taken || st == .skipped { continue }
                    out.append(UNNotificationRequest(identifier: "dose_\(slotId)_\(dayKey)",
                                                     content: content(name: it.name, dose: it.dose, slotId: slotId, body: BW.t("Rest day today")),
                                                     trigger: UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)))
                }
            }
        }
        return out
    }

    /// A dose was taken or skipped: drop today's reminder for it (pending and already shown).
    static func clearToday(slotId: String) {
        let ids = ["dose_\(slotId)_\(DoseStore.dayKey)", "dosesnooze_\(slotId)",
                   "dose_\(slotId)_\(DoseStore.dayKey)_again", "dose_\(slotId)_\(DoseStore.dayKey)_event",
                   "dose_\(slotId)_\(DoseStore.dayKey)_tap1", "dose_\(slotId)_\(DoseStore.dayKey)_tap2",
                   "dose_\(slotId)_\(DoseStore.dayKey)_tap3"]
        let c = UNUserNotificationCenter.current()
        c.removePendingNotificationRequests(withIdentifiers: ids)
        c.removeDeliveredNotifications(withIdentifiers: ids)
    }

    /// Handles the two buttons on a dose reminder. Returns false for anything else.
    /// `done` is called when the work is finished (the app may be running in the background).
    static func handle(_ response: UNNotificationResponse, done: @escaping () -> Void) -> Bool {
        let action = response.actionIdentifier
        guard action == takeAction || action == snoozeAction,
              let slotId = response.notification.request.content.userInfo[slotKey] as? String else { return false }
        let context = SharedModelContainer.shared.mainContext
        if action == takeAction {
            if let slot = DoseStore.slots(context: context).first(where: { $0.id == slotId }), slot.state != .taken {
                DoseStore.take(slot, context: context)
                NotificationCenter.default.post(name: .payaDoseTakenFromActivity, object: nil)
            }
            syncAll(context: context)
            done()
        } else {
            let req = response.notification.request
            let again = UNNotificationRequest(identifier: "dosesnooze_\(slotId)",
                                              content: (req.content.mutableCopy() as? UNMutableNotificationContent) ?? UNMutableNotificationContent(),
                                              trigger: UNTimeIntervalNotificationTrigger(timeInterval: 10 * 60, repeats: false))
            Task {
                try? await UNUserNotificationCenter.current().add(again)
                done()
            }
        }
        return true
    }

    /// One reminder `refillLeadDays` before the stock runs out.
    static func rescheduleRefill(key: String, name: String, meta: DoseMeta) {
        let id = "dose_\(key)_refill"
        let c = UNUserNotificationCenter.current()
        c.removePendingNotificationRequests(withIdentifiers: [id])
        guard let left = meta.daysLeft, left > meta.refillLeadDays else { return }
        guard let when = Calendar.current.date(byAdding: .day, value: left - meta.refillLeadDays, to: Calendar.current.startOfDay(for: .now))?
            .addingTimeInterval(19.5 * 3600) else { return }   // Backlog NC 23 A: in the evening (was 10:00)
        let content = UNMutableNotificationContent()
        content.title = NCopy.f("%@ is running out", "%@ bitir", name)
        content.body = NCopy.f("%lld days left", "%lld günlük qalıb", meta.refillLeadDays)
        content.categoryIdentifier = NCopy.viewCategory
        let comps = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: when)
        c.add(UNNotificationRequest(identifier: id, content: content, trigger: UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)))
    }
}
