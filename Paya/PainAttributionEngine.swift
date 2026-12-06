import Foundation
import SwiftData

// MARK: - Exercise-level pain attribution
//
// Which exercise tends to be followed by pain in a given body region?
//
// Data-model check (done before writing this): the app DOES distinguish soreness
// from pain. SorenessRegionLog entries carry a SorenessKind - `.doms` (expected
// post-training soreness) vs `.flare` (joint / chronic-condition pain). Only `.flare`
// entries are used here; DOMS is ignored on purpose. Pain is also read from
// SymptomLog tags (shoulder_pain, knee_pain, wrist_pain, hip_pain ...) and from
// DailyCheckIn.symptomTags (same vocabulary). HealthLog.jointPainLevel has no region
// so it is not used.
//
// Limitations the UI states: there is no left/right side and no per-exercise pain
// field, so attribution is by timing only; a "flare" log is not guaranteed to be
// training related.
//
// Method (hit-rate, not a statistical test - sample sizes here are small):
//  - Exposure: a completed session containing a lift that loads region R. Region
//    loading is a heuristic: InjuryArea.riskyKeywords on the exercise name plus the
//    logged muscle group (see `regions(forExercise:muscle:)`).
//  - Hit: pain in R logged 12-48 h after the session started.
//  - Exposures are dropped when pain in R was already logged in the 24 h before the
//    session (it cannot be attributed to that session).
//  - Control: sessions that loaded R through OTHER lifts but not this one. The lift is
//    only flagged when its hit-rate beats the control hit-rate by >= 25 points (or
//    when there is no usable control - then it is labelled low confidence).
//  - Co-lifts: if another lift hitting R shared >= 80% of the exposures, the card
//    says the two cannot be separated.
//  - Needs >= 4 clean exposures and a hit-rate >= 50%.
//  Thresholds are heuristics chosen to be conservative, not published constants.
//
// The "pain must settle by next morning" rule is the pain-monitoring model used in
// tendon/overuse rehab (Thomee 1997 JOSPT; Silbernagel 2007 Am J Sports Med - citation
// details from memory, unverified): mild pain (<= ~3-5/10) during training is acceptable
// only if it has settled by the next morning.

enum PainAttributionEngine {

    static let minExposures = 4
    static let minHitRate = 0.5
    static let minContrast = 0.25
    static let windowStartHours = 12.0
    static let windowEndHours = 48.0
    static let preExistingHours = 24.0

    enum Region: String, CaseIterable {
        case shoulder, elbow, wrist, hip, knee, lowerBack, chest, hamstrings, calves, abs

        var label: String {
            switch self {
            case .shoulder: return Tr.t("shoulder")
            case .elbow: return Tr.t("elbow")
            case .wrist: return Tr.t("wrist")
            case .hip: return Tr.t("hip")
            case .knee: return Tr.t("knee")
            case .lowerBack: return Tr.t("back")
            case .chest: return Tr.t("chest")
            case .hamstrings: return Tr.t("hamstring")
            case .calves: return Tr.t("calf")
            case .abs: return Tr.t("abdominal")
            }
        }

        var injuryArea: InjuryArea? {
            switch self {
            case .shoulder: return .shoulder
            case .elbow: return .elbow
            case .wrist: return .wrist
            case .hip: return .hip
            case .knee: return .knee
            case .lowerBack: return .lowerBack
            default: return nil
            }
        }
    }

    // Plain inputs (testable)
    struct LiftInput { let name: String; let regions: Set<Region> }
    struct SessionInput { let id: UUID; let start: Date; let lifts: [LiftInput] }
    struct PainEvent { let region: Region; let time: Date }

    struct Finding: Identifiable {
        var id: String { exercise + region.rawValue }
        let exercise: String
        let region: Region
        let exposures: Int
        let hits: Int
        let controlSessions: Int
        let controlHits: Int
        let coLift: String?              // another lift that shared most exposures
        let substitute: String?
        let confidence: String
        let message: String
        var hitRate: Double { exposures == 0 ? 0 : Double(hits) / Double(exposures) }
    }

    enum State: Equatable {
        case noPainLogged                       // nothing to analyse
        case collecting(bestExposures: Int)     // pain exists but < 4 exposures for any lift
        case ready
    }

    struct Result {
        let state: State
        let findings: [Finding]
        let painEventCount: Int
        static let empty = Result(state: .noPainLogged, findings: [], painEventCount: 0)
    }

    // MARK: Region mapping

    /// Regions an exercise plausibly loads: name keywords from the app's existing
    /// injury map + the logged muscle group. Heuristic.
    static func regions(forExercise name: String, muscle: String) -> Set<Region> {
        var out = Set<Region>()
        let n = name.lowercased()
        for r in Region.allCases {
            if let area = r.injuryArea, area.riskyKeywords.contains(where: { n.contains($0) }) { out.insert(r) }
        }
        switch VolumeLandmarkEngine.canonicalMuscleGroup(muscle) {
        case "Shoulders", "Side Delts", "Rear Delts": out.insert(.shoulder)
        case "Quads": out.insert(.knee)
        case "Glutes": out.insert(.hip)
        case "Biceps", "Triceps": out.insert(.elbow)
        case "Chest": out.insert(.chest)
        case "Hamstrings": out.insert(.hamstrings)
        case "Calves": out.insert(.calves)
        case "Core": out.insert(.abs)
        case "Back": out.insert(.lowerBack)
        default: break
        }
        return out
    }

    static func region(for body: BodyRegion) -> Region {
        switch body {
        case .frontDelts, .rearDelts: return .shoulder
        case .biceps, .triceps: return .elbow
        case .quads: return .knee
        case .glutes: return .hip
        case .back: return .lowerBack
        case .chest: return .chest
        case .abs: return .abs
        case .hamstrings: return .hamstrings
        case .calves: return .calves
        case .forearms: return .wrist
        case .lowerBack: return .lowerBack
        case .neck: return .shoulder
        }
    }

    /// Symptom tag vocabulary -> region (only explicit pain tags).
    static func region(forSymptomTag tag: String) -> Region? {
        switch tag {
        case "shoulder_pain": return .shoulder
        case "knee_pain": return .knee
        case "wrist_pain": return .wrist
        case "hip_pain": return .hip
        case "elbow_pain": return .elbow
        case "back_pain": return .lowerBack
        default: return nil
        }
    }

    // MARK: Pure analysis

    static func analyze(sessions: [SessionInput], events: [PainEvent]) -> Result {
        guard !events.isEmpty else { return Result(state: .noPainLogged, findings: [], painEventCount: 0) }
        let ordered = sessions.sorted { $0.start < $1.start }
        let h = 3600.0

        func hit(_ s: SessionInput, _ r: Region) -> Bool {
            events.contains { $0.region == r
                && $0.time.timeIntervalSince(s.start) >= windowStartHours * h
                && $0.time.timeIntervalSince(s.start) <= windowEndHours * h }
        }
        func preExisting(_ s: SessionInput, _ r: Region) -> Bool {
            events.contains { $0.region == r
                && s.start.timeIntervalSince($0.time) > 0
                && s.start.timeIntervalSince($0.time) <= preExistingHours * h }
        }

        var findings: [Finding] = []
        var bestExposures = 0

        for r in Region.allCases where events.contains(where: { $0.region == r }) {
            // sessions that load region r at all, free of pre-existing pain
            let loading = ordered.filter { s in s.lifts.contains { $0.regions.contains(r) } && !preExisting(s, r) }
            let names = Set(loading.flatMap { s in s.lifts.filter { $0.regions.contains(r) }.map(\.name) })

            for name in names {
                let exposed = loading.filter { s in s.lifts.contains { $0.name == name && $0.regions.contains(r) } }
                bestExposures = max(bestExposures, exposed.count)
                guard exposed.count >= minExposures else { continue }
                let hits = exposed.filter { hit($0, r) }.count
                let rate = Double(hits) / Double(exposed.count)
                guard rate >= minHitRate else { continue }

                let control = loading.filter { s in !s.lifts.contains { $0.name == name } }
                let controlHits = control.filter { hit($0, r) }.count
                let controlRate = control.isEmpty ? 0 : Double(controlHits) / Double(control.count)
                let hasControl = control.count >= 3
                if hasControl && rate - controlRate < minContrast { continue }

                // co-lift: another region-loading lift present in >= 80% of the exposures
                var coLift: String?
                for other in names where other != name {
                    let together = exposed.filter { s in s.lifts.contains { $0.name == other } }.count
                    if Double(together) / Double(exposed.count) >= 0.8 { coLift = other; break }
                }

                let confidence: String = {
                    if !hasControl || coLift != nil { return Tr.t("Early signal") }
                    if exposed.count >= 10 && rate - controlRate >= 0.4 { return Tr.t("Fairly strong signal") }
                    return Tr.t("Moderate signal")
                }()

                let sub = substitute(for: name, region: r)
                findings.append(Finding(
                    exercise: name, region: r, exposures: exposed.count, hits: hits,
                    controlSessions: control.count, controlHits: controlHits, coLift: coLift,
                    substitute: sub, confidence: confidence,
                    message: message(name: name, region: r, exposed: exposed.count, hits: hits,
                                     control: control.count, controlHits: controlHits, coLift: coLift)))
            }
        }

        findings.sort { ($0.hitRate, $0.exposures) > ($1.hitRate, $1.exposures) }
        let state: State = findings.isEmpty ? .collecting(bestExposures: bestExposures) : .ready
        return Result(state: state, findings: findings, painEventCount: events.count)
    }

    private static func message(name: String, region: Region, exposed: Int, hits: Int,
                                control: Int, controlHits: Int, coLift: String?) -> String {
        var s = Tr.f("%lld of %lld %@ sessions were followed by %@ pain within 12-48 h.",
                     hits, exposed, name, region.label)
        if control >= 3 {
            s += " " + Tr.f("Other sessions that also loaded the %@: %lld of %lld.", region.label, controlHits, control)
        }
        if let co = coLift {
            s += " " + Tr.f("You usually do %@ in the same session, so the two cannot be separated yet.", co)
        }
        return s
    }

    // MARK: Substitute

    static func substitute(for name: String, region: Region) -> String? {
        let pool = ExercisePool.all
        let area = region.injuryArea
        func ok(_ e: PoolExercise) -> Bool {
            e.name.lowercased() != name.lowercased() && !e.jointSensitive
                && !(area.map { PersonalizationEngine.isRisky(e.name, for: [$0]) } ?? false)
        }
        if let current = pool.first(where: { $0.name.lowercased() == name.lowercased() }) {
            for altName in current.alternatives {
                if let alt = pool.first(where: { $0.name == altName }), ok(alt) { return alt.name }
            }
            if let same = pool.first(where: { $0.pattern == current.pattern && ok($0) }) { return same.name }
            return nil
        }
        return nil   // custom exercise not in the library: the UI suggests choosing a lower-load variation instead
    }

    // MARK: Data gathering

    @MainActor
    static func analyze(sessions: [TrainingSession], context: ModelContext) -> Result {
        let pid = ActiveProfile.id
        let cal = Calendar.current
        let since = cal.date(byAdding: .day, value: -180, to: .now) ?? .now

        var events: [PainEvent] = []
        let soreness = (try? context.fetch(FetchDescriptor<SorenessRegionLog>(
            predicate: #Predicate<SorenessRegionLog> { $0.date >= since && $0.profileId == pid }))) ?? []
        for log in soreness {
            for e in log.entries where e.kind == .flare { events.append(PainEvent(region: region(for: e.region), time: log.date)) }
        }
        let symptoms = (try? context.fetch(FetchDescriptor<SymptomLog>(
            predicate: #Predicate<SymptomLog> { $0.onsetDate >= since && $0.profileId == pid }))) ?? []
        for s in symptoms { if let r = region(forSymptomTag: s.tag) { events.append(PainEvent(region: r, time: s.onsetDate)) } }
        let checkIns = (try? context.fetch(FetchDescriptor<DailyCheckIn>(
            predicate: #Predicate<DailyCheckIn> { $0.date >= since && $0.profileId == pid }))) ?? []
        for c in checkIns { for t in c.symptomTags { if let r = region(forSymptomTag: t) { events.append(PainEvent(region: r, time: c.date)) } } }

        let inputs: [SessionInput] = sessions.filter { $0.isCompleted && $0.date >= since }.map { s in
            SessionInput(id: s.id, start: s.date, lifts: s.exercises.filter { $0.sets.contains { $0.isCompleted } }.map {
                LiftInput(name: $0.exerciseName, regions: regions(forExercise: $0.exerciseName, muscle: $0.muscleGroup))
            })
        }
        return analyze(sessions: inputs, events: events)
    }
}
