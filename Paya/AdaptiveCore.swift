import Foundation

// Adaptive layer — pure Foundation, no UI. Everything here runs on the phone.
// Profile (what the person told us) + BehaviourLog (what they do) -> LearnedRules
// -> AdaptiveComposer (one pure function that orders "Bu gün").

// MARK: - Profile

enum AdaptiveGoal: String, Codable, CaseIterable { case strength, muscle, cut, healthy }
enum AdaptiveLevel: String, Codable, CaseIterable { case beginner, intermediate, advanced }
enum FoodLogging: String, Codable, CaseIterable { case daily, sometimes, never }
enum TrainLocation: String, Codable, CaseIterable { case gym, dumbbells, bodyweight }

struct AdaptiveProfile: Codable, Equatable {
    var goal: AdaptiveGoal = .healthy
    var level: AdaptiveLevel = .beginner
    var days: [Int] = [2, 4, 6]            // Calendar weekday numbers, 1 = Sunday
    var minutes: Int = 45
    var location: TrainLocation = .gym
    var trackFlare: Bool = false
    // Jan 2 2027 (Emin: a Fitbit tester gave every Health consent, Paya read nothing): both were OFF by
    // default in setup, so anyone who tapped Next switched Apple Health (or Fitbit) off inside Paya.
    // Data sources are now ON unless the person turns one off.
    var appleHealth: Bool = true
    var fitbit: Bool = true
    var food: FoodLogging = .sometimes
    var setupDone: Bool = false
    var createdAt: Date = Date()

    var hasWearable: Bool { appleHealth || fitbit }
    /// First 7 days: badge "Paya öyrənir", no patterns.
    func isLearning(now: Date) -> Bool { now.timeIntervalSince(createdAt) < 7 * 86_400 }
    /// First 8 weeks of a beginner get one short lesson a day.
    func inLessonWindow(now: Date) -> Bool { level == .beginner && now.timeIntervalSince(createdAt) < 56 * 86_400 }
    var weeklyPlanned: Int { days.count }
}

/// Where the profile lives. `personaOverride` lets Settings > Developer swap in a fixture
/// without touching the real profile or any stored data.
enum AdaptiveStore {
    static let profileKey = "adaptive_profile_v1"
    static let personaKey = "adaptive_persona_v1"       // "", "emin", "nigar", "murad"
    static var defaults: UserDefaults = .standard

    static var personaName: String {
        // QA Dec 31 (App Review 2.1): the test personas (Emin / Nigar / Murad) are a developer tool. In Release
        // the switch is hidden (SettingsPages) and a persona left over from an older test build never applies.
        get {
            #if DEBUG
            return defaults.string(forKey: personaKey) ?? ""
            #else
            return ""
            #endif
        }
        set {
            #if DEBUG
            defaults.set(newValue, forKey: personaKey)
            #else
            defaults.set("", forKey: personaKey)
            #endif
        }
    }

    // Dec 26 (Emin: "donur, smooth deyil"): Home reads the profile ~14 times per redraw; decode once per change.
    nonisolated(unsafe) private static var cachedData: Data? = nil
    nonisolated(unsafe) private static var cachedProfile: AdaptiveProfile? = nil

    static func loadReal() -> AdaptiveProfile? {
        guard let d = defaults.data(forKey: profileKey) else { return nil }
        if d == cachedData { return cachedProfile }
        let p = try? JSONDecoder().decode(AdaptiveProfile.self, from: d)
        cachedData = d; cachedProfile = p
        if let p, ConditionGate.defaults.object(forKey: ConditionGate.trackKey) == nil { ConditionGate.rememberTracking(p.trackFlare) }
        return p
    }
    static func saveReal(_ p: AdaptiveProfile) {
        if let d = try? JSONEncoder().encode(p) { defaults.set(d, forKey: profileKey) }
        ConditionGate.rememberTracking(p.trackFlare)   // Jan 2 2027: "Track pain or a condition" opens the condition features
    }
    /// Profile the app should use right now.
    static func current(now: Date = Date()) -> AdaptiveProfile? {
        if let persona = Persona(rawValue: personaName) { return persona.profile(now: now) }
        return loadReal()
    }
    static var needsSetup: Bool { personaName.isEmpty && (loadReal()?.setupDone != true) }
}

// MARK: - Behaviour log (90 days, on device)

struct BehaviourEvent: Codable, Equatable {
    var kind: String       // shown, opened, dismissed, quickLog, workoutStart, workoutFinish, foodLogged
    var id: String         // card or tile id
    var at: Date
}

enum BehaviourLog {
    static let key = "adaptive_behaviour_v1"
    static let windowDays = 90
    static var defaults: UserDefaults = .standard

    nonisolated(unsafe) private static var cachedData: Data? = nil
    nonisolated(unsafe) private static var cachedAll: [BehaviourEvent] = []

    static func all() -> [BehaviourEvent] {
        guard let d = defaults.data(forKey: key) else { return [] }
        if d == cachedData { return cachedAll }   // Dec 26: 90 days of events were decoded on every read
        let list = (try? JSONDecoder().decode([BehaviourEvent].self, from: d)) ?? []
        cachedData = d; cachedAll = list
        return list
    }
    static func record(_ kind: String, _ id: String, at: Date = Date()) {
        var list = all()
        list.append(BehaviourEvent(kind: kind, id: id, at: at))
        let cutoff = at.addingTimeInterval(-Double(windowDays) * 86_400)
        list.removeAll { $0.at < cutoff }
        if let d = try? JSONEncoder().encode(list) { defaults.set(d, forKey: key) }
    }
    static func clear() { defaults.removeObject(forKey: key) }

    static func count(_ events: [BehaviourEvent], kind: String, id: String? = nil, lastDays: Int, now: Date) -> Int {
        let cutoff = now.addingTimeInterval(-Double(lastDays) * 86_400)
        return events.filter { $0.kind == kind && $0.at >= cutoff && (id == nil || $0.id == id) }.count
    }
}

// MARK: - Learned rules

struct LearnedRule: Codable, Identifiable, Equatable {
    var id = UUID()
    var key: String             // quickLogOrder, lateWorkouts
    var observation: String     // "You log Feeling most"
    var evidence: String        // "6 of your last 8 workouts after 19:00"
    var change: String          // "Feeling is now first"
    var created: Date
    var undone: Bool = false
    var evidenceN: Int? = nil   // number for the evidence sentence (formatted by the view)
}

enum LearnedRules {
    static let key = "adaptive_rules_v1"
    static var defaults: UserDefaults = .standard

    static func all() -> [LearnedRule] {
        guard let d = defaults.data(forKey: key) else { return [] }
        return (try? JSONDecoder().decode([LearnedRule].self, from: d)) ?? []
    }
    static func save(_ r: [LearnedRule]) {
        if let d = try? JSONEncoder().encode(r) { defaults.set(d, forKey: key) }
    }
    static func isActive(_ key: String) -> Bool { all().contains { $0.key == key && !$0.undone } }
    /// A rule the person undid is never re-created by the learner.
    static func wasUndone(_ key: String) -> Bool { all().contains { $0.key == key && $0.undone } }
    static func undo(_ id: UUID) {
        var r = all(); if let i = r.firstIndex(where: { $0.id == id }) { r[i].undone = true; save(r) }
    }
    static func resetAll() { defaults.removeObject(forKey: key) }
    /// Rule 2: at most one new visible change a week.
    static func canAddVisible(now: Date) -> Bool {
        !all().contains { now.timeIntervalSince($0.created) < 7 * 86_400 }
    }
    /// The one-line "what changed" for Bu gün, shown for 3 days after a rule appears.
    static func freshChange(now: Date) -> LearnedRule? {
        all().last { !$0.undone && now.timeIntervalSince($0.created) < 3 * 86_400 }
    }
}

enum AdaptiveLearner {
    static let defaultQuick = ["food", "water", "weight", "feel"]

    /// Look at the log, add at most one rule. Rule 1: only after the habit repeats.
    @discardableResult
    static func learn(now: Date, profile: AdaptiveProfile, events: [BehaviourEvent], lateMin: Int = 6) -> LearnedRule? {
        guard !profile.isLearning(now: now), LearnedRules.canAddVisible(now: now) else { return nil }
        var rules = LearnedRules.all()

        // Late workouts: 6 of the last 8 starts after 19:00.
        if !LearnedRules.wasUndone("lateWorkouts"), !LearnedRules.isActive("lateWorkouts") {
            let starts = events.filter { $0.kind == "workoutStart" }.sorted { $0.at > $1.at }.prefix(8)
            if starts.count >= 8 {
                let late = starts.filter { Calendar.current.component(.hour, from: $0.at) >= 19 }.count
                if late >= lateMin {
                    let r = LearnedRule(key: "lateWorkouts",
                                        observation: "You train in the evening",
                                        evidence: "%lld of your last 8 workouts started after 19:00",
                                        change: "Workout reminder moved to 19:00", created: now, evidenceN: late)
                    rules.append(r); LearnedRules.save(rules); return r
                }
            }
        }
        // Quick-log order: the tile used most in 14 days is not first by default.
        if !LearnedRules.wasUndone("quickLogOrder"), !LearnedRules.isActive("quickLogOrder") {
            let order = quickOrderByUse(events: events, now: now)
            let uses = defaultQuick.map { BehaviourLog.count(events, kind: "quickLog", id: $0, lastDays: 14, now: now) }
            if uses.reduce(0, +) >= 8, let top = order.first, top != defaultQuick[0] {
                let n = BehaviourLog.count(events, kind: "quickLog", id: top, lastDays: 14, now: now)
                let label = ["food": "meals", "water": "water", "weight": "your weight", "feel": "how you feel"][top] ?? top
                let first = ["food": "Meals", "water": "Water", "weight": "Weight", "feel": "Feeling"][top] ?? top
                let r = LearnedRule(key: "quickLogOrder",
                                    observation: "You log \(label) most",
                                    evidence: "%lld taps in the last 14 days",
                                    change: "\(first) is now first in Log", created: now, evidenceN: n)
                rules.append(r); LearnedRules.save(rules); return r
            }
        }
        return nil
    }

    /// Most-used first (last 14 days); ties keep the default order.
    static func quickOrderByUse(events: [BehaviourEvent], now: Date) -> [String] {
        defaultQuick.enumerated().sorted { a, b in
            let ca = BehaviourLog.count(events, kind: "quickLog", id: a.element, lastDays: 14, now: now)
            let cb = BehaviourLog.count(events, kind: "quickLog", id: b.element, lastDays: 14, now: now)
            return ca != cb ? ca > cb : a.offset < b.offset
        }.map(\.element)
    }
}

// MARK: - Composer

enum AdaptiveCall: String { case push, asPlanned, easy, rest }

enum StatusKind: String { case sleep, protein, steps, calories, weight, firstWeeks }
enum QuickKind: String { case food, water, weight, feel }
enum InviteKind: String { case watch, appleHealth }

enum Slot: Equatable {
    case checkInPrompt
    case call
    case workoutButton
    case remainingToday            // protein / steps left
    case statusRows([StatusKind])
    case teaching
    case quickLog(shown: [QuickKind], more: [QuickKind])
    case weeklyCheckIn
    case dataInvite(InviteKind)
    case weekStrip
    case windDown
    case weekFirst                 // Sunday evening: Həftən first
    case tip(RemoteTip)            // targeted tip from the remote config

    var id: String {
        switch self {
        case .checkInPrompt: return "checkInPrompt"
        case .call: return "call"
        case .workoutButton: return "workoutButton"
        case .remainingToday: return "remainingToday"
        case .statusRows: return "statusRows"
        case .teaching: return "teaching"
        case .quickLog: return "quickLog"
        case .weeklyCheckIn: return "weeklyCheckIn"
        case .dataInvite: return "dataInvite"
        case .weekStrip: return "weekStrip"
        case .windDown: return "windDown"
        case .weekFirst: return "weekFirst"
        case .tip: return "tip"
        }
    }
}

// MARK: - Remote config (public file, no health data ever sent)

struct RemoteTip: Codable, Equatable {
    var id: String
    var text: [String: String]       // language code -> sentence
    var goals: [String]? = nil       // AdaptiveGoal raw values; nil = everyone
    var levels: [String]? = nil
    var from: Date? = nil
    var to: Date? = nil
}

struct RemoteLesson: Codable, Equatable { var title: [String: String]; var text: [String: String] }

struct RemoteConfigData: Codable, Equatable {
    var version: Int = 0
    var disabledSlots: [String]? = nil          // switch a card off for everyone (never "call")
    var copy: [String: [String: String]]? = nil // English source string -> {lang: text}
    var lessons: [RemoteLesson]? = nil
    var tips: [RemoteTip]? = nil
    var lateWorkoutMin: Int? = nil              // learner threshold, default 6 of 8
}

enum RemoteTips {
    /// First tip that fits this person today and was not dismissed.
    static func pick(_ tips: [RemoteTip], profile: AdaptiveProfile, now: Date, dismissed: Set<String>) -> RemoteTip? {
        tips.first { t in
            guard !dismissed.contains(t.id) else { return false }
            if let f = t.from, now < f { return false }
            if let to = t.to, now > to { return false }
            if let g = t.goals, !g.contains(profile.goal.rawValue) { return false }
            if let l = t.levels, !l.contains(profile.level.rawValue) { return false }
            return true
        }
    }
}

struct SlotItem: Equatable { var slot: Slot; var why: String }

struct AdaptiveInputs {
    var now: Date
    var profile: AdaptiveProfile
    var call: AdaptiveCall
    var hasWatchData: Bool
    var foodDaysLast7: Int
    var checkedInToday: Bool
    var trainedToday: Bool
    var daysSinceWorkout: Int?
    var weeklyCheckInWeekday: Int = 1        // Sunday
    var inviteDismissals: Int = 0
    var inviteShownLast7Days: Bool = false
    var lessonShownToday: Bool = false
    var quickOrder: [String]? = nil          // only when the "quickLogOrder" rule is active
    var quickUnused14: Set<String> = []      // tiles unused for 14 days
    var disabledSlots: Set<String> = []      // remote kill switch (cannot hide the call or the wind-down)
    var tip: RemoteTip? = nil                // already picked by RemoteTips.pick
}

enum AdaptiveComposer {
    static func compose(_ i: AdaptiveInputs) -> [SlotItem] {
        compose0(i).filter { $0.slot.id == "call" || $0.slot.id == "windDown" || !i.disabledSlots.contains($0.slot.id) }
    }

    private static func compose0(_ i: AdaptiveInputs) -> [SlotItem] {
        let cal = Calendar.current
        let hour = cal.component(.hour, from: i.now)
        let weekday = cal.component(.weekday, from: i.now)
        let p = i.profile
        var out: [SlotItem] = []

        // 22:00–05:00 — one line, tomorrow, nothing to act on.
        if hour >= 22 || hour < 5 {
            out.append(SlotItem(slot: .windDown, why: "It is late: one line and tomorrow's plan."))
            out.append(SlotItem(slot: .weekStrip, why: "Counts your own plan."))
            return out
        }

        // Sunday evening: Həftən first.
        if hour >= 17 && weekday == 1 {
            out.append(SlotItem(slot: .weekFirst, why: "Sunday evening: your week comes first."))
        }
        // Morning check-in prompt.
        if hour >= 5 && hour < 11 && !i.checkedInToday {
            out.append(SlotItem(slot: .checkInPrompt, why: "Morning: a 10-second check-in sharpens today's call."))
        }

        // 1. Today's call — always.
        out.append(SlotItem(slot: .call, why: callWhy(i)))

        // Workout button: before 17:00 if not trained; evening: short option if not trained.
        // The button stays (it also holds Resume and "Train anyway"); only its reason changes.
        out.append(SlotItem(slot: .workoutButton,
                            why: i.trainedToday ? "Another session is optional."
                                : (i.call == .rest ? "Rest is the call today; training stays your choice."
                                   : (hour >= 17 ? "Not trained yet: a short or light option is still open." : "A session is planned today."))))
        // 11–17 and after: what is left today.
        if hour >= 11 && p.food != .never {
            out.append(SlotItem(slot: .remainingToday,
                                why: hour >= 17 && i.trainedToday ? "You trained: what is left to eat." : "What is left today."))
        }

        // 2. Three status rows by goal, from data the person has.
        let rows = statusRows(i)
        out.append(SlotItem(slot: .statusRows(rows), why: statusWhy(i, rows)))

        // 2b. A targeted tip from the remote config (one at a time).
        if let t = i.tip {
            out.append(SlotItem(slot: .tip(t), why: "A short tip chosen for your goal and level."))
        }

        // 3. Teaching card.
        if p.inLessonWindow(now: i.now) && !i.lessonShownToday {
            out.append(SlotItem(slot: .teaching, why: "You are new: one short lesson a day for the first 8 weeks."))
        }

        // 4. Quick log.
        let (shown, more) = quickLog(i)
        out.append(SlotItem(slot: .quickLog(shown: shown, more: more),
                            why: i.quickOrder != nil ? "Ordered by what you log most." : "Default order for your goal."))

        // 5. Weekly check-in.
        if (p.goal == .cut || p.goal == .muscle) && i.foodDaysLast7 >= 4 && weekday == i.weeklyCheckInWeekday {
            out.append(SlotItem(slot: .weeklyCheckIn, why: "You log food most days: a weekly target check-in."))
        }

        // 6. Data invite.
        if let inv = invite(i) {
            out.append(SlotItem(slot: .dataInvite(inv), why: "A connected source would sharpen your call."))
        }

        // 7. Week strip — always last.
        out.append(SlotItem(slot: .weekStrip, why: "Counts your own plan."))
        return out
    }

    // Slot 1 why: only uses what is connected.
    static func callWhy(_ i: AdaptiveInputs) -> String {
        if i.hasWatchData { return "Based on your sleep, recovery and training load." }
        if i.daysSinceWorkout != nil { return "Based on days since your last workout and your check-in." }
        return "Based on your check-in and plan."
    }

    static func statusRows(_ i: AdaptiveInputs) -> [StatusKind] {
        let p = i.profile
        let food = p.food != .never
        switch p.goal {
        case .cut:
            return food ? [.calories, .protein, .weight] : [.weight, .steps]
        case .muscle:
            return food ? [.protein, .weight, .sleep] : [.sleep, .weight]
        case .strength, .healthy:
            var r: [StatusKind] = []
            if i.hasWatchData { r.append(.sleep) }
            if p.food == .daily { r.append(.protein) } else if p.food == .sometimes && i.hasWatchData { r.append(.protein) }
            if i.hasWatchData { r.append(.steps) }
            if r.isEmpty { return [.firstWeeks] }     // rule 8: show less, not empty cards
            return r
        }
    }
    static func statusWhy(_ i: AdaptiveInputs, _ rows: [StatusKind]) -> String {
        if rows == [.firstWeeks] { return "No watch yet: your first 4 weeks instead." }
        switch i.profile.goal {
        case .cut: return "Your goal is to lose weight: calories, protein and weight."
        case .muscle: return "Your goal is muscle: protein, weight and sleep."
        case .strength: return "Your goal is strength: recovery and food."
        case .healthy: return "Your goal is staying healthy: sleep, food and movement."
        }
    }

    static func quickLog(_ i: AdaptiveInputs) -> ([QuickKind], [QuickKind]) {
        let p = i.profile
        var order = (i.quickOrder ?? AdaptiveLearner.defaultQuick)
        if i.quickOrder == nil {
            // Defaults by goal: cutters and muscle-builders start with food.
            switch p.goal {
            case .cut, .muscle: order = ["food", "weight", "water", "feel"]
            case .healthy, .strength: order = i.profile.level == .beginner ? ["feel", "weight", "food", "water"] : ["food", "water", "weight", "feel"]
            }
        }
        if p.food == .never { order.removeAll { $0 == "food" } }
        let kinds = order.compactMap(QuickKind.init(rawValue:))
        let moved = kinds.filter { i.quickUnused14.contains($0.rawValue) }
        var shown = kinds.filter { !i.quickUnused14.contains($0.rawValue) }
        // Beginners see three tiles and "Daha çox".
        var more = moved
        if p.level == .beginner && shown.count > 3 {
            more.insert(contentsOf: shown.suffix(from: 3), at: 0); shown = Array(shown.prefix(3))
        }
        if shown.isEmpty { shown = Array(kinds.prefix(1)); more.removeAll { $0 == shown[0] } }
        return (shown, more)
    }

    static func invite(_ i: AdaptiveInputs) -> InviteKind? {
        guard !i.profile.hasWearable || !i.hasWatchData else { return nil }
        guard i.inviteDismissals < 2, !i.inviteShownLast7Days else { return nil }
        return i.profile.appleHealth ? .watch : .appleHealth
    }
}

// MARK: - Personas (Settings > Developer)
// QA Dec 31: debug builds only in practice. The type stays in Release so the files that name it still build,
// but AdaptiveStore.personaName is always "" there, so no persona is ever applied.

enum Persona: String, CaseIterable {
    case emin, nigar, murad
    var title: String { rawValue.capitalized }

    func profile(now: Date) -> AdaptiveProfile {
        switch self {
        case .emin:
            return AdaptiveProfile(goal: .strength, level: .advanced, days: [2, 3, 5, 6], minutes: 75, location: .gym,
                                   trackFlare: true, appleHealth: true, fitbit: false, food: .daily, setupDone: true,
                                   createdAt: now.addingTimeInterval(-400 * 86_400))
        case .nigar:
            return AdaptiveProfile(goal: .healthy, level: .beginner, days: [2, 4, 6], minutes: 45, location: .gym,
                                   trackFlare: false, appleHealth: true, fitbit: false, food: .never, setupDone: true,
                                   createdAt: now.addingTimeInterval(-10 * 86_400))
        case .murad:
            return AdaptiveProfile(goal: .cut, level: .intermediate, days: [2, 4, 6], minutes: 60, location: .gym,
                                   trackFlare: false, appleHealth: true, fitbit: false, food: .daily, setupDone: true,
                                   createdAt: now.addingTimeInterval(-120 * 86_400))
        }
    }
    /// Fixture inputs so each layout can be seen on one phone, whatever the real data is.
    func inputs(now: Date, real: AdaptiveInputs) -> AdaptiveInputs {
        var i = real; i.profile = profile(now: now)
        switch self {
        case .emin:  i.hasWatchData = true;  i.foodDaysLast7 = 6; i.call = .easy;      i.trainedToday = false; i.daysSinceWorkout = 1
        case .nigar: i.hasWatchData = false; i.foodDaysLast7 = 0; i.call = .asPlanned; i.trainedToday = false; i.daysSinceWorkout = 3
        case .murad: i.hasWatchData = true;  i.foodDaysLast7 = 5; i.call = .asPlanned; i.trainedToday = false; i.daysSinceWorkout = 2
        }
        i.quickOrder = nil; i.quickUnused14 = (self == .nigar) ? ["water"] : []
        return i
    }
}

// MARK: - Copy by experience (keys are English, translated through the String Catalog)

enum AdaptiveCopy {
    static func call(_ call: AdaptiveCall, level: AdaptiveLevel) -> String {
        switch (call, level) {
        case (.easy, .beginner), (.rest, .beginner): return "Take it easy today. Your body is tired from yesterday."
        case (.easy, .intermediate), (.rest, .intermediate): return "Easy day: weights 20% lighter."
        case (.easy, .advanced), (.rest, .advanced): return "Easy day: load is 2× your usual week, flare risk is up."
        case (_, .beginner): return "Good day to train. Start slowly."
        case (_, .intermediate): return "Train as planned."
        case (_, .advanced): return "Train as planned: keep the top sets."
        }
    }
    static func setTarget(level: AdaptiveLevel) -> String {
        switch level {
        case .beginner: return "2 × 10 · last 2 reps should feel hard"
        case .intermediate: return "3 × 8"
        case .advanced: return "3 × 6 · 2 reps in reserve"
        }
    }
    static func missedDay(level: AdaptiveLevel) -> String {
        switch level {
        case .beginner: return "Your next workout is tomorrow."
        case .intermediate: return "The plan slid by one day."
        case .advanced: return "Week: behind plan. Add a session on Sunday?"
        }
    }
    static func progress(level: AdaptiveLevel) -> String {
        switch level {
        case .beginner: return "workouts this month"
        case .intermediate: return "best lift this month"
        case .advanced: return "estimated max"
        }
    }
}

