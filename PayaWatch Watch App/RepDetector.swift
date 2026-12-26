import Foundation

// Finds strength sets and estimates repetition rhythm from wrist motion.
// Results are suggestions for the user to confirm, never logged silently.
struct RepDetector {

    struct Result: Equatable {
        let reps: Int
        let durationSeconds: Double
        let features: MotionFeatureVector
        /// Seconds from the start of the analysed window to each detected rep peak.
        var repTimes: [Double] = []
        /// Filtered movement amplitude at each peak (comparable within one set only).
        var repAmplitudes: [Double] = []
        /// 0...1 trust in this detection (HEURISTIC blend, see `detectionConfidence`).
        var confidence: Double = 0
    }

    struct Progress: Equatable {
        let estimatedReps: Int
        let cadenceSeconds: Double
        /// Normalized autocorrelation of the detected movement pattern.
        let confidence: Double
        let features: MotionFeatureVector
    }

    private struct SignalAnalysis {
        let reps: Int
        let period: Double
        let periodicity: Double
        let features: MotionFeatureVector
        var repTimes: [Double] = []
        var repAmplitudes: [Double] = []
        var confidence: Double = 0
    }

    let sampleRate: Double
    // Measured on a physical lift model (tools/rep_sim): slow lifts such as bench press and squat
    // move the wrist only ~0.04 g on average, so the old 0.07 g start line never fired. Wrist tilt
    // and rotation are far stronger signals for curls, raises and slow tempo, so they start sets too.
    var startThreshold = 0.02          // g, smoothed |user acceleration|
    var endThreshold = 0.012
    var startGyro = 0.30               // rad/s, smoothed |rotation rate|
    var endGyro = 0.10
    var startHoldSamples = 12          // activity must last ~0.5 s so a bump or a gesture is not a set
    var stillSecondsToEnd = 3.5
    var minSetSeconds = 4.0
    var maxSetSeconds = 150.0
    var minPeriod = 1.0                // fast reps (swings, push-ups) are 1.0 to 1.5 s
    var maxPeriod = 7.0
    var minPeriodicity = 0.40

    private var energy = 0.0
    private var gyroEnergy = 0.0
    private var activeRun = 0
    private var setPeakGyro = 0.0
    private var gpre: [[Double]] = []
    private var gbuf: [[Double]] = []
    /// Slow average of the energy while still, so a noisy wrist or sensor still ends a set.
    private var floorEnergy = 0.0
    private var quiet = 0
    private var setPeak = 0.0
    private var inSet = false
    private var pre: [[Double]] = []
    private var buf: [[Double]] = []

    init(sampleRate: Double = 25) { self.sampleRate = sampleRate }

    var isInSet: Bool { inSet }

    mutating func reset() {
        energy = 0
        gyroEnergy = 0
        activeRun = 0
        quiet = 0
        setPeak = 0
        setPeakGyro = 0
        inSet = false
        pre = []
        buf = []
        gpre = []
        gbuf = []
    }

    /// Feed one sample. `gyro` is rotation rate (rad/s) and `gravity` the gravity direction (g);
    /// both are optional so older callers still work. Returns a result when a set ends and looks repetitive.
    mutating func feed(_ ax: Double, _ ay: Double, _ az: Double,
                       gyro: [Double] = [0, 0, 0], gravity: [Double] = [0, 0, 0]) -> Result? {
        let magnitude = (ax * ax + ay * ay + az * az).squareRoot()
        let spin = (gyro[0] * gyro[0] + gyro[1] * gyro[1] + gyro[2] * gyro[2]).squareRoot()
        energy = 0.9 * energy + 0.1 * magnitude
        gyroEnergy = 0.9 * gyroEnergy + 0.1 * spin
        let sample = [ax, ay, az]

        if !inSet {
            let active = energy > startThreshold || gyroEnergy > startGyro
            if !active { floorEnergy = 0.97 * floorEnergy + 0.03 * energy }
            pre.append(sample); gpre.append(gravity)
            if pre.count > Int(2 * sampleRate) { pre.removeFirst(); gpre.removeFirst() }
            activeRun = active ? activeRun + 1 : 0
            if activeRun >= startHoldSamples {
                inSet = true
                buf = pre; gbuf = gpre
                quiet = 0
                setPeak = energy
                setPeakGyro = gyroEnergy
            }
            return nil
        }

        buf.append(sample); gbuf.append(gravity)
        setPeak = max(setPeak, energy)
        setPeakGyro = max(setPeakGyro, gyroEnergy)
        let stillAccel = energy < max(endThreshold, 0.15 * setPeak, min(2.0 * floorEnergy, 0.05))
        let stillGyro = gyroEnergy < max(endGyro, 0.15 * setPeakGyro)
        quiet = (stillAccel && stillGyro) ? quiet + 1 : 0

        if Double(buf.count) / sampleRate > maxSetSeconds {
            reset()
            return nil
        }

        if Double(quiet) / sampleRate >= stillSecondsToEnd {
            let n = max(0, buf.count - quiet)
            let trimmed = Array(buf.prefix(n)), gtrim = Array(gbuf.prefix(n))
            reset()
            return analyse(trimmed, gravity: gtrim)
        }
        return nil
    }

    /// Estimates total reps from the stable cadence found in the recent window.
    /// A short rolling window keeps work bounded while motion arrives at 25 Hz.
    func progress(elapsedSeconds: Double) -> Progress? {
        let window = Array(buf.suffix(Int(sampleRate * 12)))
        guard window.count > Int(sampleRate * minSetSeconds),
              let signal = analyzeSignal(window, gravity: Array(gbuf.suffix(window.count))) else { return nil }
        let elapsedEstimate = Int((elapsedSeconds / signal.period).rounded())
        return Progress(
            estimatedReps: max(signal.reps, elapsedEstimate),
            cadenceSeconds: signal.period,
            confidence: signal.periodicity,
            features: signal.features
        )
    }

    /// Rep peaks found so far in the CURRENT set (whole buffer, times from buffer start).
    /// Used by LiveSetCoach; nil until the signal looks repetitive.
    func liveAnalysis() -> (repTimes: [Double], windowSeconds: Double, confidence: Double, amplitudes: [Double])? {
        guard inSet, buf.count > Int(sampleRate * minSetSeconds),
              let signal = analyzeSignal(buf, gravity: gbuf) else { return nil }
        return (signal.repTimes, Double(buf.count) / sampleRate, signal.confidence, signal.repAmplitudes)
    }

    func analyse(_ samples: [[Double]], gravity: [[Double]] = []) -> Result? {
        let duration = Double(samples.count) / sampleRate
        guard duration >= minSetSeconds,
              let signal = analyzeSignal(samples, gravity: gravity) else { return nil }
        return Result(reps: signal.reps, durationSeconds: duration, features: signal.features,
                      repTimes: signal.repTimes, repAmplitudes: signal.repAmplitudes,
                      confidence: signal.confidence)
    }

    /// Looks at two views of the same movement and keeps the clearer one:
    ///  1) acceleration along its main direction (good for pressing and squatting),
    ///  2) wrist tilt, i.e. the gravity direction (good for curls, raises and slow tempo).
    private func analyzeSignal(_ samples: [[Double]], gravity: [[Double]] = []) -> SignalAnalysis? {
        let n = samples.count
        guard n > 20 else { return nil }

        var variances = [Double](repeating: 0, count: 3)
        for axis in 0..<3 {
            let values = samples.map { $0[axis] }
            let mean = values.reduce(0, +) / Double(n)
            variances[axis] = values.reduce(0) { $0 + ($1 - mean) * ($1 - mean) } / Double(n)
        }
        let totalVariance = variances.reduce(0, +)

        var candidates: [[Double]] = []
        if totalVariance > 1e-9 { candidates.append(Self.mainDirection(samples)) }
        if gravity.count == n, Self.totalVariance(gravity) > 1e-6 { candidates.append(Self.mainDirection(gravity)) }
        guard !candidates.isEmpty else { return nil }

        var best: SignalAnalysis?
        for c in candidates {
            if let r = analyzeChannel(c, variances: variances, totalVariance: totalVariance),
               best == nil || r.confidence > best!.confidence { best = r }
        }
        return best
    }

    private static func totalVariance(_ s: [[Double]]) -> Double {
        let n = Double(s.count)
        var t = 0.0
        for axis in 0..<3 {
            let mean = s.reduce(0) { $0 + $1[axis] } / n
            t += s.reduce(0) { $0 + ($1[axis] - mean) * ($1[axis] - mean) } / n
        }
        return t
    }

    /// Projects 3-axis samples onto their strongest direction of change (power iteration on the
    /// covariance matrix), so a turning wrist does not split one rep across axes.
    private static func mainDirection(_ s: [[Double]]) -> [Double] {
        let n = Double(s.count)
        var mean = [0.0, 0.0, 0.0]
        for v in s { for i in 0..<3 { mean[i] += v[i] / n } }
        var c = [[Double]](repeating: [0, 0, 0], count: 3)
        for v in s { for i in 0..<3 { for j in 0..<3 { c[i][j] += (v[i] - mean[i]) * (v[j] - mean[j]) / n } } }
        var d = [1.0, 0.7, 0.4]
        for _ in 0..<20 {
            var nd = [0.0, 0.0, 0.0]
            for i in 0..<3 { for j in 0..<3 { nd[i] += c[i][j] * d[j] } }
            let len = (nd[0] * nd[0] + nd[1] * nd[1] + nd[2] * nd[2]).squareRoot()
            if len < 1e-12 { break }
            d = nd.map { $0 / len }
        }
        return s.map { ($0[0] - mean[0]) * d[0] + ($0[1] - mean[1]) * d[1] + ($0[2] - mean[2]) * d[2] }
    }

    private func analyzeChannel(_ raw: [Double], variances: [Double], totalVariance: Double) -> SignalAnalysis? {
        let n = raw.count
        var signal = raw
        let mean = signal.reduce(0, +) / Double(n)
        signal = signal.map { $0 - mean }
        let rawCentered = signal

        let alpha = 1 - exp(-2 * Double.pi * 2.0 / sampleRate)
        for _ in 0..<2 {
            var filtered = signal[0]
            for index in 0..<n {
                filtered += alpha * (signal[index] - filtered)
                signal[index] = filtered
            }
        }

        let signalEnergy = signal.reduce(0) { $0 + $1 * $1 }
        guard signalEnergy > 1e-9 else { return nil }
        let rawEnergy = rawCentered.reduce(0) { $0 + $1 * $1 }
        let highEnergy = zip(rawCentered, signal).reduce(0) { $0 + ($1.0 - $1.1) * ($1.0 - $1.1) }
        guard highEnergy <= 1.5 * signalEnergy else { return nil }

        let minLag = Int(minPeriod * sampleRate)
        let maxLag = min(Int(maxPeriod * sampleRate), n / 2)
        guard maxLag > minLag + 2 else { return nil }

        // Unbiased autocorrelation (fair to long periods in short sets).
        var corr = [Double](repeating: 0, count: maxLag + 2)
        var maxCorr = 0.0
        for lag in minLag...(maxLag + 1) where lag < n {
            var sum = 0.0
            for index in 0..<(n - lag) { sum += signal[index] * signal[index + lag] }
            let v = (sum / Double(n - lag)) / (signalEnergy / Double(n))
            corr[lag] = v
            if lag <= maxLag { maxCorr = max(maxCorr, v) }
        }
        guard maxCorr >= minPeriodicity else { return nil }
        // Shortest clear repeat, so twice the true period never wins.
        var bestLag = 0
        for lag in (minLag + 1)...maxLag where corr[lag] >= 0.85 * maxCorr
            && corr[lag] >= corr[lag - 1] && corr[lag] >= corr[lag + 1] {
            bestLag = lag; break
        }
        guard bestLag > 0 else { return nil }
        let bestCorrelation = min(1, corr[bestLag])

        let threshold = 0.3 * (signal.map(abs).max() ?? 0)
        let minimumDistance = Int(0.6 * Double(bestLag))
        var peaks: [Int] = []
        for index in 1..<(n - 1)
        where signal[index] > threshold
            && signal[index] >= signal[index - 1]
            && signal[index] >= signal[index + 1] {
            if let last = peaks.last, index - last < minimumDistance {
                if signal[index] > signal[last] { peaks[peaks.count - 1] = index }
            } else {
                peaks.append(index)
            }
        }
        guard peaks.count >= 2 else { return nil }

        let period = Double(bestLag) / sampleRate
        let periodicity = min(1, max(0, bestCorrelation))
        let axisShares: [Double] = totalVariance > 1e-12
            ? variances.map { $0 / totalVariance } : [1.0 / 3, 1.0 / 3, 1.0 / 3]
        let features = MotionFeatureVector(
            cadenceSeconds: period,
            periodicity: periodicity,
            axisEnergyShares: axisShares,
            movementAmplitude: min(10, sqrt(totalVariance)),
            smoothness: rawEnergy > 0 ? min(1, signalEnergy / rawEnergy) : 0
        )
        guard features.isValid else { return nil }

        return SignalAnalysis(
            reps: peaks.count,
            period: period,
            periodicity: periodicity,
            features: features,
            repTimes: peaks.map { Double($0) / sampleRate },
            repAmplitudes: peaks.map { signal[$0] },
            confidence: Self.detectionConfidence(
                periodicity: periodicity, peaks: peaks, period: period,
                seconds: Double(n) / sampleRate, sampleRate: sampleRate)
        )
    }

    /// HEURISTIC 0...1 confidence (this app's own blend, not a published metric):
    ///  50 % how periodic the motion is (autocorrelation above the 0.30 floor),
    ///  30 % how evenly spaced the peaks are, 20 % whether the peak count fits duration / period.
    static func detectionConfidence(periodicity: Double, peaks: [Int], period: Double,
                                    seconds: Double, sampleRate: Double) -> Double {
        let periodic = min(1, max(0, (periodicity - 0.30) / 0.45))
        var regular = 0.0
        if peaks.count >= 3 {
            let gaps = zip(peaks.dropFirst(), peaks).map { Double($0 - $1) / sampleRate }
            let mean = gaps.reduce(0, +) / Double(gaps.count)
            let variance = gaps.reduce(0) { $0 + ($1 - mean) * ($1 - mean) } / Double(gaps.count)
            if mean > 0 { regular = max(0, 1 - (variance.squareRoot() / mean) / 0.4) }
        }
        let expected = seconds / max(period, 0.1)
        let fit = expected > 0 ? max(0, 1 - abs(Double(peaks.count) - expected) / (0.35 * expected)) : 0
        return min(1, max(0, 0.5 * periodic + 0.3 * regular + 0.2 * fit))
    }
}
