import Foundation
import SwiftData

// Pure logic for Emin's round 2 picks (Dec 23): D1 B, D2 B, D8 A, D14 B, D16 B,
// D17 A, D18 A. Idea source: github.com/ryanbr/noop feature list; no code copied.

// MARK: - D17 Recalibrate my baseline

/// When the user resets their normal (illness, travel, new routine), personal
/// baselines are learned only from days after this date. Data is never deleted.
enum BaselineReset {
    private static let dateKey = "noopBaselineResetDate"
    private static let reasonKey = "noopBaselineResetReason"

    static var date: Date? {
        let t = UserDefaults.standard.double(forKey: dateKey)
        return t > 0 ? Date(timeIntervalSince1970: t) : nil
    }
    static var reason: String? { UserDefaults.standard.string(forKey: reasonKey) }

    static func reset(reason: String, now: Date = Date()) {
        UserDefaults.standard.set(Calendar.current.startOfDay(for: now).timeIntervalSince1970, forKey: dateKey)
        UserDefaults.standard.set(reason, forKey: reasonKey)
    }

    /// History usable for baselines: only days on or after the reset.
    static func filter(_ history: [DailySummary]) -> [DailySummary] {
        guard let d = date else { return history }
        return history.filter { $0.date >= d }
    }
}

// MARK: - D1 Learning ring (how many days of data a number rests on)

enum LearningProgress {
    static let fullDays = 14

    static func value(_ d: DailySummary, _ type: BiometricType) -> Double? {
        switch type {
        case .restingHR: return d.restingHR
        case .hrv: return d.hrv
        case .sleepHours: return d.sleepHours
        case .sleepDeep: return d.sleepDeep
        case .sleepREM: return d.sleepREM
        case .respiratoryRate: return d.respiratoryRate
        case .bloodOxygen: return d.bloodOxygen
        case .steps: return d.steps.map(Double.init)
        case .activeEnergy: return d.activeEnergy
        case .weight: return d.weight
        case .wristTemp: return d.wristTemp
        case .walkingSteadiness: return d.walkingSteadiness
        }
    }

    /// Days with data (after any baseline reset), capped at 14.
    static func days(_ types: [BiometricType], history: [DailySummary]) -> Int {
        let h = BaselineReset.filter(history)
        let n = h.filter { day in types.contains { value(day, $0) != nil } }.count
        return min(fullDays, n)
    }
}

// MARK: - D2 Normal bands for readiness signals

enum ReadinessBands {

    struct Band: Identifiable {
        let id: String
        let label: String
        let today: Double
        let low: Double            // normal range: mean - 1 SD
        let high: Double           // mean + 1 SD
        let unit: String
        let higherIsBetter: Bool
        var inside: Bool { today >= low && today <= high }
        /// Good when inside the band or outside on the good side.
        var good: Bool { inside || (higherIsBetter ? today > high : today < low) }
    }

    static func band(id: String, label: String, today: Double?, past: [Double], unit: String, higherIsBetter: Bool) -> Band? {
        guard let t = today, past.count >= 5 else { return nil }
        let m = past.reduce(0, +) / Double(past.count)
        let sd = sqrt(past.reduce(0) { $0 + pow($1 - m, 2) } / Double(past.count))
        let s = max(sd, abs(m) * 0.03)        // never a zero-width band
        return Band(id: id, label: label, today: t, low: m - s, high: m + s, unit: unit, higherIsBetter: higherIsBetter)
    }

    /// HRV, resting pulse, sleep from Health history; yesterday's load from Paya's logs.
    static func compute(history: [DailySummary], loadByDay: [Date: Double], now: Date = Date(), calendar: Calendar = .current) -> [Band] {
        let today = calendar.startOfDay(for: now)
        let h = BaselineReset.filter(history).filter { calendar.startOfDay(for: $0.date) >= (calendar.date(byAdding: .day, value: -30, to: today) ?? today) }
        let todayRow = h.first { calendar.isDate($0.date, inSameDayAs: today) }
        let past = h.filter { !calendar.isDate($0.date, inSameDayAs: today) }
        var out: [Band] = []
        if let b = band(id: "hrv", label: NoopL10n.t("Heart recovery"), today: todayRow?.hrv, past: past.compactMap(\.hrv), unit: NoopL10n.t("ms"), higherIsBetter: true) { out.append(b) }
        if let b = band(id: "rhr", label: NoopL10n.t("Resting pulse"), today: todayRow?.restingHR, past: past.compactMap(\.restingHR), unit: NoopL10n.t("bpm"), higherIsBetter: false) { out.append(b) }
        if let b = band(id: "sleep", label: NoopL10n.t("Sleep"), today: todayRow?.sleepHours, past: past.compactMap(\.sleepHours), unit: NoopL10n.t("h"), higherIsBetter: true) { out.append(b) }
        if let y = calendar.date(byAdding: .day, value: -1, to: today) {
            let pastLoads = (2...29).compactMap { calendar.date(byAdding: .day, value: -$0, to: today) }.map { loadByDay[$0] ?? 0 }
            if pastLoads.contains(where: { $0 > 0 }),
               let b = band(id: "load", label: NoopL10n.t("Yesterday's load"), today: loadByDay[y] ?? 0, past: pastLoads, unit: "/21", higherIsBetter: false) {
                out.append(b)
            }
        }
        return out
    }
}

// MARK: - D8 Daily load (0-21) with a target band from readiness

enum DailyLoad {
    /// Banister TRIMP per session; sessions with no heart rate get ~1.7 per minute
    /// (a moderate effort). Steps add 3 per 1,000.
    static func trimp(sessions: [TrainingSession], steps: Int) -> Double {
        let s = sessions.reduce(0.0) { acc, x in
            acc + (x.sessionTrimpScore ?? Double(x.durationMinutes) * 1.7)
        }
        return s + Double(max(0, steps)) / 1000 * 3
    }

    /// 0-21 scale that flattens at the top, so the last points are hard to earn.
    static func score(trimp: Double) -> Double { 21 * (1 - exp(-max(0, trimp) / 150)) }

    /// Daily load per day from Paya's logs plus that day's steps from Health history,
    /// so a past day's number matches what the Home ring showed that day.
    static func byDay(sessions: [TrainingSession], history: [DailySummary] = [], calendar: Calendar = .current) -> [Date: Double] {
        var t: [Date: Double] = [:]
        for s in sessions where s.isCompleted {
            t[calendar.startOfDay(for: s.date), default: 0] += s.sessionTrimpScore ?? Double(s.durationMinutes) * 1.7
        }
        for d in history { if let st = d.steps, st > 0 { t[calendar.startOfDay(for: d.date), default: 0] += Double(st) / 1000 * 3 } }
        return t.mapValues { score(trimp: $0) }
    }

    /// How much load fits today, from readiness.
    static func target(readiness: Int?) -> ClosedRange<Double> {
        guard let r = readiness else { return 8...12 }
        return r >= 67 ? 10...14 : r >= 34 ? 7...10 : 3...7
    }
}

// MARK: - D16 Week in review

enum WeekReview {
    struct Week { let sessions: Int; let sleepAvg: Double?; let hrvAvg: Double?; let load: Double }
    struct Result { let this: Week; let last: Week; let start: Date; let end: Date
        /// Heart recovery change in percent, the card's big number.
        var hrvChange: Int? {
            guard let a = this.hrvAvg, let b = last.hrvAvg, b > 0 else { return nil }
            return Int(((a / b - 1) * 100).rounded())
        }
    }

    /// Monday-Sunday weeks; "this week" is the week that ended last Sunday, so both
    /// weeks always have seven days.
    static func compute(history: [DailySummary], sessions: [TrainingSession], now: Date = Date()) -> Result? {
        var cal = Calendar(identifier: .iso8601); cal.timeZone = .current
        guard let thisWeekStart = cal.dateInterval(of: .weekOfYear, for: now)?.start,
              let end = cal.date(byAdding: .day, value: 0, to: thisWeekStart),
              let start = cal.date(byAdding: .day, value: -7, to: end),
              let prevStart = cal.date(byAdding: .day, value: -14, to: end) else { return nil }
        func week(_ a: Date, _ b: Date) -> Week {
            let h = history.filter { $0.date >= a && $0.date < b }
            let s = sessions.filter { $0.isCompleted && $0.date >= a && $0.date < b }
            let sl = h.compactMap(\.sleepHours), hv = h.compactMap(\.hrv)
            // Same load as the Home ring: workouts plus 3 per 1,000 steps.
            let steps = h.compactMap(\.steps).reduce(0, +)
            let load = DailyLoad.trimp(sessions: s, steps: steps)
            // Dec 30 (Home showed "15 məşq · plan 3"): gym days, the number the plan counts (walks still add load).
            let gymDays = Set(s.filter { GymWeek.isGym($0) }.map { cal.startOfDay(for: $0.date) }).count
            return Week(sessions: gymDays,
                        sleepAvg: sl.isEmpty ? nil : sl.reduce(0, +) / Double(sl.count),
                        hrvAvg: hv.count < 3 ? nil : hv.reduce(0, +) / Double(hv.count),
                        load: load)
        }
        let r = Result(this: week(start, end), last: week(prevStart, start), start: start, end: end)
        return (r.this.sessions == 0 && r.this.sleepAvg == nil && r.this.hrvAvg == nil) ? nil : r
    }
}

// MARK: - CSV reading (shared by D14 and D18)

enum NoopCSV {
    /// Rows of fields. Handles quotes, and both "," and ";" separators (Excel in
    /// many locales saves ";").
    static func parse(_ text: String) -> [[String]] {
        let firstLine = text.prefix { $0 != "\n" }
        let sep: Character = firstLine.filter { $0 == ";" }.count > firstLine.filter { $0 == "," }.count ? ";" : ","
        var rows: [[String]] = [], row: [String] = [], field = "", quoted = false
        var it = text.makeIterator()
        while let c = it.next() {
            if quoted {
                if c == "\"" {
                    if let n = it.next() {
                        if n == "\"" { field.append("\"") }
                        else { quoted = false; if n == sep { row.append(field); field = "" } else if n == "\n" { row.append(field); rows.append(row); row = []; field = "" } else if n != "\r" { field.append(n) } }
                    } else { quoted = false }
                } else { field.append(c) }
            } else if c == "\"" { quoted = true }
            else if c == sep { row.append(field); field = "" }
            else if c == "\n" { row.append(field); rows.append(row); row = []; field = "" }
            else if c != "\r" { field.append(c) }
        }
        if !field.isEmpty || !row.isEmpty { row.append(field); rows.append(row) }
        return rows.filter { !$0.allSatisfy { $0.trimmingCharacters(in: .whitespaces).isEmpty } }
    }

    static func number(_ s: String?) -> Double? {
        guard let s else { return nil }
        let t = s.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")
        return Double(t.filter { "0123456789.-".contains($0) })
    }
}

// MARK: - D14 WHOOP CSV import

struct WhoopDay: Codable, Identifiable {
    var id: Date { date }
    let date: Date
    var recovery: Double?
    var restingHR: Double?
    var hrv: Double?
    var respiratoryRate: Double?
    var strain: Double?
    var sleepHours: Double?
}

enum WhoopImport {
    /// Reads WHOOP's physiological_cycles.csv. Columns are found by name, so small
    /// changes between WHOOP export versions still work.
    static func parse(_ text: String) -> [WhoopDay] {
        let rows = NoopCSV.parse(text)
        guard let head = rows.first?.map({ $0.lowercased() }) else { return [] }
        func col(_ keys: [String]) -> Int? { head.firstIndex { h in keys.contains { h.contains($0) } } }
        guard let iDate = col(["cycle start", "wake onset", "date"]) else { return [] }
        let iRec = col(["recovery score"]), iRHR = col(["resting heart rate"]), iHRV = col(["heart rate variability"])
        let iResp = col(["respiratory rate"]), iStrain = col(["day strain", "strain"]), iSleep = col(["asleep duration"])
        let fmts = ["yyyy-MM-dd HH:mm:ss", "yyyy-MM-dd'T'HH:mm:ss", "yyyy-MM-dd HH:mm", "yyyy-MM-dd", "MM/dd/yyyy HH:mm", "MM/dd/yyyy"]
            .map { f -> DateFormatter in let d = DateFormatter(); d.locale = Locale(identifier: "en_US_POSIX"); d.dateFormat = f; return d }
        func date(_ s: String) -> Date? { for f in fmts { if let d = f.date(from: s.trimmingCharacters(in: .whitespaces)) { return d } }; return nil }
        var byDay: [Date: WhoopDay] = [:]
        for r in rows.dropFirst() {
            guard iDate < r.count, let d = date(r[iDate]) else { continue }
            func v(_ i: Int?) -> Double? { guard let i, i < r.count else { return nil }; return NoopCSV.number(r[i]) }
            // A cycle starts in the evening; its sleep and recovery belong to the next morning.
            let start = Calendar.current.startOfDay(for: d.addingTimeInterval(8 * 3600))
            byDay[start] = WhoopDay(date: start, recovery: v(iRec), restingHR: v(iRHR), hrv: v(iHRV),
                                    respiratoryRate: v(iResp), strain: v(iStrain), sleepHours: v(iSleep).map { $0 / 60 })
        }
        return byDay.values.sorted { $0.date < $1.date }
    }
}

/// Imported WHOOP days, kept in a file on this phone only.
enum WhoopHistoryStore {
    private static var url: URL {
        (FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first ?? FileManager.default.temporaryDirectory)
            .appendingPathComponent("whoop-history.json")
    }
    static func load() -> [WhoopDay] {
        guard let d = try? Data(contentsOf: url) else { return [] }
        return (try? JSONDecoder().decode([WhoopDay].self, from: d)) ?? []
    }
    /// Merges with what is already saved; a newer import wins for the same day.
    static func save(_ days: [WhoopDay]) {
        var map = Dictionary(load().map { ($0.date, $0) }, uniquingKeysWith: { _, b in b })
        for d in days { map[d.date] = d }
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        if let data = try? JSONEncoder().encode(map.values.sorted { $0.date < $1.date }) { try? data.write(to: url, options: .atomic) }
    }

    /// Fills days that Apple Health left empty (never overwrites Health data).
    /// Wrist temperature is not filled: WHOOP measures skin temperature another way.
    static func fill(_ history: [DailySummary]) -> [DailySummary] {
        let whoop = load()
        guard !whoop.isEmpty else { return history }
        let cal = Calendar.current
        var map = Dictionary(history.map { (cal.startOfDay(for: $0.date), $0) }, uniquingKeysWith: { a, _ in a })
        for w in whoop {
            var d = map[w.date] ?? DailySummary(date: w.date)
            if d.restingHR == nil { d.restingHR = w.restingHR }
            if d.hrv == nil { d.hrv = w.hrv }
            if d.sleepHours == nil { d.sleepHours = w.sleepHours }
            if d.respiratoryRate == nil { d.respiratoryRate = w.respiratoryRate }
            map[w.date] = d
        }
        return map.values.sorted { $0.date < $1.date }
    }
}

// MARK: - D18 Program import from a spreadsheet

enum ProgramImport {
    struct Item { let name: String; let sets: Int; let reps: Int; let kg: Double; let rest: Int; let note: String }
    struct Day { let name: String; var items: [Item] }

    /// Template columns: Program, Exercise, Sets, Reps, Weight kg, Rest sec, Note.
    static let template = "Program,Exercise,Sets,Reps,Weight kg,Rest sec,Note\nPush,Bench Press,4,8,60,120,\nPush,Overhead Press,3,10,35,90,\nPull,Barbell Row,4,8,50,120,\nLegs,Squat,4,8,80,150,\n"

    static func parse(_ text: String) -> [Day] {
        let rows = NoopCSV.parse(text)
        guard let head = rows.first?.map({ $0.lowercased().trimmingCharacters(in: .whitespaces) }) else { return [] }
        func col(_ k: [String]) -> Int? { head.firstIndex { h in k.contains { h.hasPrefix($0) } } }
        guard let iEx = col(["exercise", "hərəkət"]) else { return [] }
        let iProg = col(["program", "day", "gün"]), iSets = col(["sets", "set"]), iReps = col(["reps", "təkrar"])
        let iKg = col(["weight", "kg", "çəki"]), iRest = col(["rest", "istirahət"]), iNote = col(["note", "qeyd"])
        var order: [String] = [], days: [String: Day] = [:]
        for r in rows.dropFirst() {
            func s(_ i: Int?) -> String { guard let i, i < r.count else { return "" }; return r[i].trimmingCharacters(in: .whitespaces) }
            let ex = s(iEx); guard !ex.isEmpty else { continue }
            let p = s(iProg).isEmpty ? NoopL10n.t("Imported program") : s(iProg)
            let item = Item(name: ex,
                            sets: safeInt(NoopCSV.number(s(iSets)) ?? 3, 1, 10),
                            reps: safeInt(NoopCSV.number(s(iReps)) ?? 10, 1, 50),
                            kg: min(1000, max(0, NoopCSV.number(s(iKg)) ?? 0)),
                            rest: safeInt(NoopCSV.number(s(iRest)) ?? 90, 15, 600),
                            note: s(iNote))
            if days[p] == nil { order.append(p); days[p] = Day(name: p, items: []) }
            days[p]?.items.append(item)
        }
        return order.compactMap { days[$0] }
    }

    /// Adds each program as a NEW training day. Existing days are never changed.
    @MainActor
    static func install(_ days: [Day], context: ModelContext) -> Int {
        let library = ExerciseDatabase.shared.exercises
        for day in days {
            let cfg = TrainingDayStore.addDay(context: context)
            cfg.name = day.name
            cfg.focus = NoopL10n.t("Imported")
            let session = CustomSession(sessionTypeRaw: cfg.code)
            session.profileId = ActiveProfile.id
            context.insert(session)
            for (i, it) in day.items.enumerated() {
                let match = library.first { $0.name.compare(it.name, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame }
                let ex = CustomSessionExercise(
                    exerciseId: match?.id ?? "custom-" + it.name.lowercased().replacingOccurrences(of: " ", with: "-"),
                    exerciseName: match?.name ?? it.name, orderIndex: i, sets: it.sets,
                    repMin: it.reps, repMax: it.reps, startWeightKg: it.kg, restSeconds: it.rest,
                    notes: it.note, muscleGroup: match?.primaryMuscles.first ?? "")
                context.insert(ex)
                session.exercises.append(ex)
            }
        }
        try? context.save()
        return days.count
    }
}

/// Clamps before converting, so a huge number in a spreadsheet cell can't crash Int().
private func safeInt(_ v: Double, _ lo: Int, _ hi: Int) -> Int {
    Int(Swift.min(Double(hi), Swift.max(Double(lo), v.rounded())))
}
