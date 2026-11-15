import Foundation
import SwiftData

// MARK: - Condition insights: input data
//
// One flat, calendar-contiguous day table (oldest first, index = day offset) so the
// pure engines can do lag arithmetic with plain indices. Missing data stays nil:
// an unlogged day is "unknown", never zero.

struct CIDay {
    let date: Date
    var hasLog = false              // a HealthLog exists (pain/flare are meaningful)
    var pain: Double?               // HealthLog.jointPainLevel 0-10
    var isFlare = false
    var illness = false             // user-marked illness day (excluded from analyses)
    var stiffnessMin: Double?       // DailyCheckIn.morningStiffnessMin
    var symptomSeverity: Double?    // sum of SymptomLog severities with onset that day
    // Wearables
    var sleepHours: Double?
    var waso: Double?
    var awakenings: Double?
    var efficiency: Double?
    var rhr: Double?
    var hrv: Double?
    var resp: Double?
    var wristTemp: Double?
    var steps: Double?
    // Weather
    var pressureKPa: Double?
    var humidity: Double?
    var temperature: Double?
    // Behaviour / diet
    var highStress: Bool?
    var alcohol: Bool?
    var sugarG: Double?
    var fatG: Double?
    var sodiumMg: Double?
    var fiberG: Double?
    var carbsG: Double?
    var calories: Double?
    // Training and joint-pain regions
    var sessionVolume: Double?
    var sessionRPE: Double?
    var flareRegions: Int = 0
}

struct CIMedication {
    let id: UUID
    let name: String
    let intervalDays: Int?          // nil = as needed
    let doses: [Date]               // ascending
}

struct CIInput {
    var days: [CIDay]               // ascending, contiguous
    var medications: [CIMedication]
    var female: Bool
    /// nil = not female / cycle unknown handled by `female`; true = luteal today.
    var luteal: Bool?
    var cycleKnown: Bool
    var now: Date

    var calendar: Calendar { .current }
}

@MainActor
enum ConditionDataGatherer {

    static let windowDays = 180

    static func gather(context: ModelContext, female: Bool, luteal: Bool?, cycleKnown: Bool) async -> CIInput {
        let cal = Calendar.current
        let today = cal.startOfDay(for: .now)
        let start = cal.date(byAdding: .day, value: -windowDays, to: today) ?? today
        let pid = ActiveProfile.id

        func fetch<T: PersistentModel>(_ d: FetchDescriptor<T>) -> [T] { (try? context.fetch(d)) ?? [] }

        let health = fetch(FetchDescriptor<HealthLog>(predicate: #Predicate { $0.date >= start && $0.profileId == pid }))
        let checkIns = fetch(FetchDescriptor<DailyCheckIn>(predicate: #Predicate { $0.date >= start && $0.profileId == pid },
                                                           sortBy: [SortDescriptor(\.date)]))
        let env = fetch(FetchDescriptor<EnvironmentalReading>(predicate: #Predicate { $0.date >= start && $0.profileId == pid }))
        let symptoms = fetch(FetchDescriptor<SymptomLog>(predicate: #Predicate { $0.onsetDate >= start && $0.profileId == pid }))
        let behaviours = fetch(FetchDescriptor<BehaviorLog>(predicate: #Predicate { $0.date >= start && $0.profileId == pid }))
        let nutrition = fetch(FetchDescriptor<NutritionLog>(predicate: #Predicate { $0.date >= start && $0.profileId == pid }))
        let sessions = fetch(FetchDescriptor<TrainingSession>(predicate: #Predicate { $0.date >= start && $0.profileId == pid && $0.isCompleted == true }))
        let soreness = fetch(FetchDescriptor<SorenessRegionLog>(predicate: #Predicate { $0.date >= start && $0.profileId == pid }))
        let meds = fetch(FetchDescriptor<Medication>(predicate: #Predicate { $0.profileId == pid }))
        let doses = fetch(FetchDescriptor<MedicationDoseLog>(predicate: #Predicate { $0.profileId == pid }))

        // Day table
        var days: [CIDay] = []
        var d = start
        while d <= today {
            days.append(CIDay(date: d))
            d = cal.date(byAdding: .day, value: 1, to: d) ?? d.addingTimeInterval(86_400)
        }
        func idx(_ date: Date) -> Int? {
            let off = cal.dateComponents([.day], from: start, to: cal.startOfDay(for: date)).day ?? -1
            return (0..<days.count).contains(off) ? off : nil
        }

        for h in health {
            guard let i = idx(h.date) else { continue }
            days[i].hasLog = true
            days[i].pain = max(days[i].pain ?? 0, Double(h.jointPainLevel))
            if h.isFlareDay { days[i].isFlare = true }
            if h.isIllnessDay { days[i].illness = true }
        }
        for c in checkIns {   // latest answered value wins
            guard let i = idx(c.date) else { continue }
            if let m = c.morningStiffnessMin { days[i].stiffnessMin = Double(m) }
            if c.symptomTags.contains("high_stress") { days[i].highStress = true }
            else if days[i].highStress == nil { days[i].highStress = false }
        }
        for e in env {
            guard let i = idx(e.date) else { continue }
            if let p = e.barometricPressureKPa { days[i].pressureKPa = p }
            if let h = e.humidityPct { days[i].humidity = h }
            if let t = e.temperatureC { days[i].temperature = t }
        }
        for s in symptoms {
            guard let i = idx(s.onsetDate) else { continue }
            days[i].symptomSeverity = (days[i].symptomSeverity ?? 0) + Double(s.severity)
        }
        for b in behaviours {
            guard let i = idx(b.date) else { continue }
            days[i].alcohol = b.tagIds.contains("alcohol")
            if b.tagIds.contains("high_stress") { days[i].highStress = true }
            else if days[i].highStress == nil { days[i].highStress = false }
        }
        for n in nutrition {
            guard let i = idx(n.date), n.meals.count > 0 else { continue }
            // Partial logging reads as low intake; require a plausible day (heuristic 800 kcal).
            guard n.totalCalories >= 800 else { continue }
            if let existing = days[i].calories, existing >= n.totalCalories { continue }
            days[i].calories = n.totalCalories
            days[i].sugarG = n.totalSugar
            days[i].fatG = n.totalFat
            days[i].fiberG = n.totalFiber
            days[i].carbsG = n.totalCarbs
            days[i].sodiumMg = n.meals.reduce(0) { $0 + $1.sodiumMg }
        }
        for s in sessions {
            guard let i = idx(s.date) else { continue }
            var vol = 0.0
            var rpes: [Double] = []
            for ex in s.exercises {
                for set in ex.sets where set.isCompleted {
                    vol += set.weightKg * Double(set.reps)
                    if set.rpe >= 1 { rpes.append(Double(set.rpe)) }
                }
            }
            guard vol > 0 else { continue }
            days[i].sessionVolume = (days[i].sessionVolume ?? 0) + vol
            if let m = GymBrainMath.mean(rpes) {
                days[i].sessionRPE = days[i].sessionRPE.map { ($0 + m) / 2 } ?? m
            }
        }
        for r in soreness {
            guard let i = idx(r.date) else { continue }
            days[i].flareRegions = max(days[i].flareRegions, r.entries.filter { $0.kind == .flare }.count)
        }

        // Wearables (own store instance so the shared 30-day history is untouched)
        let store = BiometricStore()
        await store.loadHistory(daysBack: windowDays)
        for s in store.history {
            guard let i = idx(s.date) else { continue }
            days[i].sleepHours = s.sleepHours
            days[i].waso = s.wasoMin
            days[i].awakenings = s.sleepAwakenings.map(Double.init)
            days[i].efficiency = s.sleepEfficiency
            days[i].rhr = s.restingHR
            days[i].hrv = s.hrv
            days[i].resp = s.respiratoryRate
            days[i].wristTemp = s.wristTemp
            days[i].steps = s.steps.map(Double.init)
        }

        // Medications
        let cimeds = meds.map { m -> CIMedication in
            let mine = doses.filter { $0.medicationId == m.id }.map(\.takenAt).sorted()
            return CIMedication(id: m.id, name: m.name, intervalDays: m.frequency.intervalDays, doses: mine)
        }

        return CIInput(days: days, medications: cimeds, female: female, luteal: luteal,
                       cycleKnown: cycleKnown, now: .now)
    }
}
