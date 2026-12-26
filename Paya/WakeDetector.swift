import Foundation

// MARK: - Wake detector (pure Foundation, tested on Linux)
//
// Turns the sleep samples that Apple Health holds into: sessions, the MAIN sleep, the wake time
// and a state ("is the brief ready yet?"). No fixed clock is assumed, so night owls, shift
// workers and travellers work the same as a 22:00 to 06:00 sleeper.
//
// Honest limit: this finds the wake time from the END of the sleep data. It is only as early as
// the band's own app syncs to Apple Health. It cannot see an alarm or an unlock.
//
// Rules (all in WakeConfig so tests and docs say the same numbers):
//   - Sleep samples are merged into SESSIONS. A gap of more than 60 minutes starts a new session.
//   - Several sources can write the same night (watch + band + phone): overlaps count once.
//   - Session edges come from "asleep" samples. "In bed" samples only make a session of their own
//     when no asleep sample is near (an iPhone-only sleeper).
//   - Look only at sessions that ended in the last 20 hours.
//   - Sessions under 20 minutes asleep are noise and are dropped.
//   - MAIN sleep = longest session of 90 minutes or more. If none is that long, the longest one is
//     used and the state is .napOnly.
//   - Wake time = end of the main sleep.
//   - .settling   : the main sleep ended less than 30 minutes ago (the band may still be sending).
//   - .incomplete : under 3 hours asleep AND woke less than 2 hours ago (could be half a night).
//   - .ready      : everything else.
//
// The project builds with default MainActor isolation. These are plain value types that are only
// built and used on the main actor; background HealthKit callbacks hand over plain tuples.

enum SleepKind: String, Equatable {
    case asleep      // any asleep stage, or "asleep (unspecified)"
    case inBed
}

struct SleepInterval: Equatable {
    var start: Date
    var end: Date
    var kind: SleepKind
    /// Source bundle id or name. Only used to tell the person where the data came from.
    var source: String = ""
}

struct SleepSession: Equatable {
    var start: Date
    /// The wake time when this is the main sleep.
    var end: Date
    /// Union of asleep time. Overlapping sources count once.
    var asleepSeconds: TimeInterval
    /// True when only "in bed" samples exist for this session (no asleep samples).
    var inBedOnly: Bool
    var sources: [String]

    var spanSeconds: TimeInterval { end.timeIntervalSince(start) }
}

enum WakeState: String, Equatable {
    case noData
    case settling
    case incomplete
    case napOnly
    case ready
}

struct WakeConfig {
    var splitGap: TimeInterval = 60 * 60
    var lookback: TimeInterval = 20 * 3600
    var napMax: TimeInterval = 90 * 60
    var noise: TimeInterval = 20 * 60
    var settle: TimeInterval = 30 * 60
    var fullNight: TimeInterval = 3 * 3600
    var incompleteWindow: TimeInterval = 2 * 3600
}

struct WakeResult: Equatable {
    var state: WakeState
    var main: SleepSession?
    /// All sessions in the window, oldest first.
    var sessions: [SleepSession]
    var evaluatedAt: Date

    var wake: Date? { main?.end }
    var ageSeconds: TimeInterval? { main.map { evaluatedAt.timeIntervalSince($0.end) } }
    /// Fresh = the main sleep ended inside the look-back window.
    var isFresh: Bool { state != .noData }
}

enum WakeDetector {

    // MARK: Sessions

    static func sessions(from intervals: [SleepInterval], now: Date, config: WakeConfig = WakeConfig()) -> [SleepSession] {
        // Clean: no empty or backwards samples, nothing that starts in the future.
        let clean = intervals.filter { $0.end > $0.start && $0.start <= now }
        let asleep = clean.filter { $0.kind == .asleep }
        let inBed = clean.filter { $0.kind == .inBed }

        // An in-bed sample near an asleep sample only describes the same night: ignore it for edges.
        let farInBed = inBed.filter { b in
            !asleep.contains { a in gap(a, b) <= config.splitGap }
        }

        let basis = (asleep + farInBed).sorted { $0.start < $1.start }
        guard !basis.isEmpty else { return [] }

        var clusters: [[SleepInterval]] = []
        var current: [SleepInterval] = []
        var currentEnd = Date.distantPast
        for iv in basis {
            if current.isEmpty || iv.start.timeIntervalSince(currentEnd) <= config.splitGap {
                current.append(iv)
                if iv.end > currentEnd { currentEnd = iv.end }
            } else {
                clusters.append(current)
                current = [iv]
                currentEnd = iv.end
            }
        }
        if !current.isEmpty { clusters.append(current) }

        let windowStart = now.addingTimeInterval(-config.lookback)
        var out: [SleepSession] = []
        for c in clusters {
            let start = c.map { $0.start }.min() ?? now
            let end = c.map { $0.end }.max() ?? now
            guard end >= windowStart else { continue }
            let hasAsleep = c.contains { $0.kind == .asleep }
            let seconds = unionSeconds(c.map { ($0.start, $0.end) })
            guard seconds >= config.noise else { continue }
            var names: [String] = []
            for iv in c where !iv.source.isEmpty && !names.contains(iv.source) { names.append(iv.source) }
            out.append(SleepSession(start: start, end: end, asleepSeconds: seconds,
                                    inBedOnly: !hasAsleep, sources: names))
        }
        return out.sorted { $0.start < $1.start }
    }

    // MARK: Main sleep and state

    static func evaluate(intervals: [SleepInterval], now: Date, config: WakeConfig = WakeConfig()) -> WakeResult {
        let all = sessions(from: intervals, now: now, config: config)
        guard !all.isEmpty else {
            return WakeResult(state: .noData, main: nil, sessions: [], evaluatedAt: now)
        }
        let long = all.filter { $0.asleepSeconds >= config.napMax }
        let pool = long.isEmpty ? all : long
        // Longest asleep time wins. A tie goes to the later one.
        let main = pool.max { a, b in
            if a.asleepSeconds != b.asleepSeconds { return a.asleepSeconds < b.asleepSeconds }
            return a.end < b.end
        }!
        let age = now.timeIntervalSince(main.end)

        let state: WakeState
        if long.isEmpty {
            state = .napOnly
        } else if age < config.settle {
            state = .settling
        } else if main.asleepSeconds < config.fullNight && age < config.incompleteWindow {
            state = .incomplete
        } else {
            state = .ready
        }
        return WakeResult(state: state, main: main, sessions: all, evaluatedAt: now)
    }

    // MARK: Helpers

    /// Day label of a moment in the given calendar ("2026-12-16"). Display and ids only.
    static func dayStamp(_ d: Date, calendar: Calendar = .current) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: d)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    /// Distance in seconds between two intervals (0 when they overlap or touch).
    private static func gap(_ a: SleepInterval, _ b: SleepInterval) -> TimeInterval {
        if a.end < b.start { return b.start.timeIntervalSince(a.end) }
        if b.end < a.start { return a.start.timeIntervalSince(b.end) }
        return 0
    }

    /// Total length of the union of intervals (overlaps count once).
    static func unionSeconds(_ ivs: [(Date, Date)]) -> TimeInterval {
        let sorted = ivs.sorted { $0.0 < $1.0 }
        var total: TimeInterval = 0
        var curStart: Date?
        var curEnd: Date?
        for iv in sorted {
            if let cs = curStart, let ce = curEnd {
                if iv.0 <= ce {
                    if iv.1 > ce { curEnd = iv.1 }
                } else {
                    total += ce.timeIntervalSince(cs)
                    curStart = iv.0
                    curEnd = iv.1
                }
            } else {
                curStart = iv.0
                curEnd = iv.1
            }
        }
        if let cs = curStart, let ce = curEnd { total += ce.timeIntervalSince(cs) }
        return total
    }
}
