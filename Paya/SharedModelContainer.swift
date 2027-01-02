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
        // UI tests (-PayaUITest) use their own database file, so they never touch real data.
        if UITestMode.isOn, let c = try? ModelContainer(for: schema, configurations: ModelConfiguration(url: UITestMode.storeURL)) {
            return c
        }
        do {
            return try ModelContainer(for: schema)
        } catch {
            // Schema migration failed. S-08: NEVER delete the user's health
            // data silently. Move the store (and its WAL/SHM files) into a
            // dated backup name, then start fresh. The backup stays on disk.
            // QA Dec 31: with the App Group entitlement SwiftData keeps the store in the group's
            // container, not in the app's own Application Support, so the old code moved nothing and
            // the second open crashed on every launch. Both places are tried now.
            let stamp = ISO8601DateFormatter().string(from: Date())
                .replacingOccurrences(of: ":", with: "-")
            var folders = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)
            if let group = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: "group.Paya.Paya.shared") {
                folders.append(group.appendingPathComponent("Library/Application Support", isDirectory: true))
            }
            for folder in folders {
                let storeURL = folder.appendingPathComponent("default.store")
                for suffix in ["", "-wal", "-shm"] {
                    let src = URL(fileURLWithPath: storeURL.path + suffix)
                    let dst = URL(fileURLWithPath: storeURL.path + ".bak-" + stamp + suffix)
                    if FileManager.default.fileExists(atPath: src.path) {
                        try? FileManager.default.moveItem(at: src, to: dst)
                    }
                }
            }
            UserDefaults.standard.set(stamp, forKey: "paya_store_backup_stamp")
            DebugLog.log("store", "Store failed to open (\(error.localizedDescription)); moved to default.store.bak-\(stamp)")
            do {
                return try ModelContainer(for: schema)
            } catch {
                // QA Dec 31: never crash on every launch. Open an in-memory store so the app still
                // starts; the backup files stay on disk for a fix.
                DebugLog.log("store", "Store failed again after the move; using memory only: \(error.localizedDescription)")
                do {
                    return try ModelContainer(for: schema, configurations: ModelConfiguration(isStoredInMemoryOnly: true))
                } catch {
                    fatalError("Failed to create even an in-memory ModelContainer: \(error)")  // preflight-ok: in-memory store cannot fail to open
                }
            }
        }
    }()
}
