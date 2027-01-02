import Foundation
import SwiftData

/// One-time corrections the owner asked for. Each runs once (flag in UserDefaults) and touches only
/// the exact rows named. The old value is kept in the exercise note so nothing is lost silently.
enum OneTimeDataFixes {
    private static let ropeKey = "fix_rope_straight_arm_353_to_40_v1"

    static func run(context: ModelContext) {
        // Jan 2 2027: both fixes are the owner's own data; they already ran on his phone.
        guard OwnerOnlyFixes.mayRun else {
            UserDefaults.standard.set(true, forKey: ropeKey)
            UserDefaults.standard.set(true, forKey: gymKey)
            return
        }
        fixRopePulldown(context: context)
        addGymSession25Dec(context: context)
    }

    // MARK: Gym session of 25 Dec (owner: it was stuck during the workout and never saved)

    private static let gymKey = "import_gym_session_25dec_v1"
    private static let sessionId = "91B6A618-2D1D-51C9-B50D-094EEA20E770"
    // (exercise log id, exercise id, name, muscle, [(set id, kg, reps)])
    private static let gymData: [(String, String, String, String, [(String, Double, Int)])] = [
        ("2AEA7B50-D0C2-5668-9024-2E92F334A377", "Butterfly", "Butterfly", "Chest", [("36E7C1F1-1F4E-5FC8-BB22-B43A005DC828", 45, 12), ("DB4C0810-2F64-5179-999E-1CCE2EB8F211", 50, 12), ("B2F461EE-A6B1-502A-BBA4-DAFDC0DE7CC3", 55, 12), ("B0660A43-9EC6-5C86-B2E2-6BC3CDE307B4", 60, 8)]),
        ("2ACD6AF6-CD6D-5744-8EDD-DE3A66D9E86F", "Lat_Pulldown", "Lat Pulldown", "Back", [("3666B719-C018-506A-BF3F-3B79C7730C1E", 35, 12), ("F5BFDC31-2E79-5523-AE66-F090B34028A6", 40, 12), ("1E39D03A-038C-544A-AB87-44921750EA19", 45, 12)]),
        ("89B4AE26-F514-58B4-BB57-EDA34F4B15DE", "Seated_Cable_Rows", "Seated Cable Rows (Wide Grip)", "Back", [("123B051D-81E0-5533-81CB-1B7EEFA55CB3", 35, 12), ("D3FFCD66-2BFB-5181-ACC9-D8C31F9A1DD5", 35, 12), ("A9D8A77B-A281-5982-83A7-61F94AB2412A", 40, 12)]),
        ("69546D6C-F6EF-5819-8490-54A1F2CDED71", "Front_Cable_Raise", "Front Cable Raise", "Shoulders", [("EC815112-112F-5942-AFE9-6E1CBBD8932F", 15, 12), ("31C4DF58-7C32-505C-A200-ECCDB9CBC187", 20, 12), ("00786743-A31F-5493-AB0D-0DCDA7FB03B5", 25, 12), ("D19B4969-0385-582A-8B66-C9D9B964BDD8", 25, 10)]),
        ("4DE73210-DDCB-50F9-AA26-2740F61BD22C", "Hammer_Curls", "Hammer Curls", "Biceps", [("FF31E558-8C35-5BED-93DE-F74A5BA6F735", 10, 12), ("CAA0D4FC-0DE9-5DA2-96EA-02EE7434D2F2", 12.5, 12), ("CE4D7455-3A47-55CF-89C8-75E5E8D4CB3A", 12.5, 12)]),
        ("D6C68B88-9170-5B58-8AE0-FE012864041B", "Preacher_Curl", "Preacher Curl", "Biceps", [("930329CF-B950-505F-82C1-C193182DEA06", 25, 12), ("E89D8CCC-3B5E-50C6-AE9F-A0038607E88F", 30, 12), ("19BA49DB-529F-50DB-BF95-FBBEA7CC870F", 30, 12)]),
        ("A95022E6-7006-58BD-8489-90F8054C743C", "Cable_Rope_Overhead_Triceps_Extension", "Overhead Cable Triceps Extension", "Triceps", [("4691D57A-E260-599F-8B38-E6C4F46A6FE8", 35, 12), ("9560F48B-E492-5F9B-9CE7-C9582887EEA9", 40, 12), ("68F4F28B-9372-56F4-B18C-D94CDF00E70F", 40, 12)]),
        ("3912FFCE-961C-5208-8D49-C9C3A67FA3B0", "Goblet_Squat", "Goblet Squat", "Quads", [("6E5072F4-55C2-54C3-8CF8-BF864BD70CB7", 20, 12), ("FC5A3DAA-49BF-5F81-A7F0-9420F279ADA3", 20, 12), ("88B31377-73D2-5609-BBFE-E4DB5546A3F5", 22.5, 12)]),
    ]

    /// Adds the 25 Dec workout the owner typed in by hand. Fixed ids, so it can only ever exist once
    /// (also if the same session is added in the cloud with release_prep/add_todays_session.sql).
    private static func addGymSession25Dec(context: ModelContext) {
        guard !UserDefaults.standard.bool(forKey: gymKey) else { return }
        UserDefaults.standard.set(true, forKey: gymKey)
        // QA Dec 31: this was the owner's own workout, but it was added on EVERY new install, so a
        // new user (and App Review) opened Paya to a 75-min workout they never did. A phone with no
        // workout history is a new install: skip it there (the owner's phone already has it).
        guard ((try? context.fetchCount(FetchDescriptor<TrainingSession>())) ?? 0) > 0 else { return }
        guard let sid = UUID(uuidString: sessionId) else { return }
        let existing = (try? context.fetch(FetchDescriptor<TrainingSession>(predicate: #Predicate { $0.id == sid }))) ?? []
        guard existing.isEmpty else { return }
        let session = TrainingSession(sessionType: "Workout", date: .now, durationMinutes: 75, isCompleted: true)
        session.id = sid
        session.profileId = ActiveProfile.id
        context.insert(session)
        for (i, row) in gymData.enumerated() {
            let log = ExerciseLog(exerciseId: row.1, exerciseName: row.2, orderIndex: i, muscleGroup: row.3)
            if let id = UUID(uuidString: row.0) { log.id = id }
            log.session = session
            context.insert(log)
            for (n, set) in row.4.enumerated() {
                let sl = SetLog(setNumber: n + 1, weightKg: set.1, reps: set.2, isCompleted: true)
                if let id = UUID(uuidString: set.0) { sl.id = id }
                sl.exercise = log
                context.insert(sl)
            }
        }
        try? context.save()
    }

    /// "Rope Straight-Arm Pulldown 353 kq x 12" was a typing slip (owner: probably 40 kq).
    /// Only completed sets of that exercise between 350 and 356 kg with 12 reps change.
    private static func fixRopePulldown(context: ModelContext) {
        guard !UserDefaults.standard.bool(forKey: ropeKey) else { return }
        let logs = (try? context.fetch(FetchDescriptor<ExerciseLog>())) ?? []
        var changed = 0
        for log in logs where log.exerciseName.lowercased().contains("straight-arm pulldown") {
            var touched = false
            for set in log.sets where set.weightKg >= 350 && set.weightKg <= 356 && set.reps == 12 {
                set.weightKg = 40
                touched = true
                changed += 1
            }
            if touched {
                let note = "353 kq idi, 40 kq-a düzəldildi"
                log.note = log.note.isEmpty ? note : log.note + " · " + note
            }
        }
        if changed > 0 { try? context.save() }
        UserDefaults.standard.set(true, forKey: ropeKey)
    }
}
