import Foundation

// Finds strength sets and estimates repetition rhythm from wrist motion.
// Results are suggestions for the user to confirm, never logged silently.
struct RepDetectorOld {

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
    var startThreshold = 0.07
    var endThreshold = 0.04
    var stillSecondsToEnd = 3.5
    var minSetSeconds = 4.0
    var maxSetSeconds = 150.0
    var minPeriod = 1.5
    var maxPeriod = 7.0
    var minPeriodicity = 0.30

    private var energy = 0.0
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
        quiet = 0
        setPeak = 0
        inSet = false
        pre = []
        buf = []
    }

    /// Feed one sample. Returns a result when a set ends and looks repetitive.
    mutating func feed(_ ax: Double, _ ay: Double, _ az: Double) -> Result? {
        let magnitude = (ax * ax + ay * ay + az * az).squareRoot()
        energy = 0.9 * energy + 0.1 * magnitude
        let sample = [ax, ay, az]

        if !inSet {
            if energy < startThreshold { floorEnergy = 0.97 * floorEnergy + 0.03 * energy }
            pre.append(sample)
            if pre.count > Int(sampleRate) { pre.removeFirst() }
            if energy > startThreshold {
                inSet = true
                buf = pre
                quiet = 0
                setPeak = energy
            }
            return nil
        }

        buf.append(sample)
        setPeak = max(setPeak, energy)
        quiet = energy < max(endThreshold, 0.25 * setPeak, min(2.0 * floorEnergy, 0.09)) ? quiet + 1 : 0

        if Double(buf.count) / sampleRate > maxSetSeconds {
            reset()
            return nil
        }

        if Double(quiet) / sampleRate >= stillSecondsToEnd {
            let trimmed = Array(buf.dropLast(quiet))
            reset()
            return analyse(trimmed)
        }
        return nil
    }

    /// Estimates total reps from the stable cadence found in the recent window.
    /// A short rolling window keeps work bounded while motion arrives at 25 Hz.
    func progress(elapsedSeconds: Double) -> Progress? {
        let window = Array(buf.suffix(Int(sampleRate * 12)))
        guard window.count > Int(sampleRate * minSetSeconds),
              let signal = analyzeSignal(window) else { return nil }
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
              let signal = analyzeSignal(buf) else { return nil }
        return (signal.repTimes, Double(buf.count) / sampleRate, signal.confidence, signal.repAmplitudes)
    }

    func analyse(_ samples: [[Double]]) -> Result? {
        let duration = Double(samples.count) / sampleRate
        guard duration >= minSetSeconds,
              let signal = analyzeSignal(samples) else { return nil }
        return Result(reps: signal.reps, durationSeconds: duration, features: signal.features,
                      repTimes: signal.repTimes, repAmplitudes: signal.repAmplitudes,
                      confidence: signal.confidence)
    }

    private func analyzeSignal(_ samples: [[Double]]) -> SignalAnalysis? {
        let n = samples.count
        guard n > 20 else { return nil }

        var variances = [Double](repeating: 0, count: 3)
        for axis in 0..<3 {
            let values = samples.map { $0[axis] }
            let mean = values.reduce(0, +) / Double(n)
            variances[axis] = values.reduce(0) { $0 + ($1 - mean) * ($1 - mean) } / Double(n)
        }
        let totalVariance = variances.reduce(0, +)
        guard totalVariance > 1e-8 else { return nil }

        let bestAxis = variances.enumerated().max(by: { $0.element < $1.element })?.offset ?? 0
        var signal = samples.map { $0[bestAxis] }
        let mean = signal.reduce(0, +) / Double(n)
        signal = signal.map { $0 - mean }

        let alpha = 1 - exp(-2 * Double.pi * 1.2 / sampleRate)
        for _ in 0..<2 {
            var filtered = signal[0]
            for index in 0..<n {
                filtered += alpha * (signal[index] - filtered)
                signal[index] = filtered
            }
        }

        let signalEnergy = signal.reduce(0) { $0 + $1 * $1 }
        guard signalEnergy > 1e-6 else { return nil }

        let raw = samples.map { $0[bestAxis] - mean }
        let rawEnergy = raw.reduce(0) { $0 + $1 * $1 }
        let highEnergy = zip(raw, signal).reduce(0) {
            $0 + ($1.0 - $1.1) * ($1.0 - $1.1)
        }
        guard highEnergy <= 1.5 * signalEnergy else { return nil }

        let minLag = Int(minPeriod * sampleRate)
        let maxLag = min(Int(maxPeriod * sampleRate), n / 2)
        guard maxLag > minLag else { return nil }

        var bestLag = 0
        var bestCorrelation = 0.0
        for lag in minLag...maxLag {
            var correlation = 0.0
            for index in 0..<(n - lag) {
                correlation += signal[index] * signal[index + lag]
            }
            let normalized = correlation / signalEnergy
            if normalized > bestCorrelation {
                bestCorrelation = normalized
                bestLag = lag
            }
        }
        guard bestLag > 0, bestCorrelation >= minPeriodicity else { return nil }

        let threshold = 0.3 * (signal.map(abs).max() ?? 0)
        let minimumDistance = Int(0.6 * Double(bestLag))
        var peaks: [Int] = []
        for index in 1..<(n - 1)
        where signal[index] > threshold
            && signal[index] >= signal[index - 1]
            && signal[index] >= signal[index + 1] {
            if let last = peaks.last, index - last < minimumDistance {
                if signal[index] > signal[last] {
                    peaks[peaks.count - 1] = index
                }
            } else {
                peaks.append(index)
            }
        }

        guard peaks.count >= 2 else { return nil }

        let period = Double(bestLag) / sampleRate
        let periodicity = min(1, max(0, bestCorrelation))
        let axisShares = variances.map { $0 / totalVariance }
        let features = MotionFeatureVector(
            cadenceSeconds: period,
            periodicity: periodicity,
            axisEnergyShares: axisShares,
            movementAmplitude: sqrt(totalVariance),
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
