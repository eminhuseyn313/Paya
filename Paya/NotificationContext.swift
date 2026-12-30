import Foundation
import CoreMotion
import HealthKit
import UserNotifications
import SwiftData

// MARK: - Backlog NC (Emin, Dec 26): notifications that fit what you're doing
//
// Emin's picks: X1 A (shared check), X2 A (held → 1 later, the most important), X3 A (max 6 a day,
// medicine always comes). This file is the shared part every notification goes through:
//
//  - NotifyNow:   what the person is doing right now (asleep, in a workout, driving, walking),
//                 from the phone's own motion chip (live, no Watch/Fitbit sync delay), Apple Health
//                 (workouts, stand hours, sleep) and the learned sleep window (DoseAnchors).
//  - NotifyGate:  delivers a notification now, or holds it while asleep / in a workout / driving,
//                 and keeps the daily count at 6 (medicine, live workout cues and alarms not counted).
//  - Held queue:  when the reason ends, ONE held notification comes (the most important). Held medicine
//                 always comes. Held items older than 6 h are dropped.
//
// What iOS allows (honest): a notification planned for later cannot look at the phone at the moment it
// fires. So planned ones are checked every time Paya wakes (opening the app, new steps / sleep / workout
// in Apple Health, the hourly background refresh): one due in the next 15 minutes while you are blocked is
// moved 15 minutes later. Notifications that fire with no Paya wake in between are not re-checked.

// MARK: Kinds

struct NotifyKind {
    let name: String
    /// Higher = more important. Used for the daily limit and for "1 held, the most important".
    let priority: Int
    /// Medicine: blocked only by sleep and driving, never dropped, not counted toward the limit.
    var isMedicine = false
    /// Live workout cues and alarms: never held, never counted.
    var isExempt = false
    /// Also waits while you are walking (step milestones: "when the walk ends").
    var holdWhileWalking = false
    /// Only comes while you are walking or running outside (dirty air, pick 4 B).
    var needsMoving = false

    static let medicine = NotifyKind(name: "medicine", priority: 100, isMedicine: true)
    static let liveWorkout = NotifyKind(name: "live", priority: 99, isExempt: true)
    static let alarm = NotifyKind(name: "alarm", priority: 99, isExempt: true)
    static let illness = NotifyKind(name: "illness", priority: 90)
    static let preFlare = NotifyKind(name: "preflare", priority: 85)
    static let training = NotifyKind(name: "training", priority: 80)
    static let gym = NotifyKind(name: "gym", priority: 78)
    static let fuel = NotifyKind(name: "fuel", priority: 70)
    static let refuel = NotifyKind(name: "refuel", priority: 68)
    static let supplement = NotifyKind(name: "supplement", priority: 66)
    static let water = NotifyKind(name: "water", priority: 60)
    static let protein = NotifyKind(name: "protein", priority: 58)
    static let morning = NotifyKind(name: "morning", priority: 56)
    static let weighIn = NotifyKind(name: "weighin", priority: 50)
    static let move = NotifyKind(name: "move", priority: 48)
    static let air = NotifyKind(name: "air", priority: 46, needsMoving: true)
    static let light = NotifyKind(name: "light", priority: 44)
    static let eyes = NotifyKind(name: "eyes", priority: 42)
    static let weekly = NotifyKind(name: "weekly", priority: 40)
    static let monthly = NotifyKind(name: "monthly", priority: 38)
    static let milestone = NotifyKind(name: "milestone", priority: 36, holdWhileWalking: true)
    /// Backlog GG 10A: "Nigar passed you" in a group challenge, at most 1 a day.
    static let challenge = NotifyKind(name: "challenge", priority: 34)

    /// The kind of a request Paya scheduled earlier, read back from its identifier or the stored kind.
    static func of(id: String, userInfo: [AnyHashable: Any]) -> NotifyKind {
        if let n = userInfo[NotifyGate.kindKey] as? String, let k = all.first(where: { $0.name == n }) { return k }
        if id.hasPrefix("dose") || id.hasPrefix("lifestyle_med") { return .medicine }
        if id.hasPrefix("rest_timer") || id.hasPrefix("smart_rest") { return .liveWorkout }
        if id.hasPrefix("paya.smartalarm") { return .alarm }
        if id.hasPrefix("training_reminder_fuel") { return .fuel }
        if id.hasPrefix("training_reminder") { return .training }
        if id.hasPrefix("preflare") { return .preFlare }
        if id.hasPrefix("lifestyle_supp") { return .supplement }
        if id.hasPrefix("lifestyle_water") { return .water }
        if id.hasPrefix("lifestyle_meal") { return .protein }
        if id.hasPrefix("lifestyle_weigh") { return .weighIn }
        if id.hasPrefix("lifestyle_eyecare") { return .eyes }
        if id.hasPrefix("lifestyle_circadian") { return .light }
        if id.hasPrefix(InactivityNudge.idPrefix) { return .move }
        if id.hasPrefix("postworkout") { return .refuel }
        if id.hasPrefix("weekly") || id.hasPrefix("paya.dailyConsultant.weekly") { return .weekly }
        if id.hasPrefix("monthly") { return .monthly }
        if id.hasPrefix("morning") || id.hasPrefix("daily_briefing") || id.hasPrefix("paya.dailyConsultant.morning") { return .morning }
        if id.hasPrefix("milestone") || id.hasPrefix("bg_steps") { return .milestone }
        if id.hasPrefix("gg_overtake") { return .challenge }
        return NotifyKind(name: "other", priority: 30)
    }

    static let all: [NotifyKind] = [.medicine, .liveWorkout, .alarm, .illness, .preFlare, .training, .gym, .fuel, .refuel,
                                    .supplement, .water, .protein, .morning, .weighIn, .move, .air, .light, .eyes,
                                    .weekly, .monthly, .milestone, .challenge]
}

// MARK: What you are doing now

struct NotifyNow {
    var asleep = false
    var inWorkout = false
    var driving = false
    /// Walking or running in the last 5 minutes (phone motion).
    var walking = false
    var running = false
    /// When the phone last saw you walking, running or cycling (nil = no motion data).
    var lastActiveEnd: Date?
    /// The last walk of 10+ minutes: when it ended.
    var lastLongWalkEnd: Date?
    /// Apple Watch: stood in the current hour (nil = no Watch stand data).
    var stoodThisHour: Bool?
    var hasMotion = false

    /// X1 A: asleep, in a workout or driving → it waits. Medicine waits only for sleep and driving.
    func blocks(_ k: NotifyKind) -> Bool {
        if k.isExempt { return false }
        if k.isMedicine { return asleep || driving }
        if asleep || inWorkout || driving { return true }
        if k.holdWhileWalking && (walking || running) { return true }
        if k.needsMoving && !(walking || running) { return true }
        return false
    }
}

@MainActor
enum NotifyFacts {
    /// Last snapshot, so code that can't wait (schedulers) can still read it. Refreshed on every Paya wake.
    static private(set) var now = NotifyNow()
    static private(set) var takenAt = Date.distantPast

    /// Workouts from any app today (Apple Health), refreshed with the snapshot.
    static private(set) var otherAppWorkoutEnds: [Date] = []
    /// Minutes in daylight today (Apple Watch), nil = no data.
    static private(set) var daylightMinutesToday: Double?
    /// Last weight saved to Apple Health by any app or scale.
    static private(set) var lastHealthWeight: Date?

    static func refresh(force: Bool = false) async -> NotifyNow {
        if !force, Date().timeIntervalSince(takenAt) < 60 { return now }
        var s = NotifyNow()
        let since = Date().addingTimeInterval(-3 * 3600)
        let slices = await Self.motion(since: since)
        let nowT = Date().timeIntervalSince1970
        if !slices.isEmpty {
            s.hasMotion = true
            for (i, a) in slices.enumerated() {
                let end = i + 1 < slices.count ? slices[i + 1].start : nowT
                let active = (a.walking || a.running || a.cycling) && a.confidence >= 1
                if active { s.lastActiveEnd = Date(timeIntervalSince1970: max(s.lastActiveEnd?.timeIntervalSince1970 ?? 0, end)) }
                if a.walking && a.confidence >= 1 && end - a.start >= 10 * 60 {
                    s.lastLongWalkEnd = Date(timeIntervalSince1970: max(s.lastLongWalkEnd?.timeIntervalSince1970 ?? 0, end))
                }
            }
            if let cur = slices.last {
                let recent = nowT - 5 * 60
                // Current state, or the last one if it ended in the last 5 minutes.
                let lastActive = s.lastActiveEnd.map { $0.timeIntervalSince1970 >= recent } ?? false
                s.walking = (cur.walking && cur.confidence >= 1) || (lastActive && !cur.automotive && !cur.stationary)
                s.running = cur.running && cur.confidence >= 1
                s.driving = cur.automotive && cur.confidence >= 1
                // Running or cycling for 10+ minutes counts as a workout, even in another app.
                if (cur.running || cur.cycling), cur.confidence >= 1, nowT - cur.start >= 10 * 60 { s.inWorkout = true }
            }
            // Driving that just stopped (traffic light) still counts for 3 minutes.
            if !s.driving, let lastCar = slices.last(where: { $0.automotive && $0.confidence >= 1 }) {
                let idx = slices.lastIndex(where: { $0.start == lastCar.start }) ?? 0
                let end = idx + 1 < slices.count ? slices[idx + 1].start : nowT
                if nowT - end < 3 * 60 { s.driving = true }
            }
        }
        if UserDefaults.standard.bool(forKey: "paya_session_active") { s.inWorkout = true }
        s.asleep = Self.isAsleep(at: Date(), lastActiveEnd: s.lastActiveEnd)

        let health = await Self.healthBits()
        s.stoodThisHour = health.stood
        otherAppWorkoutEnds = health.workoutEnds.map { Date(timeIntervalSince1970: $0) }
        daylightMinutesToday = health.daylight
        lastHealthWeight = health.lastWeight.map { Date(timeIntervalSince1970: $0) }

        now = s
        takenAt = Date()
        return s
    }

    // MARK: Sleep window (learned by DoseAnchors from the last 14 nights)

    /// Inside your usual sleep, you have not woken yet today, and the phone has been still for 30 min.
    static func isAsleep(at date: Date, lastActiveEnd: Date?) -> Bool {
        guard inSleepWindow(date) else { return false }
        if let woke = DoseAnchors.wokeToday, woke <= date, Calendar.current.isDate(woke, inSameDayAs: date) { return false }
        if let a = lastActiveEnd, date.timeIntervalSince(a) < 30 * 60 { return false }
        return true
    }

    static func inSleepWindow(_ date: Date) -> Bool {
        guard let w = DoseAnchors.usualSleepWindow else { return false }
        let c = Calendar.current.dateComponents([.hour, .minute], from: date)
        let m = (c.hour ?? 0) * 60 + (c.minute ?? 0)
        let bed = w.bed % 1440, wake = w.wake % 1440
        return bed <= wake ? (m >= bed && m < wake) : (m >= bed || m < wake)
    }

    /// A planned time that falls in your usual sleep moves to your usual wake time (+ `extra` minutes).
    static func outOfSleep(_ date: Date, extra: Int = 0) -> Date {
        guard inSleepWindow(date), let w = DoseAnchors.usualSleepWindow else { return date }
        let cal = Calendar.current
        let wake = w.wake % 1440
        var day = cal.startOfDay(for: date)
        let c = cal.dateComponents([.hour, .minute], from: date)
        if (c.hour ?? 0) * 60 + (c.minute ?? 0) >= wake, let next = cal.date(byAdding: .day, value: 1, to: day) { day = next }
        return day.addingTimeInterval(Double(wake + extra) * 60)
    }

    // MARK: Training today (Paya + any app in Apple Health)

    static func trainedToday(context: ModelContext) -> Bool {
        DoseStore.workoutDoneToday(context: context) || !otherAppWorkoutEnds.isEmpty
    }

    /// End of the last workout today (Paya or any app), nil = none yet.
    static func lastWorkoutEnd(context: ModelContext) -> Date? {
        let pid = ActiveProfile.id
        let start = Calendar.current.startOfDay(for: .now)
        let d = FetchDescriptor<TrainingSession>(predicate: #Predicate { $0.profileId == pid && $0.date >= start && $0.isCompleted })
        let paya = ((try? context.fetch(d)) ?? []).filter { GymWeek.isGym($0) }.map { $0.date.addingTimeInterval(Double(max(1, $0.durationMinutes)) * 60) }
        return (paya + otherAppWorkoutEnds).max()
    }

    /// When food was last logged today (nil = nothing today).
    static func lastMealLogged(context: ModelContext) -> Date? {
        todaysMeals(context: context).map(\.loggedAt).max()
    }

    static func proteinLogged(since: Date, context: ModelContext) -> Bool {
        todaysMeals(context: context).contains { $0.loggedAt >= since && $0.protein >= 10 }
    }

    private static func todaysMeals(context: ModelContext) -> [MealLog] {
        let pid = ActiveProfile.id
        let start = Calendar.current.startOfDay(for: .now)
        let d = FetchDescriptor<NutritionLog>(predicate: #Predicate { $0.profileId == pid && $0.date >= start })
        return ((try? context.fetch(d)) ?? []).flatMap(\.meals)
    }

    /// Your usual dinner time (median of meals logged 17:00–22:30 in the last 14 days), minutes after midnight.
    static func usualDinnerMinutes(context: ModelContext) -> Int? {
        let pid = ActiveProfile.id
        guard let since = Calendar.current.date(byAdding: .day, value: -14, to: .now) else { return nil }
        let d = FetchDescriptor<NutritionLog>(predicate: #Predicate { $0.profileId == pid && $0.date >= since })
        let cal = Calendar.current
        let mins = ((try? context.fetch(d)) ?? []).flatMap(\.meals).map {
            cal.component(.hour, from: $0.loggedAt) * 60 + cal.component(.minute, from: $0.loggedAt)
        }.filter { $0 >= 17 * 60 && $0 <= 22 * 60 + 30 }
        guard mins.count >= 4 else { return nil }
        return mins.sorted()[mins.count / 2]
    }

    // MARK: Reads (nonisolated: results arrive on system queues, plain values out)

    /// Phone motion slices since `since`: start (seconds), flags, confidence 0/1/2.
    nonisolated static func motion(since: Date) async -> [(start: Double, walking: Bool, running: Bool, cycling: Bool, automotive: Bool, stationary: Bool, confidence: Int)] {
        guard CMMotionActivityManager.isActivityAvailable(),
              CMMotionActivityManager.authorizationStatus() == .authorized else { return [] }
        let manager = CMMotionActivityManager()
        return await withCheckedContinuation { cont in
            manager.queryActivityStarting(from: since, to: Date(), to: OperationQueue()) { acts, _ in
                let out = (acts ?? []).map { a in
                    (start: a.startDate.timeIntervalSince1970, walking: a.walking, running: a.running, cycling: a.cycling,
                     automotive: a.automotive, stationary: a.stationary, confidence: a.confidence.rawValue)
                }
                _ = manager   // keep the manager alive until the answer arrives
                cont.resume(returning: out)
            }
        }
    }

    /// Stand hour (Watch), today's workouts from other apps, daylight minutes today, last weight in Health.
    nonisolated static func healthBits() async -> (stood: Bool?, workoutEnds: [Double], daylight: Double?, lastWeight: Double?) {
        guard HKHealthStore.isHealthDataAvailable() else { return (nil, [], nil, nil) }
        let store = HKHealthStore()
        let cal = Calendar.current
        let dayStart = cal.startOfDay(for: Date())
        let hourStart = cal.dateInterval(of: .hour, for: Date())?.start ?? Date()

        func samples(_ type: HKSampleType, from: Date, limit: Int = HKObjectQueryNoLimit) async -> [HKSample] {
            await withCheckedContinuation { cont in
                let p = HKQuery.predicateForSamples(withStart: from, end: nil, options: [])
                let sort = [NSSortDescriptor(key: HKSampleSortIdentifierEndDate, ascending: false)]
                store.execute(HKSampleQuery(sampleType: type, predicate: p, limit: limit, sortDescriptors: sort) { _, s, _ in
                    cont.resume(returning: s ?? [])
                })
            }
        }

        var stood: Bool? = nil
        if let t = HKObjectType.categoryType(forIdentifier: .appleStandHour) {
            let s = await samples(t, from: hourStart).compactMap { $0 as? HKCategorySample }
            if !s.isEmpty { stood = s.contains { $0.value == HKCategoryValueAppleStandHour.stood.rawValue } }
        }
        let paya = Bundle.main.bundleIdentifier ?? "paya"
        let gymTypes: Set<HKWorkoutActivityType> = [.traditionalStrengthTraining, .functionalStrengthTraining,
                                                     .highIntensityIntervalTraining, .crossTraining, .coreTraining]
        let workouts = await samples(HKObjectType.workoutType(), from: dayStart)
            .filter { !$0.sourceRevision.source.bundleIdentifier.hasPrefix(paya) }   // Paya's own come from SwiftData
            .compactMap { $0 as? HKWorkout }
            .filter { gymTypes.contains($0.workoutActivityType) }   // Dec 30: walks/runs don't make after-workout doses due
            .map { $0.endDate.timeIntervalSince1970 }
        var daylight: Double? = nil
        if let t = HKObjectType.quantityType(forIdentifier: .timeInDaylight) {
            let s = await samples(t, from: dayStart).compactMap { $0 as? HKQuantitySample }
            if !s.isEmpty { daylight = s.reduce(0) { $0 + $1.quantity.doubleValue(for: .minute()) } }
        }
        var weight: Double? = nil
        if let t = HKObjectType.quantityType(forIdentifier: .bodyMass), let since = cal.date(byAdding: .day, value: -30, to: dayStart) {
            weight = await samples(t, from: since, limit: 1).first?.endDate.timeIntervalSince1970
        }
        return (stood, workouts, daylight, weight)
    }
}

// MARK: The gate

@MainActor
enum NotifyGate {
    static let kindKey = "nc_kind"
    static let deferredKey = "nc_deferred"

    /// A planned notification that the shared check moved later. Re-planning code leaves these alone.
    /// When a moved notification was first planned (Dec 30), so a dose reminder can't drift into the morning.
    static let origKey = "nc_orig_ts"
    static func isDeferred(_ r: UNNotificationRequest) -> Bool { (r.content.userInfo[deferredKey] as? String) == "1" }
    static let dailyLimit = 6
    private static let heldKey = "nc_held_v1"
    private static let ledgerKey = "nc_sent_"   // + yyyyMMdd → [id]

    // MARK: Deliver now (or hold)

    /// Shows `content` now, unless X1 says wait: then it is held and comes when the reason ends.
    static func deliver(_ content: UNMutableNotificationContent, id: String, kind: NotifyKind, after seconds: TimeInterval = 0) async {
        let s = await NotifyFacts.refresh()
        if s.blocks(kind) { hold(content, id: id, kind: kind); return }
        await send(content, id: id, kind: kind, after: seconds)
    }

    private static func send(_ content: UNMutableNotificationContent, id: String, kind: NotifyKind, after seconds: TimeInterval) async {
        let fire = Date().addingTimeInterval(seconds)
        guard await makeRoom(for: kind, on: fire, id: id) else { return }
        content.userInfo[kindKey] = kind.name
        let trigger: UNNotificationTrigger? = seconds > 0 ? UNTimeIntervalNotificationTrigger(timeInterval: max(1, seconds), repeats: false) : nil
        try? await UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: id, content: content, trigger: trigger))
        if !kind.isMedicine && !kind.isExempt { record(id, on: fire) }
    }

    // MARK: Schedule for later (daily limit only; checked again on every Paya wake)

    static func schedule(_ request: UNNotificationRequest, kind: NotifyKind) async {
        let fire = (request.trigger as? UNCalendarNotificationTrigger)?.nextTriggerDate()
            ?? (request.trigger as? UNTimeIntervalNotificationTrigger)?.nextTriggerDate()
            ?? Date()
        guard await makeRoom(for: kind, on: fire, id: request.identifier) else { return }
        let c = (request.content.mutableCopy() as? UNMutableNotificationContent) ?? UNMutableNotificationContent()
        c.userInfo[kindKey] = kind.name
        try? await UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: request.identifier, content: c, trigger: request.trigger))
    }

    /// Fire-and-forget version for code that isn't async.
    static func scheduleSoon(_ request: UNNotificationRequest, kind: NotifyKind) {
        Task { await schedule(request, kind: kind) }
    }

    // MARK: X3 A: at most 6 a day (medicine, live workout cues and alarms not counted)

    /// True when there is room. When the day is full, a less important planned one that day gives way.
    private static func makeRoom(for kind: NotifyKind, on day: Date, id: String) async -> Bool {
        if kind.isMedicine || kind.isExempt { return true }
        let cal = Calendar.current
        let center = UNUserNotificationCenter.current()
        var counted: [String: Int] = [:]   // id → priority
        for r in await center.pendingNotificationRequests() where r.identifier != id {
            let k = NotifyKind.of(id: r.identifier, userInfo: r.content.userInfo)
            guard !k.isMedicine, !k.isExempt else { continue }
            let next = (r.trigger as? UNCalendarNotificationTrigger)?.nextTriggerDate()
                ?? (r.trigger as? UNTimeIntervalNotificationTrigger)?.nextTriggerDate()
            if let next, cal.isDate(next, inSameDayAs: day) { counted[r.identifier] = k.priority }
        }
        if cal.isDateInToday(day) {
            for n in await center.deliveredNotifications() where n.request.identifier != id && cal.isDateInToday(n.date) {
                let k = NotifyKind.of(id: n.request.identifier, userInfo: n.request.content.userInfo)
                guard !k.isMedicine, !k.isExempt else { continue }
                counted[n.request.identifier] = 1000   // already shown: can't give way
            }
            for sent in ledger(cal.startOfDay(for: day)) where sent != id && counted[sent] == nil { counted[sent] = 1000 }
        }
        guard counted.count >= dailyLimit else { return true }
        // Full: the least important planned one gives way if this one matters more.
        if let weakest = counted.filter({ $0.value < 1000 }).min(by: { $0.value < $1.value }), weakest.value < kind.priority {
            center.removePendingNotificationRequests(withIdentifiers: [weakest.key])
            return true
        }
        return false
    }

    private static func ledger(_ day: Date) -> [String] {
        UserDefaults.standard.stringArray(forKey: ledgerKey + stamp(day)) ?? []
    }

    private static func record(_ id: String, on day: Date) {
        let key = ledgerKey + stamp(day)
        var list = UserDefaults.standard.stringArray(forKey: key) ?? []
        if !list.contains(id) { list.append(id) }
        UserDefaults.standard.set(list, forKey: key)
        // Forget yesterday's and older.
        if let y = Calendar.current.date(byAdding: .day, value: -1, to: day) {
            UserDefaults.standard.removeObject(forKey: ledgerKey + stamp(y))
        }
    }

    static func stamp(_ d: Date) -> String {
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyyMMdd"
        return f.string(from: d)
    }

    // MARK: X2 A: held notifications

    private struct Held: Codable {
        var id: String
        var title: String
        var subtitle: String
        var body: String
        var category: String
        var thread: String
        var info: [String: String]
        var kind: String
        var timeSensitive: Bool
        var heldAt: Double
    }

    private static func loadHeld() -> [Held] {
        guard let d = UserDefaults.standard.data(forKey: heldKey) else { return [] }
        return (try? JSONDecoder().decode([Held].self, from: d)) ?? []
    }
    private static func saveHeld(_ h: [Held]) {
        UserDefaults.standard.set(try? JSONEncoder().encode(h), forKey: heldKey)
    }

    static func hold(_ c: UNNotificationContent, id: String, kind: NotifyKind) {
        var info: [String: String] = [:]
        for (k, v) in c.userInfo { if let k = k as? String, let v = v as? String { info[k] = v } }
        var list = loadHeld().filter { $0.id != id }
        list.append(Held(id: id, title: c.title, subtitle: c.subtitle, body: c.body, category: c.categoryIdentifier,
                         thread: c.threadIdentifier, info: info, kind: kind.name,
                         timeSensitive: c.interruptionLevel == .timeSensitive, heldAt: Date().timeIntervalSince1970))
        saveHeld(list)
    }

    /// The reason ended: medicine comes all, then ONE other held notification, the most important.
    static func flushHeld(_ s: NotifyNow) async {
        var list = loadHeld()
        guard !list.isEmpty else { return }
        let now = Date().timeIntervalSince1970
        // Non-medicine held for more than 6 hours is out of date.
        list = list.filter { h in
            let k = NotifyKind.all.first(where: { $0.name == h.kind }) ?? .milestone
            return k.isMedicine || now - h.heldAt < 6 * 3600
        }
        var keep: [Held] = []
        var others: [(Held, NotifyKind)] = []
        for h in list {
            let k = NotifyKind.all.first(where: { $0.name == h.kind }) ?? .milestone
            if s.blocks(k) { keep.append(h); continue }
            if k.isMedicine { await send(content(h), id: h.id, kind: k, after: 1) } else { others.append((h, k)) }
        }
        if let best = others.max(by: { $0.1.priority < $1.1.priority }) {
            await send(content(best.0), id: best.0.id, kind: best.1, after: 1)
        }
        saveHeld(keep)
    }

    private static func content(_ h: Held) -> UNMutableNotificationContent {
        let c = UNMutableNotificationContent()
        c.title = h.title
        if !h.subtitle.isEmpty { c.subtitle = h.subtitle }
        c.body = h.body
        c.categoryIdentifier = h.category
        c.threadIdentifier = h.thread
        c.sound = .default
        if h.timeSensitive { c.interruptionLevel = .timeSensitive }
        var info: [AnyHashable: Any] = [:]
        for (k, v) in h.info { info[k] = v }
        c.userInfo = info
        return c
    }

    // MARK: X1 A for planned ones: moved 15 min when you are blocked

    /// Planned notifications due in the next 15 minutes move 15 minutes later while you are asleep,
    /// in a workout or driving (medicine: asleep or driving). Repeating ones can't be moved and stay.
    static func deferPendingIfBlocked(_ s: NotifyNow) async {
        guard s.asleep || s.inWorkout || s.driving || s.walking || s.running else { return }
        let center = UNUserNotificationCenter.current()
        let soon = Date().addingTimeInterval(15 * 60)
        for r in await center.pendingNotificationRequests() {
            guard let t = r.trigger else { continue }
            let next: Date?
            if let cal = t as? UNCalendarNotificationTrigger, !cal.repeats { next = cal.nextTriggerDate() }
            else if let ti = t as? UNTimeIntervalNotificationTrigger, !ti.repeats { next = ti.nextTriggerDate() }
            else { continue }
            guard let next, next <= soon else { continue }
            let k = NotifyKind.of(id: r.identifier, userInfo: r.content.userInfo)
            guard s.blocks(k), !k.needsMoving else { continue }
            let later = next.addingTimeInterval(15 * 60)
            // Dec 30 (Emin: collagen set for night kept reminding in the morning, even after editing it):
            // a dose reminder that came while you were asleep moved 15 min again and again until you woke.
            // A dose reminder now moves for 45 minutes at most; while you're asleep after that it is dropped
            // (tonight's dose never turns into a morning reminder). Other kinds work as before.
            let orig = (r.content.userInfo[origKey] as? Double).map { Date(timeIntervalSince1970: $0) } ?? next
            if r.identifier.hasPrefix("dose_"), later.timeIntervalSince(orig) > 45 * 60 {
                center.removePendingNotificationRequests(withIdentifiers: [r.identifier])
                continue
            }
            let comps = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute, .second], from: later)
            let moved = (r.content.mutableCopy() as? UNMutableNotificationContent) ?? UNMutableNotificationContent()
            moved.userInfo[deferredKey] = "1"   // schedulers that re-plan keep a moved one as it is
            moved.userInfo[origKey] = orig.timeIntervalSince1970
            center.removePendingNotificationRequests(withIdentifiers: [r.identifier])
            try? await center.add(UNNotificationRequest(identifier: r.identifier, content: moved,
                                                        trigger: UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)))
        }
    }
}
