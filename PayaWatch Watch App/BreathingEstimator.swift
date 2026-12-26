import Foundation

/// Estimates breaths per minute from tiny wrist-orientation changes while you rest between sets.
///
/// How it works: the watch's gravity direction wobbles a little with each breath when the arm is
/// still. We slow the signal to 5 samples a second, keep the last 40 seconds, remove the slow drift,
/// and look for the strongest repeating rhythm between 6 and 36 breaths a minute. If the arm moves,
/// or no clear rhythm exists, it says nothing. It is an estimate, not a medical measurement.
struct BreathingEstimator {
    struct Reading: Equatable { let perMinute: Int; let quality: Double }

    private let outRate = 5.0                  // samples per second after slowing down
    private let windowSeconds = 40.0
    private let minSeconds = 24.0              // need this much still data before answering
    private var bucket = [Double](repeating: 0, count: 3)
    private var bucketN = 0
    private let decimate: Int
    private var axes: [[Double]] = [[], [], []]
    private var motion: [Double] = []          // userAcceleration magnitude per slowed sample
    private(set) var latest: Reading?

    init(inputRate: Double = 25) {
        decimate = max(1, Int((inputRate / 5.0).rounded()))
    }

    mutating func reset() {
        bucket = [0, 0, 0]; bucketN = 0
        axes = [[], [], []]; motion = []; latest = nil
    }

    /// Feed gravity (g) and the size of userAcceleration (g) for every motion sample.
    mutating func feed(gravity g: [Double], accelMagnitude a: Double) {
        guard g.count == 3 else { return }
        for i in 0..<3 { bucket[i] += g[i] }
        bucket[0] += 0
        motionAcc += a
        bucketN += 1
        guard bucketN >= decimate else { return }
        let n = Double(bucketN)
        for i in 0..<3 { axes[i].append(bucket[i] / n) }
        motion.append(motionAcc / n)
        bucket = [0, 0, 0]; motionAcc = 0; bucketN = 0
        let cap = Int(windowSeconds * outRate)
        if axes[0].count > cap {
            for i in 0..<3 { axes[i].removeFirst(axes[i].count - cap) }
            motion.removeFirst(motion.count - cap)
        }
        // Any real movement in the last 4 seconds throws the window away.
        if let recent = motion.suffix(Int(4 * outRate)).max(), recent > 0.12 {
            axes = [[], [], []]; motion = []; latest = nil
            return
        }
        if axes[0].count % Int(2 * outRate) == 0 { estimate() }
    }
    private var motionAcc = 0.0

    private mutating func estimate() {
        guard Double(axes[0].count) >= minSeconds * outRate else { latest = nil; return }
        var best: (bpm: Double, q: Double)?
        for axis in axes {
            guard let r = rhythm(axis) else { continue }
            if best == nil || r.q > best!.q { best = r }
        }
        if let b = best, b.q >= 0.35 {
            latest = Reading(perMinute: Int(b.bpm.rounded()), quality: min(1, b.q))
        } else {
            latest = nil
        }
    }

    /// Strongest repeat in the signal between 6 and 36 breaths a minute, and how clean it is (0...1).
    private func rhythm(_ x: [Double]) -> (bpm: Double, q: Double)? {
        let n = x.count
        // Remove slow drift: subtract a 5 second moving average, then smooth lightly.
        let w = Int(5 * outRate)
        var d = [Double](repeating: 0, count: n)
        var run = 0.0
        for i in 0..<n {
            run += x[i]
            if i >= w { run -= x[i - w] }
            let cnt = Double(min(i + 1, w))
            d[i] = x[i] - run / cnt
        }
        var s = d
        for i in 1..<(n - 1) { s[i] = (d[i - 1] + 2 * d[i] + d[i + 1]) / 4 }
        let mean = s.reduce(0, +) / Double(n)
        let c = s.map { $0 - mean }
        let var0 = c.reduce(0) { $0 + $1 * $1 }
        // Too flat means no breathing signal at all (about 0.0004 g steady wobble is the floor).
        guard var0 / Double(n) > 1e-8 else { return nil }
        let minLag = Int(outRate * 60 / 36)    // 36 /min
        let maxLag = Int(outRate * 60 / 6)     // 6 /min
        guard maxLag < n / 2 else { return nil }
        var bestLag = 0, bestVal = -1.0
        var vals = [Double](repeating: 0, count: maxLag + 2)
        for lag in minLag...(maxLag + 1) where lag < n {
            var sum = 0.0
            for i in 0..<(n - lag) { sum += c[i] * c[i + lag] }
            let v = sum / var0 * Double(n) / Double(n - lag)   // unbiased
            vals[lag] = v
        }
        // First clear peak wins (the true period), not a multiple of it.
        for lag in (minLag + 1)...maxLag where vals[lag] > vals[lag - 1] && vals[lag] >= vals[lag + 1] {
            if vals[lag] > bestVal + 0.05 || bestLag == 0 {
                if bestLag == 0 || vals[lag] > bestVal * 1.15 { bestLag = lag; bestVal = vals[lag] }
            }
        }
        guard bestLag > 0, bestVal > 0 else { return nil }
        // Parabolic refinement for sub-sample lag.
        var lagF = Double(bestLag)
        if bestLag > minLag, bestLag <= maxLag {
            let a = vals[bestLag - 1], b = vals[bestLag], c2 = vals[bestLag + 1]
            let den = a - 2 * b + c2
            if abs(den) > 1e-9 { lagF += 0.5 * (a - c2) / den }
        }
        return (60 * outRate / lagF, bestVal)
    }
}
