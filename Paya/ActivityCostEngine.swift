import Foundation

// "Workout cost": what does each kind of workout usually do to YOUR next-morning
// recovery, compared with your own average, and how many days until you are back?
// Idea from the noop project README (feature list only; original code, the maths
// is a simple personal-baseline comparison). Pure logic, no UI, Foundation only.
enum ActivityCostEngine {

    struct Workout {
        let date: Date
        let type: String      // already a plain label: "Leg day", "Run", "Walk"
        let load: Double      // volume or minutes; <= 0 is ignored (noise)
        init(date: Date, type: String, load: Double) {
            self.date = date; self.type = type; self.load = load
        }
    }

    struct DayValue {
        let date: Date
        let value: Double     // recovery score 0-100 (or a proxy), higher = better
        init(date: Date, value: Double) { self.date = date; self.value = value }
    }

    enum Direction { case lower, same, higher }

    struct Cost: Identifiable {
        var id: String { type }
        let type: String
        let samples: Int
        let averageDelta: Double      // points vs your average, negative = lower
        let direction: Direction
        let daysToBounceBack: Int?    // median; 0 = already back next morning; nil = unknown
    }

    static let minSamples = 3
    /// Changes smaller than this (points) are called "about the same".
    static let sameBand = 2.0
    /// Back to normal = within this many points of your average.
    static let tolerance = 2.0
    static let maxLookAheadDays = 4

    static func evaluate(workouts: [Workout],
                         recovery: [DayValue],
                         calendar: Calendar = .current) -> [Cost] {
        // One value per day (last wins), keyed by start of day.
        var byDay: [Date: Double] = [:]
        for r in recovery { byDay[calendar.startOfDay(for: r.date)] = r.value }
        guard byDay.count >= 7 else { return [] }
        let baseline = byDay.values.reduce(0, +) / Double(byDay.count)

        // One workout day per type (several sessions same day count once).
        var daysByType: [String: Set<Date>] = [:]
        for w in workouts where w.load > 0 && !w.type.isEmpty {
            daysByType[w.type, default: []].insert(calendar.startOfDay(for: w.date))
        }

        var out: [Cost] = []
        for (type, days) in daysByType {
            var deltas: [Double] = []
            var bounces: [Int] = []
            for d in days {
                guard let next = calendar.date(byAdding: .day, value: 1, to: d),
                      let v = byDay[next] else { continue }
                deltas.append(v - baseline)
                if let b = bounce(from: next, byDay: byDay, baseline: baseline, calendar: calendar) {
                    bounces.append(b)
                }
            }
            guard deltas.count >= minSamples else { continue }
            let avg = deltas.reduce(0, +) / Double(deltas.count)
            let dir: Direction = avg <= -sameBand ? .lower : (avg >= sameBand ? .higher : .same)
            let med = bounces.count >= minSamples ? median(bounces) : nil
            out.append(Cost(type: type, samples: deltas.count, averageDelta: avg,
                            direction: dir, daysToBounceBack: med))
        }
        // Biggest dip first, then name, so the order is stable.
        return out.sorted { $0.averageDelta != $1.averageDelta ? $0.averageDelta < $1.averageDelta : $0.type < $1.type }
    }

    /// Days after the next morning until recovery is back near the average.
    /// 0 = already back the next morning. nil = not back within the window or no data.
    private static func bounce(from nextMorning: Date, byDay: [Date: Double],
                               baseline: Double, calendar: Calendar) -> Int? {
        for k in 0...maxLookAheadDays {
            guard let d = calendar.date(byAdding: .day, value: k, to: nextMorning),
                  let v = byDay[d] else { return nil }
            if v >= baseline - tolerance { return k }
        }
        return nil
    }

    private static func median(_ a: [Int]) -> Int {
        let s = a.sorted()
        return s[s.count / 2]
    }
}
