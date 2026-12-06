import Foundation
import SwiftData

// MARK: - Session Days Repair
// Fixes duplicated training days and recovers exercise lists from the user's cloud backup.

struct DaysRepairSummary {
    var duplicateDaysRemoved = 0
    var duplicateSessionsRemoved = 0
    var daysRestoredFromCloud = 0
    var cloudChecked = false
    var changed: Bool { duplicateDaysRemoved + duplicateSessionsRemoved + daysRestoredFromCloud > 0 }
}

enum SessionDaysRepair {

    private static func isDefaultName(_ n: String) -> Bool {
        n.hasPrefix("Session ")
    }

    /// Removes duplicate day cards and duplicate exercise lists. Never deletes the only copy.
    @MainActor
    static func repairLocal(context: ModelContext) -> DaysRepairSummary {
        var summary = DaysRepairSummary()

        // 1. Duplicate day cards (same profile + code)
        let configs = (try? context.fetch(FetchDescriptor<TrainingDayConfig>(sortBy: [SortDescriptor(\.orderIndex)]))) ?? []
        var byKey: [String: [TrainingDayConfig]] = [:]
        for c in configs { byKey["\(c.profileId?.uuidString ?? "")|\(c.code)", default: []].append(c) }
        for (_, group) in byKey where group.count > 1 {
            let keep = group.first(where: { !isDefaultName($0.name) }) ?? group[0]
            for c in group where c.id != keep.id {
                if keep.weekday == 0 && c.weekday != 0 { keep.weekday = c.weekday }
                context.delete(c)
                summary.duplicateDaysRemoved += 1
            }
        }

        // 2. Duplicate exercise lists (same profile + code): keep the richest one
        let sessions = (try? context.fetch(FetchDescriptor<CustomSession>())) ?? []
        var sKey: [String: [CustomSession]] = [:]
        for s in sessions { sKey["\(s.profileId?.uuidString ?? "")|\(s.sessionTypeRaw)", default: []].append(s) }
        for (_, group) in sKey where group.count > 1 {
            let ranked = group.sorted { a, b in
                let ua = a.exercises.filter { $0.sourceRaw != "program" }.count
                let ub = b.exercises.filter { $0.sourceRaw != "program" }.count
                if ua != ub { return ua > ub }
                if a.exercises.count != b.exercises.count { return a.exercises.count > b.exercises.count }
                return a.lastEditedAt > b.lastEditedAt
            }
            for s in ranked.dropFirst() {
                context.delete(s)
                summary.duplicateSessionsRemoved += 1
            }
        }

        if summary.duplicateDaysRemoved + summary.duplicateSessionsRemoved > 0 {
            for (i, d) in TrainingDayStore.all(context: context).enumerated() { d.orderIndex = i }
            try? context.save()
        }
        return summary
    }

    /// Looks at the user's own cloud backup and restores exercise lists that look lost
    /// (missing, empty, or only untouched defaults) for the active profile.
    @MainActor
    static func restoreFromCloud(context: ModelContext) async -> DaysRepairSummary {
        var summary = DaysRepairSummary()
        let client = SupabaseClient.shared
        guard client.isSignedIn, let uid = client.userId else { return summary }
        let pid = ActiveProfile.id
        do {
            let q = "user_id=eq.\(uid.uuidString)&order=id.asc&limit=1000"
            let cloudSessions = try await client.fetchRaw(table: "custom_sessions", query: q)
            let cloudExercises = try await client.fetchRaw(table: "custom_session_exercises", query: q + "&limit=5000")
            summary.cloudChecked = true

            var exBySession: [UUID: [CloudRestore.Row]] = [:]
            for d in cloudExercises {
                let r = CloudRestore.Row(d)
                if let sid = r.uuid("session_id") { exBySession[sid, default: []].append(r) }
            }

            // Best cloud list per code for this profile
            var best: [String: [CloudRestore.Row]] = [:]
            for d in cloudSessions {
                let r = CloudRestore.Row(d)
                guard r.uuid("profile_id") == pid, let code = r.str("session_type_raw"),
                      let sid = r.uuid("id") else { continue }
                let rows = exBySession[sid] ?? []
                if rows.count > (best[code]?.count ?? 0) { best[code] = rows }
            }

            let locals = (try? context.fetch(FetchDescriptor<CustomSession>(
                predicate: #Predicate { $0.profileId == pid }))) ?? []

            for (code, rows) in best where !rows.isEmpty {
                let local = locals.first { $0.sessionTypeRaw == code }
                let cloudUser = rows.filter { ($0.str("source_raw") ?? "") != "program" }.count
                let localUser = local?.exercises.filter { $0.sourceRaw != "program" }.count ?? 0
                let needs = local == nil
                    || (local?.exercises.isEmpty ?? true)
                    || (localUser == 0 && cloudUser > 0)
                guard needs else { continue }

                let target: CustomSession
                if let local { target = local } else {
                    target = CustomSession(sessionTypeRaw: code)
                    target.profileId = pid
                    context.insert(target)
                }
                for old in target.exercises { context.delete(old) }
                for r in rows.sorted(by: { ($0.int("order_index") ?? 0) < ($1.int("order_index") ?? 0) }) {
                    let e = CustomSessionExercise(exerciseId: r.str("exercise_id") ?? "",
                                                  exerciseName: r.str("exercise_name") ?? "",
                                                  orderIndex: r.int("order_index") ?? 0)
                    if let v = r.int("sets") { e.sets = v }
                    if let v = r.int("rep_min") { e.repMin = v }
                    if let v = r.int("rep_max") { e.repMax = v }
                    if let v = r.double("start_weight_kg") { e.startWeightKg = v }
                    if let v = r.int("rest_seconds") { e.restSeconds = v }
                    if let v = r.bool("is_joint_sensitive") { e.isJointSensitive = v }
                    if let v = r.str("notes") { e.notes = v }
                    if let v = r.str("muscle_group") { e.muscleGroup = v }
                    if let v = r.str("source_raw") { e.sourceRaw = v }
                    e.supersetGroup = r.int("superset_group")
                    if let v = r.strArray("alternatives") { e.alternatives = v }
                    e.session = target
                    context.insert(e)
                }
                target.lastEditedAt = .now
                summary.daysRestoredFromCloud += 1
            }
            if summary.daysRestoredFromCloud > 0 { try? context.save() }
        } catch {
            // Offline or not deployed: leave local data untouched.
        }
        return summary
    }
}

// MARK: - Friendly day names (replaces "Session A/B/C")

enum DayNaming {

    private static func isAutoName(_ n: String) -> Bool {
        guard n.hasPrefix("Session ") else { return false }
        let rest = n.dropFirst(8)
        return !rest.isEmpty && rest.count <= 3
    }

    /// Name from what the day actually trains. nil when there is nothing to go on.
    static func name(forMuscles muscles: [String]) -> String? {
        guard !muscles.isEmpty else { return nil }
        var push = 0.0, pull = 0.0, legs = 0.0
        for raw in muscles {
            let m = raw.lowercased()
            if m.contains("chest") || m.contains("tricep") || m.contains("shoulder") || m.contains("delt") { push += 1 }
            else if m.contains("back") || m.contains("lat") || m.contains("bicep") || m.contains("trap") || m.contains("rear") { pull += 1 }
            else if m.contains("quad") || m.contains("ham") || m.contains("glute") || m.contains("calf") || m.contains("leg") || m.contains("thigh") || m.contains("adduct") || m.contains("abduct") { legs += 1 }
        }
        let total = push + pull + legs
        guard total > 0 else { return nil }
        let p = push / total, l = pull / total, g = legs / total
        if p >= 0.2 && l >= 0.2 && g >= 0.2 { return "Full Body" }
        if g >= 0.6 { return "Leg Day" }
        if p >= 0.2 && l >= 0.2 { return "Upper Body" }
        if p >= l { return g >= 0.2 ? "Push + Legs" : "Push Day" }
        return g >= 0.2 ? "Pull + Legs" : "Pull Day"
    }

    /// Renames only days still called "Session X"; numbers duplicates ("Upper Body 2").
    @MainActor
    static func applyFriendlyNames(context: ModelContext) {
        let days = TrainingDayStore.all(context: context)
        var used = Set(days.filter { !isAutoName($0.name) }.map { $0.name })
        var changed = false
        for day in days where isAutoName(day.name) {
            let exs = CustomSessionStore.effectiveExercises(forCode: day.code, context: context)
            let base = name(forMuscles: exs.map { $0.muscleGroup }) ?? "Workout"
            var candidate = base
            var n = 2
            while used.contains(candidate) { candidate = "\(base) \(n)"; n += 1 }
            used.insert(candidate)
            day.name = candidate
            changed = true
        }
        if changed { try? context.save() }
    }
}
