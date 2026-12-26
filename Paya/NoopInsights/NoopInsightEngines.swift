import Foundation

// Pure logic for four Noop-style insights (idea source: github.com/ryanbr/noop
// feature list; no code copied, the methods are published science):
//   D3 IllnessWatchEngine  - early "body looks strained" signal
//   D4 SleepTargetEngine   - tonight's sleep need from a carried-over sleep debt
//   D6 FitnessAgeEngine    - weekly fitness age (Nes et al. 2011 non-exercise VO2max model)
//   D7 StressByHourEngine  - today's tense and calm hours from pulse and steps
// No UI, no HealthKit. Inputs are plain values so the maths can be checked on its own.

// MARK: - D3 Illness early-warning

enum IllnessWatchEngine {

    enum Kind: String, CaseIterable { case restingHR, hrv, wristTemp, breathing }

    struct Signal: Identifiable {
        let kind: Kind
        let recent: Double
        let normal: Double
        let flagged: Bool
        var id: String { kind.rawValue }
        /// Change shown to the user: bpm, %, °C or breaths/min.
        var change: Double {
            kind == .hrv ? (normal > 0 ? (recent / normal - 1) * 100 : 0) : recent - normal
        }
    }

    struct Result {
        let signals: [Signal]          // only signals with enough data
        let enoughData: Bool
        var flaggedCount: Int { signals.filter(\.flagged).count }
        /// Two or more signs moving the wrong way together.
        var isRaised: Bool { enoughData && flaggedCount >= 2 }
    }

    // Thresholds: resting HR +5 bpm, HRV -20 %, wrist temp +0.6 °C, breathing +1 /min.
    static let rhrRise = 5.0, hrvDrop = 0.20, tempRise = 0.6, breathRise = 1.0

    /// Last 2 days against a 28-day normal that ends 3 days ago.
    static func evaluate(history: [DailySummary], now: Date = Date(), calendar: Calendar = .current) -> Result {
        let today = calendar.startOfDay(for: now)
        func daysAgo(_ d: Date) -> Int { calendar.dateComponents([.day], from: calendar.startOfDay(for: d), to: today).day ?? 999 }
        let recent = history.filter { (0...1).contains(daysAgo($0.date)) }
        let base = history.filter { (3...30).contains(daysAgo($0.date)) }

        func mean(_ xs: [Double]) -> Double? { xs.isEmpty ? nil : xs.reduce(0, +) / Double(xs.count) }
        func pair(_ get: (DailySummary) -> Double?, minBase: Int) -> (Double, Double)? {
            let b = base.compactMap(get), r = recent.compactMap(get)
            guard b.count >= minBase, let rm = mean(r), let bm = mean(b) else { return nil }
            return (rm, bm)
        }

        var out: [Signal] = []
        if let p = pair({ $0.restingHR }, minBase: 14) { let r = p.0, b = p.1
            out.append(Signal(kind: .restingHR, recent: r, normal: b, flagged: r - b >= rhrRise))
        }
        if let p = pair({ $0.hrv }, minBase: 14) { let r = p.0, b = p.1
            out.append(Signal(kind: .hrv, recent: r, normal: b, flagged: b > 0 && r <= b * (1 - hrvDrop)))
        }
        if let p = pair({ $0.wristTemp }, minBase: 7) { let r = p.0, b = p.1
            out.append(Signal(kind: .wristTemp, recent: r, normal: b, flagged: r - b >= tempRise))
        }
        if let p = pair({ $0.respiratoryRate }, minBase: 7) { let r = p.0, b = p.1
            out.append(Signal(kind: .breathing, recent: r, normal: b, flagged: r - b >= breathRise))
        }
        // Needs at least resting HR or HRV with a full normal to say anything.
        let enough = out.contains { $0.kind == .restingHR || $0.kind == .hrv }
        return Result(signals: out, enoughData: enough)
    }
}

// MARK: - D4 Tonight's sleep target

enum SleepTargetEngine {

    struct Result {
        let baseNeed: Double      // hours
        let debt: Double          // hours carried into tonight, 0 when balanced
        var target: Double { baseNeed + debt }
        let lastNights: [Double]  // up to 7, oldest first, 0 = no data
    }

    /// Share of last night's shortfall that carries into the next night. A planning
    /// estimate, not an hour-for-hour bank: extra sleep never builds credit.
    static let carry = 0.55

    /// sleepByDay: hours slept, keyed by the day the night ended. Needs 3+ nights.
    static func compute(sleepByDay: [Date: Double], now: Date = Date(), calendar: Calendar = .current) -> Result? {
        let today = calendar.startOfDay(for: now)
        let days: [Date] = (0..<14).reversed().compactMap { calendar.date(byAdding: .day, value: -$0, to: today) }
        let nights = days.map { sleepByDay[calendar.startOfDay(for: $0)] ?? 0 }
        let real = nights.filter { $0 > 2 }
        guard real.count >= 3 else { return nil }

        // Personal need: the 75th percentile of real nights, kept between 7 and 9 h.
        // With fewer than 10 nights, use 8 h.
        let base: Double = {
            guard real.count >= 10 else { return 8 }
            let s = real.sorted()
            return min(9, max(7, s[Int(Double(s.count - 1) * 0.75)]))
        }()

        var debt = 0.0
        for slept in nights where slept > 2 {          // nights with no data are skipped
            let need = base + debt
            debt = carry * max(0, need - slept)
            if debt < 10.0 / 60 { debt = 0 }
        }
        return Result(baseNeed: base, debt: debt, lastNights: Array(nights.suffix(7)))
    }

    /// Bedtime in minutes after midnight for a wake time (minutes after midnight).
    static func bedtime(wakeMinutes: Int, targetHours: Double) -> Int {
        let m = wakeMinutes - Int((targetHours * 60).rounded())
        return ((m % 1440) + 1440) % 1440
    }
}

// MARK: - D6 Weekly fitness age

enum FitnessAgeEngine {

    struct Session { let date: Date; let minutes: Int; let avgHR: Int?; let rpe: Int? }

    /// HUNT physical-activity index (frequency x intensity x duration, 0-15),
    /// rebuilt from logged workouts over 4 weeks instead of a questionnaire.
    static func activityIndex(sessions: [Session], age: Int) -> Double {
        guard !sessions.isEmpty else { return 0 }
        let perWeek = Double(sessions.count) / 4
        let freq: Double = perWeek < 1 ? 0 : perWeek < 2 ? 1 : perWeek < 4 ? 2.5 : 5
        let maxHR = 208 - 0.7 * Double(age)        // Tanaka
        let levels: [Double] = sessions.map { s in
            if let hr = s.avgHR, hr > 0 {
                let p = Double(hr) / maxHR
                return p >= 0.8 ? 3 : p >= 0.65 ? 2 : 1
            }
            if let r = s.rpe { return r >= 8 ? 3 : r >= 5 ? 2 : 1 }
            return 2                                   // a gym session usually means sweating
        }
        let intensity = (levels.reduce(0, +) / Double(levels.count)).rounded()
        let mins = sessions.map(\.minutes).sorted()
        let median = mins[mins.count / 2]
        let duration: Double = median < 15 ? 0.1 : median < 30 ? 0.38 : median <= 60 ? 0.75 : 1.0
        return freq * intensity * duration
    }

    /// Age at which a typical person (resting HR 65, activity index 5) has the same
    /// estimated VO2max. The waist term of the Nes 2011 equation cancels out, so no
    /// body measurement is needed. sex: "male", "female", anything else = average.
    static func fitnessAge(age: Int, sex: String?, restingHR: Double, activity: Double) -> Int {
        let men = (age: 0.296, pa: 0.226, rhr: 0.155)
        let women = (age: 0.247, pa: 0.198, rhr: 0.114)
        func fa(_ c: (age: Double, pa: Double, rhr: Double)) -> Double {
            Double(age) - (c.pa * (activity - 5) - c.rhr * (restingHR - 65)) / c.age
        }
        let v: Double
        switch sex {
        case "male": v = fa(men)
        case "female": v = fa(women)
        default: v = (fa(men) + fa(women)) / 2
        }
        return Int(min(Double(age) + 20, max(max(18, Double(age) - 20), v)).rounded())
    }

    /// The most recent Saturday's end, which stamps the weekly number.
    static func lastSaturdayEnd(now: Date = Date(), calendar: Calendar = .current) -> Date {
        var d = calendar.startOfDay(for: now)
        while calendar.component(.weekday, from: d) != 7 {      // 7 = Saturday
            d = calendar.date(byAdding: .day, value: -1, to: d) ?? d
        }
        return calendar.date(byAdding: .day, value: 1, to: d) ?? d
    }

    /// Weekly values, oldest first, for the weeks that have 4+ days of resting HR.
    static func weekly(age: Int, sex: String?, restingByDay: [Date: Double], sessions: [Session],
                       weeks: Int = 4, now: Date = Date(), calendar: Calendar = .current) -> [(week: Date, age: Int)] {
        let end0 = lastSaturdayEnd(now: now, calendar: calendar)
        var out: [(week: Date, age: Int)] = []
        for w in (0..<weeks).reversed() {
            guard let end = calendar.date(byAdding: .day, value: -7 * w, to: end0),
                  let start7 = calendar.date(byAdding: .day, value: -7, to: end),
                  let start28 = calendar.date(byAdding: .day, value: -28, to: end) else { continue }
            let rhr = restingByDay.filter { $0.key >= start7 && $0.key < end }.map(\.value).sorted()
            guard rhr.count >= 4 else { continue }
            let median = rhr[rhr.count / 2]
            let s = sessions.filter { $0.date >= start28 && $0.date < end }
            out.append((end, fitnessAge(age: age, sex: sex, restingHR: median,
                                        activity: activityIndex(sessions: s, age: age))))
        }
        return out
    }
}

// MARK: - D7 Stress by hour

enum StressByHourEngine {

    enum Level: Int { case calm = 1, normal, tense, veryTense, moving = 0, none = -1 }

    struct Hour: Identifiable { let hour: Int; let level: Level; let meanHR: Double?; var id: Int { hour } }

    struct Result {
        let hours: [Hour]
        /// Share of scored (not moving, with data) hours that were calm or normal, 0-100.
        var calmPercent: Int? {
            let scored = hours.filter { $0.level.rawValue >= 1 }
            guard scored.count >= 2 else { return nil }
            return Int((Double(scored.filter { $0.level.rawValue <= 2 }.count) / Double(scored.count) * 100).rounded())
        }
    }

    /// Hours from `firstHour` up to the current hour. An hour with 1,000+ steps, or one
    /// inside a logged workout (`workoutHours`), counts as moving, not stress: lifting
    /// raises pulse without steps. Level = how far the hour's pulse sits above resting pulse.
    static func compute(samples: [(date: Date, bpm: Double)], stepsByHour: [Int: Int], restingHR: Double,
                        workoutHours: Set<Int> = [],
                        firstHour: Int = 7, now: Date = Date(), calendar: Calendar = .current) -> Result {
        let current = calendar.component(.hour, from: now)
        guard current >= firstHour, restingHR > 30 else { return Result(hours: []) }
        var byHour: [Int: [Double]] = [:]
        for s in samples where calendar.isDate(s.date, inSameDayAs: now) {
            byHour[calendar.component(.hour, from: s.date), default: []].append(s.bpm)
        }
        let hours: [Hour] = (firstHour...current).map { h in
            guard let xs = byHour[h], xs.count >= 3 else { return Hour(hour: h, level: .none, meanHR: nil) }
            let m = xs.reduce(0, +) / Double(xs.count)
            if (stepsByHour[h] ?? 0) >= 1000 || workoutHours.contains(h) { return Hour(hour: h, level: .moving, meanHR: m) }
            let e = (m - restingHR) / restingHR
            let lv: Level = e < 0.10 ? .calm : e < 0.20 ? .normal : e < 0.32 ? .tense : .veryTense
            return Hour(hour: h, level: lv, meanHR: m)
        }
        return Result(hours: hours)
    }
}
