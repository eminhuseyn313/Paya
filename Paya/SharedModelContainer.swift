import SwiftData
import Foundation

// MARK: - Shared Model Container
// The same schema/store PayaApp's `.modelContainer(for:)` scene modifier
// uses, exposed as a singleton so background code (HealthKit observer
// queries, etc.) that runs outside the view hierarchy can read/write the
// same persisted data.

enum SharedModelContainer {
    static let shared: ModelContainer = {
        let schema = Schema([
            TrainingSession.self,
            ExerciseLog.self,
            SetLog.self,
            NutritionLog.self,
            MealLog.self,
            HealthLog.self,
            BodyWeightLog.self,
            CustomMealTemplate.self,
            CustomSession.self,
            CustomSessionExercise.self,
            TrainingDayConfig.self,
            UserSupplement.self,
            PersonProfile.self,
            NotificationRecord.self,
            DailyCheckIn.self,
            WaterEventLog.self,
            WellnessInsightRecord.self,
            BodyMeasurementLog.self,
            ProgressPhoto.self,
            EnvironmentalReading.self,
            Medication.self,
            MedicationDoseLog.self,
            MobilityCheckIn.self,
            BloodPressureLog.self,
            SorenessRegionLog.self,
            OutdoorTimeLog.self,
            SymptomLog.self,
            Achievement.self,
            SavedMealTemplate.self,
            BehaviorLog.self,
            BathroomLog.self,
            Experiment.self,
            NarrativeHistoryEntry.self
        ])
        do {
            return try ModelContainer(for: schema)
        } catch {
            // Schema migration failed. S-08: NEVER delete the user's health
            // data silently. Move the store (and its WAL/SHM files) into a
            // dated backup name, then start fresh. The backup stays on disk.
            let urls = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)
            if let appSupport = urls.first {
                let stamp = ISO8601DateFormatter().string(from: Date())
                    .replacingOccurrences(of: ":", with: "-")
                let storeURL = appSupport.appendingPathComponent("default.store")
                for suffix in ["", "-wal", "-shm"] {
                    let src = URL(fileURLWithPath: storeURL.path + suffix)
                    let dst = URL(fileURLWithPath: storeURL.path + ".bak-" + stamp + suffix)
                    if FileManager.default.fileExists(atPath: src.path) {
                        try? FileManager.default.moveItem(at: src, to: dst)
                    }
                }
                UserDefaults.standard.set(stamp, forKey: "paya_store_backup_stamp")
                DebugLog.log("store", "Store failed to open; moved to default.store.bak-\(stamp)")
            }
            do {
                return try ModelContainer(for: schema)
            } catch {
                fatalError("Failed to create ModelContainer even after store reset: \(error)")  // preflight-ok: last resort after store reset
            }
        }
    }()
}
