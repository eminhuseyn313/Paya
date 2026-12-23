import Foundation

// MARK: - Exercise load logic (pure Foundation, no SwiftUI / SwiftData)
//
// ONE place that answers: "how heavy was that set, really?"
// Everything that adds up weight x reps (phone, watch, charts, PDF, widgets)
// must go through here so the numbers can never disagree again.
//
// Rules (also written in docs/design/17_exercise_logic_audit.md):
//  - Stored weight is ALWAYS kilograms of what the user typed ("entered weight").
//  - Two dumbbells: the number is PER HAND. Real load = 2 x entered.
//  - One dumbbell/kettlebell/handle (goblet squat, swing, one-arm row): load = entered.
//  - Barbell / smith: the number is the TOTAL on the bar (bar + both sides of plates).
//  - Machine / cable: the number is the stack setting. A 2:1 cable pulley halves the load.
//  - Bodyweight moves: load = share of body weight + any added weight.
//  - Assisted moves: load = body weight - assistance (less assistance = harder).
//  - One-sided work: ONE set = both sides. reps = left, repsRight = right.
//    Volume counts both sides. Progression follows the WEAKER side.
//  - Warm-up sets never count in volume, records or progression.

// MARK: Units

enum WeightUnit {
    /// Exact pounds per kilogram (1 lb = 0.45359237 kg by definition).
    static let lbPerKg = 1.0 / 0.45359237

    /// Unit word on screen, in the app language (kq / lb in Azerbaijani).
    static func label(_ useLbs: Bool) -> String { useLbs ? Tr.t("lbs") : Tr.t("kg") }

    static func lb(fromKg kg: Double) -> Double { kg * lbPerKg }
    static func kg(fromLb lb: Double) -> Double { lb / lbPerKg }

    static func display(_ kg: Double, useLbs: Bool) -> Double { useLbs ? lb(fromKg: kg) : kg }
    static func kg(fromDisplay value: Double, useLbs: Bool) -> Double { useLbs ? kg(fromLb: value) : value }

    /// Two decimals, so 134.99997 shows as 135 (never "135.0" or "134.99").
    static func tidy(_ value: Double) -> Double { (value * 100).rounded() / 100 }

    /// "135", "62.5", "22.25". No trailing ".0".
    static func text(_ value: Double) -> String {
        let t = tidy(value)
        if t == t.rounded() { return String(format: "%.0f", t) }
        let one = (t * 10).rounded() / 10
        if abs(t - one) < 0.001 { return String(format: "%.1f", t) }
        return String(format: "%.2f", t)
    }

    static func text(kg: Double, useLbs: Bool) -> String { text(display(kg, useLbs: useLbs)) }

    /// Nearest real jump in the user's unit, returned in kg.
    /// kg users: nearest `kgStep` (2.5 by default). lb users: nearest 5 lb (2.5 lb for light dumbbells).
    static func snappedKg(_ kg: Double, useLbs: Bool, kgStep: Double, lightDumbbell: Bool = false) -> Double {
        guard kg > 0 else { return kg }
        if useLbs {
            let lbValue = lb(fromKg: kg)
            let step = (lightDumbbell && lbValue <= 25) ? 2.5 : 5.0
            return Self.kg(fromLb: (lbValue / step).rounded() * step)
        }
        guard kgStep > 0 else { return kg }
        return (kg / kgStep).rounded() * kgStep
    }

    /// One tap on the weight stepper, in kg.
    static func stepKg(useLbs: Bool, perHand: Bool) -> Double {
        if useLbs { return kg(fromLb: perHand ? 2.0 : 5.0) }
        return perHand ? 1.0 : 2.5
    }
}

// MARK: Equipment and entry style

enum LoadEquipment: String, CaseIterable {
    case barbell, dumbbell, kettlebell, smith, machineStack, plateLoaded, cable, bodyweight, band, other
}

/// What the number the user types actually means.
enum LoadEntry: String {
    case totalOnBar          // bar + plates (barbell, smith, trap bar)
    case perHand             // two dumbbells / two kettlebells: each hand
    case singleImplement     // ONE dumbbell, kettlebell or handle
    case stack               // machine / cable stack setting
    case plates              // plate-loaded machine: plates (+ sled)
    case addedWeight         // vest, belt, dumbbell between the feet
    case assistance          // assisted machine: kg that HELP you
    case none                // reps or time only
}

struct LoadProfile: Equatable {
    var equipment: LoadEquipment = .other
    var entry: LoadEntry = .stack
    /// One limb at a time: both sides are logged inside ONE set.
    var isUnilateral = false
    var isAssisted = false
    /// Share of body weight that actually moves (pull-up 1.0, push-up 0.64 ...).
    var bodyweightFraction = 0.0

    /// True when two separate weights are held at the same time.
    var isPerHand: Bool { entry == .perHand }

    /// A sensible first weight to try for an exercise nobody has logged yet.
    var defaultStartKg: Double {
        switch entry {
        case .none, .addedWeight: return 0
        case .assistance: return 30
        case .perHand: return 8
        case .singleImplement: return equipment == .kettlebell ? 12 : 10
        case .totalOnBar: return 20
        case .plates: return 20
        case .stack: return equipment == .cable ? 10 : 20
        }
    }

    // MARK: Inference from the (English) exercise name

    private static func has(_ n: String, _ words: [String]) -> Bool { words.contains { n.contains($0) } }

    /// One limb, one implement: the number you type is ONE dumbbell / ONE handle.
    static let oneLimbWords = [
        "single-arm", "single arm", "one-arm", "one arm", "single-leg", "single leg", "one-leg", "one leg",
        "one-legged", "unilateral", "concentration", "suitcase", "single-side", "one-sided", "single side",
        "kickback", "pistol", "one arm",
    ]

    /// Leg work done one leg at a time, often holding TWO dumbbells (so the number is per hand).
    static let legSplitWords = [
        "bulgarian", "split squat", "lunge", "step-up", "step up", "step ups", "stepup",
    ]

    static var unilateralWords: [String] { oneLimbWords + legSplitWords }

    /// ONE implement used with both hands, or one implement total.
    static let singleImplementWords = [
        "goblet", "pullover", "swing", "turkish", "halo", "overhead triceps", "overhead tricep",
        "triceps extension", "tricep extension", "french press", "sumo", "hip thrust", "glute bridge",
        "windmill",
    ]

    static let barbellWords = [
        "barbell", "trap bar", "hex bar", "ez bar", "ez-bar", "e-z", "back squat", "front squat",
        "deadlift", "rdl", "overhead press", "military press", "bench press", "good morning",
        "power clean", "bent-over row", "bent over row", "pendlay", "hip thrust", "zercher",
    ]

    static func infer(name: String, libraryEquipment: String? = nil) -> LoadProfile {
        let n = name.lowercased()
        var p = LoadProfile()

        let weightedPrefix = n.hasPrefix("weighted") || n.contains("weighted ")
        p.isAssisted = n.contains("assisted") || n.contains("gravitron")
        p.isUnilateral = has(n, unilateralWords)

        // Time-only moves: nothing to add up.
        if has(n, ["plank", "wall sit", "dead hang", "farmer", "hollow hold", "l-sit"]) {
            p.equipment = .bodyweight; p.entry = .none; return p
        }

        if p.isAssisted {
            p.equipment = .machineStack; p.entry = .assistance; p.bodyweightFraction = 1.0
            return p
        }

        let hasMachineWord = n.contains("machine") || n.contains("pec deck") || n.contains("leg curl")
            || n.contains("leg extension") || n.contains("leg press") || n.contains("hack squat")
        let hasOther = has(n, ["dumbbell", "db ", " db", "kettlebell", "cable", "smith", "barbell"])

        // Bodyweight family (pull-up, dip, push-up ...) unless a machine/cable/dumbbell is named.
        if !hasMachineWord, !n.contains("cable"), !n.contains("dumbbell"), !n.contains("barbell") {
            if has(n, ["pull-up", "pull up", "pullup", "chin-up", "chin up", "chinup", "muscle-up", "muscle up"]) {
                p.equipment = .bodyweight; p.entry = .addedWeight; p.bodyweightFraction = 1.0; return p
            }
            if n.contains("dip") && !n.contains("hip") && !n.contains("skip") {
                p.equipment = .bodyweight; p.entry = .addedWeight; p.bodyweightFraction = 1.0; return p
            }
            if n.contains("push-up") || n.contains("push up") || n.contains("pushup") {
                p.equipment = .bodyweight; p.entry = .addedWeight; p.bodyweightFraction = 0.64; return p
            }
            if n.contains("inverted row") || n.contains("bodyweight row") {
                p.equipment = .bodyweight; p.entry = .addedWeight; p.bodyweightFraction = 0.5; return p
            }
            if has(n, ["sit-up", "situp", "crunch", "leg raise", "knee raise", "dead bug", "mountain climb",
                       "burpee", "jumping", "bodyweight", "body weight", "ab wheel", "nordic", "bird dog",
                       "back extension", "hyperextension"]) && !n.contains("cable") {
                p.equipment = .bodyweight; p.entry = weightedPrefix ? .addedWeight : .none
                p.bodyweightFraction = 0; return p
            }
        }

        if n.contains("band") && !hasOther && !has(n, barbellWords) { p.equipment = .band; p.entry = .none; return p }

        if n.contains("kettlebell") {
            p.equipment = .kettlebell
            let pair = has(n, ["double", "pair", "two kettlebell", "rack"])
            p.entry = (pair && !has(n, oneLimbWords)) ? .perHand : .singleImplement
            return p
        }
        if n.contains("dumbbell") || n.contains("db ") || n.hasSuffix(" db") || n.contains(" db ") {
            p.equipment = .dumbbell
            if has(n, singleImplementWords) || has(n, oneLimbWords) { p.entry = .singleImplement }
            else { p.entry = .perHand }
            return p
        }
        if n.contains("smith") { p.equipment = .smith; p.entry = .totalOnBar; return p }
        if n.contains("cable") || n.contains("pulldown") || n.contains("pushdown") || n.contains("face pull")
            || n.contains("lat pull") {
            p.equipment = .cable; p.entry = .stack; return p
        }
        if has(n, ["leg press", "hack squat", "t-bar", "plate-loaded", "plate loaded", "belt squat",
                   "pendulum", "hammer strength"]) {
            p.equipment = .plateLoaded; p.entry = .plates; return p
        }
        if hasMachineWord { p.equipment = .machineStack; p.entry = .stack; return p }
        if has(n, barbellWords) { p.equipment = .barbell; p.entry = .totalOnBar; return p }

        // The exercise library knows the equipment even when the name does not say it.
        if let lib = libraryEquipment?.lowercased() {
            switch lib {
            case "barbell", "e-z curl bar":
                p.equipment = .barbell; p.entry = .totalOnBar; return p
            case "dumbbell":
                p.equipment = .dumbbell
                p.entry = (has(n, singleImplementWords) || has(n, oneLimbWords)) ? .singleImplement : .perHand
                return p
            case "kettlebells":
                p.equipment = .kettlebell; p.entry = .singleImplement; return p
            case "cable":
                p.equipment = .cable; p.entry = .stack; return p
            case "machine":
                p.equipment = .machineStack; p.entry = .stack; return p
            case "bands":
                p.equipment = .band; p.entry = .none; return p
            case "body only":
                p.equipment = .bodyweight; p.entry = .none; return p
            default: break
            }
        }

        // Unknown equipment: the safest reading is "a number on a stack".
        p.equipment = .other; p.entry = .stack
        return p
    }
}

// MARK: Sides

enum BodySide: String {
    case left, right
    var other: BodySide { self == .left ? .right : .left }
    var short: String { self == .left ? "L" : "R" }
}

/// How a one-sided set moves: first side, quick switch, second side, THEN the full rest.
enum UnilateralFlow {
    /// Which side is being worked right now. `done` = sides already logged (0, 1 or 2).
    static func current(first: BodySide, done: Int) -> BodySide? {
        switch done {
        case 0: return first
        case 1: return first.other
        default: return nil
        }
    }

    /// The side that comes after the one being worked (nil after the second side).
    static func next(first: BodySide, done: Int) -> BodySide? {
        done == 0 ? first.other : nil
    }

    /// Full rest only after BOTH sides. Between the sides: no timer, just switch.
    static func needsFullRest(doneAfterLogging done: Int) -> Bool { done >= 2 }

    /// Reps that drive "did you hit the target" and progression: the weaker side.
    static func progressionReps(left: Int, right: Int) -> Int {
        right > 0 ? min(left, right) : left
    }

    /// Total reps in the set, both sides.
    static func totalReps(left: Int, right: Int) -> Int { left + max(0, right) }

    /// "6 + 6" or "8 L + 7 R"; plain "6" when only one value exists.
    static func repsText(left: Int, right: Int) -> String {
        guard right > 0 else { return "\(left)" }
        return left == right ? "\(left) + \(right)" : "\(left) L + \(right) R"
    }
}

// MARK: Load maths

enum LoadMath {

    /// Epley, reps 2...12 (above that the formula drifts, so reps are capped).
    /// One rep IS the max (Epley would add 3% to a single, which is wrong).
    static func e1RM(weight: Double, reps: Int) -> Double {
        guard weight > 0, reps > 0 else { return 0 }
        if reps == 1 { return weight }
        return weight * (1 + Double(min(reps, 12)) / 30.0)
    }

    /// Kilograms that move on every rep (what the muscles actually lift).
    /// - entered: the number the user typed, in kg.
    /// - bodyKg: body weight when the set was logged (0 = unknown).
    /// - cableFactor: 1 for a 1:1 pulley, 0.5 for a 2:1 pulley.
    static func loadPerRepKg(entered: Double, profile: LoadProfile, bodyKg: Double, cableFactor: Double = 1) -> Double {
        let e = max(0, entered)
        if profile.isAssisted {
            guard bodyKg > 0 else { return 0 }
            return max(0, bodyKg - e)
        }
        switch profile.entry {
        case .perHand: return e * 2
        case .addedWeight:
            return profile.bodyweightFraction * max(0, bodyKg) + e
        case .none: return profile.bodyweightFraction * max(0, bodyKg)
        case .stack:
            return profile.equipment == .cable ? e * (cableFactor > 0 ? cableFactor : 1) : e
        default: return e
        }
    }

    /// Total reps in the set. One-sided sets add both sides.
    static func totalReps(reps: Int, repsRight: Int) -> Int { max(0, reps) + max(0, repsRight) }

    /// Tonnage of ONE set. Warm-ups give 0.
    static func volumeKg(entered: Double, reps: Int, repsRight: Int, isWarmUp: Bool,
                         profile: LoadProfile, bodyKg: Double, cableFactor: Double = 1) -> Double {
        guard !isWarmUp else { return 0 }
        let load = loadPerRepKg(entered: entered, profile: profile, bodyKg: bodyKg, cableFactor: cableFactor)
        return load * Double(totalReps(reps: reps, repsRight: repsRight))
    }

    /// Estimated one-rep max for records and strength cards.
    /// Per-hand lifts are compared per hand (50s stay 50s). Assisted and bodyweight lifts use real load.
    /// One-sided sets use the weaker side. Returns 0 when it cannot be known.
    static func e1RMKg(entered: Double, reps: Int, repsRight: Int, isWarmUp: Bool,
                       profile: LoadProfile, bodyKg: Double) -> Double {
        guard !isWarmUp, reps > 0 else { return 0 }
        let repsForRM = profile.isUnilateral || repsRight > 0
            ? UnilateralFlow.progressionReps(left: reps, right: repsRight) : reps
        let w: Double
        if profile.isAssisted || profile.entry == .addedWeight {
            w = loadPerRepKg(entered: entered, profile: profile, bodyKg: bodyKg)
        } else if profile.entry == .none {
            return 0
        } else {
            w = max(0, entered)
        }
        return e1RM(weight: w, reps: repsForRM)
    }

    /// Did this set beat last time's top set? Assisted lifts: less help (or the same help for more reps).
    /// Everything else: a higher estimated one-rep max.
    static func isPR(weight: Double, reps: Int, prevWeight: Double, prevReps: Int, assisted: Bool) -> Bool {
        guard weight > 0, prevWeight > 0, reps > 0 else { return false }
        if assisted {
            if weight < prevWeight - 0.001 { return true }
            return abs(weight - prevWeight) <= 0.001 && reps > prevReps
        }
        return e1RM(weight: weight, reps: reps) > e1RM(weight: prevWeight, reps: max(1, prevReps)) + 0.01
    }

    /// Is `candidate` better than `best`? Assisted lifts: LESS help is better.
    static func isBetterWeight(_ candidate: Double, than best: Double, assisted: Bool) -> Bool {
        assisted ? candidate < best : candidate > best
    }
}

// MARK: Plates

enum PlateMath {
    static let standardPlatesKg: [Double] = [25, 20, 15, 10, 5, 2.5, 1.25]
    static let standardPlatesLb: [Double] = [45, 35, 25, 10, 5, 2.5]
    static let barLb = 45.0

    struct Breakdown: Equatable {
        var perSide: [Double]
        var achieved: Double      // same unit as the input
        var missing: Double       // total still missing (0 when exact)
    }

    /// Plates for ONE side, largest first. All numbers are in ONE unit (kg or lb).
    static func breakdown(total: Double, bar: Double, plates: [Double]) -> Breakdown {
        guard total > bar else { return Breakdown(perSide: [], achieved: bar, missing: max(0, total - bar)) }
        var left = (total - bar) / 2
        var out: [Double] = []
        for plate in plates.sorted(by: >) where plate > 0 {
            while left + 0.001 >= plate {
                out.append(plate)
                left -= plate
            }
        }
        let achieved = bar + out.reduce(0, +) * 2
        return Breakdown(perSide: out, achieved: achieved, missing: max(0, total - achieved))
    }

    /// Total on the bar when the user counts only the plates on ONE side.
    static func total(platesPerSide: Double, bar: Double) -> Double { bar + 2 * max(0, platesPerSide) }

    /// The plates-per-side number for a given total (never below 0).
    static func platesPerSide(total: Double, bar: Double) -> Double { max(0, (total - bar) / 2) }
}

// MARK: Cable pulley

enum CablePulley: Int {
    case oneToOne = 1
    case twoToOne = 2
    var factor: Double { self == .oneToOne ? 1.0 : 0.5 }
}
