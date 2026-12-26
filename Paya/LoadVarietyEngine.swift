import Foundation

// Foster (1998) training monotony: mean daily load / SD of daily load over
// 7 days. High monotony = every day looks the same (no easy days).
// Pure logic, no UI. Idea from the noop project README (feature list only;
// no code copied, the maths is public sports science).
enum LoadVarietyEngine {
    enum Band { case varied, steady, same }

    struct Result {
        let monotony: Double
        let band: Band
        let activeDays: Int
    }

    /// dailyLoads: exactly the last 7 days, oldest first, rest days = 0.
    static func evaluate(dailyLoads: [Double]) -> Result? {
        guard dailyLoads.count == 7 else { return nil }
        let active = dailyLoads.filter { $0 > 0 }.count
        guard active >= 3 else { return nil }   // too little data to judge
        let mean = dailyLoads.reduce(0, +) / 7
        guard mean > 0 else { return nil }
        let variance = dailyLoads.reduce(0) { $0 + ($1 - mean) * ($1 - mean) } / 6
        let sd = variance.squareRoot()
        // All 7 days identical => SD 0 => treat as the highest band.
        let m = sd < 0.0001 ? 9.9 : min(mean / sd, 9.9)
        let band: Band = m >= 2.0 ? .same : (m >= 1.5 ? .steady : .varied)
        return Result(monotony: m, band: band, activeDays: active)
    }
}
