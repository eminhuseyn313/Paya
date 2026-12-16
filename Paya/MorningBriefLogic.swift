import Foundation

// MARK: - Morning Brief: the rules (pure Foundation, tested on Linux)
//
// 1. BriefNotifier.decide    : should ONE quiet notification be sent, and when? (frequency rules)
// 2. BriefStatus.resolve     : what does Home show (nothing / hero / normal card)?
// 3. FeelBand                : "how today is likely to feel", in words (never a 0-100 number)
// 4. BriefCopy               : the sentences, with a translate closure so tests run without the app
//
// Spec: docs/design/22_morning_brief_spec.md (section 6 has the frequency rules).
// "Seen" and "notified" are remembered by the WAKE MOMENT, not by a date name, so a time zone
// change cannot cause a repeat.

// MARK: Settings and memory

struct BriefPrefs: Equatable {
    var enabled = false
    /// Minutes after midnight. Default 06:30.
    var earliestMinutes = 6 * 60 + 30
    /// Shift workers: ignore the earliest time.
    var anyTime = false
    var quietOn = false
    var quietStartMinutes = 22 * 60
    var quietEndMinutes = 6 * 60 + 30
}

struct BriefMemory: Equatable {
    /// Wake moment of the brief the person already opened.
    var seenWake: Date? = nil
    /// Wake moment a notification was already planned for, and when it was planned.
    var notifiedWake: Date? = nil
    var notifiedAt: Date? = nil
    /// Wake moment the person was already looking at Paya with the brief ready.
    var activeWake: Date? = nil
}

enum NotifySkip: String, Equatable {
    case off, notReady, nap, alreadySeen, appWasOpen, alreadyNotified, tooSoonAfterLast, tooLate
}

enum NotifyDecision: Equatable {
    case send(at: Date)
    case skip(NotifySkip)
}

enum BriefNotifier {

    /// Two wake moments within this distance are the same wake.
    static let sameWake: TimeInterval = 6 * 3600
    static let minGap: TimeInterval = 18 * 3600
    static let maxDelay: TimeInterval = 8 * 3600

    static func same(_ a: Date?, _ b: Date) -> Bool {
        guard let a else { return false }
        return abs(a.timeIntervalSince(b)) < sameWake
    }

    static func decide(prefs: BriefPrefs, memory: BriefMemory, wake: WakeResult,
                       now: Date, calendar: Calendar = .current) -> NotifyDecision {
        guard prefs.enabled else { return .skip(.off) }
        if wake.state == .napOnly { return .skip(.nap) }
        guard wake.state == .ready, let w = wake.wake else { return .skip(.notReady) }
        if same(memory.seenWake, w) { return .skip(.alreadySeen) }
        if same(memory.activeWake, w) { return .skip(.appWasOpen) }
        if same(memory.notifiedWake, w) { return .skip(.alreadyNotified) }
        if let at = memory.notifiedAt, now.timeIntervalSince(at) < minGap, at <= now { return .skip(.tooSoonAfterLast) }

        var t = now
        // Earliest time and quiet hours can push each other; two rounds settle it.
        for _ in 0..<3 {
            if !prefs.anyTime { t = applyEarliest(t, minutes: prefs.earliestMinutes, calendar: calendar) }
            if prefs.quietOn { t = applyQuiet(t, start: prefs.quietStartMinutes, end: prefs.quietEndMinutes, calendar: calendar) }
        }
        if t.timeIntervalSince(w) > maxDelay { return .skip(.tooLate) }
        return .send(at: t)
    }

    static func minuteOfDay(_ d: Date, calendar: Calendar) -> Int {
        let c = calendar.dateComponents([.hour, .minute], from: d)
        return (c.hour ?? 0) * 60 + (c.minute ?? 0)
    }

    private static func at(_ minutes: Int, on d: Date, calendar: Calendar) -> Date {
        calendar.date(bySettingHour: minutes / 60, minute: minutes % 60, second: 0, of: d) ?? d
    }

    static func applyEarliest(_ t: Date, minutes: Int, calendar: Calendar) -> Date {
        minuteOfDay(t, calendar: calendar) < minutes ? at(minutes, on: t, calendar: calendar) : t
    }

    static func inQuiet(minute m: Int, start: Int, end: Int) -> Bool {
        if start == end { return false }
        return start < end ? (m >= start && m < end) : (m >= start || m < end)
    }

    static func applyQuiet(_ t: Date, start: Int, end: Int, calendar: Calendar) -> Date {
        guard inQuiet(minute: minuteOfDay(t, calendar: calendar), start: start, end: end) else { return t }
        var candidate = at(end, on: t, calendar: calendar)
        if candidate <= t { candidate = calendar.date(byAdding: .day, value: 1, to: candidate) ?? candidate }
        return candidate
    }
}

// MARK: What Home shows

enum BriefStatus: Equatable {
    case off
    case waiting(WakeState)
    case ready(wake: Date)
    case seen(wake: Date)

    static func resolve(prefs: BriefPrefs, memory: BriefMemory, wake: WakeResult) -> BriefStatus {
        guard prefs.enabled else { return .off }
        guard wake.state == .ready, let w = wake.wake else { return .waiting(wake.state) }
        return BriefNotifier.same(memory.seenWake, w) ? .seen(wake: w) : .ready(wake: w)
    }

    /// The Home hero shows only for a fresh brief that was not opened yet.
    var showsHero: Bool { if case .ready = self { return true }; return false }
    /// The brief can be opened (new or already seen).
    var canOpen: Bool {
        switch self {
        case .ready, .seen: return true
        default: return false
        }
    }
}

// MARK: How today is likely to feel

enum FeelBand: String, Equatable {
    case push, steady, easy, unknown
}

struct FeelInput: Equatable {
    var sleepHours: Double? = nil
    /// The person's own usual sleep (average of days 8 to 30). Nil until there are enough nights.
    var usualSleepHours: Double? = nil
    /// "above" / "near" / "below" the own normal.
    var restingHRState: String? = nil
    var hrvState: String? = nil
    /// "high" / "moderate" / "low"
    var recoveryBand: String? = nil
    /// Today's check-in energy 1...3.
    var checkInEnergy: Int? = nil
    var flareDay = false
}

enum FeelEngine {
    static func band(_ i: FeelInput) -> FeelBand {
        var points = 0
        var signals = 0

        if let s = i.sleepHours {
            signals += 1
            if let u = i.usualSleepHours {
                let d = s - u
                if d >= 0.5 { points += 1 }
                else if d <= -2 { points -= 2 }
                else if d <= -1 { points -= 1 }
            } else {
                if s < 4.5 { points -= 2 } else if s < 5.5 { points -= 1 }
            }
        }
        switch i.restingHRState { case "above"?: points -= 1; signals += 1; case "below"?, "near"?: signals += 1; default: break }
        switch i.hrvState { case "below"?: points -= 1; signals += 1; case "above"?: points += 1; signals += 1; case "near"?: signals += 1; default: break }
        switch i.recoveryBand { case "low"?: points -= 1; signals += 1; case "high"?: points += 1; signals += 1; case "moderate"?: signals += 1; default: break }
        if let e = i.checkInEnergy {
            signals += 1
            if e <= 1 { points -= 1 } else if e >= 3 { points += 1 }
        }
        if i.flareDay { points -= 2; signals += 1 }

        if signals == 0 { return .unknown }
        if points >= 2 { return .push }
        if points <= -1 { return .easy }
        return .steady
    }
}

// MARK: Sleep compared with the person's own usual

enum SleepCompare: Equatable {
    case more(minutes: Int)
    case same
    case less(minutes: Int)
    case learning

    static func make(sleepHours: Double, usualHours: Double?) -> SleepCompare {
        guard let u = usualHours, u > 0 else { return .learning }
        let diffMin = (sleepHours - u) * 60
        if abs(diffMin) < 15 { return .same }
        let rounded = Int((abs(diffMin) / 5).rounded()) * 5
        return diffMin > 0 ? .more(minutes: rounded) : .less(minutes: rounded)
    }
}

// MARK: Words

enum BriefCopy {
    typealias Translate = (String) -> String

    private static func fmt(_ format: String, _ args: CVarArg...) -> String {
        String(format: format, arguments: args)
    }

    static let notificationBody = "Your morning brief is ready."

    /// "7 h 20 min", "45 min", "8 h".
    static func duration(_ seconds: TimeInterval, _ tr: Translate) -> String {
        let total = max(0, Int((seconds / 60).rounded()))
        let h = total / 60, m = total % 60
        if h == 0 { return fmt(tr("%lld min"), m) }
        if m == 0 { return fmt(tr("%lld h"), h) }
        return fmt(tr("%lld h %lld min"), h, m)
    }

    static func greeting(hour: Int, _ tr: Translate) -> String {
        hour < 12 ? tr("Good morning") : tr("Welcome back")
    }

    static func compareLine(_ c: SleepCompare, _ tr: Translate) -> String {
        switch c {
        case .more(let m): return fmt(tr("About %@ more than your usual"), duration(Double(m) * 60, tr))
        case .same: return tr("About the same as your usual")
        case .less(let m): return fmt(tr("A little shorter than your usual, about %@"), duration(Double(m) * 60, tr))
        case .learning: return tr("Paya is learning your usual sleep. A few more nights and it can compare.")
        }
    }

    static func feelTitle(_ b: FeelBand, _ tr: Translate) -> String {
        switch b {
        case .push: return tr("Good to push")
        case .steady: return tr("A steady day")
        case .easy: return tr("Take it a bit easier")
        case .unknown: return tr("Getting to know you")
        }
    }

    static func feelSentence(_ b: FeelBand, _ tr: Translate) -> String {
        switch b {
        case .push: return tr("Your sleep and body signals look good against your own normal. A strong day for a harder session.")
        case .steady: return tr("Nothing stands out. Train and eat as planned.")
        case .easy: return tr("Your body may want a gentler day. A lighter session or a walk is a good win.")
        case .unknown: return tr("A few more nights of sleep data and Paya can say how today may feel.")
        }
    }

    static func feelIcon(_ b: FeelBand) -> String {
        switch b {
        case .push: return "bolt.heart"
        case .steady: return "sun.max"
        case .easy: return "leaf"
        case .unknown: return "questionmark.circle"
        }
    }

    /// One sentence for "Coming up today". `hasSession` false = rest day.
    static func planLine(hasSession: Bool, deloadActive: Bool, band: FeelBand, _ tr: Translate) -> String {
        if !hasSession { return tr("No session planned today. A walk or some mobility is a great use of the day.") }
        if deloadActive { return tr("Lighter week: stay a few reps from failure today.") }
        switch band {
        case .push: return tr("You look ready. Try to beat last time by one rep on your first main lift.")
        case .easy: return tr("Train light today: lighter weights, skip the hardest sets. Paya may lower your suggested weights a little.")
        case .steady, .unknown: return tr("Train as planned. Warm up well and stop each set one rep before failure.")
        }
    }

    /// A session name like "Session A" is jargon. Show the focus instead.
    static func sessionLabel(name: String, focus: String) -> String {
        let n = name.trimmingCharacters(in: .whitespaces)
        let lower = n.lowercased()
        let looksGeneric = lower.hasPrefix("session ") && lower.count <= 10
        if looksGeneric, !focus.trimmingCharacters(in: .whitespaces).isEmpty { return focus }
        return n.isEmpty ? focus : n
    }

    /// Every sentence above, for the banned-word test.
    static func allSentences(_ tr: Translate) -> [String] {
        var out: [String] = [notificationBody, tr("Good morning"), tr("Welcome back"),
                             compareLine(.same, tr), compareLine(.more(minutes: 25), tr),
                             compareLine(.less(minutes: 35), tr), compareLine(.learning, tr)]
        for b in [FeelBand.push, .steady, .easy, .unknown] {
            out.append(feelTitle(b, tr)); out.append(feelSentence(b, tr))
            out.append(planLine(hasSession: true, deloadActive: false, band: b, tr))
        }
        out.append(planLine(hasSession: false, deloadActive: false, band: .steady, tr))
        out.append(planLine(hasSession: true, deloadActive: true, band: .steady, tr))
        return out
    }
}
