import Foundation
import SwiftData

// MARK: - Data Backup Manager
//
// The existing CSV export is read-only — useful for looking at your data
// in a spreadsheet, useless for actually getting it back after a device
// loss. "Lost years of data" from a device switch is one of the most
// consistently cited fitness-app complaints in reviews/Reddit threads.
// Real iCloud sync (CloudKit) would need entitlement/container provisioning
// tied to the developer account — not something to add blind — but a real,
// restorable JSON backup file needs none of that and directly covers the
// same fear: training history, body weight, measurements, and nutrition
// logs can be exported to one file and restored from it on any device.
//
// Progress photos are deliberately excluded from this backup (they'd make
// the file enormous) — those still rely on the device's own iCloud Backup.

struct PayaBackup: Codable {
    let schemaVersion: Int
    let exportedAt: Date
    let sessions: [BackupSession]
    let bodyWeights: [BackupWeightEntry]
    let bodyMeasurements: [BackupMeasurement]
    let nutritionLogs: [BackupNutritionLog]
    let healthLogs: [BackupHealthLog]
    // Added Dec 23: supplements and medicines with their times, stock and course.
    // Optional, so backup files made before this still open (and older Paya builds
    // simply skip these parts of a newer file).
    var supplements: [BackupSupplement]? = nil
    var medications: [BackupMedication]? = nil
    var medicationDoses: [BackupMedicationDose]? = nil
    /// Dose times, purpose, stock, per dose, course, prescriber, protein per dose, skips,
    /// refill dates (the small file kept next to the database, see DoseStore).
    var doses: DoseStore.File? = nil
}

struct BackupSupplement: Codable {
    var id: String            // the id on the phone that made the backup (links `doses`)
    var name: String
    var dose: String
    var timing: String
    var orderIndex: Int
    var isActive: Bool
    var isAutoSeeded: Bool
}

struct BackupMedication: Codable {
    var id: String
    var name: String
    var dose: String
    var frequencyRaw: String
    var startDate: Date
    var isActive: Bool
    var notes: String
}

struct BackupMedicationDose: Codable {
    var medicationId: String
    var takenAt: Date
}

struct BackupSession: Codable {
    var sessionType: String
    var date: Date
    var durationMinutes: Int
    var isFlareDay: Bool
    var notes: String
    var sourceRaw: String
    var sessionAvgHR: Int?
    var sessionPeakHR: Int?
    var sessionTrimpScore: Double?
    var subjectiveRPE: Int?
    var exercises: [BackupExerciseLog]
}

struct BackupExerciseLog: Codable {
    var exerciseId: String
    var exerciseName: String
    var orderIndex: Int
    var isPersonalBest: Bool
    var sets: [BackupSetLog]
    // Added later. Optional so old backup files still open.
    var equipmentRaw: String? = nil
    var loadEntryRaw: String? = nil
    var isUnilateral: Bool? = nil
    var cableFactor: Double? = nil
}

struct BackupSetLog: Codable {
    var setNumber: Int
    var weightKg: Double
    var reps: Int
    var isCompleted: Bool
    var rpe: Int
    // Added later. Optional so old backup files still open.
    var repsRight: Int? = nil
    var isWarmUp: Bool? = nil
    var setTypeRaw: String? = nil
    var bodyKg: Double? = nil
}

struct BackupWeightEntry: Codable {
    var date: Date
    var weightKg: Double
}

struct BackupMeasurement: Codable {
    var date: Date
    var neckCm: Double?
    var chestCm: Double?
    var waistCm: Double?
    var hipsCm: Double?
    var bicepCm: Double?
    var thighCm: Double?
    var calfCm: Double?
}

struct BackupNutritionLog: Codable {
    var date: Date
    var totalProtein: Double
    var totalCalories: Double
    var proteinTarget: Double
    var calorieTarget: Double
    var meals: [BackupMeal]
}

struct BackupMeal: Codable {
    var name: String
    var food: String
    var protein: Double
    var calories: Double
    var loggedAt: Date
}

struct BackupHealthLog: Codable {
    var date: Date
    var isFlareDay: Bool
    var jointPainLevel: Int
    var sleepHours: Double
    var energyLevel: Int
    var waterMl: Int
    // Added Dec 23: the supplement checklist of that day. Optional so old files still open.
    var supplementsTaken: [String]? = nil
}

enum DataBackupManager {

    @MainActor
    static func export(context: ModelContext) -> Data? {
        let pid = ActiveProfile.id

        let sessions = ((try? context.fetch(FetchDescriptor<TrainingSession>(
            predicate: #Predicate<TrainingSession> { $0.profileId == pid }
        ))) ?? []).map { session in
            BackupSession(
                sessionType: session.sessionType,
                date: session.date,
                durationMinutes: session.durationMinutes,
                isFlareDay: session.isFlareDay,
                notes: session.notes,
                sourceRaw: session.sourceRaw,
                sessionAvgHR: session.sessionAvgHR,
                sessionPeakHR: session.sessionPeakHR,
                sessionTrimpScore: session.sessionTrimpScore,
                subjectiveRPE: session.subjectiveRPE,
                exercises: session.exercises.map { ex in
                    BackupExerciseLog(
                        exerciseId: ex.exerciseId,
                        exerciseName: ex.exerciseName,
                        orderIndex: ex.orderIndex,
                        isPersonalBest: ex.isPersonalBest,
                        sets: ex.sets.map { set in
                            BackupSetLog(setNumber: set.setNumber, weightKg: set.weightKg, reps: set.reps, isCompleted: set.isCompleted, rpe: set.rpe,
                                         repsRight: set.repsRight, isWarmUp: set.isWarmUp, setTypeRaw: set.setTypeRaw, bodyKg: set.bodyKg)
                        },
                        equipmentRaw: ex.equipmentRaw,
                        loadEntryRaw: ex.loadEntryRaw,
                        isUnilateral: ex.isUnilateral,
                        cableFactor: ex.cableFactor
                    )
                }
            )
        }

        let weights = ((try? context.fetch(FetchDescriptor<BodyWeightLog>(
            predicate: #Predicate<BodyWeightLog> { $0.profileId == pid }
        ))) ?? []).map { BackupWeightEntry(date: $0.date, weightKg: $0.weightKg) }

        let measurements = ((try? context.fetch(FetchDescriptor<BodyMeasurementLog>(
            predicate: #Predicate<BodyMeasurementLog> { $0.profileId == pid }
        ))) ?? []).map {
            BackupMeasurement(date: $0.date, neckCm: $0.neckCm, chestCm: $0.chestCm, waistCm: $0.waistCm, hipsCm: $0.hipsCm, bicepCm: $0.bicepCm, thighCm: $0.thighCm, calfCm: $0.calfCm)
        }

        let nutritionLogs = ((try? context.fetch(FetchDescriptor<NutritionLog>(
            predicate: #Predicate<NutritionLog> { $0.profileId == pid }
        ))) ?? []).map { log in
            BackupNutritionLog(
                date: log.date, totalProtein: log.totalProtein, totalCalories: log.totalCalories,
                proteinTarget: log.proteinTarget, calorieTarget: log.calorieTarget,
                meals: log.meals.map { BackupMeal(name: $0.name, food: $0.food, protein: $0.protein, calories: $0.calories, loggedAt: $0.loggedAt) }
            )
        }

        let healthLogs = ((try? context.fetch(FetchDescriptor<HealthLog>(
            predicate: #Predicate<HealthLog> { $0.profileId == pid }
        ))) ?? []).map {
            BackupHealthLog(date: $0.date, isFlareDay: $0.isFlareDay, jointPainLevel: $0.jointPainLevel, sleepHours: $0.sleepHours, energyLevel: $0.energyLevel, waterMl: $0.waterMl,
                            supplementsTaken: $0.supplementsTaken)
        }

        let supplements = UserSupplementStore.all(context: context).map {
            BackupSupplement(id: $0.id.uuidString, name: $0.name, dose: $0.dose, timing: $0.timing,
                             orderIndex: $0.orderIndex, isActive: $0.isActive, isAutoSeeded: $0.isAutoSeeded)
        }
        let medications = MedicationStore.all(context: context).map {
            BackupMedication(id: $0.id.uuidString, name: $0.name, dose: $0.dose, frequencyRaw: $0.frequencyRaw,
                             startDate: $0.startDate, isActive: $0.isActive, notes: $0.notes)
        }
        let medicationDoses = ((try? context.fetch(FetchDescriptor<MedicationDoseLog>(
            predicate: #Predicate<MedicationDoseLog> { $0.profileId == pid }
        ))) ?? []).map { BackupMedicationDose(medicationId: $0.medicationId.uuidString, takenAt: $0.takenAt) }

        let backup = PayaBackup(
            schemaVersion: 1,
            exportedAt: .now,
            sessions: sessions,
            bodyWeights: weights,
            bodyMeasurements: measurements,
            nutritionLogs: nutritionLogs,
            healthLogs: healthLogs,
            supplements: supplements,
            medications: medications,
            medicationDoses: medicationDoses,
            doses: DoseStore.exportForBackup()
        )

        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys]
        return try? encoder.encode(backup)
    }

    /// Inserts everything from the backup as new records — this is a
    /// restore-onto-a-fresh-device operation, not a smart two-way merge.
    /// Running it twice on the same store will duplicate entries; the UI
    /// warns about this rather than silently deduping (dedup-by-date would
    /// silently drop a legitimate second session logged the same day).
    @MainActor
    static func importBackup(data: Data, context: ModelContext) throws -> Int {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        // S-19: size and count limits so a hostile file cannot exhaust memory.
        guard data.count <= 50_000_000 else { throw CocoaError(.fileReadTooLarge) }
        let backup = try decoder.decode(PayaBackup.self, from: data)
        guard backup.sessions.count <= 20_000, backup.bodyWeights.count <= 50_000,
              backup.bodyMeasurements.count <= 50_000, backup.nutritionLogs.count <= 50_000,
              backup.healthLogs.count <= 50_000,
              (backup.supplements?.count ?? 0) <= 2_000, (backup.medications?.count ?? 0) <= 2_000,
              (backup.medicationDoses?.count ?? 0) <= 200_000,
              backup.sessions.allSatisfy({ $0.exercises.count <= 200 && $0.exercises.allSatisfy { $0.sets.count <= 200 } })
        else { throw CocoaError(.fileReadCorruptFile) }
        let pid = ActiveProfile.id
        var count = 0

        // Skip sessions already on this device (same start time within 60 s and same day type),
        // so importing the same backup twice no longer doubles the history.
        let existingSessions: [TrainingSession] = (try? context.fetch(FetchDescriptor<TrainingSession>(
            predicate: #Predicate<TrainingSession> { $0.profileId == pid }))) ?? []

        for s in backup.sessions {
            if existingSessions.contains(where: {
                $0.sessionType == s.sessionType && abs($0.date.timeIntervalSince(s.date)) < 60
            }) { continue }
            let session = TrainingSession(
                sessionType: s.sessionType, date: s.date, durationMinutes: s.durationMinutes,
                isCompleted: true, notes: s.notes, isFlareDay: s.isFlareDay,
                sessionPeakHR: s.sessionPeakHR, sessionAvgHR: s.sessionAvgHR,
                sessionTrimpScore: s.sessionTrimpScore, subjectiveRPE: s.subjectiveRPE
            )
            session.profileId = pid
            session.sourceRaw = s.sourceRaw
            for e in s.exercises {
                let exLog = ExerciseLog(exerciseId: e.exerciseId, exerciseName: e.exerciseName, orderIndex: e.orderIndex, isPersonalBest: e.isPersonalBest)
                exLog.equipmentRaw = e.equipmentRaw ?? ""
                exLog.loadEntryRaw = e.loadEntryRaw ?? ""
                exLog.isUnilateral = e.isUnilateral ?? false
                exLog.cableFactor = e.cableFactor ?? 1.0
                exLog.sets = e.sets.map { b in
                    let set = SetLog(setNumber: b.setNumber, weightKg: b.weightKg, reps: b.reps, isCompleted: b.isCompleted, rpe: b.rpe)
                    set.repsRight = b.repsRight ?? 0
                    set.isWarmUp = b.isWarmUp ?? false
                    set.setTypeRaw = b.setTypeRaw ?? ""
                    set.bodyKg = b.bodyKg ?? 0
                    return set
                }
                exLog.session = session
                session.exercises.append(exLog)
            }
            context.insert(session)
            count += 1
        }

        for w in backup.bodyWeights {
            let log = BodyWeightLog(date: w.date, weightKg: w.weightKg)
            log.profileId = pid
            context.insert(log)
            count += 1
        }

        for m in backup.bodyMeasurements {
            let log = BodyMeasurementLog(date: m.date)
            log.profileId = pid
            log.neckCm = m.neckCm
            log.chestCm = m.chestCm
            log.waistCm = m.waistCm
            log.hipsCm = m.hipsCm
            log.bicepCm = m.bicepCm
            log.thighCm = m.thighCm
            log.calfCm = m.calfCm
            context.insert(log)
            count += 1
        }

        for n in backup.nutritionLogs {
            let log = NutritionLog(date: n.date, isTrainingDay: false, proteinTarget: n.proteinTarget, calorieTarget: n.calorieTarget)
            log.profileId = pid
            log.totalProtein = n.totalProtein
            log.totalCalories = n.totalCalories
            log.meals = n.meals.map { MealLog(name: $0.name, food: $0.food, protein: $0.protein, calories: $0.calories, loggedAt: $0.loggedAt) }
            context.insert(log)
            count += 1
        }

        for h in backup.healthLogs {
            let log = HealthLog(date: h.date, isFlareDay: h.isFlareDay, jointPainLevel: h.jointPainLevel, sleepHours: h.sleepHours, energyLevel: h.energyLevel)
            log.profileId = pid
            log.waterMl = h.waterMl
            log.supplementsTaken = h.supplementsTaken ?? []
            context.insert(log)
            count += 1
        }

        let (doseCount, doseKeys) = importDoses(backup, pid: pid, context: context)
        count += doseCount

        try context.save()
        if let doses = backup.doses { DoseStore.importFromBackup(doses, keyMap: doseKeys) }
        DoseLiveActivity.refresh(context: context)
        DoseReminders.syncAll(context: context)
        return count
    }

    /// Supplements, medicines and medicine dose logs. An item with the same name already on
    /// this phone is kept as it is and linked (no duplicate); a dose log within a minute of
    /// one already here is skipped, so importing the same file twice adds nothing.
    /// Returns the number added and the backup item key ("sup:<id on the old phone>") → key here.
    @MainActor
    private static func importDoses(_ backup: PayaBackup, pid: UUID?, context: ModelContext) -> (Int, [String: String]) {
        var count = 0
        var keyMap: [String: String] = [:]
        if let sups = backup.supplements {
            let existing = UserSupplementStore.all(context: context)
            for b in sups {
                if let match = existing.first(where: { $0.name.caseInsensitiveCompare(b.name) == .orderedSame }) {
                    keyMap["sup:\(b.id)"] = DoseStore.key(match)
                    continue
                }
                let s = UserSupplement(name: b.name, dose: b.dose, timing: b.timing, orderIndex: b.orderIndex,
                                       isActive: b.isActive, isAutoSeeded: b.isAutoSeeded)
                s.profileId = pid
                context.insert(s)
                keyMap["sup:\(b.id)"] = DoseStore.key(s)
                count += 1
            }
        }
        var medIds: [String: UUID] = [:]
        if let meds = backup.medications {
            let existing = MedicationStore.all(context: context)
            for b in meds {
                let med: Medication
                if let match = existing.first(where: { $0.name.caseInsensitiveCompare(b.name) == .orderedSame }) {
                    med = match
                } else {
                    med = Medication(name: b.name, dose: b.dose, frequency: .daily, startDate: b.startDate, notes: b.notes)
                    med.frequencyRaw = b.frequencyRaw
                    med.isActive = b.isActive
                    med.profileId = pid
                    context.insert(med)
                    count += 1
                }
                medIds[b.id] = med.id
                keyMap["med:\(b.id)"] = DoseStore.key(med)
            }
        }
        if let logs = backup.medicationDoses, !logs.isEmpty {
            let have = (try? context.fetch(FetchDescriptor<MedicationDoseLog>(
                predicate: #Predicate<MedicationDoseLog> { $0.profileId == pid }))) ?? []
            for d in logs {
                guard let mid = medIds[d.medicationId] else { continue }
                if have.contains(where: { $0.medicationId == mid && abs($0.takenAt.timeIntervalSince(d.takenAt)) < 60 }) { continue }
                let log = MedicationDoseLog(medicationId: mid, takenAt: d.takenAt)
                log.profileId = pid
                context.insert(log)
                count += 1
            }
        }
        return (count, keyMap)
    }
}
