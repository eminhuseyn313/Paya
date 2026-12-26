import Foundation
import SwiftData

// MARK: - Sync Manager
// Pushes all local SwiftData records to Supabase as a full backup.
// Strategy: offline-first — SwiftData is always the source of truth.
// Sync is a one-way push (local → cloud) with upsert semantics.
// Future: add pull (cloud → local) for device migration.

@MainActor
final class SyncManager {

    static let shared = SyncManager()
    private let client = SupabaseClient.shared

    private init() {}

    // MARK: - Full Sync

    func syncAll(context: ModelContext) async throws {
        guard client.isSignedIn, let uid = client.userId else {
            throw SupabaseClient.SyncError.auth("Not signed in")
        }

        client.isSyncing = true
        client.syncError = nil
        defer { client.isSyncing = false }

        do {
            // 1. Profile
            try await syncProfiles(context: context, userId: uid)
            await Task.yield()   // let the UI breathe between big table uploads

            // 2. Training
            try await syncTrainingSessions(context: context, userId: uid)
            await Task.yield()   // let the UI breathe between big table uploads
            try await syncExerciseLogs(context: context, userId: uid)
            await Task.yield()   // let the UI breathe between big table uploads
            try await syncSetLogs(context: context, userId: uid)
            await Task.yield()   // let the UI breathe between big table uploads

            // 3. Nutrition
            try await syncNutritionLogs(context: context, userId: uid)
            await Task.yield()   // let the UI breathe between big table uploads
            try await syncMealLogs(context: context, userId: uid)
            await Task.yield()   // let the UI breathe between big table uploads

            // 4. Health
            try await syncHealthLogs(context: context, userId: uid)
            await Task.yield()   // let the UI breathe between big table uploads
            try await syncBodyWeightLogs(context: context, userId: uid)
            await Task.yield()   // let the UI breathe between big table uploads
            try await syncBodyMeasurementLogs(context: context, userId: uid)
            await Task.yield()   // let the UI breathe between big table uploads
            try await syncDailyCheckIns(context: context, userId: uid)
            await Task.yield()   // let the UI breathe between big table uploads
            try await syncWaterEventLogs(context: context, userId: uid)
            await Task.yield()   // let the UI breathe between big table uploads
            try await syncBloodPressureLogs(context: context, userId: uid)
            await Task.yield()   // let the UI breathe between big table uploads
            try await syncOutdoorTimeLogs(context: context, userId: uid)
            await Task.yield()   // let the UI breathe between big table uploads
            try await syncSorenessRegionLogs(context: context, userId: uid)
            await Task.yield()   // let the UI breathe between big table uploads
            try await syncMobilityCheckIns(context: context, userId: uid)
            await Task.yield()   // let the UI breathe between big table uploads
            try await syncSymptomLogs(context: context, userId: uid)
            await Task.yield()   // let the UI breathe between big table uploads

            // 5. Supplements & Meds
            try await syncUserSupplements(context: context, userId: uid)
            await Task.yield()   // let the UI breathe between big table uploads
            try await syncMedications(context: context, userId: uid)
            await Task.yield()   // let the UI breathe between big table uploads
            try await syncMedicationDoseLogs(context: context, userId: uid)
            await Task.yield()   // let the UI breathe between big table uploads

            // 6. Templates & Config
            try await syncCustomSessions(context: context, userId: uid)
            await Task.yield()   // let the UI breathe between big table uploads
            try await syncCustomSessionExercises(context: context, userId: uid)
            await Task.yield()   // let the UI breathe between big table uploads
            try await syncTrainingDayConfigs(context: context, userId: uid)
            await Task.yield()   // let the UI breathe between big table uploads
            try await syncCustomMealTemplates(context: context, userId: uid)
            await Task.yield()   // let the UI breathe between big table uploads

            // 7. Bathroom
            try await syncBathroomLogs(context: context, userId: uid)
            await Task.yield()   // let the UI breathe between big table uploads

            // 8. Misc
            try await syncAchievements(context: context, userId: uid)
            await Task.yield()   // let the UI breathe between big table uploads
            try await syncEnvironmentalReadings(context: context, userId: uid)
            await Task.yield()   // let the UI breathe between big table uploads
            try await syncWellnessInsightRecords(context: context, userId: uid)
            await Task.yield()   // let the UI breathe between big table uploads

            // Last: the "experiments" Supabase table doesn't exist yet
            // server-side (needs to be created before this can succeed) —
            // kept last so a failure here doesn't block every other table's
            // backup, which upstream would fail first if this threw earlier
            // in the chain. Local storage is unaffected either way; this
            // only blocks the cloud copy.
            try await syncExperiments(context: context, userId: uid)
            await Task.yield()   // let the UI breathe between big table uploads
            try await syncNarrativeHistory(context: context, userId: uid)
            await Task.yield()   // let the UI breathe between big table uploads

            client.markSynced()
        } catch {
            client.syncError = error.localizedDescription
            throw error
        }
    }

    // MARK: - Table Sync Methods

    private func syncProfiles(context: ModelContext, userId: UUID) async throws {
        let profiles = try context.fetch(FetchDescriptor<PersonProfile>())
        let rows: [[String: Any]] = profiles.map { p in
            [
                "id": p.id.uuidString,
                "user_id": userId.uuidString,
                "name": p.name,
                "birth_year": p.birthYear as Any,
                "age": p.age,
                "sex_raw": p.sexRaw,
                "height_cm": p.heightCm,
                "current_weight_kg": p.currentWeightKg,
                "body_weight_goal_kg": p.bodyWeightGoalKg,
                "goal_raw": p.goalRaw,
                "protein_target_g": p.proteinTargetG,
                "training_day_calories": p.trainingDayCalories,
                "rest_day_calories": p.restDayCalories,
                "has_inflammatory_condition": p.hasInflammatoryCondition,
                "chronic_condition_raw": p.chronicConditionRaw,
                "color_hex": p.colorHex,
                "experience_level_raw": p.experienceLevelRaw,
                "equipment_access_raw": p.equipmentAccessRaw,
                "injury_flags_raw": p.injuryFlagsRaw,
                "preferred_training_days_per_week": p.preferredTrainingDaysPerWeek,
                "diet_preference_raw": p.dietPreferenceRaw,
                "priority_muscle_raw": p.priorityMuscleRaw,
            ]
        }
        try await upsertJSON(table: "profiles", rows: rows)
    }

    private func syncTrainingSessions(context: ModelContext, userId: UUID) async throws {
        let sessions = try context.fetch(FetchDescriptor<TrainingSession>())
        let rows: [[String: Any]] = sessions.map { s in
            [
                "id": s.id.uuidString,
                "user_id": userId.uuidString,
                "profile_id": s.profileId?.uuidString as Any,
                "session_type": s.sessionType,
                "date": iso(s.date),
                "duration_minutes": s.durationMinutes,
                "is_completed": s.isCompleted,
                "notes": s.notes,
                "is_flare_day": s.isFlareDay,
                "source_raw": s.sourceRaw,
                "external_workout_id": s.externalWorkoutId as Any,
                "hr_samples": s.hrSamples as Any,
                "hr_sample_interval_seconds": s.hrSampleIntervalSeconds,
                "session_peak_hr": s.sessionPeakHR as Any,
                "session_avg_hr": s.sessionAvgHR as Any,
                "session_trimp_score": s.sessionTrimpScore as Any,
                "hr_recovery_60": s.hrRecovery60 as Any,
                "subjective_rpe": s.subjectiveRPE as Any,
                "energy_after": s.energyAfter as Any,
                "reflection_tags": s.reflectionTags,
                "reflection_notes": s.reflectionNotes as Any,
                "reflected_at": s.reflectedAt.map { iso($0) } as Any,
            ]
        }
        try await upsertJSON(table: "training_sessions", rows: rows)
    }

    private func syncExerciseLogs(context: ModelContext, userId: UUID) async throws {
        let logs = try context.fetch(FetchDescriptor<ExerciseLog>())
        let rows: [[String: Any]] = logs.compactMap { e in
            guard let sessionId = e.session?.id else { return nil }
            return [
                "id": e.id.uuidString,
                "user_id": userId.uuidString,
                "session_id": sessionId.uuidString,
                "exercise_id": e.exerciseId,
                "exercise_name": e.exerciseName,
                "is_personal_best": e.isPersonalBest,
                "order_index": e.orderIndex,
                "muscle_group": e.muscleGroup,
                "note": e.note,
                "equipment_raw": e.equipmentRaw,
                "load_entry_raw": e.loadEntryRaw,
                "is_unilateral": e.isUnilateral,
                "cable_factor": e.cableFactor,
                "cable_attachment": e.cableAttachment as Any,
                "cable_position": e.cablePosition as Any,
            ]
        }
        try await upsertJSON(table: "exercise_logs", rows: rows,
                             optionalKeys: ["equipment_raw", "load_entry_raw", "is_unilateral", "cable_factor", "cable_attachment", "cable_position"])
    }

    private func syncSetLogs(context: ModelContext, userId: UUID) async throws {
        let logs = try context.fetch(FetchDescriptor<SetLog>())
        let rows: [[String: Any]] = logs.compactMap { s in
            guard let exerciseId = s.exercise?.id else { return nil }
            return [
                "id": s.id.uuidString,
                "user_id": userId.uuidString,
                "exercise_log_id": exerciseId.uuidString,
                "set_number": s.setNumber,
                "weight_kg": s.weightKg,
                "reps": s.reps,
                "is_completed": s.isCompleted,
                "rpe": s.rpe,
                "peak_hr": s.peakHR as Any,
                "avg_hr": s.avgHR as Any,
                "end_hr": s.endHR as Any,
                "rest_before_seconds": s.restBeforeSeconds as Any,
                "completed_at": s.completedAt.map { iso($0) } as Any,
                "is_warm_up": s.isWarmUp,
                "set_type_raw": s.setTypeRaw,
                "reps_right": s.repsRight,
                "body_kg": s.bodyKg,
            ]
        }
        try await upsertJSON(table: "set_logs", rows: rows,
                             optionalKeys: ["rest_before_seconds", "completed_at", "is_warm_up", "set_type_raw", "reps_right", "body_kg"])
    }

    private func syncNutritionLogs(context: ModelContext, userId: UUID) async throws {
        let logs = try context.fetch(FetchDescriptor<NutritionLog>())
        let rows: [[String: Any]] = logs.map { n in
            [
                "id": n.id.uuidString,
                "user_id": userId.uuidString,
                "profile_id": n.profileId?.uuidString as Any,
                "date": iso(n.date),
                "total_protein": n.totalProtein,
                "total_calories": n.totalCalories,
                "is_training_day": n.isTrainingDay,
                "protein_target": n.proteinTarget,
                "calorie_target": n.calorieTarget,
            ]
        }
        try await upsertJSON(table: "nutrition_logs", rows: rows)
    }

    private func syncMealLogs(context: ModelContext, userId: UUID) async throws {
        let logs = try context.fetch(FetchDescriptor<MealLog>())
        let rows: [[String: Any]] = logs.compactMap { m in
            guard let nutritionId = m.nutritionLog?.id else { return nil }
            return [
                "id": m.id.uuidString,
                "user_id": userId.uuidString,
                "nutrition_log_id": nutritionId.uuidString,
                "name": m.name,
                "food": m.food,
                "protein": m.protein,
                "calories": m.calories,
                "logged_at": iso(m.loggedAt),
                "fat_g": m.fatG,
                "carbs_g": m.carbsG,
                "fiber_g": m.fiberG,
                "sugar_g": m.sugarG,
                "sodium_mg": m.sodiumMg,
                "iron_mg": m.ironMg,
                "calcium_mg": m.calciumMg,
                "magnesium_mg": m.magnesiumMg,
                "zinc_mg": m.zincMg,
                "vitamin_d_mcg": m.vitaminDMcg,
                "potassium_mg": m.potassiumMg,
                "vitamin_c_mg": m.vitaminCMg,
            ]
        }
        try await upsertJSON(table: "meal_logs", rows: rows)
    }

    private func syncHealthLogs(context: ModelContext, userId: UUID) async throws {
        let logs = try context.fetch(FetchDescriptor<HealthLog>())
        let rows: [[String: Any]] = logs.map { h in
            [
                "id": h.id.uuidString,
                "user_id": userId.uuidString,
                "profile_id": h.profileId?.uuidString as Any,
                "date": iso(h.date),
                "is_flare_day": h.isFlareDay,
                "joint_pain_level": h.jointPainLevel,
                "sleep_hours": h.sleepHours,
                "energy_level": h.energyLevel,
                "notes": h.notes,
                "supplements_taken": h.supplementsTaken,
                "water_ml": h.waterMl,
            ]
        }
        try await upsertJSON(table: "health_logs", rows: rows)
    }

    private func syncBodyWeightLogs(context: ModelContext, userId: UUID) async throws {
        let logs = try context.fetch(FetchDescriptor<BodyWeightLog>())
        let rows: [[String: Any]] = logs.map { w in
            [
                "id": w.id.uuidString,
                "user_id": userId.uuidString,
                "profile_id": w.profileId?.uuidString as Any,
                "date": iso(w.date),
                "weight_kg": w.weightKg,
            ]
        }
        try await upsertJSON(table: "body_weight_logs", rows: rows)
    }

    private func syncBodyMeasurementLogs(context: ModelContext, userId: UUID) async throws {
        let logs = try context.fetch(FetchDescriptor<BodyMeasurementLog>())
        let rows: [[String: Any]] = logs.map { b in
            [
                "id": b.id.uuidString,
                "user_id": userId.uuidString,
                "profile_id": b.profileId?.uuidString as Any,
                "date": iso(b.date),
                "neck_cm": b.neckCm as Any,
                "chest_cm": b.chestCm as Any,
                "waist_cm": b.waistCm as Any,
                "hips_cm": b.hipsCm as Any,
                "bicep_cm": b.bicepCm as Any,
                "thigh_cm": b.thighCm as Any,
                "calf_cm": b.calfCm as Any,
            ]
        }
        try await upsertJSON(table: "body_measurement_logs", rows: rows)
    }

    private func syncDailyCheckIns(context: ModelContext, userId: UUID) async throws {
        let logs = try context.fetch(FetchDescriptor<DailyCheckIn>())
        let rows: [[String: Any]] = logs.map { c in
            [
                "id": c.id.uuidString,
                "user_id": userId.uuidString,
                "profile_id": c.profileId?.uuidString as Any,
                "date": iso(c.date),
                "soreness": c.soreness,
                "energy": c.energy,
                "symptom_tags": c.symptomTags,
            ]
        }
        try await upsertJSON(table: "daily_check_ins", rows: rows)
    }

    private func syncWaterEventLogs(context: ModelContext, userId: UUID) async throws {
        let logs = try context.fetch(FetchDescriptor<WaterEventLog>())
        let rows: [[String: Any]] = logs.map { w in
            [
                "id": w.id.uuidString,
                "user_id": userId.uuidString,
                "profile_id": w.profileId?.uuidString as Any,
                "date": iso(w.date),
                "ml": w.ml,
                "drink_type_raw": w.drinkTypeRaw,
            ]
        }
        try await upsertJSON(table: "water_event_logs", rows: rows)
    }

    private func syncBloodPressureLogs(context: ModelContext, userId: UUID) async throws {
        let logs = try context.fetch(FetchDescriptor<BloodPressureLog>())
        let rows: [[String: Any]] = logs.map { b in
            [
                "id": b.id.uuidString,
                "user_id": userId.uuidString,
                "profile_id": b.profileId?.uuidString as Any,
                "date": iso(b.date),
                "systolic": b.systolic,
                "diastolic": b.diastolic,
                "source": b.source,
            ]
        }
        try await upsertJSON(table: "blood_pressure_logs", rows: rows)
    }

    private func syncOutdoorTimeLogs(context: ModelContext, userId: UUID) async throws {
        let logs = try context.fetch(FetchDescriptor<OutdoorTimeLog>())
        let rows: [[String: Any]] = logs.map { o in
            [
                "id": o.id.uuidString,
                "user_id": userId.uuidString,
                "profile_id": o.profileId?.uuidString as Any,
                "date": iso(o.date),
                "minutes": o.minutes,
            ]
        }
        try await upsertJSON(table: "outdoor_time_logs", rows: rows)
    }

    private func syncSorenessRegionLogs(context: ModelContext, userId: UUID) async throws {
        let logs = try context.fetch(FetchDescriptor<SorenessRegionLog>())
        let rows: [[String: Any]] = logs.map { s in
            [
                "id": s.id.uuidString,
                "user_id": userId.uuidString,
                "profile_id": s.profileId?.uuidString as Any,
                "date": iso(s.date),
                "regions_raw": s.regionsRaw,
            ]
        }
        try await upsertJSON(table: "soreness_region_logs", rows: rows)
    }

    private func syncMobilityCheckIns(context: ModelContext, userId: UUID) async throws {
        let logs = try context.fetch(FetchDescriptor<MobilityCheckIn>())
        let rows: [[String: Any]] = logs.map { m in
            [
                "id": m.id.uuidString,
                "user_id": userId.uuidString,
                "profile_id": m.profileId?.uuidString as Any,
                "date": iso(m.date),
                "shoulder_score": m.shoulderScore,
                "hip_score": m.hipScore,
                "ankle_score": m.ankleScore,
            ]
        }
        try await upsertJSON(table: "mobility_check_ins", rows: rows)
    }

    private func syncSymptomLogs(context: ModelContext, userId: UUID) async throws {
        let logs = try context.fetch(FetchDescriptor<SymptomLog>())
        let rows: [[String: Any]] = logs.map { s in
            [
                "id": s.id.uuidString,
                "user_id": userId.uuidString,
                "profile_id": s.profileId?.uuidString as Any,
                "date": iso(s.date),
                "onset_date": iso(s.onsetDate),
                "tag": s.tag,
                "severity": s.severity,
                "notes": s.notes,
            ]
        }
        try await upsertJSON(table: "symptom_logs", rows: rows)
    }

    private func syncUserSupplements(context: ModelContext, userId: UUID) async throws {
        let logs = try context.fetch(FetchDescriptor<UserSupplement>())
        let rows: [[String: Any]] = logs.map { s in
            [
                "id": s.id.uuidString,
                "user_id": userId.uuidString,
                "profile_id": s.profileId?.uuidString as Any,
                "name": s.name,
                "dose": s.dose,
                "timing": s.timing,
                "order_index": s.orderIndex,
                "is_active": s.isActive,
                "is_auto_seeded": s.isAutoSeeded,
                "dose_meta": doseMetaJSON(DoseStore.key(s), profileId: s.profileId) as Any,
            ]
        }
        // dose_meta: times, stock, course (backlog wave 2). Needs
        // supabase/migrations/20261223000200_dose_meta.sql; until then it is left out.
        try await upsertJSON(table: "user_supplements", rows: rows, optionalKeys: ["dose_meta"])
    }

    private func syncMedications(context: ModelContext, userId: UUID) async throws {
        let logs = try context.fetch(FetchDescriptor<Medication>())
        let rows: [[String: Any]] = logs.map { m in
            [
                "id": m.id.uuidString,
                "user_id": userId.uuidString,
                "profile_id": m.profileId?.uuidString as Any,
                "name": m.name,
                "dose": m.dose,
                "frequency_raw": m.frequencyRaw,
                "start_date": iso(m.startDate),
                "is_active": m.isActive,
                "notes": m.notes,
                "dose_meta": doseMetaJSON(DoseStore.key(m), profileId: m.profileId) as Any,
            ]
        }
        try await upsertJSON(table: "medications", rows: rows, optionalKeys: ["dose_meta"])
    }

    /// The item's saved dose details (DoseMeta) as JSON text, or nil when it has none.
    private func doseMetaJSON(_ key: String, profileId: UUID?) -> String? {
        guard let m = DoseStore.savedMeta(key, profileId: profileId),
              let d = try? JSONEncoder().encode(m) else { return nil }
        return String(data: d, encoding: .utf8)
    }

    private func syncMedicationDoseLogs(context: ModelContext, userId: UUID) async throws {
        let logs = try context.fetch(FetchDescriptor<MedicationDoseLog>())
        let rows: [[String: Any]] = logs.map { d in
            [
                "id": d.id.uuidString,
                "user_id": userId.uuidString,
                "medication_id": d.medicationId.uuidString,
                "taken_at": iso(d.takenAt),
                "profile_id": d.profileId?.uuidString as Any,
            ]
        }
        try await upsertJSON(table: "medication_dose_logs", rows: rows)
    }

    private func syncCustomSessions(context: ModelContext, userId: UUID) async throws {
        let logs = try context.fetch(FetchDescriptor<CustomSession>())
        let rows: [[String: Any]] = logs.map { c in
            [
                "id": c.id.uuidString,
                "user_id": userId.uuidString,
                "profile_id": c.profileId?.uuidString as Any,
                "session_type_raw": c.sessionTypeRaw,
                "last_edited_at": iso(c.lastEditedAt),
            ]
        }
        try await upsertJSON(table: "custom_sessions", rows: rows)
    }

    private func syncCustomSessionExercises(context: ModelContext, userId: UUID) async throws {
        let logs = try context.fetch(FetchDescriptor<CustomSessionExercise>())
        let rows: [[String: Any]] = logs.compactMap { e in
            guard let sessionId = e.session?.id else { return nil }
            return [
                "id": e.id.uuidString,
                "user_id": userId.uuidString,
                "session_id": sessionId.uuidString,
                "exercise_id": e.exerciseId,
                "exercise_name": e.exerciseName,
                "order_index": e.orderIndex,
                "sets": e.sets,
                "rep_min": e.repMin,
                "rep_max": e.repMax,
                "start_weight_kg": e.startWeightKg,
                "rest_seconds": e.restSeconds,
                "is_joint_sensitive": e.isJointSensitive,
                "notes": e.notes,
                "muscle_group": e.muscleGroup,
                "source_raw": e.sourceRaw,
                "superset_group": e.supersetGroup as Any,
                "alternatives": e.alternatives,
            ]
        }
        try await upsertJSON(table: "custom_session_exercises", rows: rows)
    }

    private func syncTrainingDayConfigs(context: ModelContext, userId: UUID) async throws {
        let logs = try context.fetch(FetchDescriptor<TrainingDayConfig>())
        let rows: [[String: Any]] = logs.map { t in
            [
                "id": t.id.uuidString,
                "user_id": userId.uuidString,
                "profile_id": t.profileId?.uuidString as Any,
                "code": t.code,
                "name": t.name,
                "focus": t.focus,
                "color_hex": t.colorHex,
                "weekday": t.weekday,
                "order_index": t.orderIndex,
            ]
        }
        try await upsertJSON(table: "training_day_configs", rows: rows)
    }

    private func syncCustomMealTemplates(context: ModelContext, userId: UUID) async throws {
        let logs = try context.fetch(FetchDescriptor<CustomMealTemplate>())
        let rows: [[String: Any]] = logs.map { t in
            [
                "id": t.id.uuidString,
                "user_id": userId.uuidString,
                "profile_id": t.profileId?.uuidString as Any,
                "name": t.name,
                "food": t.food,
                "protein": t.protein,
                "calories": t.calories,
                "use_count": t.useCount,
            ]
        }
        try await upsertJSON(table: "custom_meal_templates", rows: rows)
    }

    private func syncExperiments(context: ModelContext, userId: UUID) async throws {
        let logs = try context.fetch(FetchDescriptor<Experiment>())
        let rows: [[String: Any]] = logs.map { e in
            [
                "id": e.id.uuidString,
                "user_id": userId.uuidString,
                "profile_id": e.profileId?.uuidString as Any,
                "title": e.title,
                "metric_raw": e.metricRaw,
                "start_date": iso(e.startDate),
                "notes": e.notes,
                "created_at": iso(e.createdAt),
                "is_active": e.isActive,
            ]
        }
        try await upsertJSON(table: "experiments", rows: rows)
    }

    private func syncNarrativeHistory(context: ModelContext, userId: UUID) async throws {
        let logs = try context.fetch(FetchDescriptor<NarrativeHistoryEntry>())
        let rows: [[String: Any]] = logs.map { n in
            [
                "id": n.id.uuidString,
                "user_id": userId.uuidString,
                "profile_id": n.profileId?.uuidString as Any,
                "date": iso(n.date),
                "headline": n.headline,
                "source": n.source,
                "icon": n.icon,
                "color_hex": n.colorHex,
            ]
        }
        try await upsertJSON(table: "narrative_history_entries", rows: rows)
    }

    private func syncAchievements(context: ModelContext, userId: UUID) async throws {
        let logs = try context.fetch(FetchDescriptor<Achievement>())
        let rows: [[String: Any]] = logs.map { a in
            [
                "id": a.id.uuidString,
                "user_id": userId.uuidString,
                "profile_id": a.profileId?.uuidString as Any,
                "key": a.key,
                "title": a.title,
                "subtitle": a.subtitle,
                "icon": a.icon,
                "color_hex": a.colorHex,
                "category": a.category,
                "earned_at": iso(a.earnedAt),
            ]
        }
        try await upsertJSON(table: "achievements", rows: rows)
    }

    private func syncEnvironmentalReadings(context: ModelContext, userId: UUID) async throws {
        let logs = try context.fetch(FetchDescriptor<EnvironmentalReading>())
        let rows: [[String: Any]] = logs.map { e in
            [
                "id": e.id.uuidString,
                "user_id": userId.uuidString,
                "profile_id": e.profileId?.uuidString as Any,
                "date": iso(e.date),
                "barometric_pressure_kpa": e.barometricPressureKPa as Any,
                "air_quality_index": e.airQualityIndex as Any,
            ]
        }
        try await upsertJSON(table: "environmental_readings", rows: rows)
    }

    private func syncWellnessInsightRecords(context: ModelContext, userId: UUID) async throws {
        let logs = try context.fetch(FetchDescriptor<WellnessInsightRecord>())
        let rows: [[String: Any]] = logs.map { w in
            [
                "id": w.id.uuidString,
                "user_id": userId.uuidString,
                "profile_id": w.profileId?.uuidString as Any,
                "date": iso(w.date),
                "kind": w.kind,
            ]
        }
        try await upsertJSON(table: "wellness_insight_records", rows: rows)
    }

    // MARK: - Bathroom Logs

    private func syncBathroomLogs(context: ModelContext, userId: UUID) async throws {
        let pid = ActiveProfile.id
        let descriptor = FetchDescriptor<BathroomLog>(
            predicate: #Predicate { $0.profileId == pid }
        )
        let logs = try context.fetch(descriptor)
        // PostgREST requires every row in a batch to have the same set
        // of keys ("all object keys must match"). Always include optional
        // columns with NSNull when nil, and let upsertJSON's compactMapValues
        // strip them uniformly — or better, always send the key with a
        // Supabase-friendly JSON null so the column set is consistent.
        let rows: [[String: Any]] = logs.map { log in
            [
                "id": log.id.uuidString,
                "user_id": userId.uuidString,
                "profile_id": (log.profileId ?? UUID()).uuidString,
                "date": iso(log.date),
                "type": log.type,
                "bristol_scale": log.bristolScale as Any,
                "color": log.color as Any,
                "note": log.note as Any,
            ]
        }
        try await upsertJSON(table: "bathroom_logs", rows: rows)
    }

    // MARK: - Helpers

    private let isoFormatter: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()

    private func iso(_ date: Date) -> String {
        isoFormatter.string(from: date)
    }

    /// Upsert rows as raw JSON dictionaries (avoids needing Codable DTOs for every table).
    ///
    /// PostgREST requires every object in a batch to have the **same set of keys**
    /// ("all object keys must match" 400 error). Two things can cause mismatches:
    ///
    /// 1. Conditionally-added keys (`if let x { row["x"] = x }`) — some rows
    ///    have the key, others don't. Fix: always include the key; use NSNull
    ///    for nil values so they serialize as JSON `null`.
    ///
    /// 2. `compactMapValues` stripping nil — this was the old behavior, and it
    ///    broke bathroom_logs where bristol_scale/color/note were conditionally set.
    ///
    /// New approach: collect the union of all keys across the batch, then ensure
    /// every row has every key (defaulting to NSNull). This is resilient to any
    /// sync method that forgets to include an optional column.
    /// `optionalKeys` are newer columns. If the server table does not have them yet, the first
    /// upload fails; we then upload without them (and remember, so we do not try twice every time).
    /// Run `supabase/migrations/20261219000000_sync_new_exercise_fields.sql` to turn them on.
    private func upsertJSON(table: String, rows: [[String: Any]], optionalKeys: [String]) async throws {
        let flag = "paya_sync_noextra_\(table)"
        // Remembers WHEN the server last refused the newer columns and tries them again a week
        // later, so they start syncing on their own once the SQL file has been run.
        // (Older builds stored `true` here; that reads as 1970, so it is tried again at once.)
        let refusedAt = UserDefaults.standard.double(forKey: flag)
        if refusedAt > 0, Date().timeIntervalSince1970 - refusedAt < 7 * 86_400 {
            return try await upsertJSON(table: table, rows: rows.map { $0.filter { !optionalKeys.contains($0.key) } })
        }
        do {
            try await upsertJSON(table: table, rows: rows)
            if refusedAt > 0 { UserDefaults.standard.removeObject(forKey: flag) }
        } catch {
            try await upsertJSON(table: table, rows: rows.map { $0.filter { !optionalKeys.contains($0.key) } })
            UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: flag)
        }
    }

    private func upsertJSON(table: String, rows: [[String: Any]]) async throws {
        guard !rows.isEmpty else { return }

        // 1. Collect the union of all keys across the batch
        var allKeys = Set<String>()
        for row in rows { allKeys.formUnion(row.keys) }

        // 2. Normalize: every row gets every key; nil / Optional.none → NSNull
        let normalized = rows.map { dict -> [String: Any] in
            var result = [String: Any]()
            for key in allKeys {
                if let value = dict[key] {
                    // Unwrap Optional<Any> — if the inner value is nil, use NSNull
                    let mirror = Mirror(reflecting: value)
                    if mirror.displayStyle == .optional {
                        if mirror.children.isEmpty {
                            result[key] = NSNull()
                        } else {
                            if let child = mirror.children.first {
                                result[key] = child.value
                            } else {
                                result[key] = NSNull()
                            }
                        }
                    } else if value is NSNull {
                        result[key] = NSNull()
                    } else {
                        result[key] = value
                    }
                } else {
                    result[key] = NSNull()
                }
            }
            return result
        }

        let data = try JSONSerialization.data(withJSONObject: normalized)
        try await client.upsertRaw(table: table, jsonData: data)
    }
}
