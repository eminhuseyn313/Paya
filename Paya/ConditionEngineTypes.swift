import Foundation

// MARK: - Condition insights: shared result types

enum CIKind: String, CaseIterable, Identifiable {
    case illness, stiffness, weather, sleep, medication, safeLoad, diet, pacing, flareProfile, stress
    var id: String { rawValue }

    var title: String {
        switch self {
        case .illness: return Tr.t("Illness or flare?")
        case .stiffness: return Tr.t("Morning stiffness")
        case .weather: return Tr.t("Weather sensitivity")
        case .sleep: return Tr.t("Broken sleep and pain")
        case .medication: return Tr.t("Medication timing")
        case .safeLoad: return Tr.t("Your comfortable training range")
        case .diet: return Tr.t("Possible food triggers")
        case .pacing: return Tr.t("Activity pacing")
        case .flareProfile: return Tr.t("How your flares run")
        case .stress: return Tr.t("Stress before flares")
        }
    }

    var icon: String {
        switch self {
        case .illness: return "thermometer.medium"
        case .stiffness: return "figure.arms.open"
        case .weather: return "barometer"
        case .sleep: return "moon.zzz.fill"
        case .medication: return "pills.fill"
        case .safeLoad: return "dumbbell.fill"
        case .diet: return "fork.knife"
        case .pacing: return "figure.walk"
        case .flareProfile: return "waveform.path.ecg"
        case .stress: return "bolt.heart.fill"
        }
    }
}

enum CITone { case info, positive, caution }

enum CIStatus {
    case collecting(have: Int, need: Int, unit: String)
    case finding
    case noPattern
    case info
}

struct CIExperiment {
    let title: String
    let notes: String
}

struct CIItem: Identifiable {
    let id: String
    let kind: CIKind
    var status: CIStatus
    var headline: String
    var detail: String? = nil
    var stat: String? = nil            // "n = 34 nights - partial rho = 0.45 (95% CI ...) - p = 0.008"
    var confidence: String? = nil
    var advice: String? = nil
    var caveat: String? = nil
    var citation: String? = nil
    var discuss = false                // show "Discuss with your clinician"
    var tone: CITone = .info
    var experiment: CIExperiment? = nil
    var spark: [Double]? = nil         // small trend line
    var clinicianLine: String? = nil   // line for the clinician report
    var rank: Double = 1               // lower = more important (q-value or priority)
}

struct CITest {
    let kind: CIKind
    let group: String                  // one winner per group (e.g. per food candidate)
    let p: Double
    let effect: Double
    let minEffect: Double              // |rho| 0.4 or |d| 0.5
    let eligible: Bool                 // expected direction / sanity
    let replicated: Bool?              // nil = too few points to re-check
    /// q-value + whether the pre-registered gates passed. nil = show nothing.
    let build: (_ q: Double, _ passes: Bool) -> CIItem?
}

/// Output of one engine: hypothesis tests (BH-corrected later across all engines),
/// items that are not tests (state checks, descriptive profiles) and the fallback
/// shown when nothing else is.
struct CIPart {
    var tests: [CITest] = []
    var direct: [CIItem] = []
    var fallback: CIItem
}

enum CIFmt {
    static func conf(n: Int, effect: Double, replicated: Bool?) -> String {
        replicated == true ? GymBrainMath.confidenceLabel(n: n, effect: effect) : Tr.t("Early signal")
    }

    static func replicationNote(_ r: Bool?) -> String? {
        r == nil ? Tr.t("Not yet re-checked in a second time window.") : nil
    }

    static func stat(n: Int, label: String, value: Double, ci: ClosedRange<Double>, p: Double, unit: String) -> String {
        Tr.f("n = %1$lld %2$@ - %3$@ = %4$@ (95%% CI %5$@ to %6$@) - p %7$@",
             n, unit, label, ConditionStats.fmt(value), ConditionStats.fmt(ci.lowerBound),
             ConditionStats.fmt(ci.upperBound), ConditionStats.pText(p))
    }

    static var association: String { Tr.t("Association in your own data, not proof of cause.") }
    static var discussLine: String { Tr.t("Discuss with your clinician.") }
}

struct ConditionSnapshot {
    let items: [CIItem]               // grouped by kind order, rank-sorted inside a kind
    let headline: CIItem?             // the single most important finding, if any
    let clinicianLines: [String]
    let testsRun: Int
    let computedAt: Date

    func items(for kind: CIKind) -> [CIItem] { items.filter { $0.kind == kind } }
    var findingCount: Int { items.filter { if case .finding = $0.status { return true }; return false }.count }

    /// The still-collecting analysis closest to being ready.
    var closestToReady: CIItem? {
        items.compactMap { i -> (CIItem, Double)? in
            if case .collecting(let have, let need, _) = i.status, need > 0 { return (i, Double(have) / Double(need)) }
            return nil
        }.max { $0.1 < $1.1 }?.0
    }
}
