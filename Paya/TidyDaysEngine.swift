import Foundation

// MARK: - Tidy my days (pure logic, no SwiftData / SwiftUI)
//
// Rules
//  1. Repeated = same movement twice in one day, by `tidyKey` (word order / punctuation /
//     pec-deck family insensitive) or by identical exerciseId.
//  2. Usage = number of DISTINCT past sessions in which the exercise (by tidyKey or exerciseId)
//     has at least one completed set. Callers supply one token set per session.
//  3. In a duplicate group the keeper is the copy with the most usage (then more sets, then
//     program-sourced, then lower order). Other copies are removed only if THEY were used at
//     most once; otherwise they are kept and reported as "possible duplicate".
//  4. Remaining exercises are ordered by usage (most used first). Ties: if usage > 0 compounds
//     (sets >= 3) before isolations, then existing orderIndex. With no history nothing moves.
//     Superset members are moved as one block (ranked by the member with the most usage), so
//     partners always end up adjacent.
//  5. Nothing here touches ExerciseLog / SetLog; the store layer only edits program rows.

struct TidyRow: Codable, Equatable {
    var rowId: String
    var exerciseId: String
    var name: String
    var orderIndex: Int
    var sets: Int
    var repMin: Int
    var repMax: Int
    var startWeightKg: Double
    var restSeconds: Int
    var isJointSensitive: Bool
    var notes: String
    var muscleGroup: String
    var sourceRaw: String
    var supersetGroup: Int?
    var alternatives: [String]
    var isCompound: Bool { sets >= 3 }
}

struct TidyDay {
    var code: String
    var name: String
    var rows: [TidyRow]
    /// True when the day has no saved CustomSession yet (it shows the built-in template).
    var isBuiltIn: Bool = false
}

struct TidyRemoval: Identifiable, Equatable {
    enum Kind: Equatable { case duplicate, skipped, manual }
    var row: TidyRow
    var kind: Kind
    var usage: Int
    var detail: String            // keeper name, or "skipped 3 of 4"
    var id: String { row.rowId }
}

struct TidyDayPlan {
    var code: String
    var name: String
    var isBuiltIn: Bool
    var before: [TidyRow]
    var after: [TidyRow]
    var removals: [TidyRemoval]
    var keptDuplicates: [String]          // names of repeated exercises that were kept (used > 1)
    var clearedGroupRowIds: [String]      // survivors whose superset partner was removed
    var usage: [String: Int]              // rowId -> usage (all rows of the day)
    var orderChanged: Bool
    /// Every non-keeper copy in a duplicate group (removed or not), so the UI can toggle each.
    var candidates: [TidyRemoval] = []
    var hasChanges: Bool { !removals.isEmpty || orderChanged }
}

struct TidyFlag: Identifiable, Equatable {
    var name: String
    var days: [String]
    var id: String { name }
}

struct TidyPlan {
    var days: [TidyDayPlan]
    var flags: [TidyFlag]
    var hasChanges: Bool { days.contains { $0.hasChanges } }
    /// Days that have something to show: a change or a duplicate the user may toggle.
    var visibleDays: [TidyDayPlan] { days.filter { $0.hasChanges || !$0.candidates.isEmpty } }
    var changedDays: [TidyDayPlan] { days.filter { $0.hasChanges } }
    /// Stable signature of what the plan would do (for "dismissed" memory).
    var signature: String {
        changedDays.map { d in
            d.code + ":" + d.removals.map(\.row.rowId).sorted().joined(separator: ",") + "|" + d.after.map(\.rowId).joined(separator: ",")
        }.joined(separator: ";")
    }
}

// MARK: Backup models

struct TidyDaySnapshot: Codable, Equatable {
    var code: String
    var rows: [TidyRow]
    var wasBuiltIn: Bool
    var supersetPrefs: [String: Int]?     // UserDefaults overlay keyed by exerciseId
}

struct TidyBackup: Codable, Equatable {
    var date: Date
    var days: [TidyDaySnapshot]
}

enum TidyDaysEngine {

    // MARK: Keys

    static func tidyKey(_ name: String) -> String {
        let flat = name.lowercased().filter { $0.isLetter || $0.isNumber }
        switch flat {
        case "butterfly", "butterflymachine", "pecdeck", "pecdeckmachine", "pecdeckfly": return "pecdeck"
        default: break
        }
        var spaced = ""
        for ch in name.lowercased() { spaced.append(ch.isLetter || ch.isNumber ? ch : " ") }
        let stop: Set<String> = ["the", "with", "a", "of"]
        let tokens: [String] = spaced.split(separator: " ").map { String($0) }.filter { !stop.contains($0) }
        return tokens.sorted().joined()
    }

    /// Tokens describing one performed exercise in one session.
    static func tokens(name: String, exerciseId: String) -> [String] {
        [tidyKey(name), "id:" + exerciseId]
    }

    static func usage(of row: TidyRow, sessions: [Set<String>]) -> Int {
        let k = tidyKey(row.name), id = "id:" + row.exerciseId
        return sessions.reduce(0) { $0 + ($1.contains(k) || $1.contains(id) ? 1 : 0) }
    }

    // MARK: Plan

    /// `skipRemovals`: rowIds the user opted to also remove (keeps skipping them); value = (skipped, of).
    /// Key used for per-row user choices (a built-in row id can repeat across days).
    static func choiceKey(day: String, rowId: String) -> String { day + "|" + rowId }

    /// `dupOverrides`: choiceKey -> user's on/off for removing a duplicate copy (default: on only
    /// when the copy was used at most once). `manualRemovals`: choiceKeys the user ticked in the
    /// review list.
    static func plan(days: [TidyDay],
                     sessions: [Set<String>],
                     skipRemovals: [String: (skipped: Int, of: Int)] = [:],
                     dupOverrides: [String: Bool] = [:],
                     manualRemovals: Set<String> = []) -> TidyPlan {
        var dayPlans: [TidyDayPlan] = []
        for day in days {
            let before = day.rows.sorted { $0.orderIndex < $1.orderIndex }
            var usageMap: [String: Int] = [:]
            for r in before { usageMap[r.rowId] = usage(of: r, sessions: sessions) }

            // --- duplicate groups (union by tidyKey and by exerciseId)
            var parent = Array(0..<before.count)
            func find(_ x: Int) -> Int { var x = x; while parent[x] != x { parent[x] = parent[parent[x]]; x = parent[x] }; return x }
            func union(_ a: Int, _ b: Int) { parent[find(a)] = find(b) }
            var byKey: [String: Int] = [:], byId: [String: Int] = [:]
            for (i, r) in before.enumerated() {
                if let j = byKey[tidyKey(r.name)] { union(i, j) } else { byKey[tidyKey(r.name)] = i }
                if let j = byId[r.exerciseId] { union(i, j) } else { byId[r.exerciseId] = i }
            }
            var groups: [Int: [Int]] = [:]
            for i in before.indices { groups[find(i), default: []].append(i) }

            var removals: [TidyRemoval] = []
            var candidates: [TidyRemoval] = []
            var removedIds = Set<String>()
            var kept: [String] = []
            for (_, idxs) in groups.sorted(by: { $0.key < $1.key }) where idxs.count > 1 {
                let ranked = idxs.sorted { a, b in
                    let x = before[a], y = before[b]
                    let ux = usageMap[x.rowId] ?? 0, uy = usageMap[y.rowId] ?? 0
                    if ux != uy { return ux > uy }
                    if x.sets != y.sets { return x.sets > y.sets }
                    if (x.sourceRaw == "program") != (y.sourceRaw == "program") { return x.sourceRaw == "program" }
                    return x.orderIndex < y.orderIndex
                }
                let keeper = before[ranked[0]]
                var keptAny = false
                for i in ranked.dropFirst() {
                    let r = before[i]
                    let u = usageMap[r.rowId] ?? 0
                    let cand = TidyRemoval(row: r, kind: .duplicate, usage: u, detail: keeper.name)
                    candidates.append(cand)
                    let on = dupOverrides[choiceKey(day: day.code, rowId: r.rowId)] ?? (u <= 1)
                    if on {
                        removals.append(cand)
                        removedIds.insert(r.rowId)
                    } else if u > 1 { keptAny = true }
                }
                if keptAny { kept.append(keeper.name) }
            }
            for r in before where !removedIds.contains(r.rowId) {
                if let s = skipRemovals[r.rowId] {
                    removals.append(TidyRemoval(row: r, kind: .skipped, usage: usageMap[r.rowId] ?? 0,
                                                detail: "\(s.skipped)/\(s.of)"))
                    removedIds.insert(r.rowId)
                } else if manualRemovals.contains(choiceKey(day: day.code, rowId: r.rowId)) {
                    removals.append(TidyRemoval(row: r, kind: .manual, usage: usageMap[r.rowId] ?? 0, detail: ""))
                    removedIds.insert(r.rowId)
                }
            }

            // --- survivors, superset groups with < 2 members are cleared
            var survivors = before.filter { !removedIds.contains($0.rowId) }
            var cleared: [String] = []
            var counts: [Int: Int] = [:]
            for r in survivors { if let g = r.supersetGroup { counts[g, default: 0] += 1 } }
            for i in survivors.indices {
                if let g = survivors[i].supersetGroup, (counts[g] ?? 0) < 2 {
                    survivors[i].supersetGroup = nil
                    cleared.append(survivors[i].rowId)
                }
            }

            // --- order by usage, superset blocks stay together
            struct Unit { var rows: [TidyRow]; var usage: Int; var compound: Bool; var order: Int }
            var units: [Unit] = []
            var groupUnit: [Int: Int] = [:]
            for r in survivors {
                let u = usageMap[r.rowId] ?? 0
                if let g = r.supersetGroup {
                    if let ui = groupUnit[g] {
                        units[ui].rows.append(r)
                        units[ui].usage = max(units[ui].usage, u)
                        units[ui].compound = units[ui].compound || r.isCompound
                        units[ui].order = min(units[ui].order, r.orderIndex)
                    } else {
                        groupUnit[g] = units.count
                        units.append(Unit(rows: [r], usage: u, compound: r.isCompound, order: r.orderIndex))
                    }
                } else {
                    units.append(Unit(rows: [r], usage: u, compound: r.isCompound, order: r.orderIndex))
                }
            }
            units.sort { a, b in
                if a.usage != b.usage { return a.usage > b.usage }
                if a.usage > 0, a.compound != b.compound { return a.compound }
                return a.order < b.order
            }
            var after = units.flatMap { $0.rows }
            for i in after.indices { after[i].orderIndex = i }
            let orderChanged = after.map(\.rowId) != survivors.map(\.rowId)

            dayPlans.append(TidyDayPlan(code: day.code, name: day.name, isBuiltIn: day.isBuiltIn,
                                        before: before, after: after, removals: removals,
                                        keptDuplicates: kept, clearedGroupRowIds: cleared,
                                        usage: usageMap, orderChanged: orderChanged,
                                        candidates: candidates))
        }

        // --- same exercise in several days with identical settings (flag only)
        var seen: [String: [(day: String, sig: String, name: String)]] = [:]
        for d in dayPlans {
            for r in d.after {
                seen[tidyKey(r.name), default: []].append((d.code, "\(r.sets)x\(r.repMin)-\(r.repMax)@\(r.restSeconds)", r.name))
            }
        }
        var flags: [TidyFlag] = []
        for (_, entries) in seen {
            var bySig: [String: [String]] = [:]
            for e in entries { bySig[e.sig, default: []].append(e.day) }
            for (_, ds) in bySig where Set(ds).count > 1 {
                flags.append(TidyFlag(name: entries[0].name, days: Array(Set(ds)).sorted()))
            }
        }
        flags.sort { $0.name < $1.name }
        return TidyPlan(days: dayPlans, flags: flags)
    }

    // MARK: Apply / restore (pure row transforms; the store maps them onto SwiftData)

    /// What the saved day looks like after Apply (superset clears included).
    static func applied(_ p: TidyDayPlan) -> [TidyRow] { p.after }

    /// Rebuilds a day from its snapshot: surviving rows updated in place by rowId, deleted rows
    /// recreated, rows the user added after the tidy appended at the end.
    static func restored(current: [TidyRow], snapshot: [TidyRow]) -> [TidyRow] {
        let snapIds = Set(snapshot.map(\.rowId))
        let extras = current.filter { !snapIds.contains($0.rowId) }.sorted { $0.orderIndex < $1.orderIndex }
        var out = snapshot.sorted { $0.orderIndex < $1.orderIndex }
        for var e in extras { e.orderIndex = out.count; out.append(e) }
        return out
    }

    static func encode(_ b: TidyBackup) -> Data? {
        let e = JSONEncoder(); e.dateEncodingStrategy = .iso8601
        return try? e.encode(b)
    }
    static func decode(_ d: Data) -> TidyBackup? {
        let dec = JSONDecoder(); dec.dateDecodingStrategy = .iso8601
        return try? dec.decode(TidyBackup.self, from: d)
    }
}
