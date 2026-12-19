import Foundation

// MARK: - Coaching comments (pure logic, Foundation only, no UI)
//
// Plain-language feedback built ONLY from what the user logged (weight, reps, optional RPE),
// their previous session and their personal bests. Nothing here needs a watch; watch data is
// merged in by the caller as a ready-made string.
//
// Sources, kept honest:
//   - RPE <-> reps in reserve (RIR): Zourdos et al. 2016 (RIR-based RPE scale: RPE 10 = 0 reps
//     left, RPE 9 = 1, RPE 8 = 2 ... RPE 6 = 4). Helms et al. 2016 describe using RPE/RIR to
//     adjust load.
//   - Estimated 1RM: Epley formula, w * (1 + reps / 30), used only for 1...12 reps.
//   - Everything else is a labelled coaching heuristic, NOT research-derived thresholds:
//     double progression (add load once every set reaches the top of the rep range),
//     "rep drop > 25% between sets = noticeable fatigue", "reps halve = stop and reassess".
//   - No form or technique claims, and nothing here is medical advice.

enum CoachLevel: String, CaseIterable {
    case beginner, standard, detailed
}

enum CoachSettings {
    static let enabledKey = "paya_coach_comments_enabled"
    static let levelKey = "paya_coach_level"

    /// Default ON: works from logged data alone.
    static var isEnabled: Bool {
        get { (UserDefaults.standard.object(forKey: enabledKey) as? Bool) ?? true }
        set { UserDefaults.standard.set(newValue, forKey: enabledKey) }
    }
    static var level: CoachLevel {
        get { CoachLevel(rawValue: UserDefaults.standard.string(forKey: levelKey) ?? "") ?? .standard }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: levelKey) }
    }
}

enum CoachFeedbackEngine {

    enum Tone: String, Codable { case positive, neutral, caution }

    enum Kind: String, Codable {
        case pain, collapse, personalBest, effortMax, effortEasy, firstTime, doubleProgression
        case dropOff, moreThanLast, lessThanLast, sameAsLast, aboveRange, inRange, belowRange, plain
    }

    enum Measure { case weighted, bodyweight, timed }

    struct SetPoint: Codable, Equatable {
        var weightKg: Double
        var reps: Int      // seconds for timed holds
    }

    // MARK: Per-set comment

    struct Input {
        var weightKg: Double
        var reps: Int
        var rpe: Int = 0                 // 0 = not logged
        var isWarmup = false
        var measure: Measure = .weighted
        var repMin: Int
        var repMax: Int
        var setNumber: Int               // 1-based among working sets
        var totalSets: Int
        var priorSets: [SetPoint] = []   // earlier completed working sets today, in order
        var previousSets: [SetPoint] = []// last session's working sets, in order
        var bestE1RM: Double = 0         // all-time before today (0 = none)
        var bestReps: Int = 0            // all-time best reps / seconds before today (bodyweight, timed)
        var hasHistory = false
        var nextSetWeightKg: Double? = nil
        var incrementKg: Double = 2.5
        var isAssisted = false
        var painFlag = false
        var useLbs = false
        var level: CoachLevel = .standard
        /// Watch effort read, already translated ("Easier than rated"). Replaces the action so the
        /// user sees ONE line, not a coach line plus a competing chip.
        var watchNote: String? = nil
    }

    struct Comment: Equatable {
        var kind: Kind
        var tone: Tone
        var headline: String
        var action: String?
        /// Source / heuristic label (+ e1RM) shown only at the Detailed level.
        var detail: String?
        /// Higher = more worth keeping in the session's "Coach notes".
        var importance: Int
        /// One line for the dock: headline + action, action dropped if it would pass `maxChars`.
        var text: String
    }

    static let maxChars = 90

    /// A few words for the wrist (the watch UI is English). Nil = say nothing.
    static func watchLine(_ kind: Kind) -> String? {
        switch kind {
        case .pain: return Tr.t("Pain? Stop.")
        case .collapse, .effortMax, .dropOff: return Tr.t("Tough set. Rest longer.")
        case .personalBest: return Tr.t("New best!")
        case .effortEasy, .aboveRange, .doubleProgression: return Tr.t("Strong. Add weight?")
        case .firstTime: return Tr.t("First time. Start light.")
        case .moreThanLast: return Tr.t("Better than last time")
        case .sameAsLast: return Tr.t("Same as last time")
        case .lessThanLast, .belowRange: return Tr.t("Under target. That's okay.")
        case .inRange: return Tr.t("On target")
        case .plain: return nil
        }
    }

    /// One shared formula (a single rep IS the max; reps above 12 are capped). See LoadMath.
    static func epley(_ w: Double, _ r: Int) -> Double { LoadMath.e1RM(weight: w, reps: r) }

    /// "135", "62.5", "22.25". Never "135.0" (a pound value that went through kilograms and back).
    static func num(_ v: Double) -> String { WeightUnit.text(v) }

    static func weightText(_ kg: Double, useLbs: Bool) -> String {
        useLbs ? "\(num(kg * WeightUnit.lbPerKg)) \(Tr.t("lbs"))" : "\(num(kg)) \(Tr.t("kg"))"
    }

    static func compose(_ headline: String, _ action: String?) -> String {
        guard let action, !action.isEmpty else { return headline }
        let joined = headline + " " + action
        return joined.count <= maxChars ? joined : headline
    }

    static func comment(_ i: Input) -> Comment? {
        guard !i.isWarmup, i.reps > 0 else { return nil }
        let isLast = i.setNumber >= i.totalSets
        let w = { (kg: Double) in weightText(kg, useLbs: i.useLbs) }
        let prev = i.priorSets.last
        let lastSame: SetPoint? = (i.setNumber >= 1 && i.previousSets.indices.contains(i.setNumber - 1))
            ? i.previousSets[i.setNumber - 1] : nil
        let range = i.repMin == i.repMax ? "\(i.repMin)" : "\(i.repMin)–\(i.repMax)"

        func value(_ s: SetPoint) -> String {
            switch i.measure {
            case .weighted: return "\(s.reps) × \(w(s.weightKg))"
            case .bodyweight: return Tr.f("%d reps", s.reps)
            case .timed: return Tr.f("%d s", s.reps)
            }
        }
        let cur = SetPoint(weightKg: i.weightKg, reps: i.reps)
        let up = i.isAssisted ? max(0, i.weightKg - i.incrementKg) : i.weightKg + i.incrementKg
        let keepW = i.nextSetWeightKg ?? i.weightKg

        // The default "what to do next set" action. Nil on the last set (the exercise summary
        // carries "Next time").
        func defaultAction() -> String? {
            guard !isLast else { return nil }
            switch i.measure {
            case .weighted:
                if i.reps > i.repMax { return Tr.f("Next set: %@.", w(up)) }
                if i.reps < i.repMin { return Tr.f("Next set: keep %@, aim for %d.", w(i.weightKg), i.repMin) }
                return Tr.f("Next set: keep %@.", w(keepW))
            case .bodyweight:
                return i.reps < i.repMin ? Tr.f("Next set: aim for %d reps.", i.repMin) : nil
            case .timed:
                return nil
            }
        }

        func detail(_ source: String?, e1rm: Bool = true) -> String? {
            guard i.level == .detailed else { return nil }
            var parts: [String] = []
            if let source { parts.append(source) }
            if e1rm, i.measure == .weighted, i.weightKg > 0, (1...12).contains(i.reps) {
                parts.append(Tr.f("Est. 1RM %@ (Epley).", w(epley(i.weightKg, i.reps))))
            }
            if i.rpe > 0 { parts.append(Tr.f("RPE %d = about %d reps left.", i.rpe, max(0, 10 - i.rpe))) }
            return parts.isEmpty ? nil : parts.joined(separator: " ")
        }

        func make(_ kind: Kind, _ tone: Tone, _ headline: String, _ action: String?, _ importance: Int,
                  source: String? = nil, e1rm: Bool = true) -> Comment {
            // The watch effort read has its own chip on the set; gluing it onto this
            // sentence read as gibberish ("Same as last time. Watch: count mismatch").
            let act = action
            return Comment(kind: kind, tone: tone, headline: headline, action: act,
                           detail: detail(source, e1rm: e1rm), importance: importance,
                           text: compose(headline, act))
        }

        // 1. Safety first (never medical advice).
        if i.painFlag {
            return make(.pain, .caution, Tr.t("You noted pain. Stop if it continues."),
                        Tr.t("Ask a professional if it persists."), 10, e1rm: false)
        }
        if i.measure != .timed, let p = prev, i.weightKg >= p.weightKg - 0.001, p.reps >= 4,
           Double(i.reps) <= 0.5 * Double(p.reps) {
            return make(.collapse, .caution, Tr.f("Reps fell from %d to %d.", p.reps, i.reps),
                        Tr.t("Rest longer or lower the weight. Stop if it hurts."), 9,
                        source: Tr.t("Heuristic: reps halving between sets means the load or rest needs a rethink."))
        }
        if i.measure != .timed, i.repMin >= 4, i.reps * 2 <= i.repMin, prev == nil {
            return make(.collapse, .caution, Tr.f("Only %d reps, far under the %@ range.", i.reps, range),
                        isLast ? nil : Tr.f("Next set: try %@.", w(max(0, i.weightKg - i.incrementKg))), 8,
                        source: Tr.t("Heuristic: the weight may be too heavy for today."))
        }

        // 2. Personal best (Epley e1RM for weighted work; best reps / hold otherwise).
        switch i.measure {
        case .weighted:
            if i.hasHistory, i.bestE1RM > 0, i.weightKg > 0, (1...12).contains(i.reps) {
                let e1 = epley(i.weightKg, i.reps)
                let sessionBest = i.priorSets.filter { $0.weightKg > 0 && (1...12).contains($0.reps) }
                    .map { epley($0.weightKg, $0.reps) }.max() ?? 0
                if e1 > max(i.bestE1RM, sessionBest) + 0.01 {
                    let head = i.level == .beginner
                        ? Tr.f("New personal best: %@!", value(cur))
                        : Tr.f("New personal best: %@ (est. 1RM %@).", value(cur), w(e1))
                    return make(.personalBest, .positive, head, defaultAction(), 8,
                                source: Tr.t("Estimated 1RM uses the Epley formula."), e1rm: false)
                }
            }
        case .bodyweight, .timed:
            let sessionBest = i.priorSets.map(\.reps).max() ?? 0
            if i.hasHistory, i.bestReps > 0, i.reps > max(i.bestReps, sessionBest) {
                let head = i.measure == .timed
                    ? Tr.f("New best hold: %d s (before: %d).", i.reps, i.bestReps)
                    : Tr.f("New best: %d reps (before: %d).", i.reps, i.bestReps)
                return make(.personalBest, .positive, head, defaultAction(), 8, e1rm: false)
            }
        }

        // 3. Effort (Zourdos 2016 RIR scale), only when the user rated the set.
        if i.rpe >= 10 {
            return make(.effortMax, .caution, Tr.t("RPE 10: nothing left in reserve."),
                        isLast ? nil : Tr.t("Keep the weight and rest longer."), 7,
                        source: Tr.t("RPE 10 = 0 reps in reserve (Zourdos 2016)."))
        }
        if (1...6).contains(i.rpe), i.measure != .timed, i.reps >= i.repMin {
            return make(.effortEasy, .positive, Tr.t("That felt easy: 4 or more reps left."),
                        isLast ? nil : (i.measure == .weighted ? Tr.f("Next set: %@.", w(up)) : nil), 6,
                        source: Tr.t("RPE 6 or lower = 4+ reps in reserve (Zourdos 2016)."))
        }

        // 4. First time with this exercise.
        if !i.hasHistory, i.previousSets.isEmpty, i.setNumber == 1 {
            return make(.firstTime, .neutral, Tr.t("First time here: start light and note how it feels."),
                        isLast || i.measure != .weighted ? nil : Tr.t("Add weight only if it felt easy."), 5,
                        e1rm: false)
        }

        // 5. Double progression: top of the range on every set -> add load.
        if isLast, i.measure != .timed, i.repMax > 0,
           (i.priorSets + [cur]).allSatisfy({ $0.reps >= i.repMax }) {
            let act = i.measure == .weighted
                ? Tr.f("Next time: %@.", w(up))
                : Tr.t("Next time: try a harder variation.")
            return make(.doubleProgression, .positive, Tr.f("Top of the range (%d) on every set.", i.repMax), act, 7,
                        source: Tr.t("Double progression: reach the top of the range on all sets, then add load (coaching heuristic)."))
        }

        // 6. Fatigue between sets (heuristic).
        if i.measure != .timed, let p = prev, p.reps >= 4, i.weightKg >= p.weightKg - 0.001,
           Double(p.reps - i.reps) / Double(p.reps) > 0.25 {
            let pct = Int((Double(p.reps - i.reps) / Double(p.reps) * 100).rounded())
            return make(.dropOff, .neutral, Tr.f("Reps fell from %d to %d (−%d%%).", p.reps, i.reps, pct),
                        isLast ? nil : Tr.t("Rest 30 s longer before the next set."), 5,
                        source: Tr.t("Heuristic: a drop of more than 25% between sets is noticeable fatigue."))
        }

        // 7. Against last session, same set.
        if let l = lastSame {
            let diffW = i.weightKg - l.weightKg
            let better = i.isAssisted ? diffW < -0.001 : diffW > 0.001
            let worse = i.isAssisted ? diffW > 0.001 : diffW < -0.001
            if i.measure == .weighted, better {
                let head = i.isAssisted
                    ? Tr.f("%@: %@ less assistance than last time.", value(cur), w(abs(diffW)))
                    : Tr.f("%@: %@ more than last time.", value(cur), w(abs(diffW)))
                return make(.moreThanLast, .positive, head, defaultAction(), 6,
                            source: Tr.t("Compared with the same set last session."))
            }
            if i.measure == .weighted, worse {
                return make(.lessThanLast, .neutral, Tr.f("%@: lighter than last time. Fine on an off day.", value(cur)),
                            defaultAction(), 3, source: Tr.t("Compared with the same set last session."))
            }
            let diffR = i.reps - l.reps
            if diffR > 0 {
                let head = i.measure == .timed
                    ? Tr.f("%@: %d s longer than last time.", value(cur), diffR)
                    : Tr.f("%@: %d more than last time.", value(cur), diffR)
                return make(.moreThanLast, .positive, head, defaultAction(), 6,
                            source: Tr.t("Compared with the same set last session."))
            }
            if diffR < 0 {
                return make(.lessThanLast, .neutral, Tr.f("%@: %d fewer than last time. Normal swings.", value(cur), -diffR),
                            defaultAction(), 3, source: Tr.t("Compared with the same set last session."))
            }
            return make(.sameAsLast, .neutral, Tr.f("%@: same as last time. Steady.", value(cur)),
                        defaultAction(), 2, source: Tr.t("Compared with the same set last session."))
        }

        // 8. Against the plan's rep range (reps only; timed holds have no range).
        if i.measure == .timed {
            return make(.plain, .neutral, Tr.f("Held %d s. Note it, then try to beat it next time.", i.reps), nil, 2,
                        e1rm: false)
        }
        if i.reps > i.repMax {
            return make(.aboveRange, .positive, Tr.f("%@: above the %@ range.", value(cur), range), defaultAction(), 4,
                        source: Tr.t("Rep range comes from your plan."))
        }
        if i.reps < i.repMin {
            return make(.belowRange, .neutral, Tr.f("%@: under the %@ range. That's okay.", value(cur), range),
                        defaultAction(), 3, source: Tr.t("Rep range comes from your plan."))
        }
        return make(.inRange, .positive, Tr.f("%@: right in the %@ range.", value(cur), range), defaultAction(), 3,
                    source: Tr.t("Rep range comes from your plan."))
    }

    // MARK: Exercise summary

    struct SummaryInput {
        var exerciseName: String
        var sets: [SetPoint]             // working sets logged today
        var previousSets: [SetPoint]     // last session's working sets
        var bestE1RMBefore: Double = 0   // all-time best before today (includes last session)
        var bestRepsBefore: Int = 0
        var repMin: Int
        var repMax: Int
        var measure: Measure = .weighted
        var isAssisted = false
        var volumeMultiplier = 1.0
        var incrementKg = 2.5
        /// From the app's own progression rule (`TrainViewModel.nextTimeProgression`).
        var nextWeightKg: Double? = nil
        var allHitTop = false
        var useLbs = false
        var level: CoachLevel = .standard
    }

    struct Summary: Equatable {
        var exerciseId: String = ""
        var exerciseName: String
        var setsLine: String
        var volumeLine: String?
        var bestLine: String?
        var verdict: String
        var tone: Tone
        var nextTime: String?
        var importance: Int
    }

    static func summary(_ s: SummaryInput) -> Summary? {
        let sets = s.sets.filter { $0.reps > 0 }
        guard !sets.isEmpty else { return nil }
        let w = { (kg: Double) in weightText(kg, useLbs: s.useLbs) }

        // "30 kg × 12 / 12 / 10"
        let reps = sets.map { String($0.reps) }.joined(separator: " / ")
        let setsLine: String
        switch s.measure {
        case .weighted:
            let weights = Set(sets.map { (($0.weightKg * 100).rounded()) })
            setsLine = weights.count == 1
                ? "\(w(sets[0].weightKg)) × \(reps)"
                : sets.map { "\(w($0.weightKg)) × \($0.reps)" }.joined(separator: ", ")   // "40 kg × 7": weight first, as everywhere else
        case .bodyweight: setsLine = Tr.f("%@ reps", reps)
        case .timed: setsLine = Tr.f("%@ s", reps)
        }

        func volume(_ p: [SetPoint]) -> Double { p.reduce(0) { $0 + $1.weightKg * s.volumeMultiplier * Double($1.reps) } }
        let vol = volume(sets), prevVol = volume(s.previousSets)
        var volumeLine: String?
        var volPct: Double?
        if s.measure == .weighted, vol > 0 {
            let shown = s.useLbs ? vol * WeightUnit.lbPerKg : vol
            let volText = "\(Int(shown.rounded())) \(Tr.t(s.useLbs ? "lbs" : "kg"))"
            if prevVol > 0 {
                let pct = (vol - prevVol) / prevVol * 100
                volPct = pct
                volumeLine = Tr.f("Volume %@ (%@ vs last time)", volText, String(format: "%+d%%", Int(pct.rounded())))
            } else {
                volumeLine = Tr.f("Volume %@", volText)
            }
        }

        // Best set today vs best ever before today.
        var bestLine: String?
        var isPR = false
        switch s.measure {
        case .weighted:
            let eligible = sets.filter { $0.weightKg > 0 && (1...15).contains($0.reps) }
            if let top = eligible.map({ epley($0.weightKg, $0.reps) }).max() {
                if s.bestE1RMBefore > 0 {
                    isPR = top > s.bestE1RMBefore + 0.01
                    bestLine = Tr.f("Best set: est. 1RM %@ (before: %@)", w(top), w(s.bestE1RMBefore))
                } else {
                    bestLine = Tr.f("Best set: est. 1RM %@", w(top))
                }
            } else if sets.contains(where: { $0.weightKg > 0 }) {
                // Never leave the line blank without a reason.
                bestLine = Tr.t("1RM estimate: needs a set of 15 reps or fewer")
            }
        case .bodyweight, .timed:
            if let top = sets.map(\.reps).max() {
                if s.bestRepsBefore > 0 {
                    isPR = top > s.bestRepsBefore
                    bestLine = s.measure == .timed
                        ? Tr.f("Best hold: %d s (before: %d)", top, s.bestRepsBefore)
                        : Tr.f("Best set: %d reps (before: %d)", top, s.bestRepsBefore)
                } else {
                    bestLine = s.measure == .timed ? Tr.f("Best hold: %d s", top) : Tr.f("Best set: %d reps", top)
                }
            }
        }

        // Verdict: one sentence.
        let topW = sets.map(\.weightKg).max() ?? 0
        let prevTopW = s.previousSets.map(\.weightKg).max() ?? 0
        // A recorded best from before counts as "has history" even when the per-set list is empty.
        let hasPrev = !s.previousSets.isEmpty || s.bestE1RMBefore > 0 || s.bestRepsBefore > 0
        let repsAtTop = sets.filter { $0.weightKg >= topW - 0.001 }.map(\.reps).reduce(0, +)
        let prevRepsAtTop = s.previousSets.filter { $0.weightKg >= prevTopW - 0.001 }.map(\.reps).reduce(0, +)
        var verdict: String
        var tone = Tone.neutral
        var importance = 2
        if isPR && hasPrev {
            verdict = Tr.t("New personal best on your top set."); tone = .positive; importance = 9
        } else if s.measure == .weighted, hasPrev, !s.isAssisted, topW > prevTopW + 0.001 {
            verdict = Tr.f("Stronger than last time: +%@ on the top set.", w(topW - prevTopW)); tone = .positive; importance = 8
        } else if s.measure == .weighted, hasPrev, s.isAssisted, topW < prevTopW - 0.001 {
            verdict = Tr.f("Stronger than last time: %@ less assistance.", w(prevTopW - topW)); tone = .positive; importance = 8
        } else if hasPrev, abs(topW - prevTopW) < 0.001, repsAtTop > prevRepsAtTop {
            verdict = Tr.t("Same load, more reps than last time."); tone = .positive; importance = 7
        } else if let p = volPct, p >= 5 {
            verdict = Tr.t("More total work than last time."); tone = .positive; importance = 5
        } else if let p = volPct, p <= -15 {
            verdict = Tr.t("A lighter day than last time. That is fine."); importance = 3
        } else if hasPrev {
            verdict = Tr.t("Steady: matches last time."); importance = 2
        } else {
            verdict = Tr.t("First log of this exercise: now you have a baseline."); importance = 4
        }

        // Next time: from the app's own progression (never a second source of truth).
        var nextTime: String?
        switch s.measure {
        case .weighted:
            if let n = s.nextWeightKg, !s.isAssisted, n > topW + 0.001 {
                nextTime = Tr.f("Next time: %@ (+%@). You reached the top of the range on every set.", w(n), w(n - topW))
            } else if let n = s.nextWeightKg, s.isAssisted, n < topW - 0.001 {
                nextTime = Tr.f("Next time: %@ assistance (−%@).", w(n), w(topW - n))
            } else {
                nextTime = Tr.f("Next time: keep %@ and aim for %d reps on every set.", w(topW), s.repMax)
            }
        case .bodyweight:
            nextTime = s.allHitTop ? Tr.t("Next time: add reps or try a harder variation.")
                                   : Tr.f("Next time: aim for %d reps on every set.", s.repMax)
        case .timed:
            nextTime = Tr.t("Next time: try to hold a little longer.")
        }

        return Summary(exerciseName: s.exerciseName, setsLine: setsLine, volumeLine: volumeLine,
                       bestLine: bestLine, verdict: verdict, tone: tone, nextTime: nextTime, importance: importance)
    }
}

// MARK: - Coach notes for the finished session

struct CoachNoteLine: Codable, Equatable {
    var text: String
    var tone: String        // CoachFeedbackEngine.Tone raw value
}

struct CoachExerciseNotes: Codable, Equatable {
    var exercise: String
    var lines: [CoachNoteLine]
}

enum CoachNotesStore {
    private static let key = "paya_coach_notes_v1"
    private static let orderKey = "paya_coach_notes_order_v1"

    static func save(sessionId: UUID, notes: [CoachExerciseNotes]) {
        guard !notes.isEmpty, let data = try? JSONEncoder().encode(notes) else { return }
        let d = UserDefaults.standard
        var all = d.dictionary(forKey: key) as? [String: Data] ?? [:]
        var order = d.stringArray(forKey: orderKey) ?? []
        all[sessionId.uuidString] = data
        order.removeAll { $0 == sessionId.uuidString }
        order.append(sessionId.uuidString)
        while order.count > 30 { all[order.removeFirst()] = nil }
        d.set(all, forKey: key)
        d.set(order, forKey: orderKey)
    }

    static func load(sessionId: UUID) -> [CoachExerciseNotes] {
        guard let all = UserDefaults.standard.dictionary(forKey: key) as? [String: Data],
              let data = all[sessionId.uuidString],
              let notes = try? JSONDecoder().decode([CoachExerciseNotes].self, from: data) else { return [] }
        return notes
    }

    /// Top 3 most important lines per exercise (set comments + summary verdict + next time).
    static func build(comments: [(exercise: String, comment: CoachFeedbackEngine.Comment)],
                      summaries: [CoachFeedbackEngine.Summary]) -> [CoachExerciseNotes] {
        var byExercise: [String: [(Int, CoachNoteLine)]] = [:]
        var order: [String] = []
        func add(_ ex: String, _ imp: Int, _ text: String, _ tone: CoachFeedbackEngine.Tone) {
            if byExercise[ex] == nil { order.append(ex) }
            if byExercise[ex]?.contains(where: { $0.1.text == text }) == true { return }
            byExercise[ex, default: []].append((imp, CoachNoteLine(text: text, tone: tone.rawValue)))
        }
        for c in comments { add(c.exercise, c.comment.importance, c.comment.text, c.comment.tone) }
        for s in summaries {
            add(s.exerciseName, s.importance, s.verdict, s.tone)
            if let n = s.nextTime { add(s.exerciseName, 3, n, .neutral) }
        }
        return order.compactMap { ex in
            let top = (byExercise[ex] ?? []).enumerated()
                .sorted { ($0.element.0, -$0.offset) > ($1.element.0, -$1.offset) }
                .prefix(3).map { $0.element.1 }
            return top.isEmpty ? nil : CoachExerciseNotes(exercise: ex, lines: Array(top))
        }
    }
}
